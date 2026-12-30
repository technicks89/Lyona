/* See LICENSE file for copyright and license details.
 *
 * The runtime configuration: loads hotkeys.toml, themes.toml and
 * window-rules.toml, falls back to the shipped defaults, and watches both
 * directories with inotify (Linux) for hot reload. The interface is
 * rtconfig.h. Nothing here blocks: the files are read when dwm.c asks, after
 * select() says the watch has events.
 */
#include <ctype.h>
#include <limits.h>
#include <signal.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <X11/Xlib.h>

#include "rtconfig.h"
#include "tomlparser.h"
#include "util.h"

const Key    *rt_keys  = NULL;
int           rt_nkeys = 0;
const Button *rt_buttons  = NULL;
int           rt_nbuttons = 0;
const Rule   *rt_rules  = NULL;
int           rt_nrules = 0;
const LayoutSetting *rt_layouts = NULL;
int                  rt_nlayouts = 0;
unsigned int         rt_layouts_generation = 0;

static const ConfigEnv *env;
/* dwm's spawn, found by name in env at setup. */
static void (*spawnfunc)(const Arg *);

#define TOML_RULES_MAX 64
static Rule          rt_rules_buf[TOML_RULES_MAX];
static char          rt_rules_strbuf[TOML_RULES_MAX * 3][TOML_MAX_STR];

/* layout.toml (#479): as many entries as the parser holds when each uses all
 * five keys (monitor, tag, mfact, nmaster, gap), so the last one is never cut
 * off; fewer than the 16 monitors of 9 tags there could be. dwm-layout-settings
 * refuses to write more. */
#define TOML_LAYOUTS_MAX (TOML_MAX_ENTRIES / 5)
static LayoutSetting rt_layouts_buf[TOML_LAYOUTS_MAX];

static int           inotify_fd = -1;
static int           inotify_wd = -1;
static int           inotify_wd3 = -1;
/* The config home (~/.config) itself, so that a lyona directory created or
 * recreated after login is watched too (Sync Sprint 16 R16-09). */
static int           inotify_wd_parent = -1;
#define USER_CONFIG_WATCH (IN_CLOSE_WRITE | IN_MOVED_TO | IN_MOVE_SELF)
static char          toml_config_dir[PATH_MAX];
static char          toml_hotkeys_path[PATH_MAX];
static char          toml_themes_path[PATH_MAX];
static char          toml_rules_path[PATH_MAX];
static char          toml_layout_path[PATH_MAX];

static volatile sig_atomic_t sig_reload_pending = 0;

#define TOML_ARENA_CAP 65536u
static char   toml_arena_buf[TOML_ARENA_CAP];
static size_t toml_arena_pos = 0;

static char          dwm_config_home_dir[PATH_MAX];
static char          toml_default_dir[PATH_MAX];
static char          toml_hotkeys_default_path[PATH_MAX];
static char          toml_themes_default_path[PATH_MAX];
static char          toml_rules_default_path[PATH_MAX];
static char          toml_layout_default_path[PATH_MAX];

#define TOML_BUTTONS_MAX 32
static Button        rt_buttons_buf[TOML_BUTTONS_MAX];

static void runtime_config_ensure_user_watch(void);
static void setup_inotify(void);

/* The shipped default TOMLs (Sync Sprint 12 S12-13): PREFIX/share/lyona/config
 * beside an installed PREFIX/bin/dwm, else the config/ of a checkout running
 * ./dwm in place. Found from the executable at run time rather than compiled
 * in, because install.sh builds and installs with different DATADIR values. */
static int
default_config_dir(char *out, size_t size)
{
	char dir[PATH_MAX], *slash;
	struct stat st;

	if (!exe_dir(dir, sizeof(dir)))
		return 0;
	if ((slash = strrchr(dir, '/'))) {
		*slash = '\0';           /* PREFIX */
		if (pathjoin(out, size, dir, "share/lyona/config")
		    && stat(out, &st) == 0 && S_ISDIR(st.st_mode))
			return 1;
		*slash = '/';
	}
	return pathjoin(out, size, dir, "config");
}

static void *
toml_alloc(size_t sz)
{
	sz = (sz + 7u) & ~7u;
	if (toml_arena_pos + sz > TOML_ARENA_CAP)
		return NULL;
	void *p = toml_arena_buf + toml_arena_pos;
	toml_arena_pos += sz;
	return p;
}

static unsigned int
parse_single_mod(const char *s)
{
	if (strcmp(s, "MODKEY")      == 0 || strcmp(s, "SUPER")   == 0) return env->modkey;
	if (strcmp(s, "ShiftMask")   == 0 || strcmp(s, "SHIFT")   == 0) return ShiftMask;
	if (strcmp(s, "ControlMask") == 0 || strcmp(s, "CTRL")    == 0) return ControlMask;
	if (strcmp(s, "Mod1Mask")    == 0 || strcmp(s, "ALT")     == 0) return Mod1Mask;
	if (strcmp(s, "Mod2Mask")    == 0) return Mod2Mask;
	if (strcmp(s, "Mod3Mask")    == 0) return Mod3Mask;
	if (strcmp(s, "Mod4Mask")    == 0) return Mod4Mask;
	if (strcmp(s, "Mod5Mask")    == 0) return Mod5Mask;
	return 0;
}

