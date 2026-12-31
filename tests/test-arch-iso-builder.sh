#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
# The install medium is x86_64's (packages.x86_64): its map, whatever the
# host is (ARM1-05).
export ARCH=x86_64
make_workspace

# shellcheck source=scripts/dwm-utils.sh
# shellcheck disable=SC1091
source "$repo/scripts/dwm-utils.sh"
# shellcheck source=scripts/dwm-packages.sh
# shellcheck disable=SC1091
source "$repo/scripts/dwm-packages.sh"

# The image carries what the live medium runs, not the desktop, which the new
# system downloads itself (#229).
mapfile -t expected < <(dwm_packages arch iso | awk 'NF' | sort -u)
mapfile -t actual < <(awk 'NF' "$repo/archiso/packages.x86_64" | sort -u)

if [[ "${expected[*]}" != "${actual[*]}" ]]; then
	printf 'archiso/packages.x86_64 is out of sync with the arch:iso package map.\n' >&2
	printf 'Regenerate with:\n' >&2
	printf '  source scripts/dwm-packages.sh && dwm_packages arch iso | sort -u > archiso/packages.x86_64\n' >&2
	exit 1
fi
# Every package the image install puts on the new system comes from install.sh's
# own profile, never from the live medium.
for package in quickshell xorg-server picom; do
	if grep -Fqx "$package" "$repo/archiso/packages.x86_64"; then
		printf 'archiso/packages.x86_64 carries the desktop package %s again.\n' "$package" >&2
		exit 1
	fi
done

bash -n "$repo/archiso/airootfs/root/lyona-postinstall.sh"
[[ -x "$repo/archiso/airootfs/root/lyona-postinstall.sh" ]]

bash -n "$repo/archiso/airootfs/root/lyona-install.sh"
bash -n "$repo/archiso/airootfs/root/lyona-wifi.sh"
[[ -x "$repo/archiso/airootfs/root/lyona-install.sh" ]]

postinstall="$repo/archiso/airootfs/root/lyona-postinstall.sh"

# shellcheck disable=SC2016 # the literal shell source text is what we look for

# UPDATE-001: the live medium's own build commit must reach the target
# install, not "unknown" -- carried through /etc/lyona-iso-release, since
# `su -` starts a login shell that resets the environment before install.sh
# runs.
grep -Fq 'awk -F= '"'"'$1 == "LYONA_ISO_COMMIT" { print $2; exit }'"'"' /etc/lyona-iso-release' \
	"$postinstall" || {
		printf 'lyona-postinstall.sh does not read the live medium build commit.\n' >&2
		exit 1
	}
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq 'install -Dm644 /etc/lyona-iso-release "$TARGET/etc/lyona-iso-release"' \
	"$postinstall" || {
		printf 'lyona-postinstall.sh does not carry /etc/lyona-iso-release onto the target.\n' >&2
		exit 1
	}
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq 'env LYONA_SOURCE=iso LYONA_COMMIT=$iso_commit ./install.sh --non-interactive --profile full' \
	"$postinstall" || {
		printf 'lyona-postinstall.sh does not pass LYONA_SOURCE/LYONA_COMMIT into install.sh.\n' >&2
		exit 1
	}
# #569: lyona-upgrade-all, built by install.sh, replaced Topgrade, so the
# postinstall neither builds Topgrade nor tells install.sh to skip it.
if grep -Eq 'install_topgrade|install-topgrade|--skip-topgrade' "$postinstall"; then
	printf 'lyona-postinstall.sh still builds or skips Topgrade, which lyona-upgrade-all replaced.\n' >&2
	exit 1
fi

# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq 'install -Dm755 "$REPO_SRC/scripts/lyona-cachyos" "$TARGET$CACHYOS_HELPER"' \
	"$postinstall" || {
		printf 'lyona-postinstall.sh does not install the CachyOS helper into the target.\n' >&2
		exit 1
	}
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq '"$CACHYOS_HELPER" add-repos' "$postinstall" || {
	printf 'lyona-postinstall.sh does not add the CachyOS repositories.\n' >&2
	exit 1
}
# shellcheck disable=SC2016 # the literal shell source text is what we look for
# The image boots linux-cachyos by default. archinstall installs it (#246); the
# postinstall adds it only when archinstall had to install the stock kernel.
grep -Fq '"$CACHYOS_HELPER" install-kernel --make-default "$CACHYOS_KERNEL"' "$postinstall" || {
	printf 'lyona-postinstall.sh does not install the CachyOS kernel.\n' >&2
	exit 1
}

# The repositories go on before archinstall runs, so pacstrap fetches the
# optimized packages once instead of installing Arch builds and replacing them.
installer="$repo/archiso/airootfs/root/lyona-install.sh"
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq '"$CACHYOS_HELPER" add-repos --no-upgrade --baseline' "$installer" || {
	printf 'lyona-install.sh does not add the CachyOS repositories before archinstall.\n' >&2
	exit 1
}
setup_line=$(grep -n 'setup_cachyos_repositories$' "$installer" | tail -1 | cut -d: -f1)
archinstall_line=$(grep -n '^	run_archinstall$' "$installer" | tail -1 | cut -d: -f1)
[[ -n $setup_line && -n $archinstall_line && $setup_line -lt $archinstall_line ]] || {
	printf 'the CachyOS repository step must run before archinstall.\n' >&2
	exit 1
}
for package in cachyos-keyring cachyos-mirrorlist cachyos-v3-mirrorlist; do
	grep -Fq "$package" "$installer" || {
		printf 'lyona-install.sh does not carry %s onto the installed system.\n' \
			"$package" >&2
		exit 1
	}
done
# A pacman.conf that Includes a missing file fails to parse, so the
# mirrorlists must reach the target even if the package has not landed yet.
grep -Fq 'cachyos*-mirrorlist' "$postinstall" || {
	printf 'lyona-postinstall.sh does not carry the CachyOS mirrorlists onto the target.\n' >&2
	exit 1
}
grep -Fq 'pacman-key --populate cachyos' "$postinstall" || {
	printf 'lyona-postinstall.sh does not populate the target CachyOS keyring.\n' >&2
	exit 1
}

# #246: one CachyOS kernel, no LTS, no microcode step, no grub-mkconfig of its
# own (the GRUB theme step in install.sh regenerates grub.cfg, once, after
# every kernel, microcode and driver change).
grep -Fxq 'export CACHYOS_KERNEL=linux-cachyos' "$postinstall" || {
	printf 'lyona-postinstall.sh does not name linux-cachyos as its one kernel.\n' >&2
	exit 1
}
if grep -nE 'linux-cachyos-lts|install_microcode|grub-mkconfig' "$postinstall" | grep -v ':[[:space:]]*#' | grep . >/dev/null; then
	printf 'lyona-postinstall.sh still installs the LTS kernel or microcode, or runs grub-mkconfig:\n%s\n' \
		"$(grep -nE 'linux-cachyos-lts|install_microcode|grub-mkconfig' "$postinstall" | grep -v ':[[:space:]]*#')" >&2
	exit 1
fi
# The fallback initramfs: a preset that builds it is changed, and its image removed.
fallback_root=$work/fallback-target
mkdir -p "$fallback_root/etc/mkinitcpio.d" "$fallback_root/boot"
printf "ALL_kver='/boot/vmlinuz-linux-cachyos'\nPRESETS=('default' 'fallback')\ndefault_image=x\n" \
	>"$fallback_root/etc/mkinitcpio.d/linux-cachyos.preset"
printf "PRESETS=('default')\n" >"$fallback_root/etc/mkinitcpio.d/linux.preset"
: >"$fallback_root/boot/initramfs-linux-cachyos.img"
: >"$fallback_root/boot/initramfs-linux-cachyos-fallback.img"
sed -n '/^drop_fallback_initramfs() {$/,/^}$/p' "$postinstall" >"$work/drop-fallback.sh"
# shellcheck disable=SC2016 # expanded by the inner bash
TARGET=$fallback_root bash -c '. "$1"; drop_fallback_initramfs' _ "$work/drop-fallback.sh" >/dev/null
grep -Fxq "PRESETS=('default')" "$fallback_root/etc/mkinitcpio.d/linux-cachyos.preset" &&
	grep -Fxq "ALL_kver='/boot/vmlinuz-linux-cachyos'" "$fallback_root/etc/mkinitcpio.d/linux-cachyos.preset" &&
	[[ -f $fallback_root/boot/initramfs-linux-cachyos.img && ! -e $fallback_root/boot/initramfs-linux-cachyos-fallback.img ]] || {
		printf 'drop_fallback_initramfs did not leave only the default initramfs.\n' >&2
		exit 1
	}

# The image's last system settings (#625): one script for the install medium and
# the Raspberry Pi image, against a systemctl stub that logs its calls and knows
# STUB_UNITS. The Bluetooth and printing units are install.sh's
# (test-install-summary.sh).
finish=$repo/scripts/lyona-image-finish.sh
# shellcheck disable=SC2016 # the literal text in the scripts
{
	grep -Fxq 'arch-chroot "$TARGET" bash -s <"$REPO_SRC/scripts/lyona-image-finish.sh"' "$postinstall" &&
		grep -Fxq 'arch-chroot "$root" bash -s <"$repo_dir/scripts/lyona-image-finish.sh"' \
			"$repo/scripts/build-lyona-rpi-image.sh"
} || fail 'the install medium and the Raspberry Pi image do not both run lyona-image-finish.sh'
sessions=$work/sessions
mkdir -p "$work/services-bin" "$sessions/xsessions" "$sessions/wayland-sessions"
cat >"$work/services-bin/systemctl" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >>"$SERVICES_LOG"
if [ "$1" = -q ] && [ "$2" = list-unit-files ]; then
	for unit in $STUB_UNITS; do [ "$unit" = "$3" ] && exit 0; done
	exit 1
