#!/bin/sh
set -eu

# Settings' wallpaper status reads (#444): a status read queued behind an
# inventory read runs when that read ends, even while the inventory read's own
# retry waits for a watch that is restarting, so a wallpaper applied outside
# Settings shows up there without waiting for the watch. It also counts what the
# model reads at login and when Settings opens (#629). The real wallpaper and
# appearance helpers answer, through a wrapper that slows the inventory read
# and holds the watch short of ready; every other helper is `true`.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
for command_name in Xvfb dbus-run-session quickshell timeout python3; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done
if [ "${DWM_APPEARANCE_QUEUE_DBUS_SESSION:-0}" != 1 ]; then
	exec env DWM_APPEARANCE_QUEUE_DBUS_SESSION=1 dbus-run-session -- "$0" "$@"
fi

work=$(mktemp -d)
xvfb_pid=
cleanup() {
	status=$?
	set +e
	if [ -n "$xvfb_pid" ]; then
		kill "$xvfb_pid" 2>/dev/null || true
		wait "$xvfb_pid" 2>/dev/null || true
	fi
	# A helper Quickshell was running when it quit: one that tests for an atomic
	# exchange makes folders in ~/.config, also while that is being deleted.
	kill_session_tree "$work/home"
	rm -rf "$work"
	lyona_run_cleanup
	exit "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$work/qml" "$work/home/.config/lyona" "$work/home/Pictures/backgrounds" \
	"$work/data/checkout/scripts" "$work/runtime" "$work/state/lyona"
export LYONA_DEV_SCRIPTS="$work/data/checkout/scripts"
chmod 700 "$work/runtime"
cp -a "$repo/config/quickshell/." "$work/qml/"
cp "$repo/config/"*.toml "$work/home/.config/lyona/"
python3 "$repo/tests/fixtures/shell-stub.py" "$work/qml" "$repo/tests/qml/AppearanceStatusQueue.inc" dwm-settings-appearance,dwm-settings-wallpaper,dwm-settings-theme,dwm-settings-font,dwm-settings-toolkit:APPEARANCE_STUB:helper
# A 1x1 PNG to apply.
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0\001\0\0\0\001\010\002\0\0\0\220wS\336\0\0\0\014IDATx\234c\370\017\0\0\001\001\0\005\030\330N\0\0\0\0IEND\256B`\202' \
	>"$work/home/Pictures/backgrounds/b.png"
# The wrapper: the real helper, but a watch that never becomes ready (one still
# restarting), and, once the test asks for it ("inventory-hold"), an inventory
# read held until the test releases it ("inventory-release"), for at most 10
# seconds, so a test that never gets there fails rather than hangs.
cat >"$work/appearance-stub" <<STUB
#!/bin/sh
helper=\$1
shift
printf '%s %s\n' "\$helper" "\$1" >>"\$APPEARANCE_DIR/calls"
case "\$helper \$1" in
'dwm-settings-appearance watch-inventory') exec sleep 60 ;;
'dwm-settings-appearance inventory')
	i=0
	while [ -e "\$APPEARANCE_DIR/inventory-hold" ] && [ ! -e "\$APPEARANCE_DIR/inventory-release" ] && [ "\$i" -lt 200 ]; do
		i=\$((i + 1))
		sleep 0.05
	done
	;;
esac
status=0
"$repo/scripts/\$helper" "\$@" || status=\$?
printf 'done\n' >>"\$APPEARANCE_DIR/ended"
exit "\$status"
STUB
# settled MARK READ...: writes MARK once each READ has run and every read has ended,
# with none started for a second after that.
cat >"$work/settled" <<'SETTLED'
#!/bin/sh
cd "$APPEARANCE_DIR" || exit 1
mark=$1
shift
seen() {
	for wanted_read; do
		grep -Fqx "$wanted_read" calls 2>/dev/null || return 1
	done
}
quiet=0
last=
tries=0
while [ "$quiet" -lt 10 ] && [ "$tries" -lt 150 ]; do
	tries=$((tries + 1))
	sleep 0.1
	started=$(grep -c '^dwm-settings-' calls 2>/dev/null) || :
	watches=$(grep -c ' watch-inventory$' calls 2>/dev/null) || :
	ended=$(grep -c . ended 2>/dev/null) || :
	if seen "$@" && [ "$((started - watches))" = "$ended" ] && [ "$started" = "$last" ]; then
		quiet=$((quiet + 1))
	else
		quiet=0
	fi
	last=$started
done
[ "$quiet" -lt 10 ] || printf '%s\n' "$mark" >>calls
SETTLED
chmod +x "$work/appearance-stub" "$work/settled"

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
timeout --foreground --kill-after=2s 60s env DISPLAY=":$display_number" HOME="$work/home" \
	XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/data" \
	XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" \
	APPEARANCE_STUB="$work/appearance-stub" APPEARANCE_DIR="$work" \
	QT_QPA_PLATFORMTHEME= QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software \
	quickshell --no-duplicate --path "$work/qml/shell.qml" >"$work/ui.log" 2>&1 || status=$?
if [ "$status" -ne 0 ] || ! grep -Fq 'Appearance status queue: PASS' "$work/ui.log" ||
	grep -Eq 'Appearance status queue FAILED|ReferenceError:|TypeError:' "$work/ui.log"; then
	grep -E 'Appearance status queue|ReferenceError:|TypeError:' "$work/ui.log" >&2 || tail -40 "$work/ui.log" >&2
	exit 1
fi
# #629: a login, with Settings closed, reads the colors, the font and a preview
# left running, once each; and opening Appearance reads everything once.
login_reads=$(sed '/^settings opened$/,$d' "$work/calls" | sort)
expected_reads=$(printf '%s\n' 'dwm-settings-appearance snapshot' 'dwm-settings-font status' \
	'dwm-settings-theme preview-status')
if [ "$login_reads" != "$expected_reads" ]; then
	printf 'Appearance reads at login: expected\n%s\ngot\n%s\n' "$expected_reads" "$login_reads" >&2
	exit 1
fi
repeated_reads=$(sed '1,/^settings opened$/d; /^settings read$/,$d' "$work/calls" |
	sort | uniq -d)
if [ -n "$repeated_reads" ]; then
	printf 'Opening Appearance read more than once:\n%s\n' "$repeated_reads" >&2
	exit 1
fi
grep -Fqx 'dwm-settings-theme mutation-ready' "$work/calls"
grep -Fqx 'settings read' "$work/calls"
printf 'Appearance status queue: PASS\n'
