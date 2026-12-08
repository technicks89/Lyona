#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
helper="$repo/scripts/dwm-settings-input"
work=$(mktemp -d)
watch_test_owner_pid=
watch_test_owner_identity=
declare -a watch_test_identities=()

identity_is_live() {
	local identity=$1 pid=${1%%:*} starttime=${1#*:} stat rest
	local -a fields=()
	[[ $pid =~ ^[1-9][0-9]*$ && $starttime =~ ^[0-9]+$ ]] || return 1
	{ IFS= read -r stat <"/proc/$pid/stat"; } 2>/dev/null || return 1
	rest=${stat##*) }
	read -r -a fields <<<"$rest"
	[[ ${#fields[@]} -ge 20 && ${fields[0]} != Z && ${fields[19]} == "$starttime" ]]
}

cleanup_test() {
	local identity
	if [[ -n $watch_test_owner_identity ]] && identity_is_live "$watch_test_owner_identity"; then
		kill -KILL "${watch_test_owner_identity%%:*}" 2>/dev/null || true
	fi
	if [[ -n $watch_test_owner_pid ]]; then
		wait "$watch_test_owner_pid" 2>/dev/null || true
	fi
	for identity in "${watch_test_identities[@]}"; do
		identity_is_live "$identity" || continue
		kill -KILL "${identity%%:*}" 2>/dev/null || true
	done
	rm -rf "$work"
}

trap cleanup_test EXIT
# A failure that set -e ends silently says where (Full suite run 39273890621:
# exit 141 with no message). Top level only, without errtrace: inside a
# function or $(...), a failure the caller handles is not a test failure.
trap 'printf "test-settings-input.sh: line %s exited %s: %s\n" "$LINENO" "$?" "$BASH_COMMAND" >&2' ERR
mkdir -p "$work/bin" "$work/home/.config/lyona" "$work/runtime"
chmod 700 "$work/runtime"

cat >"$work/devices" <<'EOF'
⎡ Virtual core pointer                     id=2    [master pointer  (3)]
⎜   ↳ Mouse, Wild [Name]                   id=12   [slave  pointer  (2)]
⎜   ↳ Portable TouchPad                    id=14   [slave  pointer  (2)]
⎜   ↳ Node-less Pointer                    id=15   [slave  pointer  (2)]
⎣ Virtual core keyboard                    id=3    [master keyboard (2)]
    ↳ Keyboard with spaces                 id=13   [slave  keyboard (3)]
EOF

cat >"$work/devices-ascii" <<'EOF'
+ Virtual core pointer                     id=2    [master pointer  (3)]
|   + Mouse, Wild [Name]                   id=12   [slave  pointer  (2)]
|   + Portable TouchPad                    id=14   [slave  pointer  (2)]
|   + Node-less Pointer                    id=15   [slave  pointer  (2)]
+ Virtual core keyboard                    id=3    [master keyboard (2)]
    + Keyboard with spaces                 id=13   [slave  keyboard (3)]
EOF

cat >"$work/bin/xinput" <<'EOF'
#!/bin/sh
case $1 in
--list)
	[ "${TEST_FAIL_LIST:-0}" != 1 ] || exit 1
	cat "$TEST_DEVICES"
	;;
list-props)
	if [ "${TEST_DISAPPEAR_ID:-}" = "$2" ]; then
		count=$(cat "$TEST_COUNTER" 2>/dev/null || printf 0)
		count=$((count + 1))
		printf '%s\n' "$count" >"$TEST_COUNTER"
		[ "$count" -lt 2 ] || exit 1
	fi
	case $2 in
	12) cat <<'PROPS'
Device 'Mouse, Wild [Name]':
	Device Product ID (101): 1133, 49291
	Device Node (102): "/dev/input/event9"
	libinput Accel Speed (300): 0.000000
	libinput Accel Speed Default (301): 0.000000
	libinput Natural Scrolling Enabled (302): 0
	libinput Natural Scrolling Enabled Default (303): 0
	libinput Tapping Enabled (304): 1
	libinput Tapping Enabled Default (305): 1
PROPS
		;;
	13) cat <<'PROPS'
Device 'Keyboard with spaces':
	Device Product ID (101): 1234, 5678
	Device Node (102): "/dev/input/event10"
PROPS
		;;
	14) cat <<'PROPS'
Device 'Portable TouchPad':
	Device Product ID (101): 2222, 3333
	Device Node (102): "/dev/input/event11"
	libinput Accel Speed (300): 0.000000
	libinput Accel Speed Default (301): 0.000000
	libinput Natural Scrolling Enabled (302): 1
	libinput Natural Scrolling Enabled Default (303): 0
	libinput Tapping Enabled (304): 1
	libinput Tapping Enabled Default (305): 1
PROPS
		;;
	15) cat <<'PROPS'
Device 'Node-less Pointer':
	Device Product ID (101): 4444, 5555
	libinput Accel Speed (300): 0.000000
	libinput Accel Speed Default (301): 0.000000
PROPS
		;;
	esac
	;;
set-prop)
	[ "${TEST_FAIL_SET:-0}" != 1 ] || exit 1
	if [ -n "${TEST_TIMING_LOG:-}" ]; then
		printf 'apply %s\n' "$(date +%s%N)" >>"$TEST_TIMING_LOG"
	fi
	printf 'xinput %s\n' "$*" >>"$TEST_LOG"
	;;
*) exit 2 ;;
esac
EOF

cat >"$work/bin/setxkbmap" <<'EOF'
#!/bin/sh
case " $* " in
*' -query '*)
	[ "${TEST_FAIL_QUERY:-0}" != 1 ] || exit 1
	if [ "${TEST_QUERY_SPLIT:-0}" = 1 ]; then
		# Two writes with a pause: the reader has its line before the rest
		# arrives, so a reader that exits early closes the pipe on us (#485).
		printf 'rules: evdev\nmodel: pc105\nlayout: %s\n' "${TEST_LAYOUT-us}"
		sleep 0.3
		printf 'options: %s\n' "${TEST_OPTIONS-caps:escape}"
	else
		printf 'rules: evdev\nmodel: pc105\nlayout: %s\noptions: %s\n' "${TEST_LAYOUT-us}" "${TEST_OPTIONS-caps:escape}"
	fi
	;;
*) [ "${TEST_FAIL_SET:-0}" != 1 ] || exit 1; printf 'setxkbmap %s\n' "$*" >>"$TEST_LOG" ;;
esac
EOF

cat >"$work/bin/dwm-xkbset" <<'EOF'
#!/bin/sh
set -eu
command_arg=${1:-}
state=${TEST_XKBSET_STATE:?}
[ "${TEST_XKBSET_HANG:-0}" != 1 ] || sleep 30
set -- $(cat "$state")
accessx=$1
sticky=$2
slow=$3
bounce=$4
mouse=$5
if [ "$command_arg" = q ]; then
	[ "${TEST_XKBSET_EMPTY:-0}" != 1 ] || exit 0
	onoff() { [ "$1" = 1 ] && printf On || printf Off; }
	printf 'Mouse-Keys = %s\n' "$(onoff "$mouse")"
	printf 'Accessibility Features (AccessX) = %s\n' "$(onoff "$accessx")"
	printf 'Sticky-Keys = %s\n' "$(onoff "$sticky")"
	printf 'Slow-Keys = %s\n' "$(onoff "$slow")"
	[ "${TEST_XKBSET_INCOMPLETE:-0}" = 1 ] ||
		printf 'Bounce-Keys = %s\n' "$(onoff "$bounce")"
	exit 0
fi
[ "${TEST_XKBSET_SET_HANG:-0}" != 1 ] || sleep 30
[ "${TEST_FAIL_XKBSET_SET:-0}" != 1 ] || exit 1
case $command_arg in
a) accessx=1 ;;
-a) accessx=0 ;;
st) sticky=1 ;;
-st) sticky=0 ;;
sl) slow=1 ;;
-sl) slow=0 ;;
bo) bounce=1 ;;
-bo) bounce=0 ;;
m) mouse=1 ;;
-m) mouse=0 ;;
*) exit 2 ;;
esac
printf '%s %s %s %s %s\n' "$accessx" "$sticky" "$slow" "$bounce" "$mouse" >"$state"
printf 'dwm-xkbset %s\n' "$command_arg" >>"$TEST_LOG"
EOF

