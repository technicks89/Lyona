#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/dwm-utils.sh
# shellcheck disable=SC1091
source "$REPO_DIR/scripts/dwm-utils.sh"
# shellcheck source=scripts/dwm-packages.sh
# shellcheck disable=SC1091
source "$REPO_DIR/scripts/dwm-packages.sh"
# shellcheck source=scripts/lyona-terminals.sh
# shellcheck disable=SC1091
source "$REPO_DIR/scripts/lyona-terminals.sh"

RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m' CYAN='\033[0;36m' NC='\033[0m'
info() { printf "${CYAN}[INFO]${NC} %s\n" "$1"; }
ok() { printf "${GREEN}[OK]${NC} %s\n" "$1"; }
# Every warning is kept for the closing screen (#290): in the middle of
# pacman's output it scrolls past unread.
INSTALL_WARNINGS=()
warn() {
	printf "${YELLOW}[WARN]${NC} %s\n" "$1"
	INSTALL_WARNINGS+=("$1")
}
err() { printf "${RED}[ERROR]${NC} %s\n" "$1"; }

# Where the install's time goes (#250). step_timer LABEL ends the section
# before it, saying how long that took, and starts LABEL;
# print_step_timer_summary ends the last one and prints every section's time.
STEP_TIMER_LABEL=
STEP_TIMER_START=0
STEP_TIMER_ROWS=()

# format_duration SECONDS: "42s", or "3m 05s".
format_duration() {
	if (($1 < 60)); then
		printf '%ds' "$1"
	else
		printf '%dm %02ds' "$(($1 / 60))" "$(($1 % 60))"
	fi
}

step_timer() {
	local now=$SECONDS elapsed
	if [[ -n $STEP_TIMER_LABEL ]]; then
		elapsed=$((now - STEP_TIMER_START))
		STEP_TIMER_ROWS+=("$elapsed"$'\t'"$STEP_TIMER_LABEL")
		printf '[TIME] %s: done in %s\n' "$STEP_TIMER_LABEL" "$(format_duration "$elapsed")"
	fi
	STEP_TIMER_LABEL=${1:-}
	STEP_TIMER_START=$now
}

print_step_timer_summary() {
	local row seconds label total=0
	step_timer
	((${#STEP_TIMER_ROWS[@]} > 0)) || return 0
	echo ""
	printf 'Step times\n%-10s %s\n' "Time" "Step"
	for row in "${STEP_TIMER_ROWS[@]}"; do
		seconds=${row%%$'\t'*}
		label=${row#*$'\t'}
		printf '%-10s %s\n' "$(format_duration "$seconds")" "$label"
		total=$((total + seconds))
	done
	printf '%-10s %s\n' "$(format_duration "$total")" "Total of the steps above"
}

usage() {
	cat <<EOF
Usage: ./install.sh [options]

Options:
  --profile PROFILE      Install profile: core, recommended, or full.
                         Defaults to DWM_INSTALL_PROFILE or full.
  --non-interactive      Use unattended defaults and do not prompt.
  --yes                  Accept the interactive install summary.
  --install-herdr, --skip-herdr
                         Accepted and ignored in the 2026.12 releases: Herdr
                         was replaced by tmux, which is always installed (set
                         DWM_TMUX=1 to open it in every terminal).
  --skip-topgrade        Accepted and ignored in the 2026.12 releases:
                         lyona-upgrade-all replaced Topgrade, and is always
                         installed.
  --skip-yay             Do not install yay. The image installer passes it,
                         having built yay itself (scripts/install-yay) before
                         its temporary passwordless sudo exists.
  --configure-build      Ask the dwm build questions (refresh rate, font size,
                         modifier key, layout) before the summary. Without it,
                         a new config.h uses config.def.h's defaults; an
                         existing config.h is always kept.
  --with-gearlever       Also install Gear Lever from Flathub as the AppImage
                         manager (recommended and full profiles). Without it,
                         lyona-appimage opens AppImages.
  --with-fingerprint     Also install fprintd, for Settings > Fingerprint (shown
                         when a supported reader is found; recommended and full
                         profiles). No PAM file is changed; each use is turned
                         on there.
  --enable-arch-gaming-repos
                         Approve enabling the multilib repository for gaming.
  --enable-cachyos-repos Add the CachyOS repositories for this CPU, replacing
                         pacman with the CachyOS build and upgrading the system
                         to the optimized packages.
  --cachyos-kernel       Install the linux-cachyos kernel and add a boot entry
                         for it. Implies --enable-cachyos-repos.
  --skip-grub-theme      Install the GRUB theme files but leave the bootloader
                         configuration untouched.
  --x-server xorg|xlibre The X server: XLibre, a fork of Xorg, from its own
                         signed repository (x86_64 only), or Arch's Xorg.
                         Without the option the installed one is kept; a
                         system with none gets XLibre on x86_64 (Xorg with a
                         proprietary NVIDIA driver, and on aarch64).
                         lyona-x-server switches either way later.
  --x-server-force       With --x-server xlibre, switch even with a
                         proprietary NVIDIA driver installed (untested).
  --switch-to-networkmanager
                         On Arch Linux ARM with its stock systemd-networkd
                         setup, switch to NetworkManager at the next boot
                         without asking. An interactive install asks.
  --dry-run              Print the resolved plan and exit before changes.
  -h, --help             Show this help.
EOF
}

case "$DISTRO_FAMILY" in
arch)
	command -v pacman &>/dev/null || {
		err "Arch Linux was detected, but pacman was not found."
		exit 1
	}
	;;
*)
	err "Unsupported distribution: $DISTRO_NAME (ID=$DISTRO_ID on $DISTRO_MACHINE)"
	err "lyona supports Arch Linux, and Arch Linux ARM on aarch64 (experimental), only."
	exit 1
	;;
esac

BG_DIR="$HOME/Pictures/backgrounds"
ARCH="$DISTRO_MACHINE"
# The wallpapers, pinned to a reviewed commit (Sync Sprint 16 R16-16): they are
# fetched while sudo is cached. Re-pin after looking at what changed.
WALLPAPERS_URL="https://github.com/technicks89/nord-background.git"
WALLPAPERS_REF="8f3dc598c132eaabdba7e7af5dc0acb45fbaa2b3"
INSTALL_PROFILE="${DWM_INSTALL_PROFILE:-full}"
# Herdr was replaced by tmux (#552); the options and DWM_INSTALL_HERDR are
# accepted, and said to do nothing, in the 2026.12 releases.
HERDR_OPTION_USED=${DWM_INSTALL_HERDR:+DWM_INSTALL_HERDR}
# lyona-upgrade-all replaced Topgrade (#569); the same for its option and
# DWM_INSTALL_TOPGRADE.
TOPGRADE_OPTION_USED=${DWM_INSTALL_TOPGRADE:+DWM_INSTALL_TOPGRADE}
YAY_INSTALL_MODE=true
GEARLEVER_INSTALL_MODE="${DWM_INSTALL_GEARLEVER:-false}"
# fprintd, for Settings > Fingerprint (#483): only when asked for. Installing it
# changes no PAM file; each use is turned on in Settings.
FINGERPRINT_INSTALL_MODE="${DWM_INSTALL_FINGERPRINT:-false}"
# The dwm build questions, only when asked for (#289): they are dwm internals
# most users cannot judge, and a typo in one used to stop the install.
CONFIGURE_BUILD=false
NON_INTERACTIVE=false
ASSUME_YES=false
ARCH_GAMING_REPOS_APPROVED=false
CACHYOS_REPOS_APPROVED="${DWM_INSTALL_CACHYOS_REPOS:-false}"
CACHYOS_KERNEL_MODE="${DWM_INSTALL_CACHYOS_KERNEL:-false}"
CACHYOS_KERNEL=linux-cachyos
GRUB_THEME_MODE="${DWM_INSTALL_GRUB_THEME:-true}"
GRUB_THEME_NAME=CyberRe
# The X server (#599): empty keeps the installed one (Xorg on a new system).
X_SERVER="${DWM_INSTALL_X_SERVER:-}"
X_SERVER_FORCE=false
NETWORK_SWITCH_APPROVED=false
DRY_RUN=false

while (($# > 0)); do
	case "$1" in
	--profile)
		if (($# < 2)); then
			err "--profile requires a value."
			exit 1
		fi
		INSTALL_PROFILE=$2
		shift 2
		;;
	--profile=*)
		INSTALL_PROFILE=${1#*=}
		shift
		;;
	--non-interactive)
		NON_INTERACTIVE=true
		ASSUME_YES=true
		shift
		;;
	--yes)
		ASSUME_YES=true
		shift
		;;
	--install-herdr | --skip-herdr)
		HERDR_OPTION_USED=$1
		shift
		;;
	--skip-topgrade)
		TOPGRADE_OPTION_USED=$1
		shift
		;;
	--skip-yay)
		YAY_INSTALL_MODE=false
		shift
		;;
	--with-gearlever)
		GEARLEVER_INSTALL_MODE=true
		shift
		;;
	--configure-build)
		CONFIGURE_BUILD=true
		shift
		;;
	--with-fingerprint)
		FINGERPRINT_INSTALL_MODE=true
		shift
		;;
	--enable-arch-gaming-repos)
		ARCH_GAMING_REPOS_APPROVED=true
		shift
		;;
	--enable-cachyos-repos)
		CACHYOS_REPOS_APPROVED=true
		shift
		;;
	--cachyos-kernel)
		CACHYOS_KERNEL_MODE=true
		shift
		;;
	--skip-grub-theme)
		GRUB_THEME_MODE=false
		shift
		;;
	--x-server)
		if (($# < 2)); then
			err "--x-server requires a value: xorg or xlibre."
			exit 1
		fi
		X_SERVER=$2
		shift 2
		;;
	--x-server=*)
		X_SERVER=${1#*=}
		shift
		;;
	--x-server-force)
		X_SERVER_FORCE=true
		shift
		;;
	--switch-to-networkmanager)
		NETWORK_SWITCH_APPROVED=true
		shift
		;;
	--dry-run)
		DRY_RUN=true
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		err "Unknown option: $1"
		usage >&2
		exit 1
		;;
	esac
done

case "$INSTALL_PROFILE" in
core | minimal)
	INSTALL_PROFILE="core"
	;;
recommended | full) ;;
*)
	err "Unsupported DWM_INSTALL_PROFILE: $INSTALL_PROFILE"
	err "Supported profiles: core, recommended, full"
	exit 1
	;;
esac

if [[ -n $HERDR_OPTION_USED ]]; then
	warn "$HERDR_OPTION_USED does nothing now: Herdr was replaced by tmux, which is always installed. Set DWM_TMUX=1 to open it in every terminal; the option goes after the 2026.12 releases."
