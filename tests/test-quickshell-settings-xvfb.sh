#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
# A LightDM login, where light-locker and so Auto Lock can work (#269).
XDG_SESSION_PATH=/org/freedesktop/DisplayManager/Session0
export XDG_SESSION_PATH
screen_geometry=${DWM_SETTINGS_TEST_SCREEN_GEOMETRY:-1280x800x24}
# Settings fills its target screen below the panel, which stays visible (#231;
# fullscreen before, S3-06 #302): the screen's width, and from the panel's
# bottom edge to the screen's. The panel's height follows the DPI.
expected_window_width=${DWM_SETTINGS_EXPECTED_WINDOW_WIDTH:-${screen_geometry%%x*}}
screen_dimensions=${screen_geometry#*x}
screen_height=${screen_dimensions%%x*}

for command_name in Xvfb dbus-monitor dbus-run-session glib-compile-schemas \
	gsettings inotifywait python3 quickshell xdotool xinput xprop pgrep getconf; do
	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf 'SKIP: %s is unavailable\n' "$command_name"
		exit 77
	fi
done

test_tmp_root=${DWM_TEST_TMP_ROOT:-${HOME}/tmp}
if [ "$(id -u)" -eq 0 ] && [ "${DWM_SETTINGS_XVFB_UNPRIVILEGED:-0}" != 1 ]; then
	command -v setpriv >/dev/null 2>&1 || {
		printf 'Quickshell Settings Xvfb requires setpriv on a root runner\n' >&2
		exit 1
	}
	unprivileged_uid=$(id -u nobody)
	unprivileged_gid=$(id -g nobody)
	root_runner_work=$(mktemp -d /var/tmp/dwm-settings-xvfb-root.XXXXXX)
	trap 'rm -rf -- "$root_runner_work"' EXIT
	fixture_repo=$root_runner_work/repo
	mkdir -p "$root_runner_work/cache" "$root_runner_work/config" \
		"$root_runner_work/data" "$root_runner_work/runtime" \
		"$root_runner_work/state" "$fixture_repo/tests"
	cp -a "$repo/config" "$repo/scripts" "$fixture_repo/"
	cp "$repo/tests/lib.sh" "$fixture_repo/tests/lib.sh"
	cp -p "$repo/tests/xvfb-match-screen" "$fixture_repo/tests/xvfb-match-screen"
	mkdir -p "$fixture_repo/assets"
	cp -a "$repo/assets/logo" "$fixture_repo/assets/logo"
	cp "$repo/dwm" "$fixture_repo/dwm"
	cp "$repo/lyona-toml" "$fixture_repo/lyona-toml"
	cp "$0" "$fixture_repo/tests/test-quickshell-settings-xvfb.sh"
	chown -R "$unprivileged_uid:$unprivileged_gid" "$root_runner_work"
	chmod 700 "$fixture_repo/dwm" "$root_runner_work/runtime"
	if HOME="$root_runner_work" TMPDIR="$root_runner_work" \
		DWM_TEST_TMP_ROOT="$root_runner_work" \
		DWM_SETTINGS_TEST_DWM_BIN="$fixture_repo/dwm" \
		DWM_SETTINGS_TEST_RUNTIME_DIR="$root_runner_work/runtime" \
		DWM_SETTINGS_XVFB_UNPRIVILEGED=1 \
		XDG_CACHE_HOME="$root_runner_work/cache" \
		XDG_CONFIG_HOME="$root_runner_work/config" \
		XDG_DATA_HOME="$root_runner_work/data" \
		XDG_RUNTIME_DIR="$root_runner_work/runtime" \
		XDG_STATE_HOME="$root_runner_work/state" \
		setpriv --reuid "$unprivileged_uid" --regid "$unprivileged_gid" \
		--clear-groups "$fixture_repo/tests/test-quickshell-settings-xvfb.sh" "$@"; then
		root_runner_status=0
	else
		root_runner_status=$?
	fi
	rm -rf -- "$root_runner_work"
	trap - EXIT
	exit "$root_runner_status"
fi
mkdir -p -- "$test_tmp_root"

if [ "${DWM_SETTINGS_XVFB_DBUS_SESSION:-0}" != 1 ]; then
	exec env DWM_SETTINGS_XVFB_DBUS_SESSION=1 dbus-run-session -- "$0" "$@"
fi

work=$(mktemp -d "$test_tmp_root/dwm-settings-xvfb.XXXXXX")
dwm_bin=${DWM_SETTINGS_TEST_DWM_BIN:-$repo/dwm}
dwm_bin_dir=$(CDPATH='' cd -- "$(dirname -- "$dwm_bin")" && pwd)
dwm_installed_version=$("$dwm_bin" -v 2>&1 1>/dev/null) || :
case $dwm_installed_version in
dwm-*) dwm_installed_version=${dwm_installed_version#dwm-} ;;
*) dwm_installed_version=unknown ;;
esac
runtime_alias_dir=
test_stage='initializing fixture'

capture_process_identity() (
	identity_pid=$1
	[ -r "/proc/$identity_pid/stat" ] || return 1
	IFS= read -r identity_stat 2>/dev/null <"/proc/$identity_pid/stat" || return 1
	identity_fields=${identity_stat##*) }
	# shellcheck disable=SC2086
	set -- $identity_fields
	[ "$1" != Z ] || return 1
	[ -n "${20:-}" ] || return 1
	printf '%s:%s\n' "$identity_pid" "${20}"
)

process_identity_alive() (
	identity=$1
	identity_pid=${identity%%:*}
	identity_start=${identity#*:}
	[ -n "$identity_pid" ] && [ "$identity_start" != "$identity" ] || return 1
	current_identity=$(capture_process_identity "$identity_pid") || return 1
	[ "$current_identity" = "$identity" ]
)

# One read-only Settings probe. A model that is still refreshing may not answer
# yet, so an unanswered call reads as empty rather than failing the test.
settings_ipc_once() {
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest "$@" 2>/dev/null || true
}

settings_ipc_select() {
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select "$1" >/dev/null
}

# Every probe the optional-component qualification compares, one per line.
appearance_probe_list() {
	cat <<'PROBES'
appearanceProviderStatus
appearanceProviderDetail
appearanceApplicationState
appearanceMutationReady
appearanceInventoryProviderState
appearanceInventoryWatchState
appearanceInventoryState wallpaper
appearanceInventoryState font
appearanceInventoryState cursor
appearanceInventoryState icon
appearanceInventoryState gtk
appearanceInventoryState qt
appearanceInventoryState compositor
appearanceInventoryCandidateState gtk Adwaita
appearanceInventoryCandidateState gtk Adwaita-dark
appearanceInventoryCandidateState qt gtk3
appearanceIntegrationState gtk
appearanceIntegrationState qt
appearanceIntegrationState cursor
appearanceIntegrationState ghostty
appearanceIntegrationState kitty
appearanceIntegrationState compositor
appearanceIntegrationDetail gtk
appearanceIntegrationDetail qt
appearanceIntegrationDetail cursor
appearanceIntegrationDetail ghostty
appearanceIntegrationDetail kitty
appearanceIntegrationDetail compositor
appearanceErrorCode gtk
appearanceErrorCode qt
appearanceErrorCode cursor
appearanceErrorCode compositor
appearanceWallpaperProviderState
appearanceWallpaperProviderDetail
appearanceWallpaperState
appearanceWallpaperDetail
appearanceWallpaperMutationState
appearanceWallpaperMutationDetail
appearanceWallpaperResetState
appearanceWallpaperResetDetail
appearanceFontState
appearanceFontMutationReady
appearanceFontScale
appearanceToolkitProviderState
appearanceToolkitMutationReady
appearanceToolkitState cursor
appearanceToolkitState icon
appearanceToolkitState gtk
appearanceToolkitState qt
PROBES
}

# "probe args=value" lines for every probe above.
appearance_probe_dump() {
	appearance_probe_list | while IFS= read -r probe; do
		# shellcheck disable=SC2086 # the probe line is a name plus arguments
		printf '%s=%s\n' "$probe" "$(settings_ipc_once $probe)"
	done
}

dump_value() {
	printf '%s\n' "$1" | awk -v key="$2" 'index($0, key "=") == 1 { print substr($0, length(key) + 2); exit }'
}

terminate_process_identity() {
	terminate_identity=$1
	[ -n "$terminate_identity" ] || return 0
	terminate_pid=${terminate_identity%%:*}
	if process_identity_alive "$terminate_identity"; then
		kill -TERM "$terminate_pid" 2>/dev/null || true
	fi
	terminate_attempt=0
	while [ "$terminate_attempt" -lt 20 ] && process_identity_alive "$terminate_identity"; do
		terminate_attempt=$((terminate_attempt + 1))
		sleep 0.05
	done
	if process_identity_alive "$terminate_identity"; then
		kill -KILL "$terminate_pid" 2>/dev/null || true
	fi
	terminate_attempt=0
	while [ "$terminate_attempt" -lt 20 ] && process_identity_alive "$terminate_identity"; do
		terminate_attempt=$((terminate_attempt + 1))
		sleep 0.05
	done
	wait "$terminate_pid" 2>/dev/null || true
}

# lingering_watcher_report NAME: a Settings watcher outlived the window (#420).
# Says what each copy was doing and whether it went away in the next 5 s, so
# the failure tells a slow stop from one that never comes. The test still fails.
lingering_watcher_report() (
	report_pattern="$1 watch [0-9]+ [0-9]+\$"
	report_pids=$(pgrep -f "$report_pattern" 2>/dev/null) || report_pids=
	report_found=0
	for report_pid in $report_pids; do
		grep -qF "$data_home/checkout/scripts/$1" "/proc/$report_pid/cmdline" 2>/dev/null || continue
		report_found=1
		printf '%s watcher %s, and its children:\n' "$1" "$report_pid" >&2
		ps -o pid=,ppid=,stat=,etimes=,wchan:24=,args= -p "$report_pid" >&2 2>/dev/null || true
		ps -o pid=,ppid=,stat=,etimes=,wchan:24=,args= --ppid "$report_pid" >&2 2>/dev/null || true
		report_attempt=0
		while [ "$report_attempt" -lt 100 ] && kill -0 "$report_pid" 2>/dev/null; do
			report_attempt=$((report_attempt + 1))
			sleep 0.05
		done
		if kill -0 "$report_pid" 2>/dev/null; then
			printf '%s watcher %s was still running 5 s later\n' "$1" "$report_pid" >&2
		else
			printf '%s watcher %s exited within %s ms of the check\n' "$1" "$report_pid" \
				"$((report_attempt * 50))" >&2
		fi
	done
	[ "$report_found" = 1 ] || printf '%s watcher had exited by the time of this report\n' "$1" >&2
)

scoped_settings_watcher_identities() (
	for watcher_proc in /proc/[0-9]*; do
		watcher_pid=${watcher_proc##*/}
		[ -r "$watcher_proc/cmdline" ] || continue
		watcher_command=$(tr '\0' ' ' <"$watcher_proc/cmdline" 2>/dev/null) || continue
		case $watcher_command in
		*"$work/"*"dwm-settings-display watch "* | *"$work/"*"dwm-settings-input watch "*) ;;
		*) continue ;;
		esac
		capture_process_identity "$watcher_pid" || true
	done
)

cleanup() {
	cleanup_status=$?
	set +e
	if [ "$cleanup_status" -ne 0 ]; then
		printf 'Settings Xvfb failed while %s (status %s)\n' \
			"${test_stage:-stage unknown}" "$cleanup_status" >&2
		if [ -n "${quickshell_pid:-}" ] && [ -n "${quickshell_identity:-}" ] &&
			! process_identity_alive "$quickshell_identity"; then
			wait "$quickshell_pid" 2>/dev/null
			printf 'Quickshell exited before teardown with status %s\n' "$?" >&2
		fi
		if [ -f "${work:-}/quickshell.log" ]; then
			tail -80 "$work/quickshell.log" >&2
		fi
	fi
	terminate_process_identity "${quickshell_identity:-}"
	watcher_identities=$(scoped_settings_watcher_identities)
	for watcher_identity in $watcher_identities; do
		terminate_process_identity "$watcher_identity"
	done
	terminate_process_identity "${dwm_identity:-}"
	terminate_process_identity "${xvfb_identity:-}"
	# What the session detached or orphaned (autostart, helpers, D-Bus services).
	kill_session_tree "${home:-}"
	if [ -n "${runtime_alias_dir:-}" ]; then
		rm -f -- "$runtime_alias_dir/runtime"
		rmdir -- "$runtime_alias_dir" 2>/dev/null || true
	fi
	rm -rf "$work"
	trap - EXIT HUP INT TERM
	exit "$cleanup_status"
}
trap cleanup EXIT
trap 'exit 143' HUP INT TERM

home=$work/home
helper_tmp=$work/tmp
runtime_storage=${DWM_SETTINGS_TEST_RUNTIME_DIR:-$work/runtime}
runtime=$runtime_storage
schema_dir=$work/schemas
fixture_feh=$work/feh
config_home=$home/.config
data_home=$home/.local/share
state_home=$home/.local/state
export XDG_STATE_HOME="$state_home"
mkdir -p "$config_home/quickshell" "$config_home/lyona" \
	"$config_home/autostart" "$data_home/applications" \
	"$data_home/checkout/config" "$data_home/checkout/scripts" \
	"$state_home/lyona/appearance" \
	"$home/Pictures/backgrounds" \
	"$runtime_storage" "$schema_dir" "$helper_tmp"
# Helpers are no longer looked up in a per-user copy; the developer override
# names the directory holding this test's helpers (Sync Sprint 12 S12-13).
export LYONA_DEV_SCRIPTS="$data_home/checkout/scripts"
# The checkout layout: the built TOML reader sits beside scripts/ (S12-14).
cp "$repo/lyona-toml" "$data_home/checkout/scripts/.."
chmod 700 "$runtime_storage"
cat >"$fixture_feh" <<'EOF'
#!/bin/sh
set -eu

loadable=false
for argument in "$@"; do
	[ "$argument" != --loadable ] || loadable=true
done

if [ "$loadable" = true ]; then
	for argument in "$@"; do
		case $argument in
		-- | -*) continue ;;
		esac
		if [ -f "$argument" ]; then
			printf '%s\n' "$argument"
		elif [ -d "$argument" ]; then
			find -L "$argument" -type f -print
		fi
	done