cat >"$work/bin/udevadm" <<'EOF'
#!/bin/sh
case ${1:-} in
info)
	if [ "${TEST_UNSTABLE:-0}" = 1 ]; then
		exit 0
	fi
	case "$*" in
	*event9*) printf 'ID_PATH=pci-test-mouse\n' ;;
	*event10*) printf 'ID_SERIAL=test-keyboard\n' ;;
	*event11*) printf 'ID_PATH=pci-test-touchpad\n' ;;
	esac
	;;
monitor)
		if [ -n "${TEST_WATCH_MONITOR_ID:-}" ]; then
			[ "${TEST_WATCH_MONITOR_EXIT:-0}" != 1 ] || exit 0
			stat=$(cat "/proc/$$/stat")
			rest=${stat##*) }
			set -- $rest
			trap '' TERM
			printf '%s:%s\n' "$$" "${20}" >"$TEST_WATCH_MONITOR_ID"
			printf 'ACTION=change\n'
			exec "$TEST_SLEEP_BIN" 60
		fi
		if [ "${TEST_UDEV_BLOCK:-0}" = 1 ]; then
			trap 'exit 0' HUP INT TERM
			while :; do sleep 0.1; done
		fi
		if [ -n "${TEST_UDEV_DELAY:-}" ]; then
			printf 'ACTION=add\n'
			sleep "$TEST_UDEV_DELAY"
			if [ -n "${TEST_TIMING_LOG:-}" ]; then
				printf 'event %s\n' "$(date +%s%N)" >>"$TEST_TIMING_LOG"
			fi
			printf 'ACTION=change\n'
		else
			printf '%b\n' "${TEST_UDEV_EVENTS:-ACTION=add}"
		fi
		;;
*) exit 2 ;;
esac
EOF
chmod +x "$work/bin/"*
printf '0 0 0 1 0\n' >"$work/xkbset.state"

