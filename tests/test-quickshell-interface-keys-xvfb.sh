#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

# The menus, System Health and the keybind viewer from the keyboard, and what
# is said when Wi-Fi, Bluetooth, a theme or a repair fails (#629): the real dwm
# and shell, real key events, and one stub for every helper the shell runs.
for command_name in Xvfb dbus-run-session quickshell xdotool xprop python3; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done
if [ "${DWM_INTERFACE_KEYS_DBUS_SESSION:-0}" != 1 ]; then
	exec env DWM_INTERFACE_KEYS_DBUS_SESSION=1 dbus-run-session -- "$0" "$@"
fi

work=$(mktemp -d)
pids=
stage='starting'
cleanup() {
	status=$?
	set +e
	if [ "$status" -ne 0 ]; then
		printf 'Interface keys failed while %s\n' "$stage" >&2
		tail -40 "$work/quickshell.log" >&2
	fi
	for pid in $pids; do
		kill "$pid" 2>/dev/null
	done
	kill_session_tree "$work/home"
	rm -rf "$work"
	trap - EXIT
	exit "$status"
}
trap cleanup EXIT
trap 'exit 143' HUP INT TERM

home=$work/home
mkdir -p "$home/.config/lyona" "$work/qml" "$work/runtime" "$work/state/lyona" "$work/scripts"
chmod 700 "$work/runtime"
cp -a "$repo/config/quickshell/." "$work/qml/"
cp "$repo/config/"*.toml "$home/.config/lyona/"
export LYONA_DEV_SCRIPTS="$work/scripts"
# The keybind viewer has no id to ask through.
sed -i 's/^    UtilityDetailWindow {$/&\n        id: utilityUnderTest/' "$work/qml/shell.qml"
grep -Fq 'id: utilityUnderTest' "$work/qml/shell.qml"
# A Control Center too low for its rows, which says where it is scrolled to.
sed -i '/^            id: menuFlick$/,/anchors.fill: parent/s/anchors.fill: parent/width: parent.width; height: 150\n            onContentYChanged: console.log("MENU Y " + Math.round(contentY))/' \
	"$work/qml/controlcenter/ControlCenterWindow.qml"
grep -Fq 'MENU Y' "$work/qml/controlcenter/ControlCenterWindow.qml"
python3 "$repo/tests/fixtures/shell-stub.py" "$work/qml" "$repo/tests/qml/InterfaceKeys.inc" \
	dwm-quickshell-network,dwm-quickshell-controls,dwm-quickshell-controlcenter,dwm-system-health:INTERFACE_STUB:helper

cat >"$work/stub" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>"$INTERFACE_LOG"
case "$1 $2" in
'dwm-quickshell-controlcenter keybinds')
	printf 'Super + r\tApp launcher\nSuper Ctrl + l\tLock the screen\nSuper + F1\tControl center\n'
	printf 'Super + 1 to 9\tGo to that tag\t 1 2 3 4 5 6 7 8 9\n'
	;;
'dwm-quickshell-controlcenter theme-set')
	[ "$3" = Broken ] || exit 0
	printf 'theme list is locked\nmore detail\n' >&2
	exit 1
	;;
'dwm-quickshell-controlcenter themes') printf 'active\tNord\n' ;;
'dwm-system-health scan-user')
	printf 'meta\toverview\tinfo\tscan-user\tUser scan\tRunning\tdetail\t\t\tuser\n'
	# Its service works again once something was repaired.
	grep -q 'repair-privileged' "$INTERFACE_LOG" ||
		printf 'check\tservices\terror\tuser-failed-x\tx.service (user)\tFailed\tdetail\t\t\tuser\n'
	printf 'check\tservices\tok\tuser-other\tOther\tFine\tdetail\t\t\tuser\n'
	printf 'meta\toverview\tok\tscan-user-complete\tUser scan\tComplete\tdetail\t\t\tuser\n'
	;;
'dwm-system-health repair-privileged')
	printf 'repair\toverview\tok\t%s\tRepair completed\t%s completed\tdetail\t\t\tsystem\n' "$3" "$3"
	;;
'dwm-quickshell-network snapshot')
	case "$*" in *'--rescan yes') sleep 1 ;; esac
	printf 'connectivity-protocol\t1\t0\nprovider\tnetwork\tavailable\tdelegated\tNetworkManager\n'
	printf 'network-state\tconnected\nnetwork-device\tenp1s0\tethernet\tconnected\tOffice LAN\n'
	printf 'network-profile\tSome profile\tuuid-1\t802-11-wireless\tno\t-\n'
	# The list changes order every time it is read.
	count=$(grep -c '^dwm-quickshell-network snapshot' "$INTERFACE_LOG")
	{
		printf 'wifi-network\t-\tAA:AA:AA:AA:AA:01\tKnown\t80\tWPA2\t1\twlan0\n'
		printf 'wifi-network\t-\tAA:AA:AA:AA:AA:02\tNew place\t70\tWPA2\t6\twlan0\n'
		printf 'wifi-network\t-\tAA:AA:AA:AA:AA:03\tOld password\t60\tWPA2\t11\twlan0\n'
		printf 'wifi-network\t-\tAA:AA:AA:AA:AA:04\tFar away\t5\tWPA2\t11\twlan0\n'
	} | if [ $((count % 2)) -eq 0 ]; then tac; else cat; fi
	;;
