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
# Nor have the panel's popups.
for popup in Network Bluetooth Controls; do
	sed -i "s/^    ${popup}Window {\$/&\n        id: popup${popup}/" "$work/qml/shell.qml"
	grep -Fq "id: popup$popup" "$work/qml/shell.qml"
done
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
	[ ! -e "$INTERFACE_LOG.slow" ] || sleep 1
	printf 'connectivity-protocol\t1\t0\nprovider\tnetwork\tavailable\tdelegated\tNetworkManager\n'
	printf 'network-state\tconnected\nnetwork-device\tenp1s0\tethernet\tconnected\tOffice LAN\n'
	printf 'network-device\twlan0\twifi\tdisconnected\t-\n'
	printf 'network-profile\tSome profile\tuuid-1\t802-11-wireless\tno\t-\n'
	i=2
	while [ "$i" -le 20 ]; do
		printf 'network-profile\tProfile %s\tuuid-%s\t802-11-wireless\tno\t-\n' "$i" "$i"
		i=$((i + 1))
	done
	# The list changes order every time it is read.
	count=$(grep -c '^dwm-quickshell-network snapshot' "$INTERFACE_LOG")
	# Wi-Fi that cannot be scanned.
	[ ! -e "$INTERFACE_LOG.noscan" ] || exit 0
	{
		[ ! -e "$INTERFACE_LOG.adapters" ] ||
			printf 'wifi-network\t-\tAA:AA:AA:AA:AA:01\tKnown\t80\tWPA2\t1\twlan1\n'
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
		if [ "${6:-}" = --password-stdin ]; then
			IFS= read -r password
			printf 'password for the saved %s on %s: %s\n' "$5" "$3" "$password" >>"$INTERFACE_LOG"
			[ "$password" != 'right password' ] || exit 0
		fi
		printf 'saved\tuuid-old\n'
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
	[ "$password" != 'slow one' ] || sleep 1
	[ "$password" = 'right password' ] || {
		printf 'wrong password, or the network asked for one it did not get\n' >&2
		exit 4
	}
	;;
'dwm-quickshell-network wifi-connect-hidden')
	sleep 2
	[ "$4" != Basement ] || exit 0
	printf 'no network named %s answered\n' "$4" >&2
	exit 4
	;;
'dwm-quickshell-controls bluetooth-snapshot')
	[ ! -e "$INTERFACE_LOG.slow" ] || sleep 1
	printf 'connectivity-protocol\t1\t0\nprovider\tbluetooth\tavailable\tdelegated\tBlueZ\n'
	printf 'bluetooth-support\toperations\tdelegated\tactions\n'
	printf 'bluetooth-adapter\t/org/bluez/hci0\t00:11:22:33:44:55\tAdapter\tyes\tno\tyes\n'
	paired=yes
	[ ! -e "$INTERFACE_LOG.unpaired" ] || paired=no
	{
		printf 'bluetooth-device\t/d1\tAA:BB:CC:DD:EE:01\tHeadphones\t%s\tyes\tyes\t/org/bluez/hci0\n' "$paired"
		printf 'bluetooth-device\t/d2\tAA:BB:CC:DD:EE:02\tKeyboard\tno\tno\tno\t/org/bluez/hci0\n'
	} | if [ -e "$INTERFACE_LOG.reversed" ]; then tac; else cat; fi
	;;
'dwm-quickshell-network connect')
	[ "$3" = uuid-1 ] || exit 0
	if [ "${4:-}" = --password-stdin ]; then
		IFS= read -r password
		printf 'password for %s: %s\n' "$3" "$password" >>"$INTERFACE_LOG"
		[ "$password" != 'right password' ] || exit 0
	fi
	printf 'network\twlan0\twpa-psk\tOld password\n'
	printf 'wrong password, or the network asked for one it did not get\n' >&2
	exit 21
	;;