static unsigned int
parse_mod_mask(const TomlValue *v)
{
	if (!v) return 0;

	if (v->type == TOML_STRING) {
		unsigned int mask = 0;
		const char *p = v->s;
		char tok[32];
		while (*p) {
			while (isspace((unsigned char)*p)) p++;
			if (!*p) break;
			int ti = 0;
			while (*p && !isspace((unsigned char)*p) && ti < 31)
				tok[ti++] = *p++;
			tok[ti] = '\0';
			mask |= parse_single_mod(tok);
		}
		return mask;
	}

	if (v->type == TOML_ARRAY) {
		unsigned int mask = 0;
		int i;
		for (i = 0; i < v->a.len; i++)
			mask |= parse_single_mod(v->a.items[i]);
		return mask;
	}
	return 0;
}

static void (*lookup_func(const char *name))(const Arg *)
{
	size_t i;

	for (i = 0; i < env->nfuncs; i++)
		if (strcmp(name, env->funcs[i].name) == 0)
			return env->funcs[i].func;
	return NULL;
}

static void
notify_bad_config(const char *filename, const char *reason)
{
	const char *base = strrchr(filename, '/');
	base = base ? base + 1 : filename;
	char msg[768];
	int len = snprintf(msg, sizeof(msg), "%s: %s", base, reason);
	if (len < 0)
		return;
	if ((size_t)len >= sizeof(msg))
		copystr(msg, sizeof(msg), reason);
	pid_t pid = fork();
	if (pid == 0) {
		execlp("notify-send", "notify-send", "-u", "critical",
		       "dwm: bad config", msg, (char *)NULL);
		_exit(127);
	}
}

/* The entries a loader refused in the file it is loading (#319): how many, and
 * the first, for one notification instead of a word on stderr each. */
static int  skip_count;
static char skip_first[192];

static void
skip_reset(void)
{
	skip_count = 0;
	skip_first[0] = '\0';
}

static void
note_skip(const char *what, const char *fmt, ...)
{
	char reason[192];
	va_list ap;

	va_start(ap, fmt);
	vsnprintf(reason, sizeof(reason), fmt, ap);
	va_end(ap);
	fprintf(stderr, "dwm: %s: %s; skipped\n", what, reason);
	if (!skip_count++)
		copystr(skip_first, sizeof(skip_first), reason);
}

/* A user file that loaded, but not as written: one notification naming the
 * first problem, where only stderr used to say so (#319). */
static void
report_problems(const char *path, const TomlDoc *doc)
{
	char where[192], reason[320];
	int n = doc->bad_lines + doc->long_arrays + doc->long_lines + skip_count
	        + (doc->truncated ? 1 : 0);

	if (n == 0)
		return;
	if (doc->first_bad_line)
		snprintf(where, sizeof(where), "line %d could not be read", doc->first_bad_line);
	else if (skip_first[0])
		copystr(where, sizeof(where), skip_first);
	else if (doc->long_arrays)
		snprintf(where, sizeof(where), "an array has more than %d items", TOML_MAX_ARR);
	else if (doc->long_lines)
		snprintf(where, sizeof(where), "a line is longer than %d bytes", TOML_MAX_LINE - 1);
	else
		snprintf(where, sizeof(where), "more than %d entries", TOML_MAX_ENTRIES);
	snprintf(reason, sizeof(reason), "%d problem%s, the rest loaded - %s", n,
	         n == 1 ? "" : "s", where);
	notify_bad_config(path, reason);
}

static unsigned int
lookup_click(const char *name)
{
	if (strcmp(name, "ClkTagBar")    == 0) return ClkTagBar;
	if (strcmp(name, "ClkLtSymbol")  == 0) return ClkLtSymbol;
	if (strcmp(name, "ClkStatusText")== 0) return ClkStatusText;
	if (strcmp(name, "ClkWinTitle")  == 0) return ClkWinTitle;
	if (strcmp(name, "ClkClientWin") == 0) return ClkClientWin;
	if (strcmp(name, "ClkRootWin")   == 0) return ClkRootWin;
	return ClkLast;
}

static void
expand_var_to(const char *src, const TomlDoc *doc, char *dst, size_t dstsz)
{
	if (!strchr(src, '$')) {
		copystr(dst, dstsz, src);
		return;
	}
	const char *p = src;
	size_t di = 0;
	while (*p && di < dstsz - 1) {
		if (*p == '$') {
			const char *ns = p + 1;
			const char *ne = ns;
			while (isalnum((unsigned char)*ne) || *ne == '_') ne++;
			int nlen = (int)(ne - ns);
			if (nlen > 0 && nlen < TOML_MAX_STR) {
				char vname[TOML_MAX_STR];
				strncpy(vname, ns, (size_t)nlen);
				vname[nlen] = '\0';
				const TomlValue *tv = toml_get(doc, "vars", vname);
				if (tv && tv->type == TOML_STRING) {
					size_t vl = strlen(tv->s);
					if (di + vl < dstsz - 1) {
						memcpy(dst + di, tv->s, vl);
						di += vl;
					}
					p = ne;
					continue;
				}
			}
		}
		dst[di++] = *p++;
	}
	dst[di] = '\0';
}

/* Whether a spawn binding has something to run: the same exec-or-cmd test
 * build_spawn_arg applies, without allocating, so hotkeys_doc_usable can tell
 * before the key arena is reused. */
static int
spawn_has_command(const TomlDoc *doc, const char *section, int tidx)
{
	const TomlValue *vexec = toml_table_get(doc, section, tidx, "exec");
	const TomlValue *vcmd  = toml_table_get(doc, section, tidx, "cmd");

	return (vexec && vexec->type == TOML_ARRAY && vexec->a.len > 0)
	       || (vcmd && vcmd->type == TOML_STRING);
}

