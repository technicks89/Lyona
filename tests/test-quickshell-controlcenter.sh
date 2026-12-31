#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
# After lib.sh, which drops the display of a desktop this is run from.
DISPLAY=${DISPLAY:-:fixture}
export DISPLAY
make_workspace
# A LightDM login, where light-locker and so Auto Lock can work (#269).
XDG_SESSION_PATH=/org/freedesktop/DisplayManager/Session0
export XDG_SESSION_PATH
test_uid=$(id -u)

mkdir -p "$work/bin" "$work/config/lyona" "$work/home/Pictures/backgrounds" \
	"$work/data/lyona/config/quickshell" "$work/state" "$work/runtime" "$work/power-state"
mkdir -p "$work/config/quickshell"
cp "$repo/config/themes.toml" "$work/config/lyona/themes.toml"
cp "$repo/config/themes.toml" "$work/data/lyona/config/themes.toml"
sed -i '0,/^theme = "[^"]*"/s//theme = "nord"/' \
	"$work/config/lyona/themes.toml" \
	"$work/data/lyona/config/themes.toml"
cp "$repo/config/hotkeys.toml" "$work/config/lyona/hotkeys.toml"
: >"$work/data/lyona/config/quickshell/shell.qml"
: >"$work/config/quickshell/shell.qml"
: >"$work/home/Pictures/backgrounds/wallpaper.png"

for name in quickshell xprop dwm-quickshell-launcher dwm-quickshell-controlcenter dex picom dwm-settings-picom feh maim notify-send pactl brightnessctl xset gsettings light-locker setsid dwm-terminal dwm-default-apps dwm-settings-wallpaper xdg-open nwg-look pkill pgrep pacman; do
	stub_logging_command "$name"
done

stub_command quickshell <<'SH'
#!/bin/sh
case ${1:-} in
--version) printf 'quickshell %s\n' "${DWM_TEST_QUICKSHELL_VERSION:-0.3.0}" ;;
*)
	printf 'quickshell %s\n' "$*" >>"${DWM_TEST_LOG:?}"
	[ -z "${LYONA_QUICKSHELL_RESTART_DETACHED:-}" ] ||
		printf 'quickshell-env LYONA_QUICKSHELL_RESTART_DETACHED=%s\n' \
			"$LYONA_QUICKSHELL_RESTART_DETACHED" >>"$DWM_TEST_LOG"
	# A shell that does not answer, for start-quickshell.
	[ "${1:-}" != ipc ] || [ -z "${DWM_TEST_QUICKSHELL_DOWN:-}" ]
	;;
esac
SH

stub_command pkill <<'SH'
#!/bin/sh
printf 'pkill %s\n' "$*" >>"${DWM_TEST_LOG:?}"
case $* in
*"-x light-locker"*) rm -f "${DWM_TEST_POWER_STATE:?}/light-locker.running" ;;
esac
SH

stub_command pgrep <<'SH'
#!/bin/sh
case "$*" in
"-x picom")
	exit "${DWM_TEST_PICOM_RUNNING:-1}"
	;;
*"-x light-locker"*)
	test -f "${DWM_TEST_POWER_STATE:?}/light-locker.running"
	;;
*)
	exit 1
	;;
esac
SH

stub_command xset <<'SH'
#!/bin/sh
state=${DWM_TEST_POWER_STATE:?}
log=${DWM_TEST_LOG:?}
mkdir -p "$state"

read_state() {
	name=$1
	default=$2
	if [ -f "$state/$name" ]; then
		cat "$state/$name"
	else
		printf '%s\n' "$default"
	fi
}

case ${1:-} in
q)
	dpms_enabled=$(read_state dpms_enabled 0)
	dpms_timeout=$(read_state dpms_timeout 600)
	saver_timeout=$(read_state saver_timeout 0)
	if [ "$dpms_enabled" = 1 ]; then
		dpms_text=Enabled
	else
		dpms_text=Disabled
	fi
	cat <<EOF
Screen Saver:
  prefer blanking:  no    allow exposures:  yes
  timeout:  $saver_timeout    cycle:  600
DPMS (Display Power Management Signaling):
  Standby: $dpms_timeout    Suspend: $dpms_timeout    Off: $dpms_timeout
  DPMS is $dpms_text
EOF
	;;
+dpms)
	printf '1\n' >"$state/dpms_enabled"
	printf 'xset %s\n' "$*" >>"$log"
	;;
-dpms)
	printf '0\n' >"$state/dpms_enabled"
	printf 'xset %s\n' "$*" >>"$log"
	;;
dpms)
	printf '%s\n' "${4:-600}" >"$state/dpms_timeout"
	printf 'xset %s\n' "$*" >>"$log"
	;;
s)
	case ${2:-} in
	off) printf '0\n' >"$state/saver_timeout" ;;
	noblank) : ;;
	*[!0-9]* | "") : ;;
	*) printf '%s\n' "$2" >"$state/saver_timeout" ;;
	esac
	printf 'xset %s\n' "$*" >>"$log"
	;;
*)
	printf 'xset %s\n' "$*" >>"$log"
	;;
esac
SH

stub_command gsettings <<'SH'
#!/bin/sh
state=${DWM_TEST_POWER_STATE:?}
log=${DWM_TEST_LOG:?}
mkdir -p "$state"

