#!/bin/sh
# Cross-script invariants for the shell helpers: the ones that are shared, and
# the ones that must not drift back apart.

set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

make_workspace

# ── Atomic replacement ───────────────────────────────────────────────────
#
# Plain `mv -f src dst` moves *into* dst when dst has become a directory,
# leaving the real target untouched and the caller none the wiser. Every
# replace-a-file-in-place site must say -T (or --no-target-directory), which is
# what makes mv refuse rather than descend.
unsafe=$work/unsafe-mv
grep -rn 'mv -f ' "$repo/scripts" "$repo/install.sh" 2>/dev/null |
	grep -v -- '--no-target-directory' >"$unsafe" || true
if [ -s "$unsafe" ]; then
	printf '%s: these sites replace a file with a bare mv -f:\n' "$test_name" >&2
	sed 's/^/  /' "$unsafe" >&2
	printf 'Use mv -fT so mv refuses when the destination is a directory.\n' >&2
	exit 1
fi

# The guard is only meaningful while such sites still exist.
safe=$work/safe-mv
grep -rn 'mv -fT \|mv -f --no-target-directory' "$repo/scripts" >"$safe" || true
[ "$(wc -l <"$safe")" -ge 20 ] ||
	fail "expected the atomic-replace idiom across scripts/, found $(wc -l <"$safe") sites"

# ── The behaviour that flag buys ─────────────────────────────────────────
#
# Asserted against real mv rather than assumed, since the whole point is what
# the tool does when the destination is a directory.
printf 'payload\n' >"$work/source"
mkdir -p "$work/destination"
if mv -fT "$work/source" "$work/destination" 2>/dev/null; then
	fail 'mv -fT overwrote a directory destination'
fi
assert_file "$work/source" 'mv -fT left the source in place'
assert_no_file "$work/destination/source" 'mv -fT did not move into the directory'

# And that the bare form really does descend, so the guard above is not
# protecting against an imaginary failure.
mv -f "$work/source" "$work/destination"
assert_file "$work/destination/source" 'bare mv -f moves into a directory'

# ── Sourced helpers travel with their callers ────────────────────────────
#
# A helper is looked up in $lyona_lib (beside the caller in a checkout,
# PREFIX/lib/lyona once installed; Sync Sprint 12 S12-13), so a script that
# sources one and is installed without it does not run at all -- it fails at
# load, before any argument handling. Anything installed onto PATH must bring
# its helpers, and they must be installed as libraries, not as commands.
make_list() {
	make -s -C "$repo" --no-print-directory \
		--eval="test-print-list: ; @printf '%s\\n' \$($1)" test-print-list
}
installed=$work/installed
libraries=$work/libraries
make_list INSTALL_COMMANDS >"$installed"
make_list INSTALL_LIBS >"$libraries"
[ -s "$installed" ] || fail 'could not read INSTALL_COMMANDS from the Makefile'
[ -s "$libraries" ] || fail 'could not read INSTALL_LIBS from the Makefile'