fi
EOF
chmod 700 "$fixture_feh"
export DWM_WALLPAPER_FEH="$fixture_feh"
if [ "${#runtime}" -gt 64 ]; then
	runtime_alias_dir=$(mktemp -d /tmp/dwm-settings-runtime.XXXXXX)
	ln -s "$runtime_storage" "$runtime_alias_dir/runtime"
	runtime=$runtime_alias_dir/runtime
fi
cat >"$schema_dir/apps.light-locker.gschema.xml" <<'EOF'
<schemalist>
  <schema id="apps.light-locker" path="/apps/light-locker/">
    <key name="lock-after-screensaver" type="u">
      <default>0</default>
    </key>
    <key name="lock-on-suspend" type="b">
      <default>false</default>
    </key>
  </schema>
</schemalist>
EOF
glib-compile-schemas "$schema_dir"
export GSETTINGS_SCHEMA_DIR="$schema_dir"
export GSETTINGS_BACKEND=keyfile
cp -a "$repo/config/quickshell/." "$config_home/quickshell/"
cp "$repo/config/quickshell/assets/lyona-icon.png" "$home/Pictures/backgrounds/test-wallpaper.png"
sed -i 's/readonly property var nativeBattery: UPower.displayDevice/readonly property var nativeBattery: null/' \
	"$config_home/quickshell/power/PowerModel.qml"
cp "$repo/config/"*.toml "$config_home/lyona/"
cp "$repo/config/themes.toml" "$data_home/checkout/config/themes.toml"
sed -i '0,/^theme = "[^"]*"/s//theme = "nord"/' \
	"$config_home/lyona/themes.toml" \
	"$data_home/checkout/config/themes.toml"
printf '# inactive integration watch fixture\n' >"$config_home/lyona/theme-env.sh"
cat >"$data_home/applications/kitty.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Kitty Fixture
Exec=kitty
Categories=System;TerminalEmulator;
EOF
cat >"$data_home/applications/com.mitchellh.ghostty.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Ghostty Fixture
Exec=ghostty
Categories=System;TerminalEmulator;
EOF
cat >"$config_home/autostart/dwm-test-autostart.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=dwm Test Autostart
Exec=/usr/bin/true
EOF
printf 'Xft.dpi: 144\n' >"$config_home/lyona/dpi.Xresources"
cat >"$config_home/autostart/picom.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Picom Session Fixture
Exec=/usr/bin/true
EOF
cat >"$config_home/autostart/vendor-app+variant.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Plus ID Autostart Fixture
Exec=/usr/bin/true
EOF
# The helpers this test runs, and every library they source (S12-21).
stage_helpers checkout "$data_home/checkout/scripts" dwm-settings-provider dwm-system-health \
	dwm-settings-display dwm-settings-input dwm-display-setup dwm-quickshell-controlcenter dwm-settings-power \
	dwm-quickshell-controls dwm-quickshell-network dwm-diagnostics dwm-default-apps \
	dwm-xdg-autostart dwm-settings-appearance dwm-settings-wallpaper dwm-settings-font \
	dwm-settings-theme dwm-cursor-reload dwm-settings-toolkit dwm-xkbset dwm-settings-picom \
	dwm-accessibility-settings theme-apply.sh dwm-terminal dwm-lock lyona-version dwm-quickshell-state

appearance_failure_fixture=$work/appearance-snapshot-failure
mv "$data_home/checkout/scripts/dwm-settings-appearance" \
	"$data_home/checkout/scripts/dwm-settings-appearance.real"
cat >"$data_home/checkout/scripts/dwm-settings-appearance" <<'SH'
#!/bin/sh
set -eu
fixture=${DWM_SETTINGS_TEST_APPEARANCE_FAILURE:-}
if [ "${1:-}" = inventory ] && [ -f "$fixture" ] &&
	[ "$(cat "$fixture")" = optional-loss ]; then
	"$(dirname -- "$0")/dwm-settings-appearance.real" "$@" | awk -F '\t' 'BEGIN { OFS = "\t" }
		$1 == "candidate" && ($2 == "wallpaper" || $2 == "cursor" || $2 == "icon" ||
			$2 == "compositor") { next }
		$1 == "candidate" && $2 == "gtk" && $4 != "Adwaita" && $4 != "Adwaita-dark" { next }
		$1 == "candidate" && $2 == "qt" && $4 != "gtk3" { next }
		$1 == "selection" && $2 == "font" {
			$3 = "available";
			if ($4 == "") $4 = "sans-serif";
			if ($5 == "") $5 = $4;
			$6 = "Desktop font inventory remains available";
		}
		$1 == "selection" && $2 == "wallpaper" {
			$3 = "unavailable"; $6 = "Wallpaper folder is unavailable";
		}
		$1 == "selection" && ($2 == "cursor" || $2 == "icon" || $2 == "gtk") {
			$3 = "unavailable"; $6 = "Configured selection is not installed";
		}
		$1 == "selection" && $2 == "qt" {
			$3 = "partial"; $4 = "qt6ct"; $5 = "";
			$6 = "Configured Qt platform theme backend is not installed";
		}
		$1 == "selection" && $2 == "compositor" {
			$3 = "unavailable"; $4 = ""; $5 = "missing";
			$6 = "Picom is not installed, so window previews are off";
		}
		{ print }'
	exit 0
fi
if [ "${1:-}" = snapshot ] && [ -f "$fixture" ]; then
	case $(cat "$fixture") in
	optional-loss)
		"$(dirname -- "$0")/dwm-settings-appearance.real" "$@" | awk -F '\t' 'BEGIN { OFS = "\t" }
			$1 == "provider" && $2 == "appearance" {
				$3 = "partial"; $5 = "Optional appearance integrations are unavailable";
			}
			$1 == "integration" && $2 == "gtk" {
				$3 = "partial"; $4 = "Lyona-nord";
				$5 = "Requested GTK theme is missing; built-in fallbacks remain available";
			}
			$1 == "integration" && $2 == "qt" {
				$3 = "partial"; $4 = "qt6ct";
				$5 = "Configured Qt backend is not installed; gtk3 remains available";
			}
			$1 == "integration" && $2 == "cursor" {
				$3 = "unavailable"; $4 = "Missing-Cursor";
				$5 = "Managed cursor theme is missing";
			}
			$1 == "integration" && $2 == "compositor" {
				$3 = "unavailable"; $4 = "missing";
				$5 = "Picom is not installed, so window previews are off";
			}
			$1 == "error" && ($2 == "gtk" || $2 == "qt" || $2 == "cursor" ||
				$2 == "compositor") { next }
			{ print }
			END {
				print "error", "gtk", "missing-theme", "Requested GTK theme is not installed";
				print "error", "qt", "missing-backend", "Configured Qt backend is not installed";
				print "error", "cursor", "missing-theme", "Managed cursor theme is not installed";
				print "error", "compositor", "missing", "Picom is not installed, so window previews are off";
			}'
		exit 0
		;;
	silent) exit 1 ;;
	truncated)
		"$(dirname -- "$0")/dwm-settings-appearance.real" "$@" | awk 'NR <= 5'
		exit 1
		;;
	inventory-only)
		"$(dirname -- "$0")/dwm-settings-appearance.real" "$@" | awk -F '\t' 'BEGIN { OFS = "\t" }
			$1 == "provider" { $3 = "partial" }
			$1 == "integration" {
				$3 = "available"; $5 = "Integration is applied";
			}
			$1 == "error" && ($2 == "gtk" || $2 == "qt" || $2 == "cursor" ||
				$2 == "ghostty" || $2 == "kitty" || $2 == "compositor") { next }
			{ print }
			END {
				print "theme", "unused-broken", "available", "invalid", "true", "automatic", "Unused theme is incomplete";
				print "error", "theme:unused-broken", "missing-key", "Unused theme is missing required keys";
			}'
		exit 0
		;;
	esac
fi
exec "$(dirname -- "$0")/dwm-settings-appearance.real" "$@"
SH
chmod +x "$data_home/checkout/scripts/dwm-settings-appearance"

wallpaper_status_fixture=$work/wallpaper-status
mv "$data_home/checkout/scripts/dwm-settings-wallpaper" \
	"$data_home/checkout/scripts/dwm-settings-wallpaper.real"
cat >"$data_home/checkout/scripts/dwm-settings-wallpaper" <<'SH'
#!/bin/sh
set -eu
fixture=${DWM_SETTINGS_TEST_WALLPAPER_STATUS:-}
if [ "${1:-}" = status ] && [ "${2:-}" = --read-only ] &&
	[ -n "$fixture" ] && [ -f "$fixture" ]; then
	if [ "$(cat "$fixture")" = optional-loss ]; then
		"$(dirname -- "$0")/dwm-settings-wallpaper.real" "$@" | awk -F '\t' 'BEGIN { OFS = "\t" }
			$1 == "provider" {
				$3 = "partial"; $5 = "Feh is optional and is not installed";
			}
			$1 == "selection" {
				$2 = "unavailable"; $3 = ""; $4 = "fill";
				$5 = "Wallpaper folder is unavailable";
			}
			$1 == "mutation" {
				$2 = "restricted"; $3 = "Feh is optional and is not installed";
			}
			$1 == "reset" {
				$2 = "restricted"; $3 = "No managed wallpaper state exists";
			}
			{ print }'
		exit 0
	fi
	printf 'wallpaper-protocol\t1\t0\n'
	exit 0
fi
exec "$(dirname -- "$0")/dwm-settings-wallpaper.real" "$@"
SH
chmod +x "$data_home/checkout/scripts/dwm-settings-wallpaper"

theme_status_fixture=$work/theme-preview-status
mv "$data_home/checkout/scripts/dwm-settings-theme" \
	"$data_home/checkout/scripts/dwm-settings-theme.real"
cat >"$data_home/checkout/scripts/dwm-settings-theme" <<'SH'
#!/bin/sh
set -eu
fixture=${DWM_SETTINGS_TEST_THEME_STATUS:-}
if [ "${1:-}" = preview-status ] && [ -f "$fixture" ]; then
	case $(cat "$fixture") in
	active-zero)
		printf '%s\n' none >"$fixture"
		printf 'appearance-action-protocol\t1\t0\n'
		printf 'preview-active\tboundary-preview\tnord\n'
		printf 'preview-remaining\t0\n'
		;;
	none)
		printf 'appearance-action-protocol\t1\t0\nresult\tnone\n'
		;;
	active-zero-fail)
		printf x >>"$fixture.calls"
		if [ ! -f "$fixture.started" ]; then
			: >"$fixture.started"
			printf 'appearance-action-protocol\t1\t0\n'
			printf 'preview-active\tboundary-preview\tnord\n'
			printf 'preview-remaining\t0\n'
		else
			exit 1
		fi
		;;
	external-active)
		printf 'appearance-action-protocol\t1\t0\n'
		if [ -f "$fixture.external" ]; then
			printf 'preview-active\texternal-preview\tnord\n'
			printf 'preview-remaining\t30\n'
		else
			printf 'result\tnone\n'
		fi
		;;
	external-failed)
		printf 'appearance-action-protocol\t1\t0\n'
		if [ -f "$fixture.external" ]; then
			printf 'preview-failed\texternal-preview\tExternal preview failed\n'
		else
			printf 'result\tnone\n'
		fi
		;;
	esac
	exit 0
fi
if [ "${1:-}" = mutation-ready ] && [ -f "$fixture.mutation-delay" ]; then
	printf x >>"$fixture.mutation-calls"
	if [ ! -f "$fixture.mutation-started" ]; then
		: >"$fixture.mutation-started"
		i=0
		while [ ! -f "$fixture.mutation-release" ] && [ "$i" -lt 500 ]; do
			i=$((i + 1))
			sleep 0.01
		done
	fi
fi
exec "$(dirname -- "$0")/dwm-settings-theme.real" "$@"
SH
chmod +x "$data_home/checkout/scripts/dwm-settings-theme"

# UpdateModel: a fixed "behind" check response, and an apply stub that
# writes update.status through several phases (matching the real helper's
# own write_status cadence) so the model's phase/busy handling can be
# observed end-to-end without a real download or privileged install.
#
# consistent() requires the system and user records to agree with each other
# and with the dwm binary actually on PATH for the quickshell process (see
# dwm_bin_dir below), matching tests/test-lyona-version.sh, so both records
# track whatever version the built binary reports rather than a literal, and
# the system record is owned by whoever is running the test (root in the CI
# container, an unprivileged user locally) rather than assumed to be root.
update_provenance_record=$work/update-user-record
cat >"$update_provenance_record" <<EOF
LYONA_VERSION=$dwm_installed_version
LYONA_COMMIT=abc1234
LYONA_SOURCE=tarball
LYONA_DATA_DIR=/tmp/lyona-xvfb-fixture
LYONA_INSTALL_DATE=2026-08-01T00:00:00Z
EOF
chmod 600 "$update_provenance_record"
update_provenance_system_record=$work/update-system-record
cat >"$update_provenance_system_record" <<EOF
LYONA_VERSION=$dwm_installed_version
LYONA_COMMIT=abc1234
LYONA_SOURCE=tarball
LYONA_PREFIX=/usr/local
LYONA_INSTALL_DATE=2026-08-01T00:00:00Z
EOF
chmod 644 "$update_provenance_system_record"
cat >"$data_home/checkout/scripts/lyona-update" <<'SH'
#!/bin/sh
set -eu
case "${1:-}" in
check)
	printf 'lyona-update-protocol\t1\t0\n'
	printf 'state\tbehind\tA newer stable release is available\n'
	printf 'installed\t2026.08.0\tabc1234\n'
	printf 'available\t2026.09.0\tdef5678\t2026-09-14T09:22:07Z\n'
	printf 'channel\tstable\n'
	printf 'asset\tlyona-2026.09.0.tar.gz\tdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef\t4718592\n'
	printf 'complete\tcheck\n'
	;;