case ${1:-} in
get)
	case ${2:-}:${3:-} in
	apps.light-locker:lock-after-screensaver)
		if [ -f "$state/lock_after" ]; then
			printf 'uint32 %s\n' "$(cat "$state/lock_after")"
		else
			printf 'uint32 0\n'
		fi
		;;
	apps.light-locker:lock-on-suspend)
		if [ -f "$state/lock_on_suspend" ]; then
			cat "$state/lock_on_suspend"
		else
			printf 'true\n'
		fi
		;;
	*) exit 1 ;;
	esac
	;;
set)
	printf 'gsettings %s\n' "$*" >>"$log"
	case ${2:-}:${3:-} in
	apps.light-locker:lock-after-screensaver)
		printf '%s\n' "${4:-0}" >"$state/lock_after"
		;;
	apps.light-locker:lock-on-suspend)
		printf '%s\n' "${4:-false}" >"$state/lock_on_suspend"
		;;
	*) exit 1 ;;
	esac
	;;
*)
	printf 'gsettings %s\n' "$*" >>"$log"
	;;
esac
SH

stub_command light-locker <<'SH'
#!/bin/sh
printf 'light-locker %s\n' "$*" >>"${DWM_TEST_LOG:?}"
: >"${DWM_TEST_POWER_STATE:?}/light-locker.running"
SH

stub_command pactl <<'SH'
#!/bin/sh
case "$*" in
info)
	printf 'Server Name: PipeWire\n'
	;;
*)
	printf 'pactl %s\n' "$*" >>"$DWM_TEST_LOG"
	;;
esac
SH

stub_command theme-apply-stub <<'SH'
#!/bin/sh
exit 0
SH

run_helper_path="$work/bin:/usr/bin:/bin"

run_helper() {
	DWM_TEST_LOG="$work/actions.log" \
		DWM_TEST_SYNC=1 \
		HOME="$work/home" \
		XDG_CONFIG_HOME="$work/config" \
		XDG_DATA_HOME="$work/data" \
		XDG_STATE_HOME="$work/state" \
		XDG_RUNTIME_DIR="$work/runtime" \
		DWM_APPEARANCE_APPLY_HELPER="$work/bin/theme-apply-stub" \
		DWM_TEST_POWER_STATE="$work/power-state" \
		DWM_TEST_MODE=1 \
		DWM_TEST_QUICKSHELL_VERSION="${DWM_TEST_QUICKSHELL_VERSION:-0.3.0}" \
		DWM_HEALTH_COMMAND_TIMEOUT=2 \
		PATH="$run_helper_path" \
		"$repo/scripts/dwm-quickshell-controlcenter" "$@"
}

health=$(run_helper health)
printf '%s\n' "$health" | grep -Fqx 'ok	Quickshell	Available'
printf '%s\n' "$health" | grep -Fqx 'ok	xset	xset is available'
printf '%s\n' "$health" | grep -Fqx 'ok	light-locker	light-locker is available'
printf '%s\n' "$health" | grep -Fqx 'ok	Themes configuration	Readable'
printf '%s\n' "$health" | grep -Fqx 'ok	Quickshell configuration	Readable'

newer_health=$(DWM_TEST_QUICKSHELL_VERSION='0.3.1' run_helper health)
printf '%s\n' "$newer_health" | grep -Fqx "$(printf 'ok\tQuickshell\tAvailable')"
DWM_TEST_MODE=1 DWM_TEST_QUICKSHELL_VERSION=0.3.0 \
	"$repo/scripts/dwm-quickshell-version-check"
DWM_TEST_MODE=1 DWM_TEST_QUICKSHELL_VERSION=0.3.1 \
	"$repo/scripts/dwm-quickshell-version-check"
DWM_TEST_MODE=1 DWM_TEST_QUICKSHELL_VERSION=0.4.0 \
	"$repo/scripts/dwm-quickshell-version-check"
if DWM_TEST_MODE=1 DWM_TEST_QUICKSHELL_VERSION=0.2.1 \
	"$repo/scripts/dwm-quickshell-version-check" 2>"$work/quickshell-version.err"; then
	printf 'Version check accepted unsupported upstream Quickshell 0.2.1.\n' >&2
	exit 1
fi
grep -Fq 'unsupported Quickshell version: 0.2.1' "$work/quickshell-version.err"

outdated_health=$(DWM_TEST_QUICKSHELL_VERSION=0.2.1 run_helper health)
printf '%s\n' "$outdated_health" | grep -Fqx 'error	Quickshell	Outdated'

sed -i 's/^\[active\]$/  [active] # retained header comment/' \
	"$work/config/lyona/themes.toml"
sed -i 's/^\[theme.dracula\]$/  [theme.dracula] # retained theme comment/' \
	"$work/config/lyona/themes.toml"

info=$(run_helper info)
printf '%s\n' "$info" | grep -Fqx 'Theme	nord'
printf '%s\n' "$info" | grep -Fqx 'Audio	PipeWire'

themes=$(run_helper themes)
printf '%s\n' "$themes" | grep -Fqx 'active	nord'
printf '%s\n' "$themes" | grep -Fqx 'available	dracula'

run_helper theme-set dracula >"$work/theme-set.out"
grep -Fqx 'theme	dracula' "$work/theme-set.out"
grep -Fq 'theme = "dracula"' "$work/config/lyona/themes.toml"

if run_helper theme-set missing-theme 2>"$work/theme-set.err"; then
	exit 1
fi
grep -Fq 'theme is unavailable, invalid, or the source is unsafe to mutate: missing-theme' \
	"$work/theme-set.err"

