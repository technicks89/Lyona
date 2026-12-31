#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
provider=$repo/scripts/dwm-settings-provider
launcher=$repo/scripts/dwm-settings
make_workspace

make_tools() {
	directory=$1
	shift
	mkdir -p "$directory"
	for tool in "$@"; do
		target=$(command -v "$tool")
		ln -s "$target" "$directory/$tool"
	done
}

make_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'exit 0' >"$path"
	chmod +x "$path"
}

make_failing_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'exit 1' >"$path"
	chmod +x "$path"
}

make_notification_bus_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'printf '\''{"type":"u","data":[4242]}\n'\''' >"$path"
	chmod +x "$path"
}

make_live_notification_bus_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		"printf '{\"type\":\"u\",\"data\":[%s]}\\n' \"\$PPID\"" >"$path"
	chmod +x "$path"
}

make_notification_monitor_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		"printf '%s\\n' \"\$*\" >\"\${DWM_SETTINGS_MONITOR_LOG:?}\"" \
		"printf 'signal\\n'" >"$path"
	chmod +x "$path"
}

make_appearance_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "appearance-protocol\t1\t0\nprovider\tappearance\tavailable\tread-only\tfixture\nsource\tuser\t/fixture/themes.toml\nactive\tnone\tnone\tselected\ntheme\tnone\tselected\tvalid\ttrue\tautomatic\tfixture\n"' >"$path"
	chmod +x "$path"
}

make_header_only_appearance_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'printf "appearance-protocol\t1\t0\n"' >"$path"
	chmod +x "$path"
}

make_empty_active_appearance_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "appearance-protocol\t1\t0\nprovider\tappearance\tavailable\tread-only\tfixture\nsource\tuser\t/fixture/themes.toml\nactive\t\t\tselected\ntheme\tnord\tselected\tvalid\ttrue\tautomatic\tfixture\n"' >"$path"
	chmod +x "$path"
}

make_malformed_appearance_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'printf "not-an-appearance-snapshot\n"' >"$path"
	chmod +x "$path"
}

make_preamble_appearance_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'printf "preamble\nappearance-protocol\t1\t0\n"' >"$path"
	chmod +x "$path"
}

make_font_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tavailable\tSans\t1.25\tFixture text scale\n"' >"$path"
	chmod +x "$path"
}

make_custom_font_stub() {
	path=$1
	payload=$2
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' "printf '%s\\n' '$payload'" >"$path"
	chmod +x "$path"
}

make_hanging_font_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' "trap '' TERM" 'while :; do :; done' >"$path"
	chmod +x "$path"
}

make_accessibility_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "accessibility-settings-protocol\t1\t0\nstate\tdefaults\tFixture defaults\nsetting\tcontrast\tstandard\nsetting\tmotion\tfull\nmutation\tavailable\tFixture mutations\nfuture-accessibility-record\tappend-only-fixture\ncomplete\tstatus\n"' >"$path"
	chmod +x "$path"
}

make_custom_accessibility_stub() {
	path=$1
	payload=$2
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' "printf '%s\\n' '$payload'" >"$path"
	chmod +x "$path"
}

make_hanging_accessibility_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' "trap '' TERM" 'while :; do :; done' >"$path"
	chmod +x "$path"
}

make_input_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "input-protocol\t1\ndevice\taccessx\tsession\taccessibility\tKeyboard accessibility\nsetting\taccessx\taccessx-shortcuts\tAccessibility shortcuts\tboolean\t0\t0\t0\t1\nsetting\taccessx\tsticky-keys\tSticky keys\tboolean\t0\t0\t0\t1\nsetting\taccessx\tslow-keys\tSlow keys\tboolean\t0\t0\t0\t1\nsetting\taccessx\tbounce-keys\tBounce keys\tboolean\t0\t0\t0\t1\nsetting\taccessx\tmouse-keys\tMouse keys\tboolean\t0\t0\t0\t1\nfuture-input-record\tappend-only-fixture\n"' >"$path"
	chmod +x "$path"
}

make_incomplete_accessibility_input_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' \
		'printf "input-protocol\t1\ndevice\taccessx\tsession\taccessibility\tKeyboard accessibility\nsetting\taccessx\tsticky-keys\tSticky keys\tboolean\t0\t0\t0\t1\n"' >"$path"
	chmod +x "$path"
}

make_malformed_input_stub() {
	path=$1
	mkdir -p "${path%/*}"
	printf '%s\n' '#!/bin/sh' 'printf "input-protocol\t2\n"' >"$path"
	chmod +x "$path"
}

base_bin=$work/base-bin
arch_bin=$work/arch-bin
make_tools "$base_bin" dirname awk tr stat find grep timeout readlink
cp -a "$base_bin" "$arch_bin"

grep -Fq "*' (deleted)') process_executable=\${process_executable%' (deleted)'} ;;" \
	"$provider"
# The notification-owner check must not end the provider without HOME: it uses
# the lenient XDG form (Sync Sprint 12 S12-14).
grep -Fq "lyona_xdg_dirs lenient" "$provider"

for command_name in xrandr nmcli bluetoothctl pactl xset gsettings light-locker \
	xdg-settings xdg-mime xinput dwm-xkbset; do
	make_stub "$arch_bin/$command_name"
done
make_notification_bus_stub "$arch_bin/busctl"
make_stub "$arch_bin/dwm-xdg-autostart"
make_appearance_stub "$arch_bin/dwm-settings-appearance"
make_font_stub "$arch_bin/dwm-settings-font"
make_accessibility_stub "$arch_bin/dwm-accessibility-settings"
make_input_stub "$arch_bin/dwm-settings-input"
make_stub "$arch_bin/dwm-settings-theme"
make_stub "$arch_bin/inotifywait"
make_failing_stub "$arch_bin/pkexec"
make_failing_stub "$arch_bin/sudo"

mkdir -p "$work/arch-config/lyona"
cp "$repo/config/themes.toml" "$work/arch-config/lyona/themes.toml"

printf 'ID=arch\nPRETTY_NAME="Arch\tLinux"\n' \
	>"$work/arch-os-release"