apply)
	status_file=${XDG_STATE_HOME:-$HOME/.local/state}/lyona/update.status
	mkdir -p "$(dirname -- "$status_file")"
	for phase in downloading verifying building installing; do
		{
			printf 'lyona-update-status-protocol\t1\t0\n'
			printf 'phase\t%s\tSimulated %s\n' "$phase" "$phase"
			printf 'target\t2026.09.0\n'
			printf 'outcome\tpending\t\n'
			printf 'timestamp\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
			printf 'complete\tstatus\n'
		} >"$status_file"
		sleep 0.3
	done
	{
		printf 'lyona-update-status-protocol\t1\t0\n'
		printf 'phase\trestarting\tUpdate complete\n'
		printf 'target\t2026.09.0\n'
		printf 'outcome\tsucceeded\t\n'
		printf 'timestamp\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
		printf 'complete\tstatus\n'
	} >"$status_file"
	;;
backups)
	printf 'lyona-update-protocol\t1\t0\n'
	printf 'complete\tbackups\n'
	;;
set-channel)
	printf 'complete\tset-channel\t%s\n' "${2:-stable}"
	;;
*)
	exit 2
	;;
esac
SH
chmod +x "$data_home/checkout/scripts/lyona-update"

malformed_power_snapshot=$work/malformed-power-snapshot
mv "$data_home/checkout/scripts/dwm-settings-power" \
	"$data_home/checkout/scripts/dwm-settings-power.real"
cat >"$data_home/checkout/scripts/dwm-settings-power" <<'SH'
#!/bin/sh
set -eu
fixture=${DWM_SETTINGS_TEST_MALFORMED_POWER_SNAPSHOT:?}
if [ "${1:-}" = power-snapshot ] && [ -r "$fixture" ]; then
	case $(cat "$fixture") in
	protocol)
		printf 'power-protocol\t1\t\n'
		printf 'provider\tpower\tavailable\tuser-session\tMalformed protocol fixture\n'
		printf 'power-dpms\tavailable\tyes\t600\tuser-session\tValid owning row\n'
		;;
	records)
		printf 'power-protocol\t1\t0\n'
		printf 'provider\tpower\tavailable\tuser-session\tMalformed record fixture\n'
		printf 'power-dpms\tavailable\tyes\t1e2\tuser-session\tExponent timeout\n'
		printf 'power-lock\tavailable\tyes\t0x10\tno\tuser-session\tHex timeout\n'
		;;
	available | partial | restricted | unavailable | unsupported)
		printf 'power-protocol\t1\t0\n'
		printf 'provider\tpower\tavailable\tuser-session\tLock state fixture\n'
		printf 'power-dpms\tavailable\tyes\t600\tuser-session\tReadable peer\n'
		printf 'power-lock\t%s\tyes\t600\tyes\tuser-session\tUnverified fallback must not be displayed\n' "$(cat "$fixture")"
		;;
	battery)
		printf 'power-protocol\t1\t0\n'
		printf 'provider\tpower\tavailable\tuser-session\tExponent battery-rate fixture\n'
		printf 'power-battery\tavailable\tdischarging\t73\t4200\t0\t1E-7\tValid exponent rate\n'
		;;
	esac
	exit 0
fi
exec "$(dirname -- "$0")/dwm-settings-power.real" "$@"
SH
chmod +x "$data_home/checkout/scripts/dwm-settings-power"
cat >"$data_home/checkout/scripts/kitty" <<'EOF'
#!/bin/sh
exit 0
EOF
cat >"$data_home/checkout/scripts/ghostty" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$data_home/checkout/scripts/kitty" "$data_home/checkout/scripts/ghostty"

cat >"$data_home/checkout/scripts/dbus-monitor" <<'SH'
#!/bin/sh
trap 'exit 0' HUP INT TERM
printf 'signal\n'
while :; do
	sleep 1
done
SH
cat >"$data_home/checkout/scripts/light-locker" <<'SH'
#!/bin/sh
exit 0
SH
cat >"$data_home/checkout/scripts/nmcli" <<'SH'
#!/bin/sh
set -eu
while [ "$#" -gt 0 ]; do
	case $1 in
	--terse) shift ;;
	--escape) shift 2 ;;
	--separator | -f) shift 2 ;;
	*) break ;;
	esac
done
case $* in
'device status')
	printf 'lo:loopback:connected:lo\n'
	printf 'enp0s1:ethernet:connected:Wired fixture\n'
	;;
'connection show --active')
	printf 'Wired fixture:uuid-wired:802-3-ethernet:enp0s1\n'
	;;
'connection show')
	printf 'Wired fixture:uuid-wired:802-3-ethernet\n'
	;;
'device wifi list --rescan no') ;;
*) exit 2 ;;
esac
SH
cat >"$data_home/checkout/scripts/bluetoothctl" <<'SH'
#!/bin/sh
set -eu
case $* in
show)
	printf 'Controller 00:11:22:33:44:55\n'
	printf '\tPowered: yes\n'
	;;
'devices Connected') ;;
devices) ;;
*) exit 2 ;;
esac
SH
cat >"$data_home/checkout/scripts/busctl" <<'SH'
#!/bin/sh
set -eu
case $* in
'--user '*)
	PATH=/usr/bin:/bin exec busctl "$@"
	;;
'--system --json=short call org.bluez / org.freedesktop.DBus.ObjectManager GetManagedObjects')
	cat <<'JSON'
{"type":"a{oa{sa{sv}}}","data":[{"/org/bluez/hci0":{"org.bluez.Adapter1":{"Address":{"type":"s","data":"00:11:22:33:44:55"},"Alias":{"type":"s","data":"Test Adapter"},"Powered":{"type":"b","data":true},"Discovering":{"type":"b","data":false},"Pairable":{"type":"b","data":true}}}}]}
JSON
	;;
'--system monitor org.bluez')
	trap 'exit 0' HUP INT TERM
	printf 'signal\n'
	while :; do
		sleep 1
	done
	;;
*) exit 1 ;;
esac
SH
chmod +x "$data_home/checkout/scripts/dbus-monitor" \
	"$data_home/checkout/scripts/light-locker" \
	"$data_home/checkout/scripts/nmcli" \
	"$data_home/checkout/scripts/bluetoothctl" \
	"$data_home/checkout/scripts/busctl"

power_state=$work/power-state
mkdir -p "$power_state"
printf '1\n' >"$power_state/dpms-enabled"
printf '600\n' >"$power_state/dpms-timeout"
printf '600\n' >"$power_state/saver-timeout"
cat >"$data_home/checkout/scripts/xset" <<'SH'
#!/bin/sh
set -eu
state=${DWM_SETTINGS_TEST_POWER_STATE:?}
case ${1:-} in
q)
	enabled=$(cat "$state/dpms-enabled")
	timeout=$(cat "$state/dpms-timeout")
	saver_timeout=$(cat "$state/saver-timeout")
	[ "$enabled" = 1 ] && label=Enabled || label=Disabled
	cat <<EOF
Screen Saver:
  timeout:  $saver_timeout    cycle:  600
DPMS (Display Power Management Signaling):
  Standby: $timeout    Suspend: $timeout    Off: $timeout
  DPMS is $label
EOF
	;;
+dpms)
	[ "${DWM_SETTINGS_TEST_DELAY_POWER:-0}" != 1 ] || sleep 1
	printf '1\n' >"$state/dpms-enabled"
	;;
-dpms)
	[ "${DWM_SETTINGS_TEST_DELAY_POWER:-0}" != 1 ] || sleep 1
	printf '0\n' >"$state/dpms-enabled"
	;;
dpms)
	printf '%s\n' "$4" >"$state/dpms-timeout"
	;;
s)
	case ${2:-} in
	off) printf '0\n' >"$state/saver-timeout" ;;
	noblank) : ;;
	*) printf '%s\n' "$2" >"$state/saver-timeout" ;;
	esac
	;;
*) exit 2 ;;
esac
SH
chmod +x "$data_home/checkout/scripts/xset"

# Xvfb picks a free display, so this never lands on another test's server, and
# -noreset keeps the readiness xprop's exit from resetting it, and dropping
# dwm's connection, as dwm starts (#393).
Xvfb -displayfd 3 -noreset -screen 0 "$screen_geometry" -nolisten tcp -extension GLX \
	3>"$work/display" >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
xvfb_identity=$(capture_process_identity "$xvfb_pid")

i=0
while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
display_number=$(sed -n '1p' "$work/display")
case $display_number in
'' | *[!0-9]*) fail "Xvfb did not report a display: $(cat "$work/xvfb.log")" ;;
esac
display=:$display_number

i=0
while [ "$i" -lt 100 ]; do
	if DISPLAY=$display xprop -root >/dev/null 2>&1; then
		break
	fi
	i=$((i + 1))
	sleep 0.05
done
DISPLAY=$display xprop -root >/dev/null
# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
lyona_xvfb_match_screen "$display"

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime DWM_AUTOSTART_NO_INPUT_WATCH=1 \
	"$dwm_bin" >"$work/dwm.log" 2>&1 &
dwm_pid=$!
dwm_identity=$(capture_process_identity "$dwm_pid")

HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	gsettings set apps.light-locker lock-after-screensaver 5
HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	gsettings set apps.light-locker lock-on-suspend true

# Publish the runtime DPI state before Quickshell starts, matching
# autostart.sh's own ordering (dpi-apply-saved runs long before it starts
# Quickshell). shell.qml's dpiStateWatch FileView is bound to this path once,
# at startup; a path that does not exist yet when the watch is first bound is
# not reliably picked up later, so this has to land before the launch below.
DISPLAY=$display XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-display" dpi-apply-saved >/dev/null

env DISPLAY="$display" HOME="$home" XDG_CONFIG_HOME="$config_home" \
	XDG_DATA_HOME="$data_home" XDG_RUNTIME_DIR="$runtime" \
	QT_QPA_PLATFORMTHEME= \
	TMPDIR="$helper_tmp" \
	DWM_SETTINGS_TEST_POWER_STATE="$power_state" DWM_SETTINGS_TEST_DELAY_POWER=1 \
	DWM_SETTINGS_TEST_MALFORMED_POWER_SNAPSHOT="$malformed_power_snapshot" \
	DWM_SETTINGS_TEST_APPEARANCE_FAILURE="$appearance_failure_fixture" \
	DWM_SETTINGS_TEST_WALLPAPER_STATUS="$wallpaper_status_fixture" \
	DWM_SETTINGS_TEST_THEME_STATUS="$theme_status_fixture" \
	DWM_TEST_SYSTEM_RECORD="$update_provenance_system_record" DWM_TEST_SYSTEM_OWNER="$(id -u)" \
	DWM_TEST_USER_RECORD="$update_provenance_record" \
	QT_ENABLE_HIGHDPI_SCALING=0 QT_SCALE_FACTOR=1 \
	LYONA_SHELL_TEST_IPC=1 \
	PATH="$data_home/checkout/scripts:$dwm_bin_dir:$PATH" \
	quickshell --no-duplicate >"$work/quickshell.log" 2>&1 &
quickshell_pid=$!
quickshell_identity=$(capture_process_identity "$quickshell_pid")
test_stage='waiting for Quickshell IPC'

config=$config_home/quickshell/shell.qml
settings_power_watch_count() {
	watch_count=0
	for monitor_pid in $(pgrep -f '[d]bus-monitor --system.*org.freedesktop.UPower.*org.freedesktop.UPower.PowerProfiles.*org.freedesktop.login1' || true); do
		[ -r "/proc/$monitor_pid/status" ] || continue
		monitor_parent=$(awk '$1 == "PPid:" { print $2; exit }' "/proc/$monitor_pid/status")
		[ -n "$monitor_parent" ] && [ -r "/proc/$monitor_parent/cmdline" ] || continue
		monitor_command=$(tr '\0' ' ' <"/proc/$monitor_parent/cmdline")
		case $monitor_command in
		*"$data_home/checkout/scripts/dwm-settings-power power-watch"* | \
			*"$data_home/checkout/scripts/dwm-settings-power.real power-watch"*)
			watch_count=$((watch_count + 1))
			;;
		esac
	done
	printf '%s\n' "$watch_count"
}

settings_power_gsettings_watch_count() {
	watch_count=0
	for monitor_pid in $(pgrep -f '[g]settings monitor apps.light-locker' || true); do
		[ -r "/proc/$monitor_pid/status" ] || continue
		monitor_parent=$(awk '$1 == "PPid:" { print $2; exit }' "/proc/$monitor_pid/status")
		[ -n "$monitor_parent" ] && [ -r "/proc/$monitor_parent/cmdline" ] || continue
		monitor_command=$(tr '\0' ' ' <"/proc/$monitor_parent/cmdline")
		case $monitor_command in
		*"$data_home/checkout/scripts/dwm-settings-power power-watch"* | \
			*"$data_home/checkout/scripts/dwm-settings-power.real power-watch"*)
			watch_count=$((watch_count + 1))
			;;
		esac
	done
	printf '%s\n' "$watch_count"
}

settings_defaults_watch_count() {
	pgrep -af '[i]notifywait' 2>/dev/null |
		awk -v expected="$data_home/applications" '
			index($0, " -r ") && index($0, expected) { count++ }
			END { print count + 0 }
		'
}

