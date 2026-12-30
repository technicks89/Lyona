#!/usr/bin/env bash
set -euo pipefail

# Sync Sprint 16 R16-28: the installer's summary lists every change it makes
# before asking: the yay build, the mybash links, the wallpaper download,
# LightDM, the gamemode group. And [multilib] is Arch's own repository, not a
# third-party one. Run as dry runs, with a scratch home.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
# The installer's own identity check, so Arch Linux ARM on aarch64 runs it too.
if ! bash -c '. "$1"; is_arch_family' sh "$repo/scripts/dwm-utils.sh"; then
	printf 'SKIP: the installer dry run needs Arch Linux\n'
	exit 77
fi

mkdir -p "$work/home"
plan() { # PROFILE [ARGS...]
	local profile=$1
	shift
	env HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/home/.local/share" \
		"$repo/install.sh" --dry-run --non-interactive --profile "$profile" "$@" 2>&1
}
has() { # PLAN TEXT
	[[ $1 == *"$2"* ]] || fail "the summary does not say: $2"$'\n'"$1"
}
lacks() { # PLAN TEXT
	[[ $1 != *"$2"* ]] || fail "the summary says, but should not: $2"
}

core=$(plan core)
has "$core" '  AUR helper: '
# The dwm build (#289): what config.h will be, and the questions only on request.
if [[ -e $repo/config.h ]]; then
	has "$core" '  dwm build: your existing config.h, kept'
else
	has "$core" '  dwm build: config.def.h defaults (use --configure-build to choose)'
fi
if refused=$(plan core --configure-build); then
	fail '--configure-build was accepted with --non-interactive'
fi
has "$refused" 'cannot run with --non-interactive'
grep -Fq -- '--configure-build' <("$repo/install.sh" --help) || fail '--help does not list --configure-build'
# Without a config.h (a copy of the tracked files): DWM_* overrides are named,
# a dry run says when the questions would come, and answers given then declined
# at the summary leave no config.h behind (#289).
fresh=$work/fresh
mkdir -p "$fresh"
git -C "$repo" ls-files -z | (cd "$repo" && tar --null -T - -cf -) | tar -x -C "$fresh"
[[ ! -e $fresh/config.h ]] || fail 'the scratch copy has a config.h'
fresh_plan() {
	env HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" XDG_DATA_HOME="$work/home/.local/share" \
		"$fresh/install.sh" --dry-run --non-interactive --profile core 2>&1
}
has "$(fresh_plan)" '  dwm build: config.def.h defaults (use --configure-build to choose)'
has "$(DWM_FONT_SIZE=14 DWM_MODKEY=alt fresh_plan)" '  dwm build: config.def.h defaults, with DWM_FONT_SIZE=14 DWM_MODKEY=alt'
if command -v script >/dev/null 2>&1; then
	in_terminal() { # INPUT ARGS...: install.sh in a terminal, fed INPUT
		local input=$1
		shift
		printf '%b' "$input" | env HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" \
			XDG_DATA_HOME="$work/home/.local/share" DWM_INSTALL_CACHYOS_REPOS=true DWM_INSTALL_CACHYOS_KERNEL=true \
			SHELL=/bin/sh script -qec "$(printf '%q ' "$fresh/install.sh" --profile core "$@")" /dev/null 2>&1
	}
	dry=$(in_terminal '' --dry-run --configure-build) || fail "a dry run with --configure-build failed: $dry"
	has "$dry" 'the --configure-build answers, asked before this summary in a real install'
	declined=$(in_terminal '\n\n\n\n\n\n\n\nn\n' --configure-build) && fail 'a declined summary went on'
	has "$declined" 'your answers above, written to config.h once you continue'
	has "$declined" 'Installation cancelled'
	[[ ! -e $fresh/config.h ]] || fail 'answers declined at the summary still wrote config.h'