fi
[ "$2" != power-profiles-daemon.service ] || exit 1
exit 0
STUB
chmod +x "$work/services-bin/systemctl"
finish_case() { # UNITS: prints the systemctl enable and set-default calls
	: >"$work/services.log"
	: >"$sessions/xsessions/dwm.desktop"
	: >"$sessions/xsessions/xfce.desktop"
	: >"$sessions/wayland-sessions/other.desktop"
	sed "s|/usr/share/|$sessions/|" "$finish" |
		PATH="$work/services-bin:$PATH" SERVICES_LOG="$work/services.log" STUB_UNITS="$1" bash -s ||
		fail 'lyona-image-finish.sh failed'
	grep -v '^-q ' "$work/services.log"
}
[[ $(finish_case lightdm.service) == $'enable lightdm.service\nenable power-profiles-daemon.service\nset-default graphical.target' ]] ||
	fail "lyona-image-finish.sh ran: $(cat "$work/services.log")"
[[ $(cd "$sessions" && find . -type f) == ./xsessions/dwm.desktop ]] ||
	fail "lyona-image-finish.sh left the sessions: $(find "$sessions" -type f)"
calls=$(finish_case '') || fail 'lyona-image-finish.sh failed without LightDM'
[[ $calls == *'set-default graphical.target'* && $calls != *lightdm* ]] ||
	fail 'lyona-image-finish.sh enables a LightDM that is not installed'

step_total=$(awk '/^set_total_steps /{print $2; exit}' "$postinstall")
# Every step, also any that runs as `if ! run_logged` (Sync Sprint 16 R16-29).
step_calls=$(grep -cE '^(if ! )?run_logged ' "$postinstall")
[[ $step_total == "$step_calls" ]] || {
	printf 'lyona-postinstall.sh reports %s steps but runs %s.\n' "$step_total" "$step_calls" >&2
	exit 1
}

cachyos_step=$(grep -n '^run_logged "Checking the kernel..." install_cachyos_kernel$' "$postinstall" | cut -d: -f1)
gpu_step=$(grep -n '^run_logged "Installing GPU drivers' "$postinstall" | cut -d: -f1)
[[ -n $cachyos_step && -n $gpu_step && $cachyos_step -lt $gpu_step ]] || {
	printf 'the CachyOS kernel must be installed before the GPU drivers so DKMS builds for it.\n' >&2
	exit 1
}

# shellcheck disable=SC2016 # the literal shell source text is what we look for
if ! grep -Fq 'mapfile -t driver < <(dwm_packages arch gpu-nvidia-dkms)' "$postinstall" ||
	! grep -Fq '"${driver[@]}" "${headers[@]}"' "$postinstall"; then
	printf 'lyona-postinstall.sh does not build the NVIDIA driver for every installed kernel.\n' >&2
	exit 1
fi

# Sync Sprint 12 S12-15: the postinstall takes its package names from the shared
# map, like every other installer. Each profile it uses must be in the map and
# used, and no pacman line may name one of its packages directly.
pacman_lines=$(grep -E 'pacman -(S|Qq)' "$postinstall")
for profile in gpu-nvidia gpu-nvidia-dkms gpu-amd gpu-intel network vm-guest boot-splash; do
	mapfile -t profile_packages < <(dwm_packages arch "$profile")
	((${#profile_packages[@]} > 0)) || {
		printf 'the package map has no arch:%s profile.\n' "$profile" >&2
		exit 1
	}
	grep -Fq "dwm_packages arch $profile" "$postinstall" || {
		printf 'lyona-postinstall.sh does not use the arch:%s profile.\n' "$profile" >&2
		exit 1
	}
	for package in "${profile_packages[@]}"; do
		if grep -Eq "(^|[[:space:]])$package([[:space:]]|\$|$)" <<<"$pacman_lines"; then
			printf 'lyona-postinstall.sh names %s directly; use dwm_packages arch %s.\n' \
				"$package" "$profile" >&2
			exit 1
		fi
	done
done

# nvidia-open supports Turing and newer only; an older card (device ID below
# 0x1e00) keeps nouveau rather than getting a driver that cannot load. The
# check is shared by the installer and the postinstall (S12-15, S12-17); run it
# against a fake lspci.
nvidia_lib=$repo/archiso/airootfs/root/lyona-nvidia.sh
# Sourced by lyona-install.sh, which the cases below source as a library.
export LYONA_WIFI_LIB=$repo/archiso/airootfs/root/lyona-wifi.sh
grep -Fqx 'source /root/lyona-nvidia.sh' "$postinstall" ||
	fail 'lyona-postinstall.sh does not source lyona-nvidia.sh'
mkdir -p "$work/nvidia-bin"
cat >"$work/nvidia-bin/lspci" <<'SCRIPT'
#!/bin/sh
# Plain lspci: one NVIDIA VGA line when FAKE_NVIDIA_IDS is set, else Intel.
# lspci -n -mm -d 10de::0300: one line per FAKE_NVIDIA_IDS entry.
if [ "$#" = 0 ]; then
	if [ -n "$FAKE_NVIDIA_IDS" ]; then
		printf '01:00.0 VGA compatible controller: NVIDIA Corporation Device\n'
	else
		printf '00:02.0 VGA compatible controller: Intel Corporation Device\n'
	fi
	exit 0
fi
case "$*" in
'-n -mm -d 10de::0300') ids=$FAKE_NVIDIA_IDS ;;
'-n -mm -d 10de::0302') ids=${FAKE_NVIDIA_3D_IDS:-} ;;
'-n -mm -d 10de::0380') ids=${FAKE_NVIDIA_DISPLAY_IDS:-} ;;
*) exit 9 ;;
esac
for id in $ids; do
	printf '01:00.0 "0300" "10de" "%s" -ra1 "1458" "3717"\n' "$id"
done
SCRIPT
# gum choose answers FAKE_GUM_CHOICE; an empty one is the prompt dismissed.
cat >"$work/nvidia-bin/gum" <<'SCRIPT'
#!/bin/sh
[ "$1" = choose ] || exit 0
[ -n "$FAKE_GUM_CHOICE" ] || exit 1
printf '%s\n' "$FAKE_GUM_CHOICE"
SCRIPT
chmod +x "$work/nvidia-bin/lspci" "$work/nvidia-bin/gum"
# The branch for this machine's card, from the device table (Sync Sprint 14).
export LYONA_NVIDIA_TABLE=$repo/config/nvidia-legacy-gpus.tsv
gpu_branch_case() { # WANT DEVICE-IDS...
	local want=$1 got
	shift
	got=$(FAKE_NVIDIA_IDS="$*" PATH="$work/nvidia-bin:$PATH" \
		bash -c '. "$1"; nvidia_gpu_branch || printf "none\n"' sh "$nvidia_lib")
	[[ $got == "$want" ]] || fail "nvidia_gpu_branch for '$*' gave '$got', expected '$want'"
}
gpu_branch_case 'open 1e07' 1e07        # RTX 2080 Ti, Turing
gpu_branch_case 'open 2684' 2684        # RTX 4090, Ada
gpu_branch_case '580xx 1b80' 1b80       # GTX 1080, Pascal
gpu_branch_case '580xx 1d81' 1d81       # Titan V, Volta
gpu_branch_case '580xx 1380' 1380       # GTX 750 Ti, Maxwell
gpu_branch_case '470xx 0fc6' 0fc6       # GTX 650, Kepler
gpu_branch_case 'unsupported 06c0' 06c0 # GTX 480, Fermi
gpu_branch_case 'unsupported 1b80' 2684 1b80
gpu_branch_case 'unsupported 1b80' 1b80 2684
gpu_branch_case 'unsupported 0fc6' 1b80 0fc6
gpu_branch_case 'unsupported 0fc6' 0fc6 1b80
gpu_branch_case 'unsupported 06c0' 2684 06c0 0fc6
gpu_branch_case 'unsupported 06c0' 06c0 2684
gpu_branch_case 'open 1e07' 1E07 2684
gpu_branch_case '580xx 1b80' 1B80 1380
gpu_branch_case '470xx 0fc6' 0FC6 0fc6
gpu_branch_case 'open 2684' invalid 2684
FAKE_NVIDIA_3D_IDS=0fc6 gpu_branch_case 'unsupported 0fc6' 2684
FAKE_NVIDIA_DISPLAY_IDS=06c0 gpu_branch_case 'unsupported 06c0' 1b80
FAKE_NVIDIA_3D_IDS=1B80 gpu_branch_case '580xx 1b80'
FAKE_NVIDIA_DISPLAY_IDS=2684 gpu_branch_case 'open 2684'
gpu_branch_case none # no device ID read

