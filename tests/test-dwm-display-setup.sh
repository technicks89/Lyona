#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
HELPER="$repo/scripts/dwm-display-setup"
SETTINGS_HELPER="$repo/scripts/dwm-settings-display"
BASH_BIN="${BASH:-/usr/bin/bash}"

work="$(mktemp -d)"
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

mkdir -p "$work/bin" "$work/home" "$work/etc/X11/xorg.conf.d"

cat >"$work/query" <<'EOF'
Screen 0: minimum 320 x 200, current 4480 x 1440, maximum 16384 x 16384
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00*+ 120.00
   1280x720      60.00
DP-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis) 600mm x 340mm
   2560x1440     60.00*+
   1920x1080     60.00
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-single" <<'EOF'
Screen 0: minimum 320 x 200, current 1920 x 1080, maximum 16384 x 16384
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00*+
EOF

cat >"$work/query-provider-suffix" <<'EOF'
Screen 0: minimum 320 x 200, current 1024 x 768, maximum 16384 x 16384
Virtual-1-1 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-provider-collision" <<'EOF'
Screen 0: minimum 320 x 200, current 1024 x 768, maximum 16384 x 16384
DP-1-1 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-exact-collision" <<'EOF'
Screen 0: minimum 320 x 200, current 1024 x 768, maximum 16384 x 16384
DP-1 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-rotated" <<'EOF'
Screen 0: minimum 320 x 200, current 1920 x 3640, maximum 16384 x 16384
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00*+
DP-1 connected 1440x2560+0+1080 left (normal left inverted right x axis y axis) 600mm x 340mm
   2560x1440     60.00*+
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-no-current-marker" <<'EOF'
Screen 0: minimum 320 x 200, current 1920 x 1080, maximum 16384 x 16384
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00+ 120.00
EOF

cat >"$work/query-rotated-no-current-marker" <<'EOF'
Screen 0: minimum 320 x 200, current 1920 x 3640, maximum 16384 x 16384
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00*+
DP-1 connected 1440x2560+0+1080 left (normal left inverted right x axis y axis) 600mm x 340mm
   2560x1440     60.00+
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/query-malformed" <<'EOF'
this is not RandR state
EOF

cat >"$work/verbose" <<'EOF'
HDMI-1 connected primary 1920x1080+0+0 (0x46) normal (normal left inverted right x axis y axis) 527mm x 296mm
  1920x1080 (0x47) 148.500MHz +HSync +VSync *current +preferred
        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock  67.50KHz
        v: height 1080 start 1084 end 1089 total 1125           clock  60.00Hz
  1920x1080 (0x48) 297.000MHz +HSync +VSync
        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock 135.00KHz
        v: height 1080 start 1084 end 1089 total 1125           clock 120.00Hz
  1280x720 (0x49) 74.250MHz +HSync +VSync
        h: width  1280 start 1390 end 1430 total 1650 skew    0 clock  45.00KHz
        v: height 720 start 725 end 730 total 750           clock  60.00Hz
DP-1 connected 2560x1440+1920+0 (0x50) normal (normal left inverted right x axis y axis) 600mm x 340mm
  2560x1440 (0x51) 241.500MHz +HSync -VSync *current +preferred
        h: width  2560 start 2608 end 2640 total 2720 skew    0 clock  88.79KHz
        v: height 1440 start 1443 end 1448 total 1481           clock  59.95Hz
  1920x1080 (0x52) 148.500MHz +HSync +VSync
        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock  67.50KHz
        v: height 1080 start 1084 end 1089 total 1125           clock  60.00Hz
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/verbose-no-current" <<'EOF'
HDMI-1 connected primary 1920x1080+0+0 (0x46) normal (normal left inverted right x axis y axis) 527mm x 296mm
  1920x1080 (0x47) 148.500MHz +HSync +VSync +preferred
        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock  67.50KHz
        v: height 1080 start 1084 end 1089 total 1125           clock  60.00Hz
  1920x1080 (0x48) 297.000MHz +HSync +VSync
        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock 135.00KHz
        v: height 1080 start 1084 end 1089 total 1125           clock 120.00Hz
EOF

cat >"$work/verbose-rotated-no-current" <<'EOF'
DP-1 connected 1440x2560+0+1080 (0x50) left (normal left inverted right x axis y axis) 600mm x 340mm
  2560x1440 (0x51) 241.500MHz +HSync -VSync +preferred
        h: width  2560 start 2608 end 2640 total 2720 skew    0 clock  88.79KHz
        v: height 1440 start 1443 end 1448 total 1481           clock  60.00Hz
EOF

cat >"$work/properties-supported" <<'EOF'
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis)
	TearFree: auto
		supported: off, on, auto
DP-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis)
	TearFree: auto
		supported: off, on, auto
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/properties-unsupported" <<'EOF'
HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis)
DP-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis)
DP-2 connected (normal left inverted right x axis y axis)
EOF

cat >"$work/properties-provider-collision" <<'EOF'
DP-1-1 connected (normal left inverted right x axis y axis)
	EDID:
		aabbccdd
EOF

cat >"$work/properties-exact-collision" <<'EOF'
DP-1 connected (normal left inverted right x axis y axis)
	EDID:
		aabbccdd
EOF

cat >"$work/bin/xrandr" <<'EOF'
#!/bin/sh
case ${1:-} in
--query | --current)
	[ "${TEST_XRANDR_UNAVAILABLE:-0}" != 1 ] || {
		printf 'cannot open display\n' >&2
		exit 1
	}
	cat "$TEST_QUERY"
	;;
--verbose)
	cat "$TEST_VERBOSE"
	;;
--prop)
	[ "${TEST_PROPERTIES_UNAVAILABLE:-0}" != 1 ] || exit 1
	cat "$TEST_PROPERTIES"
	;;
*)
	printf '%s\n' "$*" >>"$TEST_XRANDR_LOG"
	case " $* " in
	*' --rotate left '*)
		if [ "${1:-}" != "--dryrun" ] && [ "${TEST_FAIL_ROTATE_LEFT:-0}" = 1 ]; then
			exit 1
		fi
		;;
	*' --output DP-1 '*' --rotate normal '*)
		if [ "${1:-}" != "--dryrun" ] && [ "${TEST_FAIL_DP_NORMAL:-0}" = 1 ]; then
			exit 1
		fi
		;;
	esac
	if [ "${1:-}" = "--dryrun" ]; then
		printf '%s\n' 'dry run accepted'
	fi
	;;
esac
EOF
chmod +x "$work/bin/xrandr"

# Settings stops a running Picom around each live layout change: amdgpu crashed
# Xorg when the screen resized under a queued page flip. The stub logs its
# actions beside xrandr's so the order can be checked.
cat >"$work/bin/dwm-settings-picom" <<'EOF'
#!/bin/sh
case ${1:-} in
status) printf '{"protocol": 1, "running": %s}\n' "${TEST_PICOM_RUNNING:-false}" ;;
stop | start) printf 'picom %s\n' "$1" >>"$TEST_XRANDR_LOG" ;;
*) exit 2 ;;
esac
EOF
chmod +x "$work/bin/dwm-settings-picom"