settings_autostart_watch_count() {
	expected="$data_home/checkout/scripts/dwm-xdg-autostart watch"
	count=0
	for watch_pid in $(pgrep -f '[d]wm-xdg-autostart watch$' 2>/dev/null || true); do
		[ -r "/proc/$watch_pid/cmdline" ] || continue
		watch_command=$(tr '\0' ' ' <"/proc/$watch_pid/cmdline")
		case $watch_command in *"$expected"*) ;; *) continue ;; esac
		watch_parent=$(awk '$1 == "PPid:" { print $2; exit }' "/proc/$watch_pid/status" 2>/dev/null || true)
		if [ -n "$watch_parent" ] && [ -r "/proc/$watch_parent/cmdline" ]; then
			watch_parent_command=$(tr '\0' ' ' <"/proc/$watch_parent/cmdline")
			case $watch_parent_command in *"$expected"*) continue ;; esac
		fi
		count=$((count + 1))
	done
	printf '%s\n' "$count"
}

cpu_sample_seconds=${DWM_SETTINGS_POWER_CPU_SECONDS:-30}
case $cpu_sample_seconds in
'' | *[!0-9]*)
	printf 'Invalid power CPU sample duration: %s\n' "$cpu_sample_seconds" >&2
	exit 2
	;;
esac
if [ "$cpu_sample_seconds" -gt 0 ] && [ "$cpu_sample_seconds" -lt 30 ]; then
	printf 'Power CPU sample duration must be 0 or at least 30 seconds: %s\n' \
		"$cpu_sample_seconds" >&2
	exit 2
fi
i=0
while [ "$i" -lt 200 ]; do
	if DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings status >/dev/null 2>&1; then
		break
	fi
	i=$((i + 1))
	sleep 0.05
done
if ! DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings status >/dev/null 2>&1; then
	printf 'Quickshell Settings IPC did not become ready\n' >&2
	tail -60 "$work/quickshell.log" >&2
	exit 1
fi

# The logout and reboot keys call "power confirm ACTION" (Sync Sprint 16 R16-24):
# the running shell offers it. (What it does is checked in
# test-quickshell-session-actions.sh.)
power_ipc=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" show 2>&1) || :
case $power_ipc in
*'function confirm(action: string): void'*) ;;
*)
	printf 'the running shell does not offer power confirm:\n%s\n' "$power_ipc" >&2
	exit 1
	;;
esac

update_ipc() {
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest "$@"
}

# A login asks for a new release only after a delay, and only with
# check_on_login (#627, test-quickshell-update-progress-xvfb.sh), so the check
# is asked for here, once the installed version, which a login does read, is in.
i=0
while [ "$(update_ipc updateInstalledVersion)" != "$dwm_installed_version" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
test_stage='waiting for the installed version at login'
assert_equals "$dwm_installed_version" "$(update_ipc updateInstalledVersion)" 'installed version read at login'
update_ipc updateCheck >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	[ "$(update_ipc updateState)" = behind ] && break
	i=$((i + 1))
	sleep 0.05
done
test_stage='waiting for the update model to report behind'
[ "$(update_ipc updateState)" = behind ]
test_stage='checking update model installed/available versions'
assert_equals '2026.08.0' "$(update_ipc updateInstalledVersion)" 'installed version from the stub check response'
assert_equals '2026.09.0' "$(update_ipc updateAvailableVersion)" 'available version from the stub check response'
assert_equals 'true' "$(update_ipc updateConsistent)" 'consistent from the fixture provenance record'
assert_equals 'false' "$(update_ipc updateBusy)" 'idle before apply is triggered'

test_stage='driving apply through the stub and observing phase progression'
update_ipc updateApply 2026.09.0 >/dev/null
i=0
seen_phase=""
while [ "$i" -lt 100 ]; do
	phase=$(update_ipc updatePhase)
	case $phase in
	downloading | verifying | building | installing) seen_phase=$phase ;;
	esac
	[ "$(update_ipc updateBusy)" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ -z "$seen_phase" ]; then
	printf 'Update apply never reported a download/verify/build/install phase\n' >&2
	exit 1
fi
test_stage='waiting for the stub apply to reach a terminal outcome'
i=0
while [ "$i" -lt 100 ]; do
	[ "$(update_ipc updateBusy)" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
assert_equals 'false' "$(update_ipc updateBusy)" 'apply completed via the stub terminal status write'
assert_contains "$state_home/lyona/update.status" "$(printf 'outcome\tsucceeded\t')"

clock_ticks=$(getconf CLK_TCK)
baseline_cpu_percent=
if [ "$cpu_sample_seconds" -gt 0 ]; then
	before=$(awk '{ print $14 + $15 }' "/proc/$quickshell_pid/stat")
	sleep "$cpu_sample_seconds"
	after=$(awk '{ print $14 + $15 }' "/proc/$quickshell_pid/stat")
	baseline_cpu_percent=$(awk -v delta="$((after - before))" -v ticks="$clock_ticks" \
		-v seconds="$cpu_sample_seconds" 'BEGIN { printf "%.3f", (delta * 100) / (ticks * seconds) }')
fi

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings open >/dev/null
test_stage='validating display and input settings'

window=
i=0
while [ "$i" -lt 200 ]; do
	window=$(DISPLAY=$display xdotool search --onlyvisible --name '^dwm settings$' 2>/dev/null | head -1 || true)
	[ -n "$window" ] && break
	i=$((i + 1))
	sleep 0.05
done

if [ -z "$window" ]; then
	printf 'Settings window did not open\n' >&2
	tail -60 "$work/quickshell.log" >&2
	exit 1
fi

geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$window")
width=$(printf '%s\n' "$geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
height=$(printf '%s\n' "$geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
x=$(printf '%s\n' "$geometry" | awk -F= '$1 == "X" { print $2 }')
y=$(printf '%s\n' "$geometry" | awk -F= '$1 == "Y" { print $2 }')
# Right below the panel (not over it, so y is past it), to the screen's bottom.
if [ "$y" -le 0 ] || [ "$x" -lt 0 ] || [ "$width" != "$expected_window_width" ] ||
	[ $((y + height)) -ne "$screen_height" ]; then
	printf 'Settings is %sx%s at %s,%s, not %s wide from below the panel to the bottom\n' \
		"$width" "$height" "$x" "$y" "$expected_window_width" >&2
	exit 1
fi

i=0
while [ "$i" -lt 100 ]; do
	status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings status 2>/dev/null || true)
	[ "$status" = ready ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$status" = ready ]

i=0
while [ "$i" -lt 100 ]; do
	display_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest displayStatus 2>/dev/null || true)
	[ "$display_status" = ready ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$display_status" = ready ]
display_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest displayCount)
[ "$display_count" -ge 1 ]

display_dpi=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest displayDpi)
[ "$display_dpi" = 144 ]
display_dpi_source=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest displayDpiSource)
[ "$display_dpi_source" = saved ]

# DPI hot-reload gate: prove dwm-settings-display -> dpi.current ->
# dpiStateWatch -> Theme.applyDisplayDpi -> Theme.uiScale actually works end
# to end, not just that the helper discovered a DPI (asserted above). Every
# later change that resizes or recolours DPI-scaled geometry relies on this
# path; it is asserted here, on the unmodified tree, before any of them land.
# The dpi-apply-saved call that publishes dpi.current runs before Quickshell
# is started (see above), matching autostart.sh's own ordering -- Quickshell's
# FileView watch only reliably picks up a path that already exists when it is
# first bound, not one created out from under an already-running watch.
i=0
while [ "$i" -lt 100 ]; do
	theme_dpi=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeDisplayDpi 2>/dev/null || true)
	[ "$theme_dpi" = 144 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$theme_dpi" = 144 ]
ui_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeUiScale)
[ "$ui_scale" = 1.5000 ]

# Drive a live DPI change through the real helper (not a hand-written state
# file), matching how a resolution or display-settings change reaches the
# shell in production.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-display" dpi-set 192 >/dev/null

# dpiStateWatch coalesces file-change notifications, so poll rather than
# sleeping a fixed interval.
i=0
while [ "$i" -lt 100 ]; do
	ui_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeUiScale 2>/dev/null || true)
	[ "$ui_scale" != 1.5000 ] && break
	i=$((i + 1))
	sleep 0.05
done
theme_dpi=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeDisplayDpi)
[ "$theme_dpi" = 192 ]
[ "$ui_scale" = 2.0000 ]

# Restore, so nothing later in this file observes the previewed DPI.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-display" dpi-set 144 >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	ui_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeUiScale 2>/dev/null || true)
	[ "$ui_scale" = 1.5000 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$ui_scale" = 1.5000 ]

# The DPI hot-reload gate above is done with its assertions; drop back to the
# 96 DPI / 1.0 uiScale baseline that every hardcoded pixel offset later in
# this file (mouse clicks, window geometry) assumes. Nothing past this point
# exercises DPI scaling itself.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-display" dpi-reset >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	ui_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeUiScale 2>/dev/null || true)
	[ "$ui_scale" = 1.0000 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$ui_scale" = 1.0000 ]

# A theme change must still apply while a contrast override is active, and
# must not clear the override. This is the whole reason Theme.qml's
# paletteTextMuted split exists -- see 4294dc9:docs/SYNC-P5-CONTRAST-MOTION.md.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-accessibility-settings" set contrast high >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	high_contrast=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeHighContrast 2>/dev/null || true)
	[ "$high_contrast" = true ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$high_contrast" = true ]

before_text=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeColor text)

# Apply a theme with a demonstrably different palette and require that the
# palette moved, the override survived, and muted text stayed pinned to text.
XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-theme" apply dracula >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	after_text=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeColor text 2>/dev/null || true)
	[ -n "$after_text" ] && [ "$after_text" != "$before_text" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ -n "$after_text" ] && [ "$after_text" != "$before_text" ]

high_contrast=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeHighContrast)
[ "$high_contrast" = true ]
text_muted=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeColor textMuted)
[ "$text_muted" = "$after_text" ]

# With the override off, muted text must follow the theme again.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-accessibility-settings" set contrast standard >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	text_muted=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest themeColor textMuted 2>/dev/null || true)
	[ "$text_muted" != "$after_text" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$text_muted" != "$after_text" ]

# Restore, so nothing later in this file observes the previewed theme or override.
XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-accessibility-settings" reset >/dev/null
XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-theme" apply nord >/dev/null

section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = displays ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = audio ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select input >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	input_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputStatus 2>/dev/null || true)
	[ "$input_status" = ready ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$input_status" = ready ]
input_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputCount)
[ "$input_count" -ge 1 ]

# XKB accessibility preview, revert, keep/persist, live apply-saved, and
# reset -- end to end through the real dwm-settings-input helper, not a
# hand-written state file. See docs (Phase 7, done -- CHANGELOG.md).
xkb_sticky_value() {
	sticky_state=$(DISPLAY=$display LC_ALL=C "$repo/scripts/dwm-xkbset" q |
		awk -F ' = ' '$1 == "Sticky-Keys" { print $2 }')
	case $sticky_state in On) printf '1\n' ;; Off) printf '0\n' ;; *) return 1 ;; esac
}

sticky_baseline=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputAccessibilityValue sticky-keys)
case $sticky_baseline in
0)
	sticky_preview=true
	sticky_expected=1
	;;
1)
	sticky_preview=false
	sticky_expected=0
	;;
*)
	printf 'Missing sticky-keys setting: %s\n' "$sticky_baseline" >&2
	exit 1
	;;
esac
sticky_record=$(printf 'accessx\tsticky-keys\t%s\t%s' "$sticky_expected" "$sticky_baseline")

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest \
	inputAccessibilityPreview sticky-keys "$sticky_preview" >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	preview_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewState)
	sticky_live=$(xkb_sticky_value 2>/dev/null || true)
	[ "$preview_state" = input ] && [ "$sticky_live" = "$sticky_expected" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$preview_state" = input ]
[ "$sticky_live" = "$sticky_expected" ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewAction revert >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	preview_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewState)
	sticky_value=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputAccessibilityValue sticky-keys)
	sticky_live=$(xkb_sticky_value 2>/dev/null || true)
	[ -z "$preview_state" ] && [ "$sticky_value" = "$sticky_baseline" ] &&
		[ "$sticky_live" = "$sticky_baseline" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ -z "$preview_state" ]
[ "$sticky_value" = "$sticky_baseline" ]
[ "$sticky_live" = "$sticky_baseline" ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest \
	inputAccessibilityPreview sticky-keys "$sticky_preview" >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	preview_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewState)
	sticky_live=$(xkb_sticky_value 2>/dev/null || true)
	[ "$preview_state" = input ] && [ "$sticky_live" = "$sticky_expected" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$preview_state" = input ]
[ "$sticky_live" = "$sticky_expected" ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewAction keep >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	grep -Fqx "$sticky_record" "$config_home/lyona/input-settings.conf" 2>/dev/null && break
	i=$((i + 1))
	sleep 0.05
done
grep -Fqx "$sticky_record" "$config_home/lyona/input-settings.conf"
i=0
while [ "$i" -lt 100 ]; do
	preview_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputPreviewState)
	sticky_value=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputAccessibilityValue sticky-keys)
	[ -z "$preview_state" ] && [ "$sticky_value" = "$sticky_expected" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ -z "$preview_state" ]
[ "$sticky_value" = "$sticky_expected" ]

# apply-saved must actually re-drive dwm-xkbset with the persisted value, not
# just trust that the live state already matches.
if [ "$sticky_baseline" = 1 ]; then DISPLAY=$display "$repo/scripts/dwm-xkbset" st; else DISPLAY=$display "$repo/scripts/dwm-xkbset" -st; fi
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_RUNTIME_DIR=$runtime \
	"$data_home/checkout/scripts/dwm-settings-input" apply-saved