cat >"$work/watch-owner" <<'EOF'
#!/bin/bash
set -euo pipefail
identity_file=$1
shift
owner_file=$identity_file.owner
stat=$(<"/proc/$$/stat")
rest=${stat##*) }
read -r -a fields <<<"$rest"
printf '%s:%s\n' "$$" "${fields[19]}" >"$owner_file"
"$@" "$$" "${fields[19]}" &
child=$!
for ((attempt = 0; attempt < 50; attempt++)); do
	if IFS= read -r stat <"/proc/$child/stat" 2>/dev/null; then
		rest=${stat##*) }
		read -r -a fields <<<"$rest"
		if [[ ${#fields[@]} -ge 20 && ${fields[0]} != Z && ${fields[19]} =~ ^[0-9]+$ ]]; then
			printf '%s:%s\n' "$child" "${fields[19]}" >"$identity_file"
			wait "$child"
			exit $?
		fi
	fi
	sleep 0.01
done
kill -KILL "$child" 2>/dev/null || true
wait "$child" 2>/dev/null || true
exit 1
EOF
chmod +x "$work/watch-owner"

env_common=(
	# The owner-death backstop is 5 s by default; the owner-exit cases below test
	# that it works, not how long it waits.
	LYONA_PARENT_BOUND_INTERVAL=0.2
	DISPLAY=:88
	HOME="$work/home"
	XDG_CONFIG_HOME="$work/home/.config"
	XDG_RUNTIME_DIR="$work/runtime"
	PATH="$work/bin:/usr/bin:/bin"
	TEST_DEVICES="$work/devices"
	TEST_LOG="$work/actions.log"
	TEST_COUNTER="$work/list-props.count"
	TEST_XKBSET_STATE="$work/xkbset.state"
)

env "${env_common[@]}" "$helper" discover >"$work/discover"
grep -Fqx 'input-protocol	1' "$work/discover"
grep -Fqx $'device\taccessx\tsession\taccessibility\tKeyboard accessibility' "$work/discover"
grep -Fqx $'setting\taccessx\taccessx-shortcuts\tAccessibility shortcuts\tboolean\t0\t0\t0\t1' "$work/discover"
grep -Fqx $'setting\taccessx\tsticky-keys\tSticky keys\tboolean\t0\t0\t0\t1' "$work/discover"
grep -Fqx $'setting\taccessx\tslow-keys\tSlow keys\tboolean\t0\t0\t0\t1' "$work/discover"
grep -Fqx $'setting\taccessx\tbounce-keys\tBounce keys\tboolean\t1\t1\t0\t1' "$work/discover"
grep -Fqx $'setting\taccessx\tmouse-keys\tMouse keys\tboolean\t0\t0\t0\t1' "$work/discover"

env "${env_common[@]}" TEST_XKBSET_INCOMPLETE=1 "$helper" discover \
	>"$work/discover-incomplete-xkbset"
grep -Fqx $'unsupported\taccessx\tbounce-keys\tdwm-xkbset did not report this XKB control' \
	"$work/discover-incomplete-xkbset"
grep -Fq $'setting\taccessx\tsticky-keys\tSticky keys\tboolean' \
	"$work/discover-incomplete-xkbset"
env "${env_common[@]}" TEST_XKBSET_EMPTY=1 "$helper" discover \
	>"$work/discover-empty-xkbset"
[ "$(grep -Fc $'unsupported\taccessx\t' "$work/discover-empty-xkbset")" = 5 ]
env "${env_common[@]}" TEST_XKBSET_HANG=1 "$helper" discover \
	>"$work/discover-hanging-xkbset"
grep -Fqx $'unsupported\taccessx\taccessx\tKeyboard accessibility controls need dwm-xkbset and an X11 session' \
	"$work/discover-hanging-xkbset"
grep -Fq $'pointer\tMouse, Wild [Name]' "$work/discover-hanging-xkbset"
grep -Fq $'pointer	Mouse, Wild [Name]' "$work/discover"
grep -Fq $'keyboard	Keyboard with spaces' "$work/discover"
grep -Fq $'touchpad	Portable TouchPad' "$work/discover"
grep -Fq $'pointer-speed	Pointer acceleration / speed	number	0.000000	0.000000	-1	1' "$work/discover"
grep -Fq $'keyboard-layout	Keyboard layout	text	us	us	0	0' "$work/discover"

# A failed device query must fail loudly, not silently report zero devices --
# this is what lets dwm-settings-provider's input_snapshot_valid() tell a
# genuinely empty snapshot from one where xinput just died mid-scan.
if env "${env_common[@]}" TEST_FAIL_LIST=1 "$helper" discover \
	>"$work/discover-list-failure" 2>"$work/discover-list-failure.err"; then
	printf 'input discovery succeeded after the XInput device query failed\n' >&2
	exit 1
fi
[[ ! -s $work/discover-list-failure ]]
grep -Fqx 'dwm-settings-input: unable to query XInput devices' \
	"$work/discover-list-failure.err"

mouse_key=$(awk -F '\t' '$1 == "device" && $4 == "pointer" {print $2; exit}' "$work/discover")
keyboard_key=$(awk -F '\t' '$1 == "device" && $4 == "keyboard" {print $2}' "$work/discover")
nodeless_key=$(awk -F '\t' '$1 == "device" && $5 == "Node-less Pointer" {print $2}' "$work/discover")
[[ $mouse_key =~ ^[0-9a-f]{16}$ ]]
[[ $keyboard_key =~ ^[0-9a-f]{16}$ ]]
grep -Fq $'unsupported\t'"$nodeless_key"$'\tpersistence\tNo stable udev serial' "$work/discover"

bash_bin=$(command -v bash)
no_setxkbmap_bin="$work/no-setxkbmap-bin"
mkdir -p "$no_setxkbmap_bin"
cp "$work/bin/xinput" "$work/bin/udevadm" "$no_setxkbmap_bin/"
for tool in awk cat dirname mktemp rm sed sha256sum tr; do
	ln -s "$(command -v "$tool")" "$no_setxkbmap_bin/$tool"
done
env "${env_common[@]}" PATH="$no_setxkbmap_bin" \
	"$bash_bin" "$helper" discover >"$work/discover-no-setxkbmap"
grep -Fq $'unsupported\t'"$keyboard_key"$'\tkeyboard-layout\tsetxkbmap is unavailable' \
	"$work/discover-no-setxkbmap"
grep -Fq $'unsupported\t'"$keyboard_key"$'\tmodifier-options\tsetxkbmap is unavailable' \
	"$work/discover-no-setxkbmap"
grep -Fqx $'unsupported\taccessx\taccessx\tKeyboard accessibility controls need dwm-xkbset and an X11 session' \
	"$work/discover-no-setxkbmap"
env "${env_common[@]}" TEST_FAIL_QUERY=1 "$helper" discover >"$work/discover-query-failure"
grep -Fq $'unsupported\t'"$keyboard_key"$'\tkeyboard-layout\tsetxkbmap could not query this keyboard' \
	"$work/discover-query-failure"
grep -Fq $'unsupported\t'"$keyboard_key"$'\tmodifier-options\tsetxkbmap could not query this keyboard' \
	"$work/discover-query-failure"
env "${env_common[@]}" TEST_LAYOUT= "$helper" discover >"$work/discover-empty-layout"
grep -Fq $'unsupported\t'"$keyboard_key"$'\tkeyboard-layout\tsetxkbmap did not report a keyboard layout' \
	"$work/discover-empty-layout"
grep -Fq $'setting\t'"$keyboard_key"$'\tmodifier-options\tModifier options\ttext\tcaps:escape' \
	"$work/discover-empty-layout"
expected_mouse_key=$(printf '%s' 'pointer|Mouse, Wild [Name]|1133, 49291|path:pci-test-mouse' | sha256sum | awk '{print substr($1, 1, 16)}')
expected_keyboard_key=$(printf '%s' 'keyboard|Keyboard with spaces|1234, 5678|serial:test-keyboard' | sha256sum | awk '{print substr($1, 1, 16)}')
[[ $mouse_key == "$expected_mouse_key" ]]
[[ $keyboard_key == "$expected_keyboard_key" ]]

env "${env_common[@]}" "$helper" preview sticky-revert 5 accessx sticky-keys 1 >/dev/null
grep -Fqx '0 1 0 1 0' "$work/xkbset.state"
env "${env_common[@]}" "$helper" revert sticky-revert >/dev/null
grep -Fqx '0 0 0 1 0' "$work/xkbset.state"

env "${env_common[@]}" "$helper" preview sticky-keep 5 accessx sticky-keys 1 >/dev/null
env "${env_common[@]}" "$helper" keep sticky-keep >/dev/null
grep -Fqx $'accessx\tsticky-keys\t1\t0' \
	"$work/home/.config/lyona/input-settings.conf"
printf '0 0 0 1 0\n' >"$work/xkbset.state"
env "${env_common[@]}" "$helper" apply-saved
grep -Fqx '0 1 0 1 0' "$work/xkbset.state"
env "${env_common[@]}" "$helper" reset accessx sticky-keys >/dev/null
grep -Fqx '0 0 0 1 0' "$work/xkbset.state"
if [[ -f $work/home/.config/lyona/input-settings.conf ]] &&
	grep -Fq $'accessx\tsticky-keys\t' "$work/home/.config/lyona/input-settings.conf"; then
	printf 'sticky-keys reset left a persisted override\n' >&2
	exit 1
fi

if env "${env_common[@]}" TEST_FAIL_XKBSET_SET=1 "$helper" preview sticky-failure 5 \
	accessx sticky-keys 1 2>"$work/sticky-failure.err"; then
	printf 'failed XKB accessibility preview reported success\n' >&2
	exit 1
fi
grep -Fq 'input preview failed' "$work/sticky-failure.err"
test ! -e "$work/runtime/dwm-settings-input/sticky-failure.state"

if env "${env_common[@]}" TEST_XKBSET_SET_HANG=1 "$helper" preview sticky-timeout 5 \
	accessx sticky-keys 1 2>"$work/sticky-timeout.err"; then
	printf 'timed-out XKB accessibility preview reported success\n' >&2
	exit 1
fi
grep -Fq 'input preview failed' "$work/sticky-timeout.err"
test ! -e "$work/runtime/dwm-settings-input/sticky-timeout.state"

env "${env_common[@]}" TEST_DEVICES="$work/devices-ascii" "$helper" discover >"$work/discover-ascii"
ascii_mouse_key=$(awk -F '\t' '$1 == "device" && $4 == "pointer" {print $2; exit}' "$work/discover-ascii")
ascii_keyboard_key=$(awk -F '\t' '$1 == "device" && $4 == "keyboard" {print $2}' "$work/discover-ascii")
[[ $ascii_mouse_key == "$mouse_key" ]]
[[ $ascii_keyboard_key == "$keyboard_key" ]]
grep -Fq $'pointer\tMouse, Wild [Name]' "$work/discover-ascii"
grep -Fq $'keyboard\tKeyboard with spaces' "$work/discover-ascii"

rm -f "$work/watch-helper.id" "$work/watch-helper.id.owner" \
	"$work/watch-monitor.id" "$work/watch-output"
env "${env_common[@]}" TEST_WATCH_MONITOR_ID="$work/watch-monitor.id" \
	TEST_SLEEP_BIN="$(command -v sleep)" "$work/watch-owner" "$work/watch-helper.id" \
	"$helper" watch >"$work/watch-output" &
watch_test_launcher_pid=$!
for _ in {1..50}; do
	[[ -s $work/watch-helper.id.owner && -s $work/watch-helper.id && -s $work/watch-monitor.id ]] &&
		grep -Fqx changed "$work/watch-output" && break
	sleep 0.05
done
grep -Fqx changed "$work/watch-output"
owner_identity=$(<"$work/watch-helper.id.owner")
watch_test_owner_identity=$owner_identity
watch_test_owner_pid=${owner_identity%%:*}
[[ $watch_test_owner_pid == "$watch_test_launcher_pid" ]]
helper_identity=$(<"$work/watch-helper.id")
monitor_identity=$(<"$work/watch-monitor.id")
identity_is_live "$helper_identity"
identity_is_live "$monitor_identity"
watch_test_identities+=("$helper_identity" "$monitor_identity")
helper_pid=${helper_identity%%:*}
for child_pid in $(<"/proc/$helper_pid/task/$helper_pid/children"); do
	child_start=$(awk '{ line = $0; sub(/^.*\) /, "", line); split(line, fields, " "); print fields[20] }' \
		"/proc/$child_pid/stat" 2>/dev/null || true)
	[[ $child_start =~ ^[0-9]+$ ]] && watch_test_identities+=("$child_pid:$child_start")
done
kill -KILL "$watch_test_owner_pid"
wait "$watch_test_owner_pid" 2>/dev/null || true
watch_test_owner_pid=
watch_test_owner_identity=
for _ in {1..80}; do
	live=0
	for identity in "${watch_test_identities[@]}"; do
		identity_is_live "$identity" && live=1
	done
	((live == 0)) && break
	sleep 0.05
done
for identity in "${watch_test_identities[@]}"; do
	if identity_is_live "$identity"; then
		printf 'input watch process survived direct owner exit: %s\n' "$identity" >&2
		exit 1
	fi
done
watch_test_identities=()

"$(command -v sleep)" 0.1 &
dead_owner_pid=$!
dead_owner_start=$(awk '{ line = $0; sub(/^.*\) /, "", line); split(line, fields, " "); print fields[20] }' \
	"/proc/$dead_owner_pid/stat")
wait "$dead_owner_pid"
if env "${env_common[@]}" TEST_WATCH_MONITOR_ID="$work/dead-owner-monitor.id" \
	TEST_SLEEP_BIN="$(command -v sleep)" "$helper" watch \
	"$dead_owner_pid" "$dead_owner_start" >"$work/dead-owner.out" 2>"$work/dead-owner.err"; then
	printf 'input watch accepted an owner that exited before helper startup\n' >&2
	exit 1
fi
grep -Fq 'input watch owner is unavailable' "$work/dead-owner.err"
[[ ! -e $work/dead-owner-monitor.id ]]

test_owner_start=$(awk '{ line = $0; sub(/^.*\) /, "", line); split(line, fields, " "); print fields[20] }' \
	"/proc/$$/stat")
if env "${env_common[@]}" TEST_WATCH_MONITOR_ID="$work/monitor-exit.id" \
	TEST_WATCH_MONITOR_EXIT=1 TEST_SLEEP_BIN="$(command -v sleep)" \
	"$helper" watch "$$" "$test_owner_start" \
	>"$work/monitor-exit.out" 2>"$work/monitor-exit.err"; then
	printf 'input watch accepted an event monitor that exited unexpectedly\n' >&2
	exit 1
fi

rm -f "$work/list-props.count"
env "${env_common[@]}" TEST_DISAPPEAR_ID=14 "$helper" discover >"$work/discover-hotplug"
grep -Fqx 'input-protocol	1' "$work/discover-hotplug"
grep -Fq $'pointer\tMouse, Wild [Name]' "$work/discover-hotplug"
if grep -Fq $'touchpad\tPortable TouchPad' "$work/discover-hotplug"; then
	printf 'device removed during discovery remained in the provider response\n' >&2
	exit 1
fi

env "${env_common[@]}" "$helper" preview nodeless-test 5 "$nodeless_key" pointer-speed 0.4 >/dev/null
env "${env_common[@]}" "$helper" keep nodeless-test 2>"$work/nodeless-keep.err" >/dev/null
grep -Fq 'session value only' "$work/nodeless-keep.err"
if [[ -f $work/home/.config/lyona/input-settings.conf ]] &&
	grep -Fq "$nodeless_key" "$work/home/.config/lyona/input-settings.conf"; then
	printf 'node-less input identity was persisted\n' >&2
	exit 1
fi

env "${env_common[@]}" "$helper" preview pointer-test 5 "$mouse_key" pointer-speed 0.25 >"$work/preview"
grep -Fqx 'preview	pointer-test	5' "$work/preview"
env "${env_common[@]}" "$helper" keep pointer-test >"$work/keep"
grep -Fqx 'result	keep	pointer-test' "$work/keep"
grep -Fqx "$mouse_key"$'\tpointer-speed\t0.25\t0.000000' \
	"$work/home/.config/lyona/input-settings.conf"

env "${env_common[@]}" "$helper" apply-saved
grep -Fq 'xinput set-prop 12 libinput Accel Speed 0.25' "$work/actions.log"

for invalid_settle in 0 0.0; do
	if env "${env_common[@]}" DWM_INPUT_HOTPLUG_SETTLE_SECONDS="$invalid_settle" \
		"$helper" watch-apply 2>"$work/invalid-settle.err"; then
		printf 'zero hotplug settle interval was accepted\n' >&2
		exit 1
	fi
	grep -Fq 'hotplug settle interval must be positive' "$work/invalid-settle.err"
done

rm -f "$work/actions.log"
# The fake udevadm's add and change are 0.12 s apart: one settle window must
# cover both, so they are applied once. A 0.15 s window left 25 ms of margin,
# which a busy machine overran and applied them twice (#501, upstream
# dwm-titus #396). 0.5 s keeps the check and the >= 100 ms apply delay below.
env "${env_common[@]}" DWM_INPUT_HOTPLUG_SETTLE_SECONDS=0.5 \
	TEST_UDEV_DELAY=0.12 TEST_TIMING_LOG="$work/hotplug-timing.log" "$helper" watch-apply
[[ $(grep -Fc 'xinput set-prop 12 libinput Accel Speed 0.25' "$work/actions.log") == 1 ]]
event_time=$(awk '$1 == "event" { print $2; exit }' "$work/hotplug-timing.log")
apply_time=$(awk '$1 == "apply" { print $2; exit }' "$work/hotplug-timing.log")
((apply_time - event_time >= 100000000))
test -f "$work/runtime/dwm-settings-input/hotplug-watch.lock"
[[ $(stat -c %a "$work/runtime/dwm-settings-input/hotplug-watch.lock") == 600 ]]

exec 9>"$work/runtime/dwm-settings-input/hotplug-watch.lock"
flock -n 9
if env "${env_common[@]}" "$helper" watch-apply 2>"$work/duplicate-watcher.err"; then
	printf 'duplicate input hotplug watcher was accepted\n' >&2
	exit 1
fi
grep -Fq 'input hotplug watcher is already running' "$work/duplicate-watcher.err"
flock -u 9
exec 9>&-

sleep 1 &
session_pid=$!
session_start=$(awk '{ print $22 }' "/proc/$session_pid/stat")
# A 30 s poll: only waiting on the process itself (waitpid, #288) ends the
# watcher within the 3 s allowed below.
env "${env_common[@]}" TEST_UDEV_BLOCK=1 DWM_INPUT_SESSION_POLL_SECONDS=30 \
	DWM_INPUT_SESSION_PID="$session_pid" DWM_INPUT_SESSION_START="$session_start" \
	"$helper" watch-apply &
session_watcher_pid=$!
for _ in {1..30}; do
	test -f "$work/runtime/dwm-settings-input/hotplug-watch.lock" && break
	sleep 0.1
done
wait "$session_pid"
for _ in {1..30}; do
	if ! kill -0 "$session_watcher_pid" 2>/dev/null ||
		[[ $(awk '{ print $3 }' "/proc/$session_watcher_pid/stat" 2>/dev/null || true) == Z ]]; then
		break
	fi
	sleep 0.1
done
if kill -0 "$session_watcher_pid" 2>/dev/null &&
	[[ $(awk '{ print $3 }' "/proc/$session_watcher_pid/stat" 2>/dev/null || true) != Z ]]; then
	kill "$session_watcher_pid" 2>/dev/null || true
	printf 'input hotplug watcher survived its X11 session process\n' >&2
	exit 1
fi
wait "$session_watcher_pid" 2>/dev/null || true

rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" preview hotplug-preview 5 "$mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" DWM_INPUT_HOTPLUG_SETTLE_SECONDS=0.01 \
	TEST_UDEV_EVENTS=ACTION=add "$helper" watch-apply
[[ $(grep -Fc 'xinput set-prop 12 libinput Accel Speed 0.5' "$work/actions.log") == 1 ]]
if grep -Fq 'xinput set-prop 12 libinput Accel Speed 0.25' "$work/actions.log"; then
	printf 'hotplug replay overwrote an active input preview\n' >&2
	exit 1
fi
test -f "$work/runtime/dwm-settings-input/hotplug-replay.pending"
env "${env_common[@]}" "$helper" keep hotplug-preview >/dev/null
[[ $(grep -Fc 'xinput set-prop 12 libinput Accel Speed 0.5' "$work/actions.log") == 2 ]]
test ! -e "$work/runtime/dwm-settings-input/hotplug-replay.pending"
env "${env_common[@]}" "$helper" preview hotplug-restore 5 "$mouse_key" pointer-speed 0.25 >/dev/null
env "${env_common[@]}" "$helper" keep hotplug-restore >/dev/null

rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" preview hotplug-revert 5 "$mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" DWM_INPUT_HOTPLUG_SETTLE_SECONDS=0.01 \
	TEST_UDEV_EVENTS=ACTION=change "$helper" watch-apply
env "${env_common[@]}" "$helper" revert hotplug-revert >/dev/null
[[ $(grep 'xinput set-prop 12 libinput Accel Speed' "$work/actions.log" | tail -n 1) == 'xinput set-prop 12 libinput Accel Speed 0.000000' ]]
test ! -e "$work/runtime/dwm-settings-input/hotplug-replay.pending"

rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" preview hotplug-timeout 1 "$mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" DWM_INPUT_HOTPLUG_SETTLE_SECONDS=0.01 \
	TEST_UDEV_EVENTS=ACTION=change "$helper" watch-apply
# The watchdog removes the state file first and the pending replay marker
# after it, once the replay ran: waited for together, as a slow runner
# (aarch64) was caught between the two.
for _ in {1..50}; do
	test ! -e "$work/runtime/dwm-settings-input/hotplug-timeout.state" &&
		test ! -e "$work/runtime/dwm-settings-input/hotplug-replay.pending" && break
	sleep 0.1
done
test ! -e "$work/runtime/dwm-settings-input/hotplug-timeout.state"
[[ $(grep 'xinput set-prop 12 libinput Accel Speed' "$work/actions.log" | tail -n 1) == 'xinput set-prop 12 libinput Accel Speed 0.000000' ]]
test ! -e "$work/runtime/dwm-settings-input/hotplug-replay.pending"

override_file="$work/override/nested/input.conf"
env "${env_common[@]}" DWM_INPUT_SETTINGS_FILE="$override_file" \
	"$helper" preview override-path 5 "$mouse_key" pointer-speed 0.4 >/dev/null
env "${env_common[@]}" DWM_INPUT_SETTINGS_FILE="$override_file" \
	"$helper" keep override-path >/dev/null
grep -Fqx "$mouse_key"$'\tpointer-speed\t0.4\t0.000000' "$override_file"

if env "${env_common[@]}" TEST_FAIL_SET=1 "$helper" preview apply-failure 5 \
	"$mouse_key" pointer-speed 0.5 2>"$work/apply-failure.err"; then
	printf 'failed input preview reported success\n' >&2
	exit 1
fi
grep -Fq 'input preview failed' "$work/apply-failure.err"
test ! -e "$work/runtime/dwm-settings-input/apply-failure.state"
test ! -e "$work/runtime/dwm-settings-input/current"

cp "$work/home/.config/lyona/input-settings.conf" "$work/saved-connected"
{
	printf '0000000000000000\tpointer-speed\t0.75\n'
	cat "$work/saved-connected"
} >"$work/home/.config/lyona/input-settings.conf"
rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" apply-saved 2>"$work/apply-disconnected.err"
if ! grep -Fq 'skipped unavailable 0000000000000000/pointer-speed' "$work/apply-disconnected.err"; then
	cat "$work/apply-disconnected.err" >&2
	exit 1
fi
grep -Fq 'xinput set-prop 12 libinput Accel Speed 0.25' "$work/actions.log"

env "${env_common[@]}" "$helper" preview keyboard-test 5 "$keyboard_key" keyboard-layout de >/dev/null
# A claim is only taken under the mutation lock (#371), so one found there was
# left by a keep or revert that exited; it does not block the next one.
mkdir "$work/runtime/dwm-settings-input/keyboard-test.claim"
env "${env_common[@]}" "$helper" revert keyboard-test >"$work/revert"
grep -Fqx 'result	revert	keyboard-test' "$work/revert"
grep -Fq 'setxkbmap -device 13 -layout de' "$work/actions.log"
grep -Fq 'setxkbmap -device 13 -layout us' "$work/actions.log"

# #485: reading the layout must not die of SIGPIPE when setxkbmap is still
# writing after the layout line (the reader used to exit at its match, and
# pipefail turned setxkbmap's 141 into the helper's).
rm -f "$work/actions.log"
env "${env_common[@]}" TEST_QUERY_SPLIT=1 "$helper" preview keyboard-test 5 "$keyboard_key" keyboard-layout de >/dev/null ||
	fail 'a keyboard-layout preview failed while setxkbmap was still writing (#485).'
env "${env_common[@]}" TEST_QUERY_SPLIT=1 "$helper" revert keyboard-test >"$work/revert-split" ||
	fail 'reverting that preview failed (#485).'
grep -Fqx 'result	revert	keyboard-test' "$work/revert-split" || fail 'the split-query preview was not reverted.'
grep -Fq 'setxkbmap -device 13 -layout us' "$work/actions.log" || fail 'the split-query revert did not restore us.'

# #371: as #369 for display previews. A preview interrupted by its session, or
# a finalize that died, recovers without applying what it should not.
istate=$work/runtime/dwm-settings-input
mkdir -p "$work/x11"
make_socket_371() { # PATH: a listening Unix socket there, as an X server's
	rm -f -- "$1"
	python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$1"
}
input_371() { # ARGS...: the helper, as Settings on display :88 runs it
	env "${env_common[@]}" LYONA_X11_SOCKET_DIR="$work/x11" "$helper" "$@"
}
watchdog_371() { # TOKEN: the watchdog the preview recorded, as "PID START"
	local pid start
	read -r pid start <"$istate/$1.watch"
	[[ -n $start ]] || {
		printf 'no watchdog was recorded for %s\n' "$1" >&2
		exit 1
	}
	printf '%s %s\n' "$pid" "$start"
}
stop_watchdog_371() { # "PID START": that watchdog, gone
	local pid=${1%% *}
	kill -KILL "$pid" 2>/dev/null || true
	for _ in {1..40}; do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.05
	done
}
make_socket_371 "$work/x11/X88"

# A preview records its X server and its watchdog, which is the watchdog itself.
input_371 preview recorded 30 "$mouse_key" pointer-speed 0.5 >/dev/null
grep -Eq $'^:88\tsocket::88:[0-9]+:[0-9]+:[0-9]+$' "$istate/recorded.session"
recorded_watchdog=$(watchdog_371 recorded)
tr '\0' ' ' <"/proc/${recorded_watchdog%% *}/cmdline" | grep -F ' _watch recorded 30' >/dev/null || {
	printf 'the recorded input watchdog PID is not the watchdog\n' >&2
	exit 1
}
# Settings on another display (a nested Xephyr shares the runtime directory)
# leaves a preview whose own server still runs alone.
make_socket_371 "$work/x11/X89"
env "${env_common[@]}" DISPLAY=:89 LYONA_X11_SOCKET_DIR="$work/x11" "$helper" preview-status \
	>"$work/371-nested"
grep -Fqx $'preview-active\trecorded' "$work/371-nested"
input_371 revert recorded >/dev/null
stop_watchdog_371 "$recorded_watchdog"

# The server restarted: the preview is foreign, reported stale and removed, and
# its captured value is not applied to the new server, by status or watchdog.
input_371 preview other-server 30 "$mouse_key" pointer-speed 0.5 >/dev/null
other_server_watchdog=$(watchdog_371 other-server)
make_socket_371 "$work/x11/X88.new"
mv -f "$work/x11/X88.new" "$work/x11/X88"
rm -f "$work/actions.log"
input_371 preview-status >"$work/371-other-server"
grep -Fqx $'result\tstale\tother-server' "$work/371-other-server"
test ! -e "$istate/other-server.state"
test ! -e "$istate/current"
if grep -Fq 'set-prop' "$work/actions.log" 2>/dev/null; then
	printf 'an input preview from another X server was reverted\n' >&2
	exit 1
fi
stop_watchdog_371 "$other_server_watchdog"
input_371 preview watchdog-other 1 "$mouse_key" pointer-speed 0.5 >/dev/null
make_socket_371 "$work/x11/X88.new"
mv -f "$work/x11/X88.new" "$work/x11/X88"
rm -f "$work/actions.log"
for _ in {1..60}; do
	[[ -e $istate/watchdog-other.state ]] || break
	sleep 0.05
done
test ! -e "$istate/watchdog-other.state"
if grep -Fq 'set-prop' "$work/actions.log" 2>/dev/null; then
	printf 'an input watchdog reverted on another X server\n' >&2
	exit 1
fi

# The watchdog is gone but the server is the same: the preview is kept, reported
# as a failed rollback, and Revert restores the value.
input_371 preview dead-watchdog 30 "$mouse_key" pointer-speed 0.5 >/dev/null
stop_watchdog_371 "$(watchdog_371 dead-watchdog)"
input_371 preview-status dead-watchdog >"$work/371-dead-watchdog"
grep -Fqx $'preview-failed\tdead-watchdog\tThe automatic rollback is no longer running.' "$work/371-dead-watchdog"
rm -f "$work/actions.log"
input_371 revert dead-watchdog >"$work/371-dead-revert"
grep -Fqx $'result\trevert\tdead-watchdog' "$work/371-dead-revert"
grep -Fq 'xinput set-prop 12 libinput Accel Speed' "$work/actions.log"

# The preview died while applying, after recording its session but before
# starting a watchdog: no watch record. Still young, it may be starting, and is
# left active; older than the longest timeout (99 s), it is orphaned, reported
# as a failed rollback, and Revert restores the value.
input_371 preview no-watch 30 "$mouse_key" pointer-speed 0.5 >/dev/null
stop_watchdog_371 "$(watchdog_371 no-watch)"
rm -f "$istate/no-watch.watch"
input_371 preview-status no-watch >"$work/371-no-watch-young"
grep -Fqx $'preview-active\tno-watch' "$work/371-no-watch-young"
touch -d '5 minutes ago' "$istate/no-watch.state"
input_371 preview-status no-watch >"$work/371-no-watch-old"
grep -Fqx $'preview-failed\tno-watch\tThe automatic rollback is no longer running.' "$work/371-no-watch-old"
rm -f "$work/actions.log"
input_371 revert no-watch >"$work/371-no-watch-revert"
grep -Fqx $'result\trevert\tno-watch' "$work/371-no-watch-revert"
grep -Fq 'xinput set-prop 12 libinput Accel Speed' "$work/actions.log"

# A preview from before these records (no session or watchdog), older than any
# timeout, with a claim left behind: dropped without applying anything, and the
# reservation of the preview that is current is left alone.
input_371 preview current-one 30 "$mouse_key" pointer-speed 0.5 >/dev/null
current_watchdog=$(watchdog_371 current-one)
printf '%s|pointer-speed|0.25|0.5|1\n' "$mouse_key" >"$istate/legacy-stuck.state"
mkdir "$istate/legacy-stuck.claim"
chmod 600 "$istate/legacy-stuck.state"
touch -d '20 minutes ago' "$istate/legacy-stuck.state" "$istate/legacy-stuck.claim"
rm -f "$work/actions.log"
input_371 preview-status legacy-stuck >"$work/371-legacy"
grep -Fqx $'result\tstale\tlegacy-stuck' "$work/371-legacy"
test ! -e "$istate/legacy-stuck.state"
test ! -e "$istate/legacy-stuck.claim"
grep -Fqx 'current-one' "$istate/current"
if grep -Fq 'set-prop' "$work/actions.log" 2>/dev/null; then
	printf 'a legacy input preview was reverted\n' >&2
	exit 1
fi
input_371 revert current-one >/dev/null
stop_watchdog_371 "$current_watchdog"

# A reservation with no preview behind it (killed while starting) is cleared.
printf 'half-started\n' >"$istate/current"
chmod 600 "$istate/current"
input_371 preview-status >"$work/371-half"
grep -Fqx $'result\texpired\thalf-started' "$work/371-half"
test ! -e "$istate/current"

rm -f "$work/actions.log"
if env "${env_common[@]}" "$helper" preview 'bad/token' 5 \
	"$mouse_key" pointer-speed 0.5 2>"$work/invalid-token.err"; then
	printf 'invalid preview token was accepted\n' >&2
	exit 1
fi
grep -Fq 'invalid preview token' "$work/invalid-token.err"
test ! -s "$work/actions.log"

rm -f "$work/actions.log"
if env "${env_common[@]}" TEST_OPTIONS='foo|bar' "$helper" preview separator-test 5 \
	"$keyboard_key" modifier-options ctrl:nocaps 2>"$work/separator.err"; then
	printf 'reserved preview-state separator was accepted\n' >&2
	exit 1
fi
grep -Fq 'reserved preview-state separator' "$work/separator.err"
test ! -s "$work/actions.log"

mkdir "$work/real-runtime-base"
chmod 700 "$work/real-runtime-base"
ln -s "$work/real-runtime-base" "$work/symlink-runtime-base"
if env "${env_common[@]}" XDG_RUNTIME_DIR="$work/symlink-runtime-base" \
	"$helper" preview symlink-runtime 5 "$mouse_key" pointer-speed 0.5 \
	2>"$work/symlink-runtime.err"; then
	printf 'symlinked runtime base was accepted\n' >&2
	exit 1
fi
grep -Fq 'unsafe runtime base directory' "$work/symlink-runtime.err"

mkdir "$work/permissive-runtime-base"
chmod 755 "$work/permissive-runtime-base"
if env "${env_common[@]}" XDG_RUNTIME_DIR="$work/permissive-runtime-base" \
	"$helper" preview permissive-runtime 5 "$mouse_key" pointer-speed 0.5 \
	2>"$work/permissive-runtime.err"; then
	printf 'permissive runtime base was accepted\n' >&2
	exit 1
fi
grep -Fq 'runtime base directory is too permissive' "$work/permissive-runtime.err"

mkdir "$work/runtime/permissive-state"
chmod 700 "$work/runtime/permissive-state"
env "${env_common[@]}" XDG_RUNTIME_DIR="$work/runtime/permissive-state" \
	"$helper" preview permissive-state-setup 5 "$mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" XDG_RUNTIME_DIR="$work/runtime/permissive-state" \
	"$helper" revert permissive-state-setup >/dev/null
chmod 755 "$work/runtime/permissive-state/dwm-settings-input"
if env "${env_common[@]}" XDG_RUNTIME_DIR="$work/runtime/permissive-state" \
	"$helper" preview permissive-state 5 "$mouse_key" pointer-speed 0.5 \
	2>"$work/permissive-state.err"; then
	printf 'permissive preview state directory was accepted\n' >&2
	exit 1
fi
grep -Fq 'preview state directory is too permissive' "$work/permissive-state.err"

env "${env_common[@]}" TEST_UNSTABLE=1 "$helper" discover >"$work/discover-unstable"
unstable_mouse_key=$(awk -F '\t' '$1 == "device" && $4 == "pointer" {print $2; exit}' "$work/discover-unstable")
grep -Fq $'unsupported\t'"$unstable_mouse_key"$'\tpersistence\tNo stable udev serial' \
	"$work/discover-unstable"
env "${env_common[@]}" TEST_UNSTABLE=1 "$helper" preview unstable-test 5 \
	"$unstable_mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" TEST_UNSTABLE=1 "$helper" keep unstable-test \
	2>"$work/unstable-keep.err" >/dev/null
grep -Fq 'session value only' "$work/unstable-keep.err"
if grep -Fq "$unstable_mouse_key" "$work/home/.config/lyona/input-settings.conf"; then
	printf 'unstable input identity was persisted\n' >&2
	exit 1
fi

env "${env_common[@]}" "$helper" preview disconnect-test 1 "$mouse_key" pointer-speed 0.5 >/dev/null
cp "$work/devices" "$work/devices-all"
sed '/Mouse, Wild/d' "$work/devices-all" >"$work/devices"
for _ in {1..30}; do
	env "${env_common[@]}" "$helper" preview-status disconnect-test >"$work/disconnect-status"
	grep -Fq $'preview-failed\tdisconnect-test\t' "$work/disconnect-status" && break
	sleep 0.1
done
grep -Fq $'preview-failed\tdisconnect-test\tAutomatic input rollback failed' "$work/disconnect-status"
test -f "$work/runtime/dwm-settings-input/disconnect-test.state"
env "${env_common[@]}" "$helper" preview-status >"$work/recovered-disconnect-status"
grep -Fq $'preview-failed\tdisconnect-test\tAutomatic input rollback failed' \
	"$work/recovered-disconnect-status"
if env "${env_common[@]}" "$helper" revert disconnect-test 2>"$work/disconnect-revert.err"; then
	printf 'rollback unexpectedly succeeded while the input device was disconnected\n' >&2
	exit 1
fi
grep -Fq 'preview state was retained for rollback retry' "$work/disconnect-revert.err"
test ! -e "$work/runtime/dwm-settings-input/disconnect-test.claim"
cp "$work/devices-all" "$work/devices"
env "${env_common[@]}" "$helper" revert disconnect-test >/dev/null
test ! -e "$work/runtime/dwm-settings-input/current"

env "${env_common[@]}" "$helper" preview keep-disconnected 1 "$mouse_key" pointer-speed 0.6 >/dev/null
sed '/Mouse, Wild/d' "$work/devices-all" >"$work/devices"
for _ in {1..30}; do
	env "${env_common[@]}" "$helper" preview-status keep-disconnected >"$work/keep-disconnected-status"
	grep -Fq $'preview-failed\tkeep-disconnected\t' "$work/keep-disconnected-status" && break
	sleep 0.1
done
env "${env_common[@]}" "$helper" keep keep-disconnected >/dev/null
grep -Fqx "$mouse_key"$'\tpointer-speed\t0.6\t0.000000' \
	"$work/home/.config/lyona/input-settings.conf"
test ! -e "$work/runtime/dwm-settings-input/keep-disconnected.state"
cp "$work/devices-all" "$work/devices"
rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" apply-saved
grep -Fq 'xinput set-prop 12 libinput Accel Speed 0.6' "$work/actions.log"

env "${env_common[@]}" "$helper" preview after-disconnect 5 "$mouse_key" pointer-speed 0.5 >/dev/null
env "${env_common[@]}" "$helper" revert after-disconnect >/dev/null

env "${env_common[@]}" TEST_OPTIONS= "$helper" preview empty-options 5 \
	"$keyboard_key" modifier-options ctrl:nocaps >/dev/null
env "${env_common[@]}" "$helper" keep empty-options >/dev/null
grep -Fqx "$keyboard_key"$'\tmodifier-options\tctrl:nocaps\t' \
	"$work/home/.config/lyona/input-settings.conf"
env "${env_common[@]}" "$helper" reset "$keyboard_key" modifier-options >/dev/null
printf '%s\tmodifier-options\t\t\n' "$keyboard_key" \
	>>"$work/home/.config/lyona/input-settings.conf"
rm -f "$work/actions.log"
env "${env_common[@]}" "$helper" apply-saved
grep -Fq 'setxkbmap -device 13 -option  -option ' "$work/actions.log"

env "${env_common[@]}" TEST_LAYOUT=de "$helper" preview keyboard-reset 5 \
	"$keyboard_key" keyboard-layout fr >/dev/null
env "${env_common[@]}" "$helper" keep keyboard-reset >/dev/null
env "${env_common[@]}" "$helper" reset "$keyboard_key" keyboard-layout >/dev/null
grep -Fq 'setxkbmap -device 13 -layout de' "$work/actions.log"
if grep -Fq "$keyboard_key"$'\tkeyboard-layout\t' \
	"$work/home/.config/lyona/input-settings.conf"; then
	printf 'keyboard reset left a persisted layout override\n' >&2
	exit 1
fi

if env "${env_common[@]}" "$helper" preview invalid 5 "$mouse_key" pointer-speed 4 2>"$work/invalid.err"; then
	printf 'out-of-range pointer speed was accepted\n' >&2
	exit 1
fi
grep -Fq 'invalid value' "$work/invalid.err"

# Sync Sprint 16 R16-32: the session guard runs all session, so it starts no
# process to check its parent, and checks every 5 s.
guard=$(sed -n '/^session_parent_alive() {$/,/^}$/p' "$helper")
[[ -n $guard ]] || fail 'session_parent_alive is missing'
if grep -Eq '\$\(|awk|sed|cut' <<<"$guard"; then
	fail "session_parent_alive starts a process: $guard"
fi
# shellcheck disable=SC2016 # the literal text in the helper
grep -Fq 'session_poll_seconds=${DWM_INPUT_SESSION_POLL_SECONDS:-5}' "$helper" ||
	fail 'the session guard does not default to 5 s'
# shellcheck disable=SC2016 # the literal text in the helper
grep -Fq '! waitpid -- "$session_pid" >/dev/null 2>&1; then' "$helper" ||
	fail 'the session guard does not wait on the session process'
# An exited session process left unreaped is not alive: waitpid returns at
# once for a zombie, so the guard would otherwise spin.
# shellcheck source=scripts/dwm-proc.sh
. "$repo/scripts/dwm-proc.sh"
eval "$guard"
sh -c 'sleep 0 & exec sleep 5' &
zombie_parent=$!
zombie_pid=
for _ in $(seq 50); do
	zombie_pid=$(ps -o pid= --ppid "$zombie_parent" 2>/dev/null | tr -d ' ')
	[[ -n $zombie_pid && $(ps -o stat= -p "$zombie_pid" 2>/dev/null) == Z* ]] && break
	sleep 0.1
done
[[ -n $zombie_pid ]] || fail 'no zombie process to test the session guard with'
DWM_INPUT_SESSION_PID=$zombie_pid DWM_INPUT_SESSION_START='' session_parent_alive &&
	fail 'session_parent_alive counts a zombie as alive'
DWM_INPUT_SESSION_PID=$zombie_parent DWM_INPUT_SESSION_START='' session_parent_alive ||
	fail 'session_parent_alive does not count a running process as alive'
kill "$zombie_parent" 2>/dev/null || :
wait "$zombie_parent" 2>/dev/null || :

# ── #473: button-only keyboards hidden, split devices merged ─────────────
#
# A power button (a "keyboard" udev says has keys but no keyboard keys), a mouse
# whose two USB interfaces are two XInput pointers plus a keyboard interface,
# and the same model on another port. The stub keeps each device's natural
# scrolling in a file, can fail a set on one device (TEST_FAIL_SET_ID), or fail
# putting one back (TEST_FAIL_RESTORE_ID: its set to 0).
split=$work/split
mkdir -p "$split/bin" "$split/ns" "$split/home/.config/lyona"
cp "$work/bin/setxkbmap" "$work/bin/dwm-xkbset" "$split/bin/"
cat >"$split/devices" <<'EOF'
⎡ Virtual core pointer                     id=2    [master pointer  (3)]
⎜   ↳ Gaming Mouse                         id=21   [slave  pointer  (2)]
⎜   ↳ Gaming Mouse Consumer Control        id=22   [slave  pointer  (2)]
⎜   ↳ Gaming Mouse                         id=24   [slave  pointer  (2)]
⎣ Virtual core keyboard                    id=3    [master keyboard (2)]
    ↳ Power Button                         id=20   [slave  keyboard (3)]
    ↳ Gaming Mouse Keyboard                id=23   [slave  keyboard (3)]
EOF
# The same mouse unplugged and plugged back: new X ids and event nodes.
sed -e 's/id=21 /id=31 /; s/id=22 /id=32 /' "$split/devices" >"$split/devices-replugged"
cat >"$split/bin/xinput" <<'EOF'
#!/bin/sh
node() {
	case $1 in 31) printf 21 ;; 32) printf 22 ;; *) printf '%s' "$1" ;; esac
}
case $1 in
--list) cat "$TEST_DEVICES" ;;
list-props)
	n=$(node "$2")
	# The Nth query of one device fails (TEST_FAIL_PROPS_ID, _AT); the rest work.
	if [ "${TEST_FAIL_PROPS_ID:-}" = "$2" ]; then
		count=$(($(cat "$TEST_NS/props.count" 2>/dev/null || printf 0) + 1))
		printf '%s\n' "$count" >"$TEST_NS/props.count"
		[ "$count" != "$TEST_FAIL_PROPS_AT" ] || exit 1
	fi
	case $n in
	20) name='Power Button' product='0, 1' ;;
	21) name='Gaming Mouse' product='4660, 22136' ;;
	22) name='Gaming Mouse Consumer Control' product='4660, 22136' ;;
	23) name='Gaming Mouse Keyboard' product='4660, 22136' ;;
	24) name='Gaming Mouse' product='4660, 22136' ;;
	*) exit 1 ;;
	esac
	printf "Device '%s':\n\tDevice Product ID (101): %s\n\tDevice Node (102): \"/dev/input/event%s\"\n" \
		"$name" "$product" "$2"
	case $n in
	21 | 22 | 24)
		printf '\tlibinput Natural Scrolling Enabled (302): %s\n' "$(cat "$TEST_NS/$n" 2>/dev/null || printf 0)"
		printf '\tlibinput Natural Scrolling Enabled Default (303): 0\n'
		;;
	esac
	# Tap to click on the second interface only.
	if [ "$n" = 22 ]; then
		printf '\tlibinput Tapping Enabled (304): %s\n' "$(cat "$TEST_NS/22.tap" 2>/dev/null || printf 0)"
		printf '\tlibinput Tapping Enabled Default (305): 1\n'
	fi
	;;