cat >"$work/bin/udevadm" <<'EOF'
#!/bin/bash
set -eu
[[ ${1:-} == monitor ]] || exit 2
[[ ${TEST_WATCH_MONITOR_EXIT:-0} != 1 ]] || exit 0
stat=$(<"/proc/$$/stat")
rest=${stat##*) }
read -r -a fields <<<"$rest"
trap '' TERM
printf '%s:%s\n' "$$" "${fields[19]}" >"$TEST_WATCH_MONITOR_ID"
printf 'ACTION=change\n'
exec "$TEST_SLEEP_BIN" 60
EOF
chmod +x "$work/bin/udevadm"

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

cat >"$work/bin/nvidia-settings" <<'EOF'
#!/bin/sh
for output in ${TEST_NVIDIA_OUTPUTS:-}; do
	case " $* " in
	*"[dpy:$output]/"*)
		printf '%s\n' 0
		exit 0
		;;
	esac
done
if [ "${TEST_NVIDIA_SETTINGS_UNAVAILABLE:-0}" != 1 ] &&
	[ "$*" = "--terse --query gpus" ]; then
	printf '%s\n' '1 GPU'
	exit 0
fi
exit 1
EOF
chmod +x "$work/bin/nvidia-settings"

cat >"$work/profile-60.conf" <<'EOF'
HDMI-1 --primary --mode 1920x1080 --rate 60 --pos 0x0 --rotate normal
DP-1 --mode 2560x1440 --rate 60 --pos 1920x0 --rotate left
DP-2 --off
EOF

cat >"$work/profile-120.conf" <<'EOF'
HDMI-1 --primary --mode 1920x1080 --rate 120 --pos 0x0 --rotate normal
DP-1 --off
DP-2 --off
EOF

env_common=(
	DISPLAY=:77
	DWM_DISPLAY_NO_SUDO=1
	DWM_KERNEL_DRIVER=amdgpu
	DWM_XORG_DRIVER=amdgpu
	DWM_XORG_MAIN_CONFIG="$work/etc/X11/xorg.conf"
	HOME="$work/home"
	PATH="$work/bin:/usr/bin:/bin"
	TEST_PROPERTIES="$work/properties-supported"
	TEST_QUERY="$work/query"
	TEST_VERBOSE="$work/verbose"
	TEST_XRANDR_LOG="$work/xrandr.log"
)

env "${env_common[@]}" "$BASH_BIN" "$HELPER" detect >"$work/detect"
grep -Fq 'HDMI-1  default=1920x1080@60.00' "$work/detect"
grep -Fq 'TearFree=supported' "$work/detect"
grep -Fq 'ForceFullCompositionPipeline=unsupported' "$work/detect"

env "${env_common[@]}" "$BASH_BIN" "$HELPER" capabilities >"$work/capabilities"
grep -Fqx $'display-capability-protocol\t1' "$work/capabilities"
grep -Fqx $'output\tHDMI-1\tavailable\tunsupported' "$work/capabilities"

env "${env_common[@]}" "$BASH_BIN" "$HELPER" capture >"$work/captured.conf"
grep -Fq 'HDMI-1 --primary --mode 1920x1080 --rate 60.00 --pos 0x0 --rotate normal' "$work/captured.conf"
grep -Fq 'DP-2 --off' "$work/captured.conf"

env "${env_common[@]}" TEST_QUERY="$work/query-rotated" \
	"$BASH_BIN" "$HELPER" capture >"$work/captured-rotated.conf"
grep -Fq 'DP-1 --mode 2560x1440 --rate 60.00 --pos 0x1080 --rotate left' \
	"$work/captured-rotated.conf"

env "${env_common[@]}" TEST_QUERY="$work/query-no-current-marker" \
	"$BASH_BIN" "$HELPER" capture >"$work/captured-no-current-marker.conf"
grep -Fq 'HDMI-1 --primary --mode 1920x1080 --rate 60.00 --pos 0x0 --rotate normal' \
	"$work/captured-no-current-marker.conf"
env "${env_common[@]}" TEST_QUERY="$work/query-rotated-no-current-marker" \
	TEST_VERBOSE="$work/verbose-rotated-no-current" "$BASH_BIN" "$HELPER" capture \
	>"$work/captured-rotated-no-current-marker.conf"
grep -Fq 'DP-1 --mode 2560x1440 --rate 60.00 --pos 0x1080 --rotate left' \
	"$work/captured-rotated-no-current-marker.conf"
if env "${env_common[@]}" TEST_QUERY="$work/query-no-current-marker" \
	TEST_VERBOSE="$work/verbose-no-current" "$BASH_BIN" "$HELPER" capture \
	2>"$work/captured-ambiguous.err"; then
	printf 'ambiguous active refresh rate was guessed during capture\n' >&2
	exit 1
fi
grep -Fq 'could not unambiguously capture the active refresh rate' "$work/captured-ambiguous.err"

rm -f "$work/xrandr.log"
env "${env_common[@]}" "$BASH_BIN" "$HELPER" validate "$work/profile-60.conf" >/dev/null
grep -Fq -- '--dryrun --output HDMI-1' "$work/xrandr.log"
env "${env_common[@]}" "$BASH_BIN" "$HELPER" apply "$work/profile-60.conf" >/dev/null
grep -Eq '^--output HDMI-1( |$)' "$work/xrandr.log"

env "${env_common[@]}" "$BASH_BIN" "$HELPER" generate \
	"$work/profile-60.conf" >"$work/generated-60.conf"
grep -Fq 'Option "Monitor-HDMI-1" "lyona-HDMI-1"' "$work/generated-60.conf"
grep -Fq 'MatchDriver "amdgpu"' "$work/generated-60.conf"
grep -Fq 'Driver "amdgpu"' "$work/generated-60.conf"
grep -Fq 'Option "TearFree" "true"' "$work/generated-60.conf"
grep -Fq 'Modeline "1920x1080_60" 148.500 1920 2008 2052 2200 1080 1084 1089 1125 +HSync +VSync' "$work/generated-60.conf"
grep -Fq 'Option "Position" "1920 0"' "$work/generated-60.conf"
grep -Fq 'Option "Rotate" "left"' "$work/generated-60.conf"
grep -Fq 'Option "Enable" "false"' "$work/generated-60.conf"

# Sync Sprint 12 S12-18: mode timings come from the X server, where any client
# can create a RandR mode, so a mode line with extra tokens or a non-numeric
# field is refused rather than written into the system Xorg configuration.
sed 's|  1920x1080 (0x47) 148.500MHz +HSync +VSync \*current +preferred|  1920x1080 (0x47) 148.500MHz +HSync +VSync EndSection Section "Device" *current +preferred|' \
	"$work/verbose" >"$work/verbose-hostile-flags"
sed 's|        h: width  1920 start 2008 end 2052 total 2200 skew    0 clock  67.50KHz|        h: width  1920 start 2008x end 2052 total 2200 skew    0 clock  67.50KHz|' \
	"$work/verbose" >"$work/verbose-hostile-field"
