#!/bin/sh
set -eu

# Sync Sprint 10 S10-04 (docs/sprints/completed/SYNC-SPRINT-10-COMPLETION-AUDIT.md): loads the
# real OverviewModel and WindowOverview under Xvfb against a stub dwmState and
# fails on any runtime error, which tests/test-quickshell-overview.sh's source
# greps cannot see.
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
for command_name in Xvfb dbus-run-session quickshell timeout; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done
if [ "${DWM_OVERVIEW_DBUS_SESSION:-0}" != 1 ]; then
	exec env DWM_OVERVIEW_DBUS_SESSION=1 dbus-run-session -- "$0" "$@"
fi

work=$(mktemp -d)
xvfb_pid=
cleanup() {
	if [ -n "$xvfb_pid" ]; then
		kill "$xvfb_pid" 2>/dev/null || true
		wait "$xvfb_pid" 2>/dev/null || true
	fi
	rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$work/qml" "$work/home/.config/lyona" "$work/runtime"
chmod 700 "$work/runtime"
cp -a "$repo/config/quickshell/core" "$repo/config/quickshell/overview" "$repo/config/quickshell/state" "$work/qml/"
cp "$repo/config/"*.toml "$work/home/.config/lyona/"
cp "$repo/tests/qml/OverviewInteraction.qml" "$work/qml/shell.qml"
# A dwm-window-thumb that reports a compositor (#384): the overview fades only
# with one, and the harness checks the fade. It captures nothing.
mkdir -p "$work/bin"
cat >"$work/bin/dwm-window-thumb" <<'SCRIPT'
#!/bin/sh
[ "${1:-}" = watch-compositor ] || exit 3
printf 'compositor 1\n'
exec sleep 60
SCRIPT
chmod +x "$work/bin/dwm-window-thumb"

Xvfb -displayfd 3 -screen 0 1024x768x24 -nolisten tcp -extension GLX \
	3>"$work/display" >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
i=0
while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
display_number=$(sed -n '1p' "$work/display")
case $display_number in
'' | *[!0-9]*)
	cat "$work/xvfb.log" >&2
	exit 1
	;;
esac
# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
"$repo/tests/xvfb-match-screen" ":$display_number"

status=0
timeout --foreground --kill-after=2s 30s env DISPLAY=":$display_number" HOME="$work/home" PATH="$work/bin:$PATH" \
	XDG_CONFIG_HOME="$work/home/.config" XDG_RUNTIME_DIR="$work/runtime" QT_QPA_PLATFORMTHEME= \
	quickshell --no-duplicate --path "$work/qml/shell.qml" >"$work/overview.log" 2>&1 || status=$?
if [ "$status" -ne 0 ] || ! grep -F 'Overview interaction tests: PASS' "$work/overview.log" ||
	grep -Eq 'Overview interaction FAILED:|ReferenceError:|TypeError:|Unable to assign|Binding loop' "$work/overview.log"; then
	cat "$work/overview.log" >&2
	exit 1
fi

printf 'Quickshell window overview interaction: PASS\n'