# The installed layout (Sync Sprint 12 S12-13): the command in PREFIX/bin, the
# libraries it sources in PREFIX/lib/lyona, and the shipped themes, which it
# falls back to without a user file, in PREFIX/share/lyona/config.
mkdir -p "$work/prefix/bin" "$work/prefix/lib/lyona" "$work/prefix/share/lyona/config"
stage_helpers prefix "$work/prefix" dwm-quickshell-controlcenter
cp "$work/data/lyona/config/themes.toml" "$work/prefix/share/lyona/config/"
rm "$work/config/lyona/themes.toml"
installed_themes=$(HOME="$work/home" XDG_CONFIG_HOME="$work/config" \
	XDG_DATA_HOME="$work/data" "$work/prefix/bin/dwm-quickshell-controlcenter" themes)
printf '%s\n' "$installed_themes" | grep -Fqx 'active	nord'
printf '%s\n' "$installed_themes" | grep -Fqx 'available	dracula'
cp "$work/data/lyona/config/themes.toml" "$work/config/lyona/themes.toml"

rm "$work/config/lyona/themes.toml" "$work/data/lyona/config/themes.toml"
run_helper theme-set dracula >"$work/theme-set-source.out"
grep -Fqx 'theme	dracula' "$work/theme-set-source.out"
grep -Fq 'theme = "dracula"' "$work/config/lyona/themes.toml"

# #282: Restart NetworkManager is the System Health repair, through polkit,
# not sudo in a terminal; its refusal is the action's error.
cat >"$work/prefix/bin/dwm-system-health" <<EOF
#!/bin/sh
printf 'dwm-system-health %s\n' "\$*" >>"$work/actions.log"
[ -z "\${DWM_TEST_HEALTH_FAIL:-}" ] || { printf 'pkexec is not available\n' >&2; exit 1; }
printf 'repair\toverview\tok\trestart-networkmanager\n'
EOF
chmod +x "$work/prefix/bin/dwm-system-health"
run_installed_action() {
	DWM_TEST_LOG="$work/actions.log" DWM_TEST_SYNC=1 HOME="$work/home" XDG_CONFIG_HOME="$work/config" \
		XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" \
		DWM_TEST_MODE=1 PATH="$run_helper_path" "$work/prefix/bin/dwm-quickshell-controlcenter" action "$@"
}
: >"$work/actions.log"
run_installed_action restart-networkmanager >"$work/nm.out"
grep -Fqx 'action	restart-networkmanager' "$work/nm.out"
grep -Fqx 'dwm-system-health repair-privileged restart-networkmanager' "$work/actions.log"
if grep -Eq 'sudo|terminal' "$work/actions.log"; then
	printf 'Restart NetworkManager still runs sudo in a terminal\n' >&2
	exit 1
fi
if DWM_TEST_HEALTH_FAIL=1 run_installed_action restart-networkmanager >/dev/null 2>"$work/nm.err"; then
	printf 'a refused NetworkManager restart was reported as done\n' >&2
	exit 1
fi
grep -Fqx 'pkexec is not available' "$work/nm.err"
rm -f "$work/prefix/bin/dwm-system-health"

keybinds=$(run_helper keybinds)
printf '%s\n' "$keybinds" | grep -Fqx 'Super + R	App launcher'
printf '%s\n' "$keybinds" | grep -Fqx 'Super + F1	Control center'
printf '%s\n' "$keybinds" | grep -Fqx 'Super + 0	Show all tags'
# #629: the tag keys, once for all of them, and what is printed on a key.
printf '%s\n' "$keybinds" | grep -Fqx 'Super + 1 to 9	Go to that tag	 1 2 3 4 5 6 7 8 9'
printf '%s\n' "$keybinds" | grep -Fqx 'Super Shift + 1 to 9	Send the window to that tag	 1 2 3 4 5 6 7 8 9'
printf '%s\n' "$keybinds" | grep -Fqx 'Super + /	Keybinds cheatsheet'
printf '%s\n' "$keybinds" | grep -Fqx 'Volume Up	Volume up'
printf '%s\n' "$keybinds" | grep -Fqx 'Super Ctrl + L	Lock the screen'
printf '%s\n' "$keybinds" | grep -Eq 'XF86|slash|comma' && exit 1
# #293: plain words in the keybind viewer, not dwm's internal names.
printf '%s\n' "$keybinds" | grep -Fqx 'Super Shift + H	Taller window in stack'
printf '%s\n' "$keybinds" | grep -Eiq 'cfact|master' && exit 1
# Super+W says Looking Glass is missing rather than failing silently.
looking_glass=$(sed -n 's/^.*key="w", *desc="Looking Glass (VM)", *func="spawn", *cmd="\(.*\)" },$/\1/p' "$repo/config/hotkeys.toml")
[ -n "$looking_glass" ]
: >"$work/actions.log"
DWM_TEST_LOG="$work/actions.log" PATH="$work/bin:/usr/bin:/bin" sh -c "$looking_glass"
grep -Fq 'notify-send -a lyona Looking Glass is not installed' "$work/actions.log"
stub_logging_command looking-glass-client
: >"$work/actions.log"
DWM_TEST_LOG="$work/actions.log" PATH="$work/bin:/usr/bin:/bin" sh -c "$looking_glass"
grep -Fqx 'looking-glass-client -F' "$work/actions.log"
rm -f "$work/bin/looking-glass-client"
if printf '%s\n' "$keybinds" | grep -Fq 'Super + Alt + 0'; then
	printf 'Legacy tag-10 show-all binding is still exposed.\n' >&2
	exit 1