static Arg
build_spawn_arg(const TomlDoc *doc, const char *section, int tidx)
{
	Arg arg = {0};
	const TomlValue *vexec = toml_table_get(doc, section, tidx, "exec");
	const TomlValue *vcmd  = toml_table_get(doc, section, tidx, "cmd");
	if (vexec && vexec->type == TOML_ARRAY && vexec->a.len > 0) {
		int argc = vexec->a.len;
		const char **argv = toml_alloc((argc + 1) * sizeof(char *));
		if (!argv) return arg;
		for (int j = 0; j < argc; j++) {
			char expanded[TOML_MAX_STR];
			expand_var_to(vexec->a.items[j], doc, expanded, TOML_MAX_STR);
			size_t slen = strlen(expanded) + 1;
			char *s = toml_alloc(slen);
			if (!s) return arg;
			memcpy(s, expanded, slen);
			argv[j] = s;
		}
		argv[argc] = NULL;
		arg.v = argv;
	} else if (vcmd && vcmd->type == TOML_STRING) {
		const char **argv = toml_alloc(4 * sizeof(char *));
		if (!argv) return arg;
		char expanded[TOML_MAX_STR];
		expand_var_to(vcmd->s, doc, expanded, TOML_MAX_STR);
		size_t slen = strlen(expanded) + 1;
		char *cmd = toml_alloc(slen);
		if (!cmd) return arg;
		memcpy(cmd, expanded, slen);
		argv[0] = "/bin/sh";
		argv[1] = "-c";
		argv[2] = cmd;
		argv[3] = NULL;
		arg.v = argv;
	}
	return arg;
}

/* A binding's hold_keys: the window its keys wait for (#391), copied into the
 * key arena, or NULL. */
static const char *
build_holdkeys(const TomlDoc *doc, int tidx, const char *keyname)
{
	const TomlValue *v = toml_table_get(doc, "keys", tidx, "hold_keys");
	char *s;
	size_t len;

	if (!v)
		return NULL;
	if (v->type != TOML_STRING || !v->s[0]) {
		note_skip("hotkeys", "hold_keys for '%s' is not a window name", keyname);
		return NULL;
	}
	len = strlen(v->s) + 1;
	if (!(s = toml_alloc(len)))
		return NULL;
	memcpy(s, v->s, len);
	return s;
}

static Arg
build_arg(const char *func_name, const TomlDoc *doc,
          const char *section, int tidx)
{
	Arg arg = {0};
	const TomlValue *v;
	if (strcmp(func_name, "spawn") == 0)
		return build_spawn_arg(doc, section, tidx);
	if (strcmp(func_name, "setlayout") == 0) {
		v = toml_table_get(doc, section, tidx, "layout_idx");
		int idx = (v && v->type == TOML_INT) ? (int)v->i : 0;
		if (idx < 0 || (size_t)idx >= env->nlayouts) idx = 0;
		arg.v = &env->layouts[idx];
		return arg;
	}
	v = toml_table_get(doc, section, tidx, "i");
	if (v) {
		if (v->type == TOML_INT)   { arg.i = (int)v->i;   return arg; }
		if (v->type == TOML_FLOAT) { arg.i = (int)v->d;   return arg; }
	}
	v = toml_table_get(doc, section, tidx, "ui");
	if (v && v->type == TOML_INT) { arg.ui = (unsigned int)v->i; return arg; }
	v = toml_table_get(doc, section, tidx, "f");
	if (v) {
		if (v->type == TOML_FLOAT) { arg.f = (float)v->d; return arg; }
		if (v->type == TOML_INT)   { arg.f = (float)v->i; return arg; }
	}
	return arg;
}

/* Whether a parsed document holds anything worth loading. NULL: any entry. */
typedef int (*TomlUsable)(const TomlDoc *doc);

/* Why toml_doc_ok last refused a file, for the notification; empty when it
 * could not be read at all. */
static char invalid_reason[128];

static int
toml_doc_ok(const char *path, TomlDoc *doc, TomlUsable usable)
{
	invalid_reason[0] = '\0';
	if (!path || !path[0] || !toml_parse(path, doc))
		return 0;
	/* Cut off, or a "]" missing: none of it is loaded, so a live session keeps
	 * the keys it has rather than the part before the cut (#319). */
	if (doc->unclosed_line) {
		snprintf(invalid_reason, sizeof(invalid_reason),
		         "line %d: an array is never closed", doc->unclosed_line);
		fprintf(stderr, "dwm: %s: %s\n", path, invalid_reason);
		return 0;
	}
	if (doc->bad_lines)
		fprintf(stderr, "dwm: %s: %d line(s) could not be read, the first is line %d\n",
		        path, doc->bad_lines, doc->first_bad_line);
	if (doc->long_arrays)
		fprintf(stderr, "dwm: %s: %d array(s) have more than %d items; the rest were ignored\n",
		        path, doc->long_arrays, TOML_MAX_ARR);
	/* The parser keeps the first TOML_MAX_ENTRIES and drops the rest; say so,
	 * or themes at the end of a long file vanish without a word (S12-14). */
	if (doc->truncated)
		fprintf(stderr, "dwm: %s has more than %d entries; the rest were ignored\n",
		        path, TOML_MAX_ENTRIES);
	if (doc->long_lines)
		fprintf(stderr, "dwm: %s has %d line(s) longer than %d bytes; they were ignored\n",
		        path, doc->long_lines, TOML_MAX_LINE - 1);
	if (doc->n > 0 && (!usable || usable(doc)))
		return 1;
	if (doc->first_bad_line)
		snprintf(invalid_reason, sizeof(invalid_reason), "line %d could not be read",
		         doc->first_bad_line);
	else
		copystr(invalid_reason, sizeof(invalid_reason), "nothing in it could be used");
	return 0;
}