# One image for every GPU (D-17a, S12-17): the installer recommends the
# proprietary driver the card needs, nvidia-open or a legacy one (Sprint 14),
# keeps nouveau without asking when no packaged driver supports the card, and
# its summary says which.
ask_nvidia_case() { # WANT-OPT-IN WANT-SUMMARY GUM-CHOICE DEVICE-IDS...
	local want=$1 summary=$2 choice=$3 got
	shift 3
	got=$(FAKE_NVIDIA_IDS="$*" FAKE_GUM_CHOICE="$choice" PATH="$work/nvidia-bin:$PATH" \
		LYONA_INSTALL_LIB=1 LYONA_UI_LIB="$repo/archiso/airootfs/root/lyona-ui.sh" \
		LYONA_NVIDIA_LIB="$nvidia_lib" \
		bash -c '. "$1"; ask_nvidia; printf "%s|%s" "$NVIDIA_OPT_IN" "$(nvidia_summary)"' \
		sh "$repo/archiso/airootfs/root/lyona-install.sh")
	[[ $got == "$want|$summary" ]] ||
		fail "ask_nvidia for '$*' answering '$choice' gave '$got', expected '$want|$summary'"
}
ask_nvidia_case 0 'not needed (no NVIDIA GPU detected)' ''
ask_nvidia_case 1 'proprietary (recommended)' 'nvidia (proprietary, recommended)' 2684
ask_nvidia_case 0 nouveau 'nouveau (open-source)' 2684
# A dismissed prompt aborts the wizard, like every other prompt, so no
# proprietary opt-in ever reaches the postinstall.
dismissed_status=0
dismissed=$(FAKE_NVIDIA_IDS=2684 FAKE_GUM_CHOICE='' PATH="$work/nvidia-bin:$PATH" \
	LYONA_INSTALL_LIB=1 LYONA_UI_LIB="$repo/archiso/airootfs/root/lyona-ui.sh" \
	LYONA_NVIDIA_LIB="$nvidia_lib" \
	bash -c '. "$1"; ask_nvidia; printf "%s" "$NVIDIA_OPT_IN"' \
	sh "$repo/archiso/airootfs/root/lyona-install.sh" 2>/dev/null) || dismissed_status=$?
[[ $dismissed_status != 0 && $dismissed != 1 ]] ||
	fail "a dismissed NVIDIA prompt did not abort (status $dismissed_status, opt-in '$dismissed')"
# An older card is offered its legacy driver.
ask_nvidia_case 1 'proprietary 580xx legacy driver (from CachyOS, or built from the AUR)' \
	'nvidia 580xx (proprietary legacy driver, recommended)' 1b80
# No prompt for a card no packaged driver supports: the answer is never read.
ask_nvidia_case 0 'nouveau (no packaged NVIDIA driver supports this GPU)' \
	'nvidia (proprietary, recommended)' 06c0

# The X server (#599): XLibre on x86_64 without asking, Xorg when chosen under
# "Change an answer...", with the proprietary NVIDIA driver, and on aarch64,
# whatever was chosen; the summary says which.
x_server_case() { # WANT-SERVER WANT-SUMMARY MACHINE NVIDIA-OPT-IN [GUM-CHOICE: asked]
	local want=$1 summary=$2 machine=$3 nvidia=$4 asked=${5+yes} choice=${5:-} got
	got=$(FAKE_GUM_CHOICE="$choice" PATH="$work/nvidia-bin:$PATH" ARCH="$machine" \
		LYONA_INSTALL_LIB=1 LYONA_UI_LIB="$repo/archiso/airootfs/root/lyona-ui.sh" \
		LYONA_NVIDIA_LIB="$nvidia_lib" \
		bash -c '. "$1"; NVIDIA_OPT_IN=$2; [[ -z $3 ]] || ask_x_server; printf "%s|%s" "$(x_server)" "$(x_server_summary)"' \
		sh "$repo/archiso/airootfs/root/lyona-install.sh" "$nvidia" "$asked")
	[[ $got == "$want|$summary" ]] ||
		fail "the X server on $machine (NVIDIA opt-in $nvidia, answer '$choice') gave '$got', expected '$want|$summary'"
}
x_server_case xlibre 'XLibre (recommended)' x86_64 0
x_server_case xorg Xorg x86_64 0 Xorg
x_server_case xlibre 'XLibre (recommended)' x86_64 0 'XLibre (recommended)'
# A dismissed prompt keeps the answer there was.
x_server_case xlibre 'XLibre (recommended)' x86_64 0 ''
x_server_case xorg 'Xorg (with the proprietary NVIDIA driver)' x86_64 1
x_server_case xorg 'Xorg (with the proprietary NVIDIA driver)' x86_64 1 OK
x_server_case xorg 'Xorg (XLibre has no aarch64 packages)' aarch64 0
# The answer reaches the postinstall.
# shellcheck disable=SC2016 # the literal text in the wizard
grep -Fq 'LYONA_X_SERVER=$(x_server)' "$repo/archiso/airootfs/root/lyona-install.sh" ||
	fail 'the wizard does not pass the X server to the postinstall'

awk '
	/^\[multilib\]$/ { found = 1; next }
	found && /^Include = \/etc\/pacman.d\/mirrorlist$/ { ok = 1 }
	END { exit !ok }
' "$repo/archiso/pacman.conf" || {
	printf 'archiso/pacman.conf does not enable [multilib] for the installed system.\n' >&2
	exit 1
}

installer_bin="$work/installer-bin"
mkdir -p "$installer_bin"
cat >"$installer_bin/blockdev" <<'EOF'
#!/bin/sh
printf '%s\n' 68719476736
EOF
cat >"$installer_bin/openssl" <<'EOF'
#!/bin/sh
printf '%s\n' '$6$stub$hash'
EOF
chmod +x "$installer_bin/blockdev" "$installer_bin/openssl"

generate_installer_configs() {
	local encrypt=$1 out_dir=$2 firmware=${3:-uefi}
	mkdir -p "$out_dir"
	PATH="$installer_bin:$PATH" \
		LYONA_INSTALL_LIB=1 FIRMWARE="$firmware" \
		LYONA_UI_LIB="$repo/archiso/airootfs/root/lyona-ui.sh" \
		LYONA_NVIDIA_LIB="$repo/archiso/airootfs/root/lyona-nvidia.sh" \
		ENCRYPT="$encrypt" OUT_DIR="$out_dir" \
		TEST_CACHYOS_PACKAGES="${cachyos_packages:-}" \
		bash -c '
			source "$1"
			DISK=/dev/sda
			CACHYOS_PACKAGES=$TEST_CACHYOS_PACKAGES
			FILESYSTEM=btrfs
			HOSTNAME=lyona
			USERNAME=tester
			PASSWORD=secret
			KEYMAP=us
			TIMEZONE=UTC
			ENCRYPTION_PASSWORD=luks-secret
			generate_configs
			cp "$CONFIG_JSON" "$OUT_DIR/config.json"
			cp "$CREDS_JSON" "$OUT_DIR/creds.json"
			rm -rf "$WORK_DIR"
		' sh "$repo/archiso/airootfs/root/lyona-install.sh"
}