for hostile in flags field; do
	cmp -s "$work/verbose" "$work/verbose-hostile-$hostile" &&
		fail "the hostile $hostile fixture did not change the mode"
	if env "${env_common[@]}" TEST_VERBOSE="$work/verbose-hostile-$hostile" "$BASH_BIN" "$HELPER" generate \
		"$work/profile-60.conf" >"$work/generated-hostile-$hostile.conf" 2>"$work/generated-hostile-$hostile.err"; then
		fail "a hostile mode ($hostile) was written into the Xorg configuration"
	fi
	grep -Fq 'refusing to write it' "$work/generated-hostile-$hostile.err"
	! grep -Fq 'Modeline "1920x1080_60"' "$work/generated-hostile-$hostile.conf" ||
		fail "a hostile mode ($hostile) reached a Modeline"
done

env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" >"$work/generated-ddx-tearfree.conf"
grep -Fq 'Option "TearFree" "true"' "$work/generated-ddx-tearfree.conf"

env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=xe DWM_XORG_DRIVER=modesetting \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" >"$work/generated-no-tearfree.conf"
grep -Fq 'Driver "modesetting"' "$work/generated-no-tearfree.conf"
if grep -Fq 'Option "TearFree" "true"' "$work/generated-no-tearfree.conf"; then
	printf '%s\n' 'TearFree was enabled for an unsupported driver' >&2
	exit 1
fi
if env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=xe DWM_XORG_DRIVER=modesetting \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" --tearfree on \
	2>"$work/tearfree-error"; then
	printf '%s\n' 'forced unsupported TearFree was accepted' >&2
	exit 1
fi
grep -Fq 'no compatible interface' "$work/tearfree-error"

env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=nvidia \
	"$BASH_BIN" "$HELPER" capabilities >"$work/capabilities-nvidia"
grep -Fqx $'output\tHDMI-1\tunsupported\tavailable' "$work/capabilities-nvidia"
env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=modesetting \
	"$BASH_BIN" "$HELPER" capabilities >"$work/capabilities-nvidia-modesetting"
grep -Fqx $'output\tHDMI-1\tunsupported\tunsupported' \
	"$work/capabilities-nvidia-modesetting"
env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=modesetting \
	DWM_XORG_DRIVERS='modesetting nvidia' TEST_NVIDIA_OUTPUTS='HDMI-1 DP-1 DP-2' \
	"$BASH_BIN" "$HELPER" capabilities >"$work/capabilities-nvidia-hybrid"
grep -Fqx $'output\tHDMI-1\tunsupported\tavailable' \
	"$work/capabilities-nvidia-hybrid"
env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=modesetting \
	DWM_XORG_DRIVERS='modesetting nvidia' TEST_NVIDIA_OUTPUTS='HDMI-1 DP-1 DP-2' \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" \
	>"$work/generated-nvidia-hybrid.conf"
grep -Fq 'Option "ForceFullCompositionPipeline" "true"' \
	"$work/generated-nvidia-hybrid.conf"
grep -Fq 'MatchDriver "nvidia-drm"' "$work/generated-nvidia-hybrid.conf"
grep -Fq 'Driver "nvidia"' "$work/generated-nvidia-hybrid.conf"
env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=nvidia \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" >"$work/generated-nvidia.conf"
grep -Fq 'MatchDriver "nvidia-drm"' "$work/generated-nvidia.conf"
grep -Fq 'Driver "nvidia"' "$work/generated-nvidia.conf"
grep -Fq 'Option "ForceFullCompositionPipeline" "true"' "$work/generated-nvidia.conf"
if grep -Fq 'Option "TearFree" "true"' "$work/generated-nvidia.conf"; then
	printf '%s\n' 'TearFree was emitted for the NVIDIA Xorg driver' >&2
	exit 1
fi
env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=nvidia DWM_XORG_DRIVER=nvidia \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" \
	--force-full-composition-pipeline off >"$work/generated-nvidia-disabled.conf"
if grep -Fq 'Option "ForceFullCompositionPipeline" "true"' \
	"$work/generated-nvidia-disabled.conf"; then
	printf '%s\n' 'disabled ForceFullCompositionPipeline was emitted' >&2
	exit 1
fi
if env "${env_common[@]}" TEST_PROPERTIES="$work/properties-unsupported" \
	DWM_KERNEL_DRIVER=xe DWM_XORG_DRIVER=modesetting \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" \
	--force-full-composition-pipeline on 2>"$work/full-composition-error"; then
	printf '%s\n' 'forced unsupported ForceFullCompositionPipeline was accepted' >&2
	exit 1
fi
grep -Fq 'do not use the NVIDIA Xorg driver' "$work/full-composition-error"

mkdir -p "$work/drm/card0-Virtual-1" "$work/drm/card0/device" \
	"$work/sys/drivers/virtio-pci"
printf '%s\n' connected >"$work/drm/card0-Virtual-1/status"
ln -s "$work/sys/drivers/virtio-pci" "$work/drm/card0/device/driver"
env "${env_common[@]}" DWM_KERNEL_DRIVER= DWM_DRM_SYSFS_ROOT="$work/drm" \
	DWM_XORG_DRIVER=modesetting "$BASH_BIN" "$HELPER" generate \
	"$work/profile-60.conf" >"$work/generated-module-driver.conf"
grep -Fq 'MatchDriver "virtio_gpu"' "$work/generated-module-driver.conf"
grep -Fq 'Driver "modesetting"' "$work/generated-module-driver.conf"
env "${env_common[@]}" DWM_KERNEL_DRIVER= DWM_DRM_SYSFS_ROOT="$work/drm" \
	DWM_XORG_DRIVER=modesetting TEST_QUERY="$work/query-provider-suffix" \
	"$BASH_BIN" "$HELPER" detect >"$work/detect-provider-suffix"
grep -Fq 'Virtual-1-1  default=  kernel-driver=virtio_gpu' \
	"$work/detect-provider-suffix"

mkdir -p "$work/drm-collision/card0-DP-1" \
	"$work/drm-collision/card0/device" "$work/drm-collision/card1-DP-1" \
	"$work/drm-collision/card1/device" "$work/sys/drivers/amdgpu" \
	"$work/sys/drivers/nvidia"
printf '%s\n' connected >"$work/drm-collision/card0-DP-1/status"
printf '%s\n' connected >"$work/drm-collision/card1-DP-1/status"
printf '\001\002\003\004' >"$work/drm-collision/card0-DP-1/edid"
printf '\252\273\314\335' >"$work/drm-collision/card1-DP-1/edid"
ln -s "$work/sys/drivers/amdgpu" "$work/drm-collision/card0/device/driver"
ln -s "$work/sys/drivers/nvidia" "$work/drm-collision/card1/device/driver"
env "${env_common[@]}" DWM_KERNEL_DRIVER= \
	DWM_DRM_SYSFS_ROOT="$work/drm-collision" DWM_XORG_DRIVER=nvidia \
	TEST_QUERY="$work/query-provider-collision" \
	TEST_PROPERTIES="$work/properties-provider-collision" \
	"$BASH_BIN" "$HELPER" detect >"$work/detect-provider-collision"