for script in "$repo"/scripts/*; do
	[ -f "$script" ] || continue
	name=scripts/$(basename "$script")
	grep -Fqx "$name" "$installed" || continue
	# shellcheck disable=SC2016 # the $ is literal source text, not an expansion
	sed -n -E 's#^[[:space:]]*(\.|source) "\$lyona_lib/([A-Za-z0-9_.-]*)".*#\2#p' "$script" |
		while IFS= read -r helper; do
			[ -n "$helper" ] || continue
			[ -f "$repo/scripts/$helper" ] ||
				fail "$name sources scripts/$helper, which does not exist"
			grep -Fqx "scripts/$helper" "$libraries" ||
				fail "$name is installed but scripts/$helper is not in INSTALL_LIBS; it would fail at load"
		done
	# The old form looked beside $0, which an install no longer satisfies.
	# shellcheck disable=SC2016 # the $ is literal source text, not an expansion
	if grep -Eq '^[[:space:]]*(\.|source) "\$(script_dir|SCRIPT_DIR)/[A-Za-z0-9_.-]+\.sh"' "$script"; then
		fail "$name sources a helper beside itself; use \$lyona_lib"
	fi
done
while IFS= read -r library; do
	! grep -Fqx "$library" "$installed" ||
		fail "$library is in both INSTALL_COMMANDS and INSTALL_LIBS"
done <"$libraries"

# Vacuity check: at least one script really does source a helper this way.
# shellcheck disable=SC2016 # the $ is literal source text, not an expansion
sourcing=$(grep -El '^[[:space:]]*(\.|source) "\$lyona_lib/' "$repo"/scripts/* 2>/dev/null | wc -l)
[ "$sourcing" -ge 1 ] ||
	fail 'no script sources a helper through lyona_lib; the check above proves nothing'

# ── Path safety is defined once ──────────────────────────────────────────
#
# These had drifted into a gradient like the mv one. dwm-settings-font's
# valid_absolute_path accepted tabs and ../ traversal while validating HOME
# and the XDG directories; the other two copies rejected both for the same
# class of input. The shared helper is the strict form.
for helper in valid_absolute_path path_has_no_symlink_components \
	existing_path_chain_is_safe directory_path_ready ensure_owned_directory; do
	assert_contains "$repo/scripts/dwm-paths.sh" "$helper() {"
	duplicate=$(grep -l "^$helper() {" "$repo"/scripts/* 2>/dev/null |
		grep -v 'dwm-paths.sh' || true)
	if [ -n "$duplicate" ]; then
		printf '%s: %s is defined outside dwm-paths.sh:\n' "$test_name" "$helper" >&2
		printf '%s\n' "$duplicate" | sed 's/^/  /' >&2
		exit 1
	fi
done

# And the strictness is real, not just written down: run the shipped script
# against a traversal path and require it to refuse.
probe_home=$work/probe/home
mkdir -p "$probe_home/.config" "$probe_home/.local/state"
if HOME=$probe_home XDG_CONFIG_HOME=$probe_home/.config \
	XDG_STATE_HOME=$probe_home/../home/.local/state \
	"$repo/scripts/dwm-settings-font" status >/dev/null 2>&1; then
	fail 'dwm-settings-font accepted an XDG path with a traversal component'
fi
HOME=$probe_home XDG_CONFIG_HOME=$probe_home/.config \
	XDG_STATE_HOME=$probe_home/.local/state \
	"$repo/scripts/dwm-settings-font" status >/dev/null 2>&1 ||
	fail 'dwm-settings-font rejected clean XDG paths'

# ── The udev watcher is defined once ─────────────────────────────────────
for helper in simple_watch_identity_is_live \
	simple_watch_capture_child simple_watch_cleanup simple_watch_events; do
	assert_contains "$repo/scripts/dwm-simple-watch.sh" "$helper() {"
	duplicate=$(grep -l "^$helper() {" "$repo"/scripts/* 2>/dev/null |
		grep -v 'dwm-simple-watch.sh' || true)
	if [ -n "$duplicate" ]; then
		printf '%s: %s is defined outside dwm-simple-watch.sh:\n' "$test_name" "$helper" >&2
		printf '%s\n' "$duplicate" | sed 's/^/  /' >&2
		exit 1
	fi
done
# The subsystem is the parameter that made one watcher serve both.
assert_contains "$repo/scripts/dwm-settings-display" 'simple_watch_events drm display'
assert_contains "$repo/scripts/dwm-settings-input" 'simple_watch_events input input'

# ── Process identity comes from one place (#277) ─────────────────────────
#
# dwm-proc.sh is the only shell code that reads /proc/PID/stat: a copy that
# split the whole line (awk's $22) took the wrong field for a command name with
# a space in it, and a fix to one copy never reached the others.
# shellcheck disable=SC2016 # the $ is a pattern for source text, not an expansion
proc_inline=$(grep -nE '/proc/(\$[{]?[A-Za-z_0-9]+[}]?|[0-9]+|self)/stat\b|\$22\b' \
	"$repo"/scripts/* "$repo/install.sh" "$repo"/archiso/airootfs/root/*.sh 2>/dev/null |
	grep -vE '^[^:]*/scripts/dwm-proc\.sh:' |
	while IFS= read -r line; do
		# Python reads /proc its own way; only shell code is held to this.
		head -n 1 "${line%%:*}" | grep -q python || printf '%s\n' "$line"
	done || true)
