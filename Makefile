# dwm - dynamic window manager
# See LICENSE file for copyright and license details.

.SILENT:

include config.mk

OWNER ?= $(or $(SUDO_USER),$(USER))
USER_HOME ?= $(shell getent passwd "${OWNER}" 2>/dev/null | cut -d: -f6)
XDG_CONFIG_HOME ?= ${USER_HOME}/.config
XDG_DATA_HOME ?= ${USER_HOME}/.local/share
XDG_STATE_HOME ?= ${USER_HOME}/.local/state
DATA_DIR  := ${XDG_DATA_HOME}/lyona
CFG_DIR   := ${XDG_CONFIG_HOME}
# Shared data (cursor and GTK themes, the GRUB theme, licenses). For the system
# prefixes /usr and /usr/local it is /usr/share, as install.sh and every image
# install use: an update by a release before 2026.10.0-beta.6 runs install-system
# with no DATADIR, so this default must agree with them (#280 VM). Any other
# PREFIX keeps its data inside it, PREFIX/share.
DATADIR   ?= $(if $(filter /usr /usr/local,${PREFIX}),/usr/share,${PREFIX}/share)
SYSTEMDUSERDIR ?= ${PREFIX}/lib/systemd/user
# The system user the update's root helper builds dwm as (#336, decision D-36),
# declared for systemd-sysusers and created by install-system.
SYSUSERS_DIR = /usr/lib/sysusers.d
SYSUSERS_CONF = config/systemd/lyona-update.conf
BUILD_USER = lyona-build
# UPDATE-001 install provenance. The ISO build passes both through the
# environment (archiso/airootfs/root/lyona-postinstall.sh). A release archive
# carries the commit it was made from in .lyona-commit (written by `make
# release`, never tracked), which is read first: an update installs from the
# extracted archive, which has no .git, and the directory it is extracted into
# may lie inside some other repository (#457). A checkout has no stamp and uses
# its own HEAD; "unknown" is the last resort.
LYONA_COMMIT ?= $(shell grep -Exm1 '[0-9a-f]{40}' .lyona-commit 2>/dev/null || git -C . rev-parse HEAD 2>/dev/null || printf unknown)
LYONA_SOURCE ?= $(if $(wildcard .git),checkout,tarball)
CAPITAINE_DARK_THEME = Capitaine-Cursors
CAPITAINE_LIGHT_THEME = Capitaine-Cursors-White
# The palettes in config/themes.toml, one GTK theme each (Lyona-ID): the one
# place the list is read, for uninstall, the legacy removal, the release
# manifest and the root helper's backups (#337; install-gtk-themes reads the
# file itself through lyona-gtk-theme). An id that is not a plain name is left
# out, as the removals as root require.
GTK_THEME_IDS := $(shell awk '/^\[theme\./ { id = $$0; sub(/^\[theme\./, "", id); sub(/\].*$$/, "", id); if (id ~ /^[A-Za-z0-9_-]+$$/) print id }' config/themes.toml 2>/dev/null)
CAPITAINE_LICENSE_DIR = ${DATADIR}/licenses/lyona/capitaine-cursors
GRUB_THEME_NAME = CyberRe
GRUB_THEME_LICENSE_DIR = ${DATADIR}/licenses/lyona/grub-themes
# Tests never act on the desktop they are started from (#368). Run inside a
# session, theme tests reloaded the live Picom and wrote the user's GSettings,
# and the whole desktop flashed. For a check goal, every recipe loses the
# session's display and bus: an Xvfb test gets a fresh one from xvfb-run and
# dbus-run-session inside its recipe. GSettings stays in memory, and the
# inherited runtime directory (Quickshell's IPC sockets, the display helper's
# state), wherever the session keeps it, is swapped for a private one. No
# installed root helper is found (LYONA_NO_TRUSTED_HELPERS,
# scripts/dwm-trust.sh), so no test reaches polkit and the real system
# helpers. The XDG base directories (XDG_CONFIG_HOME, XDG_DATA_HOME,
# XDG_STATE_HOME, XDG_CACHE_HOME) are swapped for private ones too (#404):
# helpers prefer them to HOME, so a test that gave its helper a HOME of its
# own still wrote the user's kept display layout and Picom log, and a test
# that sets neither would reach the real home through the fallback. HOME
# itself stays the session's (the test root, git), so a test that stages
# files for a helper gives it a HOME of its own. The make variables of the
# same names serve the install goals, which no check goal runs against the
# real home, so they are redefined rather than kept apart; CFG_DIR and
# DATA_DIR above keep their values. Every DWM_* and LYONA_* variable the
# caller exported is dropped too (#408): helpers take these as overrides, and
# CONTRIBUTING.md has a developer export LYONA_DEV_SCRIPTS for the whole
# session, so a test that does not set one ran a helper the caller's variable
# pointed at. A value a recipe sets, or `make VAR=value`, still reaches the
# test. LYONA_TEST_KEPT holds what survives: the run's own variables, and the
# knobs a developer passes a test (DWM_TEST_TMP_ROOT, DWM_SECURITY_CONTAINER,
# DWM_IDLE_WATCHERS_SECONDS, DWM_TEST_MONITORS, DWM_TEST_PICOM_CAPTURE), which
# no helper reads. scripts/run-tests and tests/lib.sh do the same for what
# they start, with the same list. The locale is the caller's no longer either
# (#447): C.UTF-8 through LANG, and no LC_* or LANGUAGE. Under a C locale (ssh,
# a TTY, cron) Qt printed its locale warning on the standard output of
# `quickshell ipc`, which tests read. A test that wants another locale sets
# LANG for what it runs.
LYONA_TEST_KEPT := DWM_TEST_TMP_ROOT DWM_TEST_WORKSPACE DWM_TEST_RUNNER_TOKEN \
	LYONA_TEST_ISOLATED LYONA_NO_TRUSTED_HELPERS DWM_SECURITY_CONTAINER \
	DWM_IDLE_WATCHERS_SECONDS DWM_TEST_MONITORS DWM_TEST_PICOM_CAPTURE
ifneq ($(filter check check-% release-check,$(MAKECMDGOALS)),)
unexport DISPLAY WAYLAND_DISPLAY XAUTHORITY
# A suite started over SSH runs as one started on the desktop: lyona-update
# skips pkexec and its runtime check over SSH (#609).
unexport SSH_CONNECTION SSH_CLIENT SSH_TTY
LYONA_TEST_INHERITED := $(foreach v,$(filter-out $(LYONA_TEST_KEPT),$(filter DWM_% LYONA_%,$(.VARIABLES))),$(if $(findstring environment,$(origin $(v))),$(v)))
# A bare unexport would change what make exports by default.
ifneq ($(strip $(LYONA_TEST_INHERITED)),)
unexport $(LYONA_TEST_INHERITED)
endif
export GSETTINGS_BACKEND := memory
export LANG := C.UTF-8
unexport LC_ALL LC_CTYPE LC_NUMERIC LC_TIME LC_COLLATE LC_MONETARY LC_MESSAGES LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE LC_MEASUREMENT LC_IDENTIFICATION LANGUAGE
export DBUS_SESSION_BUS_ADDRESS := unix:path=/nonexistent/lyona-tests-have-no-session-bus
export LYONA_TEST_ISOLATED := 1
export LYONA_NO_TRUSTED_HELPERS := 1
LYONA_TEST_ROOT := $(or $(TMPDIR),$(DWM_TEST_TMP_ROOT),$(HOME)/tmp)
export XDG_RUNTIME_DIR := $(LYONA_TEST_ROOT)/lyona-test-runtime
export XDG_CONFIG_HOME := $(LYONA_TEST_ROOT)/lyona-test-config
export XDG_DATA_HOME := $(LYONA_TEST_ROOT)/lyona-test-data
export XDG_STATE_HOME := $(LYONA_TEST_ROOT)/lyona-test-state
export XDG_CACHE_HOME := $(LYONA_TEST_ROOT)/lyona-test-cache
$(shell mkdir -p -m 700 '$(XDG_RUNTIME_DIR)' '$(XDG_CONFIG_HOME)' '$(XDG_DATA_HOME)' '$(XDG_STATE_HOME)' '$(XDG_CACHE_HOME)')
endif
run_managed_test = if [ -n "$${DWM_TEST_WORKSPACE:-}" ] && [ -n "$${DWM_TEST_RUNNER_TOKEN:-}" ] && [ "$${TMPDIR:-}" = "$${DWM_TEST_WORKSPACE}" ] && [ -f "$${DWM_TEST_WORKSPACE}/.runner" ] && [ ! -L "$${DWM_TEST_WORKSPACE}/.runner" ] && [ "$$(cat "$${DWM_TEST_WORKSPACE}/.runner" 2>/dev/null)" = "$${DWM_TEST_RUNNER_TOKEN}" ]; then $(1); else scripts/run-tests $(1); fi

SRC = drw.c dwm.c util.c tomlparser.c config.c
OBJ = ${SRC:.c=.o}

INSTALL_COMMANDS = \
	scripts/active-audio \
	scripts/dwm-accessibility-settings \
	scripts/check-deps.sh \
	scripts/disable-powersaving \
	scripts/dwm-controlcenter \
	scripts/dwm-default-apps \
	scripts/dwm-diagnostics \
	scripts/dwm-display-profile \
	scripts/dwm-display-setup \
	scripts/dwm-keybinds \
	scripts/dwm-layout-settings \
	scripts/dwm-clipboard-history \
	scripts/dwm-lock \
	scripts/dwm-lock-watch \
	scripts/dwm-blank-watch \
	scripts/dwm-lid-watch \
	scripts/dwm-panel-settings \
	scripts/dwm-quickshell-launcher \
	scripts/dwm-quickshell-controls \
	scripts/dwm-quickshell-controlcenter \
	scripts/dwm-settings-power \
	scripts/dwm-settings-fingerprint \
	scripts/dwm-quickshell-network \
	scripts/dwm-quickshell-pointer \
	scripts/dwm-quickshell-state \
	scripts/dwm-quickshell-version-check \
	scripts/dwm-status \
	scripts/dwm-system-health \
	scripts/dwm-system-management \
	scripts/dwm-polkit \
	scripts/dwm-cursor-reload \
	scripts/dwm-xkbset \
	scripts/dwm-settings-picom \
	scripts/lyona-gtk-theme \
	scripts/lyona-release \
	scripts/dwm-screenshot \
	scripts/dwm-session-launch \
	scripts/dwm-settings \
	scripts/dwm-settings-display \
	scripts/dwm-settings-display-profiles \
	scripts/dwm-settings-input \
	scripts/dwm-settings-appearance \
	scripts/dwm-settings-font \
	scripts/dwm-settings-wallpaper \
	scripts/dwm-settings-theme \
	scripts/dwm-settings-toolkit \
	scripts/dwm-settings-provider \
	scripts/dwm-terminal \
	scripts/dwm-xdg-autostart \
	scripts/dwm-flatpak-setup \
	scripts/install-gearlever \
	scripts/lyona-appimage \
	scripts/install-mybash \
	scripts/install-yay \
	scripts/lyona-cachyos \
	scripts/lyona-console-theme \
	scripts/lyona-grub-theme \
	scripts/lyona-plymouth-theme \
	scripts/lyona-shell \
	scripts/lyona-update \
	scripts/lyona-update-indicator \
	scripts/lyona-update-terminal \
	scripts/lyona-version \
	scripts/lyona-weather \
	scripts/lyona-x-server \
	scripts/nvidia-gpu \
	scripts/nvidia-suspend-test.sh \
	scripts/nvidia-temp \
	scripts/pkg-scan.py \
	scripts/protonrestart \
	scripts/theme-apply.sh \
	scripts/webapp-create \
	scripts/webapp-launch \
	scripts/xdg-enable-autostart.sh \
	scripts/xscreensaver-setup.sh
# lyona-upgrade-all is a command too, though compiled (#569): in the names, so
# uninstall removes it and an update's backup and rollback cover it.
INSTALL_COMMAND_NAMES = $(notdir ${INSTALL_COMMANDS}) $(notdir ${UPGRADE_ALL})
# Shell code the commands source, not commands: installed to PREFIX/lib/lyona,
# beside PREFIX/bin, where a command finds it relative to itself (a checkout
# keeps it beside the scripts). Sync Sprint 12 S12-13 step 1.
INSTALL_LIBS = \
	scripts/dwm-aur.sh \
	scripts/dwm-desktop-entry.sh \
	scripts/dwm-packages.sh \
	scripts/dwm-paths.sh \
	scripts/dwm-preview.sh \
	scripts/dwm-preview-core.sh \
	scripts/dwm-printing.sh \
	scripts/dwm-proc.sh \
	scripts/dwm-quickshell-lifecycle.sh \
	scripts/dwm-session.sh \
	scripts/dwm-simple-watch.sh \
	scripts/dwm-theme-resolve.sh \
	scripts/dwm-utils.sh \
	scripts/dwm-trust.sh \
	scripts/dwm-watchdog.sh \
	scripts/dwm-xdg.sh \
	scripts/dwm-xsession.sh \
	scripts/dwm-xsettings-config.sh \
	scripts/lyona-install-verify.sh \
	scripts/lyona-terminals.sh