'dwm-quickshell-network connect-saved')
	case $4 in
	Known) exit 0 ;;
	'New place') exit 20 ;;
	'Old password')
		printf 'wrong password, or the network asked for one it did not get\nError: Secrets were required\n' >&2
		exit 21
		;;
	esac
	printf 'no network named %s answered\nError: Connection activation failed\n' "$4" >&2
	exit 4
	;;
'dwm-quickshell-network wifi-connect')
	IFS= read -r password
	printf 'password for %s: %s\n' "$5" "$password" >>"$INTERFACE_LOG"
	[ "$password" = 'right password' ] || {
		printf 'wrong password, or the network asked for one it did not get\n' >&2
		exit 4
	}
	;;
'dwm-quickshell-controls bluetooth-snapshot')
	printf 'connectivity-protocol\t1\t0\nprovider\tbluetooth\tavailable\tdelegated\tBlueZ\n'
	printf 'bluetooth-support\toperations\tdelegated\tactions\n'
	printf 'bluetooth-adapter\t/org/bluez/hci0\t00:11:22:33:44:55\tAdapter\tyes\tno\tyes\n'
	printf 'bluetooth-device\t/d1\tAA:BB:CC:DD:EE:01\tHeadphones\tyes\tyes\tyes\t/org/bluez/hci0\n'
	printf 'bluetooth-device\t/d2\tAA:BB:CC:DD:EE:02\tKeyboard\tno\tno\tno\t/org/bluez/hci0\n'
	;;
'dwm-quickshell-controls bluetooth-pair')
	printf 'bluetooth-code\t123456\n'
	sleep 1
	printf 'it refused the pairing\nFailed to pair: org.bluez.Error.AuthenticationFailed\n' >&2
	exit 1
	;;
esac
SH
chmod +x "$work/stub"
: >"$work/log"

Xvfb -displayfd 3 -noreset -screen 0 1280x800x24 -nolisten tcp -extension GLX \
	3>"$work/display" >"$work/xvfb.log" 2>&1 &
pids="$pids $!"
i=0
while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -s "$work/display" ]
DISPLAY=:$(sed -n '1p' "$work/display")
export DISPLAY
# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
"$repo/tests/xvfb-match-screen" "$DISPLAY"

export HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$work/data" \
	XDG_STATE_HOME="$work/state" XDG_CACHE_HOME="$work/cache" XDG_RUNTIME_DIR="$work/runtime"
DWM_AUTOSTART_NO_INPUT_WATCH=1 "$repo/dwm" >"$work/dwm.log" 2>&1 &
pids="$pids $!"
INTERFACE_STUB="$work/stub" INTERFACE_LOG="$work/log" QT_QPA_PLATFORMTHEME='' \
	QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software \
	quickshell --no-duplicate --path "$work/qml/shell.qml" >"$work/quickshell.log" 2>&1 &
pids="$pids $!"

ipc() { quickshell ipc --path "$work/qml/shell.qml" call "$@" 2>/dev/null; }
ask() { ipc interfaceTest "$@"; }
# expect ANSWER CALL...: waits for the call to answer with the text.
expect() {
	wanted=$1
	shift
	i=0
	got=
	while [ "$i" -lt 100 ]; do
		got=$(ask "$@" || :)
		[ "$got" != "$wanted" ] || return 0
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s: expected "%s", got "%s"\n' "$*" "$wanted" "$got" >&2
	return 1
}
keys() {
	for key; do
		xdotool key "$key"
		sleep 0.08
	done
}
# A popup or window asks dwm for the keyboard once it is shown.
settle() { sleep 0.5; }

stage='waiting for the shell'
i=0
until [ "$(ask ready || :)" = true ]; do
	i=$((i + 1))
	[ "$i" -lt 200 ]
	sleep 0.05
done

stage='driving the power menu'
ipc power open
settle
# Reboot, Logout: Enter opens the confirmation, on Cancel.
keys Down Down Return
expect 'true true logout' power
settle
keys Return
expect 'true false -' power
if grep -q 'session-action' "$work/log"; then
	printf 'Enter alone ran a session action\n' >&2
	exit 1
fi
keys Down Return
expect 'true true reboot' power
settle
keys Tab Return
i=0
until grep -Fqx 'dwm-quickshell-controlcenter session-action reboot' "$work/log"; do
	i=$((i + 1))
	[ "$i" -lt 100 ]
	sleep 0.05
done
ipc power close