fi
# A GTK theme someone else set, in any profile: the first install names the
# files it keeps a copy of before lyona's theme replaces it. A file without
# those keys loses nothing, and once lyona has installed for this account
# (install.state) it is lyona's own setting.
lacks "$core" 'GTK theme: '
mkdir -p "$work/home/.config/gtk-3.0" "$work/home/.config/gtk-4.0"
# A symlinked one (a dotfiles checkout) counts too: theme-apply.sh replaces the link.
printf '[Settings]\ngtk-theme-name=Adwaita-dark\n' >"$work/gtk-3.0-settings.ini"
ln -s "$work/gtk-3.0-settings.ini" "$work/home/.config/gtk-3.0/settings.ini"
printf '[Settings]\ngtk-font-name=Sans 11\n' >"$work/home/.config/gtk-4.0/settings.ini"
printf 'gtk-cursor-theme-name="Adwaita"\n' >"$work/home/.gtkrc-2.0"
has "$(plan core)" "  GTK theme: lyona's theme and cursor replace yours in ~/.config/gtk-3.0/settings.ini ~/.gtkrc-2.0 (previous files kept as .bak.<time>)"
mkdir -p "$XDG_STATE_HOME/lyona"
: >"$XDG_STATE_HOME/lyona/install.state"
lacks "$(plan core)" 'GTK theme: '
rm -r "$XDG_STATE_HOME/lyona" "$work/home/.config/gtk-3.0" "$work/home/.config/gtk-4.0" "$work/home/.gtkrc-2.0" \
	"$work/gtk-3.0-settings.ini"

# Every profile, whatever this machine's state (#258).
has "$core" '  Time synchronization: '
lacks "$core" 'Shell configuration: mybash'
lacks "$core" 'Wallpapers: '

recommended=$(plan recommended)
has "$recommended" 'Shell configuration: mybash replaces ~/.bashrc'
has "$recommended" '(previous files kept as .bak.<time>)'
lacks "$recommended" 'Wallpapers: '

full=$(plan full --enable-arch-gaming-repos)
# fprintd only when asked for (#483), and no PAM change either way.
has "$recommended" '  Fingerprint: fprintd not installed (optional; use --with-fingerprint)'
has "$(plan recommended --with-fingerprint)" '  Fingerprint: fprintd installed; no PAM file changed'
has "$(DWM_INSTALL_FINGERPRINT=true plan recommended)" '  Fingerprint: fprintd installed; no PAM file changed'
if refused=$(DWM_INSTALL_FINGERPRINT=maybe plan recommended); then
	fail 'DWM_INSTALL_FINGERPRINT=maybe was accepted'
fi
has "$refused" 'Unsupported DWM_INSTALL_FINGERPRINT: maybe'
grep -Fq -- '--with-fingerprint' <("$repo/install.sh" --help) || fail '--help does not list --with-fingerprint'
has "$full" "  Wallpapers: downloaded into $work/home/Pictures/backgrounds (pinned commit)"
has "$full" '  Display manager: '
lacks "$full" 'Third-party repositories'
if [[ $full == *'Arch gaming packages:'* ]]; then
	has "$full" '  Arch [multilib] repository: '
	has "$full" "  gamemode group: $(id -un) is added to it"
fi
mkdir -p "$work/home/Pictures/backgrounds"
has "$(plan full)" "  Wallpapers: already present in $work/home/Pictures/backgrounds"

# The summary leads with the system changes, then the packages, then this
# account; no package command (it showed --noconfirm even when pacman asks)
# and no repeated header lines (#294).
for summary in "$core" "$recommended" "$full"; do
	order=$(grep -x -e 'System changes:' -e 'Packages:' -e 'For this account:' <<<"$summary" | paste -sd '|' -)
	[[ $order == 'System changes:|Packages:|For this account:' ]] ||
		fail "the summary sections are out of order: $order"
	lacks "$summary" 'Package manager:'
	lacks "$summary" '--noconfirm'
	lacks "$summary" '  Family:'