set-prop)
	[ "${TEST_FAIL_SET_ID:-}" != "$2" ] || exit 1
	[ "${TEST_FAIL_RESTORE_ID:-}" != "$2" ] || [ "$4" != 0 ] || exit 1
	case $3 in
	*Tapping*) printf '%s\n' "$4" >"$TEST_NS/$(node "$2").tap" ;;
	*) printf '%s\n' "$4" >"$TEST_NS/$(node "$2")" ;;
	esac
	printf 'xinput %s\n' "$*" >>"$TEST_LOG"
	;;
*) exit 2 ;;
esac
EOF
cat >"$split/bin/udevadm" <<'EOF'
#!/bin/sh
[ "${1:-}" = info ] || exit 2
usb=/devices/pci0000:00/0000:00:14.0/usb1
case "$*" in
*event20*) printf 'ID_INPUT=1\nID_INPUT_KEY=1\nID_PATH=acpi-LNXPWRBN:00\nDEVPATH=/devices/LNXSYSTM:00/LNXPWRBN:00/input/input20/event20\n' ;;
*event21* | *event31*) printf 'ID_INPUT_MOUSE=1\nID_PATH=pci-0000:00:14.0-usb-0:3:1.0\nDEVPATH=%s/1-3/1-3:1.0/0003:1234:5678.0001/input/input21/event21\n' "$usb" ;;
*event22* | *event32*) printf 'ID_INPUT_MOUSE=1\nID_INPUT_KEY=1\nID_PATH=pci-0000:00:14.0-usb-0:3:1.1\nDEVPATH=%s/1-3/1-3:1.1/0003:1234:5678.0002/input/input22/event22\n' "$usb" ;;
*event23*) printf 'ID_INPUT_KEY=1\nID_INPUT_KEYBOARD=1\nID_PATH=pci-0000:00:14.0-usb-0:3:1.2\nDEVPATH=%s/1-3/1-3:1.2/0003:1234:5678.0003/input/input23/event23\n' "$usb" ;;
*event24*) printf 'ID_INPUT_MOUSE=1\nID_PATH=pci-0000:00:14.0-usb-0:4:1.0\nDEVPATH=%s/1-4/1-4:1.0/0003:1234:5678.0004/input/input24/event24\n' "$usb" ;;
esac
EOF
chmod +x "$split/bin/"*
split_env=(
	DISPLAY=:88 HOME="$split/home" XDG_CONFIG_HOME="$split/home/.config"
	XDG_RUNTIME_DIR="$work/runtime" PATH="$split/bin:/usr/bin:/bin"
	TEST_DEVICES="$split/devices" TEST_LOG="$split/actions.log" TEST_NS="$split/ns"
	TEST_XKBSET_STATE="$work/xkbset.state"
)
split_run() { env "${split_env[@]}" "$@" "$helper" "${split_args[@]}"; }
ns() { cat "$split/ns/$1" 2>/dev/null || printf 0; }
split_args=(discover)
split_run >"$split/discover"
if grep -Fq 'Power Button' "$split/discover"; then fail 'the power button has a card'; fi
grep -Fq $'\t21,22\tpointer\tGaming Mouse' "$split/discover" || fail "the mouse's parts were not merged: $(grep device "$split/discover")"
grep -Fq $'\t23\tkeyboard\tGaming Mouse Keyboard' "$split/discover" || fail 'the keyboard interface lost its own card'
grep -Fq $'\t24\tpointer\tGaming Mouse' "$split/discover" || fail 'the same model on another port was merged'
[ "$(grep -c '^device	' "$split/discover")" = 4 ] || fail "cards: $(grep device "$split/discover")"
merged=$(awk -F '\t' '$1 == "device" && $3 == "21,22" {print $2}' "$split/discover")
[[ $merged =~ ^[0-9a-f]{16}$ ]] || fail "no merged key: $merged"
# One natural scrolling row for the merged card, not one per part.
[ "$(grep -c "^setting	$merged	natural-scroll	" "$split/discover")" = 1 ] || fail 'the merged card repeats its rows'
# A part's own key, as saved before the parts merged.
part_key() { printf 'pointer|%s|4660, 22136|path:pci-0000:00:14.0-usb-0:3:1.%s' "$1" "$2" | sha256sum | cut -c1-16; }
part21=$(part_key 'Gaming Mouse' 0)
part22=$(part_key 'Gaming Mouse Consumer Control' 1)

