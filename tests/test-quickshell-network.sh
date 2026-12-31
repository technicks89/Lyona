#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

mkdir -p "$work/bin"

cat >"$work/bin/nmcli" <<'SH'
#!/bin/sh
set -eu

while [ "$#" -gt 0 ]; do
	case "$1" in
	--terse)
		shift
		;;
	--escape)
		shift
		[ "$#" -gt 0 ] && shift
		;;
	--separator)
		shift 2
		;;
	-f)
		fields=$2
		shift 2
		;;
	*)
		break
		;;
	esac
done

if [ "${DWM_TEST_NMCLI_CONNECTION_FAIL:-0}" = 1 ]; then
	case "$*" in
	"connection show" | "connection show --active") exit 11 ;;
	esac
fi
if [ "${DWM_TEST_NMCLI_NO_ACTIVE:-0}" = 1 ] && [ "$*" = "connection show --active" ]; then
	exit 0
fi
if [ "${DWM_TEST_NMCLI_EMPTY_CONNECTIONS:-0}" = 1 ]; then
	case "$*" in
	"connection show" | "connection show --active") exit 0 ;;
	esac
fi
if [ "${DWM_TEST_WIFI_SCAN_FAIL:-0}" = 1 ]; then
	case "$*" in
	"device wifi list "*) exit 12 ;;
	esac
fi

case "$*" in
"device status")
	case "${DWM_TEST_NMCLI_MODE:-wired}" in
	wired)
		printf 'lo:loopback:connected:lo\n'
		printf 'enp6s0:ethernet:connected:Wired connection 1\n'
		printf 'wlan0:wifi:disconnected:--\n'
		;;
	service-fail)
		exit 10
		;;
	esac
	;;
"connection show --active")
	printf 'Wired connection 1:uuid-wired:802-3-ethernet:enp6s0\n'
	printf 'Loopback profile:uuid-loopback:loopback:lo\n'
	;;
"connection show")
	printf 'Wired connection 1:uuid-wired:802-3-ethernet\n'
	printf 'Home WiFi:uuid-wifi:802-11-wireless\n'
	printf 'Work VPN:uuid-vpn:vpn\n'
	printf 'lo:uuid-lo-name:802-3-ethernet\n'
	printf 'Loopback profile:uuid-loopback:loopback\n'
	;;
"device wifi list --rescan no")
	printf '*:AA\\:BB\\:CC\\:DD\\:EE\\:01:Cafe\\:WiFi:83:WPA2:6:wlan0\n'
	printf ':AA\\:BB\\:CC\\:DD\\:EE\\:02:Guest WiFi:61:--:11:wlan0\n'
	printf ':AA\\:BB\\:CC\\:DD\\:EE\\:03:Cafe\\:WiFi:50:WPA3:149:wlan0\n'
	printf ':AA\\:BB\\:CC\\:DD\\:EE\\:06:Legacy WiFi:42:WEP:3:wlan0\n'
	;;
"device wifi list --rescan yes")
	printf ':AA\\:BB\\:CC\\:DD\\:EE\\:04:New WiFi:74:WPA2:1:wlan0\n'
	;;
"device wifi list ifname wlan1 --rescan yes")
	printf ':AA\\:BB\\:CC\\:DD\\:EE\\:05:Office WiFi:90:WPA2:36:wlan1\n'
	;;
"device wifi connect Guest WiFi ifname wlan0")
	printf 'wifi-open Guest WiFi\n' >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection add type wifi ifname wlan0 con-name Cafe:WiFi ssid Cafe:WiFi wifi-sec.key-mgmt wpa-psk connection.uuid "*)
	for argument do
		connection_uuid=$argument
	done
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'profile-add %s\n' "$connection_uuid" >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection add type wifi ifname wlan0 con-name Legacy WiFi ssid Legacy WiFi wifi-sec.key-mgmt none wifi-sec.wep-key-type key connection.uuid "*)
	for argument do
		connection_uuid=$argument
	done
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'profile-add %s\n' "$connection_uuid" >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection add type wifi ifname wlan0 con-name Cafe:WiFi ssid Cafe:WiFi wifi-sec.key-mgmt sae connection.uuid "*)
	for argument do
		connection_uuid=$argument
	done
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'profile-add %s\n' "$connection_uuid" >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection up uuid "*" ifname wlan0 ap AA:BB:CC:DD:EE:01 passwd-file "*)
	for argument do
		password_file=$argument
	done
	[ "$(stat -c '%a' "$password_file")" = "600" ]
	[ "$(sed -n 's/^802-11-wireless-security\.psk://p' "$password_file")" = "${DWM_TEST_PASSWORD_LINE:-correct horse battery staple}" ]
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'password-file %s\n' "$password_file" >>"$DWM_TEST_NMCLI_LOG"
	case "${DWM_TEST_NMCLI_MODE:-}" in
	wifi-fail)
		exit 4
		;;
	wifi-signal)
		kill -TERM "$PPID"
		exit 143
		;;
	esac
	printf 'wifi-secured\n' >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection up uuid "*" ifname wlan0 ap AA:BB:CC:DD:EE:06 passwd-file "*)
	for argument do
		password_file=$argument
	done
	[ "$(stat -c '%a' "$password_file")" = "600" ]
	[ "$(sed -n 's/^802-11-wireless-security\.wep-key0://p' "$password_file")" = "abcde" ]
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'password-file %s\n' "$password_file" >>"$DWM_TEST_NMCLI_LOG"
	printf 'wifi-wep\n' >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection up uuid "*" ifname wlan0 ap AA:BB:CC:DD:EE:03 passwd-file "*)
	for argument do
		password_file=$argument
	done
	[ "$(stat -c '%a' "$password_file")" = "600" ]
	[ "$(sed -n 's/^802-11-wireless-security\.psk://p' "$password_file")" = "wpa3 secret" ]
	printf '%s\n' "$*" >>"$DWM_TEST_NMCLI_ARGV_LOG"
	printf 'password-file %s\n' "$password_file" >>"$DWM_TEST_NMCLI_LOG"
	printf 'wifi-wpa3\n' >>"$DWM_TEST_NMCLI_LOG"
	;;