fi

if [[ -n $TOPGRADE_OPTION_USED ]]; then
	warn "$TOPGRADE_OPTION_USED does nothing now: lyona-upgrade-all replaced Topgrade, and is always installed; the option goes after the 2026.12 releases."
fi

case $GEARLEVER_INSTALL_MODE in
1 | true | yes) GEARLEVER_INSTALL_MODE=true ;;
0 | false | no) GEARLEVER_INSTALL_MODE=false ;;
*)
	err "Unsupported DWM_INSTALL_GEARLEVER: $GEARLEVER_INSTALL_MODE"
	err "Supported values: true, false"
	exit 1
	;;
esac

case $FINGERPRINT_INSTALL_MODE in
1 | true | yes) FINGERPRINT_INSTALL_MODE=true ;;
0 | false | no) FINGERPRINT_INSTALL_MODE=false ;;
*)
	err "Unsupported DWM_INSTALL_FINGERPRINT: $FINGERPRINT_INSTALL_MODE"
	err "Supported values: true, false"
	exit 1
	;;
esac

for cachyos_setting in CACHYOS_REPOS_APPROVED CACHYOS_KERNEL_MODE; do
	case "${!cachyos_setting}" in
	1 | true | yes)
		printf -v "$cachyos_setting" true
		;;
	0 | false | no)
		printf -v "$cachyos_setting" false
		;;
	*)
		err "Unsupported $cachyos_setting value: ${!cachyos_setting}"
		err "Supported values: true, false"
		exit 1
		;;
	esac
done
unset cachyos_setting

case "$GRUB_THEME_MODE" in
1 | true | yes)
	GRUB_THEME_MODE=true
	;;
0 | false | no)
	GRUB_THEME_MODE=false
	;;
*)
	err "Unsupported DWM_INSTALL_GRUB_THEME: $GRUB_THEME_MODE"
	err "Supported values: true, false"
	exit 1
	;;
esac

if [[ $CACHYOS_KERNEL_MODE == true ]]; then
	CACHYOS_REPOS_APPROVED=true
fi

case "$X_SERVER" in
'' | xorg) ;;
xlibre)
	if ! is_arch_family || [[ $ARCH != x86_64 ]]; then
		err "--x-server xlibre is for Arch Linux on x86_64: XLibre publishes no $ARCH packages."
		exit 1
	fi
	;;
*)
	err "Unsupported X server: $X_SERVER"
	err "Supported values: xorg, xlibre"
	exit 1
	;;
esac
if [[ $X_SERVER_FORCE == true && $X_SERVER != xlibre ]]; then
	err "--x-server-force applies to --x-server xlibre only."
	exit 1
fi
# The package map names the chosen server's packages, in the summary too.
# Without a choice, lyona-x-server's default, looked up once here rather than
# by every profile that names one: the installed server, else XLibre on
# x86_64 (Xorg with a proprietary NVIDIA driver). XLibre as that default,
# with no server installed yet, is set up by setup_x_server like a choice,
# but its failure falls back to Xorg instead of stopping the install.
X_SERVER_DEFAULT=false
# Xorg as the default of a system with no X server: the proprietary NVIDIA
# driver's, which the summary says.
X_SERVER_NVIDIA=false
if [[ -n $X_SERVER ]]; then
	export LYONA_X_SERVER=$X_SERVER
elif is_arch_family && [[ $ARCH == x86_64 ]]; then
	LYONA_X_SERVER=$("$REPO_DIR/scripts/lyona-x-server" default 2>/dev/null) || LYONA_X_SERVER=xorg
	[[ $LYONA_X_SERVER == xlibre ]] || LYONA_X_SERVER=xorg
	export LYONA_X_SERVER
	if [[ $LYONA_X_SERVER == xlibre ]] && ! pacman -Qq xlibre-xserver >/dev/null 2>&1; then
		X_SERVER_DEFAULT=true
	elif [[ $LYONA_X_SERVER == xorg && $("$REPO_DIR/scripts/lyona-x-server" status 2>/dev/null) == *'x-server: none'* ]]; then
		X_SERVER_NVIDIA=true
	fi
else
	export LYONA_X_SERVER=xorg
fi

if [[ ! -t 0 || ! -t 1 ]]; then
	NON_INTERACTIVE=true
	ASSUME_YES=true
fi

# After the terminal check: --non-interactive, or no terminal, both mean no one
# can answer the questions.
if [[ $CONFIGURE_BUILD == true && $NON_INTERACTIVE == true ]]; then
	err "--configure-build asks questions, so it needs a terminal and cannot run with --non-interactive; set DWM_REFRESH_RATE and the other DWM_* values instead (scripts/configure-build.sh --help)."
	exit 1
fi

if [[ $EUID -eq 0 && $DRY_RUN != true ]]; then
	err "Run this installer as a normal user. It invokes sudo only when needed."
	exit 1
fi

install_recommended_profile() {
	[[ $INSTALL_PROFILE == "recommended" || $INSTALL_PROFILE == "full" ]]
}

install_optional_profile() {
	[[ $INSTALL_PROFILE == "full" ]]
}

# Gear Lever (#260): opt-in with --with-gearlever. It needs about 1.7 GB of
# Flatpak runtimes; lyona-appimage opens AppImages without them.
install_gearlever_profile() {
	install_recommended_profile && [[ $GEARLEVER_INSTALL_MODE == true ]]
}

# Time synchronization (#258): systemd-timesyncd, part of systemd, is enabled
# when nothing else keeps the clock. Another NTP service, enabled or running, is
# the user's choice and is kept, as is a masked systemd-timesyncd. Prints one of
# other:UNIT, enabled, masked, missing, turned-off or off. The image install has
# it enabled already: archinstall's "ntp": true.
#
# Once lyona has seen it on, it records that (time_sync_marker), so a later
# "off" is the user's choice, from Settings or timedatectl set-ntp false: a
# re-run leaves it off (turned-off) instead of turning it back on (#268).
time_sync_marker() {
	printf '%s\n' "${LYONA_TIME_SYNC_MARKER:-/var/lib/lyona/time-sync}"
}

time_sync_state() {
	local unit state
	for unit in chronyd.service ntpd.service openntpd.service; do
		# Enabled to start at boot, not merely static, indirect or an alias,
		# which is-enabled also exits 0 for.
		state=$(systemctl is-enabled "$unit" 2>/dev/null) || :
		if [[ $state == enabled || $state == enabled-runtime ]] ||
			systemctl is-active --quiet "$unit" 2>/dev/null; then
			printf 'other:%s\n' "$unit"
			return 0
		fi
	done
	state=$(systemctl is-enabled systemd-timesyncd.service 2>/dev/null) || :
	case $state in
	enabled | enabled-runtime) printf 'enabled\n' ;;
	masked | masked-runtime) printf 'masked\n' ;;
	not-found | '') printf 'missing\n' ;;
	*)
		if [[ -e $(time_sync_marker) ]]; then
			printf 'turned-off\n'
		else
			printf 'off\n'
		fi
		;;
	esac
}

# Records that time synchronization has been on, once.
mark_time_sync() {
	local marker
	marker=$(time_sync_marker)
	[[ -e $marker ]] || sudo install -D -m 0644 /dev/null "$marker" 2>/dev/null || :
}

configure_time_sync() {
	local state
	state=$(time_sync_state)
	case $state in
	other:*) ok "Time synchronization: keeping ${state#other:}." ;;
	enabled)
		if systemctl is-active --quiet systemd-timesyncd.service 2>/dev/null; then
			ok "Time synchronization (systemd-timesyncd) is already enabled."
		elif [[ ${LYONA_SOURCE:-} == iso ]] || systemd-detect-virt --chroot >/dev/null 2>&1; then
			# The image install's chroot, where systemctl start is ignored: it
			# starts at the first boot.
			ok "Time synchronization (systemd-timesyncd) is enabled; it starts at boot."
		else
			info "Starting systemd-timesyncd, which is enabled but not running..."
			if sudo systemctl start systemd-timesyncd.service; then
				ok "systemd-timesyncd started."
			else
				warn "systemd-timesyncd could not be started; it starts at the next boot."
			fi
		fi
		mark_time_sync
		;;
	turned-off) info "Time synchronization is off: it was turned off after lyona set it up, so it stays off (turn it on in Settings or with timedatectl set-ntp true)." ;;
	masked) info "systemd-timesyncd is masked, so time synchronization was left off (sudo systemctl unmask systemd-timesyncd to use it)." ;;
	missing) warn "systemd-timesyncd was not found, so time synchronization was left off." ;;
	*)
		info "Enabling time synchronization (systemd-timesyncd)..."
		if sudo systemctl enable --now systemd-timesyncd.service; then
			ok "systemd-timesyncd enabled and started."
			mark_time_sync
		else
			warn "systemd-timesyncd could not be enabled; turn time synchronization on in Settings or with timedatectl set-ntp true."
		fi
		;;
	esac
}

# NetworkManager, on recommended and full (#292): the panel's network status
# and Wi-Fi come from it. It is enabled only when nothing else manages the
# network, so a working systemd-networkd, iwd, ConnMan, dhcpcd or netctl setup
# is never taken over. Prints image, enabled, masked, other:UNIT or off.
network_manager_state() {
	local unit state
	# The image install: its postinstall enables NetworkManager itself, and in
	# its chroot systemctl answers for the live medium, which runs networkd.
	if [[ ${LYONA_SOURCE:-} == iso ]] || systemd-detect-virt --chroot >/dev/null 2>&1; then
		printf 'image\n'
		return 0
	fi
	state=$(systemctl is-enabled NetworkManager.service 2>/dev/null) || :
	case $state in
	enabled | enabled-runtime)
		printf 'enabled\n'
		return 0
		;;
	masked | masked-runtime)
		printf 'masked\n'
		return 0
		;;
	esac
	for unit in systemd-networkd.service iwd.service connman.service dhcpcd.service; do
		state=$(systemctl is-enabled "$unit" 2>/dev/null) || :
		if [[ $state == enabled || $state == enabled-runtime ]] ||
			systemctl is-active --quiet "$unit" 2>/dev/null; then
			printf 'other:%s\n' "$unit"
			return 0
		fi
	done
	# netctl runs one unit per profile (netctl@PROFILE) or interface
	# (netctl-auto@IFACE): active now, or enabled to start at boot. Enabled
	# template instances are links in a *.wants directory.
	unit=$({
		systemctl list-units --type=service --state=active --plain --no-legend 'netctl*' 2>/dev/null
		systemctl list-unit-files --type=service --state=enabled --plain --no-legend 'netctl*' 2>/dev/null
	} | awk '$1 ~ /^netctl/ { print $1; exit }') || :
	if [[ -z $unit ]]; then
		for unit in "${LYONA_SYSTEMD_UNIT_DIR:-/etc/systemd/system}"/*.wants/netctl*; do
			[[ -e $unit || -L $unit ]] || continue
			unit=${unit##*/}
			break
		done
		[[ $unit != *'*'* ]] || unit=
	fi
	if [[ -n $unit ]]; then
		printf 'other:%s\n' "$unit"
		return 0
	fi
	printf 'off\n'
}