/* "invalid config (WHY) - OUTCOME", or without WHY when there is none. */
static void
notify_invalid(const char *path, const char *why, const char *outcome)
{
	char reason[256];

	if (why && why[0])
		snprintf(reason, sizeof(reason), "invalid config (%s) - %s", why, outcome);
	else
		snprintf(reason, sizeof(reason), "invalid config - %s", outcome);
	notify_bad_config(path, reason);
}

/* Load the user's file, or else the shipped default (Sync Sprint 12 S12-04).
 * A user file that does not load is reported, with why (#319). On a live
 * reload (have_previous) the config already in use is kept, so a half-saved
 * edit never takes the keys away; at startup the shipped default is loaded
 * instead of nothing. Returns 1 when doc holds a config to apply; *from_user
 * says whether it is the user's file, whose problems the caller reports. */
static int
toml_load_with_fallback(TomlDoc *doc, const char *user_path,
                        const char *default_path, const char *what,
                        TomlUsable usable, int have_previous, int *from_user)
{
	int user_exists = user_path && user_path[0] && access(user_path, F_OK) == 0;
	char why[sizeof(invalid_reason)] = "";

	*from_user = 0;
	if (user_exists) {
		if (toml_doc_ok(user_path, doc, usable)) {
			*from_user = 1;
			return 1;
		}
		copystr(why, sizeof(why), invalid_reason);
		if (have_previous) {
			notify_invalid(user_path, why, "kept the previous config");
			return 0;
		}
	}
	if (toml_doc_ok(default_path, doc, usable)) {
		if (user_exists)
			notify_invalid(user_path, why, "loaded defaults");
		return 1;
	}
	if (user_exists)
		notify_invalid(user_path, why, "and the default did not load");
	fprintf(stderr, "dwm: cannot load %s (no usable user or default config)\n", what);
	return 0;
}

/* A hotkeys document is usable when at least one binding in it could be
 * grabbed: a known key and function, or a tag key for a tag that exists. */
static int
hotkeys_doc_usable(const TomlDoc *doc)
{
	int i, n;

	n = toml_table_count(doc, "keys");
	for (i = 0; i < n; i++) {
		const TomlValue *vkey  = toml_table_get(doc, "keys", i, "key");
		const TomlValue *vfunc = toml_table_get(doc, "keys", i, "func");
		void (*fn)(const Arg *);
		if (!vkey || vkey->type != TOML_STRING || !vfunc || vfunc->type != TOML_STRING
		    || XStringToKeysym(vkey->s) == NoSymbol || !(fn = lookup_func(vfunc->s)))
			continue;
		/* The loader refuses a spawn with nothing to run. */
		if (fn == spawnfunc && !spawn_has_command(doc, "keys", i))
			continue;
		return 1;
	}
	n = toml_table_count(doc, "tag_keys");
	for (i = 0; i < n; i++) {
		const TomlValue *vkey = toml_table_get(doc, "tag_keys", i, "key");
		const TomlValue *vtag = toml_table_get(doc, "tag_keys", i, "tag");
		if (vkey && vkey->type == TOML_STRING && vtag && vtag->type == TOML_INT
		    && vtag->i >= 0 && vtag->i < (long)env->ntags
		    && XStringToKeysym(vkey->s) != NoSymbol)
			return 1;
	}
	return 0;
}

static void
use_emergency_keys(const char *user_path)
{
	rt_keys  = env->emergencykeys;
	rt_nkeys = (int)env->nemergencykeys;
	fprintf(stderr, "dwm: no usable hotkeys; only Super+x (terminal) and Super+Shift+q (quit)\n");
	notify_bad_config(user_path && user_path[0] ? user_path : "hotkeys.toml",
	                  "no usable hotkeys - only Super+x (terminal) and Super+Shift+q (quit) work");
}