"connection delete uuid "*)
	printf 'profile-delete %s\n' "$*" >>"$DWM_TEST_NMCLI_LOG"
	;;
"-t -f TIMESTAMP,TYPE,UUID connection show")
	# One that is deleted once the list was read: only a new list is without it.
	[ "${DWM_TEST_NMCLI_MODE:-}" != deleted ] || grep -q '^read-profiles$' "$DWM_TEST_NMCLI_LOG" ||
		printf '1950000000:802-11-wireless:uuid-gone\n'
	printf '1700000000:802-11-wireless:uuid-old\n0:802-3-ethernet:uuid-wired\n1800000000:802-11-wireless:uuid-new\n1900000000:802-11-wireless:uuid-other\n'
	;;
"-g connection.uuid,connection.interface-name,802-11-wireless.ssid connection show uuid uuid-other uuid uuid-new uuid uuid-old")
	printf 'read-profiles\n' >>"$DWM_TEST_NMCLI_LOG"
	printf 'uuid-other\n\nSomewhere else\n\n'
	[ "${DWM_TEST_NMCLI_MODE:-}" != unread ] || exit 10
	adapter=
	[ "${DWM_TEST_NMCLI_MODE:-}" != other-adapter ] || adapter=wlan7
	[ "${DWM_TEST_NMCLI_MODE:-}" != number-adapter ] || adapter=01
	printf 'uuid-new\n%s\n%s\n\n' "$adapter" "${DWM_TEST_NMCLI_SSID:-Cafe:WiFi}"
	printf 'uuid-old\n%s\n%s\n' "$adapter" "${DWM_TEST_NMCLI_SSID:-Cafe:WiFi}"
	;;
"-g connection.uuid,connection.interface-name,802-11-wireless.ssid connection show uuid uuid-gone "*)
	printf 'read-profiles\n' >>"$DWM_TEST_NMCLI_LOG"
	printf 'Error: uuid-gone - no such connection profile.\n' >&2
	exit 10
	;;
"-g connection.interface-name,802-11-wireless.ssid,802-11-wireless-security.key-mgmt connection show uuid uuid-wifi")
	printf 'wlan7\nCafe:WiFi\nwpa-psk\n'
	;;
"-g connection.interface-name,802-11-wireless.ssid,802-11-wireless-security.key-mgmt connection show uuid uuid-vpn") printf '\n' ;;
"connection up uuid uuid-vpn")
	printf 'Error: Connection activation failed: The VPN service failed to start.\n' >&2
	exit 4
	;;
"connection up uuid uuid-new ifname wlan0")
	printf 'connect-saved uuid-new\n' >>"$DWM_TEST_NMCLI_LOG"
	case "${DWM_TEST_NMCLI_MODE:-}" in
	saved-secret)
		# In the session's language, as NetworkManager's translation has it.
		[ "${LC_ALL:-}" = C.UTF-8 ] && [ -z "${LANGUAGE:-}" ] || {
			printf 'Fehler: Geheimdaten waren erforderlich, wurden aber nicht angegeben\n' >&2
			exit 4
		}
		printf 'Error: Connection activation failed: Secrets were required, but not provided.\n' >&2
		exit 4
		;;
	saved-no-address)
		printf 'Error: Connection activation failed: IP configuration could not be reserved (no available address, timeout, etc.)\n' >&2
		exit 4
		;;
	saved-not-there)
		printf 'Error: Connection activation failed: The Wi-Fi network could not be found\n' >&2
		exit 4
		;;
	saved-gone)
		printf "Error: Connection activation failed: No network with SSID '%s' found.\n" "${DWM_TEST_NMCLI_SSID:-Cafe:WiFi}" >&2
		exit 4
		;;
	esac
	;;