fi
grep -Fq 'title: "dwm control center utility"' \
	"$repo/config/quickshell/controlcenter/UtilityDetailWindow.qml"
grep -Fq '{ title="dwm control center utility", isfloating=1, alwaysontop=1 }' \
	"$repo/config/window-rules.toml"

# The power provider is dwm-settings-power (#282); these go through the Control
# Center helper, which forwards power-* to it for a shell from before the split.
power=$(run_helper power-status)
printf '%s\n' "$power" | grep -Fqx 'dpms_available	1'
printf '%s\n' "$power" | grep -Fqx 'dpms_enabled	0'
printf '%s\n' "$power" | grep -Fqx 'lock_available	1'
printf '%s\n' "$power" | grep -Fqx 'lock_enabled	0'

: >"$work/power-state/light-locker.running"
: >"$work/actions.log"
test ! -e "$work/config/lyona/power.conf"
run_helper power-apply
test -e "$work/power-state/light-locker.running"
if grep -Fq 'pkill -u ' "$work/actions.log"; then
	exit 1
fi
# No saved power config: the D-13 defaults (Sync Sprint 12 S12-10). The screen
# turns off after 10 minutes idle and the desktop locks 5 seconds later.
grep -Fqx 'xset +dpms' "$work/actions.log"
grep -Fqx 'xset dpms 600 600 600' "$work/actions.log"
grep -Fqx 'xset s 600' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-after-screensaver 5' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-on-suspend true' "$work/actions.log"
power=$(run_helper power-status)
printf '%s\n' "$power" | grep -Fqx 'dpms_enabled	1'
printf '%s\n' "$power" | grep -Fqx 'lock_enabled	1'
test ! -e "$work/config/lyona/power.conf"
rm -f "$work/power-state/light-locker.running"

: >"$work/actions.log"
run_helper power-dpms-timeout 900 >"$work/power-dpms-timeout.out"
grep -Fqx 'power-dpms-timeout	900' "$work/power-dpms-timeout.out"
# #293: timeouts as people say them.
grep -Fq 'notify-send -a lyona Display power updated The screen turns off after 15 minutes' "$work/actions.log"
grep -Fq 'dpms_enabled=1' "$work/config/lyona/power.conf"
grep -Fq 'dpms_timeout=900' "$work/config/lyona/power.conf"
grep -Fqx 'xset +dpms' "$work/actions.log"
grep -Fqx 'xset dpms 900 900 900' "$work/actions.log"
power=$(run_helper power-status)
printf '%s\n' "$power" | grep -Fqx 'dpms_enabled	1'
printf '%s\n' "$power" | grep -Fqx 'dpms_timeout	900'

: >"$work/actions.log"
run_helper power-lock-timeout 300 >"$work/power-lock-timeout.out"
grep -Fqx 'power-lock-timeout	300' "$work/power-lock-timeout.out"
# #293: one sender name, and timeouts as people say them.
grep -Fq 'notify-send -a lyona Locking updated The screen locks after 5 minutes' "$work/actions.log"
grep -Fq 'DWM Control Center' "$work/actions.log" && exit 1
grep -Fq 'lock_enabled=1' "$work/config/lyona/power.conf"
grep -Fq 'lock_timeout=300' "$work/config/lyona/power.conf"
grep -Fqx 'xset s 300' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-after-screensaver 5' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-on-suspend true' "$work/actions.log"
grep -Fqx 'light-locker ' "$work/actions.log"
power=$(run_helper power-status)
printf '%s\n' "$power" | grep -Fqx 'lock_enabled	1'
printf '%s\n' "$power" | grep -Fqx 'lock_timeout	300'
printf '%s\n' "$power" | grep -Fqx 'lock_running	1'

: >"$work/actions.log"
run_helper power-lock off >"$work/power-lock-off.out"
grep -Fqx 'power-lock	0' "$work/power-lock-off.out"
grep -Fq 'lock_enabled=0' "$work/config/lyona/power.conf"
grep -Fqx 'xset s off' "$work/actions.log"
grep -Fqx 'xset s noblank' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-after-screensaver 0' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-on-suspend false' "$work/actions.log"
grep -Fqx "pkill -u $test_uid -x light-locker --env DISPLAY=$DISPLAY" "$work/actions.log"
test ! -e "$work/power-state/light-locker.running"

printf '0\n' >"$work/power-state/dpms_enabled"
printf '60\n' >"$work/power-state/dpms_timeout"
printf '600\n' >"$work/power-state/saver_timeout"
printf '5\n' >"$work/power-state/lock_after"
printf 'true\n' >"$work/power-state/lock_on_suspend"
: >"$work/power-state/light-locker.running"
: >"$work/actions.log"
run_helper power-apply
grep -Fqx 'xset +dpms' "$work/actions.log"
grep -Fqx 'xset dpms 900 900 900' "$work/actions.log"
grep -Fqx 'xset s off' "$work/actions.log"
grep -Fqx 'xset s noblank' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-after-screensaver 0' "$work/actions.log"
grep -Fqx 'gsettings set apps.light-locker lock-on-suspend false' "$work/actions.log"
grep -Fqx 'false' "$work/power-state/lock_on_suspend"
grep -Fqx "pkill -u $test_uid -x light-locker --env DISPLAY=$DISPLAY" "$work/actions.log"
test ! -e "$work/power-state/light-locker.running"