static void
load_hotkeys_toml(const char *user_path, const char *default_path)
{
	static TomlDoc doc;
	static int from_config;
	int from_user;

	if (!toml_load_with_fallback(&doc, user_path, default_path, "hotkeys",
	                             hotkeys_doc_usable, from_config, &from_user)) {
		if (!from_config)
			use_emergency_keys(user_path);
		return;
	}
	int nregular = toml_table_count(&doc, "keys");
	int ntag     = toml_table_count(&doc, "tag_keys");
	int total    = nregular + ntag * 4;
	if (total <= 0) return;

	skip_reset();
	toml_arena_pos = 0;
	Key *newkeys = toml_alloc((size_t)total * sizeof(Key));
	if (!newkeys) {
		fprintf(stderr, "dwm: TOML arena overflow\n");
		return;
	}
	int nk = 0;

	for (int i = 0; i < nregular; i++) {
		const TomlValue *vkey  = toml_table_get(&doc, "keys", i, "key");
		const TomlValue *vmod  = toml_table_get(&doc, "keys", i, "mod");
		const TomlValue *vfunc = toml_table_get(&doc, "keys", i, "func");
		if (!vkey || vkey->type != TOML_STRING || !vkey->s[0]) {
			note_skip("hotkeys", "binding %d has no key", i + 1);
			continue;
		}
		if (!vfunc || vfunc->type != TOML_STRING) {
			note_skip("hotkeys", "the binding for '%s' has no func", vkey->s);
			continue;
		}
		KeySym ks = XStringToKeysym(vkey->s);
		if (ks == NoSymbol) {
			note_skip("hotkeys", "unknown key '%s'", vkey->s);
			continue;
		}
		void (*fn)(const Arg *) = lookup_func(vfunc->s);
		if (!fn) {
			note_skip("hotkeys", "unknown func '%s' for '%s'", vfunc->s, vkey->s);
			continue;
		}
		if (nk >= total) break;
		Arg tmp_arg = build_arg(vfunc->s, &doc, "keys", i);
		if (fn == spawnfunc && !tmp_arg.v) {
			note_skip("hotkeys", "the binding for '%s' has nothing to run", vkey->s);
			continue;
		}
		newkeys[nk].mod    = parse_mod_mask(vmod);
		newkeys[nk].keysym = ks;
		newkeys[nk].func   = fn;
		memcpy((void *)&newkeys[nk].arg, &tmp_arg, sizeof(Arg));
		newkeys[nk].holdkeys = build_holdkeys(&doc, i, vkey->s);
		nk++;
	}

	static const char *tag_funcs[4] = {
		"view", "toggleview", "tag", "toggletag"
	};
	static const unsigned int tag_mod_extra[4] = {
		0, ControlMask, ShiftMask, ControlMask|ShiftMask
	};
	for (int i = 0; i < ntag; i++) {
		const TomlValue *vkey = toml_table_get(&doc, "tag_keys", i, "key");
		const TomlValue *vtag = toml_table_get(&doc, "tag_keys", i, "tag");
		if (!vkey || vkey->type != TOML_STRING || !vtag || vtag->type != TOML_INT) {
			note_skip("hotkeys", "tag key %d needs a key and a tag number", i + 1);
			continue;
		}
		if (vtag->i < 0 || vtag->i >= (long)env->ntags) {
			note_skip("hotkeys", "tag_keys tag %ld is not a tag (0-%d)",
			          vtag->i, (int)env->ntags - 1);
			continue;
		}
		KeySym ks = XStringToKeysym(vkey->s);
		if (ks == NoSymbol) {
			note_skip("hotkeys", "unknown key '%s' in tag_keys", vkey->s);
			continue;
		}
		unsigned int tag_bit = 1u << vtag->i;
		for (int j = 0; j < 4 && nk < total; j++) {
			Arg tmp_arg;
			tmp_arg.ui = tag_bit;
			newkeys[nk].mod    = env->modkey | tag_mod_extra[j];
			newkeys[nk].keysym = ks;
			newkeys[nk].func   = lookup_func(tag_funcs[j]);
			memcpy((void *)&newkeys[nk].arg, &tmp_arg, sizeof(Arg));
			newkeys[nk].holdkeys = NULL;
			nk++;
		}
	}

	if (nk == 0) {
		/* Every binding was refused (for example spawns with nothing to run).
		 * The arena was reused, so the previous keys are gone too. */
		from_config = 0;
		use_emergency_keys(user_path);
		return;
	}
	rt_keys  = newkeys;
	rt_nkeys = nk;
	from_config = 1;

	{
		int nbtn = toml_table_count(&doc, "buttons");
		if (nbtn > TOML_BUTTONS_MAX) {
			note_skip("hotkeys", "more than %d buttons", TOML_BUTTONS_MAX);
			nbtn = TOML_BUTTONS_MAX;
		}
		int nb = 0;
		for (int i = 0; i < nbtn; i++) {
			const TomlValue *vclick = toml_table_get(&doc, "buttons", i, "click");
			const TomlValue *vmod   = toml_table_get(&doc, "buttons", i, "mod");
			const TomlValue *vbtn   = toml_table_get(&doc, "buttons", i, "button");
			const TomlValue *vfunc  = toml_table_get(&doc, "buttons", i, "func");
			if (!vclick || vclick->type != TOML_STRING || !vfunc || vfunc->type != TOML_STRING
			    || !vbtn || vbtn->type != TOML_INT) {
				note_skip("hotkeys", "button %d needs a click, a button and a func", i + 1);
				continue;
			}
			unsigned int click = lookup_click(vclick->s);
			if (click == ClkLast) {
				note_skip("hotkeys", "unknown click '%s'", vclick->s);
				continue;
			}
			void (*fn)(const Arg *) = lookup_func(vfunc->s);
			if (!fn) {
				note_skip("hotkeys", "unknown func '%s' for a button", vfunc->s);
				continue;
			}
			if (nb >= TOML_BUTTONS_MAX) break;
			Arg tmp_arg = build_arg(vfunc->s, &doc, "buttons", i);
			if (fn == spawnfunc && !tmp_arg.v) {
				note_skip("hotkeys", "the button on '%s' has nothing to run", vclick->s);
				continue;
			}
			Button *b = &rt_buttons_buf[nb];
			b->click  = click;
			b->mask   = parse_mod_mask(vmod);
			b->button = (unsigned int)vbtn->i;
			b->func   = fn;
			memcpy((void *)&b->arg, &tmp_arg, sizeof(Arg));
			nb++;
		}
		rt_buttons  = nb > 0 ? rt_buttons_buf : NULL;
		rt_nbuttons = nb;
		fprintf(stderr, "dwm: loaded %d button bindings from hotkeys config\n", nb);
	}
	fprintf(stderr, "dwm: loaded %d keybinds from hotkeys config\n", nk);
	if (from_user)
		report_problems(user_path, &doc);
}