# Change, then Revert: every part, then every part back.
split_args=(preview split-revert 60 "$merged" natural-scroll 1)
split_run >/dev/null
[ "$(ns 21)$(ns 22)$(ns 24)" = 110 ] || fail "preview reached $(ns 21)$(ns 22)$(ns 24), not both parts alone"
split_args=(revert split-revert)
split_run >/dev/null
[ "$(ns 21)$(ns 22)" = 00 ] || fail "revert left $(ns 21)$(ns 22)"

# Keep: saved once, under the card's key, replacing what a part had saved for
# the setting on its own; another part's other setting stays.
printf '%s\tnatural-scroll\t0\t0\n%s\tpointer-speed\t0.5\t0\n' "$part21" "$part22" \
	>"$split/home/.config/lyona/input-settings.conf"
split_args=(preview split-keep 60 "$merged" natural-scroll 1)
split_run >/dev/null
split_args=(keep split-keep)
split_run >/dev/null
settings=$split/home/.config/lyona/input-settings.conf
grep -q "^$merged	natural-scroll	1	" "$settings" || fail "not saved under the card: $(cat "$settings")"
if grep -q "^$part21	natural-scroll" "$settings"; then fail 'the part kept its own natural scrolling'; fi
grep -q "^$part22	pointer-speed" "$settings" || fail "another setting of a part was dropped"
# A part's own saved value still applies to that part alone.
printf '%s\tnatural-scroll\t0\t1\n' "$part21" >"$settings"
split_args=(apply-saved)
split_run >/dev/null
[ "$(ns 21)$(ns 22)" = 01 ] || fail "a part's own value: $(ns 21)$(ns 22)"
rm -f "$settings"
printf '0\n' >"$split/ns/22"