# The restart runs in its own session, so stopping the Quickshell that started
# it does not end it before it starts the new one. This setsid runs the
# detached copy in the foreground, so the test sees both halves.
stub_command setsid <<'SH'
#!/bin/sh
printf 'setsid %s\n' "$*" >>"${DWM_TEST_LOG:?}"
[ "${1:-}" != -f ] || shift
"$@"
SH
: >"$work/actions.log"
run_helper action restart-quickshell >"$work/quickshell.out"
grep -Fq 'setsid -f env LYONA_QUICKSHELL_RESTART_DETACHED=1 ' "$work/actions.log" ||
	{
		printf 'restart-quickshell did not detach before stopping the shell\n' >&2
		exit 1
	}
grep -Fqx 'action	restart-quickshell' "$work/quickshell.out"
# The new shell must not inherit the detached copy's marker: its Control
# Center's next restart then stopped it in place and died with it.
if grep -Fq 'quickshell-env LYONA_QUICKSHELL_RESTART_DETACHED=' "$work/actions.log"; then
	printf 'restart-quickshell passed its detach marker to the new shell\n' >&2
	exit 1
fi
if DWM_TEST_QUICKSHELL_VERSION=0.2.1 run_helper action restart-quickshell \
	>"$work/quickshell-outdated.out" 2>"$work/quickshell-outdated.err"; then
	printf 'Restart accepted an unsupported Quickshell version.\n' >&2
	exit 1
fi
grep -Fq 'compatible Quickshell 0.3.0 or newer is required' \
	"$work/quickshell-outdated.err"
# Sync Sprint 16 R16-49: as autostart does, only the managed instance, found by
# its config path, never every process named quickshell; and started again with
# --path, the instance the keys address.
if grep -Fq 'pkill -x quickshell' "$work/actions.log"; then
	printf 'restart-quickshell still kills every quickshell\n' >&2
	exit 1
fi
grep -Fq "quickshell list --path $work/config/quickshell/shell.qml --json" "$work/actions.log"
grep -Fq "quickshell --path $work/config/quickshell/shell.qml --no-duplicate" "$work/actions.log"

# #394: start-quickshell, what a shell key asks for when no shell answers,
# starts the shell with no shell of this session running, and no detaching;
# with one answering it starts nothing. The stopping side is
# tests/test-quickshell-starting-instance.sh.
: >"$work/actions.log"
DWM_TEST_QUICKSHELL_DOWN=1 run_helper action start-quickshell >"$work/quickshell-start.out"
grep -Fqx 'action	start-quickshell' "$work/quickshell-start.out"
grep -Fq "quickshell --path $work/config/quickshell/shell.qml --no-duplicate" "$work/actions.log" || {
	printf 'start-quickshell did not start a shell that was not running\n' >&2
	exit 1
}
if grep -Fq 'setsid -f env LYONA_QUICKSHELL_RESTART_DETACHED=1 ' "$work/actions.log"; then
	printf 'start-quickshell went through the restart\n' >&2
	exit 1
fi
: >"$work/actions.log"
run_helper action start-quickshell >"$work/quickshell-start.out"
if grep -Fq -- '--no-duplicate' "$work/actions.log"; then
	printf 'start-quickshell started a second shell beside one that answers\n' >&2
	exit 1
fi

: >"$work/actions.log"
run_helper action restart-picom >"$work/picom.out"
grep -Fqx 'action	restart-picom' "$work/picom.out"
grep -Fqx 'dwm-settings-picom restart' "$work/actions.log"

: >"$work/actions.log"
run_helper action open-wallpapers >"$work/wallpapers.out"
grep -Fqx 'action	open-wallpapers' "$work/wallpapers.out"
grep -Fq "xdg-open $work/home/Pictures/backgrounds" "$work/actions.log"

: >"$work/actions.log"
run_helper action gtk-settings >"$work/gtk-settings.out"
grep -Fqx 'action	gtk-settings' "$work/gtk-settings.out"
grep -Fqx 'nwg-look ' "$work/actions.log"
rm -f "$work/bin/nwg-look"
mkdir -p "$work/safe-bin"
ln -sf "$(command -v dirname)" "$work/safe-bin/dirname"
run_helper_path="$work/bin:$work/safe-bin"
if run_helper action gtk-settings 2>"$work/gtk-settings.err"; then
	exit 1
fi
grep -Fqx 'nwg-look is unavailable' "$work/gtk-settings.err"
run_helper_path="$work/bin:/usr/bin:/bin"

: >"$work/actions.log"
run_helper action reload-wallpaper >"$work/reload-wallpaper.out"
grep -Fqx 'action	reload-wallpaper' "$work/reload-wallpaper.out"
grep -Fqx 'dwm-settings-wallpaper randomize' "$work/actions.log"
if grep -Fq 'feh --randomize --bg-fill' "$work/actions.log"; then
	printf 'Managed wallpaper reload bypassed the settings helper\n' >&2
	exit 1
fi

: >"$work/actions.log"
DWM_SETTINGS_WALLPAPER_HELPER=$work/missing-wallpaper-helper \
	run_helper action reload-wallpaper >"$work/legacy-reload-wallpaper.out"
grep -Fq "feh --randomize --bg-fill $work/home/Pictures/backgrounds/wallpaper.png" \
	"$work/actions.log"

rm -f "$work/home/Pictures/backgrounds/wallpaper.png"
if DWM_SETTINGS_WALLPAPER_HELPER=$work/missing-wallpaper-helper \
	run_helper action reload-wallpaper 2>"$work/reload-wallpaper.err"; then
	exit 1