# Arch Linux ARM's root filesystems enable systemd-networkd with two stock
# DHCP files, en.network and eth.network (ARM1-06). That is the image's
# default, not a choice the user made, and with it the panel shows no network.
# Only that exact setup may be switched to NetworkManager, and only with
# approval: a changed or added file means someone configured networkd.
archarm_stock_networkd() {
	local dir=${LYONA_NETWORKD_DIR:-/etc/systemd/network} file name content
	local -a found=()

	[[ $DISTRO_ID == archarm ]] || return 1
	[[ $(network_manager_state) == other:systemd-networkd.service ]] || return 1
	# networkd beside a Wi-Fi or DHCP daemon is someone's setup, not the stock one.
	for name in iwd.service connman.service dhcpcd.service; do
		content=$(systemctl is-enabled "$name" 2>/dev/null) || :
		[[ $content != enabled && $content != enabled-runtime ]] || return 1
		! systemctl is-active --quiet "$name" 2>/dev/null || return 1
	done
	for file in "$dir"/*; do
		[[ -e $file || -L $file ]] || continue
		found+=("${file##*/}")
	done
	[[ ${found[*]} == "en.network eth.network" ]] || return 1
	# The files as shipped have a carriage return after DHCP=yes; line endings
	# are not configuration.
	for name in en eth; do
		[[ ! -L $dir/$name.network ]] || return 1
		content=$(<"$dir/$name.network")
		[[ ${content//$'\r'/} == "$(printf '[Match]\nName=%s*\n\n[Network]\nDHCP=yes\nDNSSEC=no' "$name")" ]] ||
			return 1
	done
}

# With the plan on screen, as the CachyOS question is. Yes by default: on the
# stock setup the switch is what makes the panel's network status work.
ask_network_switch() {
	local answer

	[[ $NETWORK_SWITCH_APPROVED != true ]] || return 0
	install_recommended_profile || return 0
	[[ $NON_INTERACTIVE != true && $DRY_RUN != true ]] || return 0
	archarm_stock_networkd || return 0
	printf 'Arch Linux ARM manages the network with systemd-networkd, its default.\n'
	printf 'Switch to NetworkManager at the next boot, so the panel and Settings show\n'
	printf 'the network and Wi-Fi? [Y/n] '
	read -r answer
	case "$answer" in
	n | N | no | NO)
		info "Keeping systemd-networkd; the panel shows no network status until NetworkManager is enabled."
		;;
	*)
		NETWORK_SWITCH_APPROVED=true
		;;
	esac
}

# NetworkManager enabled first, then systemd-networkd disabled (its Also=
# units with it: the sockets, wait-online and the generator), so a failure
# never leaves the next boot without a network manager. Neither is started
# or stopped now.
switch_to_network_manager() {
	info "Switching from systemd-networkd to NetworkManager at the next boot..."
	if ! sudo systemctl enable NetworkManager.service; then
		warn "NetworkManager could not be enabled; systemd-networkd still manages the network."
		return 0
	fi
	if ! sudo systemctl disable systemd-networkd.service; then
		sudo systemctl disable NetworkManager.service || :
		warn "systemd-networkd could not be disabled, so NetworkManager was left off; systemd-networkd still manages the network."
		return 0
	fi
	ok "NetworkManager replaces systemd-networkd at the next boot. To go back: sudo systemctl disable NetworkManager.service && sudo systemctl enable systemd-networkd.service"
}

# Enabled, not started: the install still downloads after this, and
# NetworkManager taking over the interfaces could drop the connection.
configure_network_manager() {
	local state
	state=$(network_manager_state)
	case $state in
	image) ok "NetworkManager is set up by the image installer." ;;
	enabled) ok "NetworkManager is already enabled." ;;
	masked) info "NetworkManager is masked, so it was left off (sudo systemctl unmask NetworkManager to use it)." ;;
	other:*)
		if [[ $NETWORK_SWITCH_APPROVED == true ]] && archarm_stock_networkd; then
			switch_to_network_manager
		else
			info "NetworkManager was installed but not enabled: ${state#other:} manages the network. The panel's network status needs NetworkManager."
		fi
		;;
	*)
		info "Enabling NetworkManager..."
		if sudo systemctl enable NetworkManager.service; then
			ok "NetworkManager enabled; it starts at the next boot."
		else
			warn "NetworkManager could not be enabled; the panel shows no network status until it is (sudo systemctl enable --now NetworkManager)."
		fi
		;;
	esac
}

# Bluetooth, on recommended and full (#380): bluez is installed with the
# desktop, but its service is not enabled by the package, so the panel and
# Settings showed no adapter after a reboot. Enabled only when the unit is
# there: a machine without bluez is left as it is.
bluetooth_state() {
	unit_setup_state bluetooth.service
}

# Whether install.sh has to enable UNIT, which its package leaves disabled.
# Prints image, enabled, masked, missing or off.
unit_setup_state() { # UNIT
	local state
	# The image install: its postinstall enables it in the target, and in its
	# chroot systemctl answers for the live medium.
	if [[ ${LYONA_SOURCE:-} == iso ]] || systemd-detect-virt --chroot >/dev/null 2>&1; then
		printf 'image\n'
		return 0
	fi
	state=$(systemctl is-enabled "$1" 2>/dev/null) || :
	# enabled-runtime is gone at the next reboot, the very bug: it is "off", so
	# it is enabled for good.
	case $state in
	enabled) printf 'enabled\n' ;;
	masked | masked-runtime) printf 'masked\n' ;;
	not-found | '') printf 'missing\n' ;;
	*) printf 'off\n' ;;
	esac
}

configure_bluetooth() {
	local state
	state=$(bluetooth_state)
	case $state in
	image) ok "Bluetooth is set up by the image installer." ;;
	enabled)
		if systemctl is-active --quiet bluetooth.service 2>/dev/null; then
			ok "Bluetooth (bluetooth.service) is already enabled."
		else
			info "Starting bluetooth.service, which is enabled but not running..."
			if sudo systemctl start bluetooth.service; then
				ok "bluetooth.service started."
			else
				warn "bluetooth.service could not be started; it starts at the next boot."
			fi
		fi
		;;
	masked) info "bluetooth.service is masked, so it was left off (sudo systemctl unmask bluetooth.service to use it)." ;;
	missing) info "bluetooth.service was not found (bluez is not installed), so Bluetooth was left off." ;;
	*)
		info "Enabling Bluetooth (bluetooth.service)..."
		if sudo systemctl enable --now bluetooth.service; then
			ok "bluetooth.service enabled and started."
		else
			warn "bluetooth.service could not be enabled; the panel and Settings show no Bluetooth adapter until it is (sudo systemctl enable --now bluetooth.service)."
		fi
		;;
	esac
}

# Printing, on recommended and full (#620): cups and avahi are installed with
# the desktop, but their packages enable nothing, so no network printer was
# ever found. cups.socket starts CUPS at its first use; with its web interface
# on, the package's default, it then stays running, and cups.path starts it at
# each boot. avahi-daemon finds the printers.
PRINTING_UNITS=(cups.socket cups.path avahi-daemon.service)

# unit_setup_state for a printing unit. A masked cups.service turns CUPS off:
# its socket and path could be enabled, but never started.
printing_unit_state() { # UNIT
	local state
	state=$(unit_setup_state "$1")
	if [[ $1 == cups.* && ($state == enabled || $state == off) &&
		$(unit_setup_state cups.service) == masked ]]; then
		state=masked
	fi
	printf '%s\n' "$state"
}

configure_printing() {
	local unit state
	for unit in "${PRINTING_UNITS[@]}"; do
		state=$(printing_unit_state "$unit")
		case $state in
		image)
			ok "The printing services are set up by the image installer."
			break
			;;
		enabled)
			if systemctl is-active --quiet "$unit" 2>/dev/null; then
				ok "Printing ($unit) is already enabled."
			elif sudo systemctl start "$unit"; then
				ok "$unit, which was enabled but not running, started."
			else
				warn "$unit could not be started; it starts at the next boot."
			fi
			;;
		masked)
			if [[ $unit == cups.* && $(unit_setup_state cups.service) == masked ]]; then
				info "cups.service is masked, so $unit was left as it is (sudo systemctl unmask cups.service to use it)."
			else
				info "$unit is masked, so it was left off (sudo systemctl unmask $unit to use it)."
			fi
			;;
		missing) info "$unit was not found, so it was left off." ;;
		*)
			if sudo systemctl enable --now "$unit"; then
				ok "$unit enabled and started."
			else
				warn "$unit could not be enabled; printers may not be found until it is (sudo systemctl enable --now $unit)."
			fi
			;;
		esac
	done
	# Without Avahi nothing answers the lookup, so one mask opts out of both.
	if [[ $(printing_unit_state avahi-daemon.service) == masked ]]; then
		info "avahi-daemon.service is masked, so the hosts: line of nsswitch.conf was left as it is."
	else
		configure_mdns_hosts
	fi
}

# The printing lines of the install summary.
print_printing_plan() {
	local unit state on='' off='' masked=''
	for unit in "${PRINTING_UNITS[@]}"; do
		state=$(printing_unit_state "$unit")
		case $state in
		image)
			printf '  Printing: services set up by the image installer\n'
			break
			;;
		enabled) on+=" $unit" ;;
		masked) masked+=" $unit" ;;
		*) off+=" $unit" ;;
		esac
	done
	[[ -z $on ]] || printf '  Printing:%s, already enabled\n' "$on"
	[[ -z $off ]] || printf '  Printing:%s, enabled and started once installed\n' "$off"
	[[ -z $masked ]] || printf '  Printing:%s, masked, left as they are\n' "$masked"
	[[ $off != *avahi-daemon* ]] ||
		printf "  Printer discovery: Avahi announces this computer's name and addresses on the local network (mask avahi-daemon.service to keep it off)\n"
	[[ $masked == *avahi-daemon* || $(mdns_hosts_state) != off ]] ||
		printf '  Printer names (.local): mdns4_minimal added to the hosts: line of /etc/nsswitch.conf (backed up first)\n'
}