# One part failing: none changes, the one already changed is put back.
: >"$split/actions.log"
split_args=(preview split-fail 60 "$merged" natural-scroll 1)
if split_run TEST_FAIL_SET_ID=22 >/dev/null 2>"$split/fail.err"; then fail 'a failed part was accepted'; fi
[ "$(ns 21)$(ns 22)" = 00 ] || fail "after a failed part: $(ns 21)$(ns 22)"
grep -Fq 'xinput set-prop 21 libinput Natural Scrolling Enabled 0' "$split/actions.log" ||
	fail "part 21 was not put back: $(cat "$split/actions.log")"
split_args=(preview-status)
[ "$(split_run)" = $'result\tnone' ] || fail "a failed preview left state: $(split_run)"

# One part failing and another not going back: the preview keeps its state,
# says so, and Revert retries.
split_args=(preview split-stuck 60 "$merged" natural-scroll 1)
if split_run TEST_FAIL_SET_ID=22 TEST_FAIL_RESTORE_ID=21 >"$split/stuck.out" 2>"$split/stuck.err"; then
	fail 'a stuck part was accepted'
fi
grep -Fq 'retained for Revert' "$split/stuck.err" || fail "no recovery message: $(cat "$split/stuck.err")"
# Settings learns the token from the preview itself, so Revert is offered now.
grep -q '^preview-failed	split-stuck	' "$split/stuck.out" || fail "no preview-failed record: $(cat "$split/stuck.out")"
[ "$(ns 21)" = 1 ] || fail 'the stuck part was not stuck'
split_args=(preview-status)
split_run | grep '^preview-failed	split-stuck	' >/dev/null || fail "the stuck preview was not reported: $(split_run)"
split_args=(revert split-stuck)
split_run >/dev/null || fail 'revert did not retry the stuck part'
[ "$(ns 21)$(ns 22)" = 00 ] || fail "revert after a stuck part: $(ns 21)$(ns 22)"