"connection up uuid uuid-new ifname wlan0 passwd-file "*)
	for argument do
		password_file=$argument
	done
	[ "$(stat -c '%a' "$password_file")" = "600" ]
	grep -Fqx '802-11-wireless-security.psk:correct horse battery staple' "$password_file"
	printf 'password-file %s\nconnect-saved uuid-new with a password\n' "$password_file" >>"$DWM_TEST_NMCLI_LOG"
	[ "${DWM_TEST_NMCLI_MODE:-}" != saved-secret ] || {
		printf 'Error: Connection activation failed: Secrets were required, but not provided.\n' >&2
		exit 4
	}
	;;
"connection up uuid uuid-wifi")
	printf 'connect uuid-wifi\n' >>"$DWM_TEST_NMCLI_LOG"
	[ "${DWM_TEST_NMCLI_MODE:-}" != saved-secret ] || {
		printf 'Error: Connection activation failed: Secrets were required, but not provided.\n' >&2
		exit 4
	}
	;;
"connection up uuid uuid-wifi passwd-file "*)
	for argument do
		password_file=$argument
	done
	[ "$(stat -c '%a' "$password_file")" = "600" ]
	for secret in psk wep-key0 wep-key1 wep-key2 wep-key3; do
		grep -Fqx "802-11-wireless-security.$secret:${DWM_TEST_PASSWORD_LINE:-correct horse battery staple}" "$password_file"
	done
	printf 'password-file %s\nconnect uuid-wifi with a password\n' "$password_file" >>"$DWM_TEST_NMCLI_LOG"
	case "${DWM_TEST_NMCLI_MODE:-}" in
	saved-secret)
		printf 'Error: Connection activation failed: Secrets were required, but not provided.\n' >&2
		exit 4
		;;
	esac
	;;
"device disconnect enp6s0")
	printf 'disconnect enp6s0\n' >>"$DWM_TEST_NMCLI_LOG"
	;;
"monitor")
	if [ "${DWM_TEST_MONITOR_HOLD:-0}" = 1 ]; then
		printf '%s\n' "$$" >"$DWM_TEST_MONITOR_CHILD"
		while :; do sleep 1; done
	fi
	printf 'wlan0: connected\n'
	printf 'Networkmanager is now connected\n'
	;;
*)
	printf 'unexpected nmcli call: %s fields=%s\n' "$*" "${fields:-}" >&2
	exit 1
	;;
esac
SH
chmod +x "$work/bin/nmcli"

PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot.out"
[ "$(grep -Fxc "connectivity-protocol	1	0" "$work/snapshot.out")" -eq 1 ]
grep -Fqx "provider	network	available	delegated	NetworkManager state and user-authorized actions" "$work/snapshot.out"
grep -Fqx "network-device	enp6s0	ethernet	connected	Wired connection 1" "$work/snapshot.out"
grep -Fqx "network-profile	Work VPN	uuid-vpn	vpn	no	-" "$work/snapshot.out"
grep -Fqx "wifi-network	*	AA:BB:CC:DD:EE:01	Cafe:WiFi	83	WPA2	6	wlan0" "$work/snapshot.out"
grep -Fqx "wifi-network	-	AA:BB:CC:DD:EE:02	Guest WiFi	61	--	11	wlan0" "$work/snapshot.out"
grep -Fqx "wifi-network	-	AA:BB:CC:DD:EE:03	Cafe:WiFi	50	WPA3	149	wlan0" "$work/snapshot.out"
grep -Fqx "wifi-network	-	AA:BB:CC:DD:EE:06	Legacy WiFi	42	WEP	3	wlan0" "$work/snapshot.out"
grep -Fqx "network-profile	Wired connection 1	uuid-wired	802-3-ethernet	yes	enp6s0" "$work/snapshot.out"
grep -Fqx "network-profile	Home WiFi	uuid-wifi	802-11-wireless	no	-" "$work/snapshot.out"
# A profile named "lo" is one; the loopback device and its profile are not.
grep -Fqx "network-profile	lo	uuid-lo-name	802-3-ethernet	no	-" "$work/snapshot.out"
if grep -Fq loopback "$work/snapshot.out"; then
	printf 'The loopback device is listed.\n' >&2
	exit 1
fi

DWM_TEST_WIFI_SCAN_FAIL=1 PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot-wifi-restricted.out"
grep -Fqx "provider	network	restricted	delegated	Wi-Fi scanning is unavailable; other NetworkManager state remains readable" "$work/snapshot-wifi-restricted.out"
grep -Fqx "network-device	enp6s0	ethernet	connected	Wired connection 1" "$work/snapshot-wifi-restricted.out"
grep -Fqx "network-profile	Work VPN	uuid-vpn	vpn	no	-" "$work/snapshot-wifi-restricted.out"
if grep -Fq "wifi-network	" "$work/snapshot-wifi-restricted.out"; then
	exit 1
fi

# #285: with no network window open, the shell asks for no Wi-Fi list. Wi-Fi
# scanning failing here shows it is not even tried.
DWM_TEST_WIFI_SCAN_FAIL=1 PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --wifi no --rescan no >"$work/snapshot-no-wifi.out"
grep -Fqx "provider	network	available	delegated	NetworkManager state and user-authorized actions" "$work/snapshot-no-wifi.out"
grep -Fqx "network-device	enp6s0	ethernet	connected	Wired connection 1" "$work/snapshot-no-wifi.out"
if grep -Fq "wifi-network	" "$work/snapshot-no-wifi.out"; then
	exit 1