sticky_live=$(xkb_sticky_value)
[ "$sticky_live" = "$sticky_expected" ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputAccessibilityReset sticky-keys >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	sticky_value=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest inputAccessibilityValue sticky-keys)
	sticky_live=$(xkb_sticky_value 2>/dev/null || true)
	[ "$sticky_value" = "$sticky_baseline" ] && [ "$sticky_live" = "$sticky_baseline" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$sticky_value" = "$sticky_baseline" ]
[ "$sticky_live" = "$sticky_baseline" ]
if [ -f "$config_home/lyona/input-settings.conf" ] &&
	grep -Fq "$(printf 'accessx\tsticky-keys\t')" "$config_home/lyona/input-settings.conf"; then
	printf 'XKB accessibility reset retained a persisted override\n' >&2
	exit 1
fi

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null

DISPLAY=$display xdotool windowactivate --sync "$window"
DISPLAY=$display xdotool key Down
test_stage='waiting for keyboard navigation to Power'
i=0
while [ "$i" -lt 100 ]; do
	section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection \
		2>/dev/null || true)
	[ "$section" = power ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$section" = power ]
test_stage='validating power settings'

i=0
while [ "$i" -lt 100 ]; do
	power_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerProviderStatus 2>/dev/null || true)
	[ "$power_status" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$power_status" = available ]
power_dpms_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsStatus)
case $power_dpms_status in
available | partial | restricted | unavailable) ;;
*)
	printf 'Power DPMS IPC returned invalid state: %s\n' "$power_dpms_status" >&2
	exit 1
	;;
esac

i=0
while [ "$i" -lt 100 ]; do
	power_watch_count=$(settings_power_watch_count)
	[ "$power_watch_count" -eq 1 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$power_watch_count" -eq 1 ]
i=0
while [ "$i" -lt 100 ]; do
	power_gsettings_watch_count=$(settings_power_gsettings_watch_count)
	[ "$power_gsettings_watch_count" -eq 1 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$power_gsettings_watch_count" -eq 1 ]

power_lock_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockEnabled)
[ "$power_lock_enabled" = true ]
HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	gsettings set apps.light-locker lock-after-screensaver 0
i=0
while [ "$i" -lt 100 ]; do
	power_lock_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockEnabled 2>/dev/null || true)
	[ "$power_lock_enabled" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$power_lock_enabled" = false ]
HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	gsettings set apps.light-locker lock-after-screensaver 5
i=0
while [ "$i" -lt 100 ]; do
	power_lock_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockEnabled 2>/dev/null || true)
	[ "$power_lock_enabled" = true ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$power_lock_enabled" = true ]

power_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsEnabled)
[ "$power_enabled" = true ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerSetDpms false >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	power_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerBusy 2>/dev/null || true)
	[ "$power_busy" = true ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_busy" = true ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings close >/dev/null
sleep 0.1
if ! pgrep -af '[d]wm-settings-power([.]real)? power-dpms off$' |
	grep -F "$data_home/checkout/scripts/dwm-settings-power" >/dev/null; then
	printf 'Power mutation did not survive Settings closure\n' >&2
	exit 1
fi
i=0
while [ "$i" -lt 200 ]; do
	power_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerBusy 2>/dev/null || true)
	[ "$power_busy" = false ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_busy" = false ]
[ "$(cat "$power_state/dpms-enabled")" = 0 ]
power_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerMessage)
[ "$power_message" = 'Power setting updated' ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings open >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
power_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerMessage)
[ "$power_message" = 'Power setting updated' ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerSetDpms true >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	power_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerBusy 2>/dev/null || true)
	[ "$power_busy" = false ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_busy" = false ]
[ "$(cat "$power_state/dpms-enabled")" = 1 ]

printf 'protocol\n' >"$malformed_power_snapshot"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	power_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerProviderStatus 2>/dev/null || true)
	[ "$power_status" = unavailable ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_status" = unavailable ]

printf 'records\n' >"$malformed_power_snapshot"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	power_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerProviderStatus 2>/dev/null || true)
	power_dpms_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsStatus 2>/dev/null || true)
	power_lock_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockStatus 2>/dev/null || true)
	[ "$power_status" = available ] && [ "$power_dpms_status" = unavailable ] &&
		[ "$power_lock_status" = unavailable ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_status" = available ]
[ "$power_dpms_status" = unavailable ]
[ "$power_lock_status" = unavailable ]
power_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsEnabled)
power_timeout=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsTimeout)
[ "$power_enabled" = false ]
[ "$power_timeout" -eq 0 ]

for lock_record_status in available partial unavailable restricted unsupported; do
	printf '%s\n' "$lock_record_status" >"$malformed_power_snapshot"
	expected_lock_status=$lock_record_status
	# Unsupported is not a Power protocol state and must fail to unavailable.
	[ "$lock_record_status" != unsupported ] || expected_lock_status=unavailable
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
	DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
	i=0
	while [ "$i" -lt 100 ]; do
		power_lock_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
			XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockStatus 2>/dev/null || true)
		[ "$power_lock_status" = "$expected_lock_status" ] && break
		i=$((i + 1))
		sleep 0.02
	done
	[ "$power_lock_status" = "$expected_lock_status" ]
	power_lock_enabled=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockEnabled)
	power_lock_timeout=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerLockTimeout)
	if [ "$expected_lock_status" = available ]; then
		[ "$power_lock_enabled" = true ] && [ "$power_lock_timeout" -eq 600 ]
	else
		[ "$power_lock_enabled" = false ] && [ "$power_lock_timeout" -eq 0 ]
	fi
done

printf 'battery\n' >"$malformed_power_snapshot"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	power_battery_available=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerBatteryAvailable 2>/dev/null || true)
	power_battery_percent=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerBatteryPercent 2>/dev/null || true)
	[ "$power_battery_available" = true ] && [ "$power_battery_percent" = 73 ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_battery_available" = true ]
[ "$power_battery_percent" = 73 ]

rm -f "$malformed_power_snapshot"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select power >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	power_dpms_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest powerDpmsStatus 2>/dev/null || true)
	[ "$power_dpms_status" = available ] && break
	i=$((i + 1))
	sleep 0.02
done
[ "$power_dpms_status" = available ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select defaults >/dev/null
test_stage='validating defaults and autostart settings'
i=0
while [ "$i" -lt 200 ]; do
	defaults_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsProviderStatus 2>/dev/null || true)
	defaults_role_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleCount 2>/dev/null || true)
	autostart_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartProviderStatus 2>/dev/null || true)
	case $defaults_status:$autostart_status:$defaults_role_count in
	available:ready:3 | available:degraded:3 | partial:ready:3 | partial:degraded:3) break ;;
	esac
	i=$((i + 1))
	sleep 0.05
done
test_stage="validating defaults and autostart settings: providers ready (defaults $defaults_status, $defaults_role_count roles, autostart $autostart_status)"
case $defaults_status in available | partial) : ;; *) exit 1 ;; esac
[ "$defaults_role_count" -eq 3 ]
case $autostart_status in ready | degraded) : ;; *) exit 1 ;; esac
test_stage='validating defaults and autostart settings: one application-directory watcher'
[ "$(settings_defaults_watch_count)" -eq 1 ]
test_stage='validating defaults and autostart settings: one autostart watcher'
[ "$(settings_autostart_watch_count)" -eq 1 ]
test_stage='validating defaults and autostart settings: an autostart ID with a plus sign'
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest \
	autostartEntryName vendor-app+variant.desktop)" = 'Plus ID Autostart Fixture' ]

test_stage='validating defaults and autostart settings: an external autostart file change'
sed -i 's/Name=dwm Test Autostart/Name=dwm Test Autostart Changed/' \
	"$config_home/autostart/dwm-test-autostart.desktop"
i=0
while [ "$i" -lt 200 ]; do
	autostart_name=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryName dwm-test-autostart.desktop 2>/dev/null || true)
	[ "$autostart_name" = 'dwm Test Autostart Changed' ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$autostart_name" = 'dwm Test Autostart Changed' ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryOrigin dwm-test-autostart.desktop)" = user-only ]

test_stage='validating defaults and autostart settings: an external terminal change in hotkeys.toml'
# The seeded default leaves the choice to dwm-terminal (#552), which would
# ask this machine's GPU: named terminals keep the test the same everywhere.
grep -Fqx 'terminal = "dwm-terminal"' "$config_home/lyona/hotkeys.toml"
sed -i 's/terminal = "dwm-terminal"/terminal = "kitty"/' "$config_home/lyona/hotkeys.toml"
i=0
while [ "$i" -lt 200 ]; do
	terminal_id=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleDesktopId terminal 2>/dev/null || true)
	[ "$terminal_id" = kitty.desktop ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$terminal_id" = kitty.desktop ]
sed -i 's/terminal = "kitty"/terminal = "ghostty"/' "$config_home/lyona/hotkeys.toml"
i=0
while [ "$i" -lt 200 ]; do
	terminal_id=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleDesktopId terminal 2>/dev/null || true)
	[ "$terminal_id" = com.mitchellh.ghostty.desktop ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$terminal_id" = com.mitchellh.ghostty.desktop ]

test_stage='validating defaults and autostart settings: searching autostart entries'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSetSearch picom >/dev/null
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartFilteredCount)" -eq 1 ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSetSearch '' >/dev/null

test_stage='validating defaults and autostart settings: setting the terminal role'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsSetRole terminal kitty.desktop >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	defaults_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsBusy 2>/dev/null || true)
	terminal_id=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleDesktopId terminal 2>/dev/null || true)
	[ "$defaults_busy" = false ] && [ "$terminal_id" = kitty.desktop ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$defaults_busy" = false ]
[ "$terminal_id" = kitty.desktop ]
grep -Fqx 'terminal = "kitty"' "$config_home/lyona/hotkeys.toml"

test_stage='validating defaults and autostart settings: resetting the terminal role'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsResetRole terminal >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	defaults_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsBusy 2>/dev/null || true)
	terminal_id=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleDesktopId terminal 2>/dev/null || true)
	[ "$defaults_busy" = false ] && [ "$terminal_id" = com.mitchellh.ghostty.desktop ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$defaults_busy" = false ]
[ "$terminal_id" = com.mitchellh.ghostty.desktop ]
grep -Fqx 'terminal = "ghostty"' "$config_home/lyona/hotkeys.toml"

test_stage='validating defaults and autostart settings: a failed default-application change'
defaults_helper=$data_home/checkout/scripts/dwm-default-apps
mv "$defaults_helper" "$defaults_helper.real"
cat >"$defaults_helper" <<'EOF'
#!/bin/sh
case ${1:-} in
snapshot | watch) exec "$0.real" "$@" ;;
set-role)
	printf 'defaults-result\t1\t0\tset-role\t%s\t%s\tok\n' "$2" "$3"
	exit 1
	;;
*) exec "$0.real" "$@" ;;
esac
EOF
chmod +x "$defaults_helper"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsSetRole terminal kitty.desktop >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	defaults_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsBusy 2>/dev/null || true)
	[ "$defaults_busy" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$defaults_busy" = false ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsMessage)" = \
	'Defaults helper did not confirm the requested change' ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest defaultsRoleDesktopId terminal)" = \
	com.mitchellh.ghostty.desktop ]
rm "$defaults_helper"
mv "$defaults_helper.real" "$defaults_helper"

test_stage='validating defaults and autostart settings: disabling an autostart entry'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSet dwm-test-autostart.desktop false >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	autostart_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartBusy 2>/dev/null || true)
	autostart_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryState dwm-test-autostart.desktop 2>/dev/null || true)
	[ "$autostart_busy" = false ] && [ "$autostart_state" = disabled ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$autostart_busy" = false ]
[ "$autostart_state" = disabled ]
grep -Eq '^NotShowIn=.*X-DWM' "$config_home/autostart/dwm-test-autostart.desktop"

test_stage='validating defaults and autostart settings: enabling an autostart entry'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSet dwm-test-autostart.desktop true >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	autostart_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartBusy 2>/dev/null || true)
	autostart_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryState dwm-test-autostart.desktop 2>/dev/null || true)
	[ "$autostart_busy" = false ] && [ "$autostart_state" = enabled ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$autostart_busy" = false ]
[ "$autostart_state" = enabled ]
if grep -Eq '^NotShowIn=.*X-DWM' "$config_home/autostart/dwm-test-autostart.desktop"; then
	printf 'Autostart enable retained the dwm exclusion\n' >&2
	exit 1
fi

test_stage='validating defaults and autostart settings: a failed autostart change'
autostart_helper=$data_home/checkout/scripts/dwm-xdg-autostart
mv "$autostart_helper" "$autostart_helper.real"
cat >"$autostart_helper" <<'EOF'
#!/bin/sh
case ${1:-} in
snapshot | watch) exec "$0.real" "$@" ;;
set)
	printf 'autostart-protocol\t1\t0\n'
	printf 'action\tsuccess\tset\t%s\t%s\t%064d\t\tfixture\n' "$2" "$3" 0
	exit 1
	;;
*) exec "$0.real" "$@" ;;
esac
EOF
chmod +x "$autostart_helper"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSet dwm-test-autostart.desktop false >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	autostart_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartBusy 2>/dev/null || true)
	[ "$autostart_busy" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$autostart_busy" = false ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartMessage)" = \
	'Autostart helper did not confirm the requested change' ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryState dwm-test-autostart.desktop)" = \
	enabled ]
rm "$autostart_helper"
mv "$autostart_helper.real" "$autostart_helper"