done
has "$recommended" '  System upgrade: every installed package'
has "$full" '  Required packages: '
# The CachyOS question comes after the plan, just before the confirmation,
# when it is asked at all (x86_64, repositories not configured yet).
if command -v script >/dev/null 2>&1; then
	# A pacman.conf without the CachyOS sections, so the question comes up even
	# on a machine that has them.
	printf '[options]\n[core]\nInclude = /etc/pacman.d/mirrorlist\n' >"$work/pacman.conf"
	asked=$(printf 'n\nn\n' | env HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" \
		XDG_DATA_HOME="$work/home/.local/share" LYONA_CACHYOS_PACMAN_CONF="$work/pacman.conf" \
		SHELL=/bin/sh script -qec "$(printf '%q ' "$fresh/install.sh" --profile core)" /dev/null 2>&1) || :
	if [[ $asked == *'an interactive install asks after this summary'* ]]; then
		question=$(grep -n -m1 'Add the CachyOS repositories?' <<<"$asked" | cut -d: -f1)
		account=$(grep -n -m1 'For this account:' <<<"$asked" | cut -d: -f1)
		continue_at=$(grep -n -m1 'Continue with installation?' <<<"$asked" | cut -d: -f1)
		if [[ -z $question || -z $account || -z $continue_at ]] ||
			((account >= question || question > continue_at)); then
			fail "the CachyOS question is not between the summary and the confirmation"$'\n'"$asked"
		fi
	elif [[ $(uname -m) == x86_64 ]]; then
		fail "an interactive x86_64 run did not say the CachyOS question comes after the summary"$'\n'"$asked"
	fi
fi

# The closing screen lists the run's warnings (#290): warn() keeps them and
# print_completion_banner shows them, with another title. A clean run has none.
{
	sed -n '/^INSTALL_WARNINGS=()$/,/^}$/p' "$repo/install.sh"
	sed -n '/^print_completion_banner() {$/,/^}$/p' "$repo/install.sh"
} >"$work/banner.sh"
grep -q '^print_completion_banner() {$' "$work/banner.sh" || fail 'print_completion_banner not found in install.sh'
# shellcheck disable=SC2016 # expanded by the inner bash
clean=$(bash -c 'YELLOW= NC=; . "$1"; print_completion_banner' bash "$work/banner.sh")
has "$clean" 'Installation Complete!'
lacks "$clean" 'warning'
# shellcheck disable=SC2016 # expanded by the inner bash
warned=$(bash -c 'YELLOW= NC=; . "$1"; warn "The GRUB theme could not be applied." >/dev/null
	warn "LightDM was not enabled." >/dev/null; print_completion_banner' bash "$work/banner.sh")
lacks "$warned" 'Installation Complete!'
has "$warned" 'Installation finished, with warnings'
has "$warned" 'Finished with 2 warning(s):'
has "$warned" '  - The GRUB theme could not be applied.'
has "$warned" '  - LightDM was not enabled.'
grep -Fxq 'print_completion_banner' "$repo/install.sh" || fail 'install.sh does not end with print_completion_banner'
# A child script's warnings, from the file install.sh exports, join the list,
# each once though lyona-reconcile-user runs twice (#290).
printf '%s\n' 'AppImages have no default handler.' 'AppImages have no default handler.' >"$work/child-warnings"
# shellcheck disable=SC2016 # expanded by the inner bash
merged=$(LYONA_INSTALL_WARNINGS_FILE="$work/child-warnings" bash -c 'YELLOW= NC=; . "$1"
	warn "The GRUB theme could not be applied." >/dev/null; print_completion_banner' bash "$work/banner.sh")
has "$merged" 'Finished with 2 warning(s):'
has "$merged" '  - AppImages have no default handler.'
[[ $(grep -c 'AppImages have no default handler' <<<"$merged") == 1 ]] || fail "a repeated child warning was listed twice: $merged"

# NetworkManager (#292): enabled on recommended only when nothing else manages
# the network, and enabled, not started, mid-install. A systemctl stub answers
# from STUB_ENABLED (unit=state pairs) and STUB_ACTIVE (active units).
{
	sed -n '/^network_manager_state() {$/,/^}$/p' "$repo/install.sh"
	sed -n '/^archarm_stock_networkd() {$/,/^}$/p' "$repo/install.sh"
	sed -n '/^ask_network_switch() {$/,/^}$/p' "$repo/install.sh"
	sed -n '/^switch_to_network_manager() {$/,/^}$/p' "$repo/install.sh"
	sed -n '/^configure_network_manager() {$/,/^}$/p' "$repo/install.sh"
} >"$work/nm.sh"
for function in archarm_stock_networkd ask_network_switch switch_to_network_manager configure_network_manager; do
	grep -q "^$function() {\$" "$work/nm.sh" || fail "$function not found in install.sh"
done
mkdir -p "$work/nm-bin" "$work/nm-units"
cat >"$work/nm-bin/systemctl" <<'STUB'
#!/bin/sh
case $1 in
is-enabled)
	for pair in $STUB_ENABLED; do
		[ "${pair%%=*}" = "$2" ] && { printf '%s\n' "${pair#*=}"; exit 0; }
	done
	printf 'disabled\n'
	exit 1
	;;
is-active)
	for unit in $STUB_ACTIVE; do [ "$unit" = "$3" ] && exit 0; done
	exit 3
	;;
list-units)
	for unit in $STUB_ACTIVE; do
		case $unit in netctl*) printf '%s loaded active running Profile\n' "$unit" ;; esac
	done
	;;
