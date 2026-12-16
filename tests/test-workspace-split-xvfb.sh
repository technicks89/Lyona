#!/bin/sh
set -eu

# Which monitor owns each of the 9 workspaces (#550): an even split, with the
# leftover ones going to the first monitors in logical order, so the main
# monitor never has fewer than another. A real dwm on Xvfb, one screen split
# into 1 to 4 RandR monitors (which Xinerama reports as heads). Each workspace
# is asked for with _NET_CURRENT_DESKTOP; dwm shows it on the monitor that owns
# it, and _DWM_MONITOR_DESKTOPS (X Y W H DESKTOP per monitor, in logical order)
# says which one that was. dwm also publishes each monitor's mask in
# _DWM_MONITOR_TAGMASKS (#583), which the bar and the overview read through
# dwm-quickshell-state: both must match the same table.
# tests/qml/tst_dwm_state_windows.qml checks that table against
# DwmStateWindows.js, which reads the masks and keeps the rule as the fallback
# for a dwm without them.

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
for command_name in Xvfb xprop xdotool xrandr; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done
[ -x "$repo/dwm" ] || {
	printf 'dwm is not built: %s\n' "$repo/dwm" >&2
	exit 1
}

work=$(mktemp -d)
xvfb_pid=
dwm_pid=
stop_session() {
	for pid in $dwm_pid $xvfb_pid; do
		kill "$pid" 2>/dev/null || :
		wait "$pid" 2>/dev/null || :
	done
	dwm_pid=
	xvfb_pid=
}
cleanup() {
	set +e
	stop_session
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

fail() {
	printf 'workspace split: %s\n' "$*" >&2
	[ ! -f "$work/dwm.log" ] || tail -20 "$work/dwm.log" >&2
	exit 1
}

home=$work/home
mkdir -p "$home/.config/lyona" "$work/bin" "$work/no-hooks"
cp "$repo/config/hotkeys.toml" "$repo/config/themes.toml" "$repo/config/window-rules.toml" \
	"$repo/config/layout.toml" "$home/.config/lyona/"
printf '#!/bin/sh\nexit 0\n' >"$work/bin/notify-send"
chmod +x "$work/bin/notify-send"

# The desktops in _DWM_MONITOR_DESKTOPS, one per monitor, space-separated.
monitor_desktops() {
	xprop -root _DWM_MONITOR_DESKTOPS 2>/dev/null |
		sed -n 's/^[^=]*= //p' | tr -d ' ' | tr ',' '\n' | awk 'NR % 5 == 0' | tr '\n' ' '
}

# check_split MONITORS EXPECTED: EXPECTED is the owning monitor's logical
# index for workspaces 1 to 9, for example 000001111.
check_split() {
	monitors=$1
	expected=$2
	: >"$work/dwm.log"
	: >"$work/display"
	Xvfb -displayfd 3 -noreset -screen 0 "$((monitors * 1024))x768x24" \
		-nolisten tcp 3>"$work/display" >"$work/xvfb.log" 2>&1 &
	xvfb_pid=$!
	i=0
	while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
		i=$((i + 1))
		sleep 0.05
	done
	DISPLAY=:$(sed -n '1p' "$work/display")
	case $DISPLAY in :[0-9]*) ;; *) fail "Xvfb reported no display" ;; esac
	export DISPLAY
	i=0
	while [ "$i" -lt 100 ] && ! xprop -root >/dev/null 2>&1; do
		i=$((i + 1))
		sleep 0.05
	done
	# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
	"$repo/tests/xvfb-match-screen" "$DISPLAY"
	if [ "$monitors" -gt 1 ]; then
		index=0
		while [ "$index" -lt "$monitors" ]; do
			output=none
			[ "$index" -gt 0 ] || output=screen
			xrandr --setmonitor "M$index" "1024/270x768/200+$((index * 1024))+0" "$output" >/dev/null
			index=$((index + 1))
		done
	fi

	env HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
		LYONA_DEV_SCRIPTS="$work/no-hooks" PATH="$work/bin:$PATH" \
		"$repo/dwm" >"$work/dwm.log" 2>&1 &
	dwm_pid=$!

	i=0
	while [ "$i" -lt 100 ] && [ "$(monitor_desktops | wc -w)" -ne "$monitors" ]; do
		i=$((i + 1))
		sleep 0.05
	done
	[ "$(monitor_desktops | wc -w)" -eq "$monitors" ] ||
		fail "$monitors monitors: dwm reported $(xprop -root _DWM_MONITOR_DESKTOPS 2>&1)"

	owners=
	workspace=0
	while [ "$workspace" -lt 9 ]; do
		xdotool set_desktop "$workspace"
		owner=
		i=0
		while [ "$i" -lt 100 ]; do
			index=0
			for desktop in $(monitor_desktops); do
				if [ "$desktop" = "$workspace" ]; then
					owner=$index
					break
				fi
				index=$((index + 1))
			done
			[ -z "$owner" ] || break
			i=$((i + 1))
			sleep 0.05
		done
		[ -n "$owner" ] ||
			fail "$monitors monitors: no monitor shows workspace $((workspace + 1)): $(monitor_desktops)"
		owners=$owners$owner
		workspace=$((workspace + 1))
	done
	[ "$owners" = "$expected" ] ||
		fail "$monitors monitors: workspaces 1-9 are owned by monitors $owners, expected $expected"

	# The masks: monitor N's has bit W set for each workspace W it owns.
	want=
	index=0
	while [ "$index" -lt "$monitors" ]; do
		mask=0
		workspace=0
		while [ "$workspace" -lt 9 ]; do
			owner=$(printf '%s' "$expected" | cut -c$((workspace + 1)))
			[ "$owner" != "$index" ] || mask=$((mask | (1 << workspace)))
			workspace=$((workspace + 1))
		done
		want=$want${want:+,}$mask
		index=$((index + 1))
	done
	masks=$(xprop -root _DWM_MONITOR_TAGMASKS 2>/dev/null | sed -n 's/^[^=]*= //p' | tr -d ' ')
	[ "$masks" = "$want" ] || fail "$monitors monitors: _DWM_MONITOR_TAGMASKS is '$masks', expected $want"
	# What the bar reads.
	state=$(env HOME="$home" XDG_CONFIG_HOME="$home/.config" "$repo/scripts/dwm-quickshell-state" 2>/dev/null |
		sed -n 's/^monitor_tagmasks=//p')
	[ "$state" = "$want" ] || fail "$monitors monitors: dwm-quickshell-state says monitor_tagmasks=$state, expected $want"
	stop_session
}

check_split 1 000000000
check_split 2 000001111
check_split 3 000111222
check_split 4 000112233

printf 'Workspace split Xvfb: PASS\n'