test_stage='validating defaults and autostart settings: autostart search, sort and filters'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSet picom.desktop false >/dev/null
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartConfirming)" = true ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryState picom.desktop)" = enabled ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartCancel >/dev/null
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartConfirming)" = false ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartSet picom.desktop false >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartConfirm >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	autostart_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartBusy 2>/dev/null || true)
	autostart_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest autostartEntryState picom.desktop 2>/dev/null || true)
	[ "$autostart_busy" = false ] && [ "$autostart_state" = disabled ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$autostart_busy" = false ]
[ "$autostart_state" = disabled ]

test_stage='validating defaults and autostart settings: leaving the page stops their watchers'
DISPLAY=$display xdotool windowactivate --sync "$window"

DISPLAY=$display xdotool mousemove --window "$window" 120 210 click 1
section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = displays ]
i=0
while [ "$i" -lt 100 ]; do
	[ "$(settings_defaults_watch_count)" -eq 0 ] &&
		[ "$(settings_autostart_watch_count)" -eq 0 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$(settings_defaults_watch_count)" -eq 0 ]
[ "$(settings_autostart_watch_count)" -eq 0 ]
i=0
while [ "$i" -lt 100 ]; do
	if ! pgrep -af '[d]wm-settings-power([.]real)? (power-snapshot|power-watch)$' |
		grep -F "$data_home/checkout/scripts/dwm-settings-power" >/dev/null; then
		break
	fi
	i=$((i + 1))
	sleep 0.05
done
if pgrep -af '[d]wm-settings-power([.]real)? (power-snapshot|power-watch)$' |
	grep -F "$data_home/checkout/scripts/dwm-settings-power" >/dev/null; then
	printf 'Settings-owned power work remained active after leaving Power\n' >&2
	exit 1
fi
[ "$(settings_power_gsettings_watch_count)" -eq 0 ]

DISPLAY=$display xdotool windowactivate --sync "$window"
DISPLAY=$display xdotool type --delay 20 network
test_stage='validating network and Bluetooth settings'
section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = network ]

i=0
while [ "$i" -lt 100 ]; do
	network_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest networkProviderStatus 2>/dev/null || true)
	[ "$network_status" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$network_status" = available ]
network_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest networkDeviceCount)
[ "$network_count" -ge 1 ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select bluetooth >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	bluetooth_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest bluetoothProviderStatus 2>/dev/null || true)
	[ "$bluetooth_status" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$bluetooth_status" = available ]

rm -f -- "$runtime/dwm-settings-wallpaper/exchange-support"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	case $appearance_status in
	available | partial) break ;;
	esac
	i=$((i + 1))
	sleep 0.05
done
case $appearance_status in
available | partial) ;;
*)
	appearance_detail=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderDetail 2>/dev/null || true)
	printf 'Appearance provider did not become readable: %s (%s)\n' \
		"$appearance_status" "$appearance_detail" >&2
	HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		DWM_SETTINGS_TEST_APPEARANCE_FAILURE="$appearance_failure_fixture" \
		"$data_home/checkout/scripts/dwm-settings-appearance" snapshot >&2 || true
	exit 1
	;;
esac
wallpaper_reset_ready=false
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_reset_ready=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperResetReady 2>/dev/null || true)
	[ "$wallpaper_reset_ready" = true ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_reset_ready" != true ] ||
	[ ! -f "$runtime/dwm-settings-wallpaper/exchange-support" ]; then
	printf 'Appearance pane did not prime wallpaper readiness after live shell startup: %s\n' \
		"$wallpaper_reset_ready" >&2
	exit 1
fi
appearance_theme=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme)
appearance_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount)
appearance_application=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceApplicationState)
appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState)
appearance_recovery=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceRecoveryState)
[ "$appearance_theme" = nord ]
[ "$appearance_count" -eq 15 ]
[ "$appearance_application" = partial ]
[ "$appearance_preview" = none ]
[ "$appearance_recovery" = none ]

test_stage='validating font Settings lifecycle and event-driven shell updates'
font_mutation_ready=false
i=0
while [ "$i" -lt 100 ]; do
	font_mutation_ready=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontMutationReady 2>/dev/null || true)
	[ "$font_mutation_ready" = true ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_mutation_ready" != true ]; then
	printf 'Font mutation readiness did not become available: %s\n' "$font_mutation_ready" >&2
	exit 1
fi
font_candidates=$work/font-candidates
HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	fc-list ':charset=20-7e' --format '%{family[0]}\n' | awk 'NF && !seen[$0]++' >"$font_candidates"
test_font=
while IFS= read -r candidate; do
	resolved=$(HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		fc-match --format '%{family[0]}\n' "$candidate:charset=20-7e" 2>/dev/null || true)
	if [ "$resolved" = "$candidate" ]; then
		test_font=$candidate
		break
	fi
	case $candidate:$resolved in
	'MesloLGS Nerd Font Mono:MesloLGS Nerd Font' | \
		'MesloLGS Nerd Font Mono:MesloLGS NF' | \
		'MesloLGS Nerd Font:MesloLGS Nerd Font Mono' | \
		'MesloLGS Nerd Font:MesloLGS NF' | \
		'MesloLGS NF:MesloLGS Nerd Font Mono' | \
		'MesloLGS NF:MesloLGS Nerd Font')
		test_font=$candidate
		break
		;;
	esac
done <"$font_candidates"
[ -n "$test_font" ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime "$data_home/checkout/scripts/dwm-settings-font" \
	apply "$test_font" 1.25 >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	font_family=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontFamily 2>/dev/null || true)
	font_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontScale 2>/dev/null || true)
	[ "$font_family" = "$test_font" ] && [ "$font_scale" = 1.25 ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_family" != "$test_font" ] || [ "$font_scale" != 1.25 ]; then
	printf 'Font apply did not reach the shell: %s / %s (expected %s / 1.25)\n' \
		"$font_family" "$font_scale" "$test_font" >&2
	exit 1
fi

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime "$data_home/checkout/scripts/dwm-settings-font" \
	preview nested-font 60 "$test_font" 1.50 >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	font_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontPreviewState 2>/dev/null || true)
	font_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontScale 2>/dev/null || true)
	[ "$font_preview" = active ] && [ "$font_scale" = 1.50 ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_preview" != active ] || [ "$font_scale" != 1.50 ]; then
	printf 'Font preview did not reach the shell: %s / %s\n' "$font_preview" "$font_scale" >&2
	exit 1
fi
font_remaining_before=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontPreviewRemaining)
[ "$font_remaining_before" -gt 0 ]
# The countdown is a 1 s Qt timer (a coarse one, up to 5% late), and the
# reads are not in step with it: a read 1 s after the last saw the same value
# once under load (the #447 deep dive). Wait for the tick, up to 3 s.
i=0
while [ "$i" -lt 60 ]; do
	font_remaining_after=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontPreviewRemaining)
	[ "$font_remaining_after" -lt "$font_remaining_before" ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_remaining_after" -ge "$font_remaining_before" ]; then
	printf 'Font preview countdown did not advance: %s -> %s\n' \
		"$font_remaining_before" "$font_remaining_after" >&2
	exit 1
fi

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime "$data_home/checkout/scripts/dwm-settings-font" revert nested-font >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	font_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontPreviewState 2>/dev/null || true)
	font_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontScale 2>/dev/null || true)
	[ "$font_preview" = none ] && [ "$font_scale" = 1.25 ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_preview" != none ] || [ "$font_scale" != 1.25 ]; then
	printf 'Font preview revert did not converge: %s / %s\n' "$font_preview" "$font_scale" >&2
	exit 1
fi

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime "$data_home/checkout/scripts/dwm-settings-font" reset >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	font_scale=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontScale 2>/dev/null || true)
	[ "$font_scale" = 1.00 ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_scale" != 1.00 ]; then
	printf 'Font reset did not restore the managed scale: %s\n' "$font_scale" >&2
	exit 1
fi
# The isolated nested HOME does not inherit user-installed Meslo fonts. Keep
# the fixture on an exact system family after proving reset, so later aggregate
# appearance assertions isolate the state they are intended to test.
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime "$data_home/checkout/scripts/dwm-settings-font" \
	apply "$test_font" 1.00 >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	font_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceFontState 2>/dev/null || true)
	[ "$font_state" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$font_state" != available ]; then
	printf 'Nested font fixture did not return to an available family: %s\n' "$font_state" >&2
	exit 1
fi

test_stage='validating wallpaper Settings lifecycle and recovery'
test_wallpaper=$home/Pictures/backgrounds/test-wallpaper.png
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime DWM_APPEARANCE_WALLPAPER_DIR=$home/Pictures/backgrounds \
	"$data_home/checkout/scripts/dwm-settings-wallpaper" apply "$test_wallpaper" max >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperState 2>/dev/null || true)
	wallpaper_path=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPath 2>/dev/null || true)
	wallpaper_fit=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperFit 2>/dev/null || true)
	[ "$wallpaper_state" = available ] && [ "$wallpaper_path" = "$test_wallpaper" ] &&
		[ "$wallpaper_fit" = max ] && break
	i=$((i + 1))
	sleep 0.05
done
# Said out loud: these failed once under full-suite load with no word of which.
# A second time (#444), Settings still had the state from before the apply:
# the status read it owed was never made. What it was doing then is printed,
# and the whole shell log (cleanup prints only its tail).
if [ "$wallpaper_state" != available ] || [ "$wallpaper_path" != "$test_wallpaper" ] ||
	[ "$wallpaper_fit" != max ]; then
	printf 'Wallpaper apply not reflected in Settings: state=%s path=%s fit=%s\n' \
		"$wallpaper_state" "$wallpaper_path" "$wallpaper_fit" >&2
	for diagnostic in appearanceInventoryWatchState appearanceInventoryProviderState \
		appearanceWallpaperProviderState appearanceWallpaperProviderDetail \
		appearanceWallpaperMutationState appearanceWallpaperStatusBusy \
		appearanceWallpaperDetail appearanceMutationReady; do
		printf '  %s=%s\n' "$diagnostic" "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home \
			XDG_DATA_HOME=$data_home XDG_RUNTIME_DIR=$runtime \
			quickshell ipc --path "$config" call settingsTest "$diagnostic" 2>&1 || true)" >&2
	done
	printf '  wallpaper.conf: %s\n' "$(cat "$config_home/lyona/wallpaper.conf" 2>&1 || true)" >&2
	printf -- '--- quickshell.log (whole) ---\n' >&2
	cat "$work/quickshell.log" >&2
	printf -- '--- end of quickshell.log ---\n' >&2
	exit 1
fi

wallpaper_preview_timeout=60
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime DWM_APPEARANCE_WALLPAPER_DIR=$home/Pictures/backgrounds \
	"$data_home/checkout/scripts/dwm-settings-wallpaper" \
	preview nested-wallpaper "$wallpaper_preview_timeout" "$test_wallpaper" center >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewState 2>/dev/null || true)
	[ "$wallpaper_preview" = active ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$wallpaper_preview" = active ] || {
	printf 'Wallpaper preview not reported active: %s\n' "$wallpaper_preview" >&2
	exit 1
}
wallpaper_remaining_before=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewRemaining)
[ "$wallpaper_remaining_before" -gt 0 ] || {
	printf 'Wallpaper preview has no time left: %s\n' "$wallpaper_remaining_before" >&2
	exit 1
}
wallpaper_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage)
case $wallpaper_message in
"Wallpaper preview active; keep it within "*" seconds or it will revert") ;;
*)
	printf 'External wallpaper preview message omitted its live deadline: %s\n' \
		"$wallpaper_message" >&2
	exit 1
	;;
esac
wallpaper_message_remaining=${wallpaper_message#*within }
wallpaper_message_remaining=${wallpaper_message_remaining%% seconds*}
# As for the font preview: wait for the countdown's tick, up to 3 s.
i=0
while [ "$i" -lt 60 ]; do
	wallpaper_remaining_after=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewRemaining)
	[ "$wallpaper_remaining_after" -lt "$wallpaper_remaining_before" ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$wallpaper_remaining_after" -lt "$wallpaper_remaining_before" ] || {
	printf 'Wallpaper preview deadline did not count down: %s -> %s\n' \
		"$wallpaper_remaining_before" "$wallpaper_remaining_after" >&2
	exit 1
}
case $wallpaper_message_remaining in
'' | *[!0-9]*)
	printf 'External wallpaper preview message reported an invalid deadline: %s\n' \
		"$wallpaper_message" >&2
	exit 1
	;;
esac
if [ "$wallpaper_message_remaining" -lt "$wallpaper_remaining_before" ] ||
	[ "$wallpaper_message_remaining" -gt "$wallpaper_preview_timeout" ]; then
	printf 'External wallpaper preview message did not match the live deadline: %s (%s -> %s)\n' \
		"$wallpaper_message" "$wallpaper_remaining_before" "$wallpaper_remaining_after" >&2
	exit 1
fi

test_stage='validating wallpaper watchdog reconciliation'
wallpaper_preview_meta=$state_home/lyona/appearance/wallpaper/nested-wallpaper.meta
# The preview-active checks above only observe Quickshell's own in-memory
# state; the watchdog helper writes this metadata file as a separate,
# asynchronous step that can still be in flight, so this polls rather than
# reading it once.
wallpaper_watchdog_identity=
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_watchdog_identity=$(awk -F= '
		$1 == "pid" { pid = $2 }
		$1 == "pid_start" { start = $2 }
		END { if (pid != "" && start != "") print pid ":" start }
	' "$wallpaper_preview_meta" 2>/dev/null || true)
	[ -n "$wallpaper_watchdog_identity" ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ -z "$wallpaper_watchdog_identity" ]; then
	printf 'Wallpaper watchdog metadata omitted process identity: %s\n' \
		"$wallpaper_preview_meta" >&2
	exit 1
fi
wallpaper_watchdog_pid=${wallpaper_watchdog_identity%%:*}
if process_identity_alive "$wallpaper_watchdog_identity"; then
	kill -TERM "$wallpaper_watchdog_pid" 2>/dev/null || true
fi
i=0
while [ "$i" -lt 100 ]; do
	! process_identity_alive "$wallpaper_watchdog_identity" && break
	i=$((i + 1))
	sleep 0.05
done
if process_identity_alive "$wallpaper_watchdog_identity"; then
	printf 'Wallpaper watchdog remained active after SIGTERM: %s\n' \
		"$wallpaper_watchdog_identity" >&2
	exit 1
fi
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	wallpaper_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewState 2>/dev/null || true)
	wallpaper_status_busy=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperStatusBusy 2>/dev/null || true)
	[ "$wallpaper_preview" = failed ] && [ "$wallpaper_status_busy" = false ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_preview" != failed ] || [ "$wallpaper_status_busy" != false ]; then
	printf 'Wallpaper watchdog state did not converge: %s / busy=%s\n' \
		"$wallpaper_preview" "$wallpaper_status_busy" >&2
	exit 1
fi
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperReconcile >/dev/null
i=0
# Reconciliation is a queued retry (it waits out any in-flight background
# status poll before re-firing), and each retry attempt is itself a fresh
# process spawn plus a watchdog rearm; under contended CI runners that chain
# has been observed to take well past 5s, so this poll gets more headroom
# than the simpler single-round-trip waits elsewhere in this file.
while [ "$i" -lt 300 ]; do
	wallpaper_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewState 2>/dev/null || true)
	[ "$wallpaper_preview" = active ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_preview" != active ]; then
	printf 'Wallpaper preview did not become active after reconcile: state=%s message=%s busy=%s\n' \
		"$wallpaper_preview" \
		"$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
			XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage 2>&1)" \
		"$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
			XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperStatusBusy 2>&1)" >&2
	exit 1