fi
PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" snapshot --wifi yes --rescan no >"$work/snapshot-wifi-yes.out"
grep -Fqx "wifi-network	*	AA:BB:CC:DD:EE:01	Cafe:WiFi	83	WPA2	6	wlan0" "$work/snapshot-wifi-yes.out"
if PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" snapshot --wifi maybe >/dev/null 2>&1; then
	exit 1
fi
model=$repo/config/quickshell/network/NetworkModel.qml
grep -Fq 'const wantWifi = root.visible || root.settingsVisible;' "$model"
grep -Fq 'if (!root.editorChecked && !editorCheckProcess.running) {' "$model"

DWM_TEST_NMCLI_MODE=service-fail PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot-unavailable.out"
grep -Fqx "provider	network	unavailable	read-only	NetworkManager not running" "$work/snapshot-unavailable.out"

# No NetworkManager at all: the panel names it rather than "NET unavailable"
# (#292). An empty PATH: the helper needs nothing else to say so.
mkdir -p "$work/no-nmcli"
PATH="$work/no-nmcli" "$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot-not-installed.out"
grep -Fqx "provider	network	unavailable	read-only	NetworkManager not installed" "$work/snapshot-not-installed.out"
grep -Fq 'root.providerState === "unavailable" && root.providerDetail.length > 0 ? root.providerDetail' \
	"$repo/config/quickshell/network/NetworkModel.qml" || {
		printf 'The panel does not name the missing network service.\n' >&2
		exit 1
	}

DWM_TEST_NMCLI_CONNECTION_FAIL=1 PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot-connection-failure.out"
grep -Fqx "provider	network	unavailable	read-only	NetworkManager not running" "$work/snapshot-connection-failure.out"
if grep -Fq "network-profile	" "$work/snapshot-connection-failure.out"; then
	printf 'Snapshot emitted incomplete profiles after a connection query failure.\n' >&2
	exit 1
fi

DWM_TEST_NMCLI_EMPTY_CONNECTIONS=1 PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --rescan no >"$work/snapshot-empty-connections.out"
grep -Fqx "provider	network	available	delegated	NetworkManager state and user-authorized actions" "$work/snapshot-empty-connections.out"
if grep -Fq "network-profile	" "$work/snapshot-empty-connections.out"; then
	printf 'Snapshot serialized a false profile from empty NetworkManager output.\n' >&2
	exit 1
fi

# #629: a saved network is joined with the profile used last for that name, and
# the exit status says when a password is needed.
: >"$work/nmcli.log"
connect_saved() { # MODE SSID: the status, the helper's stderr in saved.err
	saved_status=0
	DWM_TEST_NMCLI_MODE=$1 DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" connect-saved wlan0 "$2" 2>"$work/saved.err" || saved_status=$?
	printf '%s\n' "$saved_status"
}
[ "$(connect_saved '' Cafe:WiFi)" = 0 ]
grep -Fqx 'connect-saved uuid-new' "$work/nmcli.log"
# However many are saved, they are read in one call.
[ "$(grep -c '^read-profiles$' "$work/nmcli.log")" = 1 ]
[ "$(connect_saved saved-no-address Cafe:WiFi)" = 4 ]
grep -Fqx 'joined Cafe:WiFi, but it gave this computer no address' "$work/saved.err"
[ "$(connect_saved saved-not-there Cafe:WiFi)" = 4 ]
grep -Fqx 'no network named Cafe:WiFi answered' "$work/saved.err"
[ "$(connect_saved '' 'Never seen')" = 20 ]
# With 21 it names the profile, for the password.
[ "$(connect_saved saved-secret Cafe:WiFi)" = "$(printf 'saved\tuuid-new\n21')" ]
grep -Fqx 'wrong password, or the network asked for one it did not get' "$work/saved.err"
[ "$(connect_saved saved-gone Cafe:WiFi)" = 4 ]
grep -Fqx 'no network named Cafe:WiFi answered' "$work/saved.err"
[ "$(LC_ALL=de_DE.UTF-8 LANGUAGE=de connect_saved saved-secret Cafe:WiFi | tail -n 1)" = 21 ]
# The password typed then goes to that profile, on the same adapter, in a file
# that does not stay; refused too, it is asked for again.
for saved_mode in '' saved-secret; do
	: >"$work/nmcli.log"
	saved_status=0
	printf 'correct horse battery staple\n' |
		DWM_TEST_NMCLI_MODE=$saved_mode DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
			"$repo/scripts/dwm-quickshell-network" connect-saved wlan0 Cafe:WiFi uuid-new --password-stdin >/dev/null 2>&1 || saved_status=$?
	[ "$saved_status" = "${saved_mode:+21}" ] || [ "$saved_status$saved_mode" = 0 ]
	grep -Fqx 'connect-saved uuid-new with a password' "$work/nmcli.log"
	# Not looked up again: another one may have been used since.
	[ "$(grep -c '^read-profiles$' "$work/nmcli.log")" = 0 ]
	[ ! -e "$(sed -n 's/^password-file //p' "$work/nmcli.log")" ]