arch_output=$(PATH="$arch_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
notification_monitor_bin=$work/notification-monitor-bin
cp -a "$arch_bin" "$notification_monitor_bin"
make_notification_monitor_stub "$notification_monitor_bin/busctl"
PATH="$notification_monitor_bin" DWM_SETTINGS_MONITOR_LOG="$work/notification-monitor.log" \
	"$provider" watch-notifications >"$work/notification-monitor.out"
grep -Fqx 'signal' "$work/notification-monitor.out"
grep -Fqx -- \
	"--user --no-pager monitor --match=type='signal',sender='org.freedesktop.DBus',path='/org/freedesktop/DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.Notifications'" \
	"$work/notification-monitor.log"
printf '%s\n' "$arch_output" | grep -Fqx 'settings-protocol	1'
printf '%s\n' "$arch_output" | grep -Fqx 'platform	arch	arch	Arch Linux'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	displays	randr	Display discovery	available	read-only	xrandr	RandR display state is available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	displays	display-changes	Display changes	available	user-session	dwm-settings-display	Validated layout previews, rollback, and user profiles are available'
if ! printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	displays	display-persistence	Persistent display profiles	available	privileged	dwm-settings-display-root	Managed Xorg install and rollback are available through polkit' &&
	! printf '%s\n' "$arch_output" | grep -Fqx \
		'capability	displays	display-persistence	Persistent display profiles	restricted	privileged	dwm-settings-display-root	Live previews remain available; install the trusted root helper for persistence'; then
	printf '%s\n' 'unexpected display-persistence capability state' >&2
	exit 1
fi
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	input	input-devices	Input devices	available	user-session	dwm-settings-input	Stable device discovery, preview, reset, and persistence are available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	network	networkmanager	NetworkManager	available	delegated	nmcli	NetworkManager state is available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	audio	pipewire-audio	Audio	available	user-session	pactl	PipeWire Pulse-compatible session controls are available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	defaults	xdg-autostart	Startup applications	available	user-session	xdg-autostart	Per-user XDG autostart overrides and live updates are available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	themes	Themes	available	user-session	dwm-settings-theme	Theme inventory, bounded preview, apply, reset, and recovery are available'
available_theme_record='capability	appearance	themes	Themes	available	user-session	dwm-settings-theme	Theme inventory, bounded preview, apply, reset, and recovery are available'

printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	accessibility-text-scale	Text scaling	available	user-session	dwm-settings-font	Fixture text scale'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	accessibility-contrast	High contrast	available	user-session	dwm-accessibility-settings	Persistent managed-shell high-contrast policy is available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	accessibility-reduced-motion	Reduced motion	available	user-session	dwm-accessibility-settings	Persistent managed-shell reduced-motion policy is available'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	accessibility-notifications	Notification policy	partial	read-only	dbus	A notification owner is active, but it is not the managed policy provider'
printf '%s\n' "$arch_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	available	user-session	dwm-settings-input	Persistent XKB accessibility controls are available'
[ "$(printf '%s\n' "$arch_output" |
	grep -c '^capability	appearance	accessibility-')" -eq 5 ]

slow_input_bin=$work/slow-input-bin
cp -a "$arch_bin" "$slow_input_bin"
make_input_stub "$slow_input_bin/dwm-settings-input"
sed -i '2i /usr/bin/sleep 3' "$slow_input_bin/dwm-settings-input"
slow_input_output=$(PATH="$slow_input_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$slow_input_output" | grep -Fqx \
	'capability	input	input-devices	Input devices	available	user-session	dwm-settings-input	Stable device discovery, preview, reset, and persistence are available'
printf '%s\n' "$slow_input_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	available	user-session	dwm-settings-input	Persistent XKB accessibility controls are available'

# ── text scale: malformed, missing, hanging, and unavailable font provider ──

incomplete_font_bin=$work/incomplete-font-bin
cp -a "$arch_bin" "$incomplete_font_bin"
make_custom_font_stub "$incomplete_font_bin/dwm-settings-font" \
	"$(printf 'appearance-font-action-protocol\t1\t0\nselection\tavailable\tSans\t1.25\tIncomplete status shape')"
incomplete_font_output=$(PATH="$incomplete_font_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$incomplete_font_output" | grep -Fqx \
	'capability	appearance	accessibility-text-scale	Text scaling	unavailable	user-session	dwm-settings-font	The font provider returned an unsupported response'

for malformed_text_scale_case in empty-detail malformed-state duplicate-provider duplicate-selection malformed-header; do
	malformed_text_scale_bin=$work/malformed-text-scale-$malformed_text_scale_case-bin
	cp -a "$arch_bin" "$malformed_text_scale_bin"
	case $malformed_text_scale_case in
	empty-detail)
		malformed_text_scale_payload=$(printf \
			'appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tavailable\tSans\t1.25\t')
		;;
	malformed-state)
		malformed_text_scale_payload=$(printf \
			'appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tbogus\tSans\t1.25\tMalformed state')
		;;
	duplicate-provider)
		malformed_text_scale_payload=$(printf \
			'appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFirst\nprovider\tfont\tavailable\tuser-session\tSecond\nselection\tavailable\tSans\t1.25\tDuplicate provider')
		;;
	duplicate-selection)
		malformed_text_scale_payload=$(printf \
			'appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tavailable\tSans\t1.25\tFirst\nselection\tavailable\tSans\t1.25\tSecond')
		;;
	malformed-header)
		malformed_text_scale_payload=$(printf \
			'not-a-font-action-protocol\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tavailable\tSans\t1.25\tMalformed header')
		;;
	esac
	make_custom_font_stub "$malformed_text_scale_bin/dwm-settings-font" "$malformed_text_scale_payload"
	malformed_text_scale_output=$(PATH="$malformed_text_scale_bin" XDG_CONFIG_HOME="$work/arch-config" \
		DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
	printf '%s\n' "$malformed_text_scale_output" | grep -Fqx \
		'capability	appearance	accessibility-text-scale	Text scaling	unavailable	user-session	dwm-settings-font	The font provider returned an unsupported response'
done

unavailable_text_scale_bin=$work/unavailable-text-scale-bin
cp -a "$arch_bin" "$unavailable_text_scale_bin"
make_custom_font_stub "$unavailable_text_scale_bin/dwm-settings-font" \
	"$(printf 'appearance-font-action-protocol\t1\t0\nprovider\tfont\tavailable\tuser-session\tFixture provider\nselection\tunavailable\tSans\t1.25\tConfigured font family is not installed: Sans')"
unavailable_text_scale_output=$(PATH="$unavailable_text_scale_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$unavailable_text_scale_output" | grep -Fqx \
	'capability	appearance	accessibility-text-scale	Text scaling	unavailable	user-session	dwm-settings-font	Configured font family is not installed: Sans'

hanging_font_bin=$work/hanging-font-bin
cp -a "$arch_bin" "$hanging_font_bin"
make_hanging_font_stub "$hanging_font_bin/dwm-settings-font"
hanging_font_output=$(PATH="$hanging_font_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	timeout --signal=KILL 10 "$provider" discover)
printf '%s\n' "$hanging_font_output" | grep -Fqx \
	'capability	appearance	accessibility-text-scale	Text scaling	unavailable	user-session	dwm-settings-font	The font provider is not responding'

missing_font_bin=$work/missing-font-bin
cp -a "$arch_bin" "$missing_font_bin"
rm -f "$missing_font_bin/dwm-settings-font"
missing_font_provider_dir=$work/missing-font-provider
mkdir "$missing_font_provider_dir"
stage_helpers checkout "$missing_font_provider_dir" dwm-settings-provider
missing_font_output=$(PATH="$missing_font_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	"$missing_font_provider_dir/dwm-settings-provider" discover)
printf '%s\n' "$missing_font_output" | grep -Fqx \
	'capability	appearance	accessibility-text-scale	Text scaling	unavailable	user-session	dwm-settings-font	Install the managed font provider'

# ── contrast/motion: malformed, unsafe, hanging, and missing accessibility provider ──

for invalid_accessibility_case in malformed duplicate-setting missing-complete; do
	invalid_accessibility_bin=$work/invalid-accessibility-$invalid_accessibility_case-bin
	cp -a "$arch_bin" "$invalid_accessibility_bin"
	case $invalid_accessibility_case in
	malformed)
		invalid_accessibility_payload='not-an-accessibility-status'
		;;
	duplicate-setting)
		invalid_accessibility_payload=$(printf \
			'accessibility-settings-protocol\t1\t0\nstate\tdefaults\tFixture defaults\nsetting\tcontrast\tstandard\nsetting\tcontrast\thigh\nsetting\tmotion\tfull\nmutation\tavailable\tFixture mutations\ncomplete\tstatus')
		;;
	missing-complete)
		invalid_accessibility_payload=$(printf \
			'accessibility-settings-protocol\t1\t0\nstate\tdefaults\tFixture defaults\nsetting\tcontrast\tstandard\nsetting\tmotion\tfull\nmutation\tavailable\tFixture mutations')
		;;
	esac
	make_custom_accessibility_stub \
		"$invalid_accessibility_bin/dwm-accessibility-settings" \
		"$invalid_accessibility_payload"
	invalid_accessibility_output=$(PATH="$invalid_accessibility_bin" \
		XDG_CONFIG_HOME="$work/arch-config" \
		DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
	printf '%s\n' "$invalid_accessibility_output" | grep -Fqx \
		'capability	appearance	accessibility-contrast	High contrast	unavailable	user-session	dwm-accessibility-settings	The accessibility settings provider returned an unsupported response'
	printf '%s\n' "$invalid_accessibility_output" | grep -Fqx \
		'capability	appearance	accessibility-reduced-motion	Reduced motion	unavailable	user-session	dwm-accessibility-settings	The accessibility settings provider returned an unsupported response'
done

unsafe_accessibility_bin=$work/unsafe-accessibility-bin
cp -a "$arch_bin" "$unsafe_accessibility_bin"
unsafe_accessibility_payload=$(printf \
	'accessibility-settings-protocol\t1\t0\nstate\tunavailable\tUnsafe fixture state\nsetting\tcontrast\tstandard\nsetting\tmotion\tfull\nmutation\tunavailable\tFixture mutations disabled\ncomplete\tstatus')
make_custom_accessibility_stub \
	"$unsafe_accessibility_bin/dwm-accessibility-settings" \
	"$unsafe_accessibility_payload"
unsafe_accessibility_output=$(PATH="$unsafe_accessibility_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$unsafe_accessibility_output" | grep -Fqx \
	'capability	appearance	accessibility-contrast	High contrast	unavailable	user-session	dwm-accessibility-settings	Persistent accessibility state cannot be safely updated'
printf '%s\n' "$unsafe_accessibility_output" | grep -Fqx \
	'capability	appearance	accessibility-reduced-motion	Reduced motion	unavailable	user-session	dwm-accessibility-settings	Persistent accessibility state cannot be safely updated'

hanging_accessibility_bin=$work/hanging-accessibility-bin
cp -a "$arch_bin" "$hanging_accessibility_bin"
make_hanging_accessibility_stub \
	"$hanging_accessibility_bin/dwm-accessibility-settings"
hanging_accessibility_output=$(PATH="$hanging_accessibility_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	timeout --signal=KILL 10 "$provider" discover)
printf '%s\n' "$hanging_accessibility_output" | grep -Fqx \
	'capability	appearance	accessibility-contrast	High contrast	unavailable	user-session	dwm-accessibility-settings	The accessibility settings provider returned an unsupported response'

missing_accessibility_bin=$work/missing-accessibility-bin
cp -a "$arch_bin" "$missing_accessibility_bin"
rm -f "$missing_accessibility_bin/dwm-accessibility-settings"
missing_accessibility_provider_dir=$work/missing-accessibility-provider
mkdir "$missing_accessibility_provider_dir"
stage_helpers checkout "$missing_accessibility_provider_dir" dwm-settings-provider
missing_accessibility_output=$(PATH="$missing_accessibility_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	"$missing_accessibility_provider_dir/dwm-settings-provider" discover)
printf '%s\n' "$missing_accessibility_output" | grep -Fqx \
	'capability	appearance	accessibility-contrast	High contrast	unavailable	user-session	dwm-accessibility-settings	Install the managed accessibility settings provider'
printf '%s\n' "$missing_accessibility_output" | grep -Fqx \
	'capability	appearance	accessibility-reduced-motion	Reduced motion	unavailable	user-session	dwm-accessibility-settings	Install the managed accessibility settings provider'

# ── keyboard/pointer accessibility follows input-devices discovery ──

missing_accessibility_input_bin=$work/missing-accessibility-input-bin
cp -a "$arch_bin" "$missing_accessibility_input_bin"
rm -f "$missing_accessibility_input_bin/xinput"
missing_accessibility_input_output=$(PATH="$missing_accessibility_input_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$missing_accessibility_input_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	read-only	x11	Install xinput and the managed input Settings provider'
printf '%s\n' "$missing_accessibility_input_output" | grep -Fqx \
	'capability	input	input-devices	Input devices	unavailable	user-session	dwm-settings-input	Install xinput and the managed input Settings provider'

# The provider also looks beside itself for helpers, so run a copy that has no
# dwm-xkbset sibling to see the genuinely missing case.
missing_xkbset_bin=$work/missing-xkbset-bin
cp -a "$arch_bin" "$missing_xkbset_bin"
rm -f "$missing_xkbset_bin/dwm-xkbset"
missing_xkbset_scripts=$work/missing-xkbset-scripts
mkdir -p "$missing_xkbset_scripts"
stage_helpers checkout "$missing_xkbset_scripts" dwm-settings-provider
missing_xkbset_output=$(PATH="$missing_xkbset_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$missing_xkbset_scripts/dwm-settings-provider" discover)
printf '%s\n' "$missing_xkbset_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	user-session	x11	dwm-xkbset is not installed; reinstall Lyona to manage XKB accessibility controls'

unready_xkbset_bin=$work/unready-xkbset-bin
cp -a "$arch_bin" "$unready_xkbset_bin"
make_failing_stub "$unready_xkbset_bin/dwm-xkbset"
unready_xkbset_output=$(PATH="$unready_xkbset_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$unready_xkbset_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	user-session	x11	dwm-xkbset is installed, but no complete responsive XKB state is available'

incomplete_xkb_input_bin=$work/incomplete-xkb-input-bin
cp -a "$arch_bin" "$incomplete_xkb_input_bin"
make_incomplete_accessibility_input_stub "$incomplete_xkb_input_bin/dwm-settings-input"
incomplete_xkb_input_output=$(PATH="$incomplete_xkb_input_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$incomplete_xkb_input_output" | grep -Fqx \
	'capability	input	input-devices	Input devices	available	user-session	dwm-settings-input	Stable device discovery, preview, reset, and persistence are available'
printf '%s\n' "$incomplete_xkb_input_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	user-session	x11	dwm-xkbset is installed, but no complete responsive XKB state is available'

unready_accessibility_input_bin=$work/unready-accessibility-input-bin
cp -a "$arch_bin" "$unready_accessibility_input_bin"
make_failing_stub "$unready_accessibility_input_bin/dwm-settings-input"
unready_accessibility_input_output=$(PATH="$unready_accessibility_input_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$unready_accessibility_input_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	read-only	x11	Input tools are installed, but no responsive XInput session is available'
printf '%s\n' "$unready_accessibility_input_output" | grep -Fqx \
	'capability	input	input-devices	Input devices	unavailable	user-session	dwm-settings-input	Input tools are installed, but no responsive XInput session is available'

malformed_accessibility_input_bin=$work/malformed-accessibility-input-bin
cp -a "$arch_bin" "$malformed_accessibility_input_bin"
make_malformed_input_stub "$malformed_accessibility_input_bin/dwm-settings-input"
malformed_accessibility_input_output=$(PATH="$malformed_accessibility_input_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$malformed_accessibility_input_output" | grep -Fqx \
	'capability	appearance	accessibility-input	Keyboard and pointer access	unavailable	read-only	x11	Input tools are installed, but no responsive XInput session is available'

# ── notifications: no D-Bus owner observable ──

no_notification_owner_bin=$work/no-notification-owner-bin
cp -a "$arch_bin" "$no_notification_owner_bin"
make_failing_stub "$no_notification_owner_bin/busctl"
no_notification_owner_output=$(PATH="$no_notification_owner_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$no_notification_owner_output" | grep -Fqx \
	'capability	appearance	accessibility-notifications	Notification policy	unavailable	read-only	dbus	No notification D-Bus owner is observable in this session'

mismatched_notification_owner_bin=$work/mismatched-notification-owner-bin
cp -a "$arch_bin" "$mismatched_notification_owner_bin"
make_live_notification_bus_stub "$mismatched_notification_owner_bin/busctl"
mismatched_notification_owner_output=$(PATH="$mismatched_notification_owner_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$mismatched_notification_owner_output" | grep -Fqx \
	'capability	appearance	accessibility-notifications	Notification policy	partial	read-only	dbus	A notification owner is active, but it is not the managed policy provider'

unsafe_theme_bin=$work/unsafe-theme-bin
cp -a "$arch_bin" "$unsafe_theme_bin"
make_failing_stub "$unsafe_theme_bin/dwm-settings-theme"
unsafe_theme_output=$(PATH="$unsafe_theme_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$unsafe_theme_output" | grep -Fqx \
	'capability	appearance	themes	Themes	partial	read-only	dwm-settings-appearance	Theme inventory is available; the theme source is not safely mutable'
if printf '%s\n' "$unsafe_theme_output" | grep -Fqx "$available_theme_record"; then
	printf 'unsafe theme source was also advertised as mutable\n' >&2
	exit 1
fi

repo_source_home=$work/repo-source-home
repo_source_config=$work/repo-source-config
mkdir -p "$repo_source_home" "$repo_source_config/lyona"
cp "$repo/config/themes.toml" "$repo_source_config/lyona/themes.toml"
repo_source_output=$(PATH="$repo/scripts:/usr/bin" HOME="$repo_source_home" \
	XDG_CONFIG_HOME="$repo_source_config" XDG_DATA_HOME="$work/missing-repo-source-data" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$repo_source_output" | grep -Fqx \
	"$available_theme_record"

read_only_appearance_bin=$work/read-only-appearance-bin
cp -a "$arch_bin" "$read_only_appearance_bin"
rm -f "$read_only_appearance_bin/dwm-settings-theme"
read_only_provider_dir=$work/read-only-provider
mkdir "$read_only_provider_dir"
stage_helpers checkout "$read_only_provider_dir" dwm-settings-provider
read_only_appearance_output=$(PATH="$read_only_appearance_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	"$read_only_provider_dir/dwm-settings-provider" discover)
printf '%s\n' "$read_only_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	partial	read-only	dwm-settings-appearance	Theme inventory is available; install the managed mutation helper for changes'
if printf '%s\n' "$read_only_appearance_output" | grep -Fqx "$available_theme_record"; then
	printf 'read-only appearance provider was also advertised as mutable\n' >&2
	exit 1
fi
printf '%s\n' "$arch_output" | grep -Eq \
	'^capability	system	authorization	Administrative authorization	(available|restricted)	privileged	polkit	'

runtime_down_bin=$work/runtime-down-bin
cp -a "$arch_bin" "$runtime_down_bin"
for command_name in xrandr nmcli bluetoothctl pactl xset; do
	make_failing_stub "$runtime_down_bin/$command_name"
done
make_failing_stub "$runtime_down_bin/dwm-settings-appearance"
runtime_down_output=$(PATH="$runtime_down_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$runtime_down_output" | grep -Fqx \
	'capability	displays	randr	Display discovery	unavailable	read-only	xrandr	RandR tools are installed, but no responsive X11 display is available'
printf '%s\n' "$runtime_down_output" | grep -Fqx \
	'capability	network	networkmanager	NetworkManager	unavailable	delegated	nmcli	NetworkManager is installed, but its service is not responding'
printf '%s\n' "$runtime_down_output" | grep -Fqx \
	'capability	bluetooth	bluez	Bluetooth	unavailable	delegated	bluetoothctl	BlueZ tools are installed, but no daemon or adapter is responding'
printf '%s\n' "$runtime_down_output" | grep -Fqx \
	'capability	audio	pipewire-audio	Audio	unavailable	user-session	pipewire	Audio tools are installed, but no PipeWire or Pulse session is responding'
printf '%s\n' "$runtime_down_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Restore a valid themes.toml configuration or inspect the appearance snapshot errors'

# No bluetoothd on the system bus (ARM1-06): Bluetooth is unavailable at once,
# without waiting out `bluetoothctl show`'s timeout.
no_bluez_bin=$work/no-bluez-bin
cp -a "$arch_bin" "$no_bluez_bin"
printf '%s\n' '#!/bin/sh' \
	'case "$*" in *"NameHasOwner s org.bluez"*) printf '\''{"type":"b","data":[false]}\n'\'' ;;' \
	'*) printf '\''{"type":"u","data":[4242]}\n'\'' ;; esac' >"$no_bluez_bin/busctl"
# shellcheck disable=SC2016 # expanded by the stub
printf '%s\n' '#!/bin/sh' ': >"${DWM_SETTINGS_BLUETOOTHCTL_RAN:?}"' >"$no_bluez_bin/bluetoothctl"
chmod +x "$no_bluez_bin/busctl" "$no_bluez_bin/bluetoothctl"
no_bluez_output=$(PATH="$no_bluez_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_BLUETOOTHCTL_RAN="$work/bluetoothctl-ran" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$no_bluez_output" | grep -Fqx \
	'capability	bluetooth	bluez	Bluetooth	unavailable	delegated	bluetoothctl	BlueZ tools are installed, but no daemon or adapter is responding'
if [ -e "$work/bluetoothctl-ran" ]; then
	printf 'bluetoothctl was probed although no daemon owns org.bluez\n' >&2
	exit 1
fi

malformed_appearance_bin=$work/malformed-appearance-bin
cp -a "$arch_bin" "$malformed_appearance_bin"
make_malformed_appearance_stub "$malformed_appearance_bin/dwm-settings-appearance"
malformed_appearance_output=$(PATH="$malformed_appearance_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$malformed_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Restore a valid themes.toml configuration or inspect the appearance snapshot errors'

preamble_appearance_bin=$work/preamble-appearance-bin
cp -a "$arch_bin" "$preamble_appearance_bin"
make_preamble_appearance_stub "$preamble_appearance_bin/dwm-settings-appearance"
preamble_appearance_output=$(PATH="$preamble_appearance_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$preamble_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Restore a valid themes.toml configuration or inspect the appearance snapshot errors'

header_only_appearance_bin=$work/header-only-appearance-bin
cp -a "$arch_bin" "$header_only_appearance_bin"
make_header_only_appearance_stub "$header_only_appearance_bin/dwm-settings-appearance"
header_only_appearance_output=$(PATH="$header_only_appearance_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$header_only_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Restore a valid themes.toml configuration or inspect the appearance snapshot errors'

empty_active_appearance_bin=$work/empty-active-appearance-bin
cp -a "$arch_bin" "$empty_active_appearance_bin"
make_empty_active_appearance_stub "$empty_active_appearance_bin/dwm-settings-appearance"
empty_active_appearance_output=$(PATH="$empty_active_appearance_bin" \
	XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover)
printf '%s\n' "$empty_active_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Restore a valid themes.toml configuration or inspect the appearance snapshot errors'

missing_appearance_bin=$work/missing-appearance-bin
cp -a "$arch_bin" "$missing_appearance_bin"
rm -f "$missing_appearance_bin/dwm-settings-appearance"
isolated_provider_dir=$work/isolated-provider
mkdir "$isolated_provider_dir"
stage_helpers checkout "$isolated_provider_dir" dwm-settings-provider
missing_appearance_output=$(PATH="$missing_appearance_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" \
	"$isolated_provider_dir/dwm-settings-provider" discover)
printf '%s\n' "$missing_appearance_output" | grep -Fqx \
	'capability	appearance	themes	Themes	unavailable	read-only	dwm-settings-appearance	Install the managed appearance provider'

# Settings names the rows it shows, by section or capability, and the provider
# neither reports nor probes for any other (#629).
probe_log=$work/shown-probes.log
shown_bin=$work/shown-bin
cp -a "$arch_bin" "$shown_bin"
for probed_tool in xrandr nmcli bluetoothctl pactl wpctl xset xdg-settings xdg-mime \
	dwm-settings-appearance dwm-settings-theme dwm-settings-toolkit dwm-settings-input; do
	rm -f "$shown_bin/$probed_tool"
	# shellcheck disable=SC2016 # the stub's own expansions
	printf '%s\n' '#!/bin/sh' 'printf "%s\n" "${0##*/}" >>"$DWM_TEST_PROBE_LOG"' 'exit 1' \
		>"$shown_bin/$probed_tool"
	chmod +x "$shown_bin/$probed_tool"
done
: >"$probe_log"
shown_output=$(PATH="$shown_bin" XDG_CONFIG_HOME="$work/arch-config" DWM_TEST_PROBE_LOG="$probe_log" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover display-persistence system)
[ "$(printf '%s\n' "$shown_output" | sed -n '1p')" = "$(printf 'settings-protocol\t1')" ] ||
	fail 'a discovery of named rows has no protocol line'
shown_rows=$(printf '%s\n' "$shown_output" | awk -F '\t' '$1 == "capability" { print $3 }' | tr '\n' ' ')
[ "$shown_rows" = 'display-persistence health authorization package-updates administration updates ' ] ||
	fail "a discovery of named rows reported: $shown_rows"
[ ! -s "$probe_log" ] || fail "a discovery of named rows ran: $(tr '\n' ' ' <"$probe_log")"
# Every row by its own name: only that row, and no other row's probe.
for shown_name in $(printf '%s\n' "$arch_output" | awk -F '\t' '$1 == "capability" { print $3 }'); do
	: >"$probe_log"
	shown_rows=$(PATH="$shown_bin" XDG_CONFIG_HOME="$work/arch-config" DWM_TEST_PROBE_LOG="$probe_log" \
		XDG_SESSION_PATH=/org/freedesktop/DisplayManager/Session0 \
		DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" "$provider" discover "$shown_name" |
		awk -F '\t' '$1 == "capability" { print $3 }')
	[ "$shown_rows" = "$shown_name" ] || fail "a discovery of $shown_name reported: $shown_rows"
	case $shown_name in
	randr) allowed_probes=' xrandr ' ;;
	networkmanager) allowed_probes=' nmcli ' ;;
	bluez) allowed_probes=' bluetoothctl ' ;;
	pipewire-audio) allowed_probes=' pactl wpctl ' ;;
	dpms | auto-lock) allowed_probes=' xset ' ;;
	xdg-defaults) allowed_probes=' xdg-settings xdg-mime ' ;;
	themes) allowed_probes=' dwm-settings-appearance dwm-settings-theme ' ;;
	toolkit) allowed_probes=' dwm-settings-toolkit ' ;;
	input-devices | accessibility-input) allowed_probes=' dwm-settings-input ' ;;
	authorization) allowed_probes=' sudo ' ;;
	*) allowed_probes= ;;
	esac
	while read -r ran_probe; do
		case $allowed_probes in
		*" $ran_probe "*) ;;
		*) fail "a discovery of $shown_name ran $ran_probe" ;;
		esac
	done <"$probe_log"
done
if PATH="$shown_bin" "$provider" discover 'not a name' >/dev/null 2>&1; then
	fail 'discovery accepted a name that is not one'
fi

# Settings stops discovery with a TERM to the provider alone (#432). Nothing it
# started may outlive it: not the probe it is waiting on, its timeout, or the
# command-substitution subshell around them, which keeps the provider's own
# command line.
slow_appearance_bin=$work/slow-appearance-bin
cp -a "$arch_bin" "$slow_appearance_bin"
make_tools "$slow_appearance_bin" setsid pkill sleep
# shellcheck disable=SC2016 # the stub's own expansions
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$$" >"$DWM_TEST_PROBE_PID"' 'exec sleep 30' \
	>"$slow_appearance_bin/dwm-settings-appearance"
chmod +x "$slow_appearance_bin/dwm-settings-appearance"
slow_provider_dir=$work/slow-provider
mkdir "$slow_provider_dir"
stage_helpers checkout "$slow_provider_dir" dwm-settings-provider
PATH="$slow_appearance_bin" XDG_CONFIG_HOME="$work/arch-config" \
	DWM_SETTINGS_OS_RELEASE="$work/arch-os-release" DWM_TEST_PROBE_PID="$work/slow-probe.pid" \
	"$slow_provider_dir/dwm-settings-provider" discover >/dev/null 2>&1 &
slow_provider_pid=$!
attempt=0
while [ ! -s "$work/slow-probe.pid" ] && [ "$attempt" -lt 200 ]; do
	attempt=$((attempt + 1))
	sleep 0.05
done
[ -s "$work/slow-probe.pid" ] || fail 'the slow appearance probe never started'
slow_probe_pid=$(cat "$work/slow-probe.pid")
kill -TERM "$slow_provider_pid"
wait "$slow_provider_pid" 2>/dev/null || true
attempt=0
while [ "$attempt" -lt 20 ]; do
	slow_left=
	for slow_pid in $(pgrep -f slow- 2>/dev/null || true); do
		grep -qF "$work/slow-" "/proc/$slow_pid/cmdline" 2>/dev/null &&
			slow_left="$slow_left $slow_pid"
	done
	kill -0 "$slow_probe_pid" 2>/dev/null || [ -n "$slow_left" ] || break
	attempt=$((attempt + 1))
	sleep 0.05
done
if kill -0 "$slow_probe_pid" 2>/dev/null || [ -n "$slow_left" ]; then
	printf 'Discovery outlived the provider it was stopped through:\n' >&2
	ps -o pid=,ppid=,stat=,etimes=,args= -p "$slow_probe_pid" >&2 2>/dev/null || true
	# shellcheck disable=SC2086 # a list of process IDs
	[ -z "$slow_left" ] || ps -o pid=,ppid=,stat=,etimes=,args= -p ${slow_left# } >&2 2>/dev/null || true
	# shellcheck disable=SC2086
	kill -KILL "$slow_probe_pid" $slow_left 2>/dev/null || true
	fail 'a TERM to the provider left its discovery running'
fi

if "$provider" unknown 2>"$work/provider.err"; then
	exit 1
fi
grep -Fq 'usage:' "$work/provider.err"

mkdir -p "$work/home/.config/quickshell" "$work/home/.local/share/lyona/config/quickshell" "$work/launcher-bin"
: >"$work/home/.config/quickshell/shell.qml"
cat >"$work/launcher-bin/quickshell" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >"$DWM_SETTINGS_LAUNCH_LOG"
EOF
chmod +x "$work/launcher-bin/quickshell"

PATH="$work/launcher-bin:$PATH" HOME="$work/home" \
	XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/home/.local/share" \
	DWM_SETTINGS_LAUNCH_LOG="$work/launch.log" "$launcher" status
grep -Fqx 'ipc' "$work/launch.log"
grep -Fqx -- '--path' "$work/launch.log"
grep -Fqx "$work/home/.config/quickshell/shell.qml" "$work/launch.log"
grep -Fqx 'settings' "$work/launch.log"
grep -Fqx 'status' "$work/launch.log"

if PATH="$work/launcher-bin:$PATH" HOME="$work/home" \
	XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/home/.local/share" \
	DWM_SETTINGS_LAUNCH_LOG="$work/launch.log" "$launcher" invalid 2>"$work/launcher.err"; then
	exit 1
fi
grep -Fq 'usage:' "$work/launcher.err"

rm -f "$work/home/.config/quickshell/shell.qml"
if PATH="$work/launcher-bin:$PATH" HOME="$work/home" \
	XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/home/.local/share" \
	DWM_SETTINGS_LAUNCH_LOG="$work/launch.log" "$launcher" status 2>"$work/missing-config.err"; then
	exit 1
fi
grep -Fq 'managed Quickshell configuration not found' "$work/missing-config.err"

grep -Fq 'target: "settings"' "$repo/config/quickshell/shell.qml"
grep -Fq 'providerProcess.running = false' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsProviderCommand("discover", root.shownCapabilities)' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsDisplayCommand("discover")' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsInputCommand("discover")' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsDisplayCommand("watch", root.watchOwnerArguments())' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsInputCommand("watch", root.watchOwnerArguments())' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'Commands.settingsProviderCommand("watch-notifications", [])' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'onLine: notificationOwnerSettleTimer.restart()' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.setWatch(notificationOwnerWatch, id === "appearance" && root.visible);' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
if ! grep -Fq 'if (id === "appearance") root.refreshCapabilities();' \
	"$repo/config/quickshell/settings/SettingsModel.qml"; then
	printf 'Activating the appearance section must refresh capabilities, so the notification-owner capability updates promptly\n' >&2
	exit 1
fi
grep -Fq 'path: "/proc/" + Quickshell.processId.toString() + "/stat"' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.runInput("preview-status", [])' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.runDisplay("preview-status", [])' "$repo/config/quickshell/settings/SettingsModel.qml"
# #372: Settings follows its screen's size (Quickshell applies the implicit size
# only when the window is first shown), a Keep, Revert or Discard clicked while
# a display action runs is queued, not dropped, and a preview left unresolved
# while Settings is closed is said once.
settings_window=$repo/config/quickshell/settings/SettingsWindow.qml
grep -Fq 'minimumSize: Qt.size(implicitWidth, implicitHeight)' "$settings_window"
grep -Fq 'maximumSize: Qt.size(implicitWidth, implicitHeight)' "$settings_window"
grep -Fq 'root.queuedDisplayAction = { "action": action, "args": args || [] };' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (root.previewKind === "display" && queued.args[0] === root.previewToken)' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (!root.visible) root.notifyUnresolvedDisplayPreview();' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (root.previewKind === "display" && root.previewRollbackFailed && !root.previewRestorable) {' \
	"$repo/config/quickshell/settings/SettingsModel.qml"

# #373: docs/src/install.md lists exactly the actions each Settings helper's
# usage() names, so the two copies cannot drift apart again.
for helper in dwm-settings-display dwm-settings-input; do
	usage_actions=$(sed -n '/^usage() {$/,/^EOF$/p' "$repo/scripts/$helper" |
		sed -n "s/^.*$helper \([a-z|-]*\).*$/\1/p" | tr '|' '\n' | LC_ALL=C sort -u)
	doc_actions=$(sed -n "s/^$helper \([a-z-]*\).*$/\1/p" "$repo/docs/src/install.md" | LC_ALL=C sort -u)
	[ -n "$usage_actions" ] || fail "no actions found in $helper's usage()"
	if [ "$usage_actions" != "$doc_actions" ]; then
		printf 'docs/src/install.md lists different %s actions than its usage():\n' "$helper" >&2
		printf '%s\n' "$usage_actions" >"$work/usage-actions"
		printf '%s\n' "$doc_actions" >"$work/doc-actions"
		diff "$work/usage-actions" "$work/doc-actions" >&2 || :
		exit 1
	fi
done

# #371: an input preview dropped as stale finishes the input prompt too.
grep -Fq 'fields[1] === "expired" || fields[1] === "stale") {' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq '"An interrupted input preview was discarded; the current settings stay."' \
	"$repo/config/quickshell/settings/SettingsModel.qml"

# #369: a stale or discarded preview finishes the prompt; a failed rollback
# keeps its reason apart from displayMessage, offers Discard, and offers no
# Revert when dwm-display-setup refused the captured layout (the panel and the
# helper share that phrase).
settings_model=$repo/config/quickshell/settings/SettingsModel.qml
display_pane=$repo/config/quickshell/settings/DisplaySettingsPane.qml
grep -Fq '|| fields[1] === "stale" || fields[1] === "discarded";' "$settings_model"
grep -Fq 'root.runDisplay("discard", [root.previewToken]);' "$settings_model"
grep -Fq 'root.previewFailureMessage = fields.slice(2).join(" ");' "$settings_model"
grep -Fq 'startsWith("The previous layout cannot be restored")' "$settings_model"
grep -Fq '"The previous layout cannot be restored: ' "$repo/scripts/dwm-settings-display"
grep -Fq 'if (!valid || !root.displayOutcomeSticky)' "$settings_model"
grep -Fq 'onActivated: root.settingsModel.discardPreview()' "$display_pane"
grep -Fq 'visible: root.settingsModel.previewRollbackFailed || root.settingsModel.previewSeconds === 0' "$display_pane"
grep -Fq 'enabled: !root.settingsModel.previewRollbackFailed || root.settingsModel.previewRestorable' "$display_pane"
if grep -Fq 'displayFinalizeFailed' "$settings_model" "$display_pane"; then
	printf 'the display prompt has a second failure state again\n' >&2
	exit 1
fi
grep -Fq 'if (!root.visible) root.closeRollbackPending = true;' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (!root.previewToken && (displayPreviewStarting || inputPreviewStarting)) {' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.previewKind = "input"; root.previewToken = fields[1]; root.previewOperationLocked = true;' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.previewKind = "display"; root.previewToken = fields[1]; root.previewOperationLocked = true;' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'property var displayUnsupportedProfiles: []' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'readonly property bool displayPersistenceAvailable:' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.settingsModel.displayPersistenceAvailable' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.displayUnsupportedProfiles' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'if (!visible) root.confirmation = "";' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq -- '--no-preview --yes' \
	"$repo/scripts/dwm-settings-display-root"
grep -Fq -- '--tearfree auto --force-full-composition-pipeline auto' \
	"$repo/scripts/dwm-settings-display-root"
grep -Fq 'fields.length >= 10 ? fields[9] : "unsupported"' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'NVIDIA anti-tearing available at next login' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'import QtQuick.Controls as Controls' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'component DisplayComboBox: Controls.ComboBox' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'Accessible.name: accessibleLabel' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'palette.window: Theme.popupBackground' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'highlighted: comboBox.highlightedIndex === index' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'accessibleLabel: "Resolution for " + outputCard.modelData.name' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.displayResolutionChoices(outputCard.index)' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.setDisplayResolution(outputCard.index, model[index])' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.displayRefreshRateChoices(outputCard.index)' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.setDisplayRefreshRate(outputCard.index, model[index])' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'function displayResolutionChoices(index)' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'const scanVariant = /^([ip])/i.exec(match[3]);' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq '(scanVariant ? scanVariant[1].toLowerCase() : "")' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'function displayRefreshRateChoices(index)' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
if grep -Fq 'cycleDisplayMode' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"; then
	printf 'Display resolution must not be presented as a mode-cycling button.\n' >&2
	exit 1
fi
grep -Fq 'label: "Apply changes"' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'enabled: root.settingsModel.displayState === "ready"' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq '&& root.settingsModel.displayHasPendingChanges' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'readonly property bool displayHasPendingChanges:' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'property bool displayRefreshPending: false' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'QueuedRun.startOrQueue(displayDiscoverProcess, root, "displayRefreshPending", false,' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (!running && root.displayRefreshPending && root.visible) {' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'property bool inputRefreshPending: false' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'QueuedRun.startOrQueue(inputDiscoverProcess, root, "inputRefreshPending", false,' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'if (!running && root.inputRefreshPending && root.visible) {' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq '? "Display changes are ready to apply" : outputs.length + " connected outputs";' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'label: root.settingsModel.previewRollbackFailed ? "Keep current" : "Keep changes"' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'onActivated: root.settingsModel.keepPreview()' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.placeDisplay(outputCard.index, outputCard.anchorIndex, modelData.direction)' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
if grep -Eq 'xPositionInput|yPositionInput' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"; then
	printf 'Display placement must not require raw coordinates.\n' >&2
	exit 1
fi
grep -Fq 'function keepPreview() {' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.runDisplay("keep", [root.previewToken]);' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
if grep -Fq 'keepPreview(root.profileName' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"; then
	printf 'Keeping a display preview must not implicitly save a typed layout name.\n' >&2
	exit 1
fi
grep -Fq 'label: "Use at next login"' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'label: "Restore login backup"' "$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'the previous next-login layout will be backed up' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
if grep -Fq 'root.profileName = modelData;' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"; then
	printf 'Trying a saved layout must not populate the save target.\n' >&2
	exit 1
fi
if grep -Fq 'label: "Install persistent"' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"; then
	printf 'Displays still exposes implementation-oriented persistence wording.\n' >&2
	exit 1
fi
grep -Fq 'migrate or remove it before installing a managed display profile' \
	"$repo/scripts/dwm-settings-display-root"
grep -Fq 'watch-apply' "$repo/scripts/autostart.sh"
grep -Fq 'displayWatch.stop();' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'inputWatch.stop();' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'notificationOwnerWatch.stop();' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'onLine: inputSettleTimer.restart()' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.searchQuery = ""' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'activeFocusOnTab: root.enabled' "$repo/config/quickshell/core/ShellButton.qml"
grep -Fq 'event.key === Qt.Key_Return' "$repo/config/quickshell/core/ShellButton.qml"
grep -Fq 'property bool primary: false' "$repo/config/quickshell/core/ShellButton.qml"
grep -Fq ': root.danger ? (root.hovered ? Theme.controlHoverFill : Theme.controlNormalFill)' \
	"$repo/config/quickshell/core/ShellButton.qml"
grep -Fq 'title: "dwm settings"' "$repo/config/quickshell/settings/SettingsWindow.qml"
grep -Fq 'label: "Settings"' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq 'root.settingsModel.openOnScreen(targetScreen)' "$repo/config/quickshell/controlcenter/ControlCenterWindow.qml"
grep -Fq '{ title="dwm settings",             isfloating=1, alwaysontop=1 }' \
	"$repo/config/window-rules.toml"

arch_qml=$(bash -c '. "$1"; dwm_packages arch qml-development' sh \
	"$repo/scripts/dwm-packages.sh")
[ "$arch_qml" = qt6-declarative ]
bash -c '. "$1"; dwm_packages arch runtime-required' sh \
	"$repo/scripts/dwm-packages.sh" | grep -Fx util-linux >/dev/null

if grep -Eq '^[[:space:]]*(sudo|pkexec)([[:space:]]|$)' "$provider"; then
	printf 'Settings discovery must not execute an elevation tool.\n' >&2
	exit 1
fi
grep -Fq "trusted_file \"\$candidate\"" "$provider"
grep -Fq 'provider_available sudo && run_bounded_probe sudo -n -v' "$provider"

if "$repo/scripts/dwm-settings-display-root" rollback 2>"$work/root-helper.err"; then
	printf 'Privileged display helper ran without root authorization.\n' >&2
	exit 1
fi
grep -Fq 'must run through polkit as root' "$work/root-helper.err"

display_helper=$repo/scripts/dwm-settings-display
dpi_bin=$work/dpi-bin
dpi_home=$work/dpi-home
dpi_config=$dpi_home/.config
dpi_db=$work/dpi-xrdb.db
mkdir -p "$dpi_bin" "$dpi_config"

cat >"$dpi_bin/xrandr" <<'EOF'
#!/bin/sh
cat <<'SNAPSHOT'
Screen 0: minimum 320 x 200, current 3840 x 1080, maximum 16384 x 16384
eDP-1 connected 1920x1080+1920+0 (normal left inverted right x axis y axis) 344mm x 194mm
   1920x1080     60.05*+  48.00
HDMI-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 597mm x 336mm
   2560x1440     59.95*+
SNAPSHOT
EOF

cat >"$dpi_bin/xrdb" <<'EOF'
#!/bin/sh
case ${1:-} in
-query) cat "${XRDB_DB:?}" 2>/dev/null || true ;;
-merge) cat >>"${XRDB_DB:?}" ;;
-load) cat >"${XRDB_DB:?}" ;;
*) exit 1 ;;
esac
EOF
chmod +x "$dpi_bin/xrandr" "$dpi_bin/xrdb"

run_display() {
	PATH="$dpi_bin:$PATH" DISPLAY=:99 HOME=$dpi_home \
		XDG_CONFIG_HOME="$dpi_config" XRDB_DB="$dpi_db" \
		DWM_DISPLAY_SETUP="$arch_bin/pkexec" \
		"$display_helper" "$@"
}

printf '*background:\t#000000\n' >"$dpi_db"

run_display discover >"$work/dpi-discover.txt"
grep -Fqx 'dpi	96	default	none	96' "$work/dpi-discover.txt"

run_display dpi-set 144 | grep -Fqx 'result	dpi-set	144'
grep -Fqx 'Xft.dpi: 144' "$dpi_config/lyona/dpi.Xresources"
grep -Fqx 'Xft.dpi: 144' "$dpi_db"
run_display discover | grep -Fqx 'dpi	144	saved	144	96'

for rejected in 12 500 1e3 -96 '96 96' ''; do
	if run_display dpi-set "$rejected" >/dev/null 2>"$work/dpi-reject.err"; then
		printf 'dwm-settings-display accepted an invalid DPI: %s\n' "$rejected" >&2
		exit 1
	fi
done
grep -Fqx 'Xft.dpi: 144' "$dpi_config/lyona/dpi.Xresources"

printf '*background:\t#000000\n' >"$dpi_db"
[ -z "$(run_display dpi-apply-saved)" ]
grep -Fqx 'Xft.dpi: 144' "$dpi_db"

run_display dpi-reset | grep -Fqx 'result	dpi-reset	default'
[ ! -e "$dpi_config/lyona/dpi.Xresources" ]
grep -Fqx '*background:	#000000' "$dpi_db"
# Reset drops the saved value (144) and applies the panel's default (96 here),
# once, not as a saved file.
if grep -q '^Xft.dpi: 144$' "$dpi_db" || [ "$(grep -c '^Xft.dpi:' "$dpi_db")" != 1 ] || ! grep -Fqx 'Xft.dpi: 96' "$dpi_db"; then
	printf 'dpi-reset did not leave exactly the panel default in the resource database.\n' >&2
	exit 1
fi
run_display discover | grep -Fqx 'dpi	96	default	none	96'

run_display dpi-reset >/dev/null

printf 'Xft.dpi:\t168\n' >"$dpi_db"
run_display discover | grep -Fqx 'dpi	168	session	none	96'

# The default DPI follows the panel: sqrt(96 * density) rounded to the nearest
# 25, held to 200, and 96 when that is 100 or less (an ordinary monitor), and a tier by the shorter side when the
# monitor reports no size. Each case is one connected output, as xrandr prints.
panel_default() { # "eDP-1 connected primary 2560x1600+0+0 (...) 288mm x 180mm"
	printf '#!/bin/sh\nprintf "%%s\\n" "Screen 0: minimum 320 x 200"\nprintf "%%s\\n" "%s"\n' "$1" >"$dpi_bin/xrandr"
	: >"$dpi_db"
	run_display discover | awk -F'\t' '$1 == "dpi" { print $5 }'
}
expect_default() { # EXPECTED DESCRIPTION OUTPUT-LINE
	got=$(panel_default "$3")
	if [ "$got" != "$1" ]; then
		printf 'default DPI for %s: expected %s, got %s\n' "$2" "$1" "$got" >&2
		exit 1
	fi
}
expect_default 150 'a 13-inch 2560x1600 laptop' 'eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis) 288mm x 180mm'
expect_default 125 'a 13-inch 1920x1200 laptop' 'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 286mm x 178mm'
expect_default 96 'a 24-inch 1080p monitor' 'HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm'
expect_default 96 'a 27-inch 1440p monitor' 'HDMI-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 597mm x 336mm'
expect_default 125 'a 27-inch 4K monitor' 'DP-1 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis) 597mm x 336mm'
expect_default 175 'a 15-inch 4K laptop' 'eDP-1 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis) 344mm x 194mm'
expect_default 200 'the densest accepted panel (384 DPI)' 'eDP-1 connected primary 3840x2400+0+0 (normal left inverted right x axis y axis) 254mm x 159mm'
expect_default 150 'an implausible size (over 384 DPI) falls back to the tier' 'eDP-1 connected primary 3840x2400+0+0 (normal left inverted right x axis y axis) 190mm x 120mm'
# No usable size: the tier by the shorter side (a 0 mm size, as some virtual machines report).
expect_default 150 'a 4K panel with no size' 'Virtual-1 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis) 0mm x 0mm'
expect_default 125 'a 1440p panel with no size' 'Virtual-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 0mm x 0mm'
expect_default 96 'a 1080p panel with no size' 'Virtual-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 0mm x 0mm'
expect_default 96 'a 1366x768 panel with no size' 'Virtual-1 connected primary 1366x768+0+0 (normal left inverted right x axis y axis) 0mm x 0mm'
# A panel turned left or right: xrandr prints the rotated pixel size but the
# panel's own millimetres, so the matching axis is the height.
expect_default 150 'a 13-inch 1600p laptop turned left' 'eDP-1 connected primary 1600x2560+0+0 left (normal left inverted right x axis y axis) 288mm x 180mm'
expect_default 150 'a 13-inch 1600p laptop turned right' 'eDP-1 connected primary 1600x2560+0+0 right (normal left inverted right x axis y axis) 288mm x 180mm'
expect_default 150 'a rotated 4K panel (shorter side 2160)' 'DP-1 connected primary 2160x3840+0+0 left (normal left inverted right x axis y axis) 0mm x 0mm'

# Nothing saved: the login applies the panel's default for the session only,
# never writes it down, and leaves a DPI the session already has alone.
panel_default 'eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis) 288mm x 180mm' >/dev/null
rm -f "$dpi_config/lyona/dpi.Xresources"
printf '*background:\t#000000\n' >"$dpi_db"
[ -z "$(run_display dpi-apply-saved)" ]
grep -Fqx 'Xft.dpi: 150' "$dpi_db" || {
	printf 'dpi-apply-saved did not apply the panel default.\n' >&2
	exit 1
}
[ ! -e "$dpi_config/lyona/dpi.Xresources" ] || {
	printf 'dpi-apply-saved saved the panel default.\n' >&2
	exit 1
}
run_display discover | grep -Fqx 'dpi'"$(printf '\t')"'150'"$(printf '\t')"'default'"$(printf '\t')"'none'"$(printf '\t')"'150'
printf 'Xft.dpi:\t168\n' >"$dpi_db"
printf 'Xft/DPI 99328\n' >"$dpi_config/lyona/xsettingsd.conf"
[ -z "$(run_display dpi-apply-saved)" ]
grep -Fqx 'Xft/DPI 172032' "$dpi_config/lyona/xsettingsd.conf" ||
	{
		printf 'dpi-apply-saved left XSettings out of step with the session DPI.\n' >&2
		exit 1
	}
grep -Fqx 'Xft.dpi:	168' "$dpi_db" || {
	printf 'dpi-apply-saved replaced a DPI the session already had.\n' >&2
	exit 1
}
run_display dpi-reset >/dev/null
run_display discover | grep -Fqx 'dpi'"$(printf '\t')"'150'"$(printf '\t')"'default'"$(printf '\t')"'none'"$(printf '\t')"'150'

grep -Fq 'property int displayDpi: 96' "$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.runDisplay("dpi-set", [String(dpi)])' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.runDisplay("dpi-reset", [])' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'root.settingsModel.setDisplayDpi(dpiInput.text)' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'root.settingsModel.resetDisplayDpi()' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
grep -Fq 'dpi-apply-saved' "$repo/scripts/autostart.sh"
# The DPI is applied after autorandr has settled the layout, not before.
[ "$(grep -n 'autorandr --change' "$repo/scripts/autostart.sh" | tail -1 | cut -d: -f1)" -lt \
	"$(grep -n 'dpi-apply-saved' "$repo/scripts/autostart.sh" | head -1 | cut -d: -f1)" ] ||
	{
		printf 'autostart.sh applies the DPI before autorandr.\n' >&2
		exit 1
	}

# #310: without a system battery, automatic layouts are hidden end to end --
# the real helper must report battery:false and no profiles, and the pane's
# visibility must be bound to that state, not to availability/error alone.
grep -Fq 'readonly property bool automaticDisplaysRelevant: automaticDisplayState.battery === true' \
	"$repo/config/quickshell/settings/SettingsModel.qml"
grep -Fq 'visible: root.settingsModel.automaticDisplaysRelevant' \
	"$repo/config/quickshell/settings/DisplaySettingsPane.qml"
mkdir -p "$work/empty-power-supply"
battery_status=$(DWM_POWER_SUPPLY_ROOT="$work/empty-power-supply" \
	"$repo/scripts/dwm-settings-display-profiles" status)
printf '%s\n' "$battery_status" | grep -Fq '"battery": false'
printf '%s\n' "$battery_status" | grep -Fq '"profiles": []'

if command -v quickshell >/dev/null 2>&1; then
	cp -a "$repo/config/quickshell" "$work/profile-model"
	cp "$repo/tests/qml/DisplayAutomaticProfiles.qml" "$work/profile-model/shell.qml"
	QT_QPA_PLATFORM=offscreen timeout 20 quickshell --no-duplicate --path "$work/profile-model/shell.qml"
else
	printf 'SKIP: Quickshell unavailable; automatic display model assertions not run.\n'
fi

printf 'Settings capability provider and shell contract: PASS\n'