fi
wallpaper_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage)
if [ "$wallpaper_message" != 'Wallpaper preview recovery reconciled' ]; then
	printf 'Unexpected wallpaper reconcile message: %s\n' "$wallpaper_message" >&2
	exit 1
fi

test_stage='validating wallpaper status failure preservation'
: >"$wallpaper_status_fixture"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperState 2>/dev/null || true)
	wallpaper_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewState 2>/dev/null || true)
	[ "$wallpaper_state" = unavailable ] && [ "$wallpaper_preview" = active ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_state" != unavailable ] || [ "$wallpaper_preview" != active ]; then
	printf 'Wallpaper status failure did not preserve preview: %s / %s\n' \
		"$wallpaper_state" "$wallpaper_preview" >&2
	exit 1
fi
rm -f "$wallpaper_status_fixture"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperState 2>/dev/null || true)
	[ "$wallpaper_state" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_state" != available ]; then
	printf 'Wallpaper status did not recover after fixture removal: %s\n' "$wallpaper_state" >&2
	exit 1
fi
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime DWM_APPEARANCE_WALLPAPER_DIR=$home/Pictures/backgrounds \
	"$data_home/checkout/scripts/dwm-settings-wallpaper" revert nested-wallpaper >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	wallpaper_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperPreviewState 2>/dev/null || true)
	[ "$wallpaper_preview" = none ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$wallpaper_preview" != none ]; then
	printf 'Wallpaper preview did not clear after revert: %s\n' "$wallpaper_preview" >&2
	exit 1
fi

test_stage='validating wallpaper missing-file recovery'
rm -f "$test_wallpaper"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	wallpaper_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperState 2>/dev/null || true)
	[ "$wallpaper_state" = partial ] && break
	i=$((i + 1))
	sleep 0.05
done
wallpaper_mutation_detail=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperMutationDetail)
wallpaper_reset_ready=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceWallpaperResetReady)
if [ "$wallpaper_state" != partial ] ||
	[ "$wallpaper_mutation_detail" != 'Wallpaper changes require a recoverable current or default wallpaper' ] ||
	[ "$wallpaper_reset_ready" != true ]; then
	printf 'Unexpected missing wallpaper state/detail/reset: %s / %s / %s\n' \
		"$wallpaper_state" "$wallpaper_mutation_detail" "$wallpaper_reset_ready" >&2
	exit 1
fi
cp "$repo/config/quickshell/assets/lyona-icon.png" "$test_wallpaper"

transaction_state_file=$state_home/lyona/appearance/integration-transaction
printf '%s\n' external-active >"$theme_status_fixture"
: >"$theme_status_fixture.external"
printf 'active\n' >"$transaction_state_file"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
test_stage='validating appearance provider and inventory state'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState 2>/dev/null || true)
	[ "$appearance_preview" = active ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_preview" = active ]
rm -f "$theme_status_fixture.external"
rm -f "$transaction_state_file"
i=0
while [ "$i" -lt 100 ]; do
	appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState 2>/dev/null || true)
	[ "$appearance_preview" = none ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_preview" = none ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage)" = \
	'Theme preview completed outside Settings' ]

printf '%s\n' external-failed >"$theme_status_fixture"
: >"$theme_status_fixture.external"
printf 'failed\n' >"$transaction_state_file"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState 2>/dev/null || true)
	[ "$appearance_preview" = failed ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_preview" = failed ]
rm -f "$theme_status_fixture.external"
rm -f "$transaction_state_file"
i=0
while [ "$i" -lt 100 ]; do
	appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState 2>/dev/null || true)
	[ "$appearance_preview" = none ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_preview" = none ]
printf '%s\n' none >"$theme_status_fixture"

printf '%s\n' silent >"$appearance_failure_fixture"
printf '# trigger silent provider failure\n' >>"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	appearance_detail=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderDetail 2>/dev/null || true)
	[ "$appearance_status" = unavailable ] &&
		[ "$appearance_detail" = 'Appearance provider failed before returning a valid snapshot' ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_status" = unavailable ]
[ "$appearance_detail" = 'Appearance provider failed before returning a valid snapshot' ]
rm -f "$appearance_failure_fixture"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	case $appearance_status in available | partial) break ;; esac
	i=$((i + 1))
	sleep 0.05
done
case $appearance_status in available | partial) ;; *) exit 1 ;; esac

printf '%s\n' truncated >"$appearance_failure_fixture"
printf '# trigger truncated provider failure\n' >>"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	appearance_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount 2>/dev/null || true)
	[ "$appearance_status" = unavailable ] && [ "$appearance_count" -eq 0 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_status" = unavailable ]
[ "$appearance_count" -eq 0 ]
rm -f "$appearance_failure_fixture"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	case $appearance_status in available | partial) break ;; esac
	i=$((i + 1))
	sleep 0.05
done
case $appearance_status in available | partial) ;; *) exit 1 ;; esac

test_stage='validating active appearance integration watches'
printf 'export QT_QPA_PLATFORMTHEME=gtk3\n' >"$config_home/lyona/theme-env.sh"
i=0
while [ "$i" -lt 100 ]; do
	appearance_qt=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceIntegrationState qt 2>/dev/null || true)
	[ "$appearance_qt" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_qt" = available ]

test_stage='validating unused appearance inventory diagnostics'
printf '%s\n' inventory-only >"$appearance_failure_fixture"
printf '# trigger inventory-only provider fixture\n' >>"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	appearance_application=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceApplicationState 2>/dev/null || true)
	[ "$appearance_status" = partial ] && [ "$appearance_application" = available ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$appearance_status" != partial ] || [ "$appearance_application" != available ]; then
	printf 'Inventory-only diagnostics reported provider=%s application=%s\n' \
		"$appearance_status" "$appearance_application" >&2
	for integration_id in gtk qt cursor ghostty kitty compositor; do
		integration_state=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
			XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest \
			appearanceIntegrationState "$integration_id" 2>/dev/null || true)
		printf '  %s: %s\n' "$integration_id" "$integration_state" >&2
	done
	exit 1
fi
rm -f "$appearance_failure_fixture"
printf '# restore real provider snapshot\n' >>"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount 2>/dev/null || true)
	[ "$appearance_count" -eq 15 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_count" -eq 15 ]

# Optional components (Feh, the wallpaper folder, toolkit assets, a Qt backend,
# Picom) can all be missing at once. The loss has to stay attributed to the
# components that are actually absent: the font and toolkit providers, terminal
# integrations, inventory watch and theme controls keep reporting exactly what
# they did while healthy, and everything recovers once the components return.
test_stage='capturing healthy appearance baseline'
settings_ipc_select audio
settings_ipc_select appearance
baseline_dump=
previous_dump=
baseline_stable=0
i=0
while [ "$i" -lt 60 ]; do
	baseline_dump=$(appearance_probe_dump)
	if [ "$baseline_dump" = "$previous_dump" ] &&
		[ "$(settings_ipc_once appearanceToolkitStatusBusy)" = false ] &&
		[ "$(settings_ipc_once appearanceWallpaperStatusBusy)" = false ]; then
		baseline_stable=$((baseline_stable + 1))
	else
		baseline_stable=0
	fi
	previous_dump=$baseline_dump
	[ "$baseline_stable" -ge 2 ] && break
	i=$((i + 1))
done
if [ "$baseline_stable" -lt 2 ] ||
	[ "$(dump_value "$baseline_dump" appearanceInventoryWatchState)" != available ] ||
	[ "$(dump_value "$baseline_dump" appearanceFontMutationReady)" != true ] ||
	[ "$(dump_value "$baseline_dump" appearanceToolkitMutationReady)" != true ] ||
	[ "$(dump_value "$baseline_dump" appearanceMutationReady)" != true ]; then
	printf 'Healthy appearance baseline did not settle or is not ready:\n%s\n' "$baseline_dump" >&2
	exit 1
fi

# What the combined loss must look like, and what it must leave untouched.
optional_loss_expected() {
	cat <<'EXPECT'
appearanceProviderStatus=partial
appearanceProviderDetail=Optional appearance integrations are unavailable
appearanceApplicationState=partial
appearanceInventoryProviderState=available
appearanceInventoryState wallpaper=unavailable
appearanceInventoryState font=available
appearanceInventoryState cursor=unavailable
appearanceInventoryState icon=unavailable
appearanceInventoryState gtk=unavailable
appearanceInventoryState qt=partial
appearanceInventoryState compositor=unavailable
appearanceInventoryCandidateState gtk Adwaita=available
appearanceInventoryCandidateState gtk Adwaita-dark=available
appearanceInventoryCandidateState qt gtk3=available
appearanceIntegrationState gtk=partial
appearanceIntegrationState qt=partial
appearanceIntegrationState cursor=unavailable
appearanceIntegrationState compositor=unavailable
appearanceIntegrationDetail gtk=Requested GTK theme is missing; built-in fallbacks remain available
appearanceIntegrationDetail qt=Configured Qt backend is not installed; gtk3 remains available
appearanceIntegrationDetail cursor=Managed cursor theme is missing
appearanceIntegrationDetail compositor=Picom is not installed, so window previews are off
appearanceErrorCode gtk=missing-theme
appearanceErrorCode qt=missing-backend
appearanceErrorCode cursor=missing-theme
appearanceErrorCode compositor=missing
appearanceWallpaperProviderState=partial
appearanceWallpaperProviderDetail=Feh is optional and is not installed
appearanceWallpaperState=unavailable
appearanceWallpaperDetail=Wallpaper folder is unavailable
appearanceWallpaperMutationState=restricted
appearanceWallpaperMutationDetail=Feh is optional and is not installed
appearanceWallpaperResetState=restricted
appearanceWallpaperResetDetail=No managed wallpaper state exists
EXPECT
}

optional_loss_unchanged() {
	cat <<'UNCHANGED'
appearanceMutationReady
appearanceInventoryWatchState
appearanceIntegrationState ghostty
appearanceIntegrationState kitty
appearanceIntegrationDetail ghostty
appearanceIntegrationDetail kitty
appearanceFontState
appearanceFontMutationReady
appearanceFontScale
appearanceToolkitProviderState
appearanceToolkitMutationReady
appearanceToolkitState cursor
appearanceToolkitState icon
appearanceToolkitState gtk
appearanceToolkitState qt
UNCHANGED
}

# Prints one line per expectation that does not hold; empty means all hold.
optional_loss_mismatches() {
	optional_loss_expected | while IFS= read -r expectation; do
		key=${expectation%%=*}
		want=${expectation#*=}
		got=$(dump_value "$1" "$key")
		[ "$got" = "$want" ] || printf '  %s: got "%s", want "%s"\n' "$key" "$got" "$want"
	done
	optional_loss_unchanged | while IFS= read -r key; do
		got=$(dump_value "$1" "$key")
		want=$(dump_value "$baseline_dump" "$key")
		[ "$got" = "$want" ] || printf '  %s: got "%s", healthy baseline "%s"\n' "$key" "$got" "$want"
	done
}

test_stage='validating combined optional-component loss isolation'
printf '%s\n' optional-loss >"$appearance_failure_fixture"
printf '%s\n' optional-loss >"$wallpaper_status_fixture"
settings_ipc_select audio
settings_ipc_select appearance
loss_mismatches='not yet checked'
i=0
while [ "$i" -lt 60 ]; do
	loss_dump=$(appearance_probe_dump)
	loss_mismatches=$(optional_loss_mismatches "$loss_dump")
	[ -z "$loss_mismatches" ] && break
	i=$((i + 1))
done
if [ -n "$loss_mismatches" ]; then
	printf 'Combined optional loss did not stay capability-scoped:\n%s\n' "$loss_mismatches" >&2
	exit 1
fi
process_identity_alive "$quickshell_identity"

test_stage='validating recovery from combined optional-component loss'
rm -f "$appearance_failure_fixture" "$wallpaper_status_fixture"
settings_ipc_select audio
settings_ipc_select appearance
i=0
while [ "$i" -lt 60 ]; do
	recovered_dump=$(appearance_probe_dump)
	[ "$recovered_dump" = "$baseline_dump" ] && break
	i=$((i + 1))
done
if [ "$recovered_dump" != "$baseline_dump" ]; then
	printf 'Optional loss did not recover to the healthy baseline:\n' >&2
	printf '%s\n' "$baseline_dump" >"$work/appearance-baseline.dump"
	printf '%s\n' "$recovered_dump" >"$work/appearance-recovered.dump"
	diff -u "$work/appearance-baseline.dump" "$work/appearance-recovered.dump" >&2 || true
	exit 1
fi

test_stage='validating restored appearance integration state'
printf '# inactive integration watch fixture\n' >"$config_home/lyona/theme-env.sh"
i=0
while [ "$i" -lt 100 ]; do
	appearance_qt=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceIntegrationState qt 2>/dev/null || true)
	[ "$appearance_qt" = unavailable ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$appearance_qt" != unavailable ]; then
	printf 'Restored Qt integration state remained %s\n' "$appearance_qt" >&2
	exit 1
fi

test_stage='validating appearance recovery inventory'
cp "$config_home/lyona/themes.toml" "$work/valid-themes.toml"
sed -i '0,/theme = "nord"/s//theme = "missing theme"/' \
	"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_theme=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme 2>/dev/null || true)
	appearance_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount 2>/dev/null || true)
	[ "$appearance_theme" = 'missing theme' ] && [ "$appearance_count" -eq 15 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_theme" = 'missing theme' ]
[ "$appearance_count" -eq 15 ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus)" = partial ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceApplicationState)" = partial ]
cp "$work/valid-themes.toml" "$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_theme=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme 2>/dev/null || true)
	[ "$appearance_theme" = nord ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_theme" = nord ]

test_stage='validating appearance metadata recovery'
sed -i '0,/dark_mode       = true/s//dark_mode       = "bogus"/' \
	"$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	appearance_count=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount 2>/dev/null || true)
	[ "$appearance_status" = partial ] && [ "$appearance_count" -eq 15 ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_status" = partial ]
[ "$appearance_count" -eq 15 ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme)" = nord ]
cp "$work/valid-themes.toml" "$config_home/lyona/themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	case $appearance_status in available | partial) break ;; esac
	i=$((i + 1))
	sleep 0.05
done

printf '%s\n' active-zero >"$theme_status_fixture"
test_stage='validating appearance preview completion'
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_preview=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewState 2>/dev/null || true)
	appearance_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage 2>/dev/null || true)
	[ "$appearance_preview" = none ] &&
		[ "$appearance_message" = 'Theme preview completed outside Settings' ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_preview" = none ]
[ "$appearance_message" = 'Theme preview completed outside Settings' ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearancePreviewRemaining)" -eq 0 ]

test_stage='validating bounded appearance preview retries'
rm -f "$theme_status_fixture.started" "$theme_status_fixture.calls"
printf '%s\n' active-zero-fail >"$theme_status_fixture"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select appearance >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	appearance_message=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMessage 2>/dev/null || true)
	[ "$appearance_message" = 'Automatic rollback status needs a manual refresh' ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$appearance_message" != 'Automatic rollback status needs a manual refresh' ]; then
	printf 'Bounded appearance retry message did not converge: %s\n' \
		"$appearance_message" >&2
	exit 1
fi
sleep 0.75
preview_status_calls=$(wc -c <"$theme_status_fixture.calls")
sleep 0.75
preview_status_calls_after=$(wc -c <"$theme_status_fixture.calls")
if [ "$preview_status_calls_after" -ne "$preview_status_calls" ]; then
	printf 'Appearance preview retries continued after convergence: %s -> %s calls\n' \
		"$preview_status_calls" "$preview_status_calls_after" >&2
	exit 1
fi
if [ "$preview_status_calls" -gt 5 ]; then
	printf 'Appearance preview retries exceeded the bound: %s calls\n' \
		"$preview_status_calls" >&2
	exit 1
fi
rm -f "$theme_status_fixture.started" "$theme_status_fixture.calls"
printf '%s\n' none >"$theme_status_fixture"

test_stage='validating queued theme readiness'
rm -f "$theme_status_fixture.mutation-started" "$theme_status_fixture.mutation-release"
: >"$theme_status_fixture.mutation-calls"
: >"$theme_status_fixture.mutation-delay"
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceRefresh >/dev/null
i=0
while [ "$i" -lt 200 ]; do
	[ -f "$theme_status_fixture.mutation-started" ] && break
	i=$((i + 1))
	sleep 0.01
done
if [ ! -f "$theme_status_fixture.mutation-started" ]; then
	printf 'Delayed theme readiness probe did not start\n' >&2
	exit 1
fi
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceRefresh >/dev/null
readiness_ready=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMutationReady 2>/dev/null || true)
if [ "$readiness_ready" != false ]; then
	printf 'Theme mutation remained ready while a refresh retry was pending\n' >&2
	exit 1
fi
: >"$theme_status_fixture.mutation-release"
i=0
while [ "$i" -lt 200 ]; do
	readiness_calls=$(wc -c <"$theme_status_fixture.mutation-calls")
	readiness_ready=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMutationReady 2>/dev/null || true)
	[ "$readiness_calls" -ge 2 ] && [ "$readiness_ready" = true ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$readiness_calls" -lt 2 ] || [ "$readiness_ready" != true ]; then
	printf 'Queued theme readiness did not converge: calls=%s ready=%s\n' \
		"$readiness_calls" "$readiness_ready" >&2
	exit 1
fi
rm -f "$theme_status_fixture.mutation-delay" "$theme_status_fixture.mutation-started" \
	"$theme_status_fixture.mutation-release" "$theme_status_fixture.mutation-calls"

mv "$config_home/lyona/themes.toml" "$work/named-themes.toml"
mv "$data_home/checkout/config/themes.toml" "$work/managed-themes.toml"
i=0
while [ "$i" -lt 100 ]; do
	appearance_status=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus 2>/dev/null || true)
	appearance_detail=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderDetail 2>/dev/null || true)
	[ "$appearance_status" = unavailable ] &&
		[ "$appearance_detail" = 'Shared theme inventory and integration state' ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_status" = unavailable ]
[ "$appearance_detail" = 'Shared theme inventory and integration state' ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceMutationReady)" = false ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme)" = none ]