for case in uefi:0 uefi:1 bios:0 bios:1; do
	firmware=${case%%:*}
	encrypt=${case#*:}
	config_dir="$work/installer-config-$firmware-$encrypt"
	cachyos_packages='"cachyos-keyring", "cachyos-mirrorlist"' \
		generate_installer_configs "$encrypt" "$config_dir" "$firmware"

	python3 -m json.tool "$config_dir/config.json" >/dev/null || {
		printf 'lyona-install generated invalid archinstall JSON (ENCRYPT=%s).\n' "$encrypt" >&2
		cat "$config_dir/config.json" >&2
		exit 1
	}
	python3 -m json.tool "$config_dir/creds.json" >/dev/null || {
		printf 'lyona-install generated invalid credentials JSON (ENCRYPT=%s).\n' "$encrypt" >&2
		exit 1
	}

	python3 - "$config_dir/config.json" "$encrypt" "$firmware" <<'EOF' || exit 1
import json
import sys

config = json.load(open(sys.argv[1]))
encrypt = sys.argv[2] == "1"
firmware = sys.argv[3]
# GRUB on both firmware types (#235), in the fallback path on UEFI, which
# firmware that ignores boot entries (Apple's among it) still boots.
bootloader = config["bootloader_config"]
if bootloader.get("bootloader") != "Grub" or bootloader.get("removable") is not True:
	print(f"the bootloader is not GRUB in the fallback path: {bootloader}", file=sys.stderr)
	sys.exit(1)
partitions = config["disk_config"]["device_modifications"][0]["partitions"]
boot = next(p for p in partitions if p["mountpoint"] == "/boot")
root = next(p for p in partitions if p["mountpoint"] == "/")
expected = ("fat32", ["boot", "esp"]) if firmware == "uefi" else ("ext4", ["boot"])
if (boot["fs_type"], boot["flags"]) != expected:
	print(f"{firmware}: /boot is {boot['fs_type']} {boot['flags']}, not {expected}", file=sys.stderr)
	sys.exit(1)
disk_encryption = config["disk_config"].get("disk_encryption")
if encrypt and disk_encryption["partitions"] != [root["obj_id"]]:
	print("only the root partition may be encrypted: GRUB reads /boot", file=sys.stderr)
	sys.exit(1)
# archinstall 4.5 still reads these top-level forms, but only as backwards
# compatibility; the config uses the current ones.
for deprecated in ("disk_encryption", "audio_config", "debug", "offline", "no_pkg_lookups"):
	if deprecated in config:
		print(f"archinstall config uses the deprecated top-level {deprecated!r}", file=sys.stderr)
		sys.exit(1)
if config.get("app_config", {}).get("audio_config", {}).get("audio") != "pipewire":
	print(f"the audio server is not PipeWire: {config.get('app_config')}", file=sys.stderr)
	sys.exit(1)
repos = config.get("mirror_config", {}).get("optional_repositories", [])
if "multilib" not in repos:
	print("archinstall config does not request the multilib repository", file=sys.stderr)
	sys.exit(1)
mirror_config = config["mirror_config"]
if mirror_config.get("mirror_regions") or mirror_config.get("custom_servers"):
	print("archinstall config must not override the live mirrorlist", file=sys.stderr)
	sys.exit(1)
# #249: the new system downloads 10 packages at a time, as the medium does.
if config.get("pacman_config", {}).get("parallel_downloads") != 10:
	print(f"parallel_downloads is not 10: {config.get('pacman_config')}", file=sys.stderr)
	sys.exit(1)
if encrypt != (disk_encryption is not None):
	print("disk_encryption does not follow the ENCRYPT selection", file=sys.stderr)
	sys.exit(1)
if "cachyos-keyring" not in config.get("packages", []):
	print("the CachyOS packages did not reach the archinstall config", file=sys.stderr)
	sys.exit(1)
# #246: with the CachyOS repositories, its kernel alone, from archinstall.
if config.get("kernels") != ["linux-cachyos"]:
	print(f"the kernels are not linux-cachyos alone: {config.get('kernels')}", file=sys.stderr)
	sys.exit(1)
EOF
done

# Without the CachyOS repositories: the stock kernel alone.
cachyos_packages='' generate_installer_configs 0 "$work/installer-config-no-cachyos" uefi
python3 -c 'import json, sys
kernels = json.load(open(sys.argv[1])).get("kernels")
sys.exit(0 if kernels == ["linux"] else f"without CachyOS the kernels are {kernels}, not linux alone")' \
	"$work/installer-config-no-cachyos/config.json"

bash -n "$repo/scripts/build-lyona-arch-iso.sh"

"$repo/scripts/build-lyona-arch-iso.sh" --help >"$work/help.out"
grep -Fq 'Usage: sudo scripts/build-lyona-arch-iso.sh' "$work/help.out"
grep -Fq -- '--version VERSION' "$work/help.out"
grep -Fq -- '--profile-only' "$work/help.out"

set +e
"$repo/scripts/build-lyona-arch-iso.sh" --bogus-flag >"$work/bogus.out" 2>&1
bogus_status=$?
set -e
if [[ $bogus_status -eq 0 ]]; then
	printf 'build-lyona-arch-iso.sh accepted an unknown flag.\n' >&2
	exit 1
fi

expect_failure() {
	local label=$1 expected_text=$2 status
	shift 2
	set +e
	"$@" >"$work/fail.out" 2>&1
	status=$?
	set -e
	if [[ $status -eq 0 ]]; then
		printf 'build-lyona-arch-iso.sh accepted %s.\n' "$label" >&2
		exit 1
	fi
	grep -Fq -- "$expected_text" "$work/fail.out" || {
		printf 'build-lyona-arch-iso.sh did not report %s.\n' "$label" >&2
		cat "$work/fail.out" >&2
		exit 1
	}
}

expect_failure 'a malformed version' 'version must look like' \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version 1.2.3.4
expect_failure 'a non-numeric version' 'version must look like' \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version latest
expect_failure 'a valueless --version' 'requires a value' \
	"$repo/scripts/build-lyona-arch-iso.sh" --version

config_version=$(
	awk -F= '
		$1 ~ /^[[:space:]]*VERSION[[:space:]]*$/ {
			gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
			print $2
			exit
		}
	' "$repo/config.mk"
)
[[ -n $config_version ]] || {
	printf 'could not read VERSION from config.mk.\n' >&2
	exit 1
}

releng="$work/releng"
mkdir -p "$releng/airootfs/root" "$releng/airootfs/etc/mkinitcpio.conf.d" \
	"$releng/airootfs/etc/systemd/system/getty@tty1.service.d"
# tty1's autologin and the message of the day, as releng ships them.
cat >"$releng/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/usr/bin/agetty --noreset --noclear --autologin root - ${TERM}
EOF
printf 'To install Arch Linux follow the installation guide:\n' >"$releng/airootfs/etc/motd"
# The HOOKS line as releng ships it. The splash needs plymouth inserted into
# it, so the shape the builder patches is pinned here.
cat >"$releng/airootfs/etc/mkinitcpio.conf.d/archiso.conf" <<'EOF'
HOOKS=(base udev microcode modconf kms memdisk archiso archiso_loop_mnt archiso_pxe_common archiso_pxe_nbd archiso_pxe_http archiso_pxe_nfs block filesystems keyboard)
COMPRESSION="xz"
COMPRESSION_OPTIONS=(-9e)
EOF
cat >"$releng/profiledef.sh" <<'EOF'
#!/usr/bin/env bash
iso_name="archlinux"
iso_label="ARCH_$(date +%Y%m)"
iso_publisher="Arch Linux <https://archlinux.org>"
iso_application="Arch Linux Live/Rescue CD"
iso_version="$(date +%Y.%m.%d)"
install_dir="arch"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86,arm64' '-b' '1M' '-Xdict-size' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
)
EOF
printf 'base\n' >"$releng/packages.x86_64"
printf '[options]\n' >"$releng/pacman.conf"

mkdir -p "$releng/efiboot/loader/entries" "$releng/syslinux"
# The boot-menu shapes the builder patches, as releng ships them.
cat >"$releng/efiboot/loader/loader.conf" <<'EOF'
timeout 15
default 01-archiso-linux.conf
beep on
EOF
cat >"$releng/syslinux/archiso_head.cfg" <<'EOF'
SERIAL 0 115200
UI vesamenu.c32
MENU TITLE Arch Linux
MENU CLEAR
EOF
cat >"$releng/syslinux/archiso_sys.cfg" <<'EOF'
INCLUDE archiso_head.cfg

DEFAULT arch
TIMEOUT 150

INCLUDE archiso_sys-linux.cfg
EOF
cat >"$releng/efiboot/loader/entries/01-archiso-linux.conf" <<'EOF'
title    Arch Linux install medium (%ARCH%, UEFI)
sort-key 01
linux    /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
initrd   /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID%
EOF
cat >"$releng/efiboot/loader/entries/02-archiso-speech-linux.conf" <<'EOF'
title    Arch Linux install medium (%ARCH%, UEFI) with speech
sort-key 02
linux    /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
initrd   /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on
EOF
cat >"$releng/syslinux/archiso_sys-linux.cfg" <<'EOF'
LABEL arch
MENU LABEL Arch Linux install medium (%ARCH%, BIOS)
LINUX /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
INITRD /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID%

LABEL archspeech
MENU LABEL Arch Linux install medium (%ARCH%, BIOS) with ^speech
LINUX /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
INITRD /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on
EOF

LYONA_RELENG_DIR="$releng" \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --output "$work/staged" \
	>"$work/profile.out" 2>&1

profiledef="$work/staged/profile/profiledef.sh"
# Mirrors the volume-label rule in build-lyona-arch-iso.sh: an ISO9660 volume
# identifier admits only A-Z, 0-9 and _, so a pre-release suffix loses its
# punctuation -- 2026.08.0-beta.1 becomes LYONA_2026_08_0_BETA1.
expected_label="LYONA_${config_version%%-*}"
expected_label="${expected_label//./_}"
if [[ $config_version == *-* ]]; then
	config_prerelease=${config_version#*-}
	expected_label="${expected_label}_${config_prerelease//./}"
fi
expected_label=${expected_label^^}
grep -Fqx 'iso_name="lyona"' "$profiledef" || {
	printf 'staged profiledef.sh does not set iso_name to lyona.\n' >&2
	exit 1
}
# Without mksquashfs's duplicate check, which can stop the build (squashfs-tools
# #361), and with releng's other options as they were.
grep -Fqx "airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86,arm64' '-b' '1M' '-Xdict-size' '1M' '-no-duplicates')" \
	"$profiledef" || {
		printf 'staged profiledef.sh does not turn off the duplicate check:\n' >&2
		grep '^airootfs_image_tool_options' "$profiledef" >&2
		exit 1
	}
grep -Fqx "iso_version=\"$config_version\"" "$profiledef" || {
	printf 'staged profiledef.sh does not set iso_version to %s.\n' "$config_version" >&2
	exit 1
}
grep -Fqx "iso_label=\"$expected_label\"" "$profiledef" || {
	printf 'staged profiledef.sh does not set iso_label to %s.\n' "$expected_label" >&2
	exit 1
}
grep -Fq "lyona $config_version Arch Linux install medium" "$profiledef" || {
	printf 'staged profiledef.sh does not version iso_application.\n' >&2
	exit 1
}

[[ $expected_label =~ ^[A-Z0-9_]{1,32}$ ]] || {
	printf 'iso_label %s is not a valid ISO9660 volume identifier.\n' "$expected_label" >&2
	exit 1
}

uefi_main="$work/staged/profile/efiboot/loader/entries/01-archiso-linux.conf"
uefi_speech="$work/staged/profile/efiboot/loader/entries/02-archiso-speech-linux.conf"
bios_cfg="$work/staged/profile/syslinux/archiso_sys-linux.cfg"

grep -Fq 'options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% copytoram=n quiet splash loglevel=3 vt.global_cursor_default=0' \
	"$uefi_main" || {
		printf 'staged UEFI boot entry was not quieted.\n' >&2
		exit 1
	}
grep -Fqx 'options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on' \
	"$uefi_speech" || {
		printf 'staged UEFI speech/accessibility entry should be left untouched.\n' >&2
		exit 1
	}
grep -Fq 'APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% copytoram=n quiet splash loglevel=3 vt.global_cursor_default=0' \
	"$bios_cfg" || {
		printf 'staged BIOS boot entry was not quieted.\n' >&2
		exit 1
	}
grep -Fqx 'APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on' \
	"$bios_cfg" || {
		printf 'staged BIOS speech/accessibility entry should be left untouched.\n' >&2
		exit 1
	}

# archiso 91 ends each boot line with a %KERNEL_PARAMS% placeholder: the primary
# entries are still quieted (after it), and the speech entries still are not.
releng91=$work/releng91
cp -a "$releng" "$releng91"
sed -i -E 's/^((options|APPEND) .*archisosearchuuid=%ARCHISO_UUID%.*)$/\1 %KERNEL_PARAMS%/' \
	"$releng91/efiboot/loader/entries/01-archiso-linux.conf" \
	"$releng91/efiboot/loader/entries/02-archiso-speech-linux.conf" \
	"$releng91/syslinux/archiso_sys-linux.cfg"
grep -q '%KERNEL_PARAMS%$' "$releng91/efiboot/loader/entries/01-archiso-linux.conf" || {
	printf 'could not stage the archiso 91 boot entries.\n' >&2
	exit 1
}
LYONA_RELENG_DIR="$releng91" \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --output "$work/staged91" \
	>"$work/profile91.out" 2>&1 || {
		printf 'staging an archiso 91 profile failed:\n' >&2
		cat "$work/profile91.out" >&2
		exit 1
	}
staged91=$work/staged91/profile
grep -Fqx 'options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% %KERNEL_PARAMS% copytoram=n quiet splash loglevel=3 vt.global_cursor_default=0' \
	"$staged91/efiboot/loader/entries/01-archiso-linux.conf" || {
		printf 'the archiso 91 UEFI boot entry was not quieted.\n' >&2
		exit 1
	}
grep -Fqx 'options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on %KERNEL_PARAMS%' \
	"$staged91/efiboot/loader/entries/02-archiso-speech-linux.conf" || {
		printf 'the archiso 91 UEFI speech entry should be left untouched.\n' >&2
		exit 1
	}
grep -Fqx 'APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% %KERNEL_PARAMS% copytoram=n quiet splash loglevel=3 vt.global_cursor_default=0' \
	"$staged91/syslinux/archiso_sys-linux.cfg" || {
		printf 'the archiso 91 BIOS boot entry was not quieted.\n' >&2
		exit 1
	}
grep -Fqx 'APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% accessibility=on %KERNEL_PARAMS%' \
	"$staged91/syslinux/archiso_sys-linux.cfg" || {
		printf 'the archiso 91 BIOS speech entry should be left untouched.\n' >&2
		exit 1
	}

# The releng profile actually installed here, when archiso is: its format, not
# just the fixtures', must stage, so a change in archiso shows up in this test
# before it reaches the ISO workflow.
installed_releng=/usr/share/archiso/configs/releng
if [[ -f $installed_releng/profiledef.sh ]]; then
	LYONA_RELENG_DIR="$installed_releng" \
		"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --output "$work/staged-installed" \
		>"$work/profile-installed.out" 2>&1 || {
			printf 'staging the installed archiso releng profile failed:\n' >&2
			cat "$work/profile-installed.out" >&2
			exit 1
		}