# Unplugged and plugged back during a preview: Revert finds each part by its
# key under its new X id, and gives each its own value back (here they differ).
printf '1\n' >"$split/ns/22"
split_args=(preview split-replug 60 "$merged" natural-scroll 1)
split_run >/dev/null
[ "$(ns 21)$(ns 22)" = 11 ] || fail 'the replug preview did not apply'
: >"$split/actions.log"
split_args=(revert split-replug)
split_run TEST_DEVICES="$split/devices-replugged" >/dev/null || fail 'revert after a replug failed'
grep -Fq 'xinput set-prop 31 libinput Natural Scrolling Enabled 0' "$split/actions.log" ||
	fail "revert after a replug missed part 31: $(cat "$split/actions.log")"
[ "$(ns 21)$(ns 22)" = 01 ] || fail "revert after a replug gave $(ns 21)$(ns 22), not each part its own value"

# A part whose properties cannot be read while the preview captures it: nothing
# changes, rather than a part changed whose value Revert would not have. (Its
# second query is the capture's; the scan before it and the ones after work.)
printf '0\n' >"$split/ns/21"
printf '0\n' >"$split/ns/22"
rm -f "$split/ns/props.count"
: >"$split/actions.log"
split_args=(preview split-query 60 "$merged" natural-scroll 1)
if split_run TEST_FAIL_PROPS_ID=22 TEST_FAIL_PROPS_AT=2 >/dev/null 2>"$split/query.err"; then
	fail 'a preview went ahead with a part it could not read'