fi
grep -Fqx "no loadable wallpaper images found in $work/home/Pictures/backgrounds" "$work/reload-wallpaper.err"

if run_helper action not-real 2>"$work/action.err"; then
	exit 1
fi
grep -Fqx 'unknown action: not-real' "$work/action.err"

# Self-Heal passes an executable path as one argv value, including punctuation.
self_heal_script="$work/self heal 'quoted';.sh"
cat >"$self_heal_script" <<'SH'
#!/bin/sh
printf 'self-heal invoked\n'
exit "${DWM_TEST_SELF_HEAL_STATUS:-0}"
SH
chmod +x "$self_heal_script"
cp "$work/bin/dwm-terminal" "$work/bin/dwm-terminal.saved"
cat >"$work/bin/dwm-terminal" <<'SH'
#!/bin/sh
if [ "$1" = --print-command ]; then
	exit "${DWM_TEST_TERMINAL_STATUS:-0}"
fi
[ "$1" = -e ] || exit 2
shift
exec "$@"
SH
chmod +x "$work/bin/dwm-terminal"
# #293: Quick Actions offers Self-Heal only once it is set up.
run_helper optional-actions >"$work/optional-unset.out"
grep -Fq 'self-heal' "$work/optional-unset.out" && exit 1
printf '%s\n' "$self_heal_script" >"$work/config/lyona/self-heal.path"
run_helper optional-actions >"$work/optional-set.out"
grep -Fqx 'optional-action	self-heal' "$work/optional-set.out"
printf '\n' | run_helper action self-heal >"$work/self-heal.out"
grep -Fqx 'self-heal invoked' "$work/self-heal.out"
# After the synchronous terminal's prompt, which has no newline.
grep -Eq 'action	self-heal	terminal$' "$work/self-heal.out"
grep -Fq 'Self-Heal exited with status 0.' "$work/self-heal.out"
status=0
printf '\n' | DWM_TEST_SELF_HEAL_STATUS=7 run_helper action self-heal >"$work/self-heal-fail.out" || status=$?
[ "$status" -eq 7 ]
if DWM_SELF_HEAL_SCRIPT="$work/missing" run_helper action self-heal 2>"$work/self-heal-missing.err"; then
	exit 1
fi
grep -Fq 'Self-Heal script is not executable' "$work/self-heal-missing.err"
if DWM_TEST_TERMINAL_STATUS=127 run_helper action self-heal \
	>"$work/self-heal-no-terminal.out" 2>"$work/self-heal-no-terminal.err"; then
	printf 'Self-Heal accepted an unavailable terminal backend\n' >&2
	exit 1
fi
[ ! -s "$work/self-heal-no-terminal.out" ]
grep -Fq 'Self-Heal requires an available terminal' "$work/self-heal-no-terminal.err"
rm "$work/config/lyona/self-heal.path"
mv "$work/bin/dwm-terminal.saved" "$work/bin/dwm-terminal"

# The font model's two file watches came with it out of the Appearance model (#282).
appearance_watches=$(cat "$repo/config/quickshell/appearance/AppearanceModel.qml" \
	"$repo/config/quickshell/appearance/FontModel.qml")
[ "$(printf '%s\n' "$appearance_watches" | grep -Fc 'ChangeWatch {')" -eq 6 ]
grep -Fq 'themes.toml' "$repo/config/quickshell/appearance/AppearanceModel.qml"
grep -Fq 'ClickAwayPopup {' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'onDismissed: controlCenterModel.close()' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
# Not a Qt::Popup: Qt closed every popup at once in a focus race (#397).
grep -Fq 'grabFocus: false' "$repo/config/quickshell/core/ClickAwayPopup.qml"
grep -Fq 'property bool wantsKeyboard: true' "$repo/config/quickshell/core/ClickAwayPopup.qml"
grep -Fq 'function applyAppearanceColors(colors, darkMode)' "$repo/config/quickshell/core/Theme.qml"
grep -Fq 'root.text = colors.text' "$repo/config/quickshell/core/Theme.qml"
grep -Fq 'label: root.delegated ? "Advanced" : root.busy ? "Connecting..." : "Connect"' "$repo/config/quickshell/network/NetworkWifiRow.qml"
grep -Fq 'property bool wifiPasswordPromptVisible: false' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'root.wifiPasswordPromptVisible = true;' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'root.networkModel.cancelWifiPasswordPrompt()' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'wifiPasswordInput.forceActiveFocus();' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'open: panelWindow !== null && panelWindow.screen !== null' "$repo/config/quickshell/network/NetworkWindow.qml"
# Either prompt, the password one or the hidden network one (#471), hides the
# popover and takes the keyboard from it.
grep -Fq 'readonly property bool promptVisible: root.wifiPasswordPromptVisible || root.hiddenPromptVisible' \
	"$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'enabled: !root.networkModel.promptVisible' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'wantsKeyboard: !networkModel.promptVisible' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq '&& networkModel.visible && !networkModel.promptVisible' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'FloatingWindow {' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'title: "dwm network password"' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq '{ title="dwm network password",     isfloating=1, alwaysontop=1 }' \
	"$repo/config/window-rules.toml"