grep -Fq 'DP-1-1  default=  kernel-driver=nvidia' \
	"$work/detect-provider-collision"
env "${env_common[@]}" DWM_KERNEL_DRIVER= \
	DWM_DRM_SYSFS_ROOT="$work/drm-collision" DWM_XORG_DRIVER=nvidia \
	TEST_QUERY="$work/query-exact-collision" \
	TEST_PROPERTIES="$work/properties-exact-collision" \
	"$BASH_BIN" "$HELPER" detect >"$work/detect-exact-collision"
grep -Fq 'DP-1  default=  kernel-driver=nvidia' \
	"$work/detect-exact-collision"

mkdir -p "$work/drm-mismatched/card0-DP-1" \
	"$work/drm-mismatched/card0/device" "$work/drm-mismatched/card1-DP-2" \
	"$work/drm-mismatched/card1/device"
printf '%s\n' connected >"$work/drm-mismatched/card0-DP-1/status"
printf '%s\n' connected >"$work/drm-mismatched/card1-DP-2/status"
printf '\252\273\314\335' >"$work/drm-mismatched/card0-DP-1/edid"
ln -s "$work/sys/drivers/amdgpu" "$work/drm-mismatched/card0/device/driver"
ln -s "$work/sys/drivers/nvidia" "$work/drm-mismatched/card1/device/driver"
env "${env_common[@]}" DWM_KERNEL_DRIVER= \
	DWM_DRM_SYSFS_ROOT="$work/drm-mismatched" DWM_XORG_DRIVER=nvidia \
	TEST_NVIDIA_OUTPUTS=DP-1 TEST_QUERY="$work/query-exact-collision" \
	TEST_PROPERTIES="$work/properties-exact-collision" \
	"$BASH_BIN" "$HELPER" detect >"$work/detect-mismatched-nvidia"
grep -Fq 'DP-1  default=  kernel-driver=nvidia' \
	"$work/detect-mismatched-nvidia"
env "${env_common[@]}" DWM_KERNEL_DRIVER= \
	DWM_DRM_SYSFS_ROOT="$work/drm-mismatched" \
	DWM_XORG_DRIVERS='modesetting nvidia' TEST_NVIDIA_SETTINGS_UNAVAILABLE=1 \
	TEST_QUERY="$work/query-exact-collision" \
	TEST_PROPERTIES="$work/properties-unsupported" \
	"$BASH_BIN" "$HELPER" detect >"$work/detect-mismatched-unavailable"
grep -Fq 'DP-1  default=  kernel-driver=unknown' \
	"$work/detect-mismatched-unavailable"

mkdir -p "$work/drm/card1-DP-1" "$work/drm/card1/device" \
	"$work/sys/drivers/nvidia"
printf '%s\n' connected >"$work/drm/card1-DP-1/status"
ln -s "$work/sys/drivers/nvidia" "$work/drm/card1/device/driver"
env "${env_common[@]}" DWM_KERNEL_DRIVER= DWM_DRM_SYSFS_ROOT="$work/drm" \
	DWM_XORG_DRIVER=nvidia TEST_NVIDIA_OUTPUTS='HDMI-1 DP-1 DP-2' \
	"$BASH_BIN" "$HELPER" generate "$work/profile-60.conf" \
	>"$work/generated-multi-provider-nvidia.conf"
grep -Fq 'MatchDriver "nvidia-drm"' "$work/generated-multi-provider-nvidia.conf"
grep -Fq 'Option "ForceFullCompositionPipeline" "true"' \
	"$work/generated-multi-provider-nvidia.conf"
if grep -Fq 'MatchDriver "unknown"' "$work/generated-multi-provider-nvidia.conf"; then
	printf '%s\n' 'NVIDIA RandR outputs were ambiguous in a multi-provider session' >&2
	exit 1
fi

rm -f "$work/xrandr.log"
env "${env_common[@]}" "$BASH_BIN" "$HELPER" preview \
	"$work/profile-60.conf" --yes >/dev/null
grep -Fq -- '--dryrun --output HDMI-1 --mode 1920x1080 --rate 60 --pos 0x0 --rotate normal --primary --set TearFree on' "$work/xrandr.log"
grep -Fq -- '--output HDMI-1 --mode 1920x1080 --rate 60 --pos 0x0 --rotate normal --primary --set TearFree on' "$work/xrandr.log"

managed="$work/etc/X11/xorg.conf.d/90-lyona-display.conf"
env "${env_common[@]}" DWM_DISPLAY_TIMESTAMP=20260101-000001 \
	"$BASH_BIN" "$HELPER" install "$work/profile-60.conf" \
	--config "$managed" --no-preview --yes >/dev/null
test -f "$managed"
test -f "$managed.backup.20260101-000001.absent"
grep -Fq 'PreferredMode" "1920x1080_60"' "$managed"

env "${env_common[@]}" DWM_DISPLAY_TIMESTAMP=20260101-000002 \
	"$BASH_BIN" "$HELPER" install "$work/profile-120.conf" \
	--config "$managed" --no-preview --yes >/dev/null
test -f "$managed.backup.20260101-000002"
grep -Fq 'PreferredMode" "1920x1080_120"' "$managed"

env "${env_common[@]}" "$BASH_BIN" "$HELPER" rollback \
	--config "$managed" --yes >/dev/null
grep -Fq 'PreferredMode" "1920x1080_60"' "$managed"

if env "${env_common[@]}" "$BASH_BIN" "$HELPER" generate \
	<(printf '%s\n' 'HDMI-9 --auto') 2>"$work/output-error"; then
	printf '%s\n' 'disconnected output was accepted' >&2
	exit 1
fi
grep -Fq 'output is not connected' "$work/output-error"

settings_env=(
	"${env_common[@]}"
	# The watcher's owner-death backstop is 5 s by default; the owner-exit case
	# tests that it works, not how long it waits.
	LYONA_PARENT_BOUND_INTERVAL=0.2
	DWM_DISPLAY_SETUP="$HELPER"
	DWM_DISPLAY_PICOM_HELPER="$work/bin/dwm-settings-picom"
	DWM_DISPLAY_PROFILE_DIR="$work/home/.config/lyona/display-profiles"
	XDG_RUNTIME_DIR="$work/runtime"
)
mkdir -p "$work/runtime"
chmod 700 "$work/runtime"
mkdir -p "$work/home/.config/lyona/display-profiles"
cat >"$work/home/.config/lyona/display-profiles/legacy.conf" <<'EOF'
HDMI-1 --primary --mode 1920x1080 --rate 60
DP-1 --mode 2560x1440 --rate 60
EOF
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" discover >"$work/settings-discover"
grep -Fqx 'display-protocol	1' "$work/settings-discover"
grep -Fqx 'output	HDMI-1	1	1	1920x1080	0	0	normal	available	unsupported' "$work/settings-discover"
grep -Fqx 'output	DP-2	0	0		0	0	normal	available	unsupported' "$work/settings-discover"
cat >"$work/query-dock" <<'EOF'
Screen 0: minimum 320 x 200, current 2560 x 1600, maximum 16384 x 16384
eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis)
   2560x1600_90.00 90.00 *+