/* Returns 1 and fills *theme when themes.toml (or its default) loaded. */
static int
load_themes_toml(const char *user_path, const char *default_path, ConfigTheme *theme)
{
	static TomlDoc doc;
	static int from_config;

	int from_user;

	if (!toml_load_with_fallback(&doc, user_path, default_path, "themes", NULL, from_config,
	                             &from_user))
		return 0;
	from_config = 1;
	skip_reset();

	/* What a color the file leaves out is, and what one it gets wrong stays
	 * until a valid one was read. [normal, selected][fg, bg, border] */
	static const char *const default_colors[2][3] = {
		{ "#D8DEE9", "#434C5E", "#3B4252" },
		{ "#ECEFF4", "#434C5E", "#81A1C1" },
	};
	static const char *const color_fields[2][3] = {
		{ "normfgcolor", "normbgcolor", "normbordercolor" },
		{ "selfgcolor",  "selbgcolor",  "selbordercolor" },
	};
	static char valid_colors[2][3][CONFIG_COLOR_MAX];

	char color_section[TOML_MAX_STR] = "colors";
	const TomlValue *vtheme = toml_get(&doc, "active", "theme");
	if (vtheme && vtheme->type == TOML_STRING && vtheme->s[0]) {
		const char prefix[] = "theme.";
		size_t theme_len = strlen(vtheme->s);
		if (theme_len < sizeof(color_section) - (sizeof(prefix) - 1)) {
			memcpy(color_section, prefix, sizeof(prefix) - 1);
			memcpy(color_section + sizeof(prefix) - 1, vtheme->s,
			       theme_len + 1);
		} else {
			fprintf(stderr, "dwm: active theme name is too long; using colors\n");
		}
	}

	for (int s = 0; s < 2; s++)
		for (int f = 0; f < 3; f++) {
			const TomlValue *v = toml_get(&doc, color_section, color_fields[s][f]);
			char *valid = valid_colors[s][f];

			if (!v)
				copystr(valid, CONFIG_COLOR_MAX, default_colors[s][f]);
			else if (v->type == TOML_STRING && strlen(v->s) < CONFIG_COLOR_MAX
			         && env->validcolor(v->s))
				copystr(valid, CONFIG_COLOR_MAX, v->s);
			else {
				note_skip("themes", "%s is not a color", color_fields[s][f]);
				if (!valid[0])
					copystr(valid, CONFIG_COLOR_MAX, default_colors[s][f]);
			}
			copystr(theme->colors[s][f], CONFIG_COLOR_MAX, valid);
		}

	theme->borderpx = -1;
	const TomlValue *vbpx = toml_get(&doc, "appearance", "borderpx");
	if (vbpx && vbpx->type == TOML_INT && vbpx->i >= 0)
		theme->borderpx = vbpx->i;

	/* titlebars = 0|1 and titlebar_tags = a tag mask (#496). Absent: off, on
	 * every tag; invalid: the last valid value stays, and the file is
	 * reported. */
	const TomlValue *vtb  = toml_get(&doc, "appearance", "titlebars");
	const TomlValue *vtbt = toml_get(&doc, "appearance", "titlebar_tags");
	theme->titlebars = 0;
	theme->titlebartags = 0x7fffffffL;
	if (vtb) {
		if (vtb->type == TOML_INT && (vtb->i == 0 || vtb->i == 1))
			theme->titlebars = (int)vtb->i;
		else {
			theme->titlebars = -1;
			note_skip("themes", "titlebars must be 0 or 1");
		}
	}
	if (vtbt) {
		if (vtbt->type == TOML_INT && !vtbt->is_bool && vtbt->i >= 0 && vtbt->i <= 0x7fffffffL)
			theme->titlebartags = vtbt->i;
		else {
			theme->titlebartags = -1;
			note_skip("themes", "titlebar_tags must be a tag mask, 0 to 2147483647");
		}
	}

	fprintf(stderr, "dwm: loaded theme from config\n");
	/* After every check, so their problems are in the one notice. */
	if (from_user)
		report_problems(user_path, &doc);
	return 1;
}

static void
load_rules_toml(const char *user_path, const char *default_path)
{
	static TomlDoc doc;
	static int from_config;

	int from_user;

	if (!toml_load_with_fallback(&doc, user_path, default_path, "rules", NULL, from_config,
	                             &from_user))
		return;
	from_config = 1;
	skip_reset();
	int n = toml_table_count(&doc, "rules");
	if (n > TOML_RULES_MAX) {
		note_skip("rules", "more than %d rules", TOML_RULES_MAX);
		n = TOML_RULES_MAX;
	}
	int nk = 0;
	for (int i = 0; i < n; i++) {
		const TomlValue *vc    = toml_table_get(&doc, "rules", i, "class");
		const TomlValue *vi    = toml_table_get(&doc, "rules", i, "instance");
		const TomlValue *vt    = toml_table_get(&doc, "rules", i, "title");
		const TomlValue *vtag  = toml_table_get(&doc, "rules", i, "tags");
		const TomlValue *vfl   = toml_table_get(&doc, "rules", i, "isfloating");
		const TomlValue *vaot  = toml_table_get(&doc, "rules", i, "alwaysontop");
		const TomlValue *vterm = toml_table_get(&doc, "rules", i, "isterminal");
		const TomlValue *vno   = toml_table_get(&doc, "rules", i, "noswallow");
		const TomlValue *vmon  = toml_table_get(&doc, "rules", i, "monitor");
		const TomlValue *vfull = toml_table_get(&doc, "rules", i, "fullscreen");
		const TomlValue *vfake = toml_table_get(&doc, "rules", i, "fakefullscreen");
		const TomlValue *vish  = toml_table_get(&doc, "rules", i, "ignoresizehints");
		Rule *r = &rt_rules_buf[nk];
		if (vc && vc->type == TOML_STRING && vc->s[0]) {
			copystr(rt_rules_strbuf[nk*3+0], TOML_MAX_STR, vc->s);
			r->class = rt_rules_strbuf[nk*3+0];
		} else {
			r->class = NULL;
		}
		if (vi && vi->type == TOML_STRING && vi->s[0]) {
			copystr(rt_rules_strbuf[nk*3+1], TOML_MAX_STR, vi->s);
			r->instance = rt_rules_strbuf[nk*3+1];
		} else {
			r->instance = NULL;
		}
		if (vt && vt->type == TOML_STRING && vt->s[0]) {
			copystr(rt_rules_strbuf[nk*3+2], TOML_MAX_STR, vt->s);
			r->title = rt_rules_strbuf[nk*3+2];
		} else {
			r->title = NULL;
		}
		/* A rule with nothing to match would apply to every window and reset
		 * the flags every earlier rule set (Sync Sprint 12 S12-05). */
		if (!r->class && !r->instance && !r->title) {
			note_skip("rules", "rule %d has no class, instance or title", i + 1);
			continue;
		}
		r->tags       = (vtag  && vtag->type  == TOML_INT && vtag->i >= 1 && vtag->i <= 9)
		                ? (unsigned int)(1 << (vtag->i - 1)) : 0;
		r->isfloating = (vfl   && vfl->type   == TOML_INT) ? (int)vfl->i           : 0;
		r->alwaysontop = (vaot && vaot->type  == TOML_INT) ? (int)vaot->i          : 0;
		r->isterminal = (vterm && vterm->type == TOML_INT) ? (int)vterm->i         : 0;
		r->noswallow  = (vno   && vno->type   == TOML_INT) ? (int)vno->i           : 0;
		r->monitor    = (vmon  && vmon->type  == TOML_INT) ? (int)vmon->i          : -1;
		/* Only 1 turns these on (#477); any other value is off. */
		r->fullscreen      = vfull && vfull->type == TOML_INT && vfull->i == 1;
		r->fakefullscreen  = vfake && vfake->type == TOML_INT && vfake->i == 1;
		r->ignoresizehints = vish  && vish->type  == TOML_INT && vish->i  == 1;
		nk++;
	}
	rt_rules  = rt_rules_buf;
	rt_nrules = nk;
	fprintf(stderr, "dwm: loaded %d window rules from config\n", nk);
	if (from_user)
		report_problems(user_path, &doc);
}