fi

# The installer is centred as one block against the wordmark.
#
# gum's interactive widgets take no --padding argument, so the only way to
# indent the widget itself -- rather than just the header printed above it --
# is the per-command GUM_<COMMAND>_PADDING variable each one reads.
ui_lib=$repo/archiso/airootfs/root/lyona-ui.sh
logo=$repo/archiso/airootfs/root/lyona-logo.txt
[[ -f $logo ]] || {
	printf 'the installer wordmark is missing.\n' >&2
	exit 1
}

# The logo is a paint map: two characters per cell, the top pixel's colour then
# the bottom's, drawn as a half block so one character row carries two pixel
# rows. LOGO_WIDTH is what the centring is computed from, so it has to describe
# the rendered width rather than the file's.
logo_chars=$(awk '{ n = length($0); if (n > max) max = n } END { print max + 0 }' "$logo")
declared_width=$(awk -F= '$1 == "LOGO_WIDTH" { print $2; exit }' "$ui_lib")
[[ $((logo_chars / 2)) == "$declared_width" ]] || {
	printf 'LOGO_WIDTH is %s but the logo renders %s columns wide.\n' \
		"$declared_width" "$((logo_chars / 2))" >&2
	exit 1
}

# An odd-length row would pair a pixel with the next row's, shearing the image.
awk -v width="$logo_chars" '
	length($0) != width { print NR; exit 1 }
	length($0) % 2 != 0 { print NR; exit 1 }
' "$logo" || {
	printf 'the logo has a row that is not a whole number of cells.\n' >&2
	exit 1
}

# Every character in the map has to have a colour, or it renders as a blank
# hole in the middle of the artwork.
while IFS= read -r logo_line; do
	printf '%s\n' "$logo_line" | grep -o . | while IFS= read -r logo_char; do
		[[ $logo_char == . ]] && continue
		grep -Fq "[$logo_char]=" "$ui_lib" || {
			printf 'the logo uses %s but LOGO_COLORS has no entry for it.\n' \
				"$logo_char" >&2
			exit 1
		}
	done || exit 1
done <"$logo"

# The diamond needs all four quadrant colours and the cross; a map that lost
# one would still render, just wrong.
for logo_char in g b t v w; do
	grep -Fq "$logo_char" "$logo" || {
		printf 'the logo lost its %s cells.\n' "$logo_char" >&2
		exit 1
	}
done

for widget in CHOOSE CONFIRM FILTER INPUT SPIN TABLE WRITE; do
	grep -q "export GUM_${widget}_PADDING=" "$ui_lib" || {
		printf 'gum %s is not indented, so it would sit at the left edge.\n' \
			"$widget" >&2
		exit 1
	}
done

# gum confirm draws one column further right than the other widgets at the
# same padding, so it is offset by one to line up with them.
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq 'confirm_padding=$((PADDING_LEFT - 1))' "$ui_lib" || {
	printf 'the gum confirm off-by-one compensation is gone.\n' >&2
	exit 1
}

# A bare `gum style` call bypasses the indent, which is exactly the bug this
# replaced: the prose sat at column 0 while the widgets were centred.
for script_file in "$repo/archiso/airootfs/root/lyona-install.sh" \
	"$repo/archiso/airootfs/root/lyona-postinstall.sh"; do
	if ! awk '
		/gum style/ { pending = 2 }
		pending > 0 { window = window $0; pending-- }
		pending == 0 && window != "" {
			if (window !~ /--margin/) { bad = 1 }
			window = ""
		}
		END { exit(bad ? 1 : 0) }
	' "$script_file"; then
		printf '%s calls gum style without an offset instead of say.\n' "$script_file" >&2
		exit 1
	fi
done

# The console palette, generated from the same theme as the splash so the
# installer is a continuation of the boot screen rather than stock VGA.
staged_console=$work/staged/profile/airootfs/root/lyona-console.sh
[[ -f $staged_console ]] || {
	printf 'the console palette was not generated onto the live medium.\n' >&2
	exit 1
}
bash -n "$staged_console" || {
	printf 'the generated console palette is not valid shell.\n' >&2
	exit 1
}
# Slot 0 is the console background, and it has to be the palette's background
# rather than its color0, or the console does not match the splash.
grep -Fq '\033]P01a1b26' "$staged_console" || {
	printf 'the console background is not the tokyonight background.\n' >&2
	exit 1
}
grep -Fq 'lyona_console_colors()' "$staged_console" || {
	printf 'the generated console palette defines no entry point.\n' >&2
	exit 1
}

# Asking permission to be asked questions is a screen with one answer on it.
if grep -q 'Ready to begin' "$repo/archiso/airootfs/root/lyona-install.sh"; then
	printf 'the installer still asks whether to begin.\n' >&2
	exit 1
fi
# The disk confirmation is a different matter and must stay.
# shellcheck disable=SC2016 # the literal shell source text is what we look for
grep -Fq 'Wipe $DISK and install' "$repo/archiso/airootfs/root/lyona-install.sh" || {
	printf 'the installer no longer confirms before wiping the disk.\n' >&2
	exit 1
}

# The installer and the postinstall source the GPU check from the medium.
[[ -f $work/staged/profile/airootfs/root/lyona-nvidia.sh ]] || {
	printf 'lyona-nvidia.sh was not staged onto the live medium.\n' >&2
	exit 1
}

# So does the Wi-Fi step (#237).
[[ -f $work/staged/profile/airootfs/root/lyona-wifi.sh ]] || {
	printf 'lyona-wifi.sh was not staged onto the live medium.\n' >&2
	exit 1
}

# The wordmark has to reach the medium, or show_logo falls back to plain text.
[[ -f $work/staged/profile/airootfs/root/lyona-logo.txt ]] || {
	printf 'the wordmark was not staged onto the live medium.\n' >&2
	exit 1
}

# No boot menu: there is one thing to boot and it launches the installer on
# login, so a menu asking which is a step with no choice in it.
#
# A timeout alone is not enough on BIOS: vesamenu.c32 always draws, so the
# module itself has to be replaced rather than just its countdown shortened.
staged_loader=$work/staged/profile/efiboot/loader/loader.conf
grep -Fqx 'timeout 0' "$staged_loader" || {
	printf 'the UEFI boot menu still has a countdown.\n' >&2
	exit 1
}
grep -Fqx 'default 01-archiso-linux.conf' "$staged_loader" || {
	printf 'disabling the UEFI menu lost the default entry, so nothing would boot.\n' >&2
	exit 1
}
staged_head=$work/staged/profile/syslinux/archiso_head.cfg
if grep -q '^UI vesamenu.c32$' "$staged_head"; then
	printf 'the BIOS boot menu module is still drawn.\n' >&2
	exit 1