# Whether the hosts: line of nsswitch.conf resolves .local names, which a
# network printer is addressed by. Prints set (an mdns entry), off, or custom:
# no line, none with the resolve or dns entry that mDNS goes before, or an mdns
# entry after resolve, whose "not found" ends the lookup before it.
mdns_hosts_state() {
	awk '
		/^[[:space:]]*hosts:/ && !seen {
			seen = 1
			sub(/#.*/, "")
			state = "custom"
			for (i = 2; i <= NF; i++) {
				if ($i ~ /^mdns/) { state = resolve ? "custom" : "set"; break }
				if ($i == "resolve") resolve = 1
				if ($i == "resolve" || $i == "dns") state = "off"
			}
		}
		END { print seen ? state : "custom" }
	' "${LYONA_NSSWITCH_CONF:-/etc/nsswitch.conf}" 2>/dev/null || printf 'custom\n'
}

# mdns4_minimal answers only .local names, over IPv4: the variant that also
# asks for IPv6 waits 5 seconds for each printer that has no IPv6 record. It
# goes before resolve and dns, whose "not found" would end the lookup, and
# after files, which Arch lists only after resolve: its own "not found" would
# hide a .local name in /etc/hosts, and let the network answer for it. An
# entry for a library that is not installed is not written. The first backup
# is kept, and a symbolic link is followed, not replaced.
configure_mdns_hosts() {
	local conf=${LYONA_NSSWITCH_CONF:-/etc/nsswitch.conf}
	pacman -Qq nss-mdns >/dev/null 2>&1 || {
		info "nss-mdns is not installed, so .local printer names were left as they are."
		return 0
	}
	case $(mdns_hosts_state) in
	set) ok "The hosts: line in $conf already has an mDNS entry for .local names." ;;
	custom) info "The hosts: line in $conf is not one lyona knows, so it was left as it is; to resolve .local printer names, put 'files mdns4_minimal [NOTFOUND=return]' on it, before any resolve or dns." ;;
	*)
		if { [[ -e $conf.lyona.bak ]] || sudo cp -p -- "$conf" "$conf.lyona.bak"; } &&
			sudo sed -i --follow-symlinks -E '0,/^[[:space:]]*hosts:/{/^[[:space:]]*hosts:/{
				s/[[:space:]](resolve|dns)([[:space:]]|$)/ mdns4_minimal [NOTFOUND=return]&/
				/[[:space:]:]files[[:space:]].*mdns4_minimal/!s/ mdns4_minimal/ files&/
			}}' "$conf"; then
			ok "mDNS lookup of .local names added to $conf (the original is $conf.lyona.bak)."
		else
			warn "$conf could not be changed; printers addressed by a .local name may not work."
		fi
		;;
	esac
}

# The closing line on starting the session (#426). `make install-user` keeps an
# existing ~/.xinitrc, so `startx` is offered only when that file starts dwm:
# lyona's copy, or one of the user's with a line that runs it. dwm counts only
# where a command starts, outside a comment: first on the line, or after exec,
# a D-Bus session wrapper, --, ;, &&, || or an opening quote (sh -c 'exec dwm'),
# by name or by path. `echo dwm` or `pkill dwm` does not start it.
startx_hint() {
	local xinitrc=$HOME/.xinitrc
	local starts_dwm="^([[:space:]]*|[^#]*(exec|dbus-run-session|dbus-launch|--|;|&&|[|][|]|['\"])[[:space:]]*)([^[:space:]#'\"]*/)?dwm([[:space:]'\";&|)]|\$)"
	if [[ ! -e $xinitrc ]] || grep -Eqs -- "$starts_dwm" "$xinitrc"; then
		printf "  • Log out and select the 'lyona' session, or start with: startx\n"
		return 0
	fi
	printf "  • Log out and select the 'lyona' session. Your ~/.xinitrc was kept and\n"
	printf "    does not start dwm, so startx runs it instead; %s has the line that does.\n" \
		"$REPO_DIR/scripts/.xinitrc"
}

# Same override the helper reads, so both agree about which machine they are
# looking at and either branch can be exercised in a test.
grub_in_use() {
	[[ -f ${LYONA_GRUB_DEFAULTS:-/etc/default/grub} ]] &&
		command -v grub-mkconfig &>/dev/null
}

# The theme files land with `make install-system`; this only selects one, and
# only when the machine actually boots with GRUB. It is reported in the
# summary above rather than done quietly, because it edits the bootloader.
apply_grub_theme() {
	if [[ $GRUB_THEME_MODE != true ]]; then
		info "Skipping GRUB theme selection (--skip-grub-theme)."
		return 0
	fi
	if ! grub_in_use; then
		info "No GRUB installation found; leaving the bootloader alone."
		return 0
	fi

	info "Selecting the $GRUB_THEME_NAME GRUB theme..."
	if "$REPO_DIR/scripts/lyona-grub-theme" apply "$GRUB_THEME_NAME"; then
		ok "GRUB boot menu themed."
	else
		# A failed theme edit must not fail an otherwise good install: the
		# helper backs up /etc/default/grub before touching it, and the
		# machine still boots with the configuration it had.
		warn "Could not select the GRUB theme; the bootloader was left as it was."
		warn "Re-run it by hand with: sudo lyona-grub-theme apply $GRUB_THEME_NAME"
	fi
}

arch_gaming_profile() {
	is_arch_family && [[ $INSTALL_PROFILE == "full" && $ARCH == "x86_64" ]]
}

arch_multilib_enabled() {
	pacman-conf --repo-list 2>/dev/null | command grep -Fxq multilib
}

cachyos_supported() {
	is_arch_family && [[ $ARCH == "x86_64" ]]
}

cachyos_repos_configured() {
	"$REPO_DIR/scripts/lyona-cachyos" status 2>/dev/null |
		command grep -Fxq 'cachyos-repos: configured'
}

# Before the summary: what this machine allows and already has, so the summary
# says it correctly.
prepare_cachyos_setup() {
	cachyos_supported || {
		if [[ $CACHYOS_REPOS_APPROVED == true ]]; then
			warn "The CachyOS repositories are x86_64 Arch only; skipping them."
			CACHYOS_REPOS_APPROVED=false
			CACHYOS_KERNEL_MODE=false
		fi
		return
	}
	if cachyos_repos_configured; then
		CACHYOS_REPOS_APPROVED=true
	fi
}

# After the summary (#294): the questions, interactive runs only.
ask_cachyos_setup() {
	local answer

	cachyos_supported || return 0
	if [[ $NON_INTERACTIVE == true || $DRY_RUN == true ]]; then
		return
	fi

	if [[ $CACHYOS_REPOS_APPROVED != true ]]; then
		printf 'Add the CachyOS repositories? This adds third-party repositories, replaces\n'
		printf 'pacman with the CachyOS build, and upgrades the system to the optimized\n'
		printf 'packages for this CPU. [y/N] '
		read -r answer
		case "$answer" in
		y | Y | yes | YES)
			CACHYOS_REPOS_APPROVED=true
			;;
		*)
			info "Continuing with the stock Arch repositories."
			return
			;;
		esac
	fi

	if [[ $CACHYOS_KERNEL_MODE != true ]]; then
		printf 'Install the %s kernel and add a boot entry for it? [y/N] ' "$CACHYOS_KERNEL"
		read -r answer
		case "$answer" in
		y | Y | yes | YES)
			CACHYOS_KERNEL_MODE=true
			;;
		esac
	fi
}

# The installed X server, as lyona-x-server status names it: xorg, xlibre,
# mixed or none.
installed_x_server() {
	"$REPO_DIR/scripts/lyona-x-server" status 2>/dev/null | sed -n 's/^x-server: //p'
}

# The X server the install leaves: what --x-server asked for, else the one
# installed, XLibre on a new x86_64 system (lyona-x-server default). The
# package map reads the same LYONA_X_SERVER.
x_server_planned() {
	printf '%s\n' "${LYONA_X_SERVER:-xorg}"
}

# Switches the X server as --x-server asked, before the package transaction,
# which then installs that server's packages (#599). XLibre was asked for by
# name, so a switch that fails stops the install; nothing of lyona's is
# installed yet, and the server that was there stays.
setup_x_server() {
	local -a args
	local noninteractive=0
	if [[ -z $X_SERVER ]]; then
		[[ $X_SERVER_DEFAULT == true ]] || return 0
		setup_default_x_server
		return 0
	fi
	# Only a system with XLibre's packages has anything to switch back.
	if [[ $X_SERVER == xorg && $(installed_x_server) != xlibre && $(installed_x_server) != mixed ]]; then
		return 0
	fi
	args=(use "$X_SERVER")
	[[ $X_SERVER_FORCE != true ]] || args+=(--force)
	[[ $NON_INTERACTIVE != true ]] || noninteractive=1
	info "Switching the X server to $X_SERVER..."
	if ! LYONA_X_SERVER_NONINTERACTIVE=$noninteractive "$REPO_DIR/scripts/lyona-x-server" "${args[@]}"; then
		err "The X server could not be switched to $X_SERVER; nothing of lyona's was installed."
		exit 1
	fi
}

# XLibre as the default of a system with no X server: set up as a choice is,
# but a failure (its repository or key unreachable, say) installs Xorg
# instead, and says how to switch later. lyona-x-server takes back what it
# added. If any of XLibre's packages did get installed (a transaction cut off
# part-way), Xorg's would conflict with them: the install goes on with
# XLibre, whose packages it installs, and says how to finish or undo.
setup_default_x_server() {
	local noninteractive=0
	[[ $NON_INTERACTIVE != true ]] || noninteractive=1
	info "Setting up XLibre, the default X server (Xorg instead: --x-server xorg)..."
	if LYONA_X_SERVER_NONINTERACTIVE=$noninteractive "$REPO_DIR/scripts/lyona-x-server" use xlibre; then
		return 0
	fi
	if [[ $("$REPO_DIR/scripts/lyona-x-server" status 2>/dev/null) != *'x-server: none'* ]]; then
		warn "XLibre's setup did not finish; the install goes on with XLibre. Finish it with: sudo lyona-x-server use xlibre (or go back: sudo lyona-x-server use xorg)"
		return 0
	fi
	export LYONA_X_SERVER=xorg
	warn "XLibre could not be set up; installing Xorg instead. To switch later: sudo lyona-x-server use xlibre"
}

