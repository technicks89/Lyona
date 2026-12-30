/* See LICENSE file for copyright and license details.
 *
 * The runtime configuration (config.c): hotkeys.toml, themes.toml and
 * window-rules.toml under ${XDG_CONFIG_HOME:-$HOME/.config}/lyona, with the
 * shipped defaults as the fallback, watched with inotify (Linux) for hot
 * reload. The file is named for what it holds; config.h is the compile-time
 * configuration copied from config.def.h.
 *
 * dwm.c owns the X state. config.c reads the files and hands back keys,
 * buttons, rules and a theme; it never touches a window, a monitor or the
 * colour schemes. Requires <X11/Xlib.h> and <stddef.h> first.
 */

enum { ClkTagBar, ClkLtSymbol, ClkStatusText, ClkWinTitle,
       ClkClientWin, ClkRootWin, ClkLast };

typedef union {
	int i;
	unsigned int ui;
	float f;
	const void *v;
} Arg;

typedef struct {
	unsigned int click;
	unsigned int mask;
	unsigned int button;
	void (*func)(const Arg *arg);
	const Arg arg;
} Button;

typedef struct {
	unsigned int mod;
	KeySym keysym;
	void (*func)(const Arg *);
	const Arg arg;
	/* hotkeys.toml hold_keys: text a window's title, class or instance
	 * contains; keys typed after the binding wait for that window (#391). */
	const char *holdkeys;
} Key;

typedef struct Monitor Monitor;
typedef struct {
	const char *symbol;
	void (*arrange)(Monitor *);
} Layout;

typedef struct {
	const char *class;
	const char *instance;
	const char *title;
	unsigned int tags;
	int isfloating;
	int alwaysontop;
	int isterminal;
	int noswallow;
	int monitor;
	/* #477: open fullscreen, or borderless windowed fullscreen (monitor-sized,
	 * without _NET_WM_STATE_FULLSCREEN), and ignore the size hints. */
	int fullscreen;
	int fakefullscreen;
	int ignoresizehints;
} Rule;

/* A function a binding may name in hotkeys.toml. */
typedef struct {
	const char *name;
	void (*func)(const Arg *);
} ConfigFunc;

/* What the bindings refer to: dwm's functions, and the facts from config.h. */
typedef struct {
	const ConfigFunc *funcs;
	size_t nfuncs;
	const Layout *layouts;
	size_t nlayouts;
	unsigned int ntags;
	unsigned int modkey;
	/* The keys used when no hotkeys.toml loads: a terminal and quit. */
	const Key *emergencykeys;
	size_t nemergencykeys;
	/* Whether X can use a color as themes.toml writes it. */
	int (*validcolor)(const char *name);
} ConfigEnv;

/* The longest color dwm takes, with its NUL: names are up to about 20
 * characters. */
#define CONFIG_COLOR_MAX 64

/* themes.toml's active theme, for dwm.c to apply. */
typedef struct {
	char colors[2][3][CONFIG_COLOR_MAX]; /* [SchemeNorm, SchemeSel][fg, bg, border] */
	long borderpx;          /* at 96 dpi; -1 when themes.toml does not set it */
	/* Floating-window title strips (#496): 0 or 1, and a tag mask; -1 when
	 * the value in themes.toml is invalid, so the last valid one is kept.
	 * Absent, they are 0 (off) and every tag. */
	int titlebars;
	long titlebartags;
} ConfigTheme;

/* What runtime_config_poll found. */
#define CONFIG_RELOAD 1     /* a config file changed */
#define CONFIG_THEMES 2     /* themes.toml among them */

/* The bindings and rules in use; empty until the first runtime_config_load. */
extern const Key    *rt_keys;
extern int           rt_nkeys;
extern const Button *rt_buttons;
extern int           rt_nbuttons;
extern const Rule   *rt_rules;
extern int           rt_nrules;

/* layout.toml (#479): the saved master size, master count and tile gap for
 * one tag of one monitor. A value of -1 is not set (the default applies). */
typedef struct {
	int monitor; /* logical index, as _DWM_SELECTED_MONITOR */
	int tag;     /* 1-9 */
	int mfact;   /* master size in percent, 5-95 */
	int nmaster; /* master count, 0-20 */
	int gap;     /* tile gap in pixels, 0-64 */
} LayoutSetting;
extern const LayoutSetting *rt_layouts;
extern int                  rt_nlayouts;
/* Changes only when the saved values do, so dwm re-applies them then and not
 * on every reload (a hotkeys.toml edit keeps a live master-size tweak). */
extern unsigned int         rt_layouts_generation;

/* Finds the user and default config directories and starts the inotify
 * watches. XDG_CONFIG_HOME must already be absolute: dwm.c sets it. */
void runtime_config_setup(const ConfigEnv *env);
/* Loads the runtime files. Returns 1 and fills *theme when themes.toml loaded. */
int runtime_config_load(ConfigTheme *theme);
/* The inotify descriptor for select(), or -1. */
int runtime_config_fd(void);
/* Reads the pending inotify events: CONFIG_RELOAD and CONFIG_THEMES, or 0. */
int runtime_config_poll(void);
/* Async-signal-safe: asks for a reload (SIGUSR1). */
void runtime_config_mark_reload_pending(void);
/* Returns 1 once after runtime_config_mark_reload_pending. */
int runtime_config_take_pending(void);