list-unit-files)
	for pair in $STUB_ENABLED; do
		case $pair in netctl*=enabled) printf '%s enabled disabled\n' "${pair%%=*}" ;; esac
	done
	;;
esac
exit 0
STUB
# STUB_SUDO_FAIL: a command that fails (after it is logged).
cat >"$work/nm-bin/sudo" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >>"$NM_LOG"
[ "$*" != "${STUB_SUDO_FAIL:-}" ]
STUB
# Not a chroot unless STUB_CHROOT says so, whatever the machine running this.
cat >"$work/nm-bin/systemd-detect-virt" <<'STUB'
#!/bin/sh
[ -n "${STUB_CHROOT:-}" ]
STUB
chmod +x "$work/nm-bin/systemctl" "$work/nm-bin/sudo" "$work/nm-bin/systemd-detect-virt"
nm_case() { # ENABLED ACTIVE: prints the state, then what configure did
	: >"$work/nm.log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	env PATH="$work/nm-bin:$PATH" NM_LOG="$work/nm.log" STUB_ENABLED="$1" STUB_ACTIVE="$2" \
		LYONA_SYSTEMD_UNIT_DIR="${NM_UNIT_DIR:-$work/nm-units}" \
		DISTRO_ID="${NM_DISTRO:-arch}" NETWORK_SWITCH_APPROVED="${NM_SWITCH:-false}" \
		LYONA_NETWORKD_DIR="${NM_NETWORKD_DIR:-$work/nm-units}" STUB_SUDO_FAIL="${NM_SUDO_FAIL:-}" \
		${LYONA_SOURCE:+LYONA_SOURCE="$LYONA_SOURCE"} ${STUB_CHROOT:+STUB_CHROOT=1} \
		bash -c 'ok() { :; }; info() { :; }; warn() { :; }; . "$1"; network_manager_state; configure_network_manager' \
		bash "$work/nm.sh"
	cat "$work/nm.log"
}
[[ $(nm_case 'NetworkManager.service=enabled' '') == enabled ]] || fail 'an enabled NetworkManager was not recognised'
[[ $(nm_case 'NetworkManager.service=masked' '') == masked ]] || fail 'a masked NetworkManager was not left alone'
[[ $(nm_case 'systemd-networkd.service=enabled' '') == other:systemd-networkd.service ]] ||
	fail 'NetworkManager was enabled over an enabled systemd-networkd'
[[ $(nm_case '' 'iwd.service') == other:iwd.service ]] || fail 'NetworkManager was enabled over a running iwd'
[[ $(nm_case '' 'netctl@home.service') == other:netctl@home.service ]] ||
	fail 'NetworkManager was enabled over an active netctl profile'
# netctl enabled but not active now (no network in range): still its manager.
[[ $(nm_case 'netctl-auto@wlan0.service=enabled' '') == other:netctl-auto@wlan0.service ]] ||
	fail 'NetworkManager was enabled over an enabled, inactive netctl-auto'
mkdir -p "$work/nm-units-enabled/multi-user.target.wants"
ln -s /usr/lib/systemd/system/netctl@.service "$work/nm-units-enabled/multi-user.target.wants/netctl@office.service"
[[ $(NM_UNIT_DIR=$work/nm-units-enabled nm_case '' '') == other:netctl@office.service ]] ||
	fail 'NetworkManager was enabled over a netctl profile enabled for boot'
[[ $(nm_case '' '') == $'off\nsystemctl enable NetworkManager.service' ]] ||
	fail "NetworkManager was not enabled (and only enabled) when nothing manages the network: $(nm_case '' '')"
# The image install leaves it to its postinstall, which enables it; inside
# that chroot systemctl answers for the live medium (found in a VM).
[[ $(LYONA_SOURCE=iso nm_case 'systemd-networkd.service=enabled' 'systemd-networkd.service') == image ]] ||
	fail 'the image install judged NetworkManager by the live medium'
[[ $(STUB_CHROOT=1 nm_case '' '') == image ]] || fail 'a chroot was not left to the image installer'