done
# The network's own name is no reason.
export DWM_TEST_NMCLI_SSID='password cafe'
[ "$(connect_saved saved-gone 'password cafe')" = 4 ]
grep -Fqx 'no network named password cafe answered' "$work/saved.err"
export DWM_TEST_NMCLI_SSID=password
[ "$(connect_saved saved-secret password | tail -n 1)" = 21 ]
# Names that are the same number are not the same name.
export DWM_TEST_NMCLI_SSID=01
[ "$(connect_saved '' 1)" = 20 ]
[ "$(connect_saved '' 01)" = 0 ]
unset DWM_TEST_NMCLI_SSID
# A profile bound to another adapter is none for this one, and profiles that
# cannot be read are an error, not a missing password.
[ "$(connect_saved other-adapter Cafe:WiFi)" = 20 ]
[ "$(connect_saved unread Cafe:WiFi)" = 1 ]
grep -Fqx 'the saved networks could not be read' "$work/saved.err"
# Nor is one bound to an adapter whose name is the same number.
adapter_status=0
DWM_TEST_NMCLI_MODE=number-adapter DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" connect-saved 1 Cafe:WiFi || adapter_status=$?
[ "$adapter_status" = 20 ]
# Another one deleted meanwhile does not keep this one from being found.
: >"$work/nmcli.log"
[ "$(connect_saved deleted Cafe:WiFi)" = 0 ]
[ "$(grep -c '^read-profiles$' "$work/nmcli.log")" = 2 ]
grep -Fqx 'connect-saved uuid-new' "$work/nmcli.log"

# #629: with nothing active, the saved profiles are still listed.
DWM_TEST_NMCLI_NO_ACTIVE=1 PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" snapshot --wifi no >"$work/no-active.out"
grep -Fq 'network-profile	Home WiFi	uuid-wifi	802-11-wireless	no' "$work/no-active.out" || {
	printf 'No saved profile is listed while none is active.\n' >&2
	exit 1
}

PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" snapshot --rescan yes >"$work/wifi-rescan.out"
grep -Fqx "wifi-network	-	AA:BB:CC:DD:EE:04	New WiFi	74	WPA2	1	wlan0" "$work/wifi-rescan.out"

PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" snapshot --rescan yes wlan1 >"$work/wifi-ifname.out"
grep -Fqx "wifi-network	-	AA:BB:CC:DD:EE:05	Office WiFi	90	WPA2	36	wlan1" "$work/wifi-ifname.out"

DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
	PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:02 "Guest WiFi"
grep -Fqx "wifi-open Guest WiFi" "$work/nmcli.log"
# #484: no connect path saves the clicked access point's BSSID in the
# profile. The stub's patterns match the exact arguments, so a call that still
# passed "bssid" or "802-11-wireless.bssid" would be an unexpected nmcli call;
# the argv log is checked as well after the secured connects below.

: >"$work/nmcli.log"
printf '%s\n' "correct horse battery staple" |
	DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
		DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" \
		PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:01 "Cafe:WiFi" --password-stdin WPA2
grep -Fqx "wifi-secured" "$work/nmcli.log"
password_file=$(sed -n 's/^password-file //p' "$work/nmcli.log")
[ -n "$password_file" ]
[ ! -e "$password_file" ]
grep -Fq "connection add type wifi ifname wlan0 con-name Cafe:WiFi " "$work/nmcli-argv.log"
grep -Fq " ap AA:BB:CC:DD:EE:01 " "$work/nmcli-argv.log"
if grep -Fq "bssid" "$work/nmcli-argv.log"; then
	printf 'wifi-connect saved the BSSID in the profile (#484):\n' >&2
	cat "$work/nmcli-argv.log" >&2
	exit 1
fi

if printf '%s\n' "enterprise secret" |
	PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:09 "Enterprise WiFi" --password-stdin "WPA2 802.1X" \
		2>"$work/enterprise.err"; then
	exit 1
fi
grep -Fqx "enterprise Wi-Fi must be configured in the delegated NetworkManager editor" "$work/enterprise.err"
if grep -Fq "Enterprise WiFi" "$work/nmcli.log"; then
	exit 1
fi
if grep -Fq "correct horse battery staple" "$work/nmcli-argv.log"; then
	exit 1
fi

: >"$work/nmcli.log"
: >"$work/nmcli-argv.log"
if printf '%s\n' "correct horse battery staple" |
	DWM_TEST_NMCLI_MODE=wifi-fail \
		DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
		DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" \
		PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:01 "Cafe:WiFi" --password-stdin WPA2; then
	exit 1
fi
grep -Fq "profile-delete connection delete uuid " "$work/nmcli.log"
password_file=$(sed -n 's/^password-file //p' "$work/nmcli.log")
[ -n "$password_file" ]
[ ! -e "$password_file" ]
if grep -Fq "correct horse battery staple" "$work/nmcli-argv.log"; then
	exit 1
fi

: >"$work/nmcli.log"
: >"$work/nmcli-argv.log"
printf '%s\n' "abcde" |
	DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
		DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" \
		PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:06 "Legacy WiFi" --password-stdin WEP