DVI-I-2-2 connected (normal left inverted right x axis y axis)
   2560x1440 60.00+ 144.00
DVI-I-1-1 connected (normal left inverted right x axis y axis)
   2560x1440 60.00+ 144.00
  2560x1440 (0x7c) 241.700MHz +HSync -VSync
        h: width 2560 start 2608 end 2640 total 2720 skew 0 clock 88.86KHz
        v: height 1440 start 1443 end 1448 total 1481 clock 60.00Hz
EOF
env "${settings_env[@]}" TEST_QUERY="$work/query-dock" \
	"$BASH_BIN" "$SETTINGS_HELPER" discover >"$work/settings-dock"
[[ $(awk -F '\t' '$1 == "mode" {count++} END {print count + 0}' "$work/settings-dock") == 5 ]]
grep -Fqx $'mode\tDVI-I-1-1\t2560x1440\t144.00\t0\t0' "$work/settings-dock"
grep -Fqx $'mode\teDP-1\t2560x1600_90.00\t90.00\t1\t1' "$work/settings-dock"
cat >"$work/query-custom" <<'EOF'
Screen 0: minimum 320 x 200, current 2560 x 1600, maximum 16384 x 16384
eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis)
   native 90.00*+
DVI-I-2-2 connected (normal left inverted right x axis y axis)
   native 60.00+
EOF
cat >"$work/verbose-custom" <<'EOF'
eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis)
  native (0x49) 414.840MHz -HSync -VSync *current +preferred
        h: width 2560 start 2608 end 2640 total 2720 skew 0 clock 148.50KHz
        v: height 1600 start 1603 end 1608 total 1650 clock 90.00Hz
DVI-I-2-2 connected (normal left inverted right x axis y axis)
  native (0x7c) 241.700MHz +HSync -VSync +preferred
        h: width 2560 start 2608 end 2640 total 2720 skew 0 clock 88.86KHz
        v: height 1440 start 1443 end 1448 total 1481 clock 60.00Hz
EOF
env "${settings_env[@]}" TEST_QUERY="$work/query-custom" TEST_VERBOSE="$work/verbose-custom" \
	"$BASH_BIN" "$SETTINGS_HELPER" discover >"$work/settings-custom"
grep -Fqx $'mode-size\teDP-1\tnative\t90.00\t2560\t1600' "$work/settings-custom"
grep -Fqx $'mode-size\tDVI-I-2-2\tnative\t60.00\t2560\t1440' "$work/settings-custom"
grep -Fq $'profile-unsupported\tlegacy.conf\tLegacy profile omits complete' "$work/settings-discover"
env "${settings_env[@]}" TEST_PROPERTIES_UNAVAILABLE=1 \
	"$BASH_BIN" "$SETTINGS_HELPER" discover >"$work/settings-properties-unavailable"
grep -Fqx $'output\tHDMI-1\t1\t1\t1920x1080\t0\t0\tnormal\tunsupported\tunsupported' \
	"$work/settings-properties-unavailable"
if env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview-profile legacy-test 5 legacy \
	2>"$work/legacy-preview.err"; then
	printf 'incomplete legacy display profile was accepted\n' >&2
	exit 1
fi
grep -Fq 'profile is incomplete' "$work/legacy-preview.err"

env "${settings_env[@]}" TEST_QUERY="$work/query-single" \
	"$BASH_BIN" "$SETTINGS_HELPER" discover >"$work/settings-single"
[[ $(awk -F '\t' '$1 == "output" {count++} END {print count + 0}' "$work/settings-single") == 1 ]]

if env "${settings_env[@]}" TEST_QUERY="$work/query-malformed" \
	"$BASH_BIN" "$SETTINGS_HELPER" discover 2>"$work/settings-malformed.err"; then
	printf 'malformed RandR state was accepted\n' >&2
	exit 1
fi
grep -Fq 'malformed display state' "$work/settings-malformed.err"

if env "${settings_env[@]}" TEST_XRANDR_UNAVAILABLE=1 \
	"$BASH_BIN" "$SETTINGS_HELPER" discover 2>"$work/settings-unavailable.err"; then
	printf 'unavailable RandR state was accepted\n' >&2
	exit 1
fi
grep -Fq 'cannot open display' "$work/settings-unavailable.err"

spec_hdmi='HDMI-1|1|1920x1080|60|0|0|normal|1'
spec_dp1='DP-1|1|2560x1440|60|1920|0|left|0'
spec_dp2='DP-2|0||||||0'
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" save desk \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" >"$work/settings-save"
test -f "$work/home/.config/lyona/display-profiles/desk.conf"

mkdir -p "$work/runtime/dwm-settings-display"
chmod 700 "$work/runtime/dwm-settings-display"
printf 'occupied\n' >"$work/runtime/dwm-settings-display/current"
chmod 600 "$work/runtime/dwm-settings-display/current"
if env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview reserved-layout 5 \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" 2>"$work/settings-reserved-layout.err"; then
	printf 'display layout preview bypassed the active reservation\n' >&2
	exit 1
fi
grep -Fq 'another display preview is active' "$work/settings-reserved-layout.err"
test ! -e "$work/runtime/dwm-settings-display/reserved-layout.proposed"
if env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview-profile reserved-profile 5 desk \
	2>"$work/settings-reserved-profile.err"; then
	printf 'display profile preview bypassed the active reservation\n' >&2
	exit 1
fi
grep -Fq 'another display preview is active' "$work/settings-reserved-profile.err"
test ! -e "$work/runtime/dwm-settings-display/reserved-profile.proposed"
grep -Fqx 'occupied' "$work/runtime/dwm-settings-display/current"
rm -f "$work/runtime/dwm-settings-display/current"
grep -Fqx 'result	saved	desk' "$work/settings-save"

rm -f "$work/xrandr.log"
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview settings-test 5 \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" >"$work/settings-preview"
grep -Fqx 'preview	settings-test	5' "$work/settings-preview"
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview-status \
	>"$work/settings-recovered-preview"
grep -Fqx 'preview-active	settings-test' "$work/settings-recovered-preview"
if grep -Fq -- '--set TearFree' "$work/xrandr.log"; then
	printf 'Settings layout preview changed TearFree without capturing its prior state\n' >&2
	exit 1
fi
# A claim is only ever taken under the mutation lock (#369), so one found there
# was left by a keep or revert that exited; it does not block the next one.
mkdir "$work/runtime/dwm-settings-display/settings-test.claim"
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" revert settings-test >"$work/settings-revert"
grep -Fqx 'result	reverted	settings-test' "$work/settings-revert"

# A running Picom is stopped before the layout changes and started after it,
# for the preview and for the revert; a stopped one is left alone (above).
if grep -Fq 'picom' "$work/xrandr.log"; then
	printf 'Settings touched a Picom that was not running\n' >&2
	exit 1
fi
rm -f "$work/xrandr.log"
env "${settings_env[@]}" TEST_PICOM_RUNNING=true "$BASH_BIN" "$SETTINGS_HELPER" \
	preview picom-test 5 "$spec_hdmi" "$spec_dp1" "$spec_dp2" >/dev/null