setup_cachyos() {
	[[ $CACHYOS_REPOS_APPROVED == true ]] || return 0
	cachyos_supported || return 0

	if [[ $NON_INTERACTIVE == true ]]; then
		export LYONA_CACHYOS_NONINTERACTIVE=1
	fi

	info "Configuring the CachyOS repositories..."
	if ! "$REPO_DIR/scripts/lyona-cachyos" add-repos; then
		warn "CachyOS repository setup failed; continuing with the stock repositories."
		return 0
	fi
	ok "CachyOS repositories configured."

	if [[ $CACHYOS_KERNEL_MODE != true ]]; then
		return 0
	fi
	info "Installing the $CACHYOS_KERNEL kernel..."
	if ! "$REPO_DIR/scripts/lyona-cachyos" install-kernel "$CACHYOS_KERNEL"; then
		warn "The $CACHYOS_KERNEL kernel could not be installed."
		return 0
	fi
	ok "$CACHYOS_KERNEL installed."
}

confirm_arch_multilib_repository() {
	local answer

	if ! arch_gaming_profile || [[ $ARCH_GAMING_REPOS_APPROVED == true ]]; then
		return
	fi
	if arch_multilib_enabled; then
		ARCH_GAMING_REPOS_APPROVED=true
		return
	fi
	if [[ $NON_INTERACTIVE == true ]]; then
		warn "Skipping Arch gaming packages because the multilib repository was not approved."
		warn "Re-run with --enable-arch-gaming-repos to approve enabling [multilib]."
		return
	fi

	printf 'Enable the [multilib] repository for Steam, Gamescope, GameMode, and MangoHud? [y/N] '
	read -r answer
	case "$answer" in
	y | Y | yes | YES)
		ARCH_GAMING_REPOS_APPROVED=true
		;;
	*)
		warn "Multilib repository declined; skipping Steam, Gamescope, GameMode, and MangoHud."
		;;
	esac
}

configure_arch_multilib_repository() {
	local pacman_conf="/etc/pacman.conf"

	if ! is_arch_family || [[ $INSTALL_PROFILE != "full" || $ARCH != "x86_64" ]]; then
		return 1
	fi
	if [[ $ARCH_GAMING_REPOS_APPROVED != true ]]; then
		return 1
	fi

	if arch_multilib_enabled; then
		ok "The multilib repository is already enabled."
	else
		if [[ ! -f $pacman_conf ]]; then
			warn "pacman.conf not found; cannot enable the multilib repository."
			return 1
		fi

		info "Enabling the multilib repository..."
		if ! sudo sed -i \
			-e '/^#\[multilib\]/,/^#Include/ s/^#//' \
			"$pacman_conf"; then
			warn "Could not enable the multilib repository; skipping Arch gaming packages."
			return 1
		fi
		if ! arch_multilib_enabled; then
			warn "multilib section not found in pacman.conf; skipping Arch gaming packages."
			return 1
		fi
	fi
	# No pacman run of its own (#248): the package install right after is one
	# pacman -Syu --needed transaction, which syncs [multilib] with the other
	# databases and upgrades with it, so never -Sy alone (a partial upgrade). A
	# run that stops after enabling multilib leaves no sync behind, and the next
	# run's -Syu still upgrades.
}

configure_arch_gamemode_access() {
	local target_user

	if ! is_arch_family || [[ $INSTALL_PROFILE != "full" ]]; then
		return
	fi
	if ! getent group gamemode >/dev/null 2>&1; then
		warn "GameMode was not installed; skipping privileged tuning access."
		return
	fi

	target_user=$(id -un)
	if id -nG "$target_user" | tr ' ' '\n' | command grep -Fxq gamemode; then
		ok "$target_user already has GameMode tuning access."
		return
	fi

	info "Adding $target_user to the gamemode group..."
	sudo usermod -aG gamemode "$target_user"
	# A note, not a fault: the image install's closing screen lists warnings.
	info "Log out and back in before using GameMode privileged tuning."
}

ensure_yay_installed() {
	# One script installs yay, here and in the image's postinstall (#339):
	# scripts/install-yay builds yay-bin from its pin as this user, after closing
	# the sudo timestamp (#328), and installs it with pacman. A non-interactive
	# run installs it only where sudo needs no password (exit 3), since it can
	# answer neither sudo nor pacman.
	local status=0
	info "Installing yay as a standing AUR helper..."
	if [[ $NON_INTERACTIVE == true ]]; then
		INSTALL_YAY_NON_INTERACTIVE=1 "$REPO_DIR/scripts/install-yay" </dev/null || status=$?
	else
		"$REPO_DIR/scripts/install-yay" || status=$?
	fi
	case $status in
	0) ok "yay is available." ;;
	3) warn "yay was not installed: a non-interactive run installs it only where sudo needs no password. Run install-yay from a terminal to add it." ;;
	*) warn "yay was not installed; run install-yay later to try again." ;;
	esac
	return "$status"
}

package_line() {
	local profile=$1

	dwm_packages "$DISTRO_FAMILY" "$profile" | paste -sd ' ' -
}

