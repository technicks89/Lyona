#!/usr/bin/env bash
set -Eeuo pipefail

export TARGET=/mnt
export REPO_SRC=/root/lyona
export LOG_FILE=/var/log/lyona-postinstall.log
export CACHYOS_HELPER=/usr/local/bin/lyona-cachyos
export CACHYOS_KERNEL=linux-cachyos
export CACHYOS_MARKER=/run/lyona-cachyos-ready
# Left when the NVIDIA driver was built from the AUR, for the closing message.
export NVIDIA_AUR_MARKER=${NVIDIA_AUR_MARKER:-/run/lyona-nvidia-aur}
# What did not go as chosen, one line each, for the closing screen (Sync Sprint
# 16 R16-22): the steps' output only reaches the log.
export LYONA_WARNINGS=${LYONA_WARNINGS:-/run/lyona-install-warnings}
# Left by the wizard once it ranked this medium's mirrorlist (#249).
export LYONA_MIRRORS_MARKER=${LYONA_MIRRORS_MARKER:-/run/lyona-mirrors-ranked}
# x86_64, or aarch64 on the experimental Arch Linux ARM medium (ARM Sprint 2),
# as the wizard takes it.
export MACHINE_ARCH=${ARCH:-$HOSTTYPE}

fail() {
	printf 'lyona-postinstall: %s\n' "$1" >&2
	exit 1
}

# note_warning MESSAGE: said in the log as before, and kept for the closing screen.
note_warning() {
	printf 'lyona-postinstall: %s\n' "$1"
	printf '%s\n' "$1" >>"$LYONA_WARNINGS"
}

# shellcheck source=lyona-ui.sh
source /root/lyona-ui.sh
# Package names come from the shared map, as everywhere else (Sync Sprint 12
# S12-15). The functions below run in fresh shells, so dwm_packages is exported
# with them.
# shellcheck source=scripts/dwm-packages.sh
source "$REPO_SRC/scripts/dwm-packages.sh"
# shellcheck source=lyona-nvidia.sh
source /root/lyona-nvidia.sh
# shellcheck source=lyona-wifi.sh
source /root/lyona-wifi.sh
require_gum
: >"$LOG_FILE"
install_error_trap "$@"
reset_step_times
show_logo

add_cachyos_repositories() {
	rm -f "$CACHYOS_MARKER"
	# CachyOS builds for x86_64 only (lyona-cachyos refuses anything else).
	if [[ $MACHINE_ARCH != x86_64 ]]; then
		printf 'lyona-postinstall: CachyOS is x86_64 only; keeping the %s repositories.\n' "$MACHINE_ARCH"
		return 0
	fi
	install -Dm755 "$REPO_SRC/scripts/lyona-cachyos" "$TARGET$CACHYOS_HELPER"

	# The live medium adds the repositories before archinstall runs, so the
	# installed system inherits them along with this medium's pacman.conf.
	# Carry over the mirrorlists those sections include in case the package
	# that owns them has not landed yet -- a pacman.conf that Includes a
	# missing file fails to parse at all.
	for mirrorlist in /etc/pacman.d/cachyos*-mirrorlist /etc/pacman.d/cachyos-mirrorlist; do
		[[ -f $mirrorlist ]] || continue
		[[ -f "$TARGET$mirrorlist" ]] && continue
		install -Dm644 "$mirrorlist" "$TARGET$mirrorlist"
	done

	if arch-chroot "$TARGET" "$CACHYOS_HELPER" status 2>/dev/null |
		grep -Fqx 'cachyos-repos: configured'; then
		printf 'lyona-postinstall: CachyOS repositories already present on the target.\n'
		# Without the key every sync fails, so a failure here is not hidden.
		if ! arch-chroot "$TARGET" pacman-key --populate cachyos >/dev/null 2>&1; then
			note_warning 'Could not trust the CachyOS signing key on the new system; package updates will fail until it is (pacman-key --populate cachyos).'
		fi
		# The live medium set up only the baseline repository, which needs no
		# CachyOS pacman (#328); the new system moves to its CPU's level here,
		# with full upgrades. Staying at baseline is no failure.
		if ! arch-chroot "$TARGET" env LYONA_CACHYOS_NONINTERACTIVE=1 "$CACHYOS_HELPER" raise-level; then
			note_warning "The CachyOS repositories stayed at baseline; run 'sudo lyona-cachyos raise-level' to use your CPU's optimized packages."
		fi
		: >"$CACHYOS_MARKER"
		return 0
	fi

	# Fallback for a target installed some other way (plain archinstall
	# followed by this script by hand).
	if ! arch-chroot "$TARGET" env LYONA_CACHYOS_NONINTERACTIVE=1 \
		"$CACHYOS_HELPER" add-repos; then
		note_warning 'CachyOS repository setup failed; continuing with the stock Arch repositories.'
		return 0
	fi
	: >"$CACHYOS_MARKER"
}

# The kernel (#246): archinstall installed linux-cachyos as the only kernel when
# the wizard set up the CachyOS repositories, so this only checks. When it could
# not, archinstall installed the stock linux; then, if the repositories work now,
# linux-cachyos is added and made the default, and the stock kernel stays as the
# fallback. Either way there is no fallback initramfs (drop_fallback_initramfs).
install_cachyos_kernel() {
	drop_fallback_initramfs
	if [[ $MACHINE_ARCH != x86_64 ]]; then
		printf 'lyona-postinstall: keeping the stock kernel; CachyOS is x86_64 only.\n'
		return 0
	fi
	if arch-chroot "$TARGET" pacman -Qq "$CACHYOS_KERNEL" >/dev/null 2>&1; then
		printf '%s was installed with the base system; it is the only kernel.\n' "$CACHYOS_KERNEL"
		return 0
	fi
	if [[ ! -e $CACHYOS_MARKER ]]; then
		printf 'lyona-postinstall: keeping the stock kernel because the CachyOS repositories are unavailable.\n'
		return 0
	fi
	if ! arch-chroot "$TARGET" env LYONA_CACHYOS_NONINTERACTIVE=1 \
		"$CACHYOS_HELPER" install-kernel --make-default "$CACHYOS_KERNEL"; then
		note_warning 'The CachyOS kernel could not be installed; the stock kernel remains in place.'
	fi
	drop_fallback_initramfs
}

# Only the default initramfs, for every kernel on the new system (#246): the
# fallback image (every module, no autodetect) is the slowest to build, and every
# kernel, microcode, driver or firmware update rebuilds it. A safeguard: the
# preset mkinitcpio writes for a new kernel (/usr/share/mkinitcpio/hook.preset)
# already builds only the default image, mkinitcpio 42.2 included, so archinstall's
# first build makes none. Should a preset still build one, it is changed, and an
# image already built is removed, so GRUB lists no fallback entry. Only on the new system, never an existing install. Recovery is
# from the install medium (arch-chroot); docs/src/install.md says how to get the
# fallback image back.
drop_fallback_initramfs() {
	local preset
	for preset in "$TARGET"/etc/mkinitcpio.d/*.preset; do
		[[ -f $preset ]] || continue
		if grep -Eq "^PRESETS=.*fallback" "$preset"; then
			sed -i -E "s/^PRESETS=.*/PRESETS=('default')/" "$preset"
			printf 'Building only the default initramfs: %s\n' "${preset#"$TARGET"}"
		fi
	done
	rm -f -- "$TARGET"/boot/initramfs-*-fallback.img
}

