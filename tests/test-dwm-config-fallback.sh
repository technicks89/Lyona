#!/bin/sh

set -eu

# Sync Sprint 12 S12-04: dwm always starts with working keys, and a config file
# cannot hang it. For each kind of unusable ~/.config/lyona/hotkeys.toml, a fresh
# dwm on an isolated Xvfb must fall back to the shipped default (Super+2 switches
# to the second tag), report it once through a captured notify-send, and quit
# promptly on SIGUSR2. With no usable default either, the built-in emergency keys
# still quit dwm.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

for cmd in Xvfb xprop xdotool; do
	command -v "$cmd" >/dev/null 2>&1 || {
		printf 'SKIP: %s is unavailable\n' "$cmd"
		exit 77
	}
done
[ -x "$repo/dwm" ] || {
	printf 'SKIP: dwm is not built (run make all)\n'
	exit 77
}

work=$(mktemp -d "${DWM_TEST_TMP_ROOT:-${TMPDIR:-/tmp}}/dwm-config-fallback.XXXXXX")
dwm_pid=
xvfb_pid=
cleanup() {
	[ -z "$dwm_pid" ] || kill "$dwm_pid" 2>/dev/null || :
	[ -z "$xvfb_pid" ] || kill "$xvfb_pid" 2>/dev/null || :
	rm -rf "$work"
}
trap cleanup EXIT HUP INT TERM

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	[ ! -f "$work/dwm.log" ] || tail -20 "$work/dwm.log" >&2
	[ ! -s "$work/xvfb.log" ] || tail -20 "$work/xvfb.log" >&2
	exit 1
}

# Xvfb picks a free display, so this never lands on another test's server, and
# -noreset keeps it from resetting, and refusing connections, each time the
# dwm under test exits and the next one starts.
Xvfb -displayfd 3 -noreset -screen 0 1024x768x24 -nolisten tcp \
	3>"$work/display" >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
i=0
while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
display_number=$(sed -n '1p' "$work/display")
case $display_number in
'' | *[!0-9]*) fail "Xvfb did not report a display: $(cat "$work/xvfb.log")" ;;
esac
display=:$display_number
i=0
until DISPLAY=$display xprop -root >/dev/null 2>&1; do
	i=$((i + 1))
	[ "$i" -lt 100 ] || fail 'Xvfb did not start'
	sleep 0.05
done
# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
lyona_xvfb_match_screen "$display"

home=$work/home
user_hotkeys=$home/.config/lyona/hotkeys.toml
# dwm finds the shipped defaults beside its executable, in PREFIX/share/lyona
# (Sync Sprint 12 S12-13), so it runs from an installed layout whose defaults
# the emergency case below can take away.
prefix=$work/prefix
default_dir=$prefix/share/lyona/config
mkdir -p "$work/bin" "$(dirname "$user_hotkeys")" "$prefix/bin"
cp "$repo/dwm" "$prefix/bin/dwm"
cat >"$work/bin/notify-send" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${DWM_TEST_NOTIFICATION_LOG:?}"
EOF
chmod 755 "$work/bin/notify-send"

seed_defaults() {
	rm -rf "$default_dir"
	mkdir -p "$default_dir"
	cp "$repo/config/hotkeys.toml" "$repo/config/themes.toml" "$repo/config/window-rules.toml" "$default_dir/"
}

current_desktop() {
	DISPLAY=$display xprop -root _NET_CURRENT_DESKTOP 2>/dev/null | sed -n 's/.*= //p'
}

start_dwm() {
	: >"$work/notifications.log"
	# The server outlives each dwm (-noreset): drop the last one's desktop, so
	# the wait below sees this dwm's.
	DISPLAY=$display xprop -root -remove _NET_CURRENT_DESKTOP 2>/dev/null || :
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
		PATH="$work/bin:$PATH" DWM_TEST_NOTIFICATION_LOG="$work/notifications.log" \
		"$prefix/bin/dwm" >"$work/dwm.log" 2>&1 &
	dwm_pid=$!
	i=0
	until [ "$(current_desktop)" = 0 ]; do
		i=$((i + 1))
		[ "$i" -lt 100 ] || fail "dwm did not start ($1)"
		kill -0 "$dwm_pid" 2>/dev/null || fail "dwm exited at startup ($1)"
		sleep 0.05
	done
}

wait_exit() { # LABEL: dwm must be gone within 5 s
	i=0
	while kill -0 "$dwm_pid" 2>/dev/null; do
		i=$((i + 1))
		[ "$i" -lt 100 ] || fail "dwm did not exit ($1)"
		sleep 0.05
	done
	wait "$dwm_pid" 2>/dev/null || :
	dwm_pid=
}

