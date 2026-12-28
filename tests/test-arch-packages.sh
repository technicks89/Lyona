#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
# The package map's Xorg names, which are Arch's (#599): on a machine that
# runs XLibre the map names XLibre's packages, from XLibre's own repository.
LYONA_X_SERVER=xorg
export LYONA_X_SERVER
work=$(mktemp -d)
trap 'find "$work" -depth -delete' EXIT

for command_name in pacman sort comm awk; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'Missing required Arch package-check command: %s\n' \
			"$command_name" >&2
		exit 1
	fi
done

# shellcheck source=scripts/dwm-utils.sh
source "$repo/scripts/dwm-utils.sh"
# shellcheck source=scripts/dwm-packages.sh
source "$repo/scripts/dwm-packages.sh"

# Arch Linux, or Arch Linux ARM on aarch64: the map resolves for the host, and
# the host's repositories check it.
if ! is_arch_family; then
	printf 'Arch package validation requires Arch Linux; detected %s.\n' \
		"$DISTRO_NAME" >&2
	exit 1
fi

mapfile -t packages < <(
	{
		dwm_packages arch required
		dwm_packages arch desktop
		dwm_packages arch browser
		dwm_packages arch system-management
		dwm_packages arch system-management-optional
	} | awk 'NF' | sort -u
)
if ((${#packages[@]} == 0)); then
	printf 'Arch package map returned no required, desktop, or system-management packages.\n' >&2
	exit 1
fi
# Printing needs both (#620): without nss-mdns, install.sh leaves .local
# printer names unresolved with only an information line.
for package in cups nss-mdns; do
	grep -Fxq "$package" <<<"$(dwm_packages arch system-management)" || {
		printf 'system-management does not install %s, which printing needs.\n' "$package" >&2
		exit 1
	}
done

printf '%s\n' "${packages[@]}" >"$work/expected"
: >"$work/available"
for package in "${packages[@]}"; do
	if pacman -Si -- "$package" >/dev/null 2>&1; then
		printf '%s\n' "$package" >>"$work/available"
	fi
done
sort -u -o "$work/available" "$work/available"
comm -23 "$work/expected" "$work/available" >"$work/missing"
if [[ -s $work/missing ]]; then
	printf 'Unavailable Arch package-map entries:\n' >&2
	sed 's/^/  /' "$work/missing" >&2
	exit 1
fi

mkdir -p "$work/bin"
cat >"$work/bin/pacman" <<'EOF'
#!/bin/sh
[ "$*" = '-Qq power-profiles-daemon' ] || exit 2
[ "${DWM_TEST_PPD_PROVIDER:-0}" = 1 ]
EOF
chmod +x "$work/bin/pacman"

installed_provider_packages=$(PATH="$work/bin:$PATH" DWM_TEST_PPD_PROVIDER=1 bash -c '
	. "$1"
	DISTRO_FAMILY=arch
	install_packages() { printf "%s\n" "$@"; }
	dwm_install_package_profile desktop
' _ "$repo/scripts/dwm-packages.sh")
if grep -Fxq power-profiles-daemon <<<"$installed_provider_packages"; then
	printf 'Existing Power Profiles provider would be replaced.\n' >&2
	exit 1
fi
grep -Fxq upower <<<"$installed_provider_packages"
grep -Fxq inotify-tools <<<"$installed_provider_packages"

missing_provider_packages=$(PATH="$work/bin:$PATH" DWM_TEST_PPD_PROVIDER=0 bash -c '
	. "$1"
	DISTRO_FAMILY=arch
	install_packages() { printf "%s\n" "$@"; }
	dwm_install_package_profile desktop
' _ "$repo/scripts/dwm-packages.sh")
grep -Fxq power-profiles-daemon <<<"$missing_provider_packages"

# The browser (#240): LibreWolf (#595), Firefox on aarch64 (Arch Linux ARM has
# no librewolf), unless the user's default https handler is another browser
# that is installed. On x86_64 that includes Firefox, Lyona's browser before
# #595: an existing account keeps it, and no second browser is added.
# Pinned to x86_64, so the test reads the same on Arch Linux ARM.
recommended_packages=$(ARCH=x86_64 dwm_packages arch recommended)
grep -Fxq librewolf <<<"$recommended_packages" ||
	{
		printf 'librewolf is not in the recommended packages.\n' >&2
		exit 1
	}
! grep -Fxq firefox <<<"$recommended_packages" || {
	printf 'firefox is still in the x86_64 recommended packages.\n' >&2
	exit 1
}
[[ $(ARCH=aarch64 dwm_packages arch browser) == firefox ]] || {
	printf 'aarch64 does not keep firefox as its browser.\n' >&2
	exit 1
}
cat >"$work/bin/xdg-mime" <<'EOF'
#!/bin/sh
[ "$*" = 'query default x-scheme-handler/https' ] || exit 2
[ -n "${DWM_TEST_BROWSER:-}" ] && printf '%s\n' "$DWM_TEST_BROWSER"
exit 0
EOF
chmod +x "$work/bin/xdg-mime"
mkdir -p "$work/share/applications"
for browser in chromium firefox librewolf; do
	printf '[Desktop Entry]\nType=Application\nExec=%s %%U\n' "$browser" >"$work/share/applications/$browser.desktop"
	printf '#!/bin/sh\nexit 0\n' >"$work/bin/$browser"
	chmod +x "$work/bin/$browser"
done
# A leftover entry whose browser was removed.
printf '[Desktop Entry]\nType=Application\nExec=/opt/gone/browser %%U\n' >"$work/share/applications/gone.desktop"
browser_install() { # DEFAULT-BROWSER [ARCH]
	# shellcheck disable=SC2016 # expanded by the inner shell
	PATH="$work/bin:$PATH" DWM_TEST_BROWSER="$1" ARCH="${2:-x86_64}" XDG_DATA_HOME="$work/none" XDG_DATA_DIRS="$work/share" bash -c '
		. "$1"
		DISTRO_FAMILY=arch
		install_packages() { printf "INSTALL %s\n" "$*"; }
		dwm_install_package_profile browser
	' _ "$repo/scripts/dwm-packages.sh" 2>&1
}
for case in '' librewolf.desktop removed.desktop gone.desktop; do
	out=$(browser_install "$case")
	[[ $out == 'INSTALL librewolf' ]] || {
		printf 'LibreWolf was not installed with the default browser %s: %s\n' "${case:-unset}" "$out" >&2
		exit 1
	}
done
for case in chromium firefox; do
	out=$(browser_install "$case.desktop")
	[[ $out == "Keeping the default browser ($case.desktop); skipping librewolf." ]] || {
		printf 'LibreWolf was installed beside the default browser %s: %s\n' "$case" "$out" >&2
		exit 1
	}
done
# On aarch64 Firefox is Lyona's own browser: installed, also when it is
# already the default.
for case in '' firefox.desktop; do
	out=$(browser_install "$case" aarch64)
	[[ $out == 'INSTALL firefox' ]] || {
		printf 'Firefox was not installed on aarch64 with the default browser %s: %s\n' "${case:-unset}" "$out" >&2
		exit 1
	}
done

# Several profiles must resolve to a single transaction, with no package
# repeated across them.
batched=$(bash -c '
	. "$1"
	. "$2"
	DISTRO_FAMILY=arch
	calls=0
	install_packages() {
		calls=$((calls + 1))
		printf "CALL%s %s\n" "$calls" "$*"
	}
	dwm_install_package_profile build x11 runtime-required
' _ "$repo/scripts/dwm-utils.sh" "$repo/scripts/dwm-packages.sh")
if [[ $(printf '%s\n' "$batched" | grep -c '^CALL') -ne 1 ]]; then
	printf 'Required profiles were installed in more than one transaction:\n%s\n' \
		"$batched" >&2
	exit 1
fi
batched_packages=$(printf '%s\n' "$batched" | sed 's/^CALL1 //' | tr ' ' '\n')
if [[ $(printf '%s\n' "$batched_packages" | sort | uniq -d | wc -l) -ne 0 ]]; then
	printf 'Batched transaction repeats a package:\n%s\n' \
		"$(printf '%s\n' "$batched_packages" | sort | uniq -d)" >&2
	exit 1
fi
grep -Fxq make <<<"$batched_packages"
grep -Fxq xorg-server <<<"$batched_packages"

# #247: dwm_install_batch installs every package as one pacman -Syu --needed
# transaction, required first and each once. Missing optional packages are
# retried without, once; a missing required one fails, with no retry. pacman and
# sudo are stubs: pacman logs each call, and on the call numbered STUB_FAIL_CALL
# reports STUB_NOT_FOUND as not found (or fails plainly without them).
batch_work=$(mktemp -d)
cat >"$batch_work/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF
cat >"$batch_work/pacman" <<'EOF'
#!/bin/bash
calls=$(($(cat "$STUB_DIR/calls" 2>/dev/null || echo 0) + 1))
printf '%s\n' "$calls" >"$STUB_DIR/calls"
printf 'LC_ALL=%s pacman %s\n' "${LC_ALL:-}" "$*" >>"$STUB_DIR/pacman.log"
[[ $calls == "${STUB_FAIL_CALL:-0}" ]] || exit 0
for name in ${STUB_NOT_FOUND:-}; do printf 'error: target not found: %s\n' "$name" >&2; done
exit 1
EOF
chmod +x "$batch_work/sudo" "$batch_work/pacman"
batch() { # FLAGS REQUIRED OPTIONAL: prints the skipped packages, then the status
	rm -f "$batch_work/calls" "$batch_work/pacman.log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	# A German locale: pacman must still be run in C, for its error messages.
	env PATH="$batch_work:$PATH" STUB_DIR="$batch_work" LANG=de_DE.UTF-8 LC_ALL=de_DE.UTF-8 bash -c '
		set -u
		. "$1"
		. "$2"
		DISTRO_FAMILY=arch
		read -ra required <<<"$4"
		read -ra optional <<<"$5"
		status=0
		dwm_install_batch $3 required optional || status=$?
		printf "SKIPPED %s\nSTATUS %s\n" "${DWM_BATCH_SKIPPED[*]}" "$status"
	' _ "$repo/scripts/dwm-utils.sh" "$repo/scripts/dwm-packages.sh" "$@" 2>"$batch_work/err"
}
batch_fail() {
	printf '%s\n' "$1" >&2
	cat "$batch_work/pacman.log" "$batch_work/err" >&2 2>/dev/null
	exit 1
}
out=$(batch --noconfirm 'make xorg-server' 'ghostty make maim')
[[ $out == $'SKIPPED \nSTATUS 0' ]] || batch_fail "a full batch: $out"
[[ $(cat "$batch_work/pacman.log") == 'LC_ALL=C pacman -Syu --needed --noconfirm -- make xorg-server ghostty maim' ]] ||
	batch_fail 'the batch is not one pacman -Syu --needed transaction, required first, each package once'
batch '' 'make' 'maim' >/dev/null
[[ $(cat "$batch_work/pacman.log") == 'LC_ALL=C pacman -Syu --needed -- make maim' ]] ||
	batch_fail 'an interactive batch was given --noconfirm'
out=$(STUB_FAIL_CALL=1 STUB_NOT_FOUND='absent-one absent-two' batch --noconfirm 'make' 'absent-one maim absent-two')
[[ $out == $'SKIPPED absent-one absent-two\nSTATUS 0' ]] || batch_fail "missing optional packages: $out"
[[ $(cat "$batch_work/pacman.log") == $'LC_ALL=C pacman -Syu --needed --noconfirm -- make absent-one maim absent-two\nLC_ALL=C pacman -Syu --needed --noconfirm -- make maim' ]] ||
	batch_fail 'missing optional packages were not retried once without them'
grep -Fq 'Not in the enabled repositories, so left out: absent-one absent-two. Retrying once without them.' "$batch_work/err" ||
	batch_fail 'the retry was not said'
out=$(STUB_FAIL_CALL=1 STUB_NOT_FOUND='make absent-one' batch --noconfirm 'make' 'absent-one maim')
[[ $out == $'SKIPPED \nSTATUS 1' ]] || batch_fail "a missing required package: $out"
[[ $(wc -l <"$batch_work/pacman.log") == 1 ]] || batch_fail 'a missing required package was retried'
grep -Fq 'A required package is not in the enabled repositories: make' "$batch_work/err" ||
	batch_fail 'a missing required package was not named'
out=$(STUB_FAIL_CALL=1 batch --noconfirm 'make' 'maim')
[[ $out == $'SKIPPED \nSTATUS 1' && $(wc -l <"$batch_work/pacman.log") == 1 ]] ||
	batch_fail "a failure that is not a missing target was retried, or passed: $out"
out=$(STUB_FAIL_CALL=2 STUB_NOT_FOUND=absent batch --noconfirm 'make' 'maim')
[[ $out == $'SKIPPED \nSTATUS 0' ]] || batch_fail "a later call failing changed the first: $out"
rm -rf "$batch_work"

# dwm_repair_qt_set: Qt modules from two Qt releases (CachyOS part way through a
# Qt update) are installed again from [extra], all one release; matching ones,
# whatever the repository, are left alone. pacman is a stub: -Q prints
# STUB_INSTALLED, -Sl extra prints STUB_EXTRA, and -S is logged, failing when
# STUB_FAIL_INSTALL is set.
qt_work=$(mktemp -d)
cat >"$qt_work/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF
cat >"$qt_work/pacman" <<'EOF'
#!/bin/bash
[[ ${STUB_FAIL_LIST:-} != "$1" ]] || exit 1
case "$1" in
-Q) printf '%s\n' "${STUB_INSTALLED:-}" ;;
-Sl) [[ ${2:-} == extra ]] && while read -r line; do [[ -n $line ]] && printf 'extra %s\n' "$line"; done <<<"${STUB_EXTRA:-}" ;;
-S)
	printf 'LC_ALL=%s pacman %s\n' "${LC_ALL:-}" "$*" >>"$STUB_DIR/pacman.log"
	[[ -z ${STUB_FAIL_INSTALL:-} ]]
	;;
*) exit 2 ;;
esac
EOF
chmod +x "$qt_work/sudo" "$qt_work/pacman"
qt_extra='qt6-base 6.12.0-2
qt6-declarative 6.12.0-1
qt6-svg 6.12.0-1
qt6-webengine 6.12.0-1
qt6-avif-image-plugin 0.9.0-1'
qt_repair() { # FLAGS INSTALLED: prints DWM_QT_REPAIRED, then the status
	rm -f "$qt_work/pacman.log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	env PATH="$qt_work:$PATH" STUB_DIR="$qt_work" STUB_INSTALLED="$2" STUB_EXTRA="$qt_extra" bash -c '
		set -u
		. "$1"
		status=0
		dwm_repair_qt_set $2 || status=$?
		printf "REPAIRED %s\nSTATUS %s\n" "${DWM_QT_REPAIRED[*]}" "$status"
	' _ "$repo/scripts/dwm-packages.sh" "$1" 2>"$qt_work/err"
}
qt_fail() {
	printf 'dwm_repair_qt_set: %s\n' "$1" >&2
	cat "$qt_work/pacman.log" "$qt_work/err" >&2 2>/dev/null
	exit 1
}
# CachyOS behind Arch but whole: one release, so nothing is installed.
out=$(qt_repair --noconfirm $'linux 7.2.9-1\nqt6-base 6.11.2-3.1\nqt6-declarative 6.11.2-2.1\nqt6-svg 6.11.2-1.1')
[[ $out == $'REPAIRED \nSTATUS 0' && ! -e $qt_work/pacman.log ]] || qt_fail "a matching set was installed again: $out"
# Part way through: the modules on Arch's qt6-base release, from [extra]; a
# plugin with its own version is left alone, and nothing not installed is added.
out=$(qt_repair --noconfirm $'qt6-avif-image-plugin 0.9.0-1.1\nqt6-base 6.11.2-3.1\nqt6-declarative 6.12.0-1.1\nqt6-svg 6.11.2-1.1')
[[ $out == $'REPAIRED qt6-base qt6-declarative qt6-svg\nSTATUS 0' ]] || qt_fail "a mixed set: $out"
[[ $(cat "$qt_work/pacman.log") == 'LC_ALL=C pacman -S --needed --noconfirm -- extra/qt6-base extra/qt6-declarative extra/qt6-svg' ]] ||
	qt_fail 'a mixed set was not installed again from [extra], one transaction'
grep -Fq "The installed Qt modules are from different Qt releases (qt6-base 6.11.2; qt6-declarative 6.12.0): the CachyOS repositories are part way through a Qt update. Installing Arch's Qt 6.12.0 instead." "$qt_work/err" ||
	qt_fail 'the mix was not said'
qt_repair '' $'qt6-base 6.11.2-3.1\nqt6-declarative 6.12.0-1.1' >/dev/null
[[ $(cat "$qt_work/pacman.log") == 'LC_ALL=C pacman -S --needed -- extra/qt6-base extra/qt6-declarative' ]] ||
	qt_fail 'an interactive run was given --noconfirm'
# An epoch is not a release.
out=$(qt_repair --noconfirm $'qt6-base 1:6.12.0-2\nqt6-declarative 6.12.0-1.1')
[[ $out == $'REPAIRED \nSTATUS 0' ]] || qt_fail "an epoch was read as a different release: $out"
# No Qt installed: nothing to do.
out=$(qt_repair --noconfirm $'linux 7.2.9-1')
[[ $out == $'REPAIRED \nSTATUS 0' && ! -e $qt_work/pacman.log ]] || qt_fail "no Qt: $out"
# The install failing is reported, and nothing is called repaired.
out=$(STUB_FAIL_INSTALL=1 qt_repair --noconfirm $'qt6-base 6.11.2-3.1\nqt6-declarative 6.12.0-1.1')
[[ $out == $'REPAIRED \nSTATUS 1' ]] || qt_fail "a failed install passed: $out"
# pacman failing to list the installed packages or [extra] fails the check: an
# empty list is not a matching set.
for list in -Q -Sl; do
	out=$(STUB_FAIL_LIST=$list qt_repair --noconfirm $'qt6-base 6.11.2-3.1\nqt6-declarative 6.12.0-1.1')
	[[ $out == $'REPAIRED \nSTATUS 1' && ! -e $qt_work/pacman.log ]] || qt_fail "pacman $list failing passed: $out"
done
rm -rf "$qt_work"
# install.sh repairs the Qt set after the one transaction and before the
# Quickshell check, which would otherwise fail on it.
batch_line=$(grep -nF 'ok "Packages installed."' "$repo/install.sh" | cut -d: -f1)
# shellcheck disable=SC2016 # the literal text in install.sh
repair_line=$(grep -nF 'dwm_repair_qt_set "${batch_flags[@]}"' "$repo/install.sh" | cut -d: -f1)
check_line=$(grep -nF 'scripts/dwm-quickshell-version-check"' "$repo/install.sh" | cut -d: -f1)
if [[ -z $batch_line || -z $repair_line || -z $check_line ]] ||
	((batch_line >= repair_line || repair_line >= check_line)); then
	printf 'install.sh does not repair the Qt set between the package install and the Quickshell check.\n' >&2
	exit 1
fi
# Nothing asks the repositories at install time any more: make check-aur-policy
# checks every profile's packages against them before a release.
if grep -nE 'pacman -Si|available_packages|dwm_install_available_package_profile|dwm_install_first_available' \
	"$repo/install.sh" "$repo/scripts/dwm-utils.sh" "$repo/scripts/dwm-packages.sh" | grep -v ':[[:space:]]*#' | grep . >/dev/null; then
	printf 'The installer still checks the repositories one profile at a time.\n' >&2
	exit 1
fi
[[ $(dwm_packages arch theme-optional) == qt6ct ]] || {
	printf 'Qt theming is not the one fixed package qt6ct.\n' >&2
	exit 1
}
# The three terminals dwm-terminal chooses between at launch, glxinfo for the
# choice and tmux (#552); Ghostty is not packaged for Arch Linux ARM.
[[ $(ARCH=x86_64 dwm_packages arch terminal-primary | tr '\n' ' ') == 'ghostty kitty xfce4-terminal mesa-utils tmux ' ]]
[[ $(ARCH=aarch64 dwm_packages arch terminal-primary | tr '\n' ' ') == 'kitty xfce4-terminal mesa-utils tmux ' ]]
# No Rust program in any profile (#552); Topgrade went with #569.
rust_packages=$(for profile in full iso terminal terminal-primary shell mybash-bootstrap system-management-optional; do
	ARCH=x86_64 dwm_packages arch "$profile"
done | grep -Fx -e alacritty -e bat -e starship -e zoxide -e arch-audit -e herdr || :)
[[ -z $rust_packages ]] || {
	printf 'A profile still installs a Rust tool: %s\n' "$rust_packages" >&2
	exit 1
}
# install.sh: one transaction for the profiles, and the version check after it.
# shellcheck disable=SC2016 # the literal text in install.sh
[[ $(grep -c 'dwm_install_batch "${batch_flags\[@\]}" batch_required batch_optional' "$repo/install.sh") == 1 ]] || {
	printf 'install.sh does not install the profiles in one dwm_install_batch.\n' >&2
	exit 1
}
if grep -nE '^[[:space:]]*dwm_install_package_profile ' "$repo/install.sh" | grep . >/dev/null; then
	printf 'install.sh still installs a profile on its own: %s\n' "$(grep -nE '^[[:space:]]*dwm_install_package_profile ' "$repo/install.sh")" >&2
	exit 1
fi

"$repo/install.sh" --dry-run --non-interactive --profile core >/dev/null

# The login keyring is part of the desktop group, not an optional extra (Sync
# Sprint 15 S15-01, decision D-24), and is listed once.
dwm_packages arch keyring | grep -Fx gnome-keyring >/dev/null
dwm_packages arch desktop | grep -Fx gnome-keyring >/dev/null
if dwm_packages arch desktop-optional | grep -Fx gnome-keyring >/dev/null; then
	printf 'gnome-keyring is still in desktop-optional.\n' >&2
	exit 1
fi
[[ $(dwm_packages arch full | grep -Fxc gnome-keyring) -eq 1 ]]

# docs/src/dependencies.md documents every package the map can install (Sync
# Sprint 11 S11-05). The misses are collected in a variable and tested afterwards:
# an exit inside a pipeline would only leave that pipeline's subshell.
undocumented=$(
	for profile in full iso terminal terminal-primary lightdm qml-development qml-validation; do
		dwm_packages arch "$profile"
	done | awk 'NF' | sort -u |
		while IFS= read -r package; do
			grep -Fq -- "\`$package\`" "$repo/docs/src/dependencies.md" || printf '%s\n' "$package"
		done
)
if [[ -n $undocumented ]]; then
	printf 'docs/src/dependencies.md does not mention:\n%s\n' "$undocumented" >&2
	exit 1
fi

# Sync Sprint 16: Steam's Vulkan drivers, named for the GPU so pacman never picks
# a provider (with the CachyOS repositories it picked mesa-git, which conflicts
# with mesa). lspci and pacman are stubbed.
vulkan_work=$(mktemp -d)
trap 'rm -rf "$vulkan_work"' EXIT
cat >"$vulkan_work/lspci" <<'EOF'
#!/bin/sh
printf '%s\n' "${STUB_LSPCI:-}"
EOF
cat >"$vulkan_work/pacman" <<'EOF'
#!/bin/sh
printf '%s\n' ${STUB_PACMAN_Q:-}
EOF
chmod +x "$vulkan_work/lspci" "$vulkan_work/pacman"
vulkan() {
	# shellcheck disable=SC2016 # expanded by the inner bash
	env PATH="$vulkan_work:$PATH" STUB_LSPCI="$1" STUB_PACMAN_Q="${2:-}" bash -c \
		'. "$0" && dwm_vulkan_driver_packages | tr "\n" " "' "$repo/scripts/dwm-packages.sh"
}
[[ $(vulkan '00:02.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Navi 22') == 'vulkan-radeon lib32-vulkan-radeon ' ]]
[[ $(vulkan '00:02.0 VGA compatible controller: Intel Corporation UHD Graphics 630') == 'vulkan-intel lib32-vulkan-intel ' ]]
[[ $(vulkan '01:00.0 VGA compatible controller: NVIDIA Corporation GA104' 'nvidia-utils') == 'nvidia-utils lib32-nvidia-utils ' ]]
[[ $(vulkan '01:00.0 VGA compatible controller: NVIDIA Corporation GM204' 'nvidia-580xx-utils') == 'nvidia-580xx-utils lib32-nvidia-580xx-utils ' ]]
[[ $(vulkan '01:00.0 VGA compatible controller: NVIDIA Corporation GK104') == 'vulkan-nouveau lib32-vulkan-nouveau ' ]]
[[ $(vulkan '00:01.0 VGA compatible controller: Red Hat, Inc. Virtio 1.0 GPU') == 'vulkan-swrast lib32-vulkan-swrast ' ]]
# A laptop with two GPUs gets both drivers.
[[ $(vulkan $'00:02.0 VGA compatible controller: Intel Corporation\n01:00.0 3D controller: NVIDIA Corporation' 'nvidia-utils') == 'vulkan-intel lib32-vulkan-intel nvidia-utils lib32-nvidia-utils ' ]]
# install.sh installs them in the same transaction as the gaming profile, which
# is the one package install (#248).
vulkan_line=$(grep -nF 'batch_optional < <(dwm_vulkan_driver_packages)' "$repo/install.sh" | cut -d: -f1)
gaming_line=$(grep -nF 'batch_optional < <(dwm_collect_packages gaming)' "$repo/install.sh" | cut -d: -f1)
[[ -n $vulkan_line && -n $gaming_line ]] && ((vulkan_line < gaming_line))

# --- aarch64 (ARM1-02) ---------------------------------------------------------
# Every profile resolves on both architectures. Gated to x86_64: what the
# survey found missing from Arch Linux ARM
# (docs/evidence/arm1-02-aarch64-packages.md), and the NVIDIA and gaming
# profiles, which do not apply there. Nothing else changes on x86_64.
# reflector: the aarch64 medium's iso profile leaves it out (ARM2-02), as it
# ranks Arch Linux's mirrors.
aarch64_gated=(
	deepin-gtk-theme libva-intel-driver shellcheck archiso reflector
	nvidia-open nvidia-open-dkms nvidia-utils
	nvidia-580xx-dkms nvidia-580xx-utils nvidia-470xx-dkms nvidia-470xx-utils
	steam gamescope gamemode lib32-gamemode mangohud lib32-mangohud goverlay
	ghostty librewolf
)
mapfile -t all_profiles < <(
	sed -n '/^dwm_packages() {$/,/^}$/s/^\t\(arch:[a-z0-9-]*\))$/\1/p' \
		"$repo/scripts/dwm-packages.sh" | sed 's/^arch://'
)
((${#all_profiles[@]} > 40)) || {
	printf 'Found only %s profiles in the package map.\n' "${#all_profiles[@]}" >&2
	exit 1
}
resolve_all() { # ARCH
	local profile
	for profile in "${all_profiles[@]}"; do
		# shellcheck disable=SC2016 # expanded by the inner bash
		ARCH=$1 bash -c '. "$0"; dwm_packages arch "$1"' \
			"$repo/scripts/dwm-packages.sh" "$profile" | sed "s/^/$profile /" || {
				printf 'Profile %s did not resolve on %s.\n' "$profile" "$1" >&2
				return 1
			}
	done
}
resolve_all aarch64 >"$work/aarch64.resolved"
resolve_all x86_64 >"$work/x86_64.resolved"
for package in "${aarch64_gated[@]}"; do
	if awk -v p="$package" '$2 == p { found = 1 } END { exit !found }' "$work/aarch64.resolved"; then
		printf 'aarch64 resolves %s, which Arch Linux ARM does not have:\n' "$package" >&2
		awk -v p="$package" '$2 == p' "$work/aarch64.resolved" >&2
		exit 1
	fi
	awk -v p="$package" '$2 == p { found = 1 } END { exit !found }' "$work/x86_64.resolved" || {
		printf 'x86_64 no longer resolves %s.\n' "$package" >&2
		exit 1
	}
done
# On aarch64, only the gated packages (and nothing new) are left out.
awk '{ print $2 }' "$work/x86_64.resolved" | sort -u >"$work/x86_64.names"
awk '{ print $2 }' "$work/aarch64.resolved" | sort -u >"$work/aarch64.names"
printf '%s\n' "${aarch64_gated[@]}" | sort -u >"$work/gated.names"
comm -23 "$work/x86_64.names" "$work/aarch64.names" >"$work/dropped.names"
if ! cmp -s "$work/dropped.names" "$work/gated.names"; then
	printf 'aarch64 drops a different set than the gated packages:\n' >&2
	diff "$work/gated.names" "$work/dropped.names" >&2 || true
	exit 1
fi
# The x86_64 medium ranks its mirrors with reflector; the aarch64 one has none.
grep -q '^iso reflector$' "$work/x86_64.resolved"
# Not `! grep`: set -e ignores a negated command, so that never failed.
if grep -q '^iso reflector$' "$work/aarch64.resolved"; then
	printf 'aarch64 iso resolves reflector, which Arch Linux ARM does not have.\n' >&2
	exit 1
fi

printf 'Arch required, desktop, and system-management package map: PASS (%s packages)\n' \
	"${#packages[@]}"