grep -Fqx "wifi-wep" "$work/nmcli.log"
password_file=$(sed -n 's/^password-file //p' "$work/nmcli.log")
[ -n "$password_file" ]
[ ! -e "$password_file" ]
if grep -Fq "abcde" "$work/nmcli-argv.log"; then
	exit 1
fi

: >"$work/nmcli.log"
: >"$work/nmcli-argv.log"
printf '%s\n' "wpa3 secret" |
	DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
		DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" \
		PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:03 "Cafe:WiFi" --password-stdin WPA3
grep -Fqx "wifi-wpa3" "$work/nmcli.log"
password_file=$(sed -n 's/^password-file //p' "$work/nmcli.log")
[ -n "$password_file" ]
[ ! -e "$password_file" ]
if grep -Fq "wpa3 secret" "$work/nmcli-argv.log"; then
	exit 1
fi

: >"$work/nmcli.log"
: >"$work/nmcli-argv.log"
if printf '%s\n' "correct horse battery staple" |
	DWM_TEST_NMCLI_MODE=wifi-signal \
		DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
		DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" \
		PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:01 "Cafe:WiFi" --password-stdin WPA2; then
	exit 1
fi
grep -Fq "profile-delete connection delete uuid " "$work/nmcli.log"
password_file=$(sed -n 's/^password-file //p' "$work/nmcli.log")
[ -n "$password_file" ]
[ ! -e "$password_file" ]

PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" monitor >"$work/monitor.out"
grep -Fqx "wlan0: connected" "$work/monitor.out"
grep -Fqx "Networkmanager is now connected" "$work/monitor.out"

# The owner crashes (SIGKILL) and the helper is not killed with it: the watchdog's
# backstop loop ends the monitor. It checks every 5 s by default (Sync Sprint 12
# S12-07); a short interval keeps this test quick.
DWM_TEST_MONITOR_HOLD=1 DWM_TEST_MONITOR_CHILD="$work/monitor-child.pid" LYONA_PARENT_BOUND_INTERVAL=0.2 \
	PATH="$work/bin:$PATH" sh -c '"$1" monitor & echo $! >"$2"; wait' sh \
	"$repo/scripts/dwm-quickshell-network" "$work/monitor-helper.pid" &
monitor_owner=$!
i=0
while [ "$i" -lt 100 ]; do
	[ -s "$work/monitor-helper.pid" ] && [ -s "$work/monitor-child.pid" ] && break
	i=$((i + 1))
	sleep 0.02
done
[ -s "$work/monitor-helper.pid" ]
[ -s "$work/monitor-child.pid" ]
monitor_helper=$(cat "$work/monitor-helper.pid")
monitor_child=$(cat "$work/monitor-child.pid")
pid_running() {
	[ -r "/proc/$1/stat" ] || return 1
	state=$(sed 's/^.*) //' "/proc/$1/stat" | awk '{ print $1 }')
	[ "$state" != Z ]
}
kill -KILL "$monitor_owner"
wait "$monitor_owner" 2>/dev/null || :
i=0
while [ "$i" -lt 100 ]; do
	if ! pid_running "$monitor_helper" && ! pid_running "$monitor_child"; then
		break
	fi
	i=$((i + 1))
	sleep 0.02
done
if pid_running "$monitor_helper" || pid_running "$monitor_child"; then
	printf 'Parent-bound NetworkManager monitor survived its owner.\n' >&2
	kill -TERM "$monitor_helper" "$monitor_child" 2>/dev/null || :
	exit 1
fi

DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
	PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" connect uuid-wifi
grep -Fqx "connect uuid-wifi" "$work/nmcli.log"
# One whose password was refused says so, and names its network; a profile that
# is not Wi-Fi fails with nmcli's own reason.
connect_status=0
DWM_TEST_NMCLI_MODE=saved-secret DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" connect uuid-wifi >"$work/connect.out" 2>"$work/connect.err" || connect_status=$?
[ "$connect_status" = 21 ]
grep -Fqx 'network	wlan7	wpa-psk	Cafe:WiFi' "$work/connect.out"
[ "$(sed -n 1p "$work/connect.err")" = 'wrong password, or the network asked for one it did not get' ]
# With the password typed for it, which goes in a file that does not stay.
for connect_mode in '' saved-secret; do
	: >"$work/nmcli.log"
	connect_status=0
	printf 'correct horse battery staple\n' |
		DWM_TEST_NMCLI_MODE=$connect_mode DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
			"$repo/scripts/dwm-quickshell-network" connect uuid-wifi --password-stdin \
			>"$work/connect.out" 2>"$work/connect.err" || connect_status=$?
	[ "$connect_status" = "${connect_mode:+21}" ] || [ "$connect_status$connect_mode" = 0 ]
	grep -Fqx 'connect uuid-wifi with a password' "$work/nmcli.log"
	[ ! -e "$(sed -n 's/^password-file //p' "$work/nmcli.log")" ]