fi
grep -Fq 'nothing was changed' "$split/query.err" || fail "the reason: $(cat "$split/query.err")"
[ "$(ns 21)$(ns 22)" = 00 ] || fail "a part changed: $(ns 21)$(ns 22)"
[ ! -s "$split/actions.log" ] || fail "something was set: $(cat "$split/actions.log")"
split_args=(preview-status)
[ "$(split_run)" = $'result\tnone' ] || fail "the refused preview left state: $(split_run)"

# Reset: the default from a part that has the setting (tap to click is only on
# the second interface), and the parts' own saved entries go with the card's.
printf '0\n' >"$split/ns/22.tap"
printf '%s\ttap-to-click\t0\t1\n%s\ttap-to-click\t0\t1\n%s\tnatural-scroll\t1\t0\n' \
	"$merged" "$part22" "$part21" >"$settings"
split_args=(reset "$merged" tap-to-click)
split_run >"$split/reset.out" 2>"$split/reset.err" || fail "reset: $(cat "$split/reset.err")"
[ "$(cat "$split/ns/22.tap")" = 1 ] || fail 'reset did not apply the default from the part that has it'
if grep -q 'tap-to-click' "$settings"; then fail "reset left a saved tap-to-click: $(cat "$settings")"; fi
grep -q "^$part21	natural-scroll" "$settings" || fail 'reset removed another setting'
rm -f "$settings"

printf 'Settings input discovery, stable IDs, preview, rollback, and persistence: PASS\n'