/* An integer key of a layouts entry within [lo, hi], else -1 (not set). A
 * true or false is not a number here. */
static int
layout_value(const TomlDoc *doc, int i, const char *key, int lo, int hi)
{
	const TomlValue *v = toml_table_get(doc, "layouts", i, key);

	if (!v || v->type != TOML_INT || v->is_bool || v->i < lo || v->i > hi)
		return -1;
	return (int)v->i;
}

/* layout.toml (#479): the per-monitor, per-tag master size, master count
 * and gap that Settings saves. An entry needs a monitor and a tag 1-9; a value
 * out of range is not set. */
static void
load_layout_toml(const char *user_path, const char *default_path)
{
	static TomlDoc doc;
	static int from_config;
	LayoutSetting next[TOML_LAYOUTS_MAX];
	int from_user, n, nk = 0, i;

	if (!toml_load_with_fallback(&doc, user_path, default_path, "layout", NULL, from_config,
	                             &from_user))
		return;
	from_config = 1;
	skip_reset();
	n = toml_table_count(&doc, "layouts");
	if (n > TOML_LAYOUTS_MAX) {
		note_skip("layouts", "more than %d entries", TOML_LAYOUTS_MAX);
		n = TOML_LAYOUTS_MAX;
	}
	memset(next, 0, sizeof(next));
	for (i = 0; i < n; i++) {
		LayoutSetting *l = &next[nk];

		l->monitor = layout_value(&doc, i, "monitor", 0, 15);
		l->tag     = layout_value(&doc, i, "tag", 1, 9);
		if (l->monitor < 0 || l->tag < 0) {
			note_skip("layouts", "entry %d needs a monitor 0-15 and a tag 1-9", i + 1);
			continue;
		}
		l->mfact   = layout_value(&doc, i, "mfact", 5, 95);
		l->nmaster = layout_value(&doc, i, "nmaster", 0, 20);
		l->gap     = layout_value(&doc, i, "gap", 0, 64);
		nk++;
	}
	if (nk != rt_nlayouts || memcmp(next, rt_layouts_buf, sizeof(next)) != 0) {
		memcpy(rt_layouts_buf, next, sizeof(next));
		rt_nlayouts = nk;
		rt_layouts_generation++;
	}
	rt_layouts = rt_layouts_buf;
	fprintf(stderr, "dwm: loaded %d layout settings from config\n", nk);
	if (from_user)
		report_problems(user_path, &doc);
}

int
runtime_config_load(ConfigTheme *theme)
{
	int themed;

	runtime_config_ensure_user_watch();
	load_hotkeys_toml(toml_hotkeys_path, toml_hotkeys_default_path);
	themed = load_themes_toml(toml_themes_path, toml_themes_default_path, theme);
	load_rules_toml(toml_rules_path,     toml_rules_default_path);
	load_layout_toml(toml_layout_path,   toml_layout_default_path);
	return themed;
}

int
runtime_config_fd(void)
{
	return inotify_fd;
}

void
runtime_config_mark_reload_pending(void)
{
	sig_reload_pending = 1;
}