if [ -n "$proc_inline" ]; then
	printf '%s: /proc/PID/stat read outside dwm-proc.sh:\n%s\n' "$test_name" "$proc_inline" >&2
	exit 1
fi
# A command name with spaces and a ")" still gives the right fields, in sh and
# in Bash alike.
proc_dir=$(mktemp -d "${DWM_TEST_TMP_ROOT:-${TMPDIR:-/tmp}}/proc-test.XXXXXX")
cp "$(command -v sleep)" "$proc_dir/a b) c"
"$proc_dir/a b) c" 30 &
proc_pid=$!
proc_expected=
for _ in 1 2 3 4 5 6 7 8 9 10; do
	proc_expected=$(python3 -c 'import sys; print(open("/proc/%s/stat" % sys.argv[1]).read().rsplit(")", 1)[1].split()[19])' "$proc_pid" 2>/dev/null) && break
	sleep 0.05
done
for proc_shell in sh bash; do
	# shellcheck disable=SC2016 # expanded by the inner shell
	proc_result=$("$proc_shell" -c '. "$1"; proc_starttime "$2"; proc_identity_live "$2" "$3" && echo live
		proc_identity_live "$2" 1 && echo wrong; proc_stat self && [ "$proc_pid" = "$$" ] && echo self' \
		sh "$repo/scripts/dwm-proc.sh" "$proc_pid" "$proc_expected")
	[ "$proc_result" = "$proc_expected
live
self" ] || {
		kill "$proc_pid" 2>/dev/null || :
		rm -rf -- "$proc_dir"
		fail "dwm-proc.sh in $proc_shell gave '$proc_result' for a name with spaces, expected start $proc_expected"
	}
done
kill "$proc_pid" 2>/dev/null || :
wait "$proc_pid" 2>/dev/null || :
rm -rf -- "$proc_dir"
# shellcheck disable=SC2016 # expanded by the inner shell
if sh -c '. "$1"; proc_alive 999999999 || proc_alive abc || proc_alive ""' sh "$repo/scripts/dwm-proc.sh"; then
	fail 'dwm-proc.sh counts a missing or malformed PID as running'
fi

# ── The preview primitives come from one place (#277) ────────────────────
#
# The lock, token, clock and atomic-exchange probe live in dwm-preview-core.sh;
# each Settings helper keeps only its own state machine on top of them.
for preview_core_user in dwm-preview.sh dwm-settings-wallpaper dwm-settings-theme \
	dwm-settings-display dwm-settings-input; do
	# shellcheck disable=SC2016 # the literal source line
	grep -Fq '. "$lyona_lib/dwm-preview-core.sh"' "$repo/scripts/$preview_core_user" ||
		fail "$preview_core_user does not use dwm-preview-core.sh"
done
# Every helper Settings or the shell writes user state through, by name and by
# the marker line, not only those named dwm-settings-* (#531): a lock copied
# into dwm-layout-settings or dwm-clipboard-history passed unseen.
settings_writers=$(grep -l '^# lyona-settings-writer:' "$repo"/scripts/* 2>/dev/null || true)
for writer in dwm-layout-settings dwm-clipboard-history dwm-panel-settings \
	dwm-accessibility-settings dwm-blank-watch dwm-lid-watch; do
	printf '%s\n' "$settings_writers" | grep -Fqx "$repo/scripts/$writer" ||
		fail "$writer lost its lyona-settings-writer marker"
done
# One path a line, read whole, so a checkout path with spaces stays one.
while IFS= read -r writer; do
	[ -n "$writer" ] || continue
	# shellcheck disable=SC2016 # the literal source line
	grep -Fq '. "$lyona_lib/dwm-preview-core.sh"' "$writer" ||
		fail "${writer##*/} is a settings writer but does not use dwm-preview-core.sh"
done <<WRITERS
$settings_writers
WRITERS
# shellcheck disable=SC2016 # the $ is a pattern for source text
preview_copies=$({
	printf '%s\n' "$repo/scripts/dwm-preview.sh" "$repo"/scripts/dwm-settings-*
	printf '%s\n' "$settings_writers"
} | grep -v '^$' | xargs -d '\n' grep -HnE 'flock (-[nwx]|[0-9])|mktemp.*exchange-[ab]|read -r uptime|\[A-Za-z0-9\]\[A-Za-z0-9\._-\]\{0,[0-9]+\}\$' 2>/dev/null |
	grep -v 'dwm-settings-display:.*\$1 != \*\.\.\*' || true)
if [ -n "$preview_copies" ]; then
	printf '%s: a preview primitive copied outside dwm-preview-core.sh:\n%s\n' "$test_name" "$preview_copies" >&2
	exit 1
fi
# The lock: refused when it is a symbolic link or has a second hard link, and
# a second holder waits, or gives up after WAIT.
lock_dir=$(mktemp -d "${DWM_TEST_TMP_ROOT:-${TMPDIR:-/tmp}}/preview-lock.XXXXXX")
# shellcheck disable=SC2016 # expanded by the inner shell
lock_try='lyona_lib=$1; . "$lyona_lib/dwm-preview-core.sh"; status=0; preview_lock "$2" 9 "$3" || status=$?; echo "$status"'
ln -s "$lock_dir/elsewhere" "$lock_dir/link.lock"
: >"$lock_dir/hard.lock"
ln "$lock_dir/hard.lock" "$lock_dir/hard2.lock"
for lock_case in 'link.lock 2' 'hard.lock 2' 'fresh.lock 0'; do
	lock_got=$(bash -c "$lock_try" sh "$repo/scripts" "$lock_dir/${lock_case% *}" 1)
	[ "$lock_got" = "${lock_case#* }" ] || {
		rm -rf -- "$lock_dir"
		fail "preview_lock on ${lock_case% *} gave $lock_got, expected ${lock_case#* }"
	}
done
[ "$(stat -c %a "$lock_dir/fresh.lock")" = 600 ] || fail 'preview_lock made a lock that is not private'
flock "$lock_dir/fresh.lock" sleep 3 &
lock_holder=$!
sleep 0.3
lock_got=$(bash -c "$lock_try" sh "$repo/scripts" "$lock_dir/fresh.lock" 0)
kill "$lock_holder" 2>/dev/null || :
wait "$lock_holder" 2>/dev/null || :
rm -rf -- "$lock_dir"
[ "$lock_got" = 1 ] || fail "preview_lock on a held lock gave $lock_got, expected 1"
# shellcheck disable=SC2016 # expanded by the inner shell
token_result=$(bash -c 'lyona_lib=$1; . "$lyona_lib/dwm-preview-core.sh"
	for token in ok-1.2_3 "" -lead "a b" "$(printf "%065d" 0)"; do preview_valid_token "$token" && printf "y" || printf "n"; done
	preview_valid_token "$(printf "%096d" 0)" 96 && printf "y"' sh "$repo/scripts")
[ "$token_result" = ynnnny ] || fail "preview_valid_token gave $token_result, expected ynnnny"

# ── XDG directories come from one place ──────────────────────────────────
#
# Sync Sprint 12 S12-14: dwm-xdg.sh holds the rule (an absolute value, else the
# fallback under HOME). The exceptions each say why: dwm-system-health's deny
# list must never fail, lyona-install-verify.sh falls back under USER_HOME and
# refuses relative values, three one-variable wrappers stay inline, and
# hotkeys-migrations is data: the old default bindings, quoted as they shipped.
xdg_inline=$(grep -nE '\$\{XDG_(CONFIG|DATA|STATE|CACHE)_HOME:[-+]|case \$\{XDG_(CONFIG|DATA|STATE|CACHE)_HOME' \
	"$repo"/scripts/* 2>/dev/null |
	grep -vE '^[^:]*/scripts/(dwm-xdg\.sh|dwm-system-health|lyona-install-verify\.sh|dwm-controlcenter|dwm-keybinds|dwm-settings|hotkeys-migrations):' || true)
if [ -n "$xdg_inline" ]; then
	printf '%s: XDG directories computed outside dwm-xdg.sh:\n%s\n' "$test_name" "$xdg_inline" >&2
	exit 1
fi
# shellcheck disable=SC2016 # expanded by the inner shell
xdg_result=$(env -i HOME=/h XDG_CONFIG_HOME=relative XDG_DATA_HOME=/d /bin/sh -c \
	'. "$1"; lyona_xdg_dirs; printf "%s %s %s %s" "$config_home" "$data_home" "$state_home" "$cache_home"' \
	sh "$repo/scripts/dwm-xdg.sh")
[ "$xdg_result" = '/h/.config /d /h/.local/state /h/.cache' ] ||
	fail "lyona_xdg_dirs gave '$xdg_result'; a relative value must fall back"
# shellcheck disable=SC2016 # expanded by the inner shell
xdg_result=$(env -i /bin/sh -c '. "$1"; lyona_xdg_dirs lenient; printf "[%s]" "$config_home"' \
	sh "$repo/scripts/dwm-xdg.sh")
[ "$xdg_result" = '[]' ] || fail "lyona_xdg_dirs lenient without HOME gave $xdg_result"
# shellcheck disable=SC2016 # expanded by the inner shell
if env -i /bin/sh -c '. "$1"; lyona_xdg_dirs; exit 0' sh "$repo/scripts/dwm-xdg.sh" 2>/dev/null; then
	fail 'lyona_xdg_dirs without HOME did not fail'
fi

# ── The trust checks are defined once ────────────────────────────────────
#
# Sync Sprint 12 S12-14 (D-21): dwm-trust.sh holds trusted_parent_chain and
# trusted_file. The two root helpers source nothing at run time, so each keeps a
# verbatim copy between its BEGIN and END markers, which must equal the
# library's functions exactly.
trust_lib=$repo/scripts/dwm-trust.sh
sed -n "/^# Every directory from PATH's parent up to/,\$p" "$trust_lib" >"$work/trust-lib"
[ -s "$work/trust-lib" ] || fail 'could not read the functions from dwm-trust.sh'
for root_helper in lyona-update-root dwm-settings-display-root dwm-system-health-root dwm-settings-fingerprint-root; do
	sed -n '/^# BEGIN dwm-trust.sh/,/^# END dwm-trust.sh$/p' "$repo/scripts/$root_helper" |
		sed '1,/^# tests\/test-shell-contracts.sh fails if this copy differs/d; $d' >"$work/trust-copy"
	cmp -s "$work/trust-lib" "$work/trust-copy" || {
		printf '%s: %s trust checks differ from dwm-trust.sh:\n' "$test_name" "$root_helper" >&2
		diff "$work/trust-lib" "$work/trust-copy" >&2 || true
		exit 1
	}
done
# GHSA-c897-2mjw-fwhh: the tools the root helpers run as root are held to D-21
# too. dwm-display-setup sources nothing; every library dwm-system-health
# sources, the wrapper checks with trusted_file before running it, and the two
# lists must match. The display wrapper gives the tool root's own HOME.
if grep -Eq '^[[:space:]]*(\.|source)[[:space:]]' "$repo/scripts/dwm-display-setup"; then
	fail 'dwm-display-setup, run as root by dwm-settings-display-root, sources a file'
fi
# shellcheck disable=SC2016 # matching the literal source text
health_sources=$(sed -n 's|^\. "$lyona_lib/\([A-Za-z0-9_.-]*\)"$|\1|p' "$repo/scripts/dwm-system-health" | sort)
health_checked=$(sed -n 's|^for health_library in \(.*\); do$|\1|p' "$repo/scripts/dwm-system-health-root" | tr ' ' '\n' | sort)
[ -n "$health_sources" ] || fail 'could not read what dwm-system-health sources'
[ "$health_sources" = "$health_checked" ] ||
	fail "dwm-system-health sources [$(echo "$health_sources" | tr '\n' ' ')] but its root wrapper checks [$(echo "$health_checked" | tr '\n' ' ')]"
# shellcheck disable=SC2016
grep -Fq 'env -i PATH=/usr/bin:/bin HOME=/root DISPLAY="$display" XAUTHORITY="$copy"' "$repo/scripts/dwm-settings-display-root" ||
	fail 'dwm-settings-display-root does not run the setup with root'"'"'s HOME and its own Xauthority copy'
# shellcheck disable=SC2016
if grep -q 'HOME="$home"' "$repo/scripts/dwm-settings-display-root"; then
	fail 'dwm-settings-display-root still gives the setup the user'"'"'s HOME'
fi

# What a root helper reads as another user goes through a pipe to root's own
# cat: with "runuser ... cat >FILE" that user's process holds root's file open
# for writing, past the check made on it.
copies=0
for root_helper in lyona-update-root dwm-settings-display-root dwm-system-health-root dwm-settings-fingerprint-root; do
	grep -E '(runuser|setpriv).* cat -- ' "$repo/scripts/$root_helper" >"$work/user-reads" || continue
	copies=$((copies + $(wc -l <"$work/user-reads")))
	if grep -Ev '\| cat >"' "$work/user-reads"; then
		fail "$root_helper gives another user's process a file of root's to write"
	fi
done
[ "$copies" -ge 5 ] || fail "only $copies reads as another user were found in the root helpers (the extraction missed them)"

# Sync Sprint 16 R16-46: one root-helper lookup, in the installed prefix only.
# No script lists other prefixes, and the lookup derives PREFIX/libexec/lyona
# from the caller's PREFIX/bin, or from the installed command on PATH when run
# from a checkout (trusted_file stubbed: the path is what is checked here).
stray=$(grep -ln '/usr/local/libexec/lyona/\|/usr/libexec/lyona/' "$repo"/scripts/* 2>/dev/null || true)
[ -z "$stray" ] || fail "root helpers are looked up outside dwm-trust.sh: $stray"
mkdir -p "$work/prefix/bin" "$work/onpath/bin"
: >"$work/onpath/bin/lyona-update"
chmod +x "$work/onpath/bin/lyona-update"
# shellcheck disable=SC2016 # expanded by the inner shell
lookup='. "$0"; trusted_file() { [ "$1" = "$EXPECT" ]; }; trusted_root_helper_path "$@"'
# The test run sets LYONA_NO_TRUSTED_HELPERS (#368); these checks are of the
# lookup itself.
unset LYONA_NO_TRUSTED_HELPERS
got=$(EXPECT="$work/prefix/libexec/lyona/lyona-update-root" sh -c "$lookup" "$trust_lib" \
	lyona-update-root "$work/prefix/bin/lyona-update" lyona-update) || fail 'the installed lookup failed'
[ "$got" = "$work/prefix/libexec/lyona/lyona-update-root" ] || fail "the installed lookup gave: $got"
got=$(PATH="$work/onpath/bin:$PATH" EXPECT="$work/onpath/libexec/lyona/lyona-update-root" sh -c "$lookup" \
	"$trust_lib" lyona-update-root "$repo/scripts/lyona-update" lyona-update) || fail 'the checkout lookup failed'
[ "$got" = "$work/onpath/libexec/lyona/lyona-update-root" ] || fail "the checkout lookup gave: $got"
if PATH="$repo/scripts:/usr/bin:/bin" EXPECT=x sh -c "$lookup" "$trust_lib" \
	lyona-update-root "$repo/scripts/lyona-update" lyona-update >/dev/null; then
	fail 'a checkout with no installed lyona found a root helper'
fi
# LYONA_NO_TRUSTED_HELPERS refuses even a helper that would pass (#368).
if LYONA_NO_TRUSTED_HELPERS=1 EXPECT="$work/prefix/libexec/lyona/lyona-update-root" sh -c "$lookup" "$trust_lib" \
	lyona-update-root "$work/prefix/bin/lyona-update" lyona-update >/dev/null; then
	fail 'LYONA_NO_TRUSTED_HELPERS did not stop the root helper lookup'
fi
for helper in trusted_parent_chain trusted_file; do
	duplicate=$(grep -l "^$helper() {" "$repo"/scripts/* 2>/dev/null |
		grep -vE '/(dwm-trust\.sh|lyona-update-root|dwm-settings-display-root|dwm-system-health-root|dwm-settings-fingerprint-root)$' || true)
	if [ -n "$duplicate" ]; then
		printf '%s: %s is defined outside dwm-trust.sh:\n%s\n' "$test_name" "$helper" "$duplicate" >&2
		exit 1
	fi
done

# ── One preview state machine for font and toolkit ───────────────────────
#
# Sync Sprint 12 S12-14: dwm-preview.sh holds the lock, token, watchdog, expiry
# and atomic-exchange machinery the two helpers share; neither may define its
# own copy. (Other helpers have different machines, some with the same names.)
grep -oE '^[a-z_]+\(\) \{' "$repo/scripts/dwm-preview.sh" | sed 's/() {$//' >"$work/preview-functions"
[ "$(wc -l <"$work/preview-functions")" -ge 30 ] || fail 'could not read dwm-preview.sh functions'
for preview_helper in dwm-settings-font dwm-settings-toolkit; do
	while IFS= read -r preview_function; do
		! grep -q "^$preview_function() {" "$repo/scripts/$preview_helper" ||
			fail "$preview_helper defines $preview_function, which dwm-preview.sh holds"
	done <"$work/preview-functions"
	# shellcheck disable=SC2016 # the $ is literal source text, not an expansion
	grep -Fq '. "$lyona_lib/dwm-preview.sh"' "$repo/scripts/$preview_helper" ||
		fail "$preview_helper does not source dwm-preview.sh"
done

# Sync Sprint 12 S12-16: the product shell's settings IPC target has only the
# commands dwm-settings and the command menu use. The tests' getters and
# drivers are on settingsTest, which shell.qml creates only under
# LYONA_SHELL_TEST_IPC=1.
shell_qml=$repo/config/quickshell/shell.qml
settings_functions=$(awk '
	/^    IpcHandler \{$/ { handler = 1; target = ""; next }
	handler && /^        target: / { target = $2 }
	handler && target == "\"settings\"" && /^        function / {
		sub(/^        function /, ""); sub(/\(.*/, ""); print
	}
	/^    }$/ { handler = 0 }
' "$shell_qml" | LC_ALL=C sort | tr '\n' ' ')
[ "$settings_functions" = "close open refresh select status toggle " ] ||
	fail "the settings IPC target has: $settings_functions(only the six product commands belong there)"
case_line=$(grep -E '^open \| close \| toggle \| refresh \| status\) ;;$' "$repo/scripts/dwm-settings" || true)
[ -n "$case_line" ] || fail 'dwm-settings accepts commands other than open, close, toggle, refresh and status'
menu_actions=$(grep -oE '"target": "settings", "action": "[a-z]+"' \
	"$repo/config/quickshell/launcher/CommandMenuCatalog.js" | sed 's/.*"action": "//; s/"$//' | LC_ALL=C sort -u | tr '\n' ' ')
[ "$menu_actions" = "open select " ] ||
	fail "the command menu calls settings actions: $menu_actions"
grep -Fq 'active: Quickshell.env("LYONA_SHELL_TEST_IPC") === "1"' "$shell_qml" ||
	fail 'shell.qml does not gate SettingsTestIpc on LYONA_SHELL_TEST_IPC'
grep -Fqx '        target: "settingsTest"' "$repo/config/quickshell/settings/SettingsTestIpc.qml" ||
	fail 'SettingsTestIpc.qml is not the settingsTest target'
! grep -rn 'LYONA_SHELL_TEST_IPC' "$repo/scripts" "$repo/config" "$repo/install.sh" "$repo/archiso" 2>/dev/null |
	grep -v 'config/quickshell/shell.qml' | grep -v 'config/quickshell/settings/SettingsTestIpc.qml' | grep -q . ||
	fail 'something outside the shell and the tests sets or reads LYONA_SHELL_TEST_IPC'

# Sync Sprint 12 S12-17: a document the code or the user-facing docs cite must
# exist, or, once retired, be cited as a `git show` argument naming a commit
# that holds it: <commit>:docs/<name>.md (docs/sprints/UPSTREAM-SYNC.md, "Retired plan
# documents"). The commit form is checked only in a git checkout with its
# history: a shallow clone does not hold the older commits.
in_git=0
git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 && in_git=1
[ "$in_git" = 0 ] || [ "$(git -C "$repo" rev-parse --is-shallow-repository)" = false ] || in_git=0
# Every source must exist: a moved one would otherwise drop out of the check
# without a word (#518).
doc_sources='scripts config tests archiso install.sh Makefile README.md SPEC.md
	.github/AGENTS.md CONTRIBUTING.md SECURITY.md docs/src docs/RELEASING.md
	docs/sprints/UPSTREAM-SYNC.md docs/P6-SYSTEM-MANAGEMENT.md'
for source in $doc_sources; do
	[ -e "$repo/$source" ] || fail "$source is a cited-document source but does not exist"
done
# shellcheck disable=SC2086 # the list splits on whitespace, by design
doc_refs=$(cd "$repo" && grep -rIhoE '([0-9a-f]{7,40}:)?docs/[A-Za-z0-9_./-]+\.md' \
	$doc_sources | sort -u)
printf '%s\n' "$doc_refs" >"$work/doc-refs"
while IFS= read -r reference; do
	[ -n "$reference" ] || continue
	case $reference in
	*:docs/*)
		[ "$in_git" = 0 ] || git -C "$repo" cat-file -e "$reference" 2>/dev/null ||
			fail "$reference: that commit does not hold that document"
		;;
	*)
		[ -e "$repo/$reference" ] ||
			fail "$reference is cited but does not exist; cite a retired one as <commit>:$reference"
		;;
	esac
done <"$work/doc-refs"

# Sync Sprint 12 S12-21: a test stages a helper with stage_helpers (tests/lib.sh),
# which brings every library it sources. A cp or install that names a library
# itself is a hand-written list that goes stale when a helper gains one. A
# command continued over several lines is read as one.
hand_copies=$(for test_file in "$repo"/tests/*.sh "$repo"/tests/*.py; do
	[ "${test_file##*/}" != lib.sh ] || continue
	awk -v file="${test_file##*/}" '
		{ line = $0 }
		joined != "" { line = joined " " line; joined = "" }
		/\\$/ { joined = substr(line, 1, length(line) - 1); next }
		line ~ /^[[:space:]]*(cp|install)[[:space:]]/ && line ~ /scripts\/(dwm|lyona)-[a-z0-9-]+\.sh/ {
			print file ": " substr(line, 1, 120)
		}
	' "$test_file"
done)
[ -z "$hand_copies" ] ||
	fail "tests copy libraries by name; use stage_helpers (tests/lib.sh): $hand_copies"

printf '%s\n' 'Shell contracts: PASS'