INSTALL_LIB_NAMES = $(notdir ${INSTALL_LIBS})
# Installed by an earlier S12-13 step and no longer: the developer tool
# dev-sync-install.sh runs from a checkout, and lyona-update now sources
# lyona-install-verify.sh.
RETIRED_LIB_NAMES = dev-sync-install.sh
# Commands installed before and no longer, removed from PREFIX/bin on install:
# power-management.sh changed /etc/tlp.conf and sysctl as root, outside the
# Settings model's preview and recovery (#282); Settings > Power is the way.
# install-herdr went with Herdr (#552), install-topgrade with Topgrade (#569).
# The root helper backs up those still installed before an update removes
# them, so a rollback puts them back.
RETIRED_COMMAND_NAMES = power-management.sh install-herdr install-topgrade
# The session scripts dwm runs at login and logout, not commands: executable,
# in LIB_DIR, where dwm finds them from its own location (S12-13 step 3). Before,
# only a per-user copy existed, so an account that never ran install-user had
# no session startup at all.
INSTALL_SESSION_SCRIPTS = scripts/autostart.sh scripts/autostop.sh
INSTALL_SESSION_SCRIPT_NAMES = $(notdir ${INSTALL_SESSION_SCRIPTS})
LIB_DIR = ${PREFIX}/lib/lyona
# The Python package behind dwm-system-management (Sync Sprint 12 S12-16):
# installed to PREFIX/lib/lyona/python, where the command finds it.
PYTHON_PACKAGE = lyona_system_management
INSTALL_PYTHON = $(sort $(wildcard scripts/${PYTHON_PACKAGE}/*.py))
PYTHON_LIB_DIR = ${LIB_DIR}/python
# The shipped default TOMLs, read-only, which dwm and the theme helpers fall
# back to. In PREFIX/share/lyona, found from the executable like LIB_DIR (not
# DATADIR, which install.sh sets only at install time). S12-13 step 2.
INSTALL_DEFAULTS = config/hotkeys.toml config/themes.toml config/window-rules.toml config/layout.toml
INSTALL_DEFAULT_NAMES = $(notdir ${INSTALL_DEFAULTS})
SHARE_DIR = ${PREFIX}/share/lyona
# autorandr runs these around a layout change: Picom kept out of it (#386),
# and light-locker's leftover blanking windows cleared after it (#416).
AUTORANDR_HOOKS = 50-lyona-picom 60-lyona-locker
# And this before it picks a profile: the service's run is left to lid-sync on
# a display whose lid watcher runs, so one program owns the layout (#579).
AUTORANDR_BLOCK_HOOKS = 40-lyona-lid-sync
AUTORANDR_HOOK_DIR = /etc/xdg/autorandr
PRIVILEGED_HELPERS = scripts/dwm-settings-display-root scripts/dwm-system-health-root \
	scripts/lyona-update-root scripts/dwm-settings-fingerprint-root scripts/lyona-fingerprint-pam
PRIVILEGED_HELPER_DIR = ${PREFIX}/libexec/lyona
POLKIT_ACTIONS = config/polkit/com.lyona.settings-display.policy \
	config/polkit/com.lyona.system-health.policy \
	config/polkit/com.lyona.fingerprint.policy \
	config/polkit/com.lyona.update.policy
# polkit does not search PREFIX-relative paths; this is a fixed system path
# regardless of PREFIX.
POLKIT_ACTIONS_DIR = /usr/share/polkit-1/actions
# PackageKit's service runs lyona-cachyos sync-packagekit before it starts, so
# it reads pacman's architectures (#541). A drop-in in the administrator's unit
# folder, since PackageKit's package owns the unit itself.
PACKAGEKIT_DROPIN = config/systemd/packagekit-lyona-architectures.conf
PACKAGEKIT_DROPIN_DIR = /etc/systemd/system/packagekit.service.d
PACKAGEKIT_DROPIN_NAME = lyona-architectures.conf
# Avahi reads the host name only when it starts: while it runs, a path unit
# restarts it on a change (#623). The drop-in starts the watch with Avahi, so
# there is nothing to enable. lyona-update-root names them too, for
# a release tree without SYSTEM_FILES below.
AVAHI_HOSTNAME_UNITS = lyona-avahi-hostname.path lyona-avahi-hostname.service
AVAHI_DROPIN = config/systemd/avahi-daemon-lyona-hostname.conf
AVAHI_DROPIN_DIR = /etc/systemd/system/avahi-daemon.service.d
AVAHI_DROPIN_NAME = lyona-hostname.conf

RELEASE_NAME = lyona-${VERSION}
RELEASE_ARCHIVE = release/${RELEASE_NAME}.tar.gz
SOURCE_DATE_EPOCH ?= $(shell git log -1 --format=%ct 2>/dev/null || printf '0')

# dwm-window-thumb captures window previews for the overview (Sync Sprint 9
# S9-01). It is a separate program, not part of the window manager, and needs
# libX11 and libXrender (already a build dependency, through Xft): the X server
# scales the window down (#323). It also tells the shell's popups whether a
# compositor runs (#384), through libxcb's XFixes (libxcb is a dependency
# already; check-build-deps checks the module).
THUMB = dwm-window-thumb
THUMB_MODULES = x11 xrender xcb xcb-xfixes
THUMB_LIBS = $(shell ${PKG_CONFIG} --libs ${THUMB_MODULES})

# lyona-toml, the scripts' one reader of the TOML files, built on dwm's own
# parser (Sync Sprint 12 S12-14, D-20). Installed in LIB_DIR, off PATH.
TOML_TOOL = lyona-toml
# dwm-xwatch tells the state bridge which X properties changed (Sync Sprint 16
# R16-40): one watcher for every window. Installed beside lyona-toml.
XWATCH = dwm-xwatch
XWATCH_LIBS = $(shell ${PKG_CONFIG} --libs x11)
# dwm-clipboard-observer, clipboard history's filtering source (#469): started
# by the shell only while the user has turned history on. Installed beside
# dwm-xwatch; xcb-xfixes and xcb-res, which dwm and the previews already need.
CLIPBOARD = dwm-clipboard-observer
CLIPBOARD_MODULES = xcb xcb-xfixes xcb-res
CLIPBOARD_LIBS = $(shell ${PKG_CONFIG} --libs ${CLIPBOARD_MODULES})
# lyona-upgrade-all, Topgrade's clean-room replacement in C++20 (#551, D-37),
# built and installed with the rest since #569. One object per source, built
# in parallel: as one compiler call it took about 50 s. Its headers
# (tomlplusplus, cli11: the build-upgrade-all packages) are needed only to
# build it. `all` and `all-root` leave it out, with a warning, when they are
# missing: an install from before #569 has not got them, and its installed
# lyona-update, which builds the next release, does not know to ask for them.
# `make lyona-upgrade-all` needs them.
UPGRADE_ALL_DIR = lyona-upgrade-all/build
UPGRADE_ALL = ${UPGRADE_ALL_DIR}/lyona-upgrade-all
UPGRADE_ALL_SRC = $(sort $(wildcard lyona-upgrade-all/src/*.cpp lyona-upgrade-all/src/steps/*.cpp))
UPGRADE_ALL_HDR = $(sort $(wildcard lyona-upgrade-all/src/*.hpp lyona-upgrade-all/src/steps/*.hpp))
UPGRADE_ALL_OBJ = $(patsubst lyona-upgrade-all/src/%.cpp,${UPGRADE_ALL_DIR}/%.o,${UPGRADE_ALL_SRC})
# Compiler runs at once: one per CPU, but no more than one per 700 MB of
# available memory (a file takes up to about 650 MB: a Raspberry Pi has a few
# GB for four CPUs). Under make -j, make's own job count instead.
UPGRADE_ALL_JOBS ?=
# no: `all` and `all-root` leave it out, without a warning (tests that build a
# whole release many times, and do not test this tool).
WITH_UPGRADE_ALL ?= auto
UPGRADE_ALL_MAN = lyona-upgrade-all/lyona-upgrade-all.1
# Its shell completions (#594), written by the built program at install time
# (--gen-completion) into each shell's own folder under DATADIR.
UPGRADE_ALL_BASH_COMPLETION = ${DATADIR}/bash-completion/completions/lyona-upgrade-all
UPGRADE_ALL_ZSH_COMPLETION = ${DATADIR}/zsh/site-functions/_lyona-upgrade-all
UPGRADE_ALL_FISH_COMPLETION = ${DATADIR}/fish/vendor_completions.d/lyona-upgrade-all.fish
UPGRADE_ALL_COMPLETIONS = ${UPGRADE_ALL_BASH_COMPLETION} ${UPGRADE_ALL_ZSH_COMPLETION} ${UPGRADE_ALL_FISH_COMPLETION}
UPGRADE_ALL_CXXFLAGS ?= ${OPTIMISATIONS} -std=c++20 -Wall -Wextra -pedantic \
	-Wformat -Wformat-security -fstack-protector-strong -fPIE

# The single files and folders install-system puts outside its lists above and
# outside PREFIX's own lyona folders: what the root helper already on a system
# backs up before it installs this release, and a rollback restores or removes
# (the release-tree contract, SPEC.md). uninstall removes them, and the check
# after an update reports one that is missing. The root helper takes only names of lyona's own in
# the folders managed_system_file (scripts/lyona-update-root) knows.
SYSTEM_FILES = ${SYSUSERS_DIR}/lyona-update.conf \
	${PACKAGEKIT_DROPIN_DIR}/${PACKAGEKIT_DROPIN_NAME} \
	${AVAHI_DROPIN_DIR}/${AVAHI_DROPIN_NAME} \
	$(addprefix /etc/systemd/system/,${AVAHI_HOSTNAME_UNITS}) \
	$(foreach phase,preswitch postswitch,$(addprefix ${AUTORANDR_HOOK_DIR}/${phase}.d/,${AUTORANDR_HOOKS})) \
	$(addprefix ${AUTORANDR_HOOK_DIR}/block.d/,${AUTORANDR_BLOCK_HOOKS}) \
	${DATADIR}/applications/lyona-appimage.desktop \
	${DATADIR}/grub/themes/${GRUB_THEME_NAME} \
	${UPGRADE_ALL_COMPLETIONS} ${MANPREFIX}/man1/lyona-upgrade-all.1

all: dwm ${THUMB} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD} upgrade-all-if-headers

.c.o:
	${CC} ${CPPFLAGS} ${CFLAGS} -c $<

${OBJ}: config.h config.mk Makefile
drw.o: drw.h util.h
dwm.o: drw.h util.h rtconfig.h fullscreen.h
config.o: rtconfig.h tomlparser.h util.h
util.o: util.h
tomlparser.o: tomlparser.h

config.h:
	cp config.def.h $@

dwm: check-build-deps ${OBJ}
	${CC} -o $@ ${OBJ} ${LDFLAGS} ${LDLIBS}

# What the update's root helper builds as root: every program and object that
# never includes config.h. dwm, which does, it builds as an unprivileged user
# (make dwm). The names all-root and dwm are part of the release-tree contract
# an installed helper relies on (SPEC.md section 6, #337).
all-root: check-build-deps ${THUMB} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD} $(filter-out dwm.o,${OBJ}) upgrade-all-if-headers

${THUMB}: check-build-deps ${THUMB}.c config.mk Makefile
	${CC} ${CPPFLAGS} ${CFLAGS} -o $@ ${THUMB}.c ${LDFLAGS} ${THUMB_LIBS}

${XWATCH}: check-build-deps ${XWATCH}.c config.mk Makefile
	${CC} ${CPPFLAGS} ${CFLAGS} -o $@ ${XWATCH}.c ${LDFLAGS} ${XWATCH_LIBS}

${CLIPBOARD}: check-build-deps ${CLIPBOARD}.c config.mk Makefile
	${CC} ${CPPFLAGS} ${CFLAGS} -o $@ ${CLIPBOARD}.c ${LDFLAGS} ${CLIPBOARD_LIBS}

${TOML_TOOL}: ${TOML_TOOL}.c tomlparser.o util.o tomlparser.h util.h config.mk Makefile
	${CC} ${CPPFLAGS} ${CFLAGS} -o $@ ${TOML_TOOL}.c tomlparser.o util.o ${LDFLAGS}

check-build-deps:
	@command -v "${PKG_CONFIG}" >/dev/null 2>&1 || { \
		echo "Missing required command: ${PKG_CONFIG}" >&2; \
		exit 1; \
	}
	@missing="$$(for module in ${PKG_MODULES} ${THUMB_MODULES} ${CLIPBOARD_MODULES}; do \
		"${PKG_CONFIG}" --exists "$$module" || printf '%s ' "$$module"; \
	done)"; \
	if [ -n "$$missing" ]; then \
		echo "Missing required pkg-config modules: $$missing" >&2; \
		echo "Run ./install.sh or install the matching development packages." >&2; \
		exit 1; \
	fi

clean:
	rm -f dwm ${THUMB} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD} ${OBJ} *.orig *.rej
	rm -rf lyona-upgrade-all/build

native:
	$(MAKE) clean
	$(MAKE) OPTIMISATIONS="${NATIVE_OPTIMISATIONS}" all

install:
	if [ -z "${DESTDIR}" ] && [ "$$(id -u)" -eq 0 ] && \
		{ [ -z "${OWNER}" ] || [ "${OWNER}" = root ]; }; then \
		echo "Refusing to install user files as root. Run install-user as the target user." >&2; \
		exit 1; \
	fi
	if [ "$$(id -u)" -eq 0 ] && [ -n "${OWNER}" ] && [ "${OWNER}" != root ]; then \
		test -n "${USER_HOME}" || { echo "USER_HOME could not be determined." >&2; exit 1; }; \
		command -v runuser >/dev/null 2>&1 || { \
			echo "runuser is required to build user-owned sources without root privileges." >&2; \
			exit 1; \
		}; \
		runuser -u "${OWNER}" -- env HOME="${USER_HOME}" $(MAKE) all; \
	else \
		$(MAKE) all; \
	fi
	$(MAKE) install-system
	if [ -z "${DESTDIR}" ]; then \
		if [ "$$(id -u)" -eq 0 ]; then \
			target_user="${OWNER}"; \
			if [ -z "$$target_user" ] || [ "$$target_user" = root ]; then \
				echo "Refusing to install user files as root. Run install-user as the target user." >&2; \
				exit 1; \
			fi; \
			command -v runuser >/dev/null 2>&1 || { \
				echo "runuser is required to install user files without root privileges." >&2; \
				exit 1; \
			}; \
			target_uid="$$(id -u "$$target_user")"; \
			runuser -u "$$target_user" -- env -u DBUS_SESSION_BUS_ADDRESS \
				HOME="${USER_HOME}" XDG_RUNTIME_DIR="/run/user/$$target_uid" \
				$(MAKE) install-user \
				USER_HOME="${USER_HOME}" OWNER="$$target_user" \
				XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" \
				XDG_DATA_HOME="${XDG_DATA_HOME}" \
				XDG_STATE_HOME="${XDG_STATE_HOME}"; \
		else \
			$(MAKE) install-user; \
		fi; \
	else \
		echo "==> DESTDIR set; skipping user configuration."; \
	fi

# A failed copy stops the install (#627): -e inside the loops, which otherwise
# report only their last command, and pipefail for "sed | install". An install
# that went on would record itself as complete.
install-system: SHELL := /bin/bash
install-system: .SHELLFLAGS := -e -o pipefail -c
install-system:
	@test -x dwm || { echo "dwm is not built. Run make before install-system." >&2; exit 1; }
	@test -x ${THUMB} || { echo "${THUMB} is not built. Run make before install-system." >&2; exit 1; }
	@test ! ${THUMB}.c -nt ${THUMB} || { echo "${THUMB} is stale. Run make before install-system." >&2; exit 1; }
	@test -x ${XWATCH} || { echo "${XWATCH} is not built. Run make before install-system." >&2; exit 1; }
	@test ! ${XWATCH}.c -nt ${XWATCH} || { echo "${XWATCH} is stale. Run make before install-system." >&2; exit 1; }
	@test -x ${CLIPBOARD} || { echo "${CLIPBOARD} is not built. Run make before install-system." >&2; exit 1; }
	@test ! ${CLIPBOARD}.c -nt ${CLIPBOARD} || { echo "${CLIPBOARD} is stale. Run make before install-system." >&2; exit 1; }
	@test -x ${TOML_TOOL} || { echo "${TOML_TOOL} is not built. Run make before install-system." >&2; exit 1; }
	@for input in ${TOML_TOOL}.c tomlparser.c tomlparser.h tomlparser.o util.c util.h util.o config.h config.mk Makefile; do \
		test ! "$$input" -nt ${TOML_TOOL} || { echo "${TOML_TOOL} is stale. Run make before install-system." >&2; exit 1; }; \
	done
	@for input in ${SRC} ${OBJ} drw.h util.h tomlparser.h rtconfig.h fullscreen.h config.h config.mk Makefile; do \
		test -e "$$input" || { echo "dwm build input is missing: $$input. Run make before install-system." >&2; exit 1; }; \
		test ! "$$input" -nt dwm || { echo "dwm is stale. Run make before install-system." >&2; exit 1; }; \
	done
	@! test -e ${UPGRADE_ALL} || for input in ${UPGRADE_ALL_SRC} ${UPGRADE_ALL_HDR} config.mk Makefile; do \
		test ! "$$input" -nt ${UPGRADE_ALL} || { echo "lyona-upgrade-all is stale. Run make before install-system." >&2; exit 1; }; \
	done
	$(MAKE) remove-legacy-shared-data
	$(MAKE) install-gtk-themes
	$(MAKE) install-cursors
	$(MAKE) install-grub-theme
	@echo ""
	@echo "==> Installing system files..."
	install -Dm755 dwm ${DESTDIR}${PREFIX}/bin/dwm
	install -Dm755 ${THUMB} ${DESTDIR}${PREFIX}/bin/${THUMB}
	sed "s/VERSION/${VERSION}/g" dwm.1 | install -Dm644 /dev/stdin ${DESTDIR}${MANPREFIX}/man1/dwm.1
	@# Left out of the build without its headers (UPGRADE_ALL above). An
	@# earlier release's copy is removed then (#580): it would not match this
	@# release, and the manifest and the live-install check leave it out. An
	@# update backs it up first, so a rollback puts it back.
	if test -e ${UPGRADE_ALL}; then \
		install -Dm755 ${UPGRADE_ALL} ${DESTDIR}${PREFIX}/bin/lyona-upgrade-all && \
		sed "s/VERSION/${VERSION}/g" ${UPGRADE_ALL_MAN} | \
			install -Dm644 /dev/stdin ${DESTDIR}${MANPREFIX}/man1/lyona-upgrade-all.1 && \
		${UPGRADE_ALL} --gen-completion bash | install -Dm644 /dev/stdin ${DESTDIR}${UPGRADE_ALL_BASH_COMPLETION} && \
		${UPGRADE_ALL} --gen-completion zsh | install -Dm644 /dev/stdin ${DESTDIR}${UPGRADE_ALL_ZSH_COMPLETION} && \
		${UPGRADE_ALL} --gen-completion fish | install -Dm644 /dev/stdin ${DESTDIR}${UPGRADE_ALL_FISH_COMPLETION}; \
	else \
		echo "==> lyona-upgrade-all was not built (it needs tomlplusplus and cli11); not installed."; \
		if test -e ${DESTDIR}${PREFIX}/bin/lyona-upgrade-all || test -L ${DESTDIR}${PREFIX}/bin/lyona-upgrade-all; then \
			rm -f ${DESTDIR}${PREFIX}/bin/lyona-upgrade-all ${DESTDIR}${MANPREFIX}/man1/lyona-upgrade-all.1 \
				$(addprefix ${DESTDIR},${UPGRADE_ALL_COMPLETIONS}) || exit 1; \
			echo "==> Removed the previous release's lyona-upgrade-all, which this release could not rebuild."; \
			echo "    Install tomlplusplus and cli11 (sudo pacman -S --needed tomlplusplus cli11); the next update builds it."; \
		else \
			rm -f ${DESTDIR}${MANPREFIX}/man1/lyona-upgrade-all.1 $(addprefix ${DESTDIR},${UPGRADE_ALL_COMPLETIONS}); \
		fi; \
	fi
	sed "s|@PREFIX@|${PREFIX}|g" dwm.desktop | \
		install -Dm644 /dev/stdin ${DESTDIR}${XSESSIONSDIR}/dwm.desktop
	@# The AppImage handler (#260): hidden from the launcher, used by MIME type.
	sed "s|@PREFIX@|${PREFIX}|g" lyona-appimage.desktop | \
		install -Dm644 /dev/stdin ${DESTDIR}${DATADIR}/applications/lyona-appimage.desktop
	@echo "==> Installing scripts to PATH..."
	for f in ${INSTALL_COMMANDS}; do \
		install -Dm755 "$$f" ${DESTDIR}${PREFIX}/bin/$$(basename "$$f"); \
	done
	@echo "==> Installing shared shell code..."
	for f in ${INSTALL_LIBS}; do \
		install -Dm644 "$$f" ${DESTDIR}${LIB_DIR}/$$(basename "$$f"); \
	done
	@echo "==> Installing the system-management package..."
	@# The directory is lyona's: replaced whole, so a module removed in a later
	@# release does not linger.
	rm -rf ${DESTDIR}${PYTHON_LIB_DIR}/${PYTHON_PACKAGE}
	for f in ${INSTALL_PYTHON}; do \
		install -Dm644 "$$f" ${DESTDIR}${PYTHON_LIB_DIR}/${PYTHON_PACKAGE}/$$(basename "$$f"); \
	done
	@echo "==> Installing the TOML reader..."
	install -Dm755 ${TOML_TOOL} ${DESTDIR}${LIB_DIR}/${TOML_TOOL}
	install -Dm755 ${XWATCH} ${DESTDIR}${LIB_DIR}/${XWATCH}
	install -Dm755 ${CLIPBOARD} ${DESTDIR}${LIB_DIR}/${CLIPBOARD}
	@echo "==> Installing session scripts..."
	for f in ${INSTALL_SESSION_SCRIPTS}; do \
		install -Dm755 "$$f" ${DESTDIR}${LIB_DIR}/$$(basename "$$f"); \
	done
	@echo "==> Installing shipped default config..."
	for f in ${INSTALL_DEFAULTS}; do \
		install -Dm644 "$$f" ${DESTDIR}${SHARE_DIR}/config/$$(basename "$$f"); \
	done
	@# lyona's lean Picom default, which dwm-settings-picom puts ahead of
	@# /etc/xdg (#244).
	install -Dm644 config/picom/picom.conf ${DESTDIR}${SHARE_DIR}/xdg/picom/picom.conf
	@# The tmux configuration dwm-terminal starts tmux with (DWM_TMUX=1, #552)
	@# when the user has none of their own: read from here, never copied.
	install -Dm644 config/tmux/tmux.conf ${DESTDIR}${SHARE_DIR}/xdg/tmux/tmux.conf
	@# Which greeter, splash and boot files are lyona's own (#627): a rollback
	@# puts back only those, never one changed since.
	install -Dm644 config/shipped-files ${DESTDIR}${SHARE_DIR}/shipped-files
	@# autorandr runs these around a layout change, so Picom is stopped for
	@# it (#386). Hooks of autorandr's own system-wide folder: harmless when
	@# autorandr is not installed.
	for phase in preswitch postswitch; do \
		for hook in ${AUTORANDR_HOOKS}; do \
			install -Dm755 config/autorandr/$$hook ${DESTDIR}${AUTORANDR_HOOK_DIR}/$$phase.d/$$hook; \
		done; \
	done
	for hook in ${AUTORANDR_BLOCK_HOOKS}; do \
		install -Dm755 config/autorandr/$$hook ${DESTDIR}${AUTORANDR_HOOK_DIR}/block.d/$$hook; \
	done
	@# From before S12-13, these were installed as commands.
	for name in ${INSTALL_LIB_NAMES} ${RETIRED_LIB_NAMES}; do \
		rm -f ${DESTDIR}${PREFIX}/bin/$$name; \
	done
	for name in ${RETIRED_LIB_NAMES}; do \
		rm -f ${DESTDIR}${LIB_DIR}/$$name; \
	done
	for name in ${RETIRED_COMMAND_NAMES}; do \
		rm -f ${DESTDIR}${PREFIX}/bin/$$name; \
	done
	@echo "==> Installing privileged helpers..."
	for f in ${PRIVILEGED_HELPERS}; do \
		sed -e "s|@PREFIX@|${PREFIX}|g" -e "s|@MANPREFIX@|${MANPREFIX}|g" \
			-e "s|@DATADIR@|${DATADIR}|g" -e "s|@XSESSIONSDIR@|${XSESSIONSDIR}|g" \
			"$$f" | \
			install -Dm755 /dev/stdin ${DESTDIR}${PRIVILEGED_HELPER_DIR}/$$(basename "$$f"); \
	done
	@echo "==> Installing polkit actions..."
	for f in ${POLKIT_ACTIONS}; do \
		sed "s|@PREFIX@|${PREFIX}|g" "$$f" | \
			install -Dm644 /dev/stdin ${DESTDIR}${POLKIT_ACTIONS_DIR}/$$(basename "$$f"); \
	done
	@echo "==> Installing PackageKit's architecture drop-in..."
	sed "s|@PREFIX@|${PREFIX}|g" ${PACKAGEKIT_DROPIN} | \
		install -Dm644 /dev/stdin ${DESTDIR}${PACKAGEKIT_DROPIN_DIR}/${PACKAGEKIT_DROPIN_NAME}
	@echo "==> Installing Avahi's host name watch..."
	for unit in ${AVAHI_HOSTNAME_UNITS}; do \
		install -Dm644 config/systemd/$$unit ${DESTDIR}/etc/systemd/system/$$unit; \
	done
	install -Dm644 ${AVAHI_DROPIN} ${DESTDIR}${AVAHI_DROPIN_DIR}/${AVAHI_DROPIN_NAME}
	@# Only a running systemd reloads; a chroot or a staged install has none.
	@# An Avahi already running started without the watch.
	if [ -z "${DESTDIR}" ] && [ -d /run/systemd/system ]; then \
		systemctl daemon-reload || true; \
		if systemctl -q is-active avahi-daemon.service; then \
			systemctl start lyona-avahi-hostname.path || true; \
		fi; \
	fi
	@# The drop-in runs when PackageKit next starts; a running PackageKit
	@# (#541) is asked to restart once it is idle.
	if [ -z "${DESTDIR}" ] && [ -x ${PREFIX}/bin/lyona-cachyos ]; then \
		${PREFIX}/bin/lyona-cachyos sync-packagekit || \
			echo "PackageKit's architectures were not updated; run 'sudo lyona-cachyos sync-packagekit'." >&2; \
	fi
	@# The fingerprint enrolment rule (#535) follows the uses already on, so a
	@# machine that turned them on before this release gets it too.
	if [ -z "${DESTDIR}" ] && [ -x ${PRIVILEGED_HELPER_DIR}/lyona-fingerprint-pam ]; then \
		${PRIVILEGED_HELPER_DIR}/lyona-fingerprint-pam sync-enroll-rule; \
	fi
	@echo "==> Installing the update build user..."
	install -Dm644 ${SYSUSERS_CONF} ${DESTDIR}${SYSUSERS_DIR}/lyona-update.conf
	@# A staged install leaves the account to systemd-sysusers at the next boot.
	if [ -z "${DESTDIR}" ]; then \
		if command -v systemd-sysusers >/dev/null 2>&1; then \
			systemd-sysusers ${SYSUSERS_DIR}/lyona-update.conf; \
		elif ! getent passwd ${BUILD_USER} >/dev/null 2>&1; then \
			useradd -r -d /nonexistent -s /usr/bin/nologin -c 'lyona update build' ${BUILD_USER}; \
		fi; \
	fi
	@# The greeter, boot splash and Raspberry Pi boot files, unless changed
	@# (#627). They are looks and boot settings: a failure is a warning.
	if [ -z "${DESTDIR}" ]; then \
		echo "==> Refreshing the login screen and boot files..."; \
		scripts/lyona-refresh-shipped . / || \
			echo "The login screen and boot files were not all refreshed; the old ones stay." >&2; \
	fi
	$(MAKE) stamp-system

# Updates before 2026.10.0-beta.6 installed the shared data under PREFIX/share,
# the old DATADIR default (#280 VM). XDG_DATA_DIRS lists /usr/local/share before
# /usr/share, so those copies would shadow the ones installed now: they go. Only
# what is lyona's, and only where lyona's own license directory shows that lyona
# installed there: its GTK themes (one per palette in config/themes.toml, as
# uninstall removes them) and AppImage entry, and the cursor and GRUB themes
# beside their license. A theme you installed yourself is kept, even one named
# Lyona-something. Each removal is named. As root, nothing is removed through a
# directory that is a symlink or not root's, and a palette id that is not a
# plain name is skipped (#324).
remove-legacy-shared-data:
	@legacy="${DESTDIR}${PREFIX}/share"; \
	if [ "${PREFIX}/share" = "${DATADIR}" ] || [ ! -d "$$legacy/licenses/lyona" ] || \
		[ -L "$$legacy/licenses/lyona" ]; then exit 0; fi; \
	safe_dir() { \
		[ ! -L "$$1" ] && { [ "$$(id -u)" != 0 ] || [ ! -e "$$1" ] || [ "$$(stat -c %u -- "$$1")" = 0 ]; }; \
	}; \
	remove() { \
		parent=$${1%/*}; \
		while :; do \
			safe_dir "$$parent" || { echo "  Not removing $$1: $$parent is a symlink or not root's" >&2; return 0; }; \
			[ "$$parent" != "$$legacy" ] || break; \
			parent=$${parent%/*}; \
		done; \
		parent=$${legacy%/*}; \
		while [ "$$(id -u)" = 0 ] && [ -n "$$parent" ]; do \
			[ "$$(stat -c %u -- "$$parent" 2>/dev/null || echo 1)" = 0 ] || \
				{ echo "  Not removing $$1: $$parent is not root's" >&2; return 0; }; \
			parent=$${parent%/*}; \
		done; \
		if [ -e "$$1" ] || [ -L "$$1" ]; then \
			echo "  Removing an earlier update's copy: $$1"; \
			rm -rf -- "$$1"; \
		fi; \
	}; \
	for id in ${GTK_THEME_IDS}; do \
		remove "$$legacy/themes/Lyona-$$id"; \
	done; \
	remove "$$legacy/applications/lyona-appimage.desktop"; \
	if [ -d "$$legacy/licenses/lyona/capitaine-cursors" ]; then \
		remove "$$legacy/icons/${CAPITAINE_DARK_THEME}"; \
		remove "$$legacy/icons/${CAPITAINE_LIGHT_THEME}"; \
	fi; \
	if [ -d "$$legacy/licenses/lyona/grub-themes" ]; then \
		remove "$$legacy/grub/themes/${GRUB_THEME_NAME}"; \
	fi; \
	remove "$$legacy/licenses/lyona"

# Written last, and only from this target, so an install that fails partway
# through never leaves a stamp claiming success.
stamp-system:
	@echo "==> Recording system install provenance..."
	install -d -m 0755 ${DESTDIR}/etc
	temp=$$(mktemp "${DESTDIR}/etc/.lyona-release.XXXXXX"); \
	{ \
		printf 'LYONA_VERSION=%s\n' "${VERSION}"; \
		printf 'LYONA_COMMIT=%s\n' "${LYONA_COMMIT}"; \
		printf 'LYONA_SOURCE=%s\n' "${LYONA_SOURCE}"; \
		printf 'LYONA_PREFIX=%s\n' "${PREFIX}"; \
		printf 'LYONA_MANPREFIX=%s\n' "${MANPREFIX}"; \
		printf 'LYONA_DATADIR=%s\n' "${DATADIR}"; \
		printf 'LYONA_XSESSIONSDIR=%s\n' "${XSESSIONSDIR}"; \
		printf 'LYONA_INSTALL_DATE=%s\n' "$$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
	} >"$$temp"; \
	chmod 0644 "$$temp"; \
	mv -f "$$temp" "${DESTDIR}/etc/lyona-release"

install-gtk-themes:
	@echo "==> Generating GTK themes from the palettes..."
	@# These three targets write for every account, whatever the umask: cp and
	@# mkdir follow it, where install sets the mode itself.
	umask 022 && mkdir -p "${DESTDIR}${DATADIR}/themes"
	scripts/lyona-gtk-theme generate-all config/themes.toml \
		"${DESTDIR}${DATADIR}/themes"

install-cursors:
	@echo "==> Installing Capitaine cursor themes..."
	rm -rf \
		"${DESTDIR}${DATADIR}/icons/${CAPITAINE_DARK_THEME}" \
		"${DESTDIR}${DATADIR}/icons/${CAPITAINE_LIGHT_THEME}"
	umask 022 && mkdir -p "${DESTDIR}${DATADIR}/icons"
	@# --no-preserve=ownership: run as root, cp -a would keep the building user's
	@# ownership, leaving system cursor themes that user could rewrite. Nor the
	@# mode of a checkout made under a strict umask.
	umask 022 && cp -a --no-preserve=ownership,mode "assets/cursors/${CAPITAINE_DARK_THEME}" \
		"${DESTDIR}${DATADIR}/icons/"
	umask 022 && cp -a --no-preserve=ownership,mode "assets/cursors/${CAPITAINE_LIGHT_THEME}" \
		"${DESTDIR}${DATADIR}/icons/"
	install -Dm644 assets/cursors/COPYING \
		"${DESTDIR}${CAPITAINE_LICENSE_DIR}/COPYING"

# Copying the theme into place changes nothing about booting; selecting it is
# a separate, reversible step in scripts/lyona-grub-theme.
install-grub-theme:
	@echo "==> Installing the ${GRUB_THEME_NAME} GRUB theme..."
	rm -rf "${DESTDIR}${DATADIR}/grub/themes/${GRUB_THEME_NAME}"
	umask 022 && mkdir -p "${DESTDIR}${DATADIR}/grub/themes"
	@# --no-preserve=ownership because GRUB parses theme.txt as root at boot,
	@# so it must not stay owned by the user who ran the build.
	umask 022 && cp -a --no-preserve=ownership,mode "assets/grub/${GRUB_THEME_NAME}" \
		"${DESTDIR}${DATADIR}/grub/themes/"
	install -Dm644 assets/grub/LICENSE \
		"${DESTDIR}${GRUB_THEME_LICENSE_DIR}/LICENSE"

install-user:
	@test -n "${USER_HOME}" || { echo "USER_HOME could not be determined." >&2; exit 1; }
	@test "$$(id -u)" -ne 0 || { echo "Refusing to install user files as root. Run install-user as the target user." >&2; exit 1; }
	@echo "==> Installing user files for ${OWNER}..."
	if [ ! -e "${USER_HOME}/.xinitrc" ]; then \
		install -Dm644 scripts/.xinitrc "${USER_HOME}/.xinitrc"; \
	else \
		echo "  Preserving existing ${USER_HOME}/.xinitrc"; \
	fi
	@echo "==> Removing the old per-user copy of the scripts and defaults..."
	@# The system copy in ${LIB_DIR} and ${SHARE_DIR} is the only runtime source
	@# (S12-13). Both trees were replaced wholesale on every earlier install, so
	@# nothing of the user's is in them; the rest of ${DATA_DIR} is untouched.
	@# Preserve both trees whenever the checkout and data directory overlap.
	cleanup_data=1; \
	if [ -e "${DATA_DIR}" ]; then \
		checkout_path=$$(realpath .) && data_path=$$(realpath "${DATA_DIR}") || exit 1; \
		case "$${checkout_path%/}/" in "$${data_path%/}/"*) cleanup_data=0 ;; esac; \
		case "$${data_path%/}/" in "$${checkout_path%/}/"*) cleanup_data=0 ;; esac; \
	fi; \
	if [ "$$cleanup_data" -eq 1 ]; then \
		rm -rf "${DATA_DIR}/config" "${DATA_DIR}/scripts"; \
	fi
	@echo "==> Seeding application config without overwriting user files..."
	mkdir -p ${CFG_DIR}
	@# quickshell is installed wholesale below; polkit holds the system polkit
	@# actions (POLKIT_ACTIONS, @PREFIX@ unexpanded), which are never user config;
	@# picom is lyona's default, installed to SHARE_DIR/xdg and used from there:
	@# a user copy would shadow every later update of it (#244). tmux likewise:
	@# dwm-terminal reads the shared copy unless the user has their own (#552).
	@# Of systemd only user/ is the account's: the files beside it are system
	@# units, which install-system installs and a rollback takes out again.
	for dir in config/*/; do \
		b=$$(basename "$$dir"); \
		if [ "$$b" = quickshell ] || [ "$$b" = polkit ] || [ "$$b" = picom ] || [ "$$b" = tmux ]; then \
			continue; \
		fi; \
		dst=${CFG_DIR}/$$b; \
		if [ "$$b" = systemd ] && [ ! -L "$$dst" ]; then \
			dir=config/systemd/user; \
			dst=$$dst/user; \
		fi; \
		if [ -L "$$dst" ]; then \
			echo "  Preserving symlink $$dst"; \
			continue; \
		fi; \
		mkdir -p "$$dst"; \
		cp -aL -n --no-preserve=ownership "$$dir"/. "$$dst"/; \
	done
	@echo "==> Seeding dwm-scoped XDG autostart overrides..."
	HOME="${USER_HOME}" XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" \
		XDG_CONFIG_DIRS="${XDG_CONFIG_DIRS}" \
		scripts/seed-autostart-overrides.sh
	@echo "==> Replacing managed Quickshell config..."
	test -n "${CFG_DIR}"
	@# Swapped in whole, never emptied and copied into under the running shell,
	@# and an older shell that would hot-reload it stopped first (#461).
	HOME="${USER_HOME}" XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" XDG_DATA_HOME="${XDG_DATA_HOME}" \
		XDG_STATE_HOME="${XDG_STATE_HOME}" \
		scripts/replace-quickshell-config.sh config/quickshell "${CFG_DIR}/quickshell"
	@echo "==> Seeding user config (skipping existing files)..."
	mkdir -p ${CFG_DIR}/lyona
	test -f ${CFG_DIR}/lyona/hotkeys.toml || install -Dm644 config/hotkeys.toml ${CFG_DIR}/lyona/hotkeys.toml
	test -f ${CFG_DIR}/lyona/themes.toml  || install -Dm644 config/themes.toml  ${CFG_DIR}/lyona/themes.toml
	test -f ${CFG_DIR}/lyona/window-rules.toml || install -Dm644 config/window-rules.toml ${CFG_DIR}/lyona/window-rules.toml
	test -f ${CFG_DIR}/lyona/layout.toml || install -Dm644 config/layout.toml ${CFG_DIR}/lyona/layout.toml
	@# lyona-update builds releases with ~/.config/lyona/config.h (decision D-18),
	@# or makes their config.h from the configure-build.sh answers in build.conf.
	@# A checkout config.h that holds only answers is kept as those answers, as a
	@# copy would go stale as config.def.h changes (#464); one edited otherwise is
	@# copied, never over an existing one.
	scripts/keep-build-answers.sh "${CFG_DIR}/lyona"
	@echo "==> Reconciling the account with this release (#273)..."
	@# The profile install.sh recorded, the defaults, the AppImage handler and
	@# the hotkeys migration: what lyona-update and install.sh both apply. Like
	@# install.sh, a failure here is a warning: the rest of the update goes on.
	HOME="${USER_HOME}" XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" XDG_DATA_HOME="${XDG_DATA_HOME}" \
		XDG_STATE_HOME="${XDG_STATE_HOME}" scripts/lyona-reconcile-user || \
		echo "  Warning: the account's defaults were not all reconciled; run scripts/lyona-reconcile-user to try again." >&2
	@echo "==> Migrating legacy graphical-session startup..."
	HOME="${USER_HOME}" XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" scripts/migrate-graphical-session.sh
	@echo "==> Installing Meslo font aliases..."
	mkdir -p ${CFG_DIR}/fontconfig/conf.d
	if [ ! -f ${CFG_DIR}/fontconfig/conf.d/50-meslolgs-nerd-font-aliases.conf ]; then \
		{ \
			printf '%s\n' '<?xml version="1.0"?>'; \
			printf '%s\n' '<!DOCTYPE fontconfig SYSTEM "fonts.dtd">'; \
			printf '%s\n' '<fontconfig>'; \
			printf '%s\n' '  <alias>'; \
			printf '%s\n' '    <family>MesloLGS NF</family>'; \
			printf '%s\n' '    <prefer>'; \
			printf '%s\n' '      <family>MesloLGS Nerd Font</family>'; \
			printf '%s\n' '      <family>MesloLGS Nerd Font Mono</family>'; \
			printf '%s\n' '    </prefer>'; \
			printf '%s\n' '  </alias>'; \
			printf '%s\n' '  <alias>'; \
			printf '%s\n' '    <family>MesloLGS Nerd Font</family>'; \
			printf '%s\n' '    <prefer>'; \
			printf '%s\n' '      <family>MesloLGS NF</family>'; \
			printf '%s\n' '      <family>MesloLGS Nerd Font Mono</family>'; \
			printf '%s\n' '    </prefer>'; \
			printf '%s\n' '  </alias>'; \
			printf '%s\n' '  <alias>'; \
			printf '%s\n' '    <family>MesloLGS Nerd Font Mono</family>'; \
			printf '%s\n' '    <prefer>'; \
			printf '%s\n' '      <family>MesloLGS NF</family>'; \
			printf '%s\n' '      <family>MesloLGS Nerd Font</family>'; \
			printf '%s\n' '    </prefer>'; \
			printf '%s\n' '  </alias>'; \
			printf '%s\n' '</fontconfig>'; \
		} > ${CFG_DIR}/fontconfig/conf.d/50-meslolgs-nerd-font-aliases.conf; \
	else \
		echo "  Preserving existing Meslo font alias file."; \
	fi
	# Not forced (#250): nothing above writes a font, and an alias is read when
	# a font is looked up, not cached. A plain run still rescans any font
	# directory that changed, and costs milliseconds rather than seconds.
	fc-cache >/dev/null 2>&1 || true
	@echo "==> Fixing executable permissions..."
	for dir in config/*/; do \
		b=$$(basename $$dir); \
		if [ ! -L "${CFG_DIR}/$$b" ]; then \
			find "${CFG_DIR}/$$b" \( -name '*.sh' -o -name '*.py' \) -print0 2>/dev/null | xargs -0 -r chmod +x; \
		fi; \
	done
	@echo "==> Applying initial theme convergence..."
	HOME="${USER_HOME}" XDG_CONFIG_HOME="${XDG_CONFIG_HOME}" scripts/theme-apply.sh || \
		echo "  Warning: initial theme convergence failed; run scripts/theme-apply.sh after logging in." >&2
	$(MAKE) stamp-user
	@echo ""
	@echo "  dwm installed successfully."
	@echo "  Log out and select 'dwm', or start with: startx"
	@echo ""

# Written last, and only from this target, so an install that fails partway
# through never leaves a stamp claiming success.
stamp-user:
	@echo "==> Recording user install provenance..."
	mkdir -p "${XDG_STATE_HOME}/lyona"
	temp=$$(mktemp "${XDG_STATE_HOME}/lyona/.install.state.XXXXXX"); \
	{ \
		printf 'LYONA_VERSION=%s\n' "${VERSION}"; \
		printf 'LYONA_COMMIT=%s\n' "${LYONA_COMMIT}"; \
		printf 'LYONA_SOURCE=%s\n' "${LYONA_SOURCE}"; \
		printf 'LYONA_DATA_DIR=%s\n' "${DATA_DIR}"; \
		printf 'LYONA_CONFIG_DIR=%s\n' "${CFG_DIR}"; \
		printf 'LYONA_SOURCE_TREE=%s\n' "$$(realpath .)"; \
		printf 'LYONA_INSTALL_DATE=%s\n' "$$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
	} >"$$temp"; \
	chmod 0600 "$$temp"; \
	mv -f "$$temp" "${XDG_STATE_HOME}/lyona/install.state"

uninstall:
	@# PackageKit's own architecture again (#541), while the command is there.
	if [ -z "${DESTDIR}" ] && [ -x ${PREFIX}/bin/lyona-cachyos ] && [ "$$(id -u)" -eq 0 ]; then \
		${PREFIX}/bin/lyona-cachyos sync-packagekit --remove || true; \
	fi
	rm -f ${DESTDIR}${PREFIX}/bin/dwm \
		${DESTDIR}${PREFIX}/bin/${THUMB} \
		${DESTDIR}${MANPREFIX}/man1/dwm.1 \
		${DESTDIR}${XSESSIONSDIR}/dwm.desktop \
		${DESTDIR}/etc/lyona-release
	if [ -z "${DESTDIR}" ] && [ -d /run/systemd/system ]; then \
		systemctl stop lyona-avahi-hostname.path 2>/dev/null || true; \
	fi
	for path in ${SYSTEM_FILES}; do rm -rf "${DESTDIR}$$path" || exit 1; done
	rm -rf \
		"${DESTDIR}${DATADIR}/icons/${CAPITAINE_DARK_THEME}" \
		"${DESTDIR}${DATADIR}/icons/${CAPITAINE_LIGHT_THEME}" \
		"${DESTDIR}${CAPITAINE_LICENSE_DIR}" \
		"${DESTDIR}${GRUB_THEME_LICENSE_DIR}"
	@# One directory per palette (GTK_THEME_IDS, read once from the palettes).
	@# The lyona-build account stays: an account is not a file of this project's.
	for id in ${GTK_THEME_IDS}; do \
		rm -rf "${DESTDIR}${DATADIR}/themes/Lyona-$$id"; \
	done
	for name in ${INSTALL_COMMAND_NAMES} ${INSTALL_LIB_NAMES} ${RETIRED_COMMAND_NAMES}; do \
		rm -f ${DESTDIR}${PREFIX}/bin/$$name; \
	done
	for name in ${INSTALL_LIB_NAMES} ${INSTALL_SESSION_SCRIPT_NAMES} ${RETIRED_LIB_NAMES} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD}; do \
		rm -f ${DESTDIR}${LIB_DIR}/$$name; \
	done
	rm -rf ${DESTDIR}${PYTHON_LIB_DIR}/${PYTHON_PACKAGE}
	-rmdir ${DESTDIR}${PYTHON_LIB_DIR} 2>/dev/null
	-rmdir ${DESTDIR}${LIB_DIR} 2>/dev/null
	for name in ${INSTALL_DEFAULT_NAMES}; do \
		rm -f ${DESTDIR}${SHARE_DIR}/config/$$name; \
	done
	rm -f ${DESTDIR}${SHARE_DIR}/xdg/picom/picom.conf
	rm -f ${DESTDIR}${SHARE_DIR}/xdg/tmux/tmux.conf
	rm -f ${DESTDIR}${SHARE_DIR}/shipped-files
	-rmdir $(foreach phase,preswitch postswitch block,${DESTDIR}${AUTORANDR_HOOK_DIR}/${phase}.d) 2>/dev/null
	-rmdir ${DESTDIR}${AUTORANDR_HOOK_DIR} 2>/dev/null
	-rmdir ${DESTDIR}${SHARE_DIR}/config ${DESTDIR}${SHARE_DIR}/xdg/picom ${DESTDIR}${SHARE_DIR}/xdg/tmux \
		${DESTDIR}${SHARE_DIR}/xdg ${DESTDIR}${SHARE_DIR} 2>/dev/null
	for name in $(notdir ${PRIVILEGED_HELPERS}); do \
		rm -f ${DESTDIR}${PRIVILEGED_HELPER_DIR}/$$name; \
	done
	for name in $(notdir ${POLKIT_ACTIONS}); do \
		rm -f ${DESTDIR}${POLKIT_ACTIONS_DIR}/$$name; \
	done
	-rmdir ${DESTDIR}${PACKAGEKIT_DROPIN_DIR} ${DESTDIR}${AVAHI_DROPIN_DIR} 2>/dev/null
	if [ -z "${DESTDIR}" ] && [ -d /run/systemd/system ]; then \
		systemctl daemon-reload || true; \
	fi

# The release asset is a source archive (Sync Sprint 12 S12-19): the files git
# knows about -- tracked, plus untracked ones not ignored, which a release never
# has because lyona-release requires a clean tree -- under lyona-VERSION/.
# The prefix goes on member names only (tar's S flag): a symlink's target, such
# as the cursor themes' relative links, stays as git has it. Every mode is
# normalised to 0644 or 0755, keeping only the executable bit git records. tar
# and gzip write to temporary files, so a failure never leaves a partial
# archive. lyona-update and lyona-update-root build and install from it as a
# checkout does. It never holds a built binary, config.h or objects. One file is
# not git's: .lyona-commit, the commit the archive was made from, so an install
# from the archive records it in /etc/lyona-release (LYONA_COMMIT above, #457).
# Byte-for-byte reproducible from the same tree and SOURCE_DATE_EPOCH.
release:
	@set -eu; \
	git rev-parse --is-inside-work-tree >/dev/null 2>&1 || \
		{ echo "make release must run in a git checkout: the archive is git's file list" >&2; exit 1; }; \
	list="$$(mktemp)"; \
	archive_tar="$$(mktemp)"; \
	stamp_dir="$$(mktemp -d)"; \
	trap 'rm -rf "$$list" "$$archive_tar" "$$stamp_dir" "${RELEASE_ARCHIVE}.partial"' EXIT; \
	git ls-files -z --cached --others --exclude-standard | LC_ALL=C sort -zu >"$$list"; \
	git rev-parse HEAD >"$$stamp_dir/.lyona-commit"; \
	chmod 0644 "$$stamp_dir/.lyona-commit"; \
	mkdir -p "$$(dirname -- "${RELEASE_ARCHIVE}")"; \
	if ! tar --null -T "$$list" \
		--transform 's,^,${RELEASE_NAME}/,S' \
		--sort=name \
		--mtime="@${SOURCE_DATE_EPOCH}" \
		--owner=0 --group=0 --numeric-owner \
		--mode='u=rwX,go=rX' \
		--format=gnu \
		-cf "$$archive_tar" -C "$$stamp_dir" .lyona-commit || \
		! gzip -n -c "$$archive_tar" >"${RELEASE_ARCHIVE}.partial"; then \
		echo "make release: could not create ${RELEASE_ARCHIVE}" >&2; \
		exit 1; \
	fi; \
	mv -f -- "${RELEASE_ARCHIVE}.partial" "${RELEASE_ARCHIVE}"; \
	echo "==> Created ${RELEASE_ARCHIVE}"

# Every shell script under scripts/, found by its shebang rather than kept by
# hand (Sync Sprint 12 S12-15): a hand-kept list had missed 13, including the
# privileged dwm-settings-display-root. The sourced libraries (*.sh) start with
# a "# shellcheck shell=" line, not a shebang, so they are added by name.
HASH := \#
SHELL_SCRIPTS = $(sort $(wildcard scripts/*.sh) $(shell for f in scripts/*; do \
	[ -f "$$f" ] && head -n 1 -- "$$f" | grep -Eq '^$(HASH)!.*(/|env )(ba)?sh([[:space:]]|$$)' && \
	printf '%s\n' "$$f"; done))

# Arch Linux ARM has no shellcheck package (ARM1-02); the result does not depend
# on the machine, so off x86_64 a missing shellcheck is a skip, and the x86_64
# job runs it (ARM1-05). On x86_64 it stays required.
check-shell:
	@if ! command -v shellcheck >/dev/null 2>&1 && [ "$$(uname -m)" != x86_64 ]; then \
		echo "SKIP: shellcheck is not packaged for $$(uname -m); the x86_64 job runs it"; \
		exit 0; \
	fi; \
	echo shellcheck install.sh ${SHELL_SCRIPTS} rpi/*.sh tests/*.sh; \
	printf '%s\0' install.sh ${SHELL_SCRIPTS} rpi/*.sh tests/*.sh | \
		xargs -0 -n 6 -P "$$(nproc)" shellcheck -x

check-format:
	shfmt -d install.sh ${SHELL_SCRIPTS} rpi/*.sh tests/*.sh

check-session-guards:
	tests/test-autostart.sh
	tests/test-autostart-compositor.sh
	tests/test-autostart-tray-wait.sh
	tests/test-autostop.sh
	tests/test-session-closing-logins.sh

check-session-migration:
	tests/test-graphical-session-migration.sh

check-webapp-launch:
	tests/test-webapp-launch.sh

check-screenshot:
	tests/test-dwm-screenshot.sh

check-release-helper:
	tests/test-release-helper.sh

# The ISO and promotion workflows' own scripts, run against stub gh.
# The aarch64 release images' build script, against stub pacman, git and
# builders: tools installed before git runs, one image left in OUT.
check-ci-release-aarch64:
	@tests/test-ci-release-aarch64.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-release-workflows:
	@tests/test-release-workflows.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-changelog-record:
	tests/test-changelog-record.sh

check-update-root-contract:
	tests/test-update-root-contract.sh

# What an update checks, and the login screen and boot files it refreshes (#627).
.PHONY: check-installed-files check-refresh-shipped
check-installed-files: all
	tests/test-installed-files-covered.sh

check-refresh-shipped:
	tests/test-refresh-shipped.sh

check-xvfb-runtime: all
	status=0; tests/test-xvfb-runtime.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Settings > Appearance > Layout (#479): the helper, and dwm's gaps and
# per-monitor, per-tag master settings on Xvfb with two monitors.
.PHONY: check-layout-settings check-layout-settings-xvfb
check-layout-settings: ${TOML_TOOL}
	tests/test-layout-settings.sh

check-layout-settings-xvfb: all
	status=0; tests/test-layout-settings-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Which monitor owns each workspace, 1 to 4 monitors (#550).
.PHONY: check-workspace-split-xvfb
check-workspace-split-xvfb: all
	status=0; tests/test-workspace-split-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Clipboard history's filtering source (#469): its policy against native
# owners on private Xvfb servers.
.PHONY: check-clipboard-observer
check-clipboard-observer: ${CLIPBOARD}
	/usr/bin/python3 tests/test-clipboard-observer-xvfb.py

# Settings' queued wallpaper status read does not wait on the watch (#444).
.PHONY: check-quickshell-appearance-status-queue-xvfb
check-quickshell-appearance-status-queue-xvfb:
	@tests/test-quickshell-appearance-status-queue-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Settings > Fingerprint in the shell (#483): model and pane against a stub.
.PHONY: check-quickshell-fingerprint-settings-xvfb
check-quickshell-fingerprint-settings-xvfb:
	@tests/test-quickshell-fingerprint-settings-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Settings > Appearance > Layout's model (#530, #534) against a stub.
.PHONY: check-quickshell-layout-settings-model-xvfb
check-quickshell-layout-settings-model-xvfb:
	@tests/test-quickshell-layout-settings-model-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Clipboard history in the shell (#469): model and window against a stub.
.PHONY: check-quickshell-clipboard-history-xvfb
check-quickshell-clipboard-history-xvfb:
	@tests/test-quickshell-clipboard-history-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Clipboard history's settings and storage (#469).
.PHONY: check-clipboard-history
check-clipboard-history: ${CLIPBOARD}
	tests/test-clipboard-history.sh

# Floating-window title bars (#496), on Xvfb with two monitors.
.PHONY: check-titlebars-xvfb
check-titlebars-xvfb: all
	status=0; tests/test-titlebars-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The panel's view of dwm through the state bridge on Xvfb: occupied tags
# (#474) and the keyboard layout dwm publishes and switches (#470).
.PHONY: check-panel-state-xvfb
check-panel-state-xvfb: all
	status=0; tests/test-panel-state-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-07: the parent-bound watchdog does not poll, and the network
# and media watchers in the QML models neither drop changes nor respawn forever.
.PHONY: check-dwm-watchdog check-quickshell-watchers-xvfb check-quickshell-idle-watchers-xvfb
.PHONY: check-quickshell-state-bridge-xvfb check-quickshell-state-model-xvfb
.PHONY: check-dwm-reload-theme-xvfb check-quickshell-watcher-lifetime-xvfb
check-dwm-watchdog:
	status=0; /usr/bin/python3 tests/test-dwm-watchdog.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-watchers-xvfb:
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-quickshell-watchers-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The full shell's watchers, idle: within 0.5 points of zero CPU. 10 s here; the
# plan's 30 s with DWM_IDLE_WATCHERS_SECONDS=30.
check-quickshell-idle-watchers-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-quickshell-idle-watchers-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The state bridge with real dwm and windows: one rebuild per burst of events.
# -noreset (#393), as for check-dwm-activate-xvfb: the xprop that waits for dwm
# can leave before dwm connects. The screen is xvfb-run's default.
check-quickshell-state-bridge-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 640x480x24" \
		/usr/bin/python3 tests/test-quickshell-state-bridge-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-state-model-xvfb:
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-quickshell-state-model-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# A config reload runs theme-apply.sh only for themes.toml, start-up and SIGUSR1.
check-dwm-reload-theme-xvfb: all
	status=0; xvfb-run -a /usr/bin/python3 tests/test-dwm-reload-theme-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# No watcher outlives a Quickshell that is killed (the full shell, every Settings section).
check-quickshell-watcher-lifetime-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-quickshell-watcher-lifetime-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-06: nothing in the shell renders markup from other programs.
.PHONY: check-quickshell-plain-text check-quickshell-plain-text-xvfb
check-quickshell-plain-text:
	tests/test-quickshell-plain-text.sh

check-quickshell-plain-text-xvfb: all
	status=0; tests/test-quickshell-plain-text-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The panel's updates-available indicator on a real shell: a connection checks,
# a click opens Settings > System, and it stays idle (Sync Sprint 15 S15-02).
.PHONY: check-quickshell-update-indicator-xvfb
check-quickshell-update-indicator-xvfb: all
	status=0; tests/test-quickshell-update-indicator-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The clock's month calendar on a real shell: keys move it, Escape and a click
# outside close it (Sync Sprint 12 S12-20).
.PHONY: check-quickshell-calendar-xvfb
check-quickshell-calendar-xvfb: all
	status=0; tests/test-quickshell-calendar-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-05: unit tests for the TOML parser dwm uses for all three
# runtime files.
# Sync Sprint 12 S12-14: WatchedProcess, which the resident watchers share.
.PHONY: check-quickshell-watched-process-xvfb
check-quickshell-watched-process-xvfb:
	status=0; tests/test-quickshell-watched-process-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-14: every themes.toml reader sees what dwm sees.
.PHONY: check-theme-readers
check-theme-readers: ${TOML_TOOL}
	status=0; tests/test-theme-readers.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-14: lyona-toml, the scripts' reader on dwm's parser.
.PHONY: check-lyona-toml
check-lyona-toml: ${TOML_TOOL}
	status=0; tests/test-lyona-toml.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# lyona-upgrade-all (#551, D-37; UPGRADE_ALL above). `lyona-upgrade-all` needs
# its headers; `upgrade-all-if-headers`, in `all` and `all-root`, leaves it out
# with a warning without them. Both build the objects in parallel.
.PHONY: lyona-upgrade-all upgrade-all-if-headers check-lyona-upgrade-all
upgrade_all_headers = printf '\#include <toml++/toml.hpp>\n\#include <CLI/CLI.hpp>\n' | \
	${CXX} ${CPPFLAGS} ${UPGRADE_ALL_CXXFLAGS} -E -x c++ - >/dev/null 2>&1
upgrade_all_jobs = jobs="${UPGRADE_ALL_JOBS}"; \
	if [ -z "$$jobs" ]; then \
		jobs=$$(nproc 2>/dev/null || echo 1); \
		memory=$$(awk '/^MemAvailable:/ { print int($$2 / 716800) }' /proc/meminfo 2>/dev/null); \
		[ "$${memory:-1}" -ge 1 ] 2>/dev/null || memory=1; \
		[ "$$memory" -ge "$$jobs" ] || jobs=$$memory; \
	fi
upgrade_all_make = $(MAKE) --no-print-directory $(if $(findstring jobserver,${MAKEFLAGS}),,-j"$$jobs") ${UPGRADE_ALL}

lyona-upgrade-all:
	@${upgrade_all_headers} || { \
		echo "lyona-upgrade-all needs the tomlplusplus and cli11 headers to build:" >&2; \
		echo "  sudo pacman -S --needed tomlplusplus cli11" >&2; \
		exit 1; \
	}
	@${upgrade_all_jobs}; ${upgrade_all_make}

upgrade-all-if-headers:
	@if [ "${WITH_UPGRADE_ALL}" = no ]; then \
		:; \
	elif ${upgrade_all_headers}; then \
		${upgrade_all_jobs}; ${upgrade_all_make}; \
	else \
		echo "warning: lyona-upgrade-all is not built: it needs the tomlplusplus and cli11 headers" >&2; \
		echo "warning: install them with: sudo pacman -S --needed tomlplusplus cli11" >&2; \
	fi

${UPGRADE_ALL_DIR}/%.o: lyona-upgrade-all/src/%.cpp ${UPGRADE_ALL_HDR} config.mk Makefile
	@mkdir -p ${@D}
	${CXX} ${CPPFLAGS} -DLYONA_UPGRADE_ALL_VERSION=\"${VERSION}\" -I${UPGRADE_ALL_DIR} \
		${UPGRADE_ALL_CXXFLAGS} -c -o $@ $<

# The man page, as --gen-manpage prints it (#594): built into the program as a
# raw string literal, so it always matches the program that prints it.
${UPGRADE_ALL_DIR}/main.o: ${UPGRADE_ALL_DIR}/manpage.inc
${UPGRADE_ALL_DIR}/manpage.inc: ${UPGRADE_ALL_MAN} config.mk Makefile
	@mkdir -p ${@D}
	@! grep -q ')lyonaman' ${UPGRADE_ALL_MAN} || { echo "${UPGRADE_ALL_MAN} contains )lyonaman" >&2; exit 1; }
	{ printf 'R"lyonaman('; sed "s/VERSION/${VERSION}/g" ${UPGRADE_ALL_MAN}; printf ')lyonaman"\n'; } >$@.tmp
	mv -f $@.tmp $@

${UPGRADE_ALL}: ${UPGRADE_ALL_OBJ}
	${CXX} ${UPGRADE_ALL_CXXFLAGS} -o $@ ${UPGRADE_ALL_OBJ} ${LDFLAGS}

# `all` too: the packaging test runs install-system, which needs every program.
# `all` builds the tool when it can; the recipe then requires it, after `all`,
# so two builds of it never run at once under make -j.
check-lyona-upgrade-all: all
	@$(MAKE) --no-print-directory lyona-upgrade-all
	@$(call run_managed_test,tests/test-lyona-upgrade-all.sh)
	@$(call run_managed_test,tests/test-lyona-upgrade-all-toolchains.sh)
	@$(call run_managed_test,tests/test-lyona-upgrade-all-editors.sh)
	@$(call run_managed_test,tests/test-lyona-upgrade-all-packages.sh)
	@$(call run_managed_test,tests/test-lyona-upgrade-all-shells.sh)
	@$(call run_managed_test,tests/test-lyona-upgrade-all-rest.sh)

.PHONY: check-tomlparser
check-tomlparser:
	tests/test-tomlparser.sh

# #533: every move of dwm's fullscreen modes (fullscreen.h) against the old logic.
.PHONY: check-fullscreen-state
check-fullscreen-state:
	tests/test-fullscreen-state.sh

# Sync Sprint 12 S12-13: dwm runs its session scripts from the install, or from
# LYONA_DEV_SCRIPTS, and never from that override as root.
.PHONY: check-session-scripts-xvfb
check-session-scripts-xvfb: all
	status=0; tests/test-session-scripts-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Sync Sprint 12 S12-04: dwm starts with working keys whatever hotkeys.toml holds.
.PHONY: check-dwm-config-fallback
check-dwm-config-fallback: all
	status=0; tests/test-dwm-config-fallback.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

.PHONY: check-ci-parity
check-ci-parity:
	tests/test-ci-parity.sh
	tests/test-ci-gates.sh

check-build-config:
	tests/test-configure-build.sh

check-dev-sync-install: ${TOML_TOOL}
	tests/test-dev-sync-install.sh
	tests/test-install-cleanup.sh
	status=0; tests/test-install-verify-quickshell-restart.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-terminal:
	tests/test-dwm-terminal.sh
	tests/test-lyona-terminals.sh

check-gearlever-install:
	tests/test-install-gearlever.sh

# lyona-appimage (#260). Its fixture test skips (77) without squashfs-tools,
# except in CI, which installs it: there a skip is a failure.
check-lyona-appimage:
	tests/test-desktop-entry.sh
	tests/test-appimage-handler.sh
	@status=0; tests/test-lyona-appimage.sh || status=$$?; \
		if [ "$$status" -eq 77 ] && [ -z "$${CI:-}" ]; then exit 0; fi; \
		exit "$$status"

# The terminal workspace (#552): install.sh's plan names tmux, and the old
# Herdr options are refused.
check-terminal-workspace:
	tests/test-terminal-workspace.sh

check-mybash-install:
	tests/test-install-mybash.sh

# lyona-upgrade-all replaced Topgrade in the install (#569).
check-upgrade-all-install:
	tests/test-install-upgrade-all.sh

check-install-yay:
	tests/test-install-yay.sh

check-lock:
	tests/test-dwm-lock.sh

check-default-apps:
	tests/test-dwm-default-apps.sh
	tests/test-default-apps-mime-cache.sh
	tests/test-seed-default-apps.sh
	tests/test-reconcile-user.sh

check-xdg-autostart:
	tests/test-dwm-xdg-autostart.sh

check-display-profile:
	tests/test-dwm-display-profile.sh

check-display-profiles:
	/usr/bin/python3 tests/test-display-profiles.py

check-display-setup:
	tests/test-dwm-display-setup.sh

# #420: a udev watcher stopped during its start-up leaves no process behind.
check-simple-watch-orphans:
	tests/test-simple-watch-orphans.sh

check-autorandr-picom-hook:
	tests/test-autorandr-picom-hook.sh
	tests/test-autorandr-lid-sync-hook.sh

check-locker-recover:
	tests/test-locker-recover.sh

check-blank-watch:
	tests/test-blank-watch.sh

# The laptop lid and the built-in display (#549): lid-sync's rules and the
# watcher, against stand-ins for xrandr, logind and autorandr.
check-lid-display:
	tests/test-lid-display.sh
	tests/test-xauth-hostname.sh

# Fingerprint authentication (#483): the PAM tool against a fake root, and the
# Settings helper against stand-ins for fprintd.
check-fingerprint-pam:
	tests/test-fingerprint-pam.sh

check-settings-fingerprint:
	tests/test-settings-fingerprint.sh

check-diagnostics:
	tests/test-dwm-diagnostics.sh

check-status:
	tests/test-dwm-status.sh

check-session-launch:
	tests/test-dwm-session-launch.sh

check-gtk-theme: ${TOML_TOOL}
	tests/test-lyona-gtk-theme.sh

# The documentation site (#558): palette.css is written from themes.toml.
.PHONY: docs-palette check-docs
docs-palette:
	scripts/docs-palette

check-docs:
	/usr/bin/python3 tests/test-docs-site.py

check-app-palettes: ${TOML_TOOL}
	/usr/bin/python3 tests/test-app-palettes.py

check-qt-palette-xvfb: ${TOML_TOOL}
	@tests/test-qt-palette-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# dwm-window-thumb and the overview's previews (Sync Sprint 9 S9-01), wired in by
# Sync Sprint 12 S12-12: both start their own Xvfb and skip (77) without it.
.PHONY: check-window-thumb-xvfb check-overview-thumbnails-xvfb check-overview-close-xvfb
check-window-thumb-xvfb: all
	@/usr/bin/python3 tests/test-window-thumb-xvfb.py; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status
	@/usr/bin/python3 tests/test-window-thumb-staleness-xvfb.py; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-overview-thumbnails-xvfb: all
	@/usr/bin/python3 tests/test-overview-thumbnails-xvfb.py; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# The overview's close asks the window (WM_DELETE_WINDOW through dwm's
# _NET_CLOSE_WINDOW), so a window with unsaved work can refuse (S12-12).
# -noreset (#393), as for check-dwm-activate-xvfb: the xprop that waits for dwm
# can leave before dwm connects. The screen is xvfb-run's default.
check-overview-close-xvfb: all
	@status=0; xvfb-run -a -s "-noreset -screen 0 640x480x24" \
		/usr/bin/python3 tests/test-overview-close-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

.PHONY: check-theme-apply-gtk-fallback
check-theme-apply-gtk-fallback: ${TOML_TOOL}
	tests/test-theme-apply-gtk-fallback.sh

.PHONY: check-theme-apply-qt-palette
check-theme-apply-qt-palette: ${TOML_TOOL}
	tests/test-theme-apply-qt-palette.sh

check-plymouth-theme:
	tests/test-lyona-plymouth-theme.sh

check-grub-theme:
	tests/test-lyona-grub-theme.sh

check-shell-contracts:
	tests/test-shell-contracts.sh

check-test-lib:
	tests/test-lib.sh

# #368: no test reaches the desktop session it is started from.
check-session-isolation: ${TOML_TOOL}
	tests/test-session-isolation.sh

.PHONY: check-ci-schedule
check-ci-schedule:
	tests/test-ci-schedule.sh

check-dwm-roundtrips:
	tests/test-dwm-x-roundtrips.sh

.PHONY: check-dwm-floating-guards
check-dwm-floating-guards:
	tests/test-dwm-floating-guards.sh

check-monitor-tags:
	tests/test-monitor-tag-switching.sh

check-quickshell-launcher:
	tests/test-quickshell-launcher.sh

check-quickshell-network:
	tests/test-quickshell-network.sh

check-quickshell-connectivity:
	tests/test-quickshell-connectivity.sh

check-quickshell-controls:
	tests/test-quickshell-controls.sh

check-quickshell-audio:
	tests/test-quickshell-audio.sh

check-quickshell-lifecycle:
	tests/test-quickshell-lifecycle-locale.sh
	tests/test-quickshell-starting-instance.sh
	tests/test-quickshell-config-replace.sh

check-quickshell-controlcenter: ${TOML_TOOL}
	tests/test-quickshell-controlcenter.sh

check-quickshell-power-backend:
	tests/test-quickshell-power-backend.sh

check-quickshell-power-model:
	tests/test-quickshell-power-model.sh

check-quickshell-power: check-quickshell-power-backend check-quickshell-power-model

check-quickshell-session-actions:
	tests/test-quickshell-session-actions.sh

check-quickshell-defaults-model:
	tests/test-quickshell-defaults-model.sh

.PHONY: check-quickshell-queued-run-xvfb
check-quickshell-queued-run-xvfb:
	@tests/test-quickshell-queued-run-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# A failed weather refresh keeps the last good report, marked stale (#480).
.PHONY: check-quickshell-weather-retain-xvfb
check-quickshell-weather-retain-xvfb:
	@tests/test-quickshell-weather-retain-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# A long panel title scrolls once per change, then rests (#499).
# Joining a hidden Wi-Fi network from the panel (#471).
.PHONY: check-quickshell-hidden-wifi-xvfb
check-quickshell-hidden-wifi-xvfb:
	@tests/test-quickshell-hidden-wifi-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# The menus from the keyboard, and what is said when something fails (#629).
.PHONY: check-quickshell-interface-keys-xvfb
check-quickshell-interface-keys-xvfb: dwm
	@tests/test-quickshell-interface-keys-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# System Health's tab badges (#500).
.PHONY: check-quickshell-health-badges-xvfb
check-quickshell-health-badges-xvfb:
	@tests/test-quickshell-health-badges-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

.PHONY: check-quickshell-scrolling-title-xvfb
check-quickshell-scrolling-title-xvfb:
	@tests/test-quickshell-scrolling-title-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# The occupied marker, clock seconds and keyboard layout pill (#474, #472, #470).
.PHONY: check-quickshell-panel-widgets-xvfb
check-quickshell-panel-widgets-xvfb:
	@tests/test-quickshell-panel-widgets-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

.PHONY: check-settings-display-security
check-settings-display-security:
	@tests/test-settings-display-security.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Root-only and container-only, like the display helper test above: the System
# Health root helper's trust and request checks (Sync Sprint 12 S12-15).
.PHONY: check-system-health-root-security
check-system-health-root-security:
	@tests/test-system-health-root-security.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# Root-only and container-only, like the display helper test above: it runs
# lyona-update-root as root and writes system paths (Sync Sprint 12 S12-01).
.PHONY: check-update-root-backups
check-update-root-backups:
	@tests/test-lyona-update-root-backups.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-quickshell-update-model:
	tests/test-quickshell-update-model.sh

check-quickshell-appearance-model:
	tests/test-quickshell-appearance-model.sh

check-quickshell-design-system:
	tests/test-quickshell-design-system.sh

check-quickshell-large-surfaces:
	tests/test-quickshell-large-surfaces.sh

check-quickshell-large-surfaces-xvfb: all
	status=0; tests/test-quickshell-large-surfaces-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-system-management:
	tests/test-quickshell-system-management.sh

check-quickshell-system-management-xvfb: all
	status=0; tests/test-quickshell-system-management-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-system-discovery-cycle:
	status=0; tests/test-quickshell-system-discovery-cycle.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-update-ui-xvfb: all
	status=0; tests/test-quickshell-update-ui-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-health-navigation-xvfb: all
	status=0; tests/test-quickshell-health-navigation-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-information-ui-xvfb: all
	status=0; tests/test-quickshell-information-ui-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-theme-contrast: all
	status=0; tests/test-quickshell-theme-contrast-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-overview-load-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-overview-load-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# _NET_ACTIVE_WINDOW from a pager and _DWM_MONITOR_WINDOWS, with the real dwm,
# on one screen and on two Xinerama screens (#280 VM). -noreset: the test's
# first xprop can connect and leave before dwm connects, and a server reset
# then (the last client left) drops dwm's connection: "cannot open display".
# A session never resets there: xinit and LightDM hold a connection.
check-dwm-activate-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 1024x768x24" \
		/usr/bin/python3 tests/test-dwm-activate-xvfb.py || status=$$?; \
		if [ "$$status" -ne 0 ] && [ "$$status" -ne 77 ]; then exit "$$status"; fi; \
	status=0; DWM_TEST_MONITORS=2 dbus-run-session -- xvfb-run -a \
		-s "-noreset +xinerama -screen 0 1024x768x24 -screen 1 800x600x24" \
		/usr/bin/python3 tests/test-dwm-activate-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# Settings and System health step behind the window chosen after them (#643),
# real dwm. -noreset as for check-dwm-activate-xvfb.
check-dwm-covers-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 1280x800x24" \
		/usr/bin/python3 tests/test-dwm-covers-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# dwm keeps its key grabs while it grabs its keys again on a keymap change
# (#411), real dwm. -noreset as for check-dwm-activate-xvfb.
check-dwm-regrab-xvfb: all
	status=0; xvfb-run -a -s "-noreset -screen 0 1024x768x24" \
		/usr/bin/python3 tests/test-dwm-regrab-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# dwm keeps running where it used to crash or stop (#625), real dwm, with
# AddressSanitizer when it can be built. The test starts its own X servers.
check-dwm-crashes-xvfb: all
	status=0; /usr/bin/python3 tests/test-dwm-crashes-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# A monitor keeps one bar while other docks come and go (#280 VM), real dwm.
check-dwm-xwatch-xvfb: all
	status=0; xvfb-run -a /usr/bin/python3 tests/test-dwm-xwatch-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# -noreset (#393), as for check-dwm-activate-xvfb: the xprop that waits for dwm
# can leave before dwm connects.
check-dwm-bar-docks-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 1024x768x24" \
		/usr/bin/python3 tests/test-dwm-bar-docks-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-dwm-portrait-login-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-screen 0 1920x1920x24 -noreset" \
		/usr/bin/python3 tests/test-dwm-portrait-login-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-launcher-hold-keys-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 1024x768x24" \
		/usr/bin/python3 tests/test-launcher-hold-keys-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-overview-keyboard-xvfb: all
	status=0; dbus-run-session -- xvfb-run -a /usr/bin/python3 tests/test-overview-keyboard-xvfb.py || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# The panel from the keyboard (#534): real dwm, shell, hotkeys and key events.
check-panel-keyboard-xvfb: all
	status=0; tests/test-panel-keyboard-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-overview-xvfb: all
	status=0; tests/test-quickshell-overview-xvfb.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# -noreset (#393): the popup test's first client (xdotool getdisplaygeometry)
# leaves just before dwm connects. The screen is xvfb-run's default.
check-quickshell-panel-menus: all
	tests/test-quickshell-panel-menus.sh
	dbus-run-session -- xvfb-run -a -s "-noreset -screen 0 640x480x24" \
		/usr/bin/python3 tests/test-panel-popup.py

check-quickshell-overview: all
	tests/test-quickshell-overview.sh

check-quickshell-panel-settings:
	tests/test-quickshell-panel-settings.sh

check-accessibility:
	tests/test-dwm-accessibility-settings.sh
	tests/test-quickshell-accessibility.sh

check-quickshell-command-menu:
	tests/test-quickshell-command-menu.sh

check-quickshell-notifications:
	tests/test-quickshell-closed-popups.sh
	tests/test-quickshell-notifications.sh

check-quickshell-tray:
	tests/test-quickshell-tray.sh

check-quickshell-xdg:
	tests/test-quickshell-xdg.sh

check-cursor-reload:
	xvfb-run -a /usr/bin/python3 tests/test-cursor-reload.py

check-xkbset:
	xvfb-run -a /usr/bin/python3 tests/test-dwm-xkbset.py

check-picom:
	$(call run_managed_test,/usr/bin/python3 tests/test-picom.py)

check-picom-xvfb:
	$(call run_managed_test,/usr/bin/python3 tests/test-picom-xvfb.py)

.PHONY: check-quickshell-picom-model-xvfb
check-quickshell-picom-model-xvfb:
	@tests/test-quickshell-picom-model-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-quickshell-health-xvfb: ${TOML_TOOL}
	tests/test-quickshell-health-xvfb.sh

check-quickshell-settings-loading:
	status=0; tests/test-quickshell-settings-loading.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-quickshell-settings-responsiveness-xvfb:
	@tests/test-quickshell-settings-responsiveness-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

.PHONY: check-quickshell-wallpaper-reconcile-xvfb
check-quickshell-wallpaper-reconcile-xvfb:
	@tests/test-quickshell-wallpaper-reconcile-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-quickshell-update-progress-xvfb:
	@tests/test-quickshell-update-progress-xvfb.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-quickshell-qml:
	scripts/quickshell-qmllint --root config/quickshell

# Every QML unit test, tests/qml/tst_*.qml, under qmltestrunner (#550).
.PHONY: check-qml-unit
check-qml-unit:
	tests/test-qml-unit.sh

check-system-health:
	tests/test-system-health.sh

check-system-management:
	/usr/bin/python3 tests/test-system-management.py --jobs 4

check-settings: ${TOML_TOOL}
	tests/test-settings.sh
	tests/test-settings-input.sh

check-appearance: ${TOML_TOOL}
	tests/test-dwm-settings-appearance.sh
	tests/test-dwm-settings-appearance-inventory.sh
	tests/test-dwm-settings-font.sh
	tests/test-dwm-settings-wallpaper.sh
	tests/test-dwm-settings-theme.sh
	tests/test-dwm-settings-toolkit.sh
	tests/test-theme-apply-install-lock.sh

# Not in `check`, which runs each of these through its own target (#631).
check-phase5-optional-components: ${TOML_TOOL}
	tests/test-dwm-settings-appearance.sh
	tests/test-dwm-settings-appearance-inventory.sh
	tests/test-dwm-settings-toolkit.sh
	tests/test-dwm-settings-wallpaper.sh
	tests/test-quickshell-appearance-model.sh
	tests/test-quickshell-controlcenter.sh

check-quickshell-settings-xvfb: all
	tests/test-quickshell-settings-xvfb.sh

check-desktop-smoke-xvfb: all
	tests/test-desktop-smoke-xvfb.sh

check-lightdm-config: ${TOML_TOOL}
	tests/test-lightdm-config.sh

check-archiso:
	tests/test-arch-iso-builder.sh
	tests/test-arch-iso-dtb.sh

# The Raspberry Pi image builder, statically (ARM3-01), and its first boot,
# stubbed (ARM3-02).
check-rpi-image:
	tests/test-rpi-image-builder.sh
	tests/test-rpi-firstboot.sh

# Snapdragon X groundwork: device-tree lookup and firmware profile (ARM Sprint 6).
check-snapdragon:
	tests/test-snapdragon.sh

check-arch-platform:
	@$(call run_managed_test,tests/test-arch-platform.sh)

check-arch-packages:
	tests/test-arch-packages.sh

# AUR use is limited to the reviewed places docs/AUR-PACKAGES.md lists (D-27).
# check-no-aur is the target's old name, kept for existing scripts.
check-aur-policy:
	tests/test-aur-policy.sh
	tests/test-dwm-aur.sh

check-no-aur: check-aur-policy

# The live medium's driver for older NVIDIA cards, against a stub chroot (Sync
# Sprint 14).
check-legacy-nvidia:
	tests/test-legacy-nvidia.sh

check-cachyos:
	tests/test-arch-cachyos.sh

check-quickshell-state:
	tests/test-quickshell-state.sh
	tests/test-dwm-properties.sh

check-quickshell-state-close:
	tests/test-quickshell-state-close.sh

check-install: check-install-manifest

check-install-manifest: all
	@set -eu; \
	stage="$$(mktemp -d)"; \
	before="$$(mktemp)"; \
	after="$$(mktemp)"; \
	actual="$$(mktemp)"; \
	expected="$$(mktemp)"; \
	trap 'rm -rf "$$stage" "$$before" "$$after" "$$actual" "$$expected"' EXIT; \
	install -Dm644 /dev/null "$$stage/pre-existing"; \
	find "$$stage" \( -type f -o -type l \) -printf '%P\n' | sort > "$$before"; \
	$(MAKE) install-system \
		DESTDIR="$$stage" PREFIX=/usr XSESSIONSDIR=/usr/share/xsessions; \
	{ \
		printf '%s\n' \
			pre-existing \
			usr/bin/dwm \
			usr/bin/${THUMB} \
			usr/share/man/man1/dwm.1 \
			usr/share/xsessions/dwm.desktop \
			usr/share/applications/lyona-appimage.desktop \
			etc/lyona-release; \
		for name in ${INSTALL_COMMAND_NAMES}; do \
			printf 'usr/bin/%s\n' "$$name"; \
		done | { \
			if test -e ${UPGRADE_ALL}; then cat; else grep -vx 'usr/bin/lyona-upgrade-all'; fi; \
		}; \
		! test -e ${UPGRADE_ALL} || printf '%s\n' usr/share/man/man1/lyona-upgrade-all.1 \
			usr/share/bash-completion/completions/lyona-upgrade-all \
			usr/share/zsh/site-functions/_lyona-upgrade-all \
			usr/share/fish/vendor_completions.d/lyona-upgrade-all.fish; \
		for name in ${INSTALL_LIB_NAMES} ${INSTALL_SESSION_SCRIPT_NAMES} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD}; do \
			printf 'usr/lib/lyona/%s\n' "$$name"; \
		done; \
		for name in $(notdir ${INSTALL_PYTHON}); do \
			printf 'usr/lib/lyona/python/${PYTHON_PACKAGE}/%s\n' "$$name"; \
		done; \
		for name in ${INSTALL_DEFAULT_NAMES}; do \
			printf 'usr/share/lyona/config/%s\n' "$$name"; \
		done; \
		printf '%s\n' usr/share/lyona/xdg/picom/picom.conf usr/share/lyona/xdg/tmux/tmux.conf usr/share/lyona/shipped-files; \
		for phase in preswitch postswitch; do \
			for hook in ${AUTORANDR_HOOKS}; do printf 'etc/xdg/autorandr/%s.d/%s\n' "$$phase" "$$hook"; done; \
		done; \
		for hook in ${AUTORANDR_BLOCK_HOOKS}; do printf 'etc/xdg/autorandr/block.d/%s\n' "$$hook"; done; \
		for name in $(notdir ${PRIVILEGED_HELPERS}); do \
			printf 'usr/libexec/lyona/%s\n' "$$name"; \
		done; \
		printf '%s\n' usr/lib/sysusers.d/lyona-update.conf; \
		find "assets/cursors/${CAPITAINE_DARK_THEME}" \
			\( -type f -o -type l \) \
			-printf 'usr/share/icons/${CAPITAINE_DARK_THEME}/%P\n'; \
		find "assets/cursors/${CAPITAINE_LIGHT_THEME}" \
			\( -type f -o -type l \) \
			-printf 'usr/share/icons/${CAPITAINE_LIGHT_THEME}/%P\n'; \
		for id in ${GTK_THEME_IDS}; do \
			for file in index.theme gtk-2.0/gtkrc gtk-3.0/gtk.css gtk-4.0/gtk.css qt/colors.conf; do \
				printf 'usr/share/themes/Lyona-%s/%s\n' "$$id" "$$file"; \
			done; \
		done; \
		find "assets/grub/${GRUB_THEME_NAME}" \
			\( -type f -o -type l \) \
			-printf 'usr/share/grub/themes/${GRUB_THEME_NAME}/%P\n'; \
		printf '%s\n' \
			usr/share/licenses/lyona/capitaine-cursors/COPYING \
			usr/share/licenses/lyona/grub-themes/LICENSE; \
		for name in $(notdir ${POLKIT_ACTIONS}); do \
			printf 'usr/share/polkit-1/actions/%s\n' "$$name"; \
		done; \
		printf '%s\n' etc/systemd/system/packagekit.service.d/${PACKAGEKIT_DROPIN_NAME} \
			etc/systemd/system/avahi-daemon.service.d/${AVAHI_DROPIN_NAME} \
			$(addprefix etc/systemd/system/,${AVAHI_HOSTNAME_UNITS}); \
	} | sort > "$$expected"; \
	find "$$stage" \( -type f -o -type l \) -printf '%P\n' | sort > "$$actual"; \
	cmp "$$expected" "$$actual"; \
	for name in dwm ${THUMB} ${INSTALL_COMMAND_NAMES}; do \
		test -x "$$stage/usr/bin/$$name" || \
			{ test "$$name" = lyona-upgrade-all && ! test -e ${UPGRADE_ALL}; }; \
	done; \
	for name in $(notdir ${PRIVILEGED_HELPERS}); do \
		test -x "$$stage/usr/libexec/lyona/$$name"; \
	done; \
	for name in ${INSTALL_SESSION_SCRIPT_NAMES} ${TOML_TOOL} ${XWATCH} ${CLIPBOARD}; do \
		test -x "$$stage/usr/lib/lyona/$$name"; \
	done; \
	status=0; PYTHONDONTWRITEBYTECODE=1 "$$stage/usr/bin/dwm-system-management" >/dev/null 2>&1 || status=$$?; \
	test "$$status" = 2; \
	grep -Fq 'org.freedesktop.policykit.exec.path">/usr/libexec/lyona/dwm-settings-display-root' \
		"$$stage/usr/share/polkit-1/actions/com.lyona.settings-display.policy"; \
	grep -Fq 'org.freedesktop.policykit.exec.path">/usr/libexec/lyona/dwm-system-health-root' \
		"$$stage/usr/share/polkit-1/actions/com.lyona.system-health.policy"; \
	grep -Fq 'org.freedesktop.policykit.exec.path">/usr/libexec/lyona/lyona-update-root' \
		"$$stage/usr/share/polkit-1/actions/com.lyona.update.policy"; \
	grep -Fqx 'Exec=/usr/bin/dwm' \
		"$$stage/usr/share/xsessions/dwm.desktop"; \
	grep -Fqx 'ExecStartPre=-/usr/bin/lyona-cachyos sync-packagekit' \
		"$$stage/etc/systemd/system/packagekit.service.d/${PACKAGEKIT_DROPIN_NAME}"; \
	test -f "$$stage/usr/share/icons/${CAPITAINE_DARK_THEME}/cursors/default"; \
	test -f "$$stage/usr/share/icons/${CAPITAINE_LIGHT_THEME}/cursors/default"; \
	test -f "$$stage/usr/share/grub/themes/${GRUB_THEME_NAME}/theme.txt"; \
	$(MAKE) uninstall \
		DESTDIR="$$stage" PREFIX=/usr XSESSIONSDIR=/usr/share/xsessions; \
	find "$$stage" \( -type f -o -type l \) -printf '%P\n' | sort > "$$after"; \
	cmp "$$before" "$$after"; \
	echo "==> Install manifest and uninstall symmetry validated."

check-live-backup-label:
	tests/test-live-backup-label.sh

check-legacy-shared-data:
	tests/test-legacy-shared-data.sh

check-install-preservation: ${TOML_TOOL}
	tests/test-install-preservation.sh

.PHONY: check-install-multilib check-install-time-sync check-iso-install-credentials check-live-medium-cleanup \
	check-installed-helper-paths check-download-pins check-iso-install-warnings check-install-summary check-install-startx-hint \
	check-lyona-shell check-gearlever-first-login check-iso-install-wifi check-install-step-timing \
	check-iso-install-mirrors check-wifi-regdom check-iso-install-recovery check-iso-install-aarch64
check-install-multilib:
	tests/test-install-multilib.sh

check-install-time-sync:
	tests/test-install-time-sync.sh

check-iso-install-credentials:
	status=0; tests/test-iso-install-credentials.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

check-lyona-version:
	tests/test-lyona-version.sh

check-lyona-update:
	tests/test-lyona-update.sh

# The update indicator's helper against a stub checkupdates (Sync Sprint 15
# S15-02). It reads window-rules.toml through lyona-toml (Sync Sprint 16 R16-44).
check-lyona-update-indicator: ${TOML_TOOL}
	tests/test-lyona-update-indicator.sh

# Updates in a terminal against a stub terminal, yay, pacman and flatpak (Sync
# Sprint 15 S15-03, S15-04).
check-lyona-update-terminal:
	tests/test-lyona-update-terminal.sh

# Sync Sprint 16, from the 2026-10-03 whole-repo review.
# R16-01: the live medium's passwordless sudoers rule never outlives the run.
check-live-medium-cleanup:
	tests/test-live-medium-cleanup.sh

# R16-03, R16-48: installed helpers use installed paths, and QML runs helpers
# through Commands.
check-installed-helper-paths:
	tests/test-installed-helper-paths.sh

# check-deps.sh --interactive: the one dependency check-and-install (#500).
check-deps-interactive:
	tests/test-check-deps-interactive.sh

# R16-15, R16-16: what the installers download while sudo is cached is pinned.
check-download-pins:
	tests/test-download-pins.sh

# R16-22, R16-29, R16-30: the image install's closing screen, steps and cancel.
check-iso-install-warnings:
	tests/test-iso-install-warnings.sh
	tests/test-iso-vm-guest.sh
	tests/test-iso-boot-splash.sh
	tests/test-first-login-keys.sh

# #237: the image installer's Wi-Fi step, against a stub iwd (busctl) and gum.
check-iso-install-wifi:
	status=0; tests/test-iso-install-wifi.sh || status=$$?; \
		if [ "$$status" -eq 77 ]; then exit 0; fi; \
		exit "$$status"

# #249: the image installer ranks the mirrors in the user's country.
check-iso-install-mirrors:
	tests/test-iso-install-mirrors.sh

# #365: the installed system has wireless-regdb, and the image sets the Wi-Fi
# country from the timezone.
check-wifi-regdom:
	tests/test-wifi-regdom.sh

# #265, #266: the image installer applies the keymap, goes back, and recovers.
check-iso-install-recovery:
	tests/test-iso-install-recovery.sh

# ARM2-03: the image installer's aarch64 path (no CachyOS, NVIDIA or
# [multilib]; the kernel copy GRUB boots and the firmware boot entry).
check-iso-install-aarch64:
	tests/test-iso-install-aarch64.sh

# #250: both install paths time each step and end with a table.
check-install-step-timing:
	tests/test-install-step-timing.sh

# #426: the closing startx line, only when ~/.xinitrc starts dwm.
check-install-startx-hint:
	tests/test-install-startx-hint.sh

# R16-28: the installer's summary lists every change (a dry run; Arch only).
check-install-summary:
	@tests/test-install-summary.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

# R16-47: keybinds open the shell through lyona-shell; #338: it reads the
# recovery chords from hotkeys.toml with lyona-toml, so that is built first.
check-lyona-shell: ${TOML_TOOL}
	tests/test-lyona-shell.sh

# An image install leaves Gear Lever for the first login.
check-gearlever-first-login:
	tests/test-gearlever-first-login.sh

# The panel weather helper against a stub curl (Sync Sprint 12 S12-20).
check-lyona-weather:
	@tests/test-lyona-weather.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-lyona-x-server:
	@tests/test-lyona-x-server.sh; status=$$?; [ $$status -eq 77 ] && exit 0; exit $$status

check-test-runner:
	@$(call run_managed_test,tests/test-run-tests.sh)

# The archive is reproducible, holds the sources and no build output, and builds
# on its own: extracted alone, `make all` produces dwm (S12-19).
release-check:
	@set -eu; \
	work="$$(mktemp -d)"; \
	trap 'rm -rf "$$work"' EXIT; \
	$(MAKE) release; \
	test -f "${RELEASE_ARCHIVE}"; \
	cp "${RELEASE_ARCHIVE}" "$$work/first.tar.gz"; \
	$(MAKE) release; \
	cmp "$$work/first.tar.gz" "${RELEASE_ARCHIVE}"; \
	tar -tzf "${RELEASE_ARCHIVE}" > "$$work/listing"; \
	for path in Makefile config.mk config.def.h dwm.c drw.c util.c tomlparser.c config.c rtconfig.h fullscreen.h \
		${TOML_TOOL}.c ${THUMB}.c ${XWATCH}.c ${CLIPBOARD}.c dwm.desktop install.sh scripts/dwm-system-management \
		scripts/lyona_system_management/cli.py config/themes.toml; do \
		grep -Fqx "${RELEASE_NAME}/$$path" "$$work/listing" || \
			{ echo "Release archive is missing $$path." >&2; exit 1; }; \
	done; \
	if grep -Ev '^${RELEASE_NAME}/' "$$work/listing" | grep -q .; then \
		echo "Release archive has entries outside ${RELEASE_NAME}/." >&2; exit 1; \
	fi; \
	if grep -Eq '(^|/)config\.h$$|\.o$$|^${RELEASE_NAME}/(dwm|${THUMB}|${TOML_TOOL}|${XWATCH}|${CLIPBOARD})$$|^${RELEASE_NAME}/(release|\.git)/' \
		"$$work/listing"; then \
		echo "Release archive contains build output, local configuration or git data." >&2; \
		exit 1; \
	fi; \
	tar -tvzf "${RELEASE_ARCHIVE}" > "$$work/long-listing"; \
	if grep -F ' -> ${RELEASE_NAME}/' "$$work/long-listing" | grep -q .; then \
		echo "Release archive rewrote a symlink target." >&2; exit 1; \
	fi; \
	if awk '$$1 !~ /^(-rw-r--r--|-rwxr-xr-x|lrwxr-xr-x|lrwxrwxrwx)$$/' "$$work/long-listing" | grep -q .; then \
		echo "Release archive has a mode other than 0644 or 0755." >&2; exit 1; \
	fi; \
	head="$$(git rev-parse HEAD)"; \
	tar -xzOf "${RELEASE_ARCHIVE}" "${RELEASE_NAME}/.lyona-commit" | grep -Fqx "$$head" || \
		{ echo "Release archive does not carry its commit in .lyona-commit." >&2; exit 1; }; \
	tar -xzf "${RELEASE_ARCHIVE}" -C "$$work"; \
	recorded="$$($(MAKE) -s -C "$$work/${RELEASE_NAME}" --no-print-directory \
		--eval='lyona-print-commit: ; @printf "%s\n" "$$(LYONA_COMMIT)"' lyona-print-commit)"; \
	[ "$$recorded" = "$$head" ] || \
		{ echo "An install from the extracted archive would record LYONA_COMMIT=$$recorded, not $$head." >&2; exit 1; }; \
	$(MAKE) -s -C "$$work/${RELEASE_NAME}" all >/dev/null; \
	test -x "$$work/${RELEASE_NAME}/dwm"; \
	echo "==> Release archive validated: a reproducible source archive that builds and records its commit."

check:
	$(MAKE) clean
	$(MAKE) all
	$(MAKE) check-shell
	$(MAKE) check-format
	$(MAKE) check-build-config
	$(MAKE) check-arch-platform
	$(MAKE) check-dev-sync-install
	$(MAKE) check-default-apps
	$(MAKE) check-ci-parity
	$(MAKE) check-xdg-autostart
	$(MAKE) check-diagnostics
	$(MAKE) check-status
	$(MAKE) check-test-lib
	$(MAKE) check-session-isolation
	$(MAKE) check-ci-schedule
	$(MAKE) check-shell-contracts
	$(MAKE) check-gtk-theme
	$(MAKE) check-app-palettes
	$(MAKE) check-docs
	$(MAKE) check-qt-palette-xvfb
	$(MAKE) check-window-thumb-xvfb
	$(MAKE) check-overview-thumbnails-xvfb
	$(MAKE) check-overview-close-xvfb
	$(MAKE) check-theme-apply-gtk-fallback
	$(MAKE) check-theme-apply-qt-palette
	$(MAKE) check-plymouth-theme
	$(MAKE) check-grub-theme
	$(MAKE) check-session-launch
	$(MAKE) check-dwm-roundtrips
	$(MAKE) check-dwm-floating-guards
	$(MAKE) check-display-profile
	$(MAKE) check-display-profiles
	$(MAKE) check-display-setup
	$(MAKE) check-simple-watch-orphans
	$(MAKE) check-autorandr-picom-hook
	$(MAKE) check-locker-recover
	$(MAKE) check-blank-watch
	$(MAKE) check-lid-display
	$(MAKE) check-fingerprint-pam
	$(MAKE) check-settings-fingerprint
	$(MAKE) check-monitor-tags
	$(MAKE) check-quickshell-launcher
	$(MAKE) check-quickshell-controls
	$(MAKE) check-quickshell-audio
	$(MAKE) check-quickshell-controlcenter
	$(MAKE) check-quickshell-lifecycle
	$(MAKE) check-quickshell-power-backend
	$(MAKE) check-quickshell-power-model
	$(MAKE) check-quickshell-session-actions
	$(MAKE) check-quickshell-defaults-model
	$(MAKE) check-quickshell-queued-run-xvfb
	$(MAKE) check-quickshell-weather-retain-xvfb
	$(MAKE) check-quickshell-scrolling-title-xvfb
	$(MAKE) check-quickshell-health-badges-xvfb
	$(MAKE) check-quickshell-hidden-wifi-xvfb
	$(MAKE) check-quickshell-interface-keys-xvfb
	$(MAKE) check-quickshell-panel-widgets-xvfb
	$(MAKE) check-quickshell-update-model
	$(MAKE) check-quickshell-appearance-model
	$(MAKE) check-quickshell-settings-loading
	$(MAKE) check-quickshell-settings-xvfb
	$(MAKE) check-quickshell-settings-responsiveness-xvfb
	$(MAKE) check-quickshell-update-progress-xvfb
	$(MAKE) check-quickshell-wallpaper-reconcile-xvfb
	$(MAKE) check-desktop-smoke-xvfb
	$(MAKE) check-xvfb-runtime
	$(MAKE) check-layout-settings
	$(MAKE) check-layout-settings-xvfb
	$(MAKE) check-workspace-split-xvfb
	$(MAKE) check-panel-state-xvfb
	$(MAKE) check-titlebars-xvfb
	$(MAKE) check-clipboard-observer
	$(MAKE) check-clipboard-history
	$(MAKE) check-quickshell-clipboard-history-xvfb
	$(MAKE) check-quickshell-appearance-status-queue-xvfb
	$(MAKE) check-quickshell-fingerprint-settings-xvfb
	$(MAKE) check-quickshell-layout-settings-model-xvfb
	$(MAKE) check-dwm-config-fallback
	$(MAKE) check-session-scripts-xvfb
	$(MAKE) check-tomlparser
	$(MAKE) check-fullscreen-state
	$(MAKE) check-lyona-toml
	$(MAKE) check-lyona-upgrade-all
	$(MAKE) check-theme-readers
	$(MAKE) check-quickshell-watched-process-xvfb
	$(MAKE) check-quickshell-plain-text
	$(MAKE) check-quickshell-plain-text-xvfb
	$(MAKE) check-quickshell-calendar-xvfb
	$(MAKE) check-quickshell-update-indicator-xvfb
	$(MAKE) check-dwm-watchdog
	$(MAKE) check-quickshell-watchers-xvfb
	$(MAKE) check-quickshell-idle-watchers-xvfb
	$(MAKE) check-quickshell-state-bridge-xvfb
	$(MAKE) check-quickshell-state-model-xvfb
	$(MAKE) check-dwm-reload-theme-xvfb
	$(MAKE) check-quickshell-watcher-lifetime-xvfb
	$(MAKE) check-quickshell-design-system
	$(MAKE) check-quickshell-large-surfaces
	$(MAKE) check-quickshell-large-surfaces-xvfb
	$(MAKE) check-quickshell-panel-menus
	$(MAKE) check-quickshell-overview
	$(MAKE) check-quickshell-overview-xvfb
	$(MAKE) check-overview-keyboard-xvfb
	$(MAKE) check-panel-keyboard-xvfb
	$(MAKE) check-launcher-hold-keys-xvfb
	$(MAKE) check-dwm-activate-xvfb
	$(MAKE) check-dwm-covers-xvfb
	$(MAKE) check-dwm-regrab-xvfb
	$(MAKE) check-dwm-crashes-xvfb
	$(MAKE) check-dwm-bar-docks-xvfb
	$(MAKE) check-dwm-portrait-login-xvfb
	$(MAKE) check-dwm-xwatch-xvfb
	$(MAKE) check-overview-load-xvfb
	$(MAKE) check-quickshell-theme-contrast
	$(MAKE) check-quickshell-panel-settings
	$(MAKE) check-accessibility
	$(MAKE) check-quickshell-command-menu
	$(MAKE) check-quickshell-qml
	$(MAKE) check-qml-unit
	$(MAKE) check-quickshell-system-management
	$(MAKE) check-quickshell-system-management-xvfb
	$(MAKE) check-quickshell-system-discovery-cycle
	$(MAKE) check-quickshell-update-ui-xvfb
	$(MAKE) check-quickshell-health-navigation-xvfb
	$(MAKE) check-quickshell-information-ui-xvfb
	$(MAKE) check-quickshell-health-xvfb
	$(MAKE) check-quickshell-notifications
	$(MAKE) check-quickshell-tray
	$(MAKE) check-quickshell-xdg
	$(MAKE) check-cursor-reload
	$(MAKE) check-xkbset
	$(MAKE) check-picom
	$(MAKE) check-picom-xvfb
	$(MAKE) check-quickshell-picom-model-xvfb
	$(MAKE) check-system-health
	$(MAKE) check-system-management
	$(MAKE) check-settings
	$(MAKE) check-appearance
	$(MAKE) check-quickshell-network
	$(MAKE) check-quickshell-connectivity
	$(MAKE) check-terminal
	$(MAKE) check-gearlever-install
	$(MAKE) check-lyona-appimage
	$(MAKE) check-terminal-workspace
	$(MAKE) check-mybash-install
	$(MAKE) check-upgrade-all-install
	$(MAKE) check-install-yay
	$(MAKE) check-lock
	$(MAKE) check-session-guards
	$(MAKE) check-session-migration
	$(MAKE) check-webapp-launch
	$(MAKE) check-screenshot
	$(MAKE) check-release-helper
	$(MAKE) check-release-workflows
	$(MAKE) check-ci-release-aarch64
	$(MAKE) check-changelog-record
	$(MAKE) check-update-root-contract
	$(MAKE) check-installed-files
	$(MAKE) check-refresh-shipped
	$(MAKE) check-archiso
	$(MAKE) check-rpi-image
	$(MAKE) check-snapdragon
	$(MAKE) check-cachyos
	$(MAKE) check-quickshell-state
	$(MAKE) check-quickshell-state-close
	$(MAKE) check-arch-packages
	$(MAKE) check-aur-policy
	$(MAKE) check-legacy-nvidia
	$(MAKE) check-install
	$(MAKE) check-install-preservation
	$(MAKE) check-legacy-shared-data
	$(MAKE) check-live-backup-label
	$(MAKE) check-install-multilib
	$(MAKE) check-install-time-sync
	$(MAKE) check-iso-install-credentials
	$(MAKE) check-lyona-version
	$(MAKE) check-lyona-update
	$(MAKE) check-lyona-update-indicator
	$(MAKE) check-lyona-update-terminal
	$(MAKE) check-live-medium-cleanup
	$(MAKE) check-installed-helper-paths
	$(MAKE) check-deps-interactive
	$(MAKE) check-download-pins
	$(MAKE) check-iso-install-warnings
	$(MAKE) check-iso-install-wifi
	$(MAKE) check-install-step-timing
	$(MAKE) check-iso-install-mirrors
	$(MAKE) check-wifi-regdom
	$(MAKE) check-iso-install-recovery
	$(MAKE) check-iso-install-aarch64
	$(MAKE) check-install-summary
	$(MAKE) check-install-startx-hint
	$(MAKE) check-lyona-shell
	$(MAKE) check-gearlever-first-login
	$(MAKE) check-lyona-weather
	$(MAKE) check-lyona-x-server
	$(MAKE) check-test-runner
	$(MAKE) check-lightdm-config
	$(MAKE) release-check

.PHONY: clean all all-root check check-update-root-contract check-install-yay check-accessibility check-appearance check-phase5-optional-components check-build-config check-build-deps check-default-apps check-xdg-autostart check-dev-sync-install \
	check-cursor-reload check-xkbset check-picom check-picom-xvfb \
	check-test-runner \
	check-display-profile check-display-profiles check-display-setup check-simple-watch-orphans check-autorandr-picom-hook check-locker-recover check-blank-watch check-lid-display check-fingerprint-pam check-settings-fingerprint check-archiso check-rpi-image check-snapdragon check-arch-packages check-aur-policy check-no-aur check-arch-platform check-format check-install \
	check-gearlever-install check-lyona-appimage check-terminal-workspace check-mybash-install check-upgrade-all-install check-install-yay check-install-manifest check-install-preservation check-legacy-shared-data check-live-backup-label check-lyona-version check-lyona-update check-lock \
	check-session-guards check-session-migration check-webapp-launch check-screenshot check-release-helper check-release-workflows check-ci-release-aarch64 check-changelog-record check-update-root-contract check-shell check-diagnostics check-status check-test-lib check-session-isolation check-shell-contracts check-gtk-theme check-app-palettes check-qt-palette-xvfb check-plymouth-theme check-grub-theme check-session-launch check-dwm-roundtrips check-system-health check-system-management check-settings \
	check-quickshell-launcher check-quickshell-controls check-quickshell-audio check-quickshell-controlcenter check-quickshell-lifecycle check-quickshell-power check-quickshell-power-backend check-quickshell-power-model check-quickshell-session-actions check-quickshell-defaults-model check-quickshell-update-model check-quickshell-appearance-model check-quickshell-design-system check-quickshell-large-surfaces check-quickshell-large-surfaces-xvfb check-quickshell-panel-menus check-quickshell-overview check-quickshell-overview-xvfb check-overview-keyboard-xvfb check-panel-keyboard-xvfb check-launcher-hold-keys-xvfb check-dwm-activate-xvfb check-dwm-covers-xvfb check-dwm-regrab-xvfb check-dwm-crashes-xvfb check-dwm-bar-docks-xvfb check-dwm-portrait-login-xvfb check-dwm-xwatch-xvfb check-overview-load-xvfb check-quickshell-theme-contrast check-quickshell-panel-settings check-quickshell-command-menu check-quickshell-notifications check-quickshell-tray check-quickshell-xdg check-quickshell-health-xvfb check-quickshell-settings-loading check-quickshell-settings-xvfb check-quickshell-settings-responsiveness-xvfb check-quickshell-update-progress-xvfb check-desktop-smoke-xvfb check-quickshell-system-management check-quickshell-system-management-xvfb check-quickshell-system-discovery-cycle check-quickshell-update-ui-xvfb check-quickshell-health-navigation-xvfb check-quickshell-information-ui-xvfb check-quickshell-network check-quickshell-connectivity check-quickshell-qml check-lightdm-config check-terminal check-xvfb-runtime install install-system install-user \
	install-cursors install-grub-theme install-gtk-themes remove-legacy-shared-data stamp-system stamp-user native release release-check uninstall