print_summary_profile() {
	local label=$1
	local profile=$2
	local -a packages=()

	mapfile -t packages < <(dwm_packages "$DISTRO_FAMILY" "$profile")
	if ((${#packages[@]} == 0)); then
		printf '  %s: none\n' "$label"
		return 0
	fi
	# A count first; the names after it, wrapped, not as one long line (#294).
	printf '  %s: %d\n' "$label" "${#packages[@]}"
	printf '%s\n' "${packages[*]}" | fold -s -w 70 | sed 's/^/      /; s/ *$//'
}

# The GTK settings files theme-apply.sh writes lyona's theme, cursor and dark
# preference into, under make install-user. On the first install for this
# account (no install.state of lyona's yet), one that already sets any of those
# keys is someone else's choice, so it is kept as FILE.bak.TIMESTAMP first, as
# mybash keeps ~/.bashrc. A symlinked one too: theme-apply.sh replaces the link
# with a file, and the copy holds what it pointed to. A copy that fails stops
# the install before anything is themed. A later run finds install.state and
# leaves them alone.
gtk_settings_to_keep() {
	local config_home=${XDG_CONFIG_HOME:-$HOME/.config} file
	[[ ! -e ${XDG_STATE_HOME:-$HOME/.local/state}/lyona/install.state ]] || return 0
	for file in "$config_home/gtk-3.0/settings.ini" "$config_home/gtk-4.0/settings.ini" "$HOME/.gtkrc-2.0"; do
		[[ -f $file ]] || continue
		command grep -Eq '^[[:space:]]*gtk-(theme-name|cursor-theme-name|cursor-theme-size|application-prefer-dark-theme)[[:space:]]*=' "$file" ||
			continue
		printf '%s\n' "$file"
	done
}

keep_gtk_settings() {
	local file backup n
	while IFS= read -r file; do
		backup="$file.bak.$(date +%Y%m%d-%H%M%S)"
		n=1
		while [[ -e $backup || -L $backup ]]; do
			backup="$file.bak.$(date +%Y%m%d-%H%M%S).$n"
			n=$((n + 1))
		done
		if ! cp -p -- "$file" "$backup"; then
			err "Could not keep a copy of $file as $backup; stopping before lyona's GTK theme replaces it."
			return 1
		fi
		info "Keeping the previous $file as $backup"
	done < <(gtk_settings_to_keep)
}

# The plan, before anything changes: what it does to the system first, then
# the packages, then what it sets up for this account (#294).
print_install_summary() {
	echo ""
	printf 'Installation summary: %s, %s profile, %s\n' "$DISTRO_NAME" "$INSTALL_PROFILE" \
		"$([[ $NON_INTERACTIVE == true ]] && echo non-interactive || echo interactive)"

	echo ""
	echo "System changes:"
	# One transaction for every repository package (#247), gaming included
	# (#248), and the system upgrade with it.
	printf '  System upgrade: every installed package, in the same pacman -Syu --needed transaction as the packages below\n'
	if install_recommended_profile; then
		# Every change it makes is listed (Sync Sprint 16 R16-28).
		printf '  Shell configuration: mybash replaces ~/.bashrc and the fastfetch config with links (previous files kept as .bak.<time>)\n'
	fi
	if [[ $GRUB_THEME_MODE != true ]]; then
		printf '  GRUB theme: files installed, bootloader left unchanged (--skip-grub-theme)\n'
	elif grub_in_use; then
		printf '  GRUB theme: %s, selected in /etc/default/grub (backed up first)\n' "$GRUB_THEME_NAME"
		# lyona-grub-theme leaves a GRUB_DISABLE_BOOTNEXT the user set alone.
		if command grep -Eq '^[[:space:]]*GRUB_DISABLE_BOOTNEXT=' "${LYONA_GRUB_DEFAULTS:-/etc/default/grub}"; then
			printf '  GRUB firmware entries: as GRUB_DISABLE_BOOTNEXT in /etc/default/grub sets them (kept)\n'
		else
			printf '  GRUB firmware entries: "(EFI BootNext)" entries hidden (/etc/default/grub.d/90-lyona-menu.cfg)\n'
		fi
		# And the menu titles (#600), unless the user named them (status says
		# user for a drop-in read after lyona's, and for a file at lyona's
		# drop-in path that is not lyona's copy, which apply keeps too).
		if [[ $("$REPO_DIR/scripts/lyona-grub-theme" status 2>/dev/null | sed -n 's/^grub-distributor: //p') == user ]]; then
			printf '  GRUB menu name: as GRUB_DISTRIBUTOR sets it (kept)\n'
		else
			printf '  GRUB menu name: "Lyona Linux" (/etc/default/grub.d/90-lyona-distributor.cfg)\n'
		fi
	else
		printf '  GRUB theme: files installed; this machine does not boot with GRUB\n'
	fi
	if install_optional_profile; then
		local dm
		dm=$(detect_display_manager)
		if [[ -n $dm ]]; then
			printf '  Display manager: %s, already installed\n' "$dm"
		else
			printf '  Display manager: LightDM, installed and enabled\n'
		fi
		if arch_gaming_profile; then
			# Arch's own [multilib], not a third-party repository.
			if [[ $ARCH_GAMING_REPOS_APPROVED == true ]]; then
				printf '  Arch [multilib] repository: approved\n'
			elif arch_multilib_enabled; then
				printf '  Arch [multilib] repository: already enabled\n'
			else
				printf '  Arch [multilib] repository: requires separate confirmation\n'
			fi
			printf '  gamemode group: %s is added to it, with the gaming packages\n' "$(id -un)"
		fi
	fi
	if is_arch_family && [[ $ARCH == x86_64 ]]; then
		if [[ $(x_server_planned) == xlibre ]]; then
			printf '  X server: XLibre, from its own signed repository [xlibre-stable] (Xorg: --x-server xorg, or sudo lyona-x-server use xorg later)\n'
		elif [[ $X_SERVER_NVIDIA == true ]]; then
			printf '  X server: Xorg, with the proprietary NVIDIA driver (XLibre, untested with it: --x-server xlibre --x-server-force)\n'
		else
			printf '  X server: Xorg (XLibre: --x-server xlibre, or lyona-x-server use xlibre later)\n'
		fi
	fi
	if cachyos_supported; then
		if cachyos_repos_configured; then
			printf '  CachyOS repositories: already configured\n'
		elif [[ $CACHYOS_REPOS_APPROVED == true ]]; then
			printf '  CachyOS repositories: approved; they replace pacman with the CachyOS build and upgrade to optimized packages\n'
		elif [[ $NON_INTERACTIVE == true ]]; then
			printf '  CachyOS repositories: not requested (use --enable-cachyos-repos)\n'
		else
			printf '  CachyOS repositories: not requested (use --enable-cachyos-repos); an interactive install asks after this summary\n'
		fi
		if [[ $CACHYOS_KERNEL_MODE == true ]]; then
			printf '  CachyOS kernel: %s with a boot entry\n' "$CACHYOS_KERNEL"
		else
			printf '  CachyOS kernel: not requested (use --cachyos-kernel)\n'
		fi
	fi
	if install_recommended_profile; then
		local network
		network=$(network_manager_state)
		case $network in
		image) printf '  NetworkManager: set up by the image installer\n' ;;
		enabled) printf '  NetworkManager: already enabled\n' ;;
		masked) printf '  NetworkManager: installed; masked, left as it is\n' ;;
		other:*)
			if ! archarm_stock_networkd; then
				printf '  NetworkManager: installed, not enabled (%s manages the network)\n' "${network#other:}"
			elif [[ $NETWORK_SWITCH_APPROVED == true ]]; then
				printf "  NetworkManager: replaces systemd-networkd (Arch Linux ARM's default) at the next boot\n"
			else
				printf "  NetworkManager: installed, not enabled (systemd-networkd, Arch Linux ARM's default, manages the network); an interactive install asks after this summary to switch (or use --switch-to-networkmanager)\n"
			fi
			;;
		*) printf '  NetworkManager: installed and enabled; starts at the next boot\n' ;;
		esac
		local bluetooth
		bluetooth=$(bluetooth_state)
		case $bluetooth in
		image) printf '  Bluetooth: set up by the image installer\n' ;;
		enabled) printf '  Bluetooth: bluetooth.service, already enabled\n' ;;
		masked) printf '  Bluetooth: bluetooth.service is masked, left as it is\n' ;;
		*) printf '  Bluetooth: bluetooth.service enabled and started once bluez is installed\n' ;;
		esac
		print_printing_plan
	fi
	local time_sync
	time_sync=$(time_sync_state)
	case $time_sync in
	other:*) printf '  Time synchronization: %s, kept\n' "${time_sync#other:}" ;;
	enabled) printf '  Time synchronization: systemd-timesyncd, already enabled\n' ;;
	masked) printf '  Time synchronization: systemd-timesyncd is masked, left as it is\n' ;;
	turned-off) printf '  Time synchronization: turned off since lyona set it up, left off\n' ;;
	missing) printf '  Time synchronization: systemd-timesyncd not found, left off\n' ;;
	*) printf '  Time synchronization: systemd-timesyncd, enabled and started\n' ;;
	esac
	if command -v yay >/dev/null 2>&1 || command -v paru >/dev/null 2>&1; then
		printf '  AUR helper: already installed\n'
	elif [[ $YAY_INSTALL_MODE != true ]]; then
		printf '  AUR helper: skipped (--skip-yay)\n'
	elif [[ $NON_INTERACTIVE == true ]]; then
		printf '  AUR helper: %s; a non-interactive run installs it only where sudo needs no password\n' \
			"$("$REPO_DIR/scripts/install-yay" --print-plan)"
	else
		printf '  AUR helper: %s\n' "$("$REPO_DIR/scripts/install-yay" --print-plan)"
	fi

	echo ""
	echo "Packages:"
	print_summary_profile "Required packages" required
	if install_recommended_profile; then
		print_summary_profile "Recommended packages" recommended
	else
		printf '  Recommended packages: skipped\n'
	fi
	if install_optional_profile; then
		print_summary_profile "Optional extras" optional
		if arch_gaming_profile; then
			print_summary_profile "Arch gaming packages" gaming
		fi
	else
		printf '  Optional extras: skipped\n'
	fi
	print_summary_profile "Terminal candidates" terminal

	echo ""
	echo "For this account:"
	local build_overrides='' build_variable
	for build_variable in DWM_REFRESH_RATE DWM_FONT_SIZE DWM_MODKEY DWM_MFACT DWM_NMASTER \
		DWM_CURSORWARP DWM_SWALLOWFLOATING DWM_RESIZEHINTS; do
		[[ -z ${!build_variable:-} ]] || build_overrides+=" $build_variable=${!build_variable}"
	done
	if [[ -e $REPO_DIR/config.h ]]; then
		printf '  dwm build: your existing config.h, kept\n'
	elif [[ $CONFIGURE_BUILD == true && $DRY_RUN == true ]]; then
		printf '  dwm build: the --configure-build answers, asked before this summary in a real install\n'
	elif [[ $CONFIGURE_BUILD == true ]]; then
		printf '  dwm build: your answers above, written to config.h once you continue\n'
	elif [[ -n $build_overrides ]]; then
		printf '  dwm build: config.def.h defaults, with%s\n' "$build_overrides"
	else
		printf '  dwm build: config.def.h defaults (use --configure-build to choose)\n'
	fi
	local gtk_files
	gtk_files=$(gtk_settings_to_keep | sed "s|^$HOME/|~/|" | paste -sd ' ')
	if [[ -n $gtk_files ]]; then
		printf "  GTK theme: lyona's theme and cursor replace yours in %s (previous files kept as .bak.<time>)\n" "$gtk_files"
	fi
	if install_recommended_profile; then
		printf '  AppImages: opened with lyona-appimage, which adds them to the launcher (unless another handler is set)\n'
		if install_gearlever_profile; then
			printf '  Gear Lever: user-scoped Flathub install (%s)\n' 'it.mijorus.gearlever'
		else
			printf '  Gear Lever: not installed (optional; use --with-gearlever)\n'
		fi
		if [[ $FINGERPRINT_INSTALL_MODE == true ]]; then
			printf '  Fingerprint: fprintd installed; no PAM file changed (each use is turned on in Settings > Fingerprint)\n'
		else
			printf '  Fingerprint: fprintd not installed (optional; use --with-fingerprint)\n'
		fi
	fi
	if install_optional_profile; then
		if [[ -d $BG_DIR ]]; then
			printf '  Wallpapers: already present in %s\n' "$BG_DIR"
		else
			printf '  Wallpapers: downloaded into %s (pinned commit)\n' "$BG_DIR"
		fi
	fi
	# Ghostty is not packaged for Arch Linux ARM (dwm-packages.sh).
	local summary_terminal
	local -a summary_terminals=()
	for summary_terminal in "${LYONA_TERMINALS_INSTALLED[@]}"; do
		[[ $ARCH == aarch64 && $summary_terminal == ghostty ]] || summary_terminals+=("$summary_terminal")
	done
	printf '  Terminal: %s, chosen when one opens by what the GPU can run\n' \
		"$(lyona_terminals_text "${summary_terminals[@]}")"
	printf '  Terminal workspace: tmux (set DWM_TMUX=1 to open it in every terminal)\n'
	echo ""
}

confirm_install_summary() {
	local answer

	print_install_summary

	if [[ $DRY_RUN == true ]]; then
		ok "Dry run complete; no changes were made."
		exit 0
	fi

	# With the plan on screen, not before it on every run (#294).
	ask_cachyos_setup
	ask_network_switch

	if [[ $ASSUME_YES == true ]]; then
		return
	fi

	printf 'Continue with installation? [y/N] '
	read -r answer
	case "$answer" in
	y | Y | yes | YES) ;;
	*)
		err "Installation cancelled."
		exit 1
		;;
	esac
}