env "${settings_env[@]}" TEST_PICOM_RUNNING=true "$BASH_BIN" "$SETTINGS_HELPER" \
	revert picom-test >/dev/null
grep -v -- '--dryrun' "$work/xrandr.log" | awk '
	/^picom stop$/ { if (paused) bad = 1; paused = 1; stops++; next }
	/^picom start$/ { if (!paused) bad = 1; paused = 0; next }
	/^--output / { if (!paused) bad = 1 }
	END { exit (bad || paused || stops != 2) }
' || {
	printf 'Picom was not stopped around each display change:\n' >&2
	cat "$work/xrandr.log" >&2
	exit 1
}

# #369: a preview interrupted by its session (Xorg crashed rotating an output),
# or a keep or revert that died mid-way, left Settings asking Keep or Revert for
# good. Each case recovers without applying what it should not.
state=$work/runtime/dwm-settings-display
spec_left='DP-1|1|2560x1440|60|1920|0|left|0'
mkdir -p "$work/x11"
make_socket_369() { # PATH: a listening Unix socket there, as an X server's
	rm -f -- "$1"
	python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$1"
}
preview_369() { # TOKEN SECONDS [ENV...]: a preview, its watchdog asleep
	local token=$1 seconds=$2
	shift 2
	env "${settings_env[@]}" LYONA_X11_SOCKET_DIR="$work/x11" "$@" "$BASH_BIN" "$SETTINGS_HELPER" \
		preview "$token" "$seconds" "$spec_hdmi" "$spec_left" "$spec_dp2" >/dev/null
}
helper_369() { # ARGS...: the helper, as Settings on display :77 runs it
	env "${settings_env[@]}" LYONA_X11_SOCKET_DIR="$work/x11" "$BASH_BIN" "$SETTINGS_HELPER" "$@"
}
watchdog_369() { # TOKEN: the watchdog the preview recorded, as "PID START"
	local pid start
	read -r pid start <"$state/$1.watch"
	[[ -n $start ]] || {
		printf 'no watchdog was recorded for %s\n' "$1" >&2
		exit 1
	}
	printf '%s %s\n' "$pid" "$start"
}
stop_watchdog_369() { # "PID START": that watchdog, gone
	local pid=${1%% *}
	kill -KILL "$pid" 2>/dev/null || true
	for _ in {1..40}; do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.05
	done
}
make_socket_369 "$work/x11/X77"

# A preview records its X server, by its display's socket.
preview_369 recorded 30
grep -Eq $'^:77\tsocket::77:[0-9]+:[0-9]+:[0-9]+$' "$state/recorded.session"
recorded_watchdog=$(watchdog_369 recorded)
# The recorded PID is the watchdog itself, not a subshell around it.
tr '\0' ' ' <"/proc/${recorded_watchdog%% *}/cmdline" | grep -F ' _watch recorded 30' >/dev/null || {
	printf 'the recorded PID is not the watchdog: %s\n' "$(tr '\0' ' ' <"/proc/${recorded_watchdog%% *}/cmdline")" >&2
	exit 1
}
# Settings running on another display (a nested Xephyr shares the runtime
# directory) leaves a preview whose own server is still running alone.
make_socket_369 "$work/x11/X78"
env "${settings_env[@]}" DISPLAY=:78 LYONA_X11_SOCKET_DIR="$work/x11" "$BASH_BIN" "$SETTINGS_HELPER" \
	preview-status >"$work/369-nested"
grep -Fqx $'preview-active\trecorded' "$work/369-nested"
helper_369 discard recorded >/dev/null
stop_watchdog_369 "$recorded_watchdog"

# The server restarted (a crash, a logout): the preview is foreign, reported
# stale, cleaned up, and its captured layout is not applied to the new server.
preview_369 other-server 30
other_server_watchdog=$(watchdog_369 other-server)
make_socket_369 "$work/x11/X77.new"
mv -f "$work/x11/X77.new" "$work/x11/X77"
rm -f "$work/xrandr.log"
helper_369 preview-status >"$work/369-other-server"
grep -Fqx $'result\tstale\tother-server' "$work/369-other-server"
test ! -e "$state/other-server.active"
test ! -e "$state/current"
if grep -Fq -- '--output' "$work/xrandr.log" 2>/dev/null; then
	printf 'a preview from another X server was reverted\n' >&2
	exit 1
fi
stop_watchdog_369 "$other_server_watchdog"
# Its watchdog, waking on the new server, applies nothing either.
preview_369 watchdog-other 1
make_socket_369 "$work/x11/X77.new"
mv -f "$work/x11/X77.new" "$work/x11/X77"
rm -f "$work/xrandr.log"
for _ in {1..60}; do
	[[ -e $state/watchdog-other.active ]] || break
	sleep 0.05
done
test ! -e "$state/watchdog-other.active"
if grep -Fq -- '--output' "$work/xrandr.log" 2>/dev/null; then
	printf 'a watchdog reverted on another X server\n' >&2
	exit 1
fi

# The watchdog is gone but the server is the same: the captured layout is still
# good here, so the preview is not dropped. It reports a failed rollback, and
# Revert restores the layout.
preview_369 dead-watchdog 30
stop_watchdog_369 "$(watchdog_369 dead-watchdog)"
helper_369 preview-status dead-watchdog >"$work/369-dead-watchdog"
grep -Fqx $'preview-failed\tdead-watchdog\tThe automatic rollback is no longer running.' "$work/369-dead-watchdog"
rm -f "$work/xrandr.log"
helper_369 revert dead-watchdog >"$work/369-dead-watchdog-revert"
grep -Fqx $'result\treverted\tdead-watchdog' "$work/369-dead-watchdog-revert"
grep -Fq -- '--output DP-1 --mode 2560x1440 --rate 60.00 --pos 1920x0 --rotate normal' "$work/xrandr.log"

# The preview died while applying the layout, after recording its session but
# before starting a watchdog: no watch record. Still young, it may be starting,
# and is left active; older than the longest timeout (99 s), it is orphaned,
# reported as a failed rollback, and Revert restores the layout.
preview_369 no-watch 30
stop_watchdog_369 "$(watchdog_369 no-watch)"
rm -f "$state/no-watch.watch"
helper_369 preview-status no-watch >"$work/369-no-watch-young"
grep -Fqx $'preview-active\tno-watch' "$work/369-no-watch-young"
# Just over two minutes: past the longest timeout (99 s) and the margin. GNU
# find's -mmin +2 compares the exact age, so 125 s is old enough.
touch -d '125 seconds ago' "$state/no-watch.active"
helper_369 preview-status no-watch >"$work/369-no-watch-old"
grep -Fqx $'preview-failed\tno-watch\tThe automatic rollback is no longer running.' "$work/369-no-watch-old"
rm -f "$work/xrandr.log"
helper_369 revert no-watch >"$work/369-no-watch-revert"
grep -Fqx $'result\treverted\tno-watch' "$work/369-no-watch-revert"
grep -Fq -- '--output DP-1 --mode 2560x1440 --rate 60.00 --pos 1920x0 --rotate normal' "$work/xrandr.log"