fi
grep -Fqx 'PROMPT 0' "$staged_head" || {
	printf 'the BIOS boot prompt was not suppressed.\n' >&2
	exit 1
}
grep -Fqx 'TIMEOUT 1' "$work/staged/profile/syslinux/archiso_sys.cfg" || {
	printf 'the BIOS boot menu still has a countdown.\n' >&2
	exit 1
}
# The entries themselves must survive: they are what the loaders boot, and on
# UEFI they remain reachable by holding a key.
grep -Fqx 'DEFAULT arch' "$work/staged/profile/syslinux/archiso_sys.cfg" || {
	printf 'disabling the BIOS menu lost the default entry, so nothing would boot.\n' >&2
	exit 1
}

# The boot splash.
#
# The ISO already booted with quiet and a hidden cursor, which turned the whole
# boot into a black screen that reads as a hang. The splash gives that same
# silence something to show, so `splash` and the plymouth hook have to travel
# together with it: the kernel flag alone, without the hook, is a no-op, and
# the hook without a theme falls back to whatever plymouth ships.
staged_hooks=$work/staged/profile/airootfs/etc/mkinitcpio.conf.d/archiso.conf
grep -q '^HOOKS=(base udev plymouth ' "$staged_hooks" || {
	printf 'the plymouth hook is not in the staged HOOKS line, or not directly after udev.\n' >&2
	exit 1
}
grep -q '^HOOKS=.*archiso_pxe_nfs block filesystems keyboard)' "$staged_hooks" || {
	printf 'inserting the plymouth hook disturbed the rest of the HOOKS line.\n' >&2
	exit 1
}

for entry in \
	"$work/staged/profile/efiboot/loader/entries/01-archiso-linux.conf" \
	"$work/staged/profile/syslinux/archiso_sys-linux.cfg"; do
	grep -q 'quiet splash loglevel=3' "$entry" || {
		printf 'the primary boot entry in %s does not request the splash.\n' "$entry" >&2
		exit 1
	}
done

staged_theme=$work/staged/profile/airootfs/usr/share/plymouth/themes/lyona
for name in lyona.plymouth lyona.script logo.png; do
	[[ -f $staged_theme/$name ]] || {
		printf 'the staged boot splash is missing %s.\n' "$name" >&2
		exit 1
	}
done
grep -Fqx 'Theme=lyona' "$work/staged/profile/airootfs/etc/plymouth/plymouthd.conf" || {
	printf 'plymouthd.conf does not select the generated lyona theme.\n' >&2
	exit 1
}
# The theme is generated from the palette rather than checked in, so the
# background has to actually be the palette's, not plymouth's default black.
grep -Fq 'ConsoleLogBackgroundColor=0x1a1b26' "$staged_theme/lyona.plymouth" || {
	printf 'the staged boot splash does not use the tokyonight background.\n' >&2
	exit 1
}
# The hook is inert without the package.
grep -Fqx plymouth "$repo/archiso/packages.x86_64" || {
	printf 'plymouth is not in the ISO package list.\n' >&2
	exit 1
}

# Coloured pacman output, on the live medium and on the installed system.
# Two settings are needed, not one: the ISO's own pacman.conf covers the live
# medium, and archinstall's PacmanConfig.configure() rewrites the *target's*
# Color line from the JSON flag, so a false there silently comments out what
# the conf enabled.
assert_line "$repo/archiso/pacman.conf" 'Color'
assert_contains "$repo/archiso/airootfs/root/lyona-install.sh" '"color": true'
if grep -Fq '"color": false' "$repo/archiso/airootfs/root/lyona-install.sh"; then
	fail 'archinstall is configured to disable pacman colour on the installed system'
fi

udev_rule="$work/staged/profile/airootfs/etc/udev/rules.d/90-lyona-optical-no-loop.rules"
[[ -f $udev_rule ]] || {
	printf 'staged profile does not carry the optical-drive loopback rule.\n' >&2
	exit 1
}
# The rule has to clear the flag before systemd's own 99-systemd.rules reads
# it, so both the property name and the sort order matter.
grep -Fq 'ENV{ID_PART_GPT_AUTO_ROOT_DISK_NEEDS_LOOP}="0"' "$udev_rule" || {
	printf 'the optical-drive rule does not clear ID_PART_GPT_AUTO_ROOT_DISK_NEEDS_LOOP.\n' >&2
	exit 1
}
[[ $(basename "$udev_rule") < 99-systemd.rules ]] || {
	printf 'the optical-drive rule does not sort before 99-systemd.rules.\n' >&2
	exit 1
}
if command -v udevadm >/dev/null 2>&1; then
	udevadm verify "$udev_rule" >/dev/null || {
		printf 'the optical-drive rule is not valid udev syntax.\n' >&2
		exit 1
	}
fi

zlogin="$work/staged/profile/airootfs/root/.zlogin"
grep -Fq 'clear' "$zlogin" || {
	printf '.zlogin does not clear the screen before launching lyona-install.\n' >&2
	exit 1
}

# Straight from the splash to the installer: nothing printed on tty1 between
# them. agetty clears and prints no banner or login line, login is hushed, and
# the message of the day only reaches logins that do not start the installer.
staged_root=$work/staged/profile/airootfs
autologin="$staged_root/etc/systemd/system/getty@tty1.service.d/autologin.conf"
exec_line=$(grep '^ExecStart=-' "$autologin")
for flag in --skip-login --noissue --nonewline --nohints '--autologin root'; do
	[[ $exec_line == *" $flag "* ]] || {
		printf 'tty1 autologin lacks %s: %s\n' "$flag" "$exec_line" >&2
		exit 1
	}
done
[[ $exec_line != *--noclear* ]] || {
	printf 'tty1 autologin keeps the boot text on screen (--noclear).\n' >&2
	exit 1
}
[[ -f $staged_root/root/.hushlogin && ! -e $staged_root/etc/motd ]] || {
	printf 'login still prints the message of the day before the installer.\n' >&2
	exit 1
}
if ! grep -Fq 'To install Arch Linux' "$staged_root/etc/lyona-archiso-motd" ||
	! grep -Fq 'cat /etc/lyona-archiso-motd' "$zlogin"; then
	printf 'the message of the day is lost for logins that do not start the installer.\n' >&2
	exit 1
fi

stamp="$work/staged/profile/airootfs/etc/lyona-iso-release"
[[ -f $stamp ]] || {
	printf 'staged profile has no /etc/lyona-iso-release stamp.\n' >&2
	exit 1
}
grep -Fqx "LYONA_ISO_VERSION=$config_version" "$stamp" || {
	printf 'release stamp does not record version %s.\n' "$config_version" >&2
	cat "$stamp" >&2
	exit 1
}
grep -Eq '^LYONA_ISO_COMMIT=[0-9a-f]{40}$|^LYONA_ISO_COMMIT=unknown$' "$stamp" || {
	printf 'release stamp does not record a build commit.\n' >&2
	exit 1
}

# #478: run with sudo, root reads a checkout the user owns, and git refuses
# it unless it is a safe.directory. GIT_TEST_ASSUME_DIFFERENT_OWNER is git's
# own switch for that check: the stamp must still name the commit. The
# caller's global and system git config are left out (an empty global file,
# no system file), so a safe.directory there cannot make this pass.
if head_commit=$(git -C "$repo" rev-parse HEAD 2>/dev/null); then
	: >"$work/empty.gitconfig"
	other_owner=(env GIT_CONFIG_GLOBAL="$work/empty.gitconfig" GIT_CONFIG_NOSYSTEM=1
		GIT_TEST_ASSUME_DIFFERENT_OWNER=1)
	# The negative control: with no safe.directory exception, git refuses the
	# checkout, so the check below tests the builder's exception.
	if "${other_owner[@]}" git -C "$repo" rev-parse HEAD >/dev/null 2>&1; then
		printf 'git read a checkout owned by another user with no safe.directory; the other-owner check proves nothing.\n' >&2
		exit 1
	fi
	"${other_owner[@]}" LYONA_RELENG_DIR="$releng" \
		"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --output "$work/staged-other-owner" \
		>"$work/profile-other-owner.out" 2>&1
	grep -Fqx "LYONA_ISO_COMMIT=$head_commit" \
		"$work/staged-other-owner/profile/airootfs/etc/lyona-iso-release" || {
			printf 'a checkout owned by another user stamps LYONA_ISO_COMMIT=%s, not %s.\n' \
				"$(sed -n 's/^LYONA_ISO_COMMIT=//p' "$work/staged-other-owner/profile/airootfs/etc/lyona-iso-release")" \
				"$head_commit" >&2
			exit 1
		}
else
	printf 'note: %s is not a git checkout; the other-owner commit stamp is not checked.\n' "$repo"
fi

LYONA_RELENG_DIR="$releng" \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version v9.9.9 \
	--output "$work/staged-override" >"$work/override.out" 2>&1
grep -Fqx 'iso_version="9.9.9"' "$work/staged-override/profile/profiledef.sh"
grep -Fqx 'iso_label="LYONA_9_9_9"' "$work/staged-override/profile/profiledef.sh"
grep -Fqx 'LYONA_ISO_VERSION=9.9.9' \
	"$work/staged-override/profile/airootfs/etc/lyona-iso-release"

# A pre-release keeps its suffix in the version but not in the volume label.
LYONA_RELENG_DIR="$releng" \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version v9.9.9-beta.2 \
	--output "$work/staged-prerelease" >"$work/prerelease.out" 2>&1