'dwm-quickshell-controls audio-snapshot')
	printf 'audio-protocol\t1\t0\nprovider\taudio\tavailable\tdelegated\tpactl\n'
	default=$(sed -n 's/^dwm-quickshell-controls output-set-default //p' "$INTERFACE_LOG" | tail -1)
	for name in speakers hdmi; do
		is=no
		[ "$name" != "${default:-speakers}" ] || is=yes
		printf 'audio-output\t%s\tThe %s\t%s\tno\t40\n' "$name" "$name" "$is"
	done
	;;
'dwm-quickshell-controls volume-toggle-mute') sleep 2 ;;
'dwm-quickshell-controls bluetooth-pair')
	printf 'bluetooth-code\t123456\n'
	[ ! -e "$INTERFACE_LOG.waits" ] || exec sleep 60
	sleep 1
	printf 'it refused the pairing\nFailed to pair: org.bluez.Error.AuthenticationFailed\n' >&2
	exit 1
	;;
esac
SH
chmod +x "$work/stub"
: >"$work/log"
# Notifications are read here, not shown.
mkdir "$work/bin"
cat >"$work/bin/notify-send" <<SH
#!/bin/sh
while [ "\$1" != -- ]; do shift; done
shift
printf '%s\\n' "\$*" >>"$work/notify.log"
SH
chmod +x "$work/bin/notify-send"
: >"$work/notify.log"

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
PATH="$work/bin:$PATH" INTERFACE_STUB="$work/stub" INTERFACE_LOG="$work/log" QT_QPA_PLATFORMTHEME='' \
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
# notified TEXT: waits for a notification with the text.
notified() {
	i=0
	until grep -Fq -- "$1" "$work/notify.log"; do
		i=$((i + 1))
		[ "$i" -lt 100 ] || {
			printf 'not notified: %s\n' "$1" >&2
			cat "$work/notify.log" >&2
			return 1
		}
		sleep 0.05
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
# The arrows go between Cancel and Confirm.
keys Right Left Return
expect 'true false -' power
settle
keys Down Return
expect 'true true reboot' power
settle
keys Down Return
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

stage='closing a popup while its state is read'
: >"$work/log.slow"
ipc network open
expect true wifiReading
ipc network close
ask openBluetooth
ask bluetoothReread
expect true bluetoothReading
ask closeBluetooth
expect false wifiReading
expect false bluetoothReading
expect 'connected Connected: Office LAN' wifiStatus
expect 'idle | Connected: Headphones | ' bluetooth
rm "$work/log.slow"

stage='closing Settings beside the panel prompt'
ask openSettings network
expect true hasKeyboard settings
settle
ipc network open
expect true hasKeyboard network
expect false wifiScanning
ask wifi 'New place'
expect 'idle | asks for New place:  | ' wifiState
ask typeWifiPassword half
ipc settings close
expect false settingsVisible
expect 'idle | asks for New place:  | ' wifiState
expect '[half]' wifiTyped
ipc network close
expect 'idle | no prompt | ' wifiState
expect '[]' wifiTyped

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
# What is typed then goes to the saved profile, not to a second one.
ask wifiPassword 'wrong one'
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
ask wifiPassword 'right password'
expect 'idle | no prompt | ' wifiState
grep -Fqx 'password for the saved uuid-old on wlan0: wrong one' "$work/log"
grep -Fqx 'password for the saved uuid-old on wlan0: right password' "$work/log"
if grep -F 'wifi-connect wlan0 AA:AA:AA:AA:AA:03' "$work/log"; then
	printf 'a second profile was made for a saved network\n' >&2
	exit 1
fi
ask wifi 'Old password'
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
ipc network close
ipc network open
expect false wifiScanning
ask wifi 'Far away'
expect 'idle | no prompt | Could not connect to Far away: no network named Far away answered' wifiState
# With two adapters, the one the saved profile is bound to.
expect wlan1 refusedOn wlan1
expect wlan0 refusedOn wlan0
# On none in the list, the profile itself still asks.
expect wlan9 refusedOn wlan9
ipc network open
[ "$(ask wifiScan)" = true ]
expect false wifiScanning
ipc network close

stage='pairing a Bluetooth device'
ask openBluetooth
expect 'idle | Connected: Headphones | ' bluetooth
ask pair
expect 'busy | Connected: Headphones | Type 123456 on Keyboard, then Enter' bluetooth
expect 'idle | Connected: Headphones | Could not pair with Keyboard: it refused the pairing' bluetooth
ask closeBluetooth

stage='the Wi-Fi list from the keyboard'
# until_log LINE: waits for a helper to have been run so.
until_log() {
	i=0
	until grep -Fqx "$1" "$work/log"; do
		i=$((i + 1))
		[ "$i" -lt 100 ] || {
			printf 'not run: %s\n' "$1" >&2
			return 1
		}
		sleep 0.05
	done
}
ipc network open
expect 4 wifiCount
expect false wifiScanning
expect true hasKeyboard network
# walk KEY NAME WINDOW: presses the key until the keyboard is on that row. The
# networks change order whenever they are read, also in the background.
walk() {
	i=0
	until [ "$(ask focused "$3")" = "$2" ]; do
		i=$((i + 1))
		[ "$i" -lt 30 ] || {
			printf '%s did not reach %s, but %s\n' "$1" "$2" "$(ask focused "$3")" >&2
			return 1
		}
		keys "$1"
	done
}
walk Down 'New place' network
# The list read again, the other way round, keeps the keyboard on the row.
ask wifiReread
expect false wifiReading
expect 'New place' focused network
keys Return
expect 'idle | asks for New place:  | ' wifiState
settle
keys Escape
expect 'idle | no prompt | ' wifiState
settle
# Past the end of the list, the button under it; then the saved profiles, the
# last of them scrolled to, and back up in order.
walk Down 'Join Hidden Network...' network
keys Down
expect 'Some profile' focused network
for _ in 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do keys Down; done
expect 'Profile 20' focused network
expect true focusInView network
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19; do keys Up; done
expect 'Some profile' focused network
expect true focusInView network
# A saved profile whose password is refused asks for it.
keys Return
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
settle
keys Escape
settle
expect true networkVisible
keys Escape
expect false networkVisible

stage='the Wi-Fi password in Settings'
ask openSettings network
xdotool search --sync --onlyvisible --name '^dwm settings$' >/dev/null
expect true hasKeyboard settings
expect 4 wifiCount
ask wifiIn 'New place' settings
expect 'idle | asks for New place:  | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'wrong one'
expect '[wrong one]' wifiTyped
expect '[]' settingsSearch
keys Return
expect 'idle | asks for New place: wrong password, or the network asked for one it did not get | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'again'
expect '[again]' wifiTyped
expect '[]' settingsSearch
# Escape leaves the prompt, not Settings, which goes on taking keys.
keys Escape
expect 'idle | no prompt | ' wifiState
expect true settingsVisible
keys Down
[ -n "$(ask focused settings)" ]
keys Escape
expect false settingsVisible
# Asked for from the row's own button, the field keeps the keyboard while the
# list is read again, and the row has it once the prompt is left.
ask openSettings network
expect true hasKeyboard settings
walk Tab 'New place' settings
keys Return
expect 'idle | asks for New place:  | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'kept'
ask wifiReread
expect false wifiReading
settle
expect true passwordHasKeyboard
xdotool type --delay 20 ' here'
expect '[kept here]' wifiTyped
# It is not the panel's to clear, and the field has the keyboard again after.
ipc menu open
settle
ipc menu close
expect 'idle | asks for New place:  | ' wifiState
expect '[kept here]' wifiTyped
expect true passwordHasKeyboard
settle
keys Escape
expect 'idle | no prompt | ' wifiState
expect 'New place' focused settings
expect Connect focusedLabel settings
# So it is from a saved profile's, and Escape then closes Settings.
walk Tab 'Some profile' settings
keys Return
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
settle
keys Escape
expect 'idle | no prompt | ' wifiState
expect 'Some profile' focused settings
# The password goes to that profile, although its network is in the list.
keys Return
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'right password'
keys Return
until_log 'password for uuid-1: right password'
expect 'idle | no prompt | ' wifiState
if grep -Fq 'password for Old password: right password' "$work/log"; then
	printf 'A second profile was made for a saved one\n' >&2
	exit 1
fi
sed -i '/^password for uuid-1: /d' "$work/log"
keys Escape
expect false settingsVisible
# So it does without a list of networks.
: >"$work/log.noscan"
ask openSettings network
expect true hasKeyboard settings
expect 0 wifiCount
walk Tab 'Some profile' settings
keys Return
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'wrong one'
keys Return
until_log 'password for uuid-1: wrong one'
expect 'idle | asks for Old password: wrong password, or the network asked for one it did not get | ' wifiState
expect true passwordHasKeyboard
xdotool type --delay 20 'right password'
keys Return
until_log 'password for uuid-1: right password'
expect 'idle | no prompt | ' wifiState
keys Escape
expect false settingsVisible
rm "$work/log.noscan"
# One access point seen by two adapters is two rows.
: >"$work/log.adapters"
ask openSettings network
expect true hasKeyboard settings
expect 5 wifiCount
i=0
until [ "$(ask focused settings) $(ask focusedDevice)" = 'Known wlan1' ]; do
	i=$((i + 1))
	[ "$i" -lt 30 ]
	keys Tab
done
for _ in 1 2; do
	ask wifiReread
	expect false wifiReading
	settle
	expect Known focused settings
	expect wlan1 focusedDevice
done
rm "$work/log.adapters"
keys Escape
expect false settingsVisible
ask openSettings bluetooth
expect true hasKeyboard settings
# Confirm Remove keeps the keyboard when the devices change places. Once it is
# gone no other button of the row has it.
walk Tab Headphones settings
keys Tab
expect Remove focusedLabel settings
keys Return
expect 'Confirm Remove' focusedLabel settings
: >"$work/log.reversed"
ask bluetoothReread
expect false bluetoothReading
settle
expect 'Confirm Remove' focusedLabel settings
expect Headphones focused settings
: >"$work/log.unpaired"
ask bluetoothReread
expect false bluetoothReading
settle
expect '' focusedLabel settings
expect '' focused settings
rm "$work/log.reversed" "$work/log.unpaired"
keys Escape
expect false settingsVisible
ask openSettings bluetooth
expect true hasKeyboard settings
# Tab to Scan, then Down through the devices.
walk Tab Scan settings
keys Down
expect Headphones focused settings
keys Down
expect Keyboard focused settings
keys Up
expect Headphones focused settings
keys Escape
expect false settingsVisible

stage='the Bluetooth popup from the keyboard'
ask openBluetooth
expect true hasKeyboard bluetooth
keys Down Down
expect Headphones focused bluetooth
keys Down
expect Keyboard focused bluetooth
keys Return
until_log 'dwm-quickshell-controls bluetooth-pair AA:BB:CC:DD:EE:02'
expect 'idle | Connected: Headphones | Could not pair with Keyboard: it refused the pairing' bluetooth
# Its button was disabled while it paired: the keyboard is on it again.
expect Keyboard focused bluetooth
# While it pairs, Cancel is there, also after the popup was closed and opened.
: >"$work/log.waits"
keys Return
expect 'busy | Connected: Headphones | Type 123456 on Keyboard, then Enter' bluetooth
keys Escape
expect false bluetoothVisible
notified 'Pairing with Keyboard Type 123456 on it, then Enter.'
ask openBluetooth
expect true hasKeyboard bluetooth
walk Down Cancel bluetooth
keys Return
expect 'idle | Connected: Headphones | ' bluetooth
keys Escape
expect false bluetoothVisible
# So it is in Settings, and cancelled is not failed: nothing more is notified.
ask openSettings bluetooth
expect true hasKeyboard settings
walk Tab Scan settings
keys Down Down
expect Keyboard focused settings
keys Return
expect 'busy | Connected: Headphones | Type 123456 on Keyboard, then Enter' bluetooth
walk Tab Cancel settings
keys Return
expect 'idle | Connected: Headphones | ' bluetooth
keys Escape
expect false settingsVisible
# Nor is the code, when the popup closes before the pairing has stopped.
ask openBluetooth
ask pair
expect 'busy | Connected: Headphones | Type 123456 on Keyboard, then Enter' bluetooth
ask cancelAndClose
expect 'idle | Connected: Headphones | ' bluetooth
settle
[ "$(wc -l <"$work/notify.log")" = 1 ]
rm "$work/log.waits"
: >"$work/notify.log"

stage='the volume popup from the keyboard'
ask openAudio
expect '40 speakers,hdmi' audio
expect true hasKeyboard audio
keys Down Right
until_log 'dwm-quickshell-controls volume-set 45%'
keys Down
expect Mute focused audio
keys Down Down
expect hdmi focused audio
keys Return
until_log 'dwm-quickshell-controls output-set-default hdmi'
settle
expect hdmi focused audio
keys Up Up
expect Mute focused audio
# Escape works while an action has its button disabled.
keys Return
until_log 'dwm-quickshell-controls volume-toggle-mute'
expect true audioBusy
keys Escape
expect false audioVisible

stage='closing a popup while it works'
if [ -s "$work/notify.log" ]; then
	printf 'What a window showed was also notified:\n' >&2
	cat "$work/notify.log" >&2
	exit 1
fi
# The code, then the failure, with nothing open to show them.
ask openBluetooth
ask pair
ask closeBluetooth
notified 'Pairing with Keyboard Type 123456 on it, then Enter.'
notified 'Could not pair with Keyboard it refused the pairing'
[ "$(grep -c 123456 "$work/notify.log")" = 1 ]
expect 'idle | Connected: Headphones | ' bluetooth
# A password already given still reaches the network; a wrong one is said.
ipc network open
expect false wifiScanning
ask wifi 'New place'
expect 'idle | asks for New place:  | ' wifiState
ask wifiPasswordAndClose 'slow one'
notified 'Could not connect to New place wrong password, or the network asked for one it did not get'
grep -Fqx 'password for New place: slow one' "$work/log"
expect 'idle | no prompt | ' wifiState
ask wifi Known
expect 'idle | no prompt | ' wifiState
[ "$(wc -l <"$work/notify.log")" = 3 ]
# The hidden network's own window too, closed as Super+Q does. In it, a failure
# is not notified; nor is a join that worked.
ipc network open
expect false wifiScanning
ask joinHidden Attic
expect 'idle | open | Attic | no network named Attic answered' hiddenState
[ "$(wc -l <"$work/notify.log")" = 3 ]
close_hidden() {
	xdotool windowquit "$(xdotool search --sync --onlyvisible --name '^dwm hidden network$' | head -1)"
}
close_hidden
expect 'idle | closed |  | ' hiddenState
for name in Attic Basement; do
	ask joinHidden "$name"
	expect "busy | open | $name | Joining $name..." hiddenState
	close_hidden
	expect "busy | closed | $name | Joining $name..." hiddenState
	expect 'idle | closed |  | ' hiddenState
done
notified 'Could not join Attic no network named Attic answered'
[ "$(wc -l <"$work/notify.log")" = 4 ]

if grep -E 'ReferenceError:|TypeError:|Binding loop' "$work/quickshell.log" >&2; then
	exit 1
fi
printf 'Interface from the keyboard, and its errors: PASS\n'