# The state an interrupted preview left before any of this was recorded: no
# session or watchdog record, a claim left behind. Older than any timeout, its
# server is unknowable, so it is dropped without applying anything.
printf 'legacy-stuck\n' >"$state/current"
: >"$state/legacy-stuck.active"
printf 'DisplayPort-1 --mode 1920x1080 --rotate normal\n' >"$state/legacy-stuck.previous"
printf 'DisplayPort-1 --mode 1920x1080 --rotate left\n' >"$state/legacy-stuck.proposed"
mkdir "$state/legacy-stuck.claim"
chmod 600 "$state/current" "$state/legacy-stuck."{active,previous,proposed}
touch -d '20 minutes ago' "$state/legacy-stuck.active" "$state/legacy-stuck.claim"
rm -f "$work/xrandr.log"
helper_369 preview-status >"$work/369-legacy"
grep -Fqx $'result\tstale\tlegacy-stuck' "$work/369-legacy"
for leftover in current legacy-stuck.active legacy-stuck.previous legacy-stuck.proposed legacy-stuck.claim; do
	test ! -e "$state/$leftover" || {
		printf 'stale preview left %s\n' "$leftover" >&2
		exit 1
	}
done
if grep -Fq -- '--output' "$work/xrandr.log" 2>/dev/null; then
	printf 'a legacy preview was reverted\n' >&2
	exit 1
fi
# A reservation with no preview behind it (killed while starting) is cleared.
printf 'half-started\n' >"$state/current"
chmod 600 "$state/current"
helper_369 preview-status >"$work/369-half"
grep -Fqx $'result\texpired\thalf-started' "$work/369-half"
test ! -e "$state/current"

# Revert never applies a layout naming an output that is not connected. It
# records why, naming only the missing output, keeps the preview for Keep or
# Discard, and releases its claim; Discard then removes it.
preview_369 missing-outputs 30
stop_watchdog_369 "$(watchdog_369 missing-outputs)"
printf '%s\n' 'HDMI-1 --primary --mode 1920x1080 --rate 60 --pos 0x0 --rotate normal' \
	'DisplayPort-0 --mode 2560x1440 --rate 60 --pos 1920x0 --rotate normal' \
	>"$state/missing-outputs.previous"
rm -f "$work/xrandr.log"
helper_369 revert missing-outputs >"$work/369-missing"
grep -Fq $'preview-failed\tmissing-outputs\tThe previous layout cannot be restored: ' "$work/369-missing"
grep -Fq 'DisplayPort-0' "$work/369-missing"
if grep -Fq 'restored: error:' "$work/369-missing"; then
	printf 'the missing-output message kept the error: prefix\n' >&2
	exit 1
fi
if grep -Fq 'HDMI-1' "$work/369-missing"; then
	printf 'the missing-output message named a connected output\n' >&2
	exit 1
fi
test ! -e "$state/missing-outputs.claim"
test -f "$state/missing-outputs.active"
if grep -Fq -- '--output' "$work/xrandr.log" 2>/dev/null; then
	printf 'a layout naming a disconnected output reached xrandr\n' >&2
	exit 1
fi
helper_369 preview-status missing-outputs >"$work/369-missing-status"
grep -Fq $'preview-failed\tmissing-outputs\tThe previous layout cannot be restored: ' "$work/369-missing-status"
# Discarding an old token never frees the reservation of the current preview.
printf 'missing-outputs\n' >"$state/current"
helper_369 discard some-older-token >"$work/369-discard-other"
grep -Fqx $'result\tdiscarded\tsome-older-token' "$work/369-discard-other"
grep -Fqx 'missing-outputs' "$state/current"
helper_369 discard missing-outputs >"$work/369-discard"
grep -Fqx $'result\tdiscarded\tmissing-outputs' "$work/369-discard"
test ! -e "$state/missing-outputs.active"
test ! -e "$state/current"

# A lock held by a keep or revert still running makes the others wait their
# turn, not fail or act at once; the kernel frees it when the holder exits.
preview_369 locked 30
locked_watchdog=$(watchdog_369 locked)
exec 8>>"$state/display-mutation.lock"
flock 8
(
	sleep 1
	flock -u 8
) &
lock_holder=$!
helper_369 keep locked >"$work/369-locked"
wait "$lock_holder"
exec 8>&-
grep -Fqx $'result\tkept\tlocked' "$work/369-locked"
stop_watchdog_369 "$locked_watchdog"

# Keep remembers the layout, and the next login applies it again, but only with
# exactly the same outputs connected: Keep alone used to last for the session.
kept=$work/state/lyona/display-kept.conf
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview kept-test 5 \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" >/dev/null
env "${settings_env[@]}" DWM_DISPLAY_KEPT_LAYOUT="$kept" \
	"$BASH_BIN" "$SETTINGS_HELPER" keep kept-test >"$work/settings-keep"
grep -Fqx 'result	kept	kept-test' "$work/settings-keep"
test -f "$kept" || {
	printf 'Keep did not remember the layout for the next login\n' >&2
	exit 1
}
[[ $(stat -c %a "$kept") == 600 ]]
grep -Eq '^DP-1 .*--mode 2560x1440' "$kept"
rm -f "$work/xrandr.log"
env "${settings_env[@]}" DWM_DISPLAY_KEPT_LAYOUT="$kept" "$BASH_BIN" "$SETTINGS_HELPER" apply-kept
grep -Fq -- '--output DP-1' "$work/xrandr.log" || {
	printf 'apply-kept did not apply the kept layout\n' >&2
	exit 1
}
rm -f "$work/xrandr.log"
env "${settings_env[@]}" DWM_DISPLAY_KEPT_LAYOUT="$kept" TEST_QUERY="$work/query-single" \
	"$BASH_BIN" "$SETTINGS_HELPER" apply-kept
if grep -Fq -- '--output' "$work/xrandr.log" 2>/dev/null; then
	printf 'apply-kept applied a layout for outputs that are not all connected\n' >&2
	exit 1
fi
# Nothing kept: nothing to do, and no failure.
env "${settings_env[@]}" DWM_DISPLAY_KEPT_LAYOUT="$work/none.conf" "$BASH_BIN" "$SETTINGS_HELPER" apply-kept

env "${settings_env[@]}" TEST_FAIL_DP_NORMAL=1 \
	"$BASH_BIN" "$SETTINGS_HELPER" preview rollback-failure 1 \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" >"$work/settings-timeout-preview"
grep -Fqx 'preview	rollback-failure	1' "$work/settings-timeout-preview"
for _ in {1..30}; do
	env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview-status rollback-failure \
		>"$work/settings-timeout-status"
	grep -Fq $'preview-failed\trollback-failure\t' "$work/settings-timeout-status" && break
	sleep 0.1
done
grep -Fq $'preview-failed\trollback-failure\tAutomatic rollback failed' \
	"$work/settings-timeout-status"
test -f "$work/runtime/dwm-settings-display/rollback-failure.previous"
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" preview-status \
	>"$work/settings-recovered-failure"
grep -Fq $'preview-failed\trollback-failure\tAutomatic rollback failed' \
	"$work/settings-recovered-failure"