done
# nmcli reads backslashes in that file as escapes and drops spaces at the ends:
# both are escaped, for a saved profile and a new one (the stub compares).
export DWM_TEST_PASSWORD_LINE='\040 back\\slash\\040 \040'
printf '%s\n' '  back\slash\040  ' |
	DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" connect uuid-wifi --password-stdin
printf '%s\n' '  back\slash\040  ' |
	DWM_TEST_NMCLI_LOG="$work/nmcli.log" DWM_TEST_NMCLI_ARGV_LOG="$work/nmcli-argv.log" PATH="$work/bin:$PATH" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect wlan0 AA:BB:CC:DD:EE:01 "Cafe:WiFi" --password-stdin WPA2
unset DWM_TEST_PASSWORD_LINE
if printf '\n' | PATH="$work/bin:$PATH" "$repo/scripts/dwm-quickshell-network" connect uuid-wifi --password-stdin 2>/dev/null; then
	exit 1
fi
connect_status=0
DWM_TEST_NMCLI_LOG="$work/nmcli.log" PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" connect uuid-vpn >"$work/connect.out" 2>"$work/connect.err" || connect_status=$?
[ "$connect_status" = 4 ]
[ ! -s "$work/connect.out" ]
grep -Fqx 'Error: Connection activation failed: The VPN service failed to start.' "$work/connect.err"

: >"$work/nmcli.log"
DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
	PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" disconnect enp6s0
grep -Fqx "disconnect enp6s0" "$work/nmcli.log"

: >"$work/nmcli.log"
DWM_TEST_NMCLI_LOG="$work/nmcli.log" \
	PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" forget uuid-wifi
grep -Fqx "profile-delete connection delete uuid uuid-wifi" "$work/nmcli.log"

if PATH="$work/bin" "$repo/scripts/dwm-quickshell-network" editor 2>"$work/editor.err"; then
	exit 1
fi
grep -Fqx "nm-connection-editor not found" "$work/editor.err"

cat >"$work/bin/nm-connection-editor" <<'SH'
#!/bin/sh
printf '%s\n' editor >"$DWM_TEST_EDITOR_LOG"
SH
chmod +x "$work/bin/nm-connection-editor"

DWM_TEST_EDITOR_LOG="$work/editor.log" \
	PATH="$work/bin:$PATH" \
	"$repo/scripts/dwm-quickshell-network" editor
grep -Fqx editor "$work/editor.log"

# ── Hidden networks (#471) ──────────────────────────────────────────────
#
# wifi-connect-hidden: a hidden profile, the password only in a 0600 file
# passed as passwd-file (never argv), deleted on failure with a plain reason;
# a missing adapter and bad input refused before NetworkManager is touched.
hidden=$work/hidden
mkdir -p "$hidden/bin"
cat >"$hidden/bin/nmcli" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>"$HIDDEN_ARGV"
case "$*" in
'-t -f DEVICE,TYPE device status') printf 'wlan0:wifi\neth0:ethernet\n' ;;
'connection add '*) ;;
'connection up '*)
	file=
	previous=
	for argument in "$@"; do
		[ "$previous" != passwd-file ] || file=$argument
		previous=$argument
	done
	if [ -n "$file" ]; then
		[ "$(stat -c %a "$file")" = 600 ] || { echo "password file mode $(stat -c %a "$file")" >&2; exit 9; }
		printf 'file %s %s\n' "$file" "$(cat "$file")" >>"$HIDDEN_LOG"
	fi
	case ${HIDDEN_RESULT:-ok} in
	wrong | stuck) echo 'Error: Connection activation failed: Secrets were required, but not provided.' >&2; exit 4 ;;
	absent) echo 'Error: Connection activation failed: No network with SSID found.' >&2; exit 10 ;;
	esac
	;;
'connection delete '*)
	printf 'deleted\n' >>"$HIDDEN_LOG"
	[ "${HIDDEN_RESULT:-ok}" != "stuck" ] || exit 8
	;;
*) echo "unexpected nmcli call: $*" >&2; exit 99 ;;
esac
SH
chmod +x "$hidden/bin/nmcli"
hidden_join() { # PASSWORD ARGS...
	hidden_password=$1
	shift
	: >"$hidden/argv"
	: >"$hidden/log"
	hidden_status=0
	printf '%s\n' "$hidden_password" | env PATH="$hidden/bin:$PATH" HIDDEN_ARGV="$hidden/argv" \
		HIDDEN_LOG="$hidden/log" HIDDEN_RESULT="$hidden_result" \
		"$repo/scripts/dwm-quickshell-network" wifi-connect-hidden "$@" \
		>"$hidden/out" 2>"$hidden/err" || hidden_status=$?
}
hidden_result=ok
hidden_join 'correct horse battery' wlan0 'Back Office' wpa-psk --password-stdin
[ "$hidden_status" = 0 ] || fail "hidden join: $(cat "$hidden/err")"
grep -Fq 'connection add type wifi ifname wlan0 con-name Back Office ssid Back Office 802-11-wireless.hidden yes connection.uuid ' \
	"$hidden/argv" || fail "no hidden profile: $(cat "$hidden/argv")"