cat >"$config_home/lyona/themes.toml" <<'EOF'
[colors]
normfgcolor = "#D8DEE9"
normbgcolor = "#2E3440"
normbordercolor = "#4C566A"
selfgcolor = "#ECEFF4"
selbgcolor = "#5E81AC"
selbordercolor = "#81A1C1"
EOF
i=0
while [ "$i" -lt 100 ]; do
	appearance_theme=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
		XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceActiveTheme 2>/dev/null || true)
	[ "$appearance_theme" = @legacy-colors ] && break
	i=$((i + 1))
	sleep 0.05
done
[ "$appearance_theme" = @legacy-colors ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceProviderStatus)" = partial ]
[ "$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest appearanceThemeCount)" -eq 1 ]

DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings select audio >/dev/null
section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = audio ]

# Opening Settings while it is open on another tag (#413) brings it forward:
# dwm views its tag and focuses it, on the page it was on. Mapping an open
# window again does nothing, so this used to leave it out of sight.
test_stage='opening Settings again from another tag'
# A root property's last field as a number (a window id is hex), 0 while it
# is unset ("not found.").
root_cardinal() {
	value=$(DISPLAY=$display xprop -root "$1" 2>/dev/null | awk '{ print $NF }')
	case $value in
	'' | found.) value=0 ;;
	esac
	printf '%d\n' "$value"
}
settings_tag=$(DISPLAY=$display xprop -id "$window" _NET_WM_DESKTOP | awk '{ print $NF }')
other_tag=$(((settings_tag + 2) % 9))
DISPLAY=$display xdotool set_desktop "$other_tag"
i=0
while [ "$i" -lt 100 ] && [ "$(root_cardinal _NET_CURRENT_DESKTOP)" != "$other_tag" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ "$(root_cardinal _NET_CURRENT_DESKTOP)" = "$other_tag" ]
DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settings open >/dev/null
i=0
while [ "$i" -lt 100 ]; do
	[ "$(root_cardinal _NET_CURRENT_DESKTOP)" = "$settings_tag" ] &&
		[ "$(root_cardinal _NET_ACTIVE_WINDOW)" = "$window" ] && break
	i=$((i + 1))
	sleep 0.05
done
if [ "$(root_cardinal _NET_CURRENT_DESKTOP)" != "$settings_tag" ] ||
	[ "$(root_cardinal _NET_ACTIVE_WINDOW)" != "$window" ]; then
	printf 'Settings, open on tag %s, did not come forward when opened from tag %s: viewing tag %s, active window %s\n' \
		"$((settings_tag + 1))" "$((other_tag + 1))" "$(($(root_cardinal _NET_CURRENT_DESKTOP) + 1))" \
		"$(root_cardinal _NET_ACTIVE_WINDOW)" >&2
	exit 1
fi
section=$(DISPLAY=$display HOME=$home XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime quickshell ipc --path "$config" call settingsTest currentSection)
[ "$section" = audio ] || {
	printf 'Opening Settings again moved it from Audio to %s\n' "$section" >&2
	exit 1
}

DISPLAY=$display xdotool key Escape
test_stage='closing Settings and checking lifecycle cleanup'
i=0
while [ "$i" -lt 100 ]; do
	if ! DISPLAY=$display xdotool search --onlyvisible --name '^dwm settings$' >/dev/null 2>&1; then
		break
	fi
	i=$((i + 1))
	sleep 0.05
done
if DISPLAY=$display xdotool search --onlyvisible --name '^dwm settings$' >/dev/null 2>&1; then
	printf 'Settings window did not close on Escape\n' >&2
	exit 1
fi

# close() stops discovery with a TERM that the provider passes on to every
# probe it started (#432); a signal takes a moment, a leftover probe up to 6 s.
provider_pattern='[d]wm-settings-provider _?discover( [a-z-]+)*$'
i=0
while [ "$i" -lt 20 ] && pgrep -f "$provider_pattern" >/dev/null; do
	i=$((i + 1))
	sleep 0.05
done
if provider_pids=$(pgrep -f "$provider_pattern"); then
	printf 'Settings capability provider remained active after close\n' >&2
	for provider_pid in $provider_pids; do
		ps -o pid=,ppid=,stat=,etimes=,wchan:24=,args= -p "$provider_pid" >&2 2>/dev/null || true
		ps -o pid=,ppid=,stat=,etimes=,wchan:24=,args= --ppid "$provider_pid" >&2 2>/dev/null || true
	done
	exit 1
fi
if pgrep -af '[d]wm-settings-display watch [0-9]+ [0-9]+$' |
	grep -F "$data_home/checkout/scripts/dwm-settings-display" >/dev/null; then
	printf 'Settings display watcher remained active after close\n' >&2
	lingering_watcher_report dwm-settings-display
	exit 1
fi
if pgrep -af '[d]wm-settings-input watch [0-9]+ [0-9]+$' |
	grep -F "$data_home/checkout/scripts/dwm-settings-input" >/dev/null; then
	printf 'Settings input watcher remained active after close\n' >&2
	lingering_watcher_report dwm-settings-input
	exit 1
fi

if pgrep -af '[d]wm-quickshell-network (snapshot|wifi-scan|wifi-connect|connect|disconnect|forget)' |
	grep -F "$data_home/checkout/scripts/dwm-quickshell-network" >/dev/null; then
	printf 'Settings-owned network work remained active after close\n' >&2
	exit 1
fi
if pgrep -af '[d]wm-quickshell-controls (bluetooth-snapshot|bluetooth-scan|bluetooth-power|bluetooth-pair|bluetooth-trust|bluetooth-connect|bluetooth-disconnect|bluetooth-remove)' |
	grep -F "$data_home/checkout/scripts/dwm-quickshell-controls" >/dev/null; then
	printf 'Settings-owned Bluetooth work remained active after close\n' >&2
	exit 1
fi
if pgrep -af '[d]wm-settings-power([.]real)? (power-snapshot|power-watch|power-profile-set|power-dpms|power-dpms-timeout|power-lock|power-lock-timeout)' |
	grep -F "$data_home/checkout/scripts/dwm-settings-power" >/dev/null; then
	printf 'Settings-owned power work remained active after close\n' >&2
	exit 1
fi
if pgrep -af '[d]wm-default-apps (snapshot|watch|set-role|set-mime|reset-role|reset-mime)' |
	grep -F "$data_home/checkout/scripts/dwm-default-apps" >/dev/null; then
	printf 'Settings-owned Defaults work remained active after close\n' >&2
	exit 1
fi
if pgrep -af '[d]wm-xdg-autostart (snapshot|watch|set|reset)' |
	grep -F "$data_home/checkout/scripts/dwm-xdg-autostart" >/dev/null; then
	printf 'Settings-owned autostart work remained active after close\n' >&2
	exit 1
fi
if find "$helper_tmp" -mindepth 1 -maxdepth 1 \
	\( -name 'dwm-default-apps-watch.*' -o -name 'dwm-xdg-autostart-watch.*' \) \
	-print -quit | grep -q .; then
	printf 'Settings-owned Defaults or autostart watcher workspace remained after close\n' >&2
	exit 1
fi

idle_sample_seconds=2
test_stage='sampling closed-shell CPU usage'
[ "$cpu_sample_seconds" -gt 0 ] && idle_sample_seconds=$cpu_sample_seconds
before=$(awk '{ print $14 + $15 }' "/proc/$quickshell_pid/stat")
sleep "$idle_sample_seconds"
after=$(awk '{ print $14 + $15 }' "/proc/$quickshell_pid/stat")
cpu_percent=$(awk -v delta="$((after - before))" -v ticks="$clock_ticks" \
	-v seconds="$idle_sample_seconds" 'BEGIN { printf "%.3f", (delta * 100) / (ticks * seconds) }')
awk -v cpu="$cpu_percent" 'BEGIN { exit !(cpu < 10.0) }'

if [ "$cpu_sample_seconds" -gt 0 ]; then
	cpu_delta=$(awk -v baseline="$baseline_cpu_percent" -v after="$cpu_percent" \
		'BEGIN { delta = after - baseline; if (delta < 0) delta = -delta; printf "%.3f", delta }')
	awk -v delta="$cpu_delta" 'BEGIN { exit !(delta <= 0.5) }'
	printf 'Power lifecycle CPU baseline %s%%, after %s%%, delta %s points\n' \
		"$baseline_cpu_percent" "$cpu_percent" "$cpu_delta"
fi

printf 'Quickshell Settings Xvfb and closed-idle sample: PASS (%s%% CPU)\n' "$cpu_percent"