# dwm publishes _NET_CURRENT_DESKTOP before it loads the config and grabs the
# keys, so start_dwm can return before the grab exists and a single press can be
# lost. Press again every half second while waiting; a binding that is really
# missing still fails after every press.
press_until_desktop() { # KEYS DESKTOP FAILURE-MESSAGE
	i=0
	until [ "$(current_desktop)" = "$2" ]; do
		[ $((i % 10)) != 0 ] || DISPLAY=$display xdotool key "$1"
		i=$((i + 1))
		[ "$i" -lt 100 ] || fail "$3"
		sleep 0.05
	done
}

wait_notification() { # TEXT LABEL: TEXT was notified (after "dwm: bad config hotkeys.toml: ")
	i=0
	until grep -Fxq -- "-u critical dwm: bad config hotkeys.toml: $1" "$work/notifications.log"; do
		i=$((i + 1))
		[ "$i" -lt 100 ] || fail "no '$1' notification ($2): $(cat "$work/notifications.log")"
		sleep 0.05
	done
}

# LABEL [WHY]: the shipped keys work, and the fallback was reported, with why
# the file was refused when dwm could say (#319).
expect_defaults() {
	press_until_desktop Super+2 1 "the shipped keys are not grabbed ($1)"
	if [ -n "${2:-}" ]; then
		wait_notification "invalid config ($2) - loaded defaults" "$1"
	else
		wait_notification 'invalid config - loaded defaults' "$1"
	fi
	kill -USR2 "$dwm_pid"
	wait_exit "$1"
}

seed_defaults

# The defaults come from the installed layout, not the per-user data directory.
start_dwm location
grep -Fqx "dwm: shipped defaults from $default_dir" "$work/dwm.log" ||
	fail "dwm did not take its defaults from $default_dir"
kill -USR2 "$dwm_pid"
wait_exit location
# A checkout build run in place uses the checkout's own config/.
DISPLAY=$display HOME=$home XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
	PATH="$work/bin:$PATH" DWM_TEST_NOTIFICATION_LOG="$work/notifications.log" \
	"$repo/dwm" >"$work/dwm.log" 2>&1 &
dwm_pid=$!
i=0
until grep -Fq 'dwm: shipped defaults from' "$work/dwm.log"; do
	i=$((i + 1))
	[ "$i" -lt 100 ] || fail 'the checkout dwm did not report its defaults'
	sleep 0.05
done
grep -Fqx "dwm: shipped defaults from $(CDPATH='' cd -P -- "$repo" && pwd)/config" "$work/dwm.log" ||
	fail "the checkout dwm did not take its defaults from $repo/config"
kill -USR2 "$dwm_pid"
wait_exit checkout

# A file with more entries than the parser keeps: dwm says so, rather than
# silently dropping the themes at the end (Sync Sprint 12 S12-14).
user_themes=$home/.config/lyona/themes.toml
{
	cat "$repo/config/themes.toml"
	i=0
	while [ "$i" -lt 150 ]; do
		printf '[theme.extra%d]\nnormfgcolor = "#ffffff"\n' "$i"
		i=$((i + 1))
	done
} >"$user_themes"
start_dwm truncated
grep -Fqx "dwm: $user_themes has more than 512 entries; the rest were ignored" "$work/dwm.log" ||
	fail "dwm did not report the truncated $user_themes: $(grep 'entries' "$work/dwm.log")"
kill -USR2 "$dwm_pid"
wait_exit truncated
rm -f "$user_themes"

# An empty file, and one that is only comments, used to leave dwm with no keys.
: >"$user_hotkeys"
start_dwm empty
expect_defaults empty 'nothing in it could be used'

printf '# nothing but comments\n# keys = []\n' >"$user_hotkeys"
start_dwm comments
expect_defaults comments 'nothing in it could be used'

# Entries, but not one binding dwm could grab (and a tag outside 0-8).
printf '[meta]\nversion = 1\ntag_keys = [\n  { key="1", tag=40 },\n]\n' >"$user_hotkeys"
start_dwm unusable
expect_defaults unusable 'nothing in it could be used'

# The only binding is a spawn with nothing to run, which the loader refuses.
printf 'keys = [\n  { mod="SUPER", key="x", func="spawn" },\n]\n' >"$work/spawn-only.toml"
cp "$work/spawn-only.toml" "$user_hotkeys"
start_dwm spawn-only
expect_defaults spawn-only 'nothing in it could be used'

# A live reload to that file keeps the keys already in use, and says so.
cp "$repo/config/hotkeys.toml" "$user_hotkeys"
start_dwm reload-spawn-only
cp "$work/spawn-only.toml" "$user_hotkeys"
kill -USR1 "$dwm_pid"
wait_notification 'invalid config (nothing in it could be used) - kept the previous config' reload-spawn-only
press_until_desktop Super+2 1 'a reload to an unusable file lost the keys in use'
kill -USR2 "$dwm_pid"
wait_exit reload-spawn-only