# The closing banner, and every warning of the run under it (#290), so a run
# that left something out does not end on "Installation Complete!".
print_completion_banner() {
	local message
	local -A seen=()
	# The child scripts' warnings too; each once, though reconcile runs twice.
	if [[ -n ${LYONA_INSTALL_WARNINGS_FILE:-} && -s $LYONA_INSTALL_WARNINGS_FILE ]]; then
		mapfile -t -O "${#INSTALL_WARNINGS[@]}" INSTALL_WARNINGS <"$LYONA_INSTALL_WARNINGS_FILE"
	fi
	local -a unique=()
	for message in "${INSTALL_WARNINGS[@]}"; do
		[[ -z ${seen[$message]+set} ]] || continue
		seen[$message]=1
		unique+=("$message")
	done
	INSTALL_WARNINGS=("${unique[@]}")
	echo ""
	echo "╔═══════════════════════════════════════════╗"
	if ((${#INSTALL_WARNINGS[@]} == 0)); then
		echo "║          Installation Complete!           ║"
		echo "╚═══════════════════════════════════════════╝"
		echo ""
		return 0
	fi
	echo "║   Installation finished, with warnings    ║"
	echo "╚═══════════════════════════════════════════╝"
	echo ""
	printf "${YELLOW}Finished with %d warning(s):${NC}\n" "${#INSTALL_WARNINGS[@]}"
	for message in "${INSTALL_WARNINGS[@]}"; do
		printf '  - %s\n' "$message"
	done
	echo ""
}

# A tip, never a change (#249): pacman.conf is the user's, and the installer
# does not alter system policy without asking. The image sets 10.
pacman_parallel_downloads_tip() {
	local value
	command -v pacman-conf >/dev/null 2>&1 || return 0
	value=$(pacman-conf ParallelDownloads 2>/dev/null) || return 0
	[[ $value =~ ^[0-9]+$ ]] || return 0
	((value < 10)) || return 0
	info "Tip: pacman downloads $value package(s) at a time. Setting ParallelDownloads = 10 in /etc/pacman.conf makes this install faster; the installer leaves that file to you."
}

# A tip, never a change (#365): with no Wi-Fi country, cfg80211 starts on the
# world domain, where 5 GHz is passive only, until an access point names its
# country. The image installer sets it from the timezone; here the country is
# the user's to choose. Said only on a machine with Wi-Fi and no country set
# in any of the places the kernel or wireless-regdb's udev rule reads.
# LYONA_SYSROOT moves those paths for the tests.
wifi_country_tip() {
	local root=${LYONA_SYSROOT:-} file
	[[ ${LYONA_SOURCE:-} != iso ]] || return 0
	compgen -G "$root/sys/class/ieee80211/*" >/dev/null || return 0
	grep -qs 'cfg80211\.ieee80211_regdom=' "$root/proc/cmdline" && return 0
	grep -qsE "^[[:space:]]*WIRELESS_REGDOM=[\"']?[A-Z0-9]{2}" "$root/etc/conf.d/wireless-regdom" && return 0
	for file in "$root"/etc/modprobe.d/*.conf "$root"/run/modprobe.d/*.conf "$root"/usr/lib/modprobe.d/*.conf; do
		grep -qsE '^[[:space:]]*options[[:space:]]+cfg80211[[:space:]].*ieee80211_regdom=' "$file" && return 0
	done
	info "Tip: no Wi-Fi country is set, so Wi-Fi starts on the world regulatory domain, where 5 GHz connects slowly or not at all. Uncomment your country's WIRELESS_REGDOM line in /etc/conf.d/wireless-regdom; the installer leaves that to you."
}

# The fallback terminals, one pacman run each, until one installs: only when
# none of the primary terminals is there after the package install.
install_supported_terminal() {
	local package
	while IFS= read -r package; do
		install_packages "$package" && return 0
	done < <(dwm_packages "$DISTRO_FAMILY" terminal)
	err "No supported terminal is available in the enabled repositories."
	return 1
}

# batch_skipped PACKAGE: whether the package install left PACKAGE out, as not in
# the enabled repositories.
batch_skipped() {
	[[ " ${DWM_BATCH_SKIPPED[*]} " == *" $1 "* ]]
}

configure_quickshell_picom_opacity() {
	local config="/etc/xdg/picom.conf"
	local backup="${config}.lyona.bak"
	local tooltip_rule="^([[:space:]]*\"[0-9]+([.][0-9]+)?:window_type = 'tooltip')(\"[[:space:]]*,?[[:space:]]*)$"
	local configured_rule="^[[:space:]]*\"[0-9]+([.][0-9]+)?:window_type = 'tooltip' && name != 'quickshell'\"[[:space:]]*,?[[:space:]]*$"
	local tmp

	if [[ ! -f $config ]]; then
		warn "Picom system config not found; skipping Quickshell opacity override."
		return
	fi
	if sudo grep -Eq "$configured_rule" "$config"; then
		ok "Quickshell Picom opacity is already configured."
		return
	fi
	if ! sudo grep -Eq "$tooltip_rule" "$config"; then
		# Picom 13 writes its rules in another syntax, and Quickshell's windows are
		# not tooltips there, so its tooltip opacity does not reach them: nothing
		# to change, and not a warning.
		info "Picom's tooltip opacity rule was not found; $config is left as it is."
		return
	fi

	tmp="$(mktemp)"
	if ! sudo sed -E \
		"s/${tooltip_rule}/\\1 \&\& name != 'quickshell'\\3/" \
		"$config" | tee "$tmp" >/dev/null; then
		rm -f "$tmp"
		warn "Could not prepare the Quickshell Picom opacity override."
		return
	fi

	if [[ ! -f $backup ]]; then
		sudo install -o root -g root -m 0644 "$config" "$backup"
	fi
	sudo install -o root -g root -m 0644 "$tmp" "$config"
	rm -f "$tmp"
	ok "Configured fully opaque Quickshell windows in Picom."
}

configure_displays_after_install() {
	local answer

	if [[ $NON_INTERACTIVE == true ]]; then
		info "Display setup is left for later: run dwm-display-setup after logging in to change it."
		return 0
	fi
	if [[ -z ${DISPLAY:-} ]] || ! command -v xrandr >/dev/null 2>&1; then
		warn "Display setup needs an active X11 session and was deferred."
		warn "After login, run: dwm-display-setup"
		return 0
	fi
	if ! xrandr --query 2>/dev/null | awk '$2 == "connected" { found = 1 } END { exit !found }'; then
		warn "No connected X11 outputs were detected; display setup was deferred."
		return 0
	fi

	printf 'Configure persistent display resolution and positioning now? [Y/n] '
	read -r answer
	case $answer in
	n | N | no | NO)
		warn "Display setup skipped. Run dwm-display-setup when ready."
		;;
	*)
		if ! "$REPO_DIR/scripts/dwm-display-setup" wizard; then
			warn "Display setup did not complete. Existing Xorg configuration was preserved."
			warn "Run dwm-display-setup to try again."
		fi
		;;
	esac
}

detect_display_manager() {
	local unit

	unit="$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || true)"
	case "$(basename "$unit")" in
	lightdm.service)
		echo "lightdm"
		return
		;;
	gdm.service)
		echo "gdm"
		return
		;;
	sddm.service)
		echo "sddm"
		return
		;;
	esac

	for unit in lightdm gdm sddm; do
		if command -v "$unit" &>/dev/null; then
			echo "$unit"
			return
		fi
	done
}

install_lightdm_config() {
	local lightdm_seat_section="Seat:*"
	local lightdm_greeter_session="lightdm-slick-greeter"
	local lightdm_session_wrapper="/etc/lightdm/Xsession"
	local lightdm_logind_check=true

	sudo make -C "$REPO_DIR/lightdm" \
		LIGHTDM_SEAT_SECTION="$lightdm_seat_section" \
		LIGHTDM_GREETER_SESSION="$lightdm_greeter_session" \
		LIGHTDM_SESSION_WRAPPER="$lightdm_session_wrapper" \
		LIGHTDM_LOGIND_CHECK="$lightdm_logind_check" \
		install
}

echo ""
echo "╔═══════════════════════════════════════════╗"
echo "║              lyona Installer              ║"
echo "╚═══════════════════════════════════════════╝"
echo ""
info "Distribution: $DISTRO_NAME"
info "Install profile: $INSTALL_PROFILE"
pacman_parallel_downloads_tip
prepare_cachyos_setup
# Before the summary, into a staging directory (#289): the answers are part of
# what it shows, and become config.h only once the install goes ahead, so a
# declined summary leaves nothing behind. An existing config.h is kept, so then
# there is nothing to ask.
BUILD_CONFIG_STAGING=
if [[ $CONFIGURE_BUILD == true && $DRY_RUN != true ]]; then
	if [[ -e $REPO_DIR/config.h ]]; then
		info "config.h exists and is kept, so --configure-build asks nothing; remove config.h to choose again."
	else
		BUILD_CONFIG_STAGING=$(mktemp -d)
		trap 'rm -rf -- "$BUILD_CONFIG_STAGING"' EXIT
		"$REPO_DIR/scripts/configure-build.sh" --output "$BUILD_CONFIG_STAGING/config.h"
	fi
fi
confirm_install_summary
# Scripts this install runs that warn and carry on (lyona-reconcile-user, also
# under make install-user) add their warnings here, for the closing list (#290).
LYONA_INSTALL_WARNINGS_FILE=$(mktemp)
export LYONA_INSTALL_WARNINGS_FILE
trap 'rm -f -- "$LYONA_INSTALL_WARNINGS_FILE"; [[ -z ${BUILD_CONFIG_STAGING:-} ]] || rm -rf -- "$BUILD_CONFIG_STAGING"' EXIT
confirm_arch_multilib_repository
step_timer "CachyOS repositories"
setup_cachyos
step_timer "X server"
setup_x_server

step_timer "Build configuration"
if [[ -n $BUILD_CONFIG_STAGING && -f $BUILD_CONFIG_STAGING/config.h && ! -e $REPO_DIR/config.h ]]; then
	mv -fT -- "$BUILD_CONFIG_STAGING/config.h" "$REPO_DIR/config.h"
	ok "config.h written from your answers."
fi
# config.h from the defaults (or DWM_* values) when there is none yet; one made
# from the answers above, or earlier, is kept.
"$REPO_DIR/scripts/configure-build.sh" --non-interactive

# Every repository package in one pacman transaction (#247): one dependency
# resolution, one download, one run of each hook, and the system upgrade with
# it. The required profiles fail the install when a package is missing, before
# anything of lyona's is installed; any other missing package is left out with a
# warning (dwm_install_batch). Gaming too (#248), once [multilib] is set up.
step_timer "Packages"
currentdm="$(detect_display_manager)"
mapfile -t batch_required < <(dwm_collect_packages build build-upgrade-all x11 runtime-required)
batch_optional=()
if install_recommended_profile; then
	mapfile -t -O "${#batch_required[@]}" batch_required < <(dwm_collect_packages desktop)
	mapfile -t batch_optional < <(dwm_collect_packages browser media system-management screenshot-optional \
		theme theme-gtk fonts shell theme-optional)
fi
mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_collect_packages terminal-primary)
if install_recommended_profile && [[ $FINGERPRINT_INSTALL_MODE == true ]]; then
	mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_collect_packages fingerprint)
fi
if install_optional_profile; then
	mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_collect_packages optional)
	[[ -n $currentdm ]] ||
		mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_collect_packages lightdm)
fi
# Gaming, in the same transaction (#248): [multilib] is enabled first, as
# approved, and this machine's Vulkan drivers come before Steam, so pacman never
# picks a Vulkan provider for it (Sync Sprint 16). A legacy NVIDIA branch's
# 32-bit utilities may not be in the repositories; then they are left out, as
# any missing gaming package is.
gaming_queued=false
if install_optional_profile && arch_gaming_profile; then
	if [[ $ARCH_GAMING_REPOS_APPROVED != true ]]; then
		warn "Arch gaming packages were skipped because the multilib repository was not approved."
	elif configure_arch_multilib_repository; then
		mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_vulkan_driver_packages)
		mapfile -t -O "${#batch_optional[@]}" batch_optional < <(dwm_collect_packages gaming)
		gaming_queued=true
	else
		warn "Multilib repository setup failed; no gaming packages were installed."
	fi
fi
batch_flags=()
[[ $NON_INTERACTIVE != true ]] || batch_flags=(--noconfirm)
info "Installing the packages in one transaction (pacman -Syu --needed, which also upgrades the system)..."
if ! dwm_install_batch "${batch_flags[@]}" batch_required batch_optional; then
	err "The packages could not be installed, so nothing of lyona's was installed. Fix what pacman reported above, then run the installer again."
	exit 1
fi
for package in "${DWM_BATCH_SKIPPED[@]}"; do
	warn "$package is not in the enabled repositories and was left out."
done
ok "Packages installed."
# Qt modules from two Qt releases, from a repository part way through a Qt
# update, stop Quickshell from starting: one release, from Arch, instead.
if ! dwm_repair_qt_set "${batch_flags[@]}"; then
	warn "The installed Qt modules could not be checked, or installed again from Arch as one Qt release; if Quickshell does not start, update the system again later."
elif ((${#DWM_QT_REPAIRED[@]} > 0)); then
	ok "Qt modules installed from Arch, all one release: ${DWM_QT_REPAIRED[*]}."
fi

if install_recommended_profile; then
	if ! env -u DWM_TEST_MODE -u DWM_TEST_QUICKSHELL_VERSION \
		"$REPO_DIR/scripts/dwm-quickshell-version-check"; then
		err "The installed Quickshell build is incompatible with lyona."
		exit 1
	fi
	! batch_skipped maim || warn "maim is unavailable in the enabled repositories; screenshot hotkeys will remain disabled."
	! batch_skipped qt6ct || warn "qt6ct is unavailable in the enabled repositories; Qt apps may not respect dark mode."
	step_timer "Default apps and AppImages"
	# The per-user changes every install path shares (#273): the profile record,
	# the browser, media and image defaults, the AppImage handler and the
	# hotkeys migration. Before Gear Lever, which may take AppImages over; make
	# install-user runs it again, which changes nothing.
	"$REPO_DIR/scripts/lyona-reconcile-user" --profile "$INSTALL_PROFILE" ||
		warn "The account's defaults were not all reconciled; run scripts/lyona-reconcile-user to try again."
	gearlever_state=${XDG_STATE_HOME:-$HOME/.local/state}/lyona
	if install_gearlever_profile; then
		info "Setting up Gear Lever for AppImage management..."
		# Flatpak cannot install for the user inside the image installer's chroot
		# ("User 1000 does not exist"), so there it is left for the first login,
		# whose session startup installs it (Sync Sprint 16, found in a VM). The image
		# always runs this in arch-chroot (LYONA_SOURCE=iso), which systemd-detect-virt
		# cannot see: it gives the chroot its own PID namespace.
		if [[ ${LYONA_SOURCE:-} == iso ]] || systemd-detect-virt --chroot >/dev/null 2>&1; then
			if mkdir -p -- "$gearlever_state" && : >"$gearlever_state/pending-gearlever"; then
				info "Gear Lever will be installed at your first login."
			else
				warn "Gear Lever was not set up; after logging in, run install-gearlever."
			fi
		elif "$REPO_DIR/scripts/install-gearlever"; then
			ok "Gear Lever is installed."
		else
			warn "Gear Lever setup failed; retry with scripts/install-gearlever when Flathub is reachable."
		fi
	elif [[ -e $gearlever_state/pending-gearlever ]]; then
		# Left by an earlier install for the first login: Gear Lever is opt-in now.
		rm -f -- "$gearlever_state/pending-gearlever" &&
			info "Gear Lever is no longer installed by default; its pending first-login install was cancelled (use --with-gearlever to install it)."
	fi
else
	warn "Skipping recommended desktop dependencies for core profile."
	"$REPO_DIR/scripts/lyona-reconcile-user" --profile "$INSTALL_PROFILE" ||
		warn "The account's defaults were not all reconciled; run scripts/lyona-reconcile-user to try again."
fi

if command -v picom >/dev/null 2>&1; then
	configure_quickshell_picom_opacity
fi

if install_optional_profile; then
	! $gaming_queued || configure_arch_gamemode_access
else
	warn "Skipping optional desktop extras for $INSTALL_PROFILE profile."
fi

if install_recommended_profile; then
	# Replaces ~/.bashrc with a link, keeping the previous file as a
	# timestamped ~/.bashrc.bak.*, so this stays inside the recommended profile rather than
	# running for a core install.
	step_timer "mybash"
	info "Installing the mybash shell configuration..."
	if "$REPO_DIR/scripts/install-mybash"; then
		ok "mybash shell configuration installed; open a new shell to pick it up."
	else
		warn "The mybash shell configuration was not installed; the default bash prompt remains."
	fi

fi

step_timer "Terminal"
terminal=""
# dwm-terminal chooses between the ones lyona installs when one opens (#552);
# any one is enough.
for t in "${LYONA_TERMINALS_INSTALLED[@]}"; do command -v "$t" &>/dev/null && {
	terminal="$t"
	break
}; done
if [[ -n $terminal ]]; then
	ok "Terminals installed; dwm-terminal opens the best one this machine's GPU can run."
else
	warn "None of $(lyona_terminals_text "${LYONA_TERMINALS_INSTALLED[@]}") was installed; falling back to another supported terminal."
	terminal=$(lyona_terminal_first_found || :)
	if [ -z "$terminal" ]; then
		install_supported_terminal
		terminal="$(detect_terminal)"
	fi
fi

# Herdr, which this installed on request before tmux replaced it (#552), is
# left where it is: it is the user's to remove.
if [[ -x $HOME/.local/bin/herdr ]]; then
	info "Herdr is no longer used: dwm-terminal opens tmux with DWM_TMUX=1. Remove ~/.local/bin/herdr when you no longer want it."
fi

if install_optional_profile && command -v xdg-user-dirs-update &>/dev/null; then
	xdg-user-dirs-update
fi

if install_optional_profile; then
	step_timer "Wallpapers"
	mkdir -p "$HOME/Pictures"
	if [ ! -d "$BG_DIR" ]; then
		info "Downloading wallpapers..."
		# Shallow, and without the repository itself: a full clone left ~139
		# MiB of history sitting in the wallpaper folder for every tool that
		# walks it, and nothing here ever pulls updates. Fetched beside it and
		# moved in whole, so a failed download leaves no folder behind.
		bg_tmp=
		if bg_tmp=$(mktemp -d "$HOME/Pictures/.wallpapers.XXXXXX") &&
			git -C "$bg_tmp" init --quiet &&
			git -C "$bg_tmp" fetch --quiet --depth 1 "$WALLPAPERS_URL" "$WALLPAPERS_REF" 2>/dev/null &&
			git -C "$bg_tmp" -c advice.detachedHead=false checkout --quiet FETCH_HEAD &&
			rm -rf -- "$bg_tmp/.git" && mv -- "$bg_tmp" "$BG_DIR"; then
			ok "Wallpapers downloaded to $BG_DIR"
		else
			[[ -z $bg_tmp ]] || rm -rf -- "$bg_tmp"
			warn "Failed to download wallpapers. Add your own to $BG_DIR."
		fi
	else
		ok "Wallpapers already present."
	fi
fi

step_timer "Display manager"
if [ -n "$currentdm" ]; then
	ok "Display manager already installed: $currentdm"
elif ! install_optional_profile; then
	warn "No display manager found; skipping display-manager installation for $INSTALL_PROFILE profile."
elif pacman -Qq lightdm >/dev/null 2>&1; then
	# Installed with the other packages.
	info "No display manager was found - enabling LightDM..."
	sudo systemctl enable lightdm.service
	currentdm="lightdm"
	ok "LightDM installed and enabled."
else
	warn "LightDM could not be installed, so no display manager was enabled; start lyona with startx."
fi

step_timer "Time synchronization"
configure_time_sync

if install_recommended_profile; then
	step_timer "NetworkManager"
	configure_network_manager
	wifi_country_tip
	step_timer "Bluetooth"
	configure_bluetooth
	step_timer "Printing"
	configure_printing
fi

if [[ $YAY_INSTALL_MODE == true ]]; then
	step_timer "yay"
	ensure_yay_installed || true
fi

step_timer "Build (make clean; make)"
cd "$REPO_DIR"
make clean
make
# Its headers are required packages, installed above: a build without them
# would leave it out with only a warning.
[[ -x lyona-upgrade-all/build/lyona-upgrade-all ]] || {
	err "lyona-upgrade-all was not built; its headers (tomlplusplus, cli11) are missing."
	exit 1
}

# After the build: the greeter's GTK theme is generated from themes.toml with
# lyona-toml, which `make` builds. Deployed before it, a fresh checkout failed
# here and the image install stopped half-done (Sync Sprint 16, found booting
# the 2026.10.0-beta.1 image in a VM).
if [[ $currentdm == "lightdm" ]]; then
	step_timer "LightDM greeter config"
	info "Deploying LightDM Slick Greeter config..."
	install_lightdm_config
	ok "LightDM config deployed."
fi
# UPDATE-001 install provenance: an ISO install passes LYONA_SOURCE/LYONA_COMMIT
# through the environment (archiso/airootfs/root/lyona-postinstall.sh); an
# existing-system install leaves both unset and the Makefile falls back to the
# local checkout's own git HEAD. Passed as make arguments, not relied on
# through `sudo`'s environment, which does not preserve it by default.
provenance_args=()
[[ -z ${LYONA_SOURCE:-} ]] || provenance_args+=("LYONA_SOURCE=$LYONA_SOURCE")
[[ -z ${LYONA_COMMIT:-} ]] || provenance_args+=("LYONA_COMMIT=$LYONA_COMMIT")
step_timer "make install-system"
# DATADIR is the Makefile's default for the PREFIX, recorded in /etc/lyona-release,
# which the updater reads: one rule for the layout, not a second copy here (#325).
sudo make install-system \
	USER_HOME="$HOME" \
	OWNER="$(id -un)" \
	"${provenance_args[@]}"
step_timer "make install-user"
keep_gtk_settings
make install-user \
	USER_HOME="$HOME" \
	OWNER="$(id -un)" \
	XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" \
	XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}" \
	XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}" \
	"${provenance_args[@]}"
step_timer "GRUB theme"
apply_grub_theme
step_timer "Display setup"
configure_displays_after_install

print_step_timer_summary

print_completion_banner
info "Detected: $DISTRO_NAME"
echo "  • Installed version: $("$REPO_DIR/scripts/lyona-version" print 2>/dev/null || echo unknown)"
echo "  • Build configuration: $REPO_DIR/config.h"
echo "  • Reconfigure by removing config.h and running the installer again"
echo "  • Display setup: dwm-display-setup"
echo "  • Update everything (system, AUR, other tools): lyona-upgrade-all"
if grub_in_use; then
	echo "  • GRUB theme: lyona-grub-theme status (remove with lyona-grub-theme remove)"
fi
startx_hint
if [[ $currentdm == "lightdm" ]]; then
	echo "  • Start LightDM now (optional): sudo systemctl start lightdm.service"
fi
echo ""
echo "  SUPER+/   keybind viewer     SUPER+X  terminal"
echo "  SUPER+F1  control center     SUPER+R  app launcher"
echo "  SUPER+Q   close window"
echo ""
echo "  Full reference: docs/src/keybinds.md or SUPER+/ in dwm"
echo ""