int
runtime_config_poll(void)
{
	char ibuf[4096];
	ssize_t nr = read(inotify_fd, ibuf, sizeof(ibuf));
	int need_reload = 0, themes_changed = 0;
	char *ptr = ibuf;
	char *end;

	if (nr <= 0)
		return 0;
	end = ibuf + nr;

	while (ptr + sizeof(struct inotify_event) <= end) {
		struct inotify_event *ie = (struct inotify_event *)ptr;
		if (ptr + sizeof(struct inotify_event) + ie->len > end)
			break;
		/* The lyona directory was deleted (the kernel drops the watch) or moved
		 * away (the watch would follow it): forget it, so the parent watch
		 * below can watch the directory that replaces it. */
		if (ie->wd == inotify_wd && (ie->mask & (IN_IGNORED | IN_MOVE_SELF))) {
			if (!(ie->mask & IN_IGNORED))
				inotify_rm_watch(inotify_fd, inotify_wd);
			inotify_wd = -1;
			ptr += sizeof(struct inotify_event) + ie->len;
			continue;
		}
		/* A lyona directory appeared in the config home: watch it, and load it. */
		if (ie->wd == inotify_wd_parent) {
			if (ie->len > 0 && (ie->mask & IN_ISDIR) && strcmp(ie->name, "lyona") == 0) {
				runtime_config_ensure_user_watch();
				need_reload = themes_changed = 1;
			}
			ptr += sizeof(struct inotify_event) + ie->len;
			continue;
		}
		if (ie->len > 0 &&
		    (strcmp(ie->name, "hotkeys.toml")      == 0 ||
		     strcmp(ie->name, "themes.toml")       == 0 ||
		     strcmp(ie->name, "window-rules.toml") == 0 ||
		     strcmp(ie->name, "layout.toml")       == 0))
			need_reload = 1;
		if (ie->len > 0 && strcmp(ie->name, "themes.toml") == 0)
			themes_changed = 1;
		ptr += sizeof(struct inotify_event) + ie->len;
	}
	if (!need_reload)
		return 0;
	return CONFIG_RELOAD | (themes_changed ? CONFIG_THEMES : 0);
}

static void
runtime_config_ensure_user_watch(void)
{
	if (inotify_wd >= 0 || toml_config_dir[0] == '\0')
		return;
	if (inotify_fd < 0) {
		setup_inotify();
		return;
	}
	inotify_wd = inotify_add_watch(inotify_fd, toml_config_dir, USER_CONFIG_WATCH);
	if (inotify_wd < 0)
		inotify_wd = -1;
}

int
runtime_config_take_pending(void)
{
	if (!sig_reload_pending)
		return 0;
	sig_reload_pending = 0;
	return 1;
}

void
runtime_config_setup(const ConfigEnv *e)
{
	env = e;
	spawnfunc = lookup_func("spawn");
	setup_inotify();
}

static void
setup_inotify(void)
{
	/* dwm made it absolute before calling this (normalizexdgenv() in
	 * dwm.c): the session's environment is not config.c's to change (#319). */
	const char *config_home = getenv("XDG_CONFIG_HOME");
	if (!config_home || config_home[0] != '/') {
		fprintf(stderr, "dwm: XDG_CONFIG_HOME is not an absolute path; no user config\n");
		return;
	}
	copystr(dwm_config_home_dir, sizeof(dwm_config_home_dir), config_home);

	if (!pathjoin(toml_config_dir, sizeof(toml_config_dir),
	              config_home, "lyona")
	    || !pathjoin(toml_hotkeys_path, sizeof(toml_hotkeys_path),
	                 toml_config_dir, "hotkeys.toml")
	    || !pathjoin(toml_themes_path, sizeof(toml_themes_path),
	                 toml_config_dir, "themes.toml")
	    || !pathjoin(toml_rules_path, sizeof(toml_rules_path),
	                 toml_config_dir, "window-rules.toml")
	    || !pathjoin(toml_layout_path, sizeof(toml_layout_path),
	                 toml_config_dir, "layout.toml")) {
		fprintf(stderr, "dwm: user config path exceeds PATH_MAX\n");
		return;
	}

	if (!default_config_dir(toml_default_dir, sizeof(toml_default_dir))) {
		/* Empty paths: the loaders treat them as missing, and the watch
		 * below fails harmlessly. */
		fprintf(stderr, "dwm: cannot find the shipped default config\n");
		toml_default_dir[0] = '\0';
	} else if (!pathjoin(toml_hotkeys_default_path,
	                 sizeof(toml_hotkeys_default_path),
	                 toml_default_dir, "hotkeys.toml")
	    || !pathjoin(toml_themes_default_path,
	                 sizeof(toml_themes_default_path),
	                 toml_default_dir, "themes.toml")
	    || !pathjoin(toml_rules_default_path,
	                 sizeof(toml_rules_default_path),
	                 toml_default_dir, "window-rules.toml")
	    || !pathjoin(toml_layout_default_path,
	                 sizeof(toml_layout_default_path),
	                 toml_default_dir, "layout.toml")) {
		fprintf(stderr, "dwm: default config path exceeds PATH_MAX\n");
		return;
	} else {
		fprintf(stderr, "dwm: shipped defaults from %s\n", toml_default_dir);
	}

	inotify_fd = inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
	if (inotify_fd < 0) { perror("dwm: inotify_init1"); return; }

	inotify_wd = inotify_add_watch(inotify_fd, toml_config_dir, USER_CONFIG_WATCH);
	if (inotify_wd < 0) {

		inotify_wd = -1;
	}
	inotify_wd_parent = dwm_config_home_dir[0]
	                    ? inotify_add_watch(inotify_fd, dwm_config_home_dir,
	                                        IN_CREATE | IN_MOVED_TO | IN_ONLYDIR)
	                    : -1;

	inotify_wd3 = toml_default_dir[0]
	              ? inotify_add_watch(inotify_fd, toml_default_dir,
	                                  IN_CLOSE_WRITE | IN_MOVED_TO)
	              : -1;

	if (inotify_wd < 0 && inotify_wd3 < 0 && inotify_wd_parent < 0) {

		close(inotify_fd);
		inotify_fd = -1;
		return;
	}

}