grep -Fq 'screen: root.panelWindow ? root.panelWindow.screen : null' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'model: Quickshell.screens' "$repo/config/quickshell/shell.qml"
grep -Fq 'screen: modelData' "$repo/config/quickshell/shell.qml"
grep -Fq 'function selectPanelPopup(panel, popupId)' "$repo/config/quickshell/shell.qml"
grep -Fq 'if (popupId !== "network") networkModel.close();' "$repo/config/quickshell/shell.qml"
grep -Fq 'onPopupRequested: (panel, popupId) => root.selectPanelPopup(panel, popupId)' "$repo/config/quickshell/shell.qml"
grep -Fq 'readonly property var activePanelWindow: selectedPanelWindow && selectedPanelWindow.screen' "$repo/config/quickshell/shell.qml"
grep -Fq 'signal popupRequested(var panelWindow, string popupId)' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'model: root.state.workspaceIndexes(root.screen)' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'selected: modelData === root.state.currentWorkspaceForScreen(root.screen)' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'onClicked: root.state.switchWorkspaceForScreen(root.screen, modelData)' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'screen.devicePixelRatio' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'Math.round(screen.x)' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'Math.round(screen.y)' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'Math.round(screen.width * pixelRatio)' "$repo/config/quickshell/state/DwmState.qml"
if grep -Eq 'screen\.(x|y) \* pixelRatio' "$repo/config/quickshell/state/DwmState.qml"; then
	exit 1
fi
grep -Fq 'root.monitorWorkspaceRows.length > 0' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'property var monitorWorkspaceRows: []' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'function workspaceIndexes(screen)' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'function currentWorkspaceForScreen(screen)' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'function switchWorkspaceForScreen(screen, index)' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'root.launcherModel.openOnScreen(targetScreen);' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'root.settingsModel.openOnScreen(targetScreen);' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'root.controlCenterModel.openKeybindsOnScreen(targetScreen);' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'root.controlCenterModel.openInfoOnScreen(targetScreen);' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'screen: launcherModel.targetScreen' "$repo/config/quickshell/launcher/LauncherWindow.qml"
grep -Fq 'screen: settingsModel.targetScreen' "$repo/config/quickshell/settings/SettingsWindow.qml"
grep -Fq 'screen: controlCenterModel.utilityScreen' "$repo/config/quickshell/controlcenter/UtilityDetailWindow.qml"
grep -Fq 'onClosed: root.networkModel.cancelWifiPasswordPrompt()' "$repo/config/quickshell/network/NetworkWindow.qml"
grep -Fq 'function cancelWifiPasswordPrompt()' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'return profile.active;' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'args.push("--password-stdin");' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'args.push(network.security);' "$repo/config/quickshell/network/NetworkModel.qml"
grep -Fq 'stdinEnabled: true' "$repo/config/quickshell/network/NetworkModel.qml"
test "$(grep -Fc 'root.busy || actionProcess.running' "$repo/config/quickshell/network/NetworkModel.qml")" -eq 4
if grep -Fq 'args.push(root.wifiPassword)' "$repo/config/quickshell/network/NetworkModel.qml"; then
	exit 1
fi
select_wifi_guard=$(
	sed -n '/if (root.selectedWifiIndex === index) {/,/^[[:space:]]*}/p' \
		"$repo/config/quickshell/network/NetworkModel.qml"
)
printf '%s\n' "$select_wifi_guard" | grep -Fq 'return;'
if grep -Fq 'Layout.preferredHeight: root.networkModel.selectedWifiNetwork()' "$repo/config/quickshell/network/NetworkWindow.qml"; then
	exit 1
fi
grep -Fq 'readonly property int cardWidth: Theme.controlCenterWidth' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'readonly property int cardWidth: Theme.controlCenterWidth' "$repo/config/quickshell/power/PowerMenuWindow.qml"
grep -Fq '? Theme.controlCenterX' "$repo/config/quickshell/power/PowerMenuWindow.qml"
grep -Fq 'property bool navigates: false' "$repo/config/quickshell/core/MenuRow.qml"
grep -Fq 'MenuHeader {' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'readonly property int compactRowHeight: Math.max(Theme.dp(28), Theme.fontBodySize + Theme.dp(12))' \
	"$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'margin: Theme.spacingLg' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
if grep -Fq 'SectionLabel {' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"; then
	printf 'Control Center still renders redundant overview section headers\n' >&2
	exit 1
fi
if grep -Fq 'text: root.powerModel.dpmsEnabled' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml" ||
	grep -Fq 'text: root.powerModel.lockEnabled' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"; then
	printf 'Control Center still renders duplicate power status labels\n' >&2
	exit 1
fi
grep -Fq '? Theme.formatDuration(root.powerModel.dpmsTimeout) : "Off"' \
	"$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq '? Theme.formatDuration(root.powerModel.lockTimeout) : "Off"' \
	"$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'MenuHeader {' "$repo/config/quickshell/power/PowerMenuWindow.qml"
grep -Fq 'delegate: MenuRow {' "$repo/config/quickshell/power/PowerMenuWindow.qml"
grep -Fq 'popupHeight: powerCard.implicitHeight' "$repo/config/quickshell/power/PowerMenuWindow.qml"
if [ -e "$repo/config/quickshell/power/PowerMenuActionButton.qml" ]; then
	exit 1