grep -Fqx 'iso_version="9.9.9-beta.2"' "$work/staged-prerelease/profile/profiledef.sh"
grep -Fqx 'iso_label="LYONA_9_9_9_BETA2"' "$work/staged-prerelease/profile/profiledef.sh"
grep -Fqx 'LYONA_ISO_VERSION=9.9.9-beta.2' \
	"$work/staged-prerelease/profile/airootfs/etc/lyona-iso-release"

expect_failure 'a malformed pre-release suffix' 'version must look like' \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version 9.9.9-beta
expect_failure 'an unknown pre-release channel' 'version must look like' \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --version 9.9.9-snapshot.1

if [[ $EUID -ne 0 ]]; then
	mkdir -p "$work/bin"
	cat >"$work/bin/mkarchiso" <<'EOF'
#!/bin/sh
exit 0
EOF
	chmod +x "$work/bin/mkarchiso"
	set +e
	# For this host's own architecture, so the root check is the one reached
	# (a build for another architecture stops before it, ARM64.md A-3).
	PATH="$work/bin:$PATH" "$repo/scripts/build-lyona-arch-iso.sh" --arch "$(uname -m)" \
		>"$work/norun.out" 2>&1
	norun_status=$?
	set -e
	if [[ $norun_status -eq 0 ]]; then
		printf 'build-lyona-arch-iso.sh did not require root even with mkarchiso present.\n' >&2
		exit 1
	fi
	grep -Fq 'mkarchiso must run as root.' "$work/norun.out"
fi

# Sync Sprint 16: mkarchiso makes every file not listed in file_permissions mode
# 644, so each executable file of the embedded checkout is listed, and only those.
for executable in scripts/lyona-cachyos install.sh scripts/lyona-update; do
	grep -Fqx "  [\"/root/lyona/$executable\"]=\"0:0:755\"" "$profiledef" || {
		printf 'the image would lose the executable bit of %s\n' "$executable" >&2
		exit 1
	}
done
if grep -Fq '"/root/lyona/README.md"' "$profiledef"; then
	printf 'a file that is not executable was made executable in the image\n' >&2
	exit 1
fi

# --- The aarch64 medium (ARM2-02) ---------------------------------------------
# Arch Linux ARM over archiso 91's releng: what the ARM2-01 spike changed
# (docs/evidence/arm2-01-spike.md), each checked here.

# Its package layer is the same map with ARCH=aarch64, as packages.x86_64 is
# with ARCH=x86_64 (the script exports that above).
mapfile -t expected_aarch64 < <(ARCH=aarch64 dwm_packages arch iso | awk 'NF' | sort -u)
mapfile -t actual_aarch64 < <(awk 'NF' "$repo/archiso-aarch64/packages.aarch64" | sort -u)
if [[ "${expected_aarch64[*]}" != "${actual_aarch64[*]}" ]]; then
	printf 'archiso-aarch64/packages.aarch64 is out of sync with the arch:iso package map.\n' >&2
	printf 'Regenerate with:\n' >&2
	printf '  source scripts/dwm-packages.sh && ARCH=aarch64 dwm_packages arch iso | sort -u > archiso-aarch64/packages.aarch64\n' >&2
	exit 1
fi
# reflector ranks Arch Linux's mirrors, and is not in Arch Linux ARM.
if grep -Fqx reflector "$repo/archiso-aarch64/packages.aarch64"; then
	printf 'archiso-aarch64/packages.aarch64 lists reflector, which Arch Linux ARM lacks.\n' >&2
	exit 1
fi

grep -Fq -- '--arch ARCH' "$work/help.out"
expect_failure 'an unknown architecture' '--arch must be x86_64 or aarch64' \
	"$repo/scripts/build-lyona-arch-iso.sh" --profile-only --arch riscv64
expect_failure 'a valueless --arch' 'requires a value' \
	"$repo/scripts/build-lyona-arch-iso.sh" --arch
# Built natively only (ARM64.md A-3): a medium for another architecture than
# this host's is refused, before anything else is checked.
case $(uname -m) in
aarch64) other_arch=x86_64 ;;
*) other_arch=aarch64 ;;
esac
expect_failure "a $other_arch build on this host" "an $other_arch medium builds on an $other_arch host" \
	"$repo/scripts/build-lyona-arch-iso.sh" --arch "$other_arch"
# rsync embeds the checkout, and archiso does not pull it in (ARM2-05): a host
# without it is told so before anything is staged, not at a late "command not
# found". The PATH has only what the builder runs before that check.
no_rsync_bin=$work/no-rsync-bin
mkdir -p "$no_rsync_bin"
for tool in dirname awk; do
	ln -s "$(command -v "$tool")" "$no_rsync_bin/$tool"
done
expect_failure 'a host without rsync' 'rsync not found. Install the rsync package first.' \
	env PATH="$no_rsync_bin" "$BASH" "$repo/scripts/build-lyona-arch-iso.sh" --profile-only \
	--output "$work/staged-no-rsync"
[[ ! -e $work/staged-no-rsync ]] || {
	printf 'build-lyona-arch-iso.sh staged a profile on a host without rsync.\n' >&2
	exit 1
}
# The fixture above is a releng without aarch64 support, as before archiso 91.
expect_failure 'an aarch64 build from a releng before archiso 91' 'needs archiso 91 or later' \
	env LYONA_RELENG_DIR="$releng" \
	"$repo/scripts/build-lyona-arch-iso.sh" --arch aarch64 --profile-only --output "$work/staged-old-aarch64"

# archiso 91's releng, with its aarch64 parts as it ships them.
releng_aarch64=$work/releng-aarch64
cp -a "$releng91" "$releng_aarch64"
cat >>"$releng_aarch64/profiledef.sh" <<'EOF'
bootmodes=('bios.syslinux'
           'uefi.systemd-boot')
kernel_params_aarch64="clk_ignore_unused pd_ignore_unused arm64.nopauth"
EOF
printf '%s\n' base edk2-shell ghostty-terminfo linux linux-dtbs linux-firmware linux-firmware-qcom stubble >"$releng_aarch64/packages.aarch64"
cat >"$releng_aarch64/efiboot/loader/entries/03-archiso-memtest86+x64.conf" <<'EOF'
title    Memtest86+
efi      /boot/memtest86+/memtest.efi
EOF

LYONA_RELENG_DIR="$releng_aarch64" \
	"$repo/scripts/build-lyona-arch-iso.sh" --arch aarch64 --profile-only \
	--output "$work/staged-aarch64" >"$work/profile-aarch64.out" 2>&1 || {
		printf 'staging the aarch64 profile failed:\n' >&2
		cat "$work/profile-aarch64.out" >&2
		exit 1
	}
staged_aarch64=$work/staged-aarch64/profile
aarch64_profiledef=$staged_aarch64/profiledef.sh
aarch64_fail() {
	printf 'staged aarch64 profile: %s\n' "$1" >&2
	exit 1
}

# UEFI only: no syslinux boot mode, directory or memtest entry.
! grep -q 'bios\.syslinux' "$aarch64_profiledef" || aarch64_fail 'still boots with syslinux'
grep -q "'uefi.systemd-boot'" "$aarch64_profiledef" || aarch64_fail 'lost its UEFI boot mode'
[[ ! -e $staged_aarch64/syslinux ]] || aarch64_fail 'still has a syslinux directory'
[[ ! -e "$staged_aarch64/efiboot/loader/entries/03-archiso-memtest86+x64.conf" ]] ||
	aarch64_fail 'still has the x86_64 memtest entry'
# The bootmodes array is still valid bash once the syslinux mode is gone.
bash -n "$aarch64_profiledef" || aarch64_fail 'profiledef.sh is no longer valid bash'
# shellcheck disable=SC1090 # the staged profile is generated by the test
staged_bootmodes=$(
	# As mkarchiso sources it: file_permissions is an associative array.
	bootmodes=()
	# shellcheck disable=SC2034 # filled by the sourced profiledef.sh
	declare -A file_permissions=()
	. "$aarch64_profiledef" >/dev/null 2>&1
	printf '%s\n' "${bootmodes[@]}"
)
[[ $staged_bootmodes == uefi.systemd-boot ]] ||
	aarch64_fail "boots with '$staged_bootmodes', not uefi.systemd-boot alone"

# linux-aarch64 reads only the arm64 BCJ filter.
grep -Fq "'-Xbcj' 'arm64'" "$aarch64_profiledef" || aarch64_fail 'does not compress with -Xbcj arm64'
! grep -q 'x86,arm64' "$aarch64_profiledef" || aarch64_fail 'still compresses with the x86 filter'
grep -Fq "'1M' '-no-duplicates')" "$aarch64_profiledef" || aarch64_fail 'does not turn off the duplicate check'
grep -Fqx 'kernel_params_aarch64="clk_ignore_unused pd_ignore_unused arm64.nopauth"' \
	"$aarch64_profiledef" || aarch64_fail "lost releng's aarch64 kernel parameters"

# No memdisk; the splash's plymouth hook, as on x86_64.
aarch64_hooks=$(grep '^HOOKS=' "$staged_aarch64/airootfs/etc/mkinitcpio.conf.d/archiso.conf")
[[ $aarch64_hooks != *' memdisk '* ]] || aarch64_fail 'still has the memdisk hook'
[[ $aarch64_hooks == 'HOOKS=(base udev plymouth '* ]] || aarch64_fail 'has no plymouth hook after udev'

# Arch Linux ARM's kernel and keyring, and lyona's layer, without what it lacks.
aarch64_packages=$staged_aarch64/packages.aarch64
for package in linux-aarch64 archlinuxarm-keyring base "${expected_aarch64[@]}"; do
	grep -Fqx "$package" "$aarch64_packages" || aarch64_fail "does not install $package"