grep -Fq 'wifi-sec.key-mgmt wpa-psk' "$hidden/argv" || fail 'no WPA key management'
grep -Fq '802-11-wireless-security.psk:correct horse battery' "$hidden/log" || fail 'the password file'
hidden_file=$(sed -n 's/^file \([^ ]*\) .*/\1/p' "$hidden/log")
[ -n "$hidden_file" ] || fail 'no password file was used'
[ ! -e "$hidden_file" ] || fail 'the password file was left behind'
if grep -Fq 'correct horse' "$hidden/argv"; then fail 'the password was in argv'; fi
if grep -Fq deleted "$hidden/log"; then fail 'a profile that connected was deleted'; fi
hidden_join ' back\slash ' wlan0 'Back Office' wpa-psk --password-stdin
grep -Fq '802-11-wireless-security.psk:\040back\\slash\040' "$hidden/log" || fail 'the password was not escaped'
# WPA3 and open.
hidden_join 'any length works' wlan0 'Lab' sae --password-stdin
[ "$hidden_status" = 0 ] || fail "a WPA3 join: $(cat "$hidden/err")"
grep -Fq 'wifi-sec.key-mgmt sae' "$hidden/argv" || fail 'no WPA3 key management'
hidden_join '' wlan0 'Open Lab' open
[ "$hidden_status" = 0 ] || fail "an open join: $(cat "$hidden/err")"
if grep -Fq 'key-mgmt' "$hidden/argv" || grep -Fq passwd-file "$hidden/argv"; then fail 'an open network got security'; fi
# A wrong password: the profile goes, and the reason is plain.
hidden_result=wrong
hidden_join 'not the password' wlan0 'Back Office' wpa-psk --password-stdin
[ "$hidden_status" != 0 ] || fail 'a wrong password succeeded'
grep -Fq deleted "$hidden/log" || fail 'the failed profile was kept'
grep -Fq 'wrong password' "$hidden/err" || fail "the reason: $(cat "$hidden/err")"
hidden_result=absent
hidden_join 'correct horse battery' wlan0 'Nowhere' wpa-psk --password-stdin
grep -Fq 'no network named Nowhere answered' "$hidden/err" || fail "the reason: $(cat "$hidden/err")"
# A failed profile that cannot be deleted: named, and tried again on exit.
hidden_result=stuck
hidden_join 'not the password' wlan0 'Back Office' wpa-psk --password-stdin
[ "$hidden_status" != 0 ] || fail 'a stuck failure succeeded'
grep -Fq 'could not be removed; remove it with: nmcli connection delete uuid ' "$hidden/err" ||
	fail "a profile left behind was not named: $(cat "$hidden/err")"
[ "$(grep -c deleted "$hidden/log")" = 2 ] || fail "the delete was not tried again on exit: $(cat "$hidden/log")"
hidden_result=ok
# Refused before NetworkManager is asked to change anything.
hidden_refused() { # MESSAGE PASSWORD ARGS...
	hidden_message=$1
	shift
	hidden_join "$@"
	[ "$hidden_status" != 0 ] || fail "accepted: $*"
	grep -Fq -- "$hidden_message" "$hidden/err" || fail "for $*: expected '$hidden_message', got $(cat "$hidden/err")"
	if grep -q '^connection ' "$hidden/argv"; then fail "a profile was made for: $*"; fi
}
hidden_refused 'no Wi-Fi adapter named wlan9' 'correct horse battery' wlan9 'Back Office' wpa-psk --password-stdin
hidden_refused 'no Wi-Fi adapter named eth0' 'correct horse battery' eth0 'Back Office' wpa-psk --password-stdin
hidden_refused 'a WPA password is 8 to 63 characters' 'short' wlan0 'Back Office' wpa-psk --password-stdin
hidden_refused '64-character WPA key must be hexadecimal' "$(printf 'z%.0s' $(seq 64))" wlan0 'Back Office' wpa-psk --password-stdin
hidden_refused 'the network name must be 1 to 32 bytes' 'correct horse battery' wlan0 "$(printf 'n%.0s' $(seq 33))" wpa-psk --password-stdin
hidden_refused 'the network name must be 1 to 32 bytes' 'correct horse battery' wlan0 '' wpa-psk --password-stdin
hidden_refused 'control character' 'correct horse battery' wlan0 "$(printf 'bad\tname')" wpa-psk --password-stdin
hidden_refused 'security must be open, wpa-psk or sae' 'x' wlan0 'Corp' wpa-eap --password-stdin
hidden_refused 'needs --password-stdin' '' wlan0 'Back Office' wpa-psk
hidden_refused 'takes no password' 'x' wlan0 'Open Lab' open --password-stdin
hidden_refused 'Wi-Fi password required on stdin' '' wlan0 'Back Office' wpa-psk --password-stdin
# A 32-byte name of multibyte characters is accepted; 33 bytes is not.
hidden_join 'correct horse battery' wlan0 "$(printf 'é%.0s' $(seq 16))" wpa-psk --password-stdin
[ "$hidden_status" = 0 ] || fail "a 32-byte name: $(cat "$hidden/err")"

printf 'Quickshell network helper: PASS\n'