fi
grep -Fq 'label: "Applications"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'root.launcherModel.openOnScreen(targetScreen);' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'launcherModel: launcherModel' "$repo/config/quickshell/shell.qml"
grep -Fq 'label: "Quick Actions"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'model: root.controlCenterModel.actions' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'command: Commands.controlCenterHelperCommand("optional-actions")' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
# #293: feedback names the action, not its id, and says when it opened a terminal.
grep -Fq 'root.message = "Running " + root.actionLabel(action) + "...";' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
grep -Fq '? label + (root.actionInTerminal ? ": opened in a terminal" : ": done")' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
grep -Fq 'Action dispatched' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml" && exit 1
grep -Fq 'root.actionSucceeded = this.text.indexOf("action\t") === 0' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
grep -Fq 'root.message = root.actionSucceeded' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
grep -Fq 'function openWidgets()' "$repo/config/quickshell/controlcenter/ControlCenterModel.qml"
grep -Fq 'label: "Settings"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'label: "System Health"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'label: "Keybinds"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'label: "System Info"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
if grep -Fq 'Reload QS-Config' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"; then
	exit 1
fi
if grep -Fq 'property string sidePanel' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"; then
	exit 1
fi
[ "$(grep -Fc 'ShellSurface {' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml")" -eq 1 ]
grep -Fq 'PanelTooltip {' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'mask: Region {}' "$repo/config/quickshell/core/PanelTooltip.qml"
grep -Fq 'anchor.edges: Edges.Left | Edges.Top' "$repo/config/quickshell/core/PanelTooltip.qml"
grep -Fq 'anchor.gravity: Edges.Right | Edges.Bottom' "$repo/config/quickshell/core/PanelTooltip.qml"
grep -Fq 'root.anchorItem.mapToGlobal(edge, 0)' "$repo/config/quickshell/core/PanelTooltip.qml"
# anchor.rect.x is a live binding (a DPI change or monitor hot-plug between
# anchoring passes must not leave it stale), not only set from onAnchoring (#343).
grep -Fq 'anchor.rect.x: TooltipPosition.clampedX(root.anchorWindow.width, root.width, root.anchorX, root.rightAligned)' \
	"$repo/config/quickshell/core/PanelTooltip.qml"
if sed -n '/anchor.onAnchoring: {/,/^    }/p' "$repo/config/quickshell/core/PanelTooltip.qml" | grep -Fq 'anchor.rect.x ='; then
	printf 'PanelTooltip.qml still sets anchor.rect.x imperatively from onAnchoring\n' >&2
	exit 1
fi
grep -Fq 'opacity: 1.0' "$repo/config/quickshell/core/PanelPill.qml"
grep -Fq 'opacity: 1.0' "$repo/config/quickshell/core/ShellSurface.qml"
grep -Fq 'opacity: 1.0' "$repo/config/quickshell/core/ClickAwayPopup.qml"
grep -Fq 'RunningAppsArea { state: root.state }' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'onFocusRequested: windowId => root.state.focusWindow(windowId)' "$repo/config/quickshell/panel/RunningAppsArea.qml"
grep -Fq 'source: Icons.windowIcon(root.app.appClass)' "$repo/config/quickshell/panel/RunningAppItem.qml"
# #280 VM: a class with no themed icon gets the generic one when the theme has it,
# else its initial: never an empty button, nor Qt's missing-image checkerboard.
grep -Fq 'Quickshell.hasThemeIcon(name)' "$repo/config/quickshell/core/Icons.qml"
grep -Fq 'text: Icons.initialFor(root.app.appClass)' "$repo/config/quickshell/panel/RunningAppItem.qml"
grep -Fq 'text: Icons.initialFor(root.window.appClass)' "$repo/config/quickshell/overview/OverviewCard.qml"
# Each panel names its own monitor's window (#280 VM).
grep -Fq 'root.state.titleForScreen(root.screen)' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'root.state.statusSegments' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'required property var powerModel' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'root.powerModel.batteryPercent.toString() + "%"' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'visible: root.powerModel.batteryAvailable' "$repo/config/quickshell/panel/DwmPanel.qml"
[ "$(grep -Fc 'PowerModel {' "$repo/config/quickshell/shell.qml")" -eq 1 ]
grep -Fq 'powerModel: powerModel' "$repo/config/quickshell/shell.qml"
if grep -Fq 'visible: root.state.batteryAvailable' "$repo/config/quickshell/panel/DwmPanel.qml"; then
	exit 1
fi
grep -Fq 'root.batteryAvailable = true;' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'trimmed.indexOf("BAT ") === 0' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'color: Theme.barBackground' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'aboveWindows: root.state.fullscreenMonitorIndexes.indexOf(' \
	"$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'root.state.screenIndex(root.screen)) === -1' \
	"$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'property var fullscreenMonitorIndexes: []' \
	"$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'key === "fullscreen_monitors"' "$repo/config/quickshell/state/DwmState.qml"
if grep -Fq 'color: Theme.transparent' "$repo/config/quickshell/panel/DwmPanel.qml"; then
	exit 1
fi
grep -Fq 'root.controlsModel.volumeUp();' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'root.controlsModel.volumeDown();' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'visible: root.controlsModel.volumeText !== "VOL unavailable"' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'root.controlsModel.volumePercent.toString() + "%"' "$repo/config/quickshell/panel/DwmPanel.qml"
grep -Fq 'trimmed !== "AC"' "$repo/config/quickshell/state/DwmState.qml"
grep -Fq 'root.powerMenuModel.open("controlcenter")' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'powerMenuModel.anchorSource === "controlcenter"' "$repo/config/quickshell/power/PowerMenuWindow.qml"
if grep -Fq 'danger: modelData.id === "shutdown"' "$repo/config/quickshell/power/PowerMenuWindow.qml"; then
	exit 1
fi
if grep -Fq 'danger: true' "$repo/config/quickshell/power/PowerMenuWindow.qml"; then
	exit 1
fi

printf 'Quickshell control center helper: PASS\n'