done
for package in linux linux-dtbs stubble edk2-shell ghostty-terminfo reflector; do
	! grep -Fqx "$package" "$aarch64_packages" || aarch64_fail "still installs $package"
done

# The vendor firmware the aarch64 medium does not use is left out of the root
# image (a smaller copy into RAM); the Qualcomm and Atheros firmware stays.
for package in linux-firmware linux-firmware-intel linux-firmware-nvidia linux-firmware-amdgpu linux-firmware-radeon; do
	! grep -Fqx "$package" "$aarch64_packages" || aarch64_fail "still installs $package"
done
for package in linux-firmware-qcom linux-firmware-atheros linux-firmware-whence; do
	[[ $(grep -Fxc "$package" "$aarch64_packages") -eq 1 ]] || aarch64_fail "does not install $package exactly once"
done

# Arch Linux ARM's repositories, not Arch Linux's [multilib].
cmp -s "$repo/archiso-aarch64/pacman.conf" "$staged_aarch64/pacman.conf" ||
	aarch64_fail "pacman.conf is not archiso-aarch64's"
grep -Fqx '[alarm]' "$staged_aarch64/pacman.conf" || aarch64_fail 'pacman.conf has no [alarm]'
! grep -Fqx '[multilib]' "$staged_aarch64/pacman.conf" || aarch64_fail 'pacman.conf has [multilib]'

# The kernel-name hook stays on the live medium: archinstall's pacstrap runs
# the medium's hooks, so the new system's GRUB finds a vmlinuz-linux to pair
# with initramfs-linux.img. releng's zzzz99 hook removes any with the marker.
vmlinuz_hook=$staged_aarch64/airootfs/etc/pacman.d/hooks/lyona-vmlinuz-linux.hook
[[ -f $vmlinuz_hook ]] || aarch64_fail 'has no kernel-name hook'
grep -Fqx 'Exec = /usr/bin/cp -f /boot/Image /boot/vmlinuz-linux' "$vmlinuz_hook" ||
	aarch64_fail 'its kernel-name hook does not copy /boot/Image to /boot/vmlinuz-linux'
grep -Fqx 'Target = linux-aarch64' "$vmlinuz_hook" || aarch64_fail 'its kernel-name hook is not for linux-aarch64'
# The root image ships a library cache built at image time, so the first-boot
# rebuild (ldconfig.service, about 6 s on the XPS) is masked on aarch64 only.
[[ $(readlink "$staged_aarch64/airootfs/etc/systemd/system/ldconfig.service") == /dev/null ]] ||
	aarch64_fail 'does not mask ldconfig.service'
[[ ! -e $work/staged/profile/airootfs/etc/systemd/system/ldconfig.service ]] ||
	aarch64_fail 'the x86_64 medium must keep ldconfig.service'
! grep -Fq 'remove from airootfs' "$vmlinuz_hook" ||
	aarch64_fail 'its kernel-name hook would be removed from the live medium'

# The quiet boot is the x86_64 medium's, with two aarch64 differences (ARM6-02):
# the image is copied into RAM (the XPS's USB returned I/O errors on random
# reads) and Plymouth's HiDPI scale is off (the logo was off centre at scale 2).
# x86_64 keeps copytoram=n and has no scale override: see its entry above.
grep -Fqx 'options  archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% %KERNEL_PARAMS% copytoram=auto quiet splash loglevel=3 vt.global_cursor_default=0 plymouth.force-scale=1 plymouth.ignore-serial-consoles systemd.tpm2_wait=0' \
	"$staged_aarch64/efiboot/loader/entries/01-archiso-linux.conf" || aarch64_fail 'its UEFI entry was not quieted with copytoram=auto, plymouth.force-scale=1, plymouth.ignore-serial-consoles and systemd.tpm2_wait=0'
! grep -Fq 'copytoram=n' "$staged_aarch64/efiboot/loader/entries/01-archiso-linux.conf" ||
	aarch64_fail 'its UEFI entry still has copytoram=n'
! grep -Fq 'copytoram=y' "$staged_aarch64/efiboot/loader/entries/01-archiso-linux.conf" ||
	aarch64_fail 'its UEFI entry forces copytoram=y, which fails on a machine with little RAM'
! grep -Fq 'ignore-serial-consoles' "$staged91/efiboot/loader/entries/01-archiso-linux.conf" ||
	aarch64_fail 'the x86_64 UEFI entry must not get the aarch64 serial-console override'
! grep -Fq 'tpm2_wait' "$staged91/efiboot/loader/entries/01-archiso-linux.conf" ||
	aarch64_fail 'the x86_64 UEFI entry must not get the aarch64 TPM wait override'
! grep -Fq 'force-scale' "$staged91/efiboot/loader/entries/01-archiso-linux.conf" ||
	aarch64_fail 'the x86_64 UEFI entry must not get the aarch64 Plymouth scale override'
# Plymouth's wait for a DRM device is shortened on aarch64 only: the x86_64
# medium (staged earlier) keeps the default.
grep -Fqx 'DeviceTimeout=1' "$staged_aarch64/airootfs/etc/plymouth/plymouthd.conf" ||
	aarch64_fail 'plymouthd.conf does not shorten the DRM device wait'
grep -Fqx 'Theme=lyona' "$staged_aarch64/airootfs/etc/plymouth/plymouthd.conf" ||
	aarch64_fail 'plymouthd.conf lost the lyona theme'
! grep -Fq 'DeviceTimeout' "$work/staged/profile/airootfs/etc/plymouth/plymouthd.conf" ||
	aarch64_fail 'the x86_64 plymouthd.conf must keep the default DRM device wait'
# The modules msm's DisplayPort side waits for (the Type-C retimer driver
# first) go into the aarch64 initramfs only, ahead of HOOKS; the x86_64
# initramfs keeps its own module set.
aarch64_mkinitcpio=$staged_aarch64/airootfs/etc/mkinitcpio.conf.d/archiso.conf
grep -Fqx 'MODULES+=(ps883x pmic_glink pmic_glink_altmode qcom_pd_mapper qrtr qrtr-smd)' "$aarch64_mkinitcpio" ||
	aarch64_fail 'its initramfs does not carry the early display modules'
[[ $(grep -n '^MODULES+=' "$aarch64_mkinitcpio" | cut -d: -f1) -lt $(grep -n '^HOOKS=' "$aarch64_mkinitcpio" | cut -d: -f1) ]] ||
	aarch64_fail 'the early display modules are not set before HOOKS'
! grep -Fq 'MODULES' "$work/staged/profile/airootfs/etc/mkinitcpio.conf.d/archiso.conf" ||
	aarch64_fail 'the x86_64 initramfs must not get the aarch64 display modules'
# Everything else is the x86_64 medium's: no boot menu, the rebranding, the
# splash, the installer on tty1 and the release stamp.
grep -Fqx 'timeout 0' "$staged_aarch64/efiboot/loader/loader.conf" || aarch64_fail 'still shows the boot menu'
grep -Fqx 'iso_name="lyona"' "$aarch64_profiledef" || aarch64_fail 'is not named lyona'
grep -Fqx "iso_label=\"$expected_label\"" "$aarch64_profiledef" || aarch64_fail "is not labelled $expected_label"
[[ -f $staged_aarch64/airootfs/usr/share/plymouth/themes/lyona/lyona.plymouth ]] ||
	aarch64_fail 'has no lyona splash'
[[ -f $staged_aarch64/airootfs/usr/local/bin/lyona-install ]] || aarch64_fail 'has no lyona-install'
grep -Fq 'lyona-install' "$staged_aarch64/airootfs/root/.zlogin" || aarch64_fail 'does not start the installer on tty1'
grep -Fqx "LYONA_ISO_VERSION=$config_version" "$staged_aarch64/airootfs/etc/lyona-iso-release" ||
	aarch64_fail 'has no release stamp'
grep -Fqx '  ["/root/lyona/install.sh"]="0:0:755"' "$aarch64_profiledef" ||
	aarch64_fail 'would lose the embedded checkout executable bits'

# A releng whose shape changed fails the staging, naming what it did not find.
for change in xbcj memdisk kernel uefi options; do
	releng_changed=$work/releng-aarch64-$change
	rm -rf -- "$releng_changed"
	cp -a "$releng_aarch64" "$releng_changed"
	case $change in
	xbcj)
		sed -i "s/'-Xbcj' 'x86,arm64'/'-Xbcj' 'arm64'/" "$releng_changed/profiledef.sh"
		expected_text='have no -Xbcj x86,arm64'
		;;
	memdisk)
		sed -i 's/ memdisk / /' "$releng_changed/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
		expected_text='has no memdisk hook'
		;;
	kernel)
		sed -i '/^linux$/d' "$releng_changed/packages.aarch64"
		expected_text='has no linux kernel'
		;;
	uefi)
		sed -i "s/'uefi.systemd-boot'/'uefi.grub'/" "$releng_changed/profiledef.sh"
		expected_text='has no uefi.systemd-boot boot mode'
		;;
	options)
		sed -i "/^airootfs_image_tool_options=/ s/ '-b'/\n  '-b'/" "$releng_changed/profiledef.sh"
		expected_text='has no one-line airootfs_image_tool_options'
		;;
	esac
	expect_failure "a releng with no $change shape" "$expected_text" \
		env LYONA_RELENG_DIR="$releng_changed" \
		"$repo/scripts/build-lyona-arch-iso.sh" --arch aarch64 --profile-only \
		--output "$work/staged-aarch64-$change"
done

printf 'Arch ISO builder structural checks: PASS\n'