# #319: a file with a typo loads what it can and says what it could not, where
# only stderr used to. An unknown key name:
printf 'keys = [\n  { mod="SUPER", key="Retrun", func="zoom" },\n]\ntag_keys = [\n  { key="2", tag=1 },\n]\n' \
	>"$user_hotkeys"
start_dwm typo
press_until_desktop Super+2 1 'the good binding beside a typo was not loaded'
wait_notification "1 problem, the rest loaded - unknown key 'Retrun'" typo
grep -Fq 'invalid config' "$work/notifications.log" && fail 'a file that loaded was called invalid'
kill -USR2 "$dwm_pid"
wait_exit typo

# A missing comma: the line is named (and the binding it broke is skipped).
printf 'keys = [\n  { mod="SUPER" key="x", func="zoom" },\n]\ntag_keys = [\n  { key="2", tag=1 },\n]\n' \
	>"$user_hotkeys"
start_dwm missing-comma
press_until_desktop Super+2 1 'the good binding beside a missing comma was not loaded'
wait_notification '2 problems, the rest loaded - line 2 could not be read' missing-comma
kill -USR2 "$dwm_pid"
wait_exit missing-comma

# A file cut off inside its array, as a half-saved edit is: a live reload keeps
# every key in use, not just the part before the cut, and says why.
cp "$repo/config/hotkeys.toml" "$user_hotkeys"
start_dwm reload-cut-off
printf 'keys = [\n  { mod="SUPER", key="F12", func="zoom" },\n' >"$user_hotkeys"
kill -USR1 "$dwm_pid"
wait_notification 'invalid config (line 1: an array is never closed) - kept the previous config' reload-cut-off
press_until_desktop Super+2 1 'a reload to a cut-off file lost the keys in use'
kill -USR2 "$dwm_pid"
wait_exit reload-cut-off

# A device used to hang dwm in the parser (about 54% CPU, no new windows).
rm -f "$user_hotkeys"
ln -s /dev/zero "$user_hotkeys"
start_dwm /dev/zero
expect_defaults /dev/zero

# Over the 1 MiB limit: refused rather than read to the end.
rm -f "$user_hotkeys"
{
	cat "$repo/config/hotkeys.toml"
	head -c 1100000 /dev/zero | tr '\0' '#'
	printf '\n'
} >"$user_hotkeys"
start_dwm oversized
expect_defaults oversized

# A FIFO would block dwm at open.
rm -f "$user_hotkeys"
mkfifo "$user_hotkeys"
start_dwm fifo
expect_defaults fifo
rm -f "$user_hotkeys"

# Sync Sprint 12 S12-05: a window rule with nothing to match (it would apply to
# every window and reset the flags earlier rules set) is skipped; the rest load.
user_rules=$home/.config/lyona/window-rules.toml
printf 'rules = [\n  { isfloating=1 }, # {no match}\n  { class="Gimp", isfloating=true },\n]\n' >"$user_rules"
start_dwm empty-rule
i=0
until grep -Fq 'dwm: loaded 1 window rules from config' "$work/dwm.log"; do
	i=$((i + 1))
	[ "$i" -lt 100 ] || fail "the empty rule was not skipped: $(grep 'window rule' "$work/dwm.log")"
	sleep 0.05
done
grep -Fq 'dwm: rules: rule 1 has no class, instance or title; skipped' "$work/dwm.log" ||
	fail 'dwm did not say it skipped the empty rule'
# And the user is told, not only stderr (#319).
i=0
until grep -Fxq -- '-u critical dwm: bad config window-rules.toml: 1 problem, the rest loaded - rule 1 has no class, instance or title' \
	"$work/notifications.log"; do
	i=$((i + 1))
	[ "$i" -lt 100 ] || fail "the skipped rule was not notified: $(cat "$work/notifications.log")"
	sleep 0.05
done
kill -USR2 "$dwm_pid"
wait_exit empty-rule
rm -f "$user_rules"

# Neither the user's file nor the default loads: the emergency keys still quit.
printf '=\n' >"$user_hotkeys"
rm -rf "$default_dir"
start_dwm emergency
grep -Fq 'no usable hotkeys' "$work/notifications.log" ||
	fail "no emergency-keys notification: $(cat "$work/notifications.log")"
i=0
while kill -0 "$dwm_pid" 2>/dev/null; do
	[ $((i % 10)) != 0 ] || DISPLAY=$display xdotool key Super+shift+q
	i=$((i + 1))
	[ "$i" -lt 100 ] || fail 'the emergency Super+Shift+q did not quit dwm'
	sleep 0.05
done
wait_exit 'emergency Super+Shift+q'
seed_defaults

printf 'dwm config fallback (empty, comments, unusable, spawn-only, reload, typo, missing comma, cut off, /dev/zero, oversized, FIFO, empty rule, emergency keys): PASS\n'