stage='driving the Control Center'
ipc controlcenter open
settle
# Applications, Power, the layouts (off while dwm's state is not read), Bar Widgets.
keys Down Down Down Return
expect widgets page
# Tab from the page reaches Back.
keys Tab Return
expect overview page
# The last row, then Tab to the header: what has the keyboard is in view.
menu_y() { sed -n 's/.*MENU Y //p' "$work/quickshell.log" | tail -1; }
settle
keys Up
settle
[ "$(menu_y)" -gt 0 ]
keys Tab
settle
[ "$(menu_y)" -lt 20 ] || {
	printf 'Close has the keyboard but is scrolled out of view: %s\n' "$(menu_y)" >&2
	exit 1
}
keys Escape
expect closed page

stage='showing a theme error'
ipc controlcenter open
ask setTheme Broken
expect 'The theme was not changed: theme list is locked' message
settle
# From the keyboard: the keys still work once a theme was set, when its row was
# disabled and the themes were read again.
themes_set=$(grep -c 'theme-set' "$work/log")
keys Down Return
i=0
until [ "$(grep -c 'theme-set' "$work/log")" -gt "$themes_set" ]; do
	i=$((i + 1))
	[ "$i" -lt 100 ]
	sleep 0.05
done
settle
keys Down Return
i=0
until [ "$(grep -c 'theme-set' "$work/log")" -gt $((themes_set + 1)) ]; do
	i=$((i + 1))
	[ "$i" -lt 100 ]
	sleep 0.05
done
ipc controlcenter close

stage='searching the keybinds'
ask openKeybinds
expect 'Super + r,Super Ctrl + l,Super + F1,Super + 1 to 9' keybinds
settle
xdotool type --delay 20 'super+lock'
expect 'Super Ctrl + l' keybinds
keys ctrl+a
xdotool type --delay 20 'super+5'
expect 'Super + 1 to 9' keybinds
# Closed as Super+Q does: it opens again, with the search empty.
xdotool windowquit "$(xdotool search --onlyvisible --name '^dwm control center utility$' | head -1)"
expect false utilityVisible
ask openKeybinds
expect 'Super + r,Super Ctrl + l,Super + F1,Super + 1 to 9' keybinds
xdotool search --sync --onlyvisible --name '^dwm control center utility$' >/dev/null
settle
keys Escape
expect false utilityVisible

stage='driving System Health'
ipc systemhealth open
xdotool search --sync --onlyvisible --name '^dwm system health$' >/dev/null
expect false healthBusy
settle
keys Down Down Return
expect boot category
expect 'user-failed-x user-other' healthUserRows
ask askRepair
settle
# Enter cancels; Tab goes to Run Repair, nothing behind the question.
keys Return
expect false healthConfirming
if grep -q 'repair-privileged' "$work/log"; then
	printf 'Enter alone ran a repair\n' >&2
	exit 1
fi
ask askRepair
settle
scans=$(grep -c 'scan-privileged' "$work/log")
keys Tab Return
expect 'Restart Bluetooth: done. Choose Refresh to run the administrator checks again.' healthMessage
expect 'info Repaired. Choose Refresh to check it again.' healthRow
expect user-other healthUserRows
expect false healthBusy
expect 'Restart Bluetooth: done. Choose Refresh to run the administrator checks again.' healthMessage
[ "$(grep -c 'scan-privileged' "$work/log")" = "$scans" ] || {
	printf 'A repair asked for the administrator scan again\n' >&2
	exit 1
}
[ "$(grep -c 'scan-user' "$work/log")" -ge 2 ]
keys Escape

stage='joining Wi-Fi networks'
ipc network open
expect 4 wifiCount
expect 'connected Connected: Office LAN' wifiStatus
expect 'idle | no prompt | ' wifiState
ask wifi Known
expect 'idle | no prompt | ' wifiState
grep -Fqx 'dwm-quickshell-network connect-saved wlan0 Known' "$work/log"
ask wifi 'New place'
expect 'idle | asks for New place:  | ' wifiState
ask wifiPassword 'wrong one'
expect 'idle | asks for New place: wrong password, or the network asked for one it did not get | ' wifiState
# The prompt keeps its network while the list changes order under it.
ask wifiPassword 'right password'
expect 'idle | no prompt | ' wifiState
grep -Fqx 'password for New place: right password' "$work/log"
ask wifi 'Old password'
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
ipc network close
ipc network open
expect false wifiScanning
ask wifi 'Far away'
expect 'idle | no prompt | Could not connect to Far away: no network named Far away answered' wifiState
[ "$(ask wifiScan)" = true ]
expect false wifiScanning
ipc network close

stage='pairing a Bluetooth device'
ask openBluetooth
expect 'idle | Connected: Headphones | ' bluetooth
ask pair
expect 'busy | Connected: Headphones | Type 123456 on Keyboard, then Enter' bluetooth
expect 'idle | Connected: Headphones | Could not pair with Keyboard: it refused the pairing' bluetooth

if grep -E 'ReferenceError:|TypeError:|Binding loop' "$work/quickshell.log" >&2; then
	exit 1
fi
printf 'Interface from the keyboard, and its errors: PASS\n'