# Arch Linux ARM (ARM1-06): its stock systemd-networkd setup, the two DHCP
# files its root filesystem ships, is switched to NetworkManager with
# approval: NetworkManager enabled first, then networkd disabled. Anything
# else networkd runs is someone's configuration and is left alone.
stock_networkd() { # DIR: the files byte for byte, carriage returns included
	mkdir -p "$1"
	printf '[Match]\nName=en*\n\n[Network]\nDHCP=yes\r\nDNSSEC=no\n' >"$1/en.network"
	printf '[Match]\nName=eth*\n\n[Network]\nDHCP=yes\r\nDNSSEC=no\n' >"$1/eth.network"
}
stock_networkd "$work/networkd-stock"
networkd=systemd-networkd.service=enabled
switched=$'other:systemd-networkd.service\nsystemctl enable NetworkManager.service\nsystemctl disable systemd-networkd.service'
[[ $(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd" '') == "$switched" ]] ||
	fail "the stock Arch Linux ARM networkd was not switched: $(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd" '')"
[[ $(NM_DISTRO=archarm NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd" '') == other:systemd-networkd.service ]] ||
	fail 'the stock Arch Linux ARM networkd was switched without approval'
[[ $(NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd" '') == other:systemd-networkd.service ]] ||
	fail 'an Arch Linux networkd with the same files was switched'
stock_networkd "$work/networkd-edited"
printf '[Match]\nName=en*\n\n[Network]\nAddress=192.0.2.10/24\n' >"$work/networkd-edited/en.network"
[[ $(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-edited nm_case "$networkd" '') == other:systemd-networkd.service ]] ||
	fail 'an edited Arch Linux ARM networkd file was switched'
stock_networkd "$work/networkd-added"
printf '[Match]\nName=wlan0\n\n[Network]\nDHCP=yes\n' >"$work/networkd-added/wlan.network"
[[ $(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-added nm_case "$networkd" '') == other:systemd-networkd.service ]] ||
	fail 'an Arch Linux ARM networkd with an added file was switched'
[[ $(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case '' 'iwd.service') == other:iwd.service ]] ||
	fail 'iwd on Arch Linux ARM was switched to NetworkManager'
beside=$(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd iwd.service=enabled" '')
[[ $beside == other:systemd-networkd.service ]] ||
	fail "the stock networkd was switched although iwd is enabled beside it: $beside"
beside=$(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock nm_case "$networkd" 'dhcpcd.service')
[[ $beside == other:systemd-networkd.service ]] ||
	fail "the stock networkd was switched although dhcpcd is running beside it: $beside"
# A failed enable leaves networkd as it is; a failed disable takes the enable back.
failed=$(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock \
	NM_SUDO_FAIL='systemctl enable NetworkManager.service' nm_case "$networkd" '')
[[ $failed == $'other:systemd-networkd.service\nsystemctl enable NetworkManager.service' ]] ||
	fail "networkd was disabled although NetworkManager could not be enabled: $failed"
failed=$(NM_DISTRO=archarm NM_SWITCH=true NM_NETWORKD_DIR=$work/networkd-stock \
	NM_SUDO_FAIL='systemctl disable systemd-networkd.service' nm_case "$networkd" '')
[[ $failed == "$switched"$'\nsystemctl disable NetworkManager.service' ]] ||
	fail "NetworkManager stayed enabled beside a networkd that could not be disabled: $failed"
# The question: yes by default, and asked only when it applies.
ask_case() { # ANSWER [ENV...]: prints NETWORK_SWITCH_APPROVED
	local answer=$1
	shift
	# shellcheck disable=SC2016 # expanded by the inner bash
	printf '%s\n' "$answer" | env PATH="$work/nm-bin:$PATH" STUB_ENABLED="$networkd" STUB_ACTIVE='' \
		LYONA_SYSTEMD_UNIT_DIR="$work/nm-units" LYONA_NETWORKD_DIR="$work/networkd-stock" \
		DISTRO_ID=archarm NETWORK_SWITCH_APPROVED=false NON_INTERACTIVE=false DRY_RUN=false "$@" \
		bash -c 'info() { :; }; install_recommended_profile() { [[ ${PROFILE:-recommended} != core ]]; }
			. "$1"; ask_network_switch >/dev/null; printf "%s\n" "$NETWORK_SWITCH_APPROVED"' bash "$work/nm.sh"
}
[[ $(ask_case '') == true ]] || fail 'an empty answer did not approve the switch'
[[ $(ask_case n) == false ]] || fail 'answering n still approved the switch'
[[ $(ask_case y NON_INTERACTIVE=true) == false ]] || fail 'a non-interactive run approved the switch without the flag'
[[ $(ask_case y PROFILE=core) == false ]] || fail 'the core profile asked about NetworkManager'
[[ $(ask_case y DISTRO_ID=arch) == false ]] || fail 'Arch Linux was asked to switch networkd'
has "$recommended" '  NetworkManager: '
lacks "$core" 'NetworkManager: '

# Bluetooth (#380): bluetooth.service enabled on recommended when bluez
# provides it, left alone when masked or missing. The same stubs; is-enabled
# of a unit not in STUB_ENABLED answers "disabled", and "not-found" is given.
{
	sed -n '/^bluetooth_state() {$/,/^}$/p' "$repo/install.sh"
	for fn in offline_install enable_unit unit_runs unit_setup_state configure_bluetooth; do
		sed -n "/^$fn() {/,/^}\$/p" "$repo/install.sh"
	done
} >"$work/bt.sh"
grep -q '^configure_bluetooth() {$' "$work/bt.sh" || fail 'configure_bluetooth not found in install.sh'
bt_case() { # ENABLED [ACTIVE]: prints the state, then what configure did
	: >"$work/nm.log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	env PATH="$work/nm-bin:$PATH" NM_LOG="$work/nm.log" STUB_ENABLED="$1" STUB_ACTIVE="${2:-}" \
		${LYONA_SOURCE:+LYONA_SOURCE="$LYONA_SOURCE"} ${STUB_CHROOT:+STUB_CHROOT=1} \
		bash -c 'ok() { :; }; info() { :; }; warn() { :; }; . "$1"; bluetooth_state; configure_bluetooth' \
		bash "$work/bt.sh"
	cat "$work/nm.log"
}
[[ $(bt_case '') == $'off\nsystemctl enable --now bluetooth.service' ]] ||
	fail "bluetooth.service was not enabled when bluez provides it: $(bt_case '')"
[[ $(bt_case 'bluetooth.service=enabled' bluetooth.service) == enabled ]] ||
	fail 'an enabled, running bluetooth.service was enabled or started again'
[[ $(bt_case 'bluetooth.service=enabled') == $'enabled\nsystemctl start bluetooth.service' ]] ||
	fail "an enabled bluetooth.service that is not running was not started: $(bt_case 'bluetooth.service=enabled')"
# enabled-runtime is gone at the next reboot: enabled for good.
[[ $(bt_case 'bluetooth.service=enabled-runtime') == $'off\nsystemctl enable --now bluetooth.service' ]] ||
	fail "a runtime-only enabled bluetooth.service was not enabled for good: $(bt_case 'bluetooth.service=enabled-runtime')"
[[ $(bt_case 'bluetooth.service=masked') == masked ]] || fail 'a masked bluetooth.service was not left alone'
[[ $(bt_case 'bluetooth.service=not-found') == missing ]] ||
	fail 'bluetooth.service was enabled without bluez installed'
# An image or a chroot (#625): enabled there, and nothing started.
[[ $(LYONA_SOURCE=iso bt_case '') == $'off\nenv SYSTEMD_OFFLINE=1 systemctl enable bluetooth.service' ]] ||
	fail "the image install did not just enable bluetooth.service: $(LYONA_SOURCE=iso bt_case '')"
[[ $(STUB_CHROOT=1 bt_case 'bluetooth.service=enabled') == enabled ]] ||
	fail 'an enabled bluetooth.service was started in a chroot'
[[ $(LYONA_SOURCE=iso bt_case 'bluetooth.service=masked') == masked ]] ||
	fail 'a masked bluetooth.service was changed in an image'
has "$recommended" '  Bluetooth: '
lacks "$core" 'Bluetooth: '

# Printing (#620): the CUPS and Avahi units, by the same rules, and the mDNS
# entry on the hosts: line of nsswitch.conf.
{
	cat "$repo/scripts/dwm-printing.sh"
	for fn in offline_install enable_unit unit_runs unit_setup_state printing_unit_state configure_printing print_printing_plan \
		configure_mdns_hosts; do
		sed -n "/^$fn() {/,/^}\$/p" "$repo/install.sh"
	done
} >"$work/print.sh"
for fn in unit_setup_state printing_unit_state configure_printing print_printing_plan \
	configure_mdns_hosts; do
	grep -q "^$fn() {" "$work/print.sh" || fail "$fn not found in install.sh"
done
# The main flow runs it: a function nothing calls sets nothing up.
grep -Eq '^[[:space:]]+configure_printing$' "$repo/install.sh" || fail 'install.sh does not run configure_printing'
print_run() { # FUNCTION ENABLED [ACTIVE]
	: >"$work/nm.log"
	printf 'hosts: files dns\n' >"$work/plan-nsswitch.conf"
	# shellcheck disable=SC2016 # expanded by the inner bash
	env PATH="$work/nm-bin:$PATH" NM_LOG="$work/nm.log" STUB_ENABLED="$2" STUB_ACTIVE="${3:-}" \
		LYONA_NSSWITCH_CONF="$work/plan-nsswitch.conf" ${STUB_CHROOT:+STUB_CHROOT=1} \
		bash -c 'ok() { :; }; info() { :; }; warn() { :; }; . "$1"
			configure_mdns_hosts() { echo mdns >>"$NM_LOG"; }; "$2"' bash "$work/print.sh" "$1"
}
print_case() { # ENABLED [ACTIVE]: what configure did to the units, then mdns
	print_run configure_printing "$@"
	cat "$work/nm.log"
}
avahi_on='systemctl enable --now avahi-daemon.service'
[[ $(print_case '') == $'systemctl enable --now cups.socket\nsystemctl enable --now cups.path\n'"$avahi_on"$'\nmdns' ]] ||
	fail "the printing units were not enabled: $(print_case '')"
printing_on='cups.socket=enabled cups.path=enabled avahi-daemon.service=enabled'
[[ $(print_case "$printing_on" 'cups.socket cups.path avahi-daemon.service') == mdns ]] ||
	fail 'enabled, running printing units were enabled or started again'
[[ $(print_case "$printing_on" 'cups.socket cups.path') == $'systemctl start avahi-daemon.service\nmdns' ]] ||
	fail 'an enabled avahi-daemon that is not running was not started'
[[ $(print_case 'cups.socket=masked cups.path=not-found' '') == "$avahi_on"$'\nmdns' ]] ||
	fail 'a masked or missing CUPS unit was changed'
[[ $(print_case 'cups.service=masked') == "$avahi_on"$'\nmdns' ]] ||
	fail "cups.service is masked, but its socket or path was changed: $(print_case 'cups.service=masked')"
[[ $(print_case 'cups.service=masked avahi-daemon.service=masked') == '' ]] ||
	fail 'a masked avahi-daemon, or nsswitch.conf with it, was changed'
[[ $(STUB_CHROOT=1 print_case '') == "$(printf 'env SYSTEMD_OFFLINE=1 systemctl enable %s\n' cups.socket cups.path avahi-daemon.service)"$'\nmdns' ]] ||
	fail "a chroot did not get its printing units enabled, or the mDNS entry: $(STUB_CHROOT=1 print_case '')"
[[ $(STUB_CHROOT=1 print_case 'cups.service=masked avahi-daemon.service=masked') == '' ]] ||
	fail 'masked printing units were changed in a chroot'

plan=$(print_run print_printing_plan '')
grep -Fq 'cups.socket cups.path avahi-daemon.service, enabled and started once installed' <<<"$plan" ||
	fail "the plan does not name the printing units: $plan"
grep -Fq "announces this computer's name and addresses" <<<"$plan" || fail 'the plan does not say what Avahi announces'
grep -Fq '/etc/nsswitch.conf' <<<"$plan" || fail 'the plan does not name nsswitch.conf'
plan=$(print_run print_printing_plan "$printing_on")
grep -Fq 'avahi-daemon.service, already enabled' <<<"$plan" || fail "the plan does not say printing is enabled: $plan"
plan=$(print_run print_printing_plan 'cups.service=masked avahi-daemon.service=masked')
[[ $plan == '  Printing: cups.socket cups.path avahi-daemon.service, masked, left as they are' ]] ||
	fail "the plan for masked units is wrong: $plan"

mdns_run() { # [PACMAN_STATUS]: configure_mdns_hosts on $work/nsswitch.conf
	# shellcheck disable=SC2016 # expanded by the inner bash
	env LYONA_NSSWITCH_CONF="$work/nsswitch.conf" PACMAN_STATUS="${1:-0}" \
		bash -c 'ok() { :; }; info() { :; }; warn() { :; }; sudo() { "$@"; }; pacman() { return "$PACMAN_STATUS"; }
			. "$1"; configure_mdns_hosts' bash "$work/print.sh"
}
mdns_case() { # HOSTS_LINE [PACMAN_STATUS]: prints the resulting line
	rm -f "$work/nsswitch.conf" "$work/nsswitch.conf.lyona.bak"
	printf 'passwd: files\n%s\nnetworks: files dns\n' "$1" >"$work/nsswitch.conf"
	mdns_run "${2:-0}"
	sed -n 2p "$work/nsswitch.conf"
	[[ $(sed -n '1p;3p' "$work/nsswitch.conf") == $'passwd: files\nnetworks: files dns' ]] ||
		fail 'another nsswitch.conf line was changed'
}
mdns='mdns4_minimal [NOTFOUND=return]'
arch_hosts='hosts: mymachines resolve [!UNAVAIL=return] files myhostname dns'
# files before it, so a .local name in /etc/hosts still counts.
[[ $(mdns_case "$arch_hosts") == "hosts: mymachines files $mdns resolve [!UNAVAIL=return] files myhostname dns" ]] ||
	fail "files and mdns4_minimal were not added before resolve: $(mdns_case "$arch_hosts")"
[[ $(mdns_case 'hosts: files dns') == "hosts: files $mdns dns" ]] || fail 'mdns4_minimal was not added before dns'
[[ $(mdns_case 'hosts: dns') == "hosts: files $mdns dns" ]] || fail 'files was not added before mdns4_minimal'
for kept in "hosts: files $mdns dns" 'hosts: files mdns_minimal [NOTFOUND=return] resolve dns' 'hosts: files' \
	'hosts: files # dns' '# hosts: files dns' 'hosts: files resolve [!UNAVAIL=return] mdns4_minimal dns'; do
	[[ $(mdns_case "$kept") == "$kept" ]] || fail "the line '$kept' was changed"
	[[ ! -e $work/nsswitch.conf.lyona.bak ]] || fail "the line '$kept' was backed up with nothing to change"
done
[[ $(mdns_case "$arch_hosts" 1) == "$arch_hosts" ]] || fail 'mdns4_minimal was added without nss-mdns installed'
# An mdns entry that resolve ends the lookup before is not called working.
printf 'hosts: files resolve [!UNAVAIL=return] mdns4_minimal dns\n' >"$work/nsswitch.conf"
# shellcheck disable=SC2016 # expanded by the inner bash
[[ $(LYONA_NSSWITCH_CONF="$work/nsswitch.conf" bash -c '. "$1"; lyona_mdns_hosts_state' bash "$work/print.sh") == custom ]] ||
	fail 'an mdns entry after resolve was taken for a working one'
# The first backup is kept, and a symbolic link stays one.
mdns_case "$arch_hosts" >/dev/null
grep -Fxq "$arch_hosts" "$work/nsswitch.conf.lyona.bak" || fail 'nsswitch.conf was not backed up'
printf 'hosts: files dns\n' >"$work/nsswitch.real"
ln -sf nsswitch.real "$work/nsswitch.conf"
mdns_run
[[ -L $work/nsswitch.conf && $(<"$work/nsswitch.real") == "hosts: files $mdns dns" ]] ||
	fail 'a symbolic link to nsswitch.conf was replaced, not followed'
grep -Fxq "$arch_hosts" "$work/nsswitch.conf.lyona.bak" || fail 'the first nsswitch.conf backup was overwritten'
has "$recommended" '  Printing: '
lacks "$core" 'Printing: '

# A non-interactive run answers pacman's prompt when it installs yay-bin: behind
# the image install's spinner nothing else can, and it waited there forever
# (Sync Sprint 16, found in a VM). install.sh runs install-yay for it (#339),
# non-interactively; test-install-yay.sh runs that.
yay_fn=$(sed -n '/^ensure_yay_installed() {$/,/^}$/p' "$repo/install.sh")
# shellcheck disable=SC2016 # the literal text in install.sh
grep -Fq 'INSTALL_YAY_NON_INTERACTIVE=1 "$REPO_DIR/scripts/install-yay"' <<<"$yay_fn" ||
	fail 'a non-interactive install does not run install-yay non-interactively'
grep -Fq 'pacman_args+=(--noconfirm)' "$repo/scripts/install-yay" ||
	fail 'a non-interactive install-yay does not answer pacman for yay-bin'
# The summary says a non-interactive run installs yay only where sudo needs no
# password (#339), which is what install-yay does.
if command -v yay >/dev/null 2>&1 || command -v paru >/dev/null 2>&1; then
	# This host has one, so the plan can only say so; the wording is checked in
	# the source.
	has "$core" '  AUR helper: already installed'
	grep -Fq 'a non-interactive run installs it only where sudo needs no password' "$repo/install.sh" ||
		fail 'the non-interactive plan does not say when yay is skipped'
else
	has "$core" '  AUR helper: yay-bin from the AUR'
	has "$core" 'a non-interactive run installs it only where sudo needs no password'
fi

printf 'Installer summary completeness: PASS\n'