# The new system's first package mirror resolves (ARM2-04), checked before the
# first download, which every later step needs: a name that does not resolve
# fails each of them with a less clear message. Not checked when the wizard was
# told to continue without it (a network that downloads through a proxy).
check_mirror_dns() {
	local url host servers upstream
	if [[ ${LYONA_MIRROR_DNS_SKIP:-0} == 1 ]]; then
		printf "lyona-postinstall: not checking the mirror's name; the wizard was told to continue without it.\n"
		return 0
	fi
	url=$(awk 'match($0, /^Server[[:space:]]*=[[:space:]]*/) { print substr($0, RLENGTH + 1); exit }' \
		"$TARGET/etc/pacman.d/mirrorlist" 2>/dev/null) || url=
	if [[ -z $url ]]; then
		printf "lyona-postinstall: the new system's mirrorlist names no server.\n"
		return 1
	fi
	host=${url#*://}
	host=${host%%/*}
	host=${host##*@}
	host=${host%%:*}
	if getent ahosts "$host" >/dev/null 2>&1; then
		printf '%s resolves.\n' "$host"
		return 0
	fi
	servers=$(awk '$1 == "nameserver" { printf "%s%s", sep, $2; sep = ", " }' \
		"${LYONA_RESOLV_CONF:-/etc/resolv.conf}" 2>/dev/null) || servers=
	# systemd-resolved's stub: the servers it asks too.
	if [[ $servers == 127.0.0.53 ]]; then
		upstream=$(awk '$1 == "nameserver" { printf "%s%s", sep, $2; sep = ", " }' \
			"${LYONA_RESOLVED_CONF:-/run/systemd/resolve/resolv.conf}" 2>/dev/null) || upstream=
		servers="127.0.0.53, systemd-resolved, which asks: ${upstream:-none}"
	fi
	printf "lyona-postinstall: the package mirror's name does not resolve: %s (name servers: %s). Check the network, then choose Retry.\n" \
		"$host" "${servers:-none}"
	return 1
}

# aarch64 (ARM2-04): Arch Linux ARM's keys in the new system. archinstall
# installs archlinuxarm-keyring (the wizard's configuration), whose install
# script adds them; without them every download fails with "unknown trust"
# (ARM2-03). Checked by the keyring's first trusted key before the first
# download, and added once more when missing.
trust_alarm_keyring() {
	local fpr
	fpr=$(awk -F: '!/^#/ && NF { print $1; exit }' \
		"$TARGET/usr/share/pacman/keyrings/archlinuxarm-trusted" 2>/dev/null) || fpr=
	if [[ -z $fpr ]]; then
		printf 'lyona-postinstall: the new system has no archlinuxarm-keyring.\n'
		return 1
	fi
	if arch-chroot "$TARGET" pacman-key --list-keys "$fpr" >/dev/null 2>&1; then
		printf "Arch Linux ARM's keys are in the new system's keyring.\n"
		return 0
	fi
	printf "lyona-postinstall: Arch Linux ARM's keys are not in the new system's keyring; adding them.\n"
	arch-chroot "$TARGET" pacman-key --populate archlinuxarm || return 1
	if ! arch-chroot "$TARGET" pacman-key --list-keys "$fpr" >/dev/null 2>&1; then
		printf "lyona-postinstall: Arch Linux ARM's keys are still not in the new system's keyring.\n"
		return 1
	fi
}

# aarch64 (ARM2-03): linux-aarch64 installs its kernel as /boot/Image, and
# GRUB pairs initramfs-linux.img (its preset's) only with a /boot/vmlinuz-linux.
# Beside /boot/Image alone, grub-mkconfig writes an entry with no initramfs and
# root=/dev/... (docs/evidence/arm2-01-spike.md): no encrypted root, and the
# wrong disk when disks are named in another order. The medium's copy of this
# hook gave the new system that file as pacstrap installed it; this gives it
# the hook, so every kernel upgrade keeps the copy current. Before the first
# system update, so an upgrade there is followed too.
keep_vmlinuz_linux() {
	local hook=etc/pacman.d/hooks/lyona-vmlinuz-linux.hook
	install -Dm644 "$REPO_SRC/archiso-aarch64/airootfs/$hook" "$TARGET/$hook"
	if [[ -f $TARGET/boot/Image ]] &&
		! cmp -s "$TARGET/boot/Image" "$TARGET/boot/vmlinuz-linux" 2>/dev/null; then
		cp -f "$TARGET/boot/Image" "$TARGET/boot/vmlinuz-linux"
		printf 'Copied /boot/Image to /boot/vmlinuz-linux.\n'
	fi
	[[ -f $TARGET/boot/vmlinuz-linux ]] || {
		printf 'lyona-postinstall: the new system has no /boot/vmlinuz-linux to boot.\n' >&2
		return 1
	}
}

# aarch64 (ARM2-03): archinstall installs GRUB at the removable path
# (\EFI\BOOT\BOOTAA64.EFI) and adds no firmware boot entry. After the live
# session, AAVMF (QEMU's aarch64 UEFI) then started its UEFI shell instead of
# the disk; with an entry it boots the disk. An entry an earlier run made is
# replaced, never added twice.
add_firmware_boot_entry() {
	local loader='\EFI\BOOT\BOOTAA64.EFI' sysfs=${LYONA_SYSFS:-/sys} source name disk partition number
	[[ -d $sysfs/firmware/efi/efivars ]] || {
		printf 'Not booted with UEFI; no firmware boot entry to add.\n'
		return 0
	}
	[[ -f $TARGET/boot/EFI/BOOT/BOOTAA64.EFI ]] || {
		printf 'lyona-postinstall: no %s on the new system'"'"'s EFI system partition.\n' "$loader" >&2
		return 1
	}
	source=$(findmnt -n -o SOURCE --target "$TARGET/boot") || return 1
	name=${source##*/}
	disk=$(lsblk -n -d -o PKNAME "$source") || return 1
	partition=$(<"$sysfs/class/block/$name/partition") || return 1
	[[ -n $disk && -n $partition ]] || return 1
	while read -r number; do
		efibootmgr -q -b "$number" -B || return 1
	done < <(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\{0,1\} lyona\(\t.*\)\{0,1\}$/\1/p')
	# --create puts the new entry first in BootOrder.
	efibootmgr -q --create --disk "/dev/$disk" --part "$partition" --label lyona --loader "$loader"
	printf 'Added the firmware boot entry "lyona" for /dev/%s partition %s.\n' "$disk" "$partition"
}

# aarch64 (ARM2-03): with no console= on the kernel command line, the kernel
# takes the console the firmware's ACPI SPCR table names, a serial port, and
# the display is no console at all. In a VM on GB10 an encrypted disk's
# passphrase prompt went to the serial port alone and the screen stayed black.
# console=tty0 puts the console on the display, as on x86_64; the serial port
# stays one too. Plymouth draws only text while a serial console is active,
# unless told to ignore them, so the splash and its passphrase box need
# plymouth.ignore-serial-consoles as well. A drop-in of its own, as the
# splash's; install.sh's GRUB theme step regenerates grub.cfg with it (#246).
use_display_console() {
	install -d -m 0755 "$TARGET/etc/default/grub.d"
	# shellcheck disable=SC2016 # expanded by grub-mkconfig
	printf '%s\n' '# The kernel console on the display, not only the firmware'"'"'s serial port (lyona-postinstall.sh, aarch64).' \
		'GRUB_CMDLINE_LINUX_DEFAULT="${GRUB_CMDLINE_LINUX_DEFAULT} console=tty0 plymouth.ignore-serial-consoles"' \
		>"$TARGET/etc/default/grub.d/90-lyona-console.cfg"
}

# aarch64 on a Snapdragon X laptop (ARM Sprint 6, A-11 (a)): the laptop boots
# Linux from a device tree, one per laptop, which GRUB must load, and it needs
# kernel arguments found on the XPS 13 9345 (docs/evidence/arm6-01-snapdragon-spike.md):
# efi=noruntime (the firmware's runtime services hang the kernel),
# clk_ignore_unused and pd_ignore_unused (the kernel must not gate what the
# firmware left on), arm64.nopauth, cma=128M, and systemd.tpm2_wait=0 (the
# firmware reports a TPM the kernel never exposes, and systemd waited 90 s for
# /dev/tpm0 at every boot). The firmware packages come from the dependency
# map. A drop-in and a grub.d script of their own; install.sh regenerates
# grub.cfg with them (#246). Any other machine is left as it is.
install_snapdragon_support() {
	local dtb dropin=$TARGET/etc/default/grub.d/90-lyona-snapdragon.cfg
	local script=$TARGET/etc/grub.d/09_lyona_dtb
	local LYONA_DTB_DIR=$TARGET/boot/dtbs
	local -a firmware
	# shellcheck source=scripts/lyona-snapdragon.sh
	source "$REPO_SRC/scripts/lyona-snapdragon.sh"
	if ! dtb=$(lyona_snapdragon_dtb); then
		printf 'Not a covered Snapdragon X laptop; nothing to add.\n'
		return 0
	fi
	mapfile -t firmware < <(dwm_packages arch soc-snapdragon)
	arch-chroot "$TARGET" pacman -S --noconfirm --needed "${firmware[@]}" || return 1
	install -d -m 0755 "$TARGET/etc/default/grub.d" "$TARGET/etc/grub.d"
	# shellcheck disable=SC2016 # expanded by grub-mkconfig
	printf '%s\n' '# A Snapdragon X laptop (lyona-postinstall.sh); delete this file to turn it off.' \
		'GRUB_CMDLINE_LINUX_DEFAULT="${GRUB_CMDLINE_LINUX_DEFAULT} efi=noruntime clk_ignore_unused pd_ignore_unused arm64.nopauth cma=128M systemd.tpm2_wait=0"' \
		>"$dropin"
	# (grub-mk''config_lib is split so check-archiso's grep for a grub-mkconfig
	# call in this file stays meaningful.)
	# The device tree is named as GRUB sees its filesystem (/dtbs/... when /boot
	# is the EFI system partition, /boot/dtbs/... when it is on the root
	# filesystem), and loaded before any entry boots.
	# The line is guarded: a grub.cfg written for one kernel stays in use after an
	# upgrade (nothing regenerates it), and a kernel that no longer carries the
	# file must boot as it would on any machine, not stop on a GRUB error.
	printf '%s\n' '#!/bin/sh' \
		'# The device tree of this Snapdragon X laptop (lyona-postinstall.sh).' \
		'set -e' \
		'. /usr/share/grub/grub-mk''config_lib' \
		"dtb=/boot/dtbs/$dtb" \
		'[ -f "$dtb" ] || exit 0' \
		'prepare_grub_to_access_device "$(${grub_probe} --target=device "$dtb")"' \
		'rel=$(make_system_path_relative_to_its_root "$dtb")' \
		'printf "if [ -f %s ]; then\n  devicetree %s\nfi\n" "$rel" "$rel"' \
		>"$script"
	chmod 0755 "$script"
	# After a kernel upgrade, say so when the device tree the hook names is gone.
	install -d -m 0755 "$TARGET/etc/pacman.d/hooks" "$TARGET/usr/local/lib/lyona"
	printf '%s\n' '#!/bin/sh' \
		'# Warn when the kernel no longer carries the device tree of this laptop (lyona-postinstall.sh).' \
		'script=/etc/grub.d/09_lyona_dtb' \
		'[ -f "$script" ] || exit 0' \
		'dtb=$(sed -n "s/^dtb=//p" "$script")' \
		'[ -n "$dtb" ] && [ ! -f "$dtb" ] || exit 0' \
		'echo "lyona: the kernel has no $dtb any more; this laptop boots without its device tree." >&2' \
		'echo "lyona: see /etc/grub.d/09_lyona_dtb and the kernel package'"'"'s /boot/dtbs." >&2' \
		'exit 0' \
		>"$TARGET/usr/local/lib/lyona/snapdragon-dtb-check"
	chmod 0755 "$TARGET/usr/local/lib/lyona/snapdragon-dtb-check"
	printf '%s\n' '# Checks the laptop'"'"'s device tree after a kernel upgrade (lyona-postinstall.sh).' \
		'[Trigger]' \
		'Operation = Install' \
		'Operation = Upgrade' \
		'Type = Package' \
		'Target = linux-aarch64' \
		'' \
		'[Action]' \
		'Description = Checking the Snapdragon X device tree...' \
		'When = PostTransaction' \
		'Exec = /usr/local/lib/lyona/snapdragon-dtb-check' \
		>"$TARGET/etc/pacman.d/hooks/lyona-snapdragon-dtb.hook"
	# The kernel's default governor is performance (every core at full clock when
	# idle); schedutil draws about half as much on the XPS 13 9345 (ARM6 follow-up).
	# A tmpfiles rule sets it at boot; 'w-' ignores a kernel that has no such file.
	install -d -m 0755 "$TARGET/etc/tmpfiles.d"
	printf '%s\n' '# A Snapdragon X laptop (lyona-postinstall.sh); delete this file to go back to the kernel default.' \
		'w- /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor - - - - schedutil' \
		>"$TARGET/etc/tmpfiles.d/90-lyona-cpufreq.conf"
	printf 'Snapdragon X: device tree %s, firmware %s.\n' "$dtb" "${firmware[*]}"
}

installed_kernels() {
	arch-chroot "$TARGET" pacman -Qq 2>/dev/null |
		grep -E '^linux(-cachyos)?(-lts|-zen|-hardened|-rt)?$' || true
}

install_nvidia_driver() {
	local -a kernel_pkgs headers=() driver
	local kernel_pkg

	mapfile -t kernel_pkgs < <(installed_kernels)
	((${#kernel_pkgs[@]} > 0)) || kernel_pkgs=(linux)

	if ((${#kernel_pkgs[@]} == 1)) && [[ ${kernel_pkgs[0]} == linux ]]; then
		printf 'Installing NVIDIA driver (nvidia-open) for kernel linux...\n'
		mapfile -t driver < <(dwm_packages arch gpu-nvidia)
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${driver[@]}"
		return 0
	fi

	for kernel_pkg in "${kernel_pkgs[@]}"; do
		headers+=("${kernel_pkg}-headers")
	done
	printf 'Installing NVIDIA driver (nvidia-open-dkms) for kernels: %s...\n' "${kernel_pkgs[*]}"
	mapfile -t driver < <(dwm_packages arch gpu-nvidia-dkms)
	arch-chroot "$TARGET" pacman -S --noconfirm --needed "${driver[@]}" "${headers[@]}"
}

# A listed AUR use (Sync Sprint 14, docs/AUR-PACKAGES.md): the legacy NVIDIA
# drivers, when the CachyOS repository cannot supply them (decision D-22). Each
# branch's packages come from one AUR base, nvidia-BRANCH-utils, pinned in
# dwm-aur.sh's table (#281) to a commit whose PKGBUILD was reviewed: its sources
# download from download.nvidia.com over HTTPS, each with a checksum, and its
# install script does no more than Arch's own nvidia-utils.

# install_legacy_nvidia_driver BRANCH DEVICE: the 580xx or 470xx driver, with the
# headers of every installed kernel (they are DKMS-only). From the CachyOS
# repository when the medium added it; otherwise built from the pinned AUR
# PKGBUILD by dwm-aur.sh as the new user (makepkg never runs as root), its
# dependencies installed by root between the fetch and the build. Any failure
# leaves nouveau in place and the rest of the install going: it returns 0 either
# way, having said which.
install_legacy_nvidia_driver() {
	local branch=$1 device=$2 base ref kernel_pkg build srcinfo package file list
	local -a packages kernel_pkgs headers=() built=() needed=() own=()
	local -a legacy_packages absent_before=() newly_installed=()

	mapfile -t packages < <(dwm_packages arch "gpu-nvidia-$branch")
	mapfile -t kernel_pkgs < <(installed_kernels)
	((${#kernel_pkgs[@]} > 0)) || kernel_pkgs=(linux)
	for kernel_pkg in "${kernel_pkgs[@]}"; do
		headers+=("${kernel_pkg}-headers")
	done

	if [[ -e $CACHYOS_MARKER ]]; then
		# Track both legacy branches, including DKMS packages so their utils
		# can be removed without ignoring dependencies or removing old packages.
		mapfile -t legacy_packages < <(
			dwm_packages arch gpu-nvidia-580xx
			dwm_packages arch gpu-nvidia-470xx
		)
		for package in "${legacy_packages[@]}"; do
			if ! arch-chroot "$TARGET" pacman -Qq "$package" >/dev/null 2>&1; then
				absent_before+=("$package")
			fi
		done
		printf 'Installing the NVIDIA %s driver for GPU 10de:%s from the CachyOS repository...\n' "$branch" "$device"
		if arch-chroot "$TARGET" pacman -S --noconfirm --needed "${packages[@]/#/cachyos/}" "${headers[@]}"; then
			return 0
		fi
		# A failed transaction can still have installed nouveau-blacklisting
		# utils. Remove only packages added by this attempt before falling back.
		for package in "${absent_before[@]}"; do
			if arch-chroot "$TARGET" pacman -Qq "$package" >/dev/null 2>&1; then
				newly_installed+=("$package")
			fi
		done
		if ((${#newly_installed[@]} > 0)); then
			arch-chroot "$TARGET" pacman -R --noconfirm "${newly_installed[@]}" ||
				note_warning 'Could not remove the newly installed legacy NVIDIA packages.'
		fi
		printf 'lyona-postinstall: the CachyOS repository could not supply it; building it from the AUR instead.\n'
	fi

	base=nvidia-$branch-utils
	if ! ref=$(bash "$REPO_SRC/scripts/dwm-aur.sh" pin "$base" 2>/dev/null); then
		note_warning "No pinned AUR source for the NVIDIA $branch driver; the open-source nouveau driver is in use instead."
		return 0
	fi
	printf 'Building the NVIDIA %s driver for GPU 10de:%s from the AUR (%s at %s)...\n' \
		"$branch" "$device" "$base" "${ref:0:12}"
	build=/var/tmp/lyona-nvidia-$branch
	as_user() {
		arch-chroot "$TARGET" runuser -u "$target_user" -- env HOME="$target_home" "$@"
	}
	# The one AUR helper (#281), from the live medium's checkout into the build
	# directory: it fetches the pinned commit and checks its sources as the new
	# user, root installs what it depends on, and it builds, again as the user.
	mapfile -t aur_build < <(dwm_packages arch aur-build)
	if arch-chroot "$TARGET" pacman -S --noconfirm --needed --asdeps "${aur_build[@]}" &&
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${headers[@]}" &&
		arch-chroot "$TARGET" rm -rf -- "$build" &&
		arch-chroot "$TARGET" install -d -o "$target_user" -g "$target_group" -m 700 -- "$build" &&
		arch-chroot "$TARGET" install -d -o "$target_user" -g "$target_group" -m 700 -- "$build/out" &&
		install -m 0644 -- "$REPO_SRC/scripts/dwm-aur.sh" "$TARGET$build/dwm-aur.sh" &&
		srcinfo=$(as_user bash "$build/dwm-aur.sh" fetch "$base" "$build/src"); then
		# The dependencies, less the packages this base itself builds, by name.
		mapfile -t own < <(sed -n -E 's/^pkgname = (.+)$/\1/p' <<<"$srcinfo")
		while IFS= read -r package; do
			package=${package%%[<>=]*}
			[[ -n $package && " ${own[*]} " != *" $package "* && " ${needed[*]} " != *" $package "* ]] &&
				needed+=("$package")
		done < <(sed -n -E 's/^[[:space:]]+(make)?depends = (.+)$/\2/p' <<<"$srcinfo")
		if { ((${#needed[@]} == 0)) || arch-chroot "$TARGET" pacman -S --noconfirm --needed --asdeps "${needed[@]}"; } &&
			list=$(as_user bash "$build/dwm-aur.sh" build "$build/src" "$build/out"); then
			# The branch's packages, of everything the base built.
			for package in "${packages[@]}"; do
				while IFS= read -r file; do
					if [[ ${file##*/} == "$package"-[0-9]* ]]; then built+=("$file"); fi
				done <<<"$list"
			done
		fi
	fi
	if ((${#built[@]} == ${#packages[@]})) &&
		arch-chroot "$TARGET" pacman -U --noconfirm --needed "${built[@]}"; then
		arch-chroot "$TARGET" rm -rf -- "$build"
		printf 'lyona-postinstall: the NVIDIA %s driver was built from the AUR. pacman -Syu does not update it; update it with yay.\n' "$branch"
		: >"$NVIDIA_AUR_MARKER"
		return 0
	fi
	arch-chroot "$TARGET" rm -rf -- "$build" || :
	note_warning "The NVIDIA $branch driver could not be built; the open-source nouveau driver is in use instead."
	return 0
}

# XLibre, the wizard's X server unless Xorg was chosen (#599): its signed
# repository and key, added to the new system before the GPU drivers, which
# then come from it (the package map names XLibre's drivers). The helper runs
# from a copy in the new system's /root, removed after; install.sh installs
# its own. A no-op with Xorg.
setup_x_server_repo() {
	local helper=/root/lyona-x-server status=0
	if [[ ${LYONA_X_SERVER:-xorg} != xlibre ]]; then
		printf 'lyona-postinstall: the X server is Xorg.\n'
		return 0
	fi
	install -Dm755 "$REPO_SRC/scripts/lyona-x-server" "$TARGET$helper" || return 1
	arch-chroot "$TARGET" env LYONA_X_SERVER_NONINTERACTIVE=1 "$helper" add-repo || status=$?
	rm -f -- "$TARGET$helper"
	return "$status"
}

install_gpu_drivers() {
	if ! command -v lspci >/dev/null 2>&1; then
		printf 'lyona-postinstall: lspci not found; skipping GPU driver detection.\n'
		return 0
	fi

	local gpu_info
	local -a driver
	gpu_info=$(lspci | grep -E "VGA|3D|Display" || true)

	if grep -qE "NVIDIA|GeForce" <<<"$gpu_info"; then
		if [[ ${LYONA_NVIDIA_DRIVER:-} == 1 ]]; then
			# The driver this card needs (Sync Sprint 14 S14-02).
			local branch device
			read -r branch device < <(nvidia_gpu_branch || printf 'unsupported unknown\n')
			case $branch in
			open) install_nvidia_driver ;;
			580xx | 470xx) install_legacy_nvidia_driver "$branch" "$device" ;;
			*) note_warning "No packaged NVIDIA driver supports GPU 10de:$device; the open-source nouveau driver is in use instead." ;;
			esac
		else
			printf 'lyona-postinstall: NVIDIA GPU detected; leaving the open-source nouveau driver in place.\n'
			printf 'lyona-postinstall: re-run with LYONA_NVIDIA_DRIVER=1 to opt into the proprietary NVIDIA driver instead.\n'
		fi
	elif grep -qE "Radeon|AMD" <<<"$gpu_info"; then
		printf 'Installing AMD GPU driver...\n'
		mapfile -t driver < <(dwm_packages arch gpu-amd)
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${driver[@]}"
	elif grep -qiE "Intel" <<<"$gpu_info"; then
		printf 'Installing Intel GPU driver...\n'
		mapfile -t driver < <(dwm_packages arch gpu-intel)
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${driver[@]}"
	else
		printf 'lyona-postinstall: no known GPU vendor detected; skipping driver install.\n'
	fi
}

install_networkmanager() {
	local -a network
	mapfile -t network < <(dwm_packages arch network)
	if ! arch-chroot "$TARGET" pacman -Qq "${network[@]}" >/dev/null 2>&1; then
		printf 'Installing NetworkManager...\n'
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${network[@]}"
	fi
	arch-chroot "$TARGET" systemctl enable NetworkManager.service
}

# The Wi-Fi country, from the timezone the wizard confirmed (#365): with
# regulatory.db alone the kernel still starts on the world domain until an
# access point names its country. A lyona-owned file, the same on every run;
# none for a timezone with no country (UTC), where the access point's country
# is used. A country set later in /etc/conf.d/wireless-regdom wins: its udev
# rule runs after cfg80211 loads.
set_wifi_country() {
	local conf="$TARGET/etc/modprobe.d/lyona-regdom.conf"
	if [[ -z ${LYONA_WIFI_COUNTRY:-} ]]; then
		rm -f -- "$conf"
		printf "lyona-postinstall: no Wi-Fi country for this timezone; the access point's country is used.\n"
		return 0
	fi
	if [[ ! $LYONA_WIFI_COUNTRY =~ ^[A-Z]{2}$ ]]; then
		printf 'lyona-postinstall: not a country code: %s\n' "$LYONA_WIFI_COUNTRY" >&2
		return 1
	fi
	install -d -m 0755 "$TARGET/etc/modprobe.d"
	printf '# Written by the lyona installer: the Wi-Fi regulatory country (#365).\noptions cfg80211 ieee80211_regdom=%s\n' \
		"$LYONA_WIFI_COUNTRY" >"$conf"
	chmod 0644 "$conf"
	printf 'Wi-Fi country set to %s.\n' "$LYONA_WIFI_COUNTRY"
}

setup_swap_if_needed() {
	local total_mem_kb
	total_mem_kb=$(awk '/MemTotal/{print $2}' /proc/meminfo)
	if ((total_mem_kb >= 8000000)); then
		return 0
	fi

	if arch-chroot "$TARGET" bash -c 'swapon --show --noheadings' 2>/dev/null | grep -q .; then
		printf 'lyona-postinstall: swap already active in target; skipping swapfile.\n'
		return 0
	fi
	if grep -qsE '\sswap\s' "$TARGET/etc/fstab"; then
		printf 'lyona-postinstall: swap entry already in fstab; skipping.\n'
		return 0
	fi

	printf 'Low-memory system detected (<8G RAM); creating a 2G swapfile...\n'
	install -d -m 0755 "$TARGET/opt/swap"
	if arch-chroot "$TARGET" findmnt -n -o FSTYPE / | grep -q btrfs; then
		arch-chroot "$TARGET" chattr +C /opt/swap
	fi
	dd if=/dev/zero of="$TARGET/opt/swap/swapfile" bs=1M count=2048 status=progress
	chmod 600 "$TARGET/opt/swap/swapfile"
	arch-chroot "$TARGET" mkswap /opt/swap/swapfile
	printf '/opt/swap/swapfile none swap sw 0 0\n' >>"$TARGET/etc/fstab"
}

install_qemu_guest_utils() {
	local virt
	# Asked here, on the live medium, not inside arch-chroot: there it answers
	# container-other, and no VM ever got the guest utilities (#310).
	virt=$(systemd-detect-virt --vm 2>/dev/null || true)

	case "$virt" in
	qemu | kvm) ;;
	*)
		printf 'lyona-postinstall: no QEMU/KVM hypervisor detected (systemd-detect-virt: %s); skipping guest utilities.\n' "${virt:-none}"
		return 0
		;;
	esac

	printf 'QEMU/KVM detected; installing guest utilities...\n'
	local -a guest
	mapfile -t guest < <(dwm_packages arch vm-guest)
	arch-chroot "$TARGET" pacman -S --noconfirm --needed "${guest[@]}"
	arch-chroot "$TARGET" systemctl enable qemu-guest-agent.service
	arch-chroot "$TARGET" systemctl enable spice-vdagentd.service
}

# The boot splash this medium boots with, on the new system: the generated lyona
# Plymouth theme over `quiet splash`, and on an encrypted disk the passphrase
# prompt drawn by it. Measured in a VM, LightDM starts about 0.1 s later with
# it. The plymouth hook goes after udev (or systemd), and so before encrypt,
# before the package is installed: the package's own pacman hook then builds
# the initramfs once, with the splash in it. `splash` reaches GRUB's default
# command line through a drop-in of its own, like the GRUB theme's menu
# settings; install.sh's GRUB theme step regenerates grub.cfg after this (#246).
# Cosmetic: a failure puts the hooks back and is a warning, and the system boots
# as archinstall left it. docs/src/install.md says how to turn it off.
install_boot_splash() {
	# LYONA_MEDIUM_ROOT: where the medium's files are read from, for the tests.
	local medium=${LYONA_MEDIUM_ROOT:-} theme=/usr/share/plymouth/themes/lyona
	local conf=$TARGET/etc/mkinitcpio.conf dropin=$TARGET/etc/default/grub.d/90-lyona-splash.cfg backup= saved=0
	local -a splash
	if [[ ! -f $medium$theme/lyona.plymouth || ! -f $medium/etc/plymouth/plymouthd.conf ]]; then
		note_warning 'This medium has no lyona boot splash; the new system boots without one.'
		return 0
	fi
	mapfile -t splash < <(dwm_packages arch boot-splash)
	# One chain, so that any failure in it, the copies and the drop-in too, is
	# the warning below rather than a failed step: run_logged runs under errexit.
	# Already installed (a Retry), the package builds nothing: one build then.
	# The package's stock plymouthd.conf is set aside as .pacnew because lyona's
	# was there first; the initramfs build reads the theme from lyona's.
	# shellcheck disable=SC2016 # expanded by grub-mkconfig
	if backup=$(mktemp) && cp -p -- "$conf" "$backup" && saved=1 &&
		install -d -m 0755 "$TARGET$theme" &&
		install -m 0644 "$medium$theme"/* "$TARGET$theme/" &&
		install -Dm 0644 "$medium/etc/plymouth/plymouthd.conf" "$TARGET/etc/plymouth/plymouthd.conf" &&
		{ grep -Eq '^HOOKS=\(.*\<plymouth\>' "$conf" ||
			sed -i -E '/^HOOKS=\(/ s/\<(udev|systemd)\>/& plymouth/' "$conf"; } &&
		grep -Eq '^HOOKS=\(.*\<plymouth\>' "$conf" &&
		arch-chroot "$TARGET" pacman -S --noconfirm --needed "${splash[@]}" &&
		{ splash_in_initramfs || { arch-chroot "$TARGET" mkinitcpio -P && splash_in_initramfs; }; } &&
		rm -f -- "$TARGET/etc/plymouth/plymouthd.conf.pacnew" &&
		install -d -m 0755 "$TARGET/etc/default/grub.d" &&
		printf '%s\n' '# The lyona boot splash (lyona-postinstall.sh); delete this file to turn it off.' \
			'GRUB_CMDLINE_LINUX_DEFAULT="${GRUB_CMDLINE_LINUX_DEFAULT} splash"' >"$dropin"; then
		rm -f -- "$backup"
		printf 'Boot splash: Plymouth, the lyona theme.\n'
		return 0
	fi
	# The hooks as they were and the initramfs rebuilt from them, no drop-in. The
	# theme files, and plymouth when it was installed, stay: without the hook
	# and `splash` they do nothing at boot.
	rm -f -- "$dropin" || :
	if ((saved)) && ! cmp -s -- "$backup" "$conf"; then
		cp -p -- "$backup" "$conf" || :
		arch-chroot "$TARGET" mkinitcpio -P || :
	fi
	[[ -z $backup ]] || rm -f -- "$backup" || :
	note_warning 'The boot splash could not be set up; the new system boots without it.'
	return 0
}

# splash_in_initramfs: every initramfs on the new system carries Plymouth.
splash_in_initramfs() {
	local image found=1
	for image in "$TARGET"/boot/initramfs-*.img; do
		[[ -f $image ]] || continue
		arch-chroot "$TARGET" lsinitcpio -- "/boot/${image##*/}" | grep 'plymouthd$' >/dev/null || return 1
		found=0
	done
	return "$found"
}

# yay-bin (#328): built from its pinned PKGBUILD as the new user before the
# install's passwordless sudo exists, so nothing in the build can reach root,
# and installed by root from the built package. makepkg's
# The AUR build prerequisites come first, from the official repositories, by
# the shared map's aur-build profile. install.sh is then told to leave yay
# alone, so it never builds it under that sudo. The build itself is
# scripts/install-yay --build-only, the one place yay is built (#339).
install_yay() {
	local build=/var/tmp/lyona-yay package status=0
	local -a aur_build
	mapfile -t aur_build < <(dwm_packages arch aur-build)
	arch-chroot "$TARGET" pacman -S --needed --noconfirm "${aur_build[@]}" || return 1
	arch-chroot "$TARGET" rm -rf -- "$build"
	arch-chroot "$TARGET" install -d -o "$target_user" -g "$target_group" -m 700 -- "$build"
	package=$(arch-chroot "$TARGET" runuser -u "$target_user" -- env HOME="$target_home" \
		"$target_home/$checkout_rel/scripts/install-yay" --build-only "$build") || status=$?
	if ((status == 0)) && [[ $package == "$build"/yay-bin-*.pkg.tar.* ]]; then
		arch-chroot "$TARGET" pacman -U --noconfirm --needed -- "$package" || status=$?
	else
		((status != 0)) || status=1
	fi
	arch-chroot "$TARGET" rm -rf -- "$build" || :
	return "$status"
}

export -f note_warning dwm_packages dwm_x86_64_only dwm_aarch64_only add_cachyos_repositories install_cachyos_kernel drop_fallback_initramfs \
	dwm_x_server dwm_x_server_packages \
	check_mirror_dns trust_alarm_keyring keep_vmlinuz_linux add_firmware_boot_entry use_display_console \
	install_snapdragon_support \
	installed_kernels lyona_nvidia_branch nvidia_gpu_branch install_nvidia_driver \
	install_legacy_nvidia_driver setup_x_server_repo install_gpu_drivers set_wifi_country \
	install_boot_splash splash_in_initramfs \
	install_networkmanager setup_swap_if_needed install_qemu_guest_utils install_yay

mountpoint -q "$TARGET" || fail "$TARGET is not a mounted target root. Complete a base Arch install to $TARGET first (e.g. with archinstall), then re-run this script."
[[ -d $REPO_SRC ]] || fail "checkout not found at $REPO_SRC (this script expects to run from the lyona live medium)."
command -v arch-chroot >/dev/null 2>&1 || fail "arch-chroot is required (part of arch-install-scripts)."

target_user=$(
	awk -F: '$3 >= 1000 && $3 < 60000 && $6 ~ "^/home/" && $7 !~ /(nologin|false)$/ { print $1; exit }' \
		"$TARGET/etc/passwd"
)
[[ -n $target_user ]] || fail "No regular user was found in $TARGET/etc/passwd. Create one (archinstall does this) before running this script."

# Root has no password of its own and cannot log in: the user administers
# through sudo (decision R16-18). Locked whatever the base system's default.
arch-chroot "$TARGET" passwd -l root >/dev/null
target_home=$(arch-chroot "$TARGET" getent passwd "$target_user" | cut -d: -f6)
target_group=$(arch-chroot "$TARGET" id -gn "$target_user")
# The steps run in fresh shells (run_logged); the legacy NVIDIA build needs these.
# The new user's copy of this checkout, relative to their home: a source
# directory, not ~/.local/share/lyona, which holds lyona's per-user data and
# which updates back up (Sync Sprint 16 R16-54).
checkout_rel=.local/src/lyona
export target_user target_home target_group lyona_nvidia_table checkout_rel
target_repo_dir="$target_home/$checkout_rel"

# A Retry starts a fresh list.
: >"$LYONA_WARNINGS"
# The mirrors the wizard ranked (#249), so the new system keeps downloading
# from them. archinstall copied this medium's mirrorlist already; this makes
# sure of it, whatever archinstall does.
if [[ -e $LYONA_MIRRORS_MARKER ]]; then
	if install -Dm644 /etc/pacman.d/mirrorlist "$TARGET/etc/pacman.d/mirrorlist" >>"$LOG_FILE" 2>&1; then
		log_step "Copied the ranked mirrorlist to $TARGET"
	else
		note_warning "The ranked mirrorlist was not copied to the new system; it uses the default mirrors." >>"$LOG_FILE"
	fi
fi
# Every run_logged step below, the yay and install.sh ones too (Sync Sprint 16
# R16-29). lyona-upgrade-all, Topgrade's replacement (#569), comes with
# install.sh's build, so it has no step of its own.
set_total_steps 13
# aarch64 adds five, the indented run_logged calls below: the kernel copy GRUB
# boots, Arch Linux ARM's keys, the firmware boot entry, the console on the
# display, and the Snapdragon X laptop's device tree (a no-op elsewhere).
[[ $MACHINE_ARCH != aarch64 ]] || set_total_steps 18
# From the first step (#266): what a failure before install.sh leaves.
LYONA_RECOVER_HINT="The base Arch system is installed on $TARGET; lyona's own steps did not finish. Choose Retry to run them again."
# The CachyOS step first: the new system's pacman.conf already lists the CachyOS
# repositories (archinstall copied this medium's), and this step trusts their
# key there. Updating first failed every sync with "unknown trust" (Sync Sprint
# 16, found in a VM once the wizard's CachyOS step ran again).
# Before the first download, the CachyOS step's included (ARM2-04).
run_logged "Checking the package mirror's name..." check_mirror_dns
run_logged "Adding the CachyOS repositories..." add_cachyos_repositories
if [[ $MACHINE_ARCH == aarch64 ]]; then
	run_logged "Keeping the kernel where GRUB finds it..." keep_vmlinuz_linux
	run_logged "Checking Arch Linux ARM's keys..." trust_alarm_keyring
fi
run_logged "Updating the new system..." arch-chroot "$TARGET" pacman -Syu --noconfirm
run_logged "Checking the kernel..." install_cachyos_kernel
if [[ $MACHINE_ARCH == aarch64 ]] &&
	! run_logged "Adding a firmware boot entry..." add_firmware_boot_entry; then
	note_warning "No firmware boot entry was added; if the machine starts its firmware shell instead of lyona, choose the disk in its boot menu." >/dev/null
fi
if [[ $MACHINE_ARCH == aarch64 ]]; then
	run_logged "Putting the console on the display..." use_display_console
	if ! run_logged "Setting up a Snapdragon X laptop..." install_snapdragon_support; then
		note_warning "The Snapdragon X laptop's device tree or firmware was not set up; it may not boot or lack sound and graphics." >/dev/null
	fi
fi
# The wizard's answer; run on its own, the same default: XLibre, and Xorg
# with the proprietary NVIDIA driver and on aarch64. If XLibre's repository
# cannot be added: Xorg, said, so install.sh does not try again.
case $MACHINE_ARCH:${LYONA_X_SERVER:-} in
x86_64:xlibre | x86_64:xorg) ;;
x86_64:)
	LYONA_X_SERVER=xlibre
	[[ ${LYONA_NVIDIA_DRIVER:-} != 1 ]] || LYONA_X_SERVER=xorg
	;;
*) LYONA_X_SERVER=xorg ;;
esac
export LYONA_X_SERVER
if ! run_logged "Setting up the X server..." setup_x_server_repo; then
	LYONA_X_SERVER=xorg
	note_warning "XLibre's repository could not be added; the new system uses Xorg. To switch later: sudo lyona-x-server use xlibre" >/dev/null
fi
run_logged "Installing GPU drivers..." install_gpu_drivers
run_logged "Configuring NetworkManager..." install_networkmanager
if ! run_logged "Setting the Wi-Fi country..." set_wifi_country; then
	note_warning "The Wi-Fi country was not set; set WIRELESS_REGDOM in /etc/conf.d/wireless-regdom after the first boot." >/dev/null
fi
# The Wi-Fi the wizard connected with, so the first boot is online (#237). In
# this shell, not run_logged's: the passphrase is read here, and what is said
# about it (never the passphrase) goes to the log.
if ! wifi_carry_over "$TARGET" >>"$LOG_FILE" 2>&1; then
	note_warning "The Wi-Fi network was not saved for the new system; connect to it again after the first boot."
fi
run_logged "Checking swap..." setup_swap_if_needed
run_logged "Checking for a QEMU/KVM hypervisor..." install_qemu_guest_utils
# After the kernel and driver steps, before install.sh, whose GRUB theme step
# regenerates grub.cfg with the splash's `splash`.
run_logged "Setting up the boot splash..." install_boot_splash

chmod +x "$REPO_SRC/install.sh"
find "$REPO_SRC/scripts" -maxdepth 1 -type f -exec chmod +x {} +

say --foreground $COLOR_ACCENT -- "-> Copying checkout to $TARGET$target_repo_dir..."
for xdg_dir in "$target_home/.local" "$target_home/.local/share" "$target_home/.local/src" "$target_home/.config"; do
	install -d -m 0755 "$TARGET$xdg_dir"
	arch-chroot "$TARGET" chown "$target_user:$target_group" "$xdg_dir"
done
rm -rf "${TARGET:?}$target_repo_dir"
cp -a "$REPO_SRC" "$TARGET$target_repo_dir"
arch-chroot "$TARGET" chown -R "$target_user:$target_group" "$target_repo_dir"

if ! run_logged "Installing yay from the AUR..." install_yay; then
	say --foreground "$COLOR_DANGER" -- "-> yay was not installed; after logging in, run ~/$checkout_rel/install.sh to add it."
	note_warning "yay was not installed; after logging in, run ~/$checkout_rel/install.sh to add it." >/dev/null
fi

# Passwordless sudo, only while install.sh runs as the new user. It is removed
# however the run ends (lyona-ui.sh's clean-up), and a stale copy from an
# earlier, failed run is removed first (Sync Sprint 16 R16-01).
install_sudoers="$TARGET/etc/sudoers.d/90-lyona-install"
# A power-off or a kill skips that clean-up: systemd-tmpfiles then removes the
# rule at the next boot, and this entry with it (#328). Removed with the rule
# when the run ends normally.
install_sudoers_tmpfiles="$TARGET/etc/tmpfiles.d/lyona-install-sudoers.conf"
LYONA_CLEANUP_FILES+=("$install_sudoers" "$install_sudoers_tmpfiles")
rm -f -- "$install_sudoers"
install -Dm 0644 /dev/null "$install_sudoers_tmpfiles"
printf '%s\n' 'r /etc/sudoers.d/90-lyona-install' 'r /etc/tmpfiles.d/lyona-install-sudoers.conf' \
	>"$install_sudoers_tmpfiles"
install -m 0440 /dev/null "$install_sudoers"
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$target_user" >"$install_sudoers"
LYONA_RECOVER_HINT="The base Arch system is installed on $TARGET, but lyona is not finished. Choose Retry to run the lyona install again. Or reboot, log in as $target_user, and run ~/$checkout_rel/install.sh."

# UPDATE-001 install provenance: the live medium's own build already computed
# a commit for /etc/lyona-iso-release (scripts/build-lyona-arch-iso.sh); carry
# it through to the target so an ISO-installed machine records a real commit
# and LYONA_SOURCE=iso, not "unknown". `su -` starts a login shell that resets
# the environment, so these are passed inside the command string, not
# exported beforehand.
iso_commit=unknown
if [[ -r /etc/lyona-iso-release ]]; then
	iso_commit=$(awk -F= '$1 == "LYONA_ISO_COMMIT" { print $2; exit }' /etc/lyona-iso-release)
	[[ -n $iso_commit ]] || iso_commit=unknown
fi
install -Dm644 /etc/lyona-iso-release "$TARGET/etc/lyona-iso-release" 2>/dev/null || true

# The X server chosen above, by name: install.sh's own default would switch a
# system that fell back to Xorg. aarch64 has no choice to pass.
x_server_arg=
[[ $MACHINE_ARCH != x86_64 ]] || x_server_arg=" --x-server $LYONA_X_SERVER"

# install.sh's own warnings, from what it adds to the log.
log_mark=$(wc -l <"$LOG_FILE" 2>/dev/null || printf '0')
# It downloads the whole desktop: shown beside the elapsed time (#291).
LYONA_STEP_EXPECT="usually 5-30 minutes"
run_logged "Running install.sh --profile full as $target_user..." \
	arch-chroot "$TARGET" su - "$target_user" -c \
	"cd \"\$HOME/$checkout_rel\" && env LYONA_SOURCE=iso LYONA_COMMIT=$iso_commit ./install.sh --non-interactive --profile full --skip-yay$x_server_arg"

rm -f -- "$install_sudoers" "$install_sudoers_tmpfiles"
# The first keys, shown once at the first login (#295): the session's autostart
# turns this marker into a notification, then removes it.
# shellcheck disable=SC2016 # expanded by the inner sh, as the user
arch-chroot "$TARGET" runuser -u "$target_user" -- env HOME="$target_home" \
	sh -c 'mkdir -p "$HOME/.local/state/lyona" && : >"$HOME/.local/state/lyona/first-login-keys"' || :
tail -n "+$((log_mark + 1))" "$LOG_FILE" | sed 's/\x1b\[[0-9;]*m//g' |
	sed -n 's/^\[WARN\] /install.sh: /p' >>"$LYONA_WARNINGS" || :
# shellcheck disable=SC2034 # read by lyona-ui.sh's recovery menu
LYONA_RECOVER_HINT="lyona is installed on $TARGET. Only the last steps failed; after rebooting, log in as $target_user."

arch-chroot "$TARGET" bash -c '
	find /usr/share/xsessions -mindepth 1 -maxdepth 1 -type f ! -name dwm.desktop -delete 2>/dev/null || true
	find /usr/share/wayland-sessions -mindepth 1 -maxdepth 1 -type f -delete 2>/dev/null || true
	if systemctl -q list-unit-files lightdm.service >/dev/null 2>&1; then
		systemctl enable lightdm.service
	fi
	systemctl enable power-profiles-daemon.service 2>/dev/null || true
	# bluez does not enable its own service (#380).
	if systemctl -q list-unit-files bluetooth.service >/dev/null 2>&1; then
		systemctl enable bluetooth.service
	fi
	# Nor do cups and avahi, which finds network printers (#620). A masked
	# unit is left alone.
	for unit in cups.socket cups.path avahi-daemon.service; do
		if systemctl -q list-unit-files "$unit" >/dev/null 2>&1 &&
			[[ $(systemctl is-enabled "$unit" 2>/dev/null) != masked* ]]; then
			systemctl enable "$unit"
		fi
	done
	systemctl set-default graphical.target
'

# Where the time went, the wizard's archinstall step included (#250).
write_step_summary lyona-install lyona-postinstall >>"$LOG_FILE" 2>/dev/null || :

# The log, root-only, where it can be read after the reboot.
install -Dm600 "$LOG_FILE" "$TARGET/var/log/lyona-postinstall.log" 2>/dev/null || :

echo
if [[ -s $LYONA_WARNINGS ]]; then
	reboot_note="Read the notes below, then press Enter to reboot."
else
	reboot_note="Rebooting automatically in 15 seconds."
fi
say --border rounded --border-foreground $COLOR_OK --foreground $COLOR_OK --bold --padding "1 2" \
	"lyona installed into $TARGET for $target_user." \
	"$reboot_note"
echo
if [[ -s $LYONA_WARNINGS ]]; then
	say --foreground "$COLOR_DANGER" --bold "Not everything went as chosen:"
	while IFS= read -r warning; do
		say --foreground "$COLOR_DANGER" "  - $warning"
	done <"$LYONA_WARNINGS"
	say --foreground "$COLOR_DIM" "The full log is /var/log/lyona-postinstall.log on the new system (root only)."
	echo
fi
if [[ -e $NVIDIA_AUR_MARKER ]]; then
	say --foreground "$COLOR_ACCENT" \
		"The NVIDIA driver was built from the AUR: pacman -Syu does not update it. Update it with yay."
	echo
fi
# The keys a newcomer needs first (#295); the first login says them again.
say --foreground "$COLOR_ACCENT" \
	"After logging in: Super+/ shows every key, Super+R opens the app launcher, Super+F1 the Control Center."
echo
# Not "remove it now": this live system may still be running from the medium,
# and pulling it out before the reboot crashed the reboot (Sync Sprint 16,
# found in a VM). The new disk comes first in the boot order archinstall sets.
say --foreground "$COLOR_DIM" \
	"Leave the install medium in until the screen goes dark. If the installer starts again instead of lyona, remove the medium and restart."

if [[ -s $LYONA_WARNINGS ]]; then
	read -r -p "Press Enter to reboot. " _ || :
else
	sleep 15
fi
systemctl reboot