if env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" keep rollback-failure unsafe-name \
	2>"$work/settings-failed-keep.err"; then
	printf 'rollback failure saved a stale proposed profile\n' >&2
	exit 1
fi
grep -Fq 'cannot save a named profile after rollback failure' "$work/settings-failed-keep.err"
test ! -e "$work/home/.config/lyona/display-profiles/unsafe-name.conf"
test -f "$work/runtime/dwm-settings-display/rollback-failure.previous"
# shellcheck disable=SC2016 # These patterns intentionally match literal shell source.
claim_line=$(grep -n 'claim=$(claim_preview "$token")' "$SETTINGS_HELPER" | head -n 1 | cut -d: -f1)
# shellcheck disable=SC2016 # These patterns intentionally match literal shell source.
failed_line=$(grep -n '\[\[ -z \$name || ! -f \$failed \]\]' "$SETTINGS_HELPER" | cut -d: -f1)
test "$claim_line" -lt "$failed_line"
env "${settings_env[@]}" "$BASH_BIN" "$SETTINGS_HELPER" revert rollback-failure >/dev/null
test ! -e "$work/runtime/dwm-settings-display/rollback-failure.previous"

rm -f "$work/xrandr.log"
if env "${settings_env[@]}" TEST_FAIL_ROTATE_LEFT=1 \
	"$BASH_BIN" "$SETTINGS_HELPER" preview settings-failure 5 \
	"$spec_hdmi" "$spec_dp1" "$spec_dp2" 2>"$work/settings-failure.err"; then
	printf 'failed display preview reported success\n' >&2
	exit 1
fi
grep -Fq 'previous layout was restored' "$work/settings-failure.err"
grep -Fq -- '--output DP-1 --mode 2560x1440 --rate 60.00 --pos 1920x0 --rotate normal' "$work/xrandr.log"

rm -f "$work/watch-helper.id" "$work/watch-helper.id.owner" \
	"$work/watch-monitor.id" "$work/watch-output"
env "${settings_env[@]}" TEST_WATCH_MONITOR_ID="$work/watch-monitor.id" \
	TEST_SLEEP_BIN="$(command -v sleep)" "$work/watch-owner" "$work/watch-helper.id" \
	"$BASH_BIN" "$SETTINGS_HELPER" watch >"$work/watch-output" &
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
		printf 'display watch process survived direct owner exit: %s\n' "$identity" >&2
		exit 1
	fi
done
watch_test_identities=()

# The watcher itself killed outright, as Quickshell stops one it no longer needs:
# its udevadm monitor is bound to it and must not be left running (S12-09).
rm -f "$work/watch-helper.id" "$work/watch-helper.id.owner" \
	"$work/watch-monitor.id" "$work/watch-output"
env "${settings_env[@]}" TEST_WATCH_MONITOR_ID="$work/watch-monitor.id" \
	TEST_SLEEP_BIN="$(command -v sleep)" "$work/watch-owner" "$work/watch-helper.id" \
	"$BASH_BIN" "$SETTINGS_HELPER" watch >"$work/watch-output" &
watch_test_launcher_pid=$!
for _ in {1..50}; do
	[[ -s $work/watch-helper.id.owner && -s $work/watch-helper.id && -s $work/watch-monitor.id ]] &&
		grep -Fqx changed "$work/watch-output" && break
	sleep 0.05
done
owner_identity=$(<"$work/watch-helper.id.owner")
watch_test_owner_identity=$owner_identity
watch_test_owner_pid=${owner_identity%%:*}
helper_identity=$(<"$work/watch-helper.id")
monitor_identity=$(<"$work/watch-monitor.id")
# For cleanup_test, should this case stop early.
watch_test_identities+=("$helper_identity" "$monitor_identity")
identity_is_live "$monitor_identity"
kill -KILL "${helper_identity%%:*}"
for _ in {1..20}; do
	identity_is_live "$monitor_identity" || break
	sleep 0.05
done
if identity_is_live "$monitor_identity"; then
	printf 'display event monitor survived its killed watcher: %s\n' "$monitor_identity" >&2
	exit 1
fi
kill -KILL "$watch_test_owner_pid" 2>/dev/null || true
wait "$watch_test_owner_pid" 2>/dev/null || true
watch_test_owner_pid=
watch_test_owner_identity=
watch_test_identities=()

sleep_bin=$(command -v sleep)
"$sleep_bin" 0.1 &
dead_owner_pid=$!
dead_owner_start=$(awk '{ line = $0; sub(/^.*\) /, "", line); split(line, fields, " "); print fields[20] }' \
	"/proc/$dead_owner_pid/stat")
wait "$dead_owner_pid"
if env "${settings_env[@]}" TEST_WATCH_MONITOR_ID="$work/dead-owner-monitor.id" \
	TEST_SLEEP_BIN="$sleep_bin" "$BASH_BIN" "$SETTINGS_HELPER" watch \
	"$dead_owner_pid" "$dead_owner_start" >"$work/dead-owner.out" 2>"$work/dead-owner.err"; then
	printf 'display watch accepted an owner that exited before helper startup\n' >&2
	exit 1
fi
grep -Fq 'display watch owner is unavailable' "$work/dead-owner.err"
[[ ! -e $work/dead-owner-monitor.id ]]

test_owner_start=$(awk '{ line = $0; sub(/^.*\) /, "", line); split(line, fields, " "); print fields[20] }' \
	"/proc/$$/stat")
if env "${settings_env[@]}" TEST_WATCH_MONITOR_EXIT=1 \
	"$BASH_BIN" "$SETTINGS_HELPER" watch "$$" "$test_owner_start" \
	>"$work/monitor-exit.out" 2>"$work/monitor-exit.err"; then
	printf 'display watch accepted an event monitor that exited unexpectedly\n' >&2
	exit 1
fi

# The Xorg logs it reads (Sync Sprint 16 R16-13): run as the user, the system
# log and a rootless server's own log; as root, the system log alone, so a user
# cannot choose what the privileged setup writes.
helper_fn=$(awk '/^xorg_log_candidates\(\) \{$/ { f = 1 } f { print } f && /^}$/ { exit }' "$HELPER")
[ -n "$helper_fn" ] || {
	printf '%s\n' 'xorg_log_candidates is missing from dwm-display-setup' >&2
	exit 1
}
logs=$(HOME=/home/someone bash -c "$helper_fn
xorg_log_candidates 0")
[ "$logs" = "$(printf '/var/log/Xorg.0.log\n/home/someone/.local/share/xorg/Xorg.0.log')" ] || {
	printf 'the user-run log list is: %s\n' "$logs" >&2
	exit 1
}
# As root: EUID is read-only, so the check is made with a stand-in for it.
logs=$(HOME=/home/someone bash -c "${helper_fn//EUID/FAKE_EUID}
FAKE_EUID=0
xorg_log_candidates 0")
[ "$logs" = /var/log/Xorg.0.log ] || {
	printf 'the root-run log list is: %s\n' "$logs" >&2
	exit 1
}

printf '%s\n' 'Display detection, Xorg generation, anti-tearing policy, preview, install, and rollback: PASS'
