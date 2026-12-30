#!/bin/sh
set -eu

# The update progress popup, the panel indicator and the bounded log view,
# driven through the same status and log files lyona-update writes. The shell
# starts with an update already in flight, as it does after the Quickshell
# restart that an apply causes.

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
for command_name in Xvfb dbus-run-session quickshell timeout python3 tail; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done
if [ "${DWM_UPDATE_PROGRESS_DBUS_SESSION:-0}" != 1 ]; then
	exec env DWM_UPDATE_PROGRESS_DBUS_SESSION=1 dbus-run-session -- "$0" "$@"
fi

work=$(mktemp -d)
xvfb_pid=
shell_pid=
cleanup() {
	[ -z "$shell_pid" ] || kill "$shell_pid" 2>/dev/null || true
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

mkdir -p "$work/qml" "$work/home/.config/lyona" \
	"$work/data/checkout/scripts" "$work/runtime" "$work/state/lyona"
# Helpers are no longer looked up in a per-user copy; the developer override
# names the directory holding this test's helpers (Sync Sprint 12 S12-13).
export LYONA_DEV_SCRIPTS="$work/data/checkout/scripts"
chmod 700 "$work/runtime"
cp -a "$repo/config/quickshell/." "$work/qml/"
cp "$repo/config/"*.toml "$work/home/.config/lyona/"
python3 "$repo/tests/fixtures/update-progress.py" "$work/qml" "$repo/tests/qml/UpdateProgress.inc"

# An update in flight (written just now, so it counts as running) and the log
# it has produced so far.
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
printf 'lyona-update-status-protocol\t1\t0\nphase\tinstalling\tInstalling 2026.10.0\ntarget\t2026.10.0\noutcome\tpending\t\ntimestamp\t%s\ncomplete\tstatus\n' \
	"$now" >"$work/state/lyona/update.status"
printf '%s apply started\nfixture log line one\nfixture log line two\n' "$now" >"$work/state/lyona/update.log"
# This login began now, as autostart.sh records it before Quickshell starts
# (#611): an outcome stamped earlier is not shown again at login.
printf '%s\n' "$now" >"$work/runtime/lyona-session-start"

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
	QT_QPA_PLATFORMTHEME= QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software \
	quickshell --no-duplicate --path "$work/qml/shell.qml" >"$work/ui.log" 2>&1 || status=$?
if [ "$status" -ne 0 ] || ! grep -F 'Update progress: PASS' "$work/ui.log" ||
	grep -Eq 'Update progress FAILED:|ReferenceError:|TypeError:' "$work/ui.log"; then
	cat "$work/ui.log" >&2
	exit 1
fi

# #627: a login asks the network only through check_on_login, off here: the
# last update's success, from hours ago, must not make a check of its own. The
# installed version is still read.
# The fixture made every helper command "true"; now each is written down.
# shellcheck disable=SC2016 # the script's own arguments
printf '#!/bin/sh\nprintf "%%s %%s\\n" "$1" "$2" >>"%s"\n' "$work/calls" >"$work/record"
chmod +x "$work/record"
sed -i "s|return \[\"true\"\];|return [\"$work/record\", helper, action];|" "$work/qml/core/Commands.qml"
grep -Fq "$work/record" "$work/qml/core/Commands.qml"
# The check at login waits 15 to 60 seconds; here three, and it says when.
sed -i -e 's|interval: 15000 + Math.floor(Math.random() \* 45000)|interval: 3000|' \
	-e 's|if (root.loginCheckDone .. !root.checkOnLogin) return;|console.log("login check timer fired"); &|' \
	"$work/qml/system/UpdateModel.qml"
grep -Fq 'interval: 3000' "$work/qml/system/UpdateModel.qml"
grep -Fq 'login check timer fired' "$work/qml/system/UpdateModel.qml"
# The first run's stages would end this shell when they time out.
sed -i 's|if (waited > 8000)|if (true) return;\n            if (waited > 8000)|' "$work/qml/shell.qml"
grep -Fq 'if (true) return;' "$work/qml/shell.qml"
printf 'lyona-update-status-protocol\t1\t0\nphase\trestarting\tUpdate complete\ntarget\t2026.10.0\noutcome\tsucceeded\t\ntimestamp\t%s\ncomplete\tstatus\n' \
	"$(date -u -d '5 hours ago' +%Y-%m-%dT%H:%M:%SZ)" >"$work/state/lyona/update.status"
login_run() { # true|false: starts the shell, and stops it once the timer has fired
	: >"$work/calls"
	printf 'channel=stable\ncheck_on_login=%s\n' "$1" >"$work/home/.config/lyona/update.conf"
	timeout --kill-after=2s 60s env DISPLAY=":$display_number" HOME="$work/home" \
		XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/data" \
		XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" \
		QT_QPA_PLATFORMTHEME= QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software \
		quickshell --no-duplicate --path "$work/qml/shell.qml" >"$work/ui.log" 2>&1 &
	shell_pid=$!
	i=0
	while ! grep -Fq 'login check timer fired' "$work/ui.log" && [ "$i" -lt 400 ]; do
		i=$((i + 1))
		sleep 0.1
	done
	# What the timer starts is written down a moment later.
	sleep 1
	kill "$shell_pid" 2>/dev/null || :
	wait "$shell_pid" 2>/dev/null || :
	if ! grep -Fq 'login check timer fired' "$work/ui.log"; then
		cat "$work/ui.log" >&2
		printf 'the check at login never came due\n' >&2
		exit 1
	fi
}
login_run false
if ! grep -q '^lyona-version ' "$work/calls" || grep -q '^lyona-update check' "$work/calls"; then
	printf 'at login with check_on_login=false the shell ran:\n' >&2
	cat "$work/calls" >&2
	exit 1
fi
login_run true
if ! grep -q '^lyona-update check' "$work/calls"; then
	printf 'at login with check_on_login=true the shell ran no update check:\n' >&2
	cat "$work/calls" >&2
	exit 1
fi
printf 'Update progress surfaces: PASS\n'
