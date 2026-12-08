#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
helper=$repo/scripts/dwm-settings-theme
# S3-06 #304: theme-apply.sh now tries a live X11 cursor refresh whenever
# DISPLAY is set, which it may be inherited from this test's own environment.
# No-op it everywhere by default; individual cases below override it locally
# to exercise the real behavior.
export DWM_APPEARANCE_CURSOR_HELPER=/usr/bin/true
export DWM_APPEARANCE_PICOM_HELPER=/usr/bin/true
work=$(mktemp -d)
cleanup() {
	rm -rf "$work"
}
signal_exit() {
	local signal=$1
	trap - EXIT "$signal"
	cleanup
	kill -s "$signal" "$$"
}
trap cleanup EXIT
trap 'signal_exit HUP' HUP
trap 'signal_exit INT' INT
trap 'signal_exit TERM' TERM

themes_fixture=$work/themes-fixture.toml
sed '0,/^theme = "[^"]*"/s//theme = "nord"/' "$repo/config/themes.toml" \
	>"$themes_fixture"

config_home=$work/config
data_home=$work/data
state_home=$work/state
runtime_dir=$work/runtime
home_dir=$work/home
themes_file=$config_home/lyona/themes.toml
# The shipped themes are found beside the installed helper (Sync Sprint 12
# S12-13), so the helper runs from an installed layout holding the fixture.
prefix=$work/prefix
managed_file=$prefix/share/lyona/config/themes.toml
apply_stub=$work/apply-theme
reload_stub=$work/reload-theme

mkdir -p "$config_home/lyona" "$data_home/lyona" "$state_home" \
	"$runtime_dir" "$home_dir" "$prefix/bin" "$prefix/lib/lyona" "${managed_file%/*}"
stage_helpers prefix "$prefix" dwm-settings-theme dwm-settings-appearance
helper=$prefix/bin/dwm-settings-theme
cp "$themes_fixture" "$managed_file"

cat >"$apply_stub" <<'SH'
#!/bin/sh
set -eu
wait_for_release() {
	path=$1
	attempt=0
	while [ ! -e "$path" ]; do
		attempt=$((attempt + 1))
		if [ "$attempt" -ge 400 ]; then
			printf 'fixture timed out waiting for %s\n' "$path" >&2
			exit 1
		fi
		sleep 0.05
	done
}
themes=${DWM_APPEARANCE_THEMES_FILE:?}
managed=${DWM_APPEARANCE_MANAGED_THEMES_FILE:?}
if [ "${DWM_APPEARANCE_STAGED_OUTPUT:-0}" != 1 ]; then
	[ -z "${DWM_TEST_EXPECT_CONFIG_HOME:-}" ] || [ "$XDG_CONFIG_HOME" = "$DWM_TEST_EXPECT_CONFIG_HOME" ]
	[ -z "${DWM_TEST_EXPECT_DATA_HOME:-}" ] || [ "$XDG_DATA_HOME" = "$DWM_TEST_EXPECT_DATA_HOME" ]
fi
[ -f "$themes" ] || themes=$managed
active=$(awk '
	/^[[:space:]]*\[active\][[:space:]]*(#.*)?$/ { in_active = 1; next }
	/^\[/ { in_active = 0 }
	in_active && $1 == "theme" {
		value = $0
		sub(/^[^=]*=[[:space:]]*/, "", value)
		sub(/[[:space:]]*#.*/, "", value)
		gsub(/^"|"$/, "", value)
		print value
		exit
	}
' "$themes")
if [ "${DWM_APPEARANCE_LIVE_ONLY:-0}" = 1 ]; then
	if [ -n "${DWM_TEST_LIVE_ONLY_LOG:-}" ]; then
		printf '%s\n' "$active" >>"$DWM_TEST_LIVE_ONLY_LOG"
	fi
	if [ -n "${DWM_TEST_LIVE_ONLY_READY:-}" ]; then
		: >"$DWM_TEST_LIVE_ONLY_READY"
	fi
	if [ -n "${DWM_TEST_LIVE_ONLY_RELEASE:-}" ]; then
		wait_for_release "$DWM_TEST_LIVE_ONLY_RELEASE"
	fi
	if [ "${DWM_TEST_LIVE_ONLY_FAIL:-0}" = 1 ]; then
		printf 'fixture live-only failure\n' >&2
		exit 1
	fi
	if [ "${DWM_TEST_APPLY_FAIL:-0}" = 1 ]; then
		printf 'fixture apply failure\n' >&2
		exit 1
	fi
	if [ -n "${DWM_TEST_LIVE_ONLY_FAIL_THEME:-}" ] &&
		[ "$active" = "$DWM_TEST_LIVE_ONLY_FAIL_THEME" ]; then
		printf 'fixture live-only target failure\n' >&2
		exit 1
	fi
	if [ -n "${DWM_TEST_APPLY_FAIL_THEME:-}" ] && [ "$active" = "$DWM_TEST_APPLY_FAIL_THEME" ]; then
		printf 'fixture target apply failure\n' >&2
		exit 1
	fi
	exit 0
fi
printf '%s\n' "$active" >>"${DWM_TEST_APPLY_LOG:?}"
if [ -n "${DWM_TEST_APPLY_READY:-}" ]; then
	: >"$DWM_TEST_APPLY_READY"
fi
if [ -n "${DWM_TEST_APPLY_PID:-}" ]; then
	printf '%s\n' "$$" >"$DWM_TEST_APPLY_PID"
fi
if [ -n "${DWM_TEST_APPLY_WAIT:-}" ]; then
	wait_for_release "$DWM_TEST_APPLY_WAIT"
fi
if [ "${DWM_TEST_APPLY_FAIL:-0}" = 1 ]; then
	printf 'fixture apply failure\n' >&2
	exit 1
fi
if [ -n "${DWM_TEST_APPLY_FAIL_THEME:-}" ] && [ "$active" = "$DWM_TEST_APPLY_FAIL_THEME" ]; then
	printf 'fixture target apply failure\n' >&2
	exit 1
fi
if [ -n "${DWM_TEST_APPLY_DELAY:-}" ]; then
	sleep "$DWM_TEST_APPLY_DELAY"
fi
SH
chmod +x "$apply_stub"

cat >"$reload_stub" <<'SH'
#!/bin/sh
set -eu
printf 'reload\n' >>"${DWM_TEST_RELOAD_LOG:?}"
SH
chmod +x "$reload_stub"

run_theme() {
	HOME=$home_dir \
		XDG_CONFIG_HOME=$config_home \
		XDG_DATA_HOME=$data_home \
		XDG_STATE_HOME=$state_home \
		XDG_RUNTIME_DIR=$runtime_dir \
		DWM_APPEARANCE_APPLY_HELPER=$apply_stub \
		DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
		DWM_TEST_APPLY_LOG=$work/apply.log \
		DWM_TEST_LIVE_ONLY_LOG=$work/live-only.log \
		DWM_TEST_RELOAD_LOG=$work/reload.log \
		"$helper" "$@"
}

run_theme_real_apply() {
	HOME=$home_dir \
		XDG_CONFIG_HOME=$config_home \
		XDG_DATA_HOME=$data_home \
		XDG_STATE_HOME=$state_home \
		XDG_RUNTIME_DIR=$runtime_dir \
		DWM_APPEARANCE_APPLY_HELPER=$repo/scripts/theme-apply.sh \
		DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
		DWM_TEST_RELOAD_LOG=$work/reload.log \
		DWM_TEST_KITTY_RELOAD_MARKER=$work/kitty-reload.marker \
		DWM_TEST_LIVE_LOG=$work/live.log \
		PATH=$work/integration-bin:$PATH \
		"$helper" "$@"
}

integration_snapshot() {
	local path
	for path in \
		"$config_home/ghostty/active-theme.ghostty" \
		"$config_home/ghostty/config.ghostty" \
		"$config_home/kitty/active-theme.conf" \
		"$config_home/kitty/kitty.conf" \
		"$config_home/gtk-3.0/settings.ini" \
		"$config_home/gtk-4.0/settings.ini" \
		"$home_dir/.gtkrc-2.0" \
		"$config_home/lyona/cursor.Xresources" \
		"$config_home/lyona/theme-env.sh" \
		"$config_home/qt5ct/qt5ct.conf" \
		"$config_home/qt6ct/qt6ct.conf"; do
		if [[ -f $path ]]; then
			printf 'file\t%s\t%s\t%s\n' "$path" "$(stat -c %a -- "$path")" "$(sha256sum -- "$path")"
		else
			printf 'absent\t%s\n' "$path"
		fi
	done
}

mkdir -p "$work/integration-bin"
for side_effect_command in dbus-update-activation-environment gsettings kitty pgrep qt6ct systemctl xfconf-query xrdb; do
	printf '#!/bin/sh\nexit 0\n' >"$work/integration-bin/$side_effect_command"
	chmod +x "$work/integration-bin/$side_effect_command"
done
for live_command in dbus-update-activation-environment gsettings systemctl xfconf-query xrdb; do
	cat >"$work/integration-bin/$live_command" <<'SH'
#!/bin/sh
printf '%s\n' "${0##*/}" >>"${DWM_TEST_LIVE_LOG:?}"
exit 0
SH
	chmod +x "$work/integration-bin/$live_command"
done

if (cd "$work" && HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=relative-runtime \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/apply.log \
	"$helper" preview-status >"$work/relative-runtime.out" 2>"$work/relative-runtime.err"); then
	echo 'relative XDG_RUNTIME_DIR unexpectedly succeeded' >&2
	exit 1
fi
grep -Fqx 'dwm-settings-theme: XDG_RUNTIME_DIR must be an absolute path' \
	"$work/relative-runtime.err"
[[ ! -e $work/relative-runtime ]]

reset_fixture() {
	rm -rf "$config_home" "$state_home" "$runtime_dir"
	mkdir -p "$config_home/lyona" "$state_home" "$runtime_dir"
	cp "$themes_fixture" "$themes_file"
	chmod 640 "$themes_file"
	: >"$work/apply.log"
	: >"$work/live-only.log"
	: >"$work/reload.log"
	rm -f "$work/kitty-reload.marker"
}

active_theme() {
	awk '
		/^[[:space:]]*\[active\][[:space:]]*(#.*)?$/ { in_active = 1; next }
		/^\[/ { in_active = 0 }
		in_active && $1 == "theme" {
			value = $0
			sub(/^[^=]*=[[:space:]]*/, "", value)
			sub(/[[:space:]]*#.*/, "", value)
			gsub(/^"|"$/, "", value)
			print value
			exit
		}
	' "$themes_file"
}

wait_for_theme() {
	local expected=$1 attempt
	for ((attempt = 0; attempt < 100; attempt++)); do
		if [[ $(active_theme 2>/dev/null || true) == "$expected" ]]; then
			return 0
		fi
		sleep 0.05
	done
	printf 'theme did not converge to %s\n' "$expected" >&2
	return 1
}

process_is_running() {
	local pid=$1 state
	state=$(awk '
		{
			line = $0
			sub(/^.*\) /, "", line)
			split(line, fields, " ")
			print fields[1]
		}
	' "/proc/$pid/stat" 2>/dev/null || true)
	[[ -n $state && $state != Z ]]
}

reset_fixture
before_custom=$(grep -F '[theme.dracula]' "$themes_file")
apply_output=$(run_theme apply dracula 2>"$work/apply.err")
grep -Fqx $'appearance-action-protocol\t1\t0' <<<"$apply_output"
grep -Fqx $'result\tapply\tdracula\tnord' <<<"$apply_output"
[[ $(active_theme) == dracula ]]
[[ $(stat -c %a "$themes_file") == 640 ]]
grep -Fqx 'theme = "dracula"   # ← change only this line to switch themes' "$themes_file"
grep -Fqx "$before_custom" "$themes_file"
grep -Fqx dracula "$work/apply.log"

relative_home=$work/relative-home
relative_runtime=$work/relative-xdg-runtime
mkdir -p "$relative_home/.config/lyona" \
	"$relative_home/.local/share/lyona/config" "$relative_runtime"
cp "$themes_fixture" "$relative_home/.config/lyona/themes.toml"
cp "$themes_fixture" "$relative_home/.local/share/lyona/config/themes.toml"
(
	cd "$work"
	HOME=$relative_home XDG_CONFIG_HOME=relative-config XDG_DATA_HOME=relative-data \
		XDG_STATE_HOME=relative-state XDG_RUNTIME_DIR=$relative_runtime \
		DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/relative-apply.log \
		DWM_TEST_EXPECT_CONFIG_HOME=$relative_home/.config \
		DWM_TEST_EXPECT_DATA_HOME=$relative_home/.local/share \
		"$helper" apply dracula >"$work/relative-apply.out" 2>"$work/relative-apply.err"
)
grep -Fq 'theme = "dracula"' "$relative_home/.config/lyona/themes.toml"
[[ ! -e $work/relative-config && ! -e $work/relative-data && ! -e $work/relative-state ]]

before_hash=$(sha256sum "$themes_file")
if run_theme apply missing-theme 2>"$work/missing.err"; then
	printf 'unknown theme was accepted\n' >&2
	exit 1
fi
grep -Fq 'theme is unavailable, invalid, or the source is unsafe to mutate: missing-theme' \
	"$work/missing.err"
[[ $(sha256sum "$themes_file") == "$before_hash" ]]

reset_fixture
race_bin=$work/race-bin
race_ready=$work/race.ready
race_release=$work/race.release
real_mv=$(command -v mv)
mkdir -p "$race_bin"
cat >"$race_bin/mv" <<SH
#!/bin/sh
set -eu
last=
for argument do last=\$argument; done
if [ "\$last" = "\${DWM_TEST_RACE_THEMES:?}" ] && [ ! -e "\${DWM_TEST_RACE_READY:?}" ]; then
	: >"\$DWM_TEST_RACE_READY"
	while [ ! -e "\${DWM_TEST_RACE_RELEASE:?}" ]; do sleep 0.01; done
fi
exec "$real_mv" "\$@"
SH
chmod +x "$race_bin/mv"
PATH=$race_bin:$PATH HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/apply.log \
	DWM_TEST_RACE_THEMES=$themes_file DWM_TEST_RACE_READY=$race_ready \
	DWM_TEST_RACE_RELEASE=$race_release \
	"$helper" apply dracula >"$work/race.out" 2>"$work/race.err" &
race_pid=$!
for attempt in {1..100}; do
	[[ -e $race_ready ]] && break
	sleep 0.05
done
[[ -e $race_ready ]]
printf '\n# late external edit\n' >>"$themes_file"
: >"$race_release"
set +e
wait "$race_pid"
race_status=$?
set -e
[[ $race_status -eq 1 ]]
grep -Fq 'changed while preparing the transaction' "$work/race.err"
grep -Fqx '# late external edit' "$themes_file"
[[ $(active_theme) == nord ]]
[[ ! -e $state_home/lyona/appearance/transaction.meta ]]

reset_fixture
rm -f "$race_ready" "$race_release"
PATH=$race_bin:$PATH HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/apply.log \
	DWM_TEST_RACE_THEMES=$themes_file DWM_TEST_RACE_READY=$race_ready \
	DWM_TEST_RACE_RELEASE=$race_release \
	"$helper" apply dracula >"$work/mode-race.out" 2>"$work/mode-race.err" &
mode_race_pid=$!
for attempt in {1..100}; do
	[[ -e $race_ready ]] && break
	sleep 0.05
done
[[ -e $race_ready ]]
chmod 600 "$themes_file"
: >"$race_release"
set +e
wait "$mode_race_pid"
mode_race_status=$?
set -e
[[ $mode_race_status -eq 1 ]]
grep -Fq 'changed while preparing the transaction' "$work/mode-race.err"
[[ $(stat -c %a -- "$themes_file") == 600 ]]
[[ $(active_theme) == nord ]]

reset_fixture
source_exchange_ready=$work/source-exchange.ready
source_exchange_release=$work/source-exchange.release
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
	DWM_TEST_APPLY_LOG=$work/apply.log DWM_TEST_RELOAD_LOG=$work/reload.log \
	DWM_TEST_SOURCE_EXCHANGE_READY=$source_exchange_ready \
	DWM_TEST_SOURCE_EXCHANGE_RELEASE=$source_exchange_release \
	"$helper" apply dracula >"$work/source-exchange.out" 2>"$work/source-exchange.err" &
source_exchange_pid=$!
for attempt in {1..100}; do
	[[ -e $source_exchange_ready ]] && break
	sleep 0.05
done
[[ -e $source_exchange_ready ]]
exchange_name=$(awk -F= '$1 == "exchange_file" { print $2; exit }' \
	"$state_home/lyona/appearance/transaction.meta")
[[ $exchange_name =~ ^\.themes\.toml\.[A-Za-z0-9]+$ ]]
exchange_path=${themes_file%/*}/$exchange_name
printf '\n# retained external source edit\n' >>"$exchange_path"
kill -KILL "$source_exchange_pid"
wait "$source_exchange_pid" 2>/dev/null || true
if run_theme recover >"$work/source-exchange-recover.out" \
	2>"$work/source-exchange-recover.err"; then
	printf 'recovery discarded a journaled external source edit\n' >&2
	exit 1
fi
grep -Fq "external theme edit retained at $exchange_path" "$work/source-exchange-recover.err"
grep -Fqx '# retained external source edit' "$exchange_path"

reset_fixture
integration_lock_ready=$work/integration-lock.ready
integration_lock_release=$work/integration-lock.release
(
	exec 7>"$runtime_dir/dwm-theme-apply.lock"
	flock 7
	: >"$integration_lock_ready"
	while [[ ! -e $integration_lock_release ]]; do sleep 0.01; done
) &
integration_lock_pid=$!
for attempt in {1..100}; do
	[[ -e $integration_lock_ready ]] && break
	sleep 0.05
done
[[ -e $integration_lock_ready ]]
run_theme preview serialized-baseline 10 dracula >"$work/serialized-baseline.out" \
	2>"$work/serialized-baseline.err" &
serialized_preview_pid=$!
sleep 0.1
kill -0 "$serialized_preview_pid"
[[ $(active_theme) == nord ]]
: >"$integration_lock_release"
wait "$integration_lock_pid"
wait "$serialized_preview_pid"
[[ $(active_theme) == dracula ]]
run_theme revert serialized-baseline >/dev/null

reset_fixture
sed -i 's/^\[active\]$/  [active] # retained header comment/' "$themes_file"
sed -i 's/^\[theme.dracula\]$/  [theme.dracula] # retained theme comment/' "$themes_file"
run_theme apply dracula >/dev/null 2>"$work/commented-header.err"
grep -Fqx '  [active] # retained header comment' "$themes_file"
[[ $(grep -Fxc '  [active] # retained header comment' "$themes_file") == 1 ]]
grep -Fqx '  [theme.dracula] # retained theme comment' "$themes_file"
[[ $(active_theme) == dracula ]]

reset_fixture
printf '\n[colors]\n' >>"$themes_file"
awk '
	$0 == "[theme.nord]" { copy = 1; next }
	copy && /^\[theme\./ { exit }
	copy { print }
' "$managed_file" >>"$themes_file"
run_theme apply dracula >/dev/null 2>"$work/legacy-alongside.err"
[[ $(active_theme) == dracula ]]

reset_fixture
sed -i 's/theme = "nord"/theme = "missing theme"/' "$themes_file"
invalid_baseline=$(sha256sum "$themes_file")
invalid_preview=$(run_theme preview invalid-current 10 dracula 2>"$work/invalid-current.err")
grep -Fqx $'preview\tinvalid-current\t10\tdracula\tmissing theme' <<<"$invalid_preview"
[[ $(active_theme) == dracula ]]
run_theme revert invalid-current >/dev/null
[[ $(sha256sum "$themes_file") == "$invalid_baseline" ]]

reset_fixture
run_theme apply dracula >/dev/null 2>"$work/preview-baseline.err"

preview_output=$(run_theme preview preview-keep 10 nord 2>"$work/preview-keep.err")
grep -Fqx $'preview\tpreview-keep\t10\tnord\tdracula' <<<"$preview_output"
[[ $(active_theme) == nord ]]
status_output=$(run_theme preview-status preview-keep)
grep -Fqx $'preview-active\tpreview-keep\tnord' <<<"$status_output"
grep -Eq $'^preview-remaining\t([1-9]|10)$' <<<"$status_output"
keep_output=$(run_theme keep preview-keep)
grep -Fqx $'result\tkeep\tpreview-keep\tnord' <<<"$keep_output"
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
run_theme preview keep-live-race 10 dracula >/dev/null 2>"$work/keep-live-race-preview.err"
keep_live_ready=$work/keep-live-race.ready
keep_live_release=$work/keep-live-race.release
DWM_TEST_LIVE_ONLY_READY=$keep_live_ready DWM_TEST_LIVE_ONLY_RELEASE=$keep_live_release \
	run_theme keep keep-live-race >"$work/keep-live-race.out" 2>"$work/keep-live-race.err" &
keep_live_pid=$!
for attempt in {1..100}; do
	[[ -e $keep_live_ready ]] && break
	sleep 0.05
done
[[ -e $keep_live_ready ]]
sed -i '0,/theme = "dracula"/s//theme = "nord"/' "$themes_file"
: >"$keep_live_release"
set +e
wait "$keep_live_pid"
keep_live_status=$?
set -e
[[ $keep_live_status -ne 0 ]]
grep -Fq 'changed during preview confirmation' "$work/keep-live-race.err"
[[ ! -s $work/keep-live-race.out ]]
[[ $(active_theme) == nord ]]
grep -Fqx $'preview-active\tkeep-live-race\tdracula' < <(run_theme preview-status keep-live-race)
run_theme revert keep-live-race >/dev/null
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
slow_started=$(date +%s)
DWM_TEST_APPLY_DELAY=2 run_theme preview slow-preview 1 dracula >/dev/null \
	2>"$work/slow-preview.err"
slow_prefix=$state_home/lyona/appearance/slow-preview.preview
slow_deadline=$(awk -F= '$1 == "deadline" { print $2 }' "$slow_prefix.meta")
((slow_deadline >= slow_started + 3 && slow_deadline <= slow_started + 5))
wait_for_theme nord
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
run_theme preview cancelled-watchdog 99 dracula >/dev/null 2>"$work/cancelled-watchdog.err"
cancel_prefix=$state_home/lyona/appearance/cancelled-watchdog.preview
cancel_pid=$(awk -F= '$1 == "watchdog_pid" { print $2 }' "$cancel_prefix.meta")
process_is_running "$cancel_pid"
run_theme keep cancelled-watchdog >/dev/null
for attempt in {1..20}; do
	if ! process_is_running "$cancel_pid"; then
		break
	fi
	sleep 0.05
done
if process_is_running "$cancel_pid"; then
	printf 'confirmed preview left its watchdog running\n' >&2
	exit 1
fi

reset_fixture
run_theme preview orphaned-claim 1 dracula >/dev/null 2>"$work/orphaned-claim.err"
mkdir -p "$state_home/lyona/appearance/orphaned-claim.preview.claim"
wait_for_theme nord
grep -Fqx $'result\tnone' < <(run_theme preview-status)

# A toolkit preview blocks theme mutations, mirroring the gate
# dwm-settings-toolkit already applies in the other direction.
#
# The toolkit's preview leaves personalization.conf provisional with a rollback
# armed against a baseline of the files theme-apply.sh derives. Switching the
# theme underneath rewrites those same files, so that rollback would restore
# against a system it no longer describes.
reset_fixture
toolkit_preview=$state_home/lyona/appearance/toolkit/preview.current
mkdir -p "${toolkit_preview%/*}"
printf 'tok-cross\n' >"$toolkit_preview"

if run_theme apply nord >/dev/null 2>"$work/toolkit-gate-apply.err"; then
	printf 'a theme apply was allowed while a toolkit preview was armed\n' >&2
	exit 1
fi
grep -Fq 'a toolkit preview is active' "$work/toolkit-gate-apply.err"
if run_theme preview tok-theme 10 nord >/dev/null 2>"$work/toolkit-gate-preview.err"; then
	printf 'a theme preview was allowed while a toolkit preview was armed\n' >&2
	exit 1
fi
grep -Fq 'a toolkit preview is active' "$work/toolkit-gate-preview.err"

# Settings asks before it offers, so the pane can be disabled rather than
# letting the user find out by being refused.
if run_theme mutation-ready >/dev/null 2>&1; then
	printf 'mutation-ready did not report the toolkit preview\n' >&2
	exit 1
fi

# A stale failed preview holds the gate shut too: it is unresolved either way.
rm -f -- "$toolkit_preview"
printf 'tok-cross\tsomething went wrong\n' >"${toolkit_preview%/*}/preview.failed"
if run_theme apply nord >/dev/null 2>&1; then
	printf 'a theme apply was allowed while a failed toolkit preview was unresolved\n' >&2
	exit 1
fi
if run_theme mutation-ready >/dev/null 2>&1; then
	printf 'mutation-ready did not report the failed toolkit preview\n' >&2
	exit 1
fi

# Once the toolkit preview is resolved the theme helper works again.
rm -f -- "${toolkit_preview%/*}/preview.failed"
run_theme mutation-ready >/dev/null 2>&1
run_theme apply nord >/dev/null 2>"$work/toolkit-gate-clear.err"

reset_fixture
run_theme preview preview-revert 10 dracula >/dev/null 2>"$work/preview-revert.err"
[[ $(active_theme) == dracula ]]
run_theme revert preview-revert >"$work/revert.out"
grep -Fqx $'result\trevert\tpreview-revert\tdracula' "$work/revert.out"
[[ $(active_theme) == nord ]]

reset_fixture
mkdir -p "$config_home/ghostty" "$config_home/kitty" "$config_home/gtk-3.0" \
	"$config_home/qt6ct"
printf '%s\n' '# custom ghostty configuration' 'font-size = 13' \
	>"$config_home/ghostty/config.ghostty"
printf '# custom kitty configuration\n' >"$config_home/kitty/kitty.conf"
printf '[Settings]\ngtk-theme-name=Custom\n' >"$config_home/gtk-3.0/settings.ini"
printf 'gtk-theme-name="Custom"\n' >"$home_dir/.gtkrc-2.0"
printf 'Xcursor.theme: Custom\n' >"$config_home/lyona/cursor.Xresources"
printf 'export QT_QPA_PLATFORMTHEME=custom\n' >"$config_home/lyona/theme-env.sh"
printf '[Appearance]\ncolor_scheme_path=/custom\n' >"$config_home/qt6ct/qt6ct.conf"
chmod 640 "$config_home/ghostty/config.ghostty" "$config_home/kitty/kitty.conf" \
	"$config_home/gtk-3.0/settings.ini" "$home_dir/.gtkrc-2.0" \
	"$config_home/lyona/cursor.Xresources" "$config_home/lyona/theme-env.sh" \
	"$config_home/qt6ct/qt6ct.conf"
integration_before=$(integration_snapshot)
: >"$work/live.log"
run_theme_real_apply preview integration-files 10 dracula >/dev/null 2>"$work/integration-preview.err"
[[ -f $work/kitty-reload.marker ]]
[[ -f $config_home/ghostty/active-theme.ghostty ]]
[[ -f $config_home/kitty/active-theme.conf ]]
[[ -f $config_home/gtk-4.0/settings.ini ]]
integration_transaction=$state_home/lyona/appearance/integration-transaction
integration_preview=$(integration_snapshot)
printf '%s pending\n' "$(sha256sum "$themes_file" | awk '{print $1}')" >"$integration_transaction"
chmod 600 "$integration_transaction"
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_THEME_APPLY_AUTOMATIC=1 DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-pending-automatic.out" 2>"$work/integration-pending-automatic.err"
[[ $(integration_snapshot) == "$integration_preview" ]]
[[ ! -s $work/live.log ]]
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_TEST_LIVE_LOG=$work/live.log PATH=$work/integration-bin:$PATH \
	"$repo/scripts/theme-apply.sh" >"$work/integration-pending-manual.out" \
	2>"$work/integration-pending-manual.err"
[[ $(integration_snapshot) == "$integration_preview" ]]
[[ ! -s $work/live.log ]]
printf '%s ready\n' "$(sha256sum "$themes_file" | awk '{print $1}')" >"$integration_transaction"
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_THEME_APPLY_AUTOMATIC=1 DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-preview-automatic.out" 2>"$work/integration-preview-automatic.err"
[[ ! -s $work/live.log ]]
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_TEST_LIVE_LOG=$work/live.log PATH=$work/integration-bin:$PATH \
	"$repo/scripts/theme-apply.sh" >"$work/integration-preview-manual.out" \
	2>"$work/integration-preview-manual.err"
[[ $(integration_snapshot) == "$integration_preview" ]]
[[ ! -s $work/live.log ]]
run_theme_real_apply revert integration-files >/dev/null 2>"$work/integration-revert.err"
[[ $(integration_snapshot) == "$integration_before" ]]
suppression_file=$state_home/lyona/appearance/integration-suppress
suppression_hash=$(sha256sum "$themes_file" | awk '{print $1}')
cmp -s <(printf '%s\n' "$suppression_hash") "$suppression_file"
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_THEME_APPLY_AUTOMATIC=1 DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-late-apply.out" 2>"$work/integration-late-apply.err"
[[ $(integration_snapshot) == "$integration_before" ]]
[[ -f $suppression_file ]]
printf '%s 0\n' "$(sha256sum "$themes_file" | awk '{print $1}')" >"$suppression_file"
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_THEME_APPLY_AUTOMATIC=1 DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-expired-suppress.out" 2>"$work/integration-expired-suppress.err"
[[ $(integration_snapshot) == "$integration_before" ]]
grep -Fqx "theme-apply: applied theme 'nord'" "$work/integration-expired-suppress.out"
other_themes=$work/other-themes.toml
cp "$themes_file" "$other_themes"
sed -i '0,/theme = "nord"/s//theme = "dracula"/' "$other_themes"
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$other_themes DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_THEME_APPLY_AUTOMATIC=1 DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-other-apply.out" 2>"$work/integration-other-apply.err"
[[ ! -f $suppression_file ]]
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_TEST_LIVE_LOG=$work/live.log \
	PATH=$work/integration-bin:$PATH "$repo/scripts/theme-apply.sh" \
	>"$work/integration-manual-apply.out" 2>"$work/integration-manual-apply.err"
[[ $(integration_snapshot) != "$integration_before" ]]
grep -Fqx gsettings "$work/live.log"
grep -Fqx xfconf-query "$work/live.log"

reset_fixture
mkdir -p "$config_home/ghostty"
printf '# integration baseline\n' >"$config_home/ghostty/active-theme.ghostty"
capture_ready=$work/integration-capture.ready
capture_release=$work/integration-capture.release
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
	DWM_TEST_APPLY_LOG=$work/apply.log DWM_TEST_RELOAD_LOG=$work/reload.log \
	DWM_TEST_INTEGRATION_CAPTURE_READY=$capture_ready \
	DWM_TEST_INTEGRATION_CAPTURE_RELEASE=$capture_release \
	"$helper" preview integration-capture 10 dracula \
	>"$work/integration-capture.out" 2>"$work/integration-capture.err" &
capture_pid=$!
for attempt in {1..100}; do
	[[ -e $capture_ready ]] && break
	sleep 0.05
done
[[ -e $capture_ready ]]
printf '# changed during capture\n' >>"$config_home/ghostty/active-theme.ghostty"
: >"$capture_release"
set +e
wait "$capture_pid"
capture_status=$?
set -e
[[ $capture_status -ne 0 ]]
grep -Fq 'theme integration changed during baseline capture' "$work/integration-capture.err"

reset_fixture
mkdir -p "$config_home/ghostty"
printf '%s\n' '# custom ghostty configuration' 'font-size = 13' \
	>"$config_home/ghostty/config.ghostty"
run_theme_real_apply preview integration-external 10 dracula >/dev/null 2>"$work/integration-external-preview.err"
printf '# external integration edit\n' >>"$config_home/ghostty/config.ghostty"
integration_external_before=$(integration_snapshot)
if run_theme_real_apply keep integration-external >"$work/integration-external-keep.out" \
	2>"$work/integration-external-keep.err"; then
	printf 'preview with an external integration edit was confirmed\n' >&2
	exit 1
fi
grep -Fq 'theme integration changed outside the preview' "$work/integration-external-keep.err"
if run_theme_real_apply revert integration-external >"$work/integration-external-revert.out" \
	2>"$work/integration-external-revert.err"; then
	printf 'external integration edit was overwritten by preview rollback\n' >&2
	exit 1
fi
grep -Fq 'refusing to overwrite it' "$work/integration-external-revert.err"
grep -Fqx '# external integration edit' "$config_home/ghostty/config.ghostty"
[[ $(integration_snapshot) == "$integration_external_before" ]]
[[ $(active_theme) == dracula ]]
run_theme_real_apply abandon integration-external >/dev/null

reset_fixture
mkdir -p "$config_home/ghostty"
printf '%s\n' '# custom ghostty configuration' 'font-size = 13' \
	>"$config_home/ghostty/config.ghostty"
publish_ready=$work/integration-publish.ready
publish_release=$work/integration-publish.release
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$repo/scripts/theme-apply.sh \
	DWM_APPEARANCE_RELOAD_HELPER=$reload_stub DWM_TEST_RELOAD_LOG=$work/reload.log \
	DWM_TEST_LIVE_LOG=$work/live.log PATH=$work/integration-bin:$PATH \
	DWM_TEST_BEFORE_INTEGRATION_PUBLISH=$publish_ready \
	DWM_TEST_INTEGRATION_PUBLISH_RELEASE=$publish_release \
	"$helper" preview integration-publish-race 10 dracula \
	>"$work/integration-publish-race.out" 2>"$work/integration-publish-race.err" &
publish_race_pid=$!
for attempt in {1..100}; do
	[[ -e $publish_ready ]] && break
	sleep 0.05
done
[[ -e $publish_ready ]]
printf '# external integration edit before publish\n' >>"$config_home/ghostty/config.ghostty"
: >"$publish_release"
set +e
wait "$publish_race_pid"
publish_race_status=$?
set -e
[[ $publish_race_status -eq 1 ]]
grep -Fq 'changed while publishing the transaction' "$work/integration-publish-race.err"
grep -Fqx '# external integration edit before publish' \
	"$config_home/ghostty/config.ghostty"
[[ -f $state_home/lyona/appearance/integration-publish-race.preview.meta ]]

reset_fixture
mkdir -p "$config_home/ghostty"
printf 'baseline integration content\n' >"$config_home/ghostty/config.ghostty"
integration_race_ready=$work/integration-race.ready
integration_race_release=$work/integration-race.release
DWM_TEST_BEFORE_INTEGRATION_READY=$integration_race_ready \
	DWM_TEST_BEFORE_INTEGRATION_RELEASE=$integration_race_release \
	run_theme preview integration-race 10 dracula >"$work/integration-race.out" \
	2>"$work/integration-race.err" &
integration_race_pid=$!
for attempt in {1..100}; do
	[[ -e $integration_race_ready ]] && break
	sleep 0.05
done
[[ -e $integration_race_ready ]]
printf 'external integration content\n' >"$config_home/ghostty/config.ghostty"
: >"$integration_race_release"
set +e
wait "$integration_race_pid"
integration_race_status=$?
set -e
[[ $integration_race_status -ne 0 ]]
grep -Fq 'refusing to overwrite it' "$work/integration-race.err"
grep -Fqx 'external integration content' "$config_home/ghostty/config.ghostty"
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)
grep -Fqx $'recovery\tnone' < <(run_theme recovery-status)

run_theme preview preview-expire 3 dracula >/dev/null 2>"$work/preview-expire.err"
[[ $(active_theme) == dracula ]]
wait_for_theme nord
for attempt in {1..100}; do
	[[ $(run_theme preview-status preview-expire | tail -n 1) == $'result\texpired\tpreview-expire' ]] && break
	sleep 0.05
done
[[ $(run_theme preview-status preview-expire | tail -n 1) == $'result\texpired\tpreview-expire' ]]

run_theme preview preview-stale 10 dracula >/dev/null 2>"$work/preview-stale.err"
printf '\n# external change\n' >>"$themes_file"
if run_theme revert preview-stale 2>"$work/stale.err"; then
	printf 'stale preview rollback overwrote an external change\n' >&2
	exit 1
fi
grep -Fq 'refusing to overwrite it' "$work/stale.err"
grep -Fqx '# external change' "$themes_file"
grep -Fqx $'preview-failed\tpreview-stale\tExternal changes prevented automatic rollback; recovery state was retained.' \
	< <(run_theme preview-status preview-stale)
abandon_output=$(run_theme abandon preview-stale)
grep -Fqx $'result\tabandon\tpreview-stale\tdracula' <<<"$abandon_output"
grep -Fqx '# external change' "$themes_file"
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
run_theme apply dracula >/dev/null 2>"$work/apply-dracula.err"
reset_output=$(run_theme reset 2>"$work/reset.err")
grep -Fqx $'result\treset\tnord\tdracula' <<<"$reset_output"
[[ $(active_theme) == nord ]]

reset_fixture
{
	printf '%s\n' '[active]' 'theme = "dracula"' '' '[appearance]' 'borderpx = 2' ''
	awk '
		$0 == "[theme.dracula]" { in_theme = 1 }
		in_theme && /^\[theme\./ && $0 != "[theme.dracula]" { exit }
		in_theme { print }
	' "$managed_file"
} >"$themes_file"
chmod 640 "$themes_file"
reset_output=$(run_theme reset 2>"$work/reset-custom.err")
grep -Fqx $'result\treset\tnord\tdracula' <<<"$reset_output"
[[ $(active_theme) == nord ]]
[[ $(stat -c %a "$themes_file") == 640 ]]
grep -Fqx '[theme.dracula]' "$themes_file"
grep -Fqx '[theme.nord]' "$themes_file"
grep -Fqx 'borderpx = 2' "$themes_file"

reset_fixture
if DWM_TEST_APPLY_FAIL_THEME=dracula run_theme preview preview-failed 10 dracula \
	>"$work/preview-failed.out" 2>"$work/preview-failed.err"; then
	printf 'failed preview was reported as successful\n' >&2
	exit 1
fi
grep -Fq 'did not converge; restoring the previous theme' "$work/preview-failed.err"
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)
run_theme apply dracula >/dev/null 2>"$work/apply-after-failed-preview.err"
[[ $(active_theme) == dracula ]]

reset_fixture
run_theme preview failed-rollback-keep 10 dracula >/dev/null 2>"$work/failed-rollback-preview.err"
if DWM_TEST_APPLY_FAIL_THEME=nord run_theme revert failed-rollback-keep \
	>"$work/failed-rollback-revert.out" 2>"$work/failed-rollback-revert.err"; then
	printf 'failed integration rollback was reported as successful\n' >&2
	exit 1
fi
grep -Fq 'theme rollback failed; recovery state was retained' "$work/failed-rollback-revert.err"
if run_theme keep failed-rollback-keep >"$work/failed-rollback-keep.out" \
	2>"$work/failed-rollback-keep.err"; then
	printf 'failed preview rollback was incorrectly confirmable\n' >&2
	exit 1
fi
grep -Fq 'rollback failed; refusing to confirm stale state' "$work/failed-rollback-keep.err"
run_theme revert failed-rollback-keep >/dev/null 2>"$work/failed-rollback-retry.err"
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
run_theme preview reused-token 5 dracula >/dev/null 2>"$work/reused-first.err"
run_theme keep reused-token >/dev/null
run_theme preview reused-token 10 nord >/dev/null 2>"$work/reused-second.err"
sleep 6
[[ $(active_theme) == nord ]]
grep -Fqx $'preview-active\treused-token\tnord' < <(run_theme preview-status reused-token)
run_theme revert reused-token >/dev/null
[[ $(active_theme) == dracula ]]

reset_fixture
run_theme preview durable-preview 10 dracula >/dev/null 2>"$work/durable-preview.err"
durable_prefix=$state_home/lyona/appearance/durable-preview.preview
[[ -f $durable_prefix.meta ]]
sed -i 's/^deadline=.*/deadline=0/' "$durable_prefix.meta"
rm -rf "$runtime_dir"
mkdir -p "$runtime_dir"
run_theme _resume-preview
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
run_theme preview startup-unconfirmed 10 dracula >/dev/null \
	2>"$work/startup-unconfirmed-preview.err"
run_theme _resume-preview
[[ $(active_theme) == nord ]]
grep -Fqx $'result\tnone' < <(run_theme preview-status)

reset_fixture
mkdir -p "$state_home/lyona/appearance"
printf 'orphan-preview\n' >"$state_home/lyona/appearance/preview.current"
grep -Fqx $'result\tnone' < <(run_theme preview-status)
[[ ! -e $state_home/lyona/appearance/preview.current ]]

reset_fixture
run_theme preview stale-keep 10 dracula >/dev/null 2>"$work/stale-keep-preview.err"
sed -i '0,/theme = "dracula"/s//theme = "nord"/' "$themes_file"
printf '\n# stale keep\n' >>"$themes_file"
if run_theme keep stale-keep 2>"$work/stale-keep.err"; then
	printf 'stale preview confirmation was accepted\n' >&2
	exit 1
fi
grep -Fq 'refusing to confirm stale state' "$work/stale-keep.err"
[[ ! -d $state_home/lyona/appearance/stale-keep.preview.claim ]]
if run_theme revert stale-keep 2>"$work/stale-keep-revert.err"; then
	printf 'stale preview rollback overwrote an external change\n' >&2
	exit 1
fi
grep -Fq 'refusing to overwrite it' "$work/stale-keep-revert.err"
[[ ! -d $state_home/lyona/appearance/stale-keep.preview.claim ]]
run_theme abandon stale-keep >"$work/stale-keep-abandon.out"
grep -Fqx $'result\tabandon\tstale-keep\tnord' "$work/stale-keep-abandon.out"
if ! grep -Fqx nord "$work/live-only.log"; then
	printf 'abandon did not live-converge the accepted source\n' >&2
	sed 's/^/live-only: /' "$work/live-only.log" >&2
	exit 1
fi
[[ $(grep -Fxc reload "$work/reload.log") == 1 ]]
run_theme apply nord >/dev/null 2>"$work/apply-after-abandon.err"
[[ $(active_theme) == nord ]]

reset_fixture
if DWM_TEST_LIVE_ONLY_FAIL_THEME=dracula run_theme apply dracula \
	>"$work/live-only-fail.out" 2>"$work/live-only-fail.err"; then
	printf 'failed final live convergence was reported as successful\n' >&2
	exit 1
fi
grep -Fq 'live convergence failed' "$work/live-only-fail.err"
[[ $(active_theme) == nord ]]
grep -Fqx $'recovery\tnone' < <(run_theme recovery-status)

reset_fixture
apply_live_ready=$work/apply-live-race.ready
apply_live_release=$work/apply-live-race.release
DWM_TEST_LIVE_ONLY_READY=$apply_live_ready DWM_TEST_LIVE_ONLY_RELEASE=$apply_live_release \
	run_theme apply dracula >"$work/apply-live-race.out" 2>"$work/apply-live-race.err" &
apply_live_pid=$!
for attempt in {1..100}; do
	[[ -e $apply_live_ready ]] && break
	sleep 0.05
done
[[ -e $apply_live_ready ]]
sed -i '0,/theme = "dracula"/s//theme = "nord"/' "$themes_file"
: >"$apply_live_release"
set +e
wait "$apply_live_pid"
apply_live_status=$?
set -e
[[ $apply_live_status -ne 0 ]]
grep -Fq 'changed during final live convergence' "$work/apply-live-race.err"
[[ ! -s $work/apply-live-race.out ]]
[[ $(active_theme) == nord ]]
grep -Fqx $'recovery\tnone' < <(run_theme recovery-status)

reset_fixture
failure_hash=$(sha256sum "$themes_file")
if DWM_TEST_APPLY_FAIL=1 run_theme apply dracula >"$work/fail.out" 2>"$work/fail.err"; then
	printf 'failed integration apply was reported as successful\n' >&2
	exit 1
fi
grep -Fq 'did not converge; restoring the previous theme' "$work/fail.err"
[[ $(sha256sum "$themes_file") == "$failure_hash" ]]
[[ -e $state_home/lyona/appearance/transaction.meta ]]
if [[ -s $work/fail.out ]]; then
	printf 'failed apply emitted a success protocol\n' >&2
	exit 1
fi
recover_output=$(run_theme recover 2>"$work/fail-recover.err")
grep -Fqx $'result\trecovered' <<<"$recover_output"
[[ ! -e $state_home/lyona/appearance/transaction.meta ]]

reset_fixture
signal_ready=$work/signal.ready
signal_release=$work/signal.release
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/apply.log \
	DWM_TEST_APPLY_READY=$signal_ready DWM_TEST_APPLY_WAIT=$signal_release \
	"$helper" apply dracula >"$work/signal.out" 2>"$work/signal.err" &
signal_pid=$!
for attempt in {1..100}; do
	[[ -e $signal_ready ]] && break
	sleep 0.05
done
[[ -e $signal_ready ]]
run_theme recovery-status >"$work/concurrent-recovery-status.out" &
recovery_status_pid=$!
sleep 0.1
if ! kill -0 "$recovery_status_pid" 2>/dev/null; then
	printf 'recovery status did not wait for the active transaction\n' >&2
	exit 1
fi
kill -TERM "$signal_pid"
: >"$signal_release"
set +e
wait "$signal_pid"
signal_status=$?
set -e
[[ $signal_status -eq 143 ]]
wait "$recovery_status_pid"
grep -Fqx $'recovery\tnone' "$work/concurrent-recovery-status.out"
[[ $(active_theme) == nord ]]
[[ ! -e $state_home/lyona/appearance/transaction.meta ]]
if [[ -s $work/signal.out ]]; then
	printf 'interrupted apply emitted a success protocol\n' >&2
	exit 1
fi

reset_fixture
finish_ready=$work/finish.ready
finish_release=$work/finish.release
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
	DWM_TEST_APPLY_LOG=$work/apply.log DWM_TEST_LIVE_ONLY_LOG=$work/live-only.log \
	DWM_TEST_RELOAD_LOG=$work/reload.log DWM_TEST_FINISH_READY=$finish_ready \
	DWM_TEST_FINISH_RELEASE=$finish_release \
	"$helper" apply dracula >"$work/finish.out" 2>"$work/finish.err" &
finish_pid=$!
for attempt in {1..100}; do
	[[ -e $finish_ready ]] && break
	sleep 0.05
done
[[ -e $finish_ready ]]
kill -TERM "$finish_pid"
set +e
wait "$finish_pid"
finish_status=$?
set -e
[[ $finish_status -eq 143 ]]
[[ ! -e $state_home/lyona/appearance/integration-transaction ]]
grep -Fqx $'recovery\tavailable\tapply\tdracula' < <(run_theme recovery-status)
run_theme recover >/dev/null
[[ $(active_theme) == nord ]]
grep -Fqx $'recovery\tnone' < <(run_theme recovery-status)

reset_fixture
rm "$themes_file"
run_theme preview preview-absent 10 dracula >/dev/null 2>"$work/preview-absent.err"
[[ -f $themes_file && $(active_theme) == dracula ]]
rm "$themes_file"
run_theme revert preview-absent >/dev/null
[[ ! -e $themes_file ]]
suppression_hash=$(sha256sum "$managed_file" | awk '{print $1}')
cmp -s <(printf '%s\n' "$suppression_hash") \
	"$state_home/lyona/appearance/integration-suppress"
grep -Fqx nord "$work/live-only.log"
[[ $(grep -Fxc reload "$work/reload.log") == 2 ]]

reset_fixture
ready=$work/interrupted.ready
release=$work/interrupted.release
child_pid_file=$work/interrupted.pid
HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_TEST_APPLY_LOG=$work/apply.log \
	DWM_TEST_APPLY_READY=$ready DWM_TEST_APPLY_WAIT=$release DWM_TEST_APPLY_PID=$child_pid_file \
	"$helper" apply dracula >"$work/interrupted.out" 2>"$work/interrupted.err" &
interrupted_pid=$!
for attempt in {1..100}; do
	[[ -e $ready && -s $child_pid_file ]] && break
	sleep 0.05
done
[[ -e $ready && -s $child_pid_file ]]
kill -KILL "$interrupted_pid"
kill -KILL "$(<"$child_pid_file")" 2>/dev/null || true
wait "$interrupted_pid" 2>/dev/null || true
[[ $(active_theme) == dracula ]]
grep -Fqx $'recovery\tavailable\tapply\tdracula' < <(run_theme recovery-status)
mkdir -p "$config_home/ghostty"
printf '# later external edit\n' >"$config_home/ghostty/active-theme.ghostty"
if run_theme recover >"$work/recover-external.out" 2>"$work/recover-external.err"; then
	printf 'interrupted recovery overwrote an integration edit with an unknown after-state\n' >&2
	exit 1
fi
grep -Fq 'integration file changed after the interrupted transaction' \
	"$work/recover-external.err"
rm "$config_home/ghostty/active-theme.ghostty"
recover_output=$(run_theme recover 2>"$work/recover.err")
grep -Fqx $'result\trecovered' <<<"$recover_output"
[[ $(active_theme) == nord ]]
grep -Fqx nord "$work/live-only.log"
grep -Fqx $'recovery\tnone' < <(run_theme recovery-status)

reset_fixture
run_theme mutation-ready
no_atomic_bin=$work/no-atomic-bin
real_mv=$(command -v mv)
mkdir -p "$no_atomic_bin"
cat >"$no_atomic_bin/mv" <<SH
#!/bin/sh
if [ "\${1:-}" = --help ]; then
	printf 'Usage: mv SOURCE DEST\n'
	exit 0
fi
exec "$real_mv" "\$@"
SH
chmod +x "$no_atomic_bin/mv"
if PATH="$no_atomic_bin:$PATH" run_theme mutation-ready; then
	printf 'missing atomic exchange support was reported mutation-ready\n' >&2
	exit 1
fi

foreign_parent=$work/foreign-theme-parent
foreign_theme=$foreign_parent/themes.toml
mkdir "$foreign_parent"
if ((UID == 0)); then
	chown 1 "$foreign_parent"
else
	foreign_parent=/tmp
	foreign_theme=$foreign_parent/.dwm-settings-theme-foreign-$UID-$$.toml
fi
if HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$foreign_theme \
	DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_APPEARANCE_APPLY_HELPER=$apply_stub DWM_APPEARANCE_RELOAD_HELPER=$reload_stub \
	DWM_TEST_APPLY_LOG=$work/apply.log DWM_TEST_RELOAD_LOG=$work/reload.log \
	"$helper" mutation-ready; then
	printf 'foreign-owned theme directory was reported mutation-ready\n' >&2
	exit 1
fi

mkdir -p "$work/unsafe-integration-target"
ln -s "$work/unsafe-integration-target" "$config_home/ghostty"
if run_theme mutation-ready; then
	printf 'symlinked integration directory was reported mutation-ready\n' >&2
	exit 1
fi
rm "$config_home/ghostty"
if HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_APPLY_HELPER=$work/missing-theme-apply \
	"$helper" mutation-ready; then
	printf 'missing apply helper was reported mutation-ready\n' >&2
	exit 1
fi
printf '\n[theme.invalid\n' >>"$themes_file"
if run_theme mutation-ready; then
	printf 'parser-invalid theme source was reported mutable\n' >&2
	exit 1
fi
reset_fixture
printf '\n[active]\ntheme = "dracula"\n' >>"$themes_file"
if run_theme mutation-ready; then
	printf 'duplicate active sections were reported mutable\n' >&2
	exit 1
fi
reset_fixture
sed -i '/^theme = "nord"/a theme = "dracula"' "$themes_file"
if run_theme mutation-ready; then
	printf 'duplicate active theme keys were reported mutable\n' >&2
	exit 1
fi
reset_fixture
sed -i '0,/theme = "nord"/s//theme = "dracula"/' "$themes_file"
sed -i '/^\[theme.nord\]$/,/^\[theme\./ { /^[[:space:]]*term_color15[[:space:]]*=/d; }' \
	"$themes_file"
if run_theme mutation-ready; then
	printf 'invalid managed-default collision was reported mutation-ready\n' >&2
	exit 1
fi
reset_fixture
chmod 500 "$config_home/lyona"
if run_theme mutation-ready; then
	printf 'non-writable theme directory was reported mutable\n' >&2
	exit 1
fi
chmod 700 "$config_home/lyona"
rm "$themes_file"
ln -s "$work/outside-themes.toml" "$themes_file"
cp "$themes_fixture" "$work/outside-themes.toml"
outside_hash=$(sha256sum "$work/outside-themes.toml")
symlink_apply_output=$(HOME=$home_dir XDG_CONFIG_HOME=$config_home XDG_DATA_HOME=$data_home \
	XDG_STATE_HOME=$state_home XDG_RUNTIME_DIR=$runtime_dir \
	DWM_APPEARANCE_THEMES_FILE=$themes_file DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	DWM_TEST_LIVE_LOG=$work/live.log PATH=$work/integration-bin:$PATH \
	"$repo/scripts/theme-apply.sh" 2>"$work/symlink-apply.err")
grep -Fqx "theme-apply: applied theme 'nord'" <<<"$symlink_apply_output"
[[ $(sha256sum "$work/outside-themes.toml") == "$outside_hash" ]]
if run_theme mutation-ready; then
	printf 'symlinked theme file was reported mutable\n' >&2
	exit 1
fi
if run_theme apply dracula 2>"$work/symlink.err"; then
	printf 'symlinked theme file was mutated\n' >&2
	exit 1
fi
grep -Fq 'theme file is not a regular file' "$work/symlink.err"
[[ $(sha256sum "$work/outside-themes.toml") == "$outside_hash" ]]

reset_fixture
ln "$themes_file" "$work/hardlink-themes.toml"
if run_theme mutation-ready; then
	printf 'hard-linked theme file was reported mutable\n' >&2
	exit 1
fi
if run_theme apply dracula 2>"$work/hardlink.err"; then
	printf 'hard-linked theme file was mutated\n' >&2
	exit 1
fi
grep -Fq 'theme file has multiple hard links' "$work/hardlink.err"

fallback_config=$work/fallback-config
fallback_home=$work/fallback-home
mkdir -p "$fallback_config" "$fallback_home"
if HOME=$fallback_home XDG_CONFIG_HOME=$fallback_config XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime_dir DWM_APPEARANCE_INTEGRATION_LOCK_HELD=1 \
	"$repo/scripts/theme-apply.sh" 8>&- >"$work/invalid-inherited-lock.out" \
	2>"$work/invalid-inherited-lock.err"; then
	printf 'theme apply accepted a missing caller-reported integration lock\n' >&2
	exit 1
fi
grep -Fqx 'theme-apply: caller-reported integration lock does not match descriptor 8' \
	"$work/invalid-inherited-lock.err"
fallback_output=$(HOME=$fallback_home XDG_CONFIG_HOME=$fallback_config XDG_DATA_HOME=$data_home \
	DISPLAY='' DBUS_SESSION_BUS_ADDRESS='' XDG_RUNTIME_DIR=$runtime_dir \
	DWM_TEST_LIVE_LOG=$work/live.log PATH=$work/integration-bin:$PATH \
	DWM_APPEARANCE_THEMES_FILE=$fallback_config/lyona/themes.toml \
	DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" 2>"$work/fallback.err")
grep -Fqx "theme-apply: applied theme 'nord'" <<<"$fallback_output"
# Either the palette's generated theme, or the built-in fallback when the
# generated one is not installed in this fixture.
grep -Eq '^gtk-theme-name="(Lyona-[a-z-]+|Adwaita-dark)"$' "$fallback_home/.gtkrc-2.0"

if (cd "$work" && HOME=$fallback_home XDG_CONFIG_HOME=$fallback_config XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=. DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" >"$work/apply-relative.out" 2>"$work/apply-relative.err"); then
	printf 'theme apply accepted a relative runtime directory\n' >&2
	exit 1
fi
grep -Fqx 'theme-apply: XDG_RUNTIME_DIR must be an absolute path' "$work/apply-relative.err"

invalid_source=$work/invalid-theme-source
mkdir "$invalid_source"
if HOME=$fallback_home XDG_CONFIG_HOME=$fallback_config XDG_DATA_HOME=$data_home \
	XDG_RUNTIME_DIR=$runtime_dir DWM_APPEARANCE_THEMES_FILE=$invalid_source \
	DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" >"$work/apply-invalid.out" 2>"$work/apply-invalid.err"; then
	printf 'theme apply accepted a nonregular user source\n' >&2
	exit 1
fi
grep -Fqx "theme-apply: user theme source is not a regular file: $invalid_source" \
	"$work/apply-invalid.err"

concurrent_config=$work/concurrent-config
concurrent_home=$work/concurrent-home
concurrent_runtime=$work/concurrent-runtime
theme_path=$work/theme-path
mkdir -p "$concurrent_config/ghostty" "$concurrent_config/kitty" "$concurrent_home" \
	"$concurrent_runtime" "$theme_path"
# The sealed PATH pins theme-apply.sh's dependency surface. mktemp and mv are
# in it because the GTK ini writers now stage into a temporary file and rename
# it over the target, rather than editing in place with sed -i.
for command_name in awk cat chmod dirname flock grep mkdir mktemp mv sed sha256sum stat; do
	ln -s "$(command -v "$command_name")" "$theme_path/$command_name"
done
printf '%s\n' 'font-size = 13' >"$concurrent_config/ghostty/config.ghostty"
printf '# kitty\n' >"$concurrent_config/kitty/kitty.conf"
PATH=$theme_path HOME=$concurrent_home XDG_CONFIG_HOME=$concurrent_config \
	XDG_RUNTIME_DIR=$concurrent_runtime DWM_APPEARANCE_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" >"$work/concurrent-a.out" 2>"$work/concurrent-a.err" &
concurrent_a=$!
PATH=$theme_path HOME=$concurrent_home XDG_CONFIG_HOME=$concurrent_config \
	XDG_RUNTIME_DIR=$concurrent_runtime DWM_APPEARANCE_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" >"$work/concurrent-b.out" 2>"$work/concurrent-b.err" &
concurrent_b=$!
wait "$concurrent_a"
wait "$concurrent_b"
[[ $(grep -Fc 'active-theme.ghostty' "$concurrent_config/ghostty/config.ghostty") == 1 ]]
[[ $(grep -Fxc 'include active-theme.conf' "$concurrent_config/kitty/kitty.conf") == 1 ]]

# #552: an empty config.ghostty still gets the theme include, and
# xfce4-terminal gets the palette with its cursor colour in use (xfconf, here a
# stub that logs its arguments).
empty_config=$work/empty-ghostty-config
empty_home=$work/empty-ghostty-home
mkdir -p "$empty_config/ghostty" "$empty_home"
: >"$empty_config/ghostty/config.ghostty"
printf '#!/bin/sh\nexit 0\n' >"$theme_path/xfce4-terminal"
cat >"$theme_path/xfconf-query" <<STUB
#!/bin/sh
case " \$* " in *" -s "*) printf '%s\\n' "\$*" >>"$work/xfconf.log" ;; *) exit 1 ;; esac
STUB
chmod +x "$theme_path/xfce4-terminal" "$theme_path/xfconf-query"
PATH=$theme_path HOME=$empty_home XDG_CONFIG_HOME=$empty_config \
	XDG_RUNTIME_DIR=$concurrent_runtime DWM_APPEARANCE_THEMES_FILE=$managed_file \
	"$repo/scripts/theme-apply.sh" >/dev/null 2>"$work/empty-ghostty.err"
[[ $(cat "$empty_config/ghostty/config.ghostty") == 'config-file = ?active-theme.ghostty' ]]
[[ -s $empty_config/ghostty/active-theme.ghostty ]]
grep -Fqx -- '-c xfce4-terminal -p /color-cursor-use-default -n -t bool -s false' "$work/xfconf.log"
grep -Fq -- '-c xfce4-terminal -p /color-cursor -n -t string -s #' "$work/xfconf.log"
grep -Fq -- '-c xfce4-terminal -p /color-palette -n -t string -s #' "$work/xfconf.log"
grep -Fqx -- "-c xfce4-terminal -p /font-name -n -t string -s MesloLGS Nerd Font Mono 11" "$work/xfconf.log"
rm -f "$theme_path/xfce4-terminal" "$theme_path/xfconf-query"

# S3-06 #304: cursor theme/size join Xft/DPI in the shared xsettingsd.conf
# writer, and a live X11 cursor refresh runs after apply. Lyona has no
# dwm-xsettings/STRICT_PERSONALIZATION machinery, so unlike upstream this
# failure is a warning, not a hard failure of the whole apply.
cursor_home=$work/cursor-home
cursor_config=$cursor_home/.config
mkdir -p "$cursor_config/lyona" "$cursor_home/.local/share"
cp "$themes_fixture" "$cursor_config/lyona/themes.toml"
chmod 640 "$cursor_config/lyona/themes.toml"
cursor_bin=$work/cursor-bin
mkdir -p "$cursor_bin"
for side_effect_command in dbus-update-activation-environment gsettings kitty pgrep qt6ct systemctl xfconf-query xrdb; do
	printf '#!/bin/sh\nexit 0\n' >"$cursor_bin/$side_effect_command"
	chmod +x "$cursor_bin/$side_effect_command"
done
cat >"$cursor_bin/xsettingsd" <<'SH'
#!/bin/sh
exit 0
SH
chmod +x "$cursor_bin/xsettingsd"
cursor_xsettingsd_config=$work/cursor-xsettingsd.conf
cursor_reload_ok=$work/cursor-reload-ok
cat >"$cursor_reload_ok" <<'SH'
#!/bin/sh
printf '%s %s\n' "$1" "$2" >>"${DWM_TEST_CURSOR_RELOAD_LOG:?}"
SH
chmod +x "$cursor_reload_ok"
PATH=$cursor_bin:$PATH HOME=$cursor_home XDG_CONFIG_HOME=$cursor_config \
	XDG_DATA_HOME=$cursor_home/.local/share XDG_RUNTIME_DIR=$runtime_dir \
	DWM_XSETTINGS_CONFIG=$cursor_xsettingsd_config \
	DWM_APPEARANCE_CURSOR_HELPER=$cursor_reload_ok \
	DWM_TEST_CURSOR_RELOAD_LOG=$work/cursor-reload.log \
	DISPLAY=:0 \
	"$repo/scripts/theme-apply.sh" >"$work/cursor-apply.out" 2>"$work/cursor-apply.err"
grep -Eq '^Gtk/CursorThemeName "' "$cursor_xsettingsd_config"
grep -Eq '^Gtk/CursorThemeSize [0-9]+$' "$cursor_xsettingsd_config"
[[ -s $work/cursor-reload.log ]]

# S11-02 (upstream #351): the GTK theme is broadcast next to the cursor theme, so
# GTK 3 applications that are already running repaint on a theme switch.
grep -Eq '^Net/ThemeName "[^"]+"$' "$cursor_xsettingsd_config"
broadcast_theme=$(sed -n 's/^Net\/ThemeName "\(.*\)"$/\1/p' "$cursor_xsettingsd_config")
grep -Fqx "gtk-theme-name=$broadcast_theme" "$cursor_config/gtk-3.0/settings.ini"
[[ $(grep -c '^Net/ThemeName ' "$cursor_xsettingsd_config") == 1 ]]

cursor_reload_fail=$work/cursor-reload-fail
cat >"$cursor_reload_fail" <<'SH'
#!/bin/sh
exit 1
SH
chmod +x "$cursor_reload_fail"
PATH=$cursor_bin:$PATH HOME=$cursor_home XDG_CONFIG_HOME=$cursor_config \
	XDG_DATA_HOME=$cursor_home/.local/share XDG_RUNTIME_DIR=$runtime_dir \
	DWM_XSETTINGS_CONFIG=$cursor_xsettingsd_config \
	DWM_APPEARANCE_CURSOR_HELPER=$cursor_reload_fail \
	DISPLAY=:0 \
	"$repo/scripts/theme-apply.sh" >"$work/cursor-apply-fail.out" 2>"$work/cursor-apply-fail.err"
grep -Fq 'theme-apply: live X11 cursor refresh failed' "$work/cursor-apply-fail.err"

# S11-02: the broadcast replaces its own line, keeps the other keys, escapes a
# quote or backslash, refuses a name that could break the line, and follows the
# icon theme (set, replaced, and removed again once the baseline was empty).
apply_for_xsettings() {
	PATH=$cursor_bin:$PATH HOME=$cursor_home XDG_CONFIG_HOME=$cursor_config \
		XDG_DATA_HOME=$cursor_home/.local/share XDG_RUNTIME_DIR=$runtime_dir \
		DWM_XSETTINGS_CONFIG=$cursor_xsettingsd_config \
		DWM_APPEARANCE_CURSOR_HELPER=$cursor_reload_ok \
		DWM_TEST_CURSOR_RELOAD_LOG=$work/cursor-reload.log \
		DISPLAY=:0 \
		"$repo/scripts/theme-apply.sh" >"$work/xs-apply.out" 2>"$work/xs-apply.err"
}
printf 'Xft/DPI 96\n' >>"$cursor_xsettingsd_config"

printf 'toolkit-protocol\t1\t0\ngtk\tFirst Theme\nicon\tFirst Icons\n' >"$cursor_config/lyona/personalization.conf"
apply_for_xsettings
grep -Fqx 'Net/ThemeName "First Theme"' "$cursor_xsettingsd_config"
grep -Fqx 'Net/IconThemeName "First Icons"' "$cursor_xsettingsd_config"

printf 'toolkit-protocol\t1\t0\ngtk\tSecond Theme\nicon\tSecond Icons\n' >"$cursor_config/lyona/personalization.conf"
apply_for_xsettings
grep -Fqx 'Net/ThemeName "Second Theme"' "$cursor_xsettingsd_config"
grep -Fqx 'Net/IconThemeName "Second Icons"' "$cursor_xsettingsd_config"
[[ $(grep -c '^Net/ThemeName ' "$cursor_xsettingsd_config") == 1 ]]
[[ $(grep -c '^Net/IconThemeName ' "$cursor_xsettingsd_config") == 1 ]]
grep -Fqx 'Xft/DPI 96' "$cursor_xsettingsd_config"
grep -Eq '^Gtk/CursorThemeName "' "$cursor_xsettingsd_config"

printf 'toolkit-protocol\t1\t0\ngtk\tWe"ird\\Name\n' >"$cursor_config/lyona/personalization.conf"
apply_for_xsettings
grep -Fqx 'Net/ThemeName "We\"ird\\Name"' "$cursor_xsettingsd_config" ||
	{
		cat "$cursor_xsettingsd_config" >&2
		exit 1
	}

# A name that would end the line early is refused, and the previous value stays.
printf 'toolkit-protocol\t1\t0\ngtk\tGood Theme\n' >"$cursor_config/lyona/personalization.conf"
apply_for_xsettings
grep -Fqx 'Net/ThemeName "Good Theme"' "$cursor_xsettingsd_config"
# (personalization.conf already refuses values over 128 characters; the length limit
# in theme-apply.sh covers a gtk_theme that comes from themes.toml instead.)
printf 'toolkit-protocol\t1\t0\ngtk\tBad\rName\n' >"$cursor_config/lyona/personalization.conf"
apply_for_xsettings
grep -Fq 'not broadcasting an invalid GTK theme name' "$work/xs-apply.err"
grep -Fqx 'Net/ThemeName "Good Theme"' "$cursor_xsettingsd_config"

# Title bars (#534): read from [appearance], set by changing only those two
# lines, the user file made from the shipped one first, refused during a theme
# preview.
tb=$work/titlebars
mkdir -p "$tb/config/lyona" "$tb/state" "$tb/run"
chmod 700 "$tb/run"
run_titlebars() {
	HOME=$home_dir XDG_CONFIG_HOME=$tb/config XDG_STATE_HOME=$tb/state XDG_RUNTIME_DIR=$tb/run \
		DWM_APPEARANCE_THEMES_FILE=$tb/config/lyona/themes.toml DWM_APPEARANCE_MANAGED_THEMES_FILE=$managed_file \
		DWM_APPEARANCE_RELOAD_HELPER=$reload_stub DWM_TEST_RELOAD_LOG=$tb/reload.log \
		"$helper" "$@"
}
grep -q '^titlebars' "$managed_file" || printf '\n[appearance]\nborderpx = 1\n' >>"$managed_file"
[[ $(run_titlebars titlebars-status) == "$(printf 'appearance-titlebars-protocol\t1\t0\ntitlebars\t0\t511')" ]] ||
	{
		printf 'titlebars status without a user file: %s\n' "$(run_titlebars titlebars-status)" >&2
		exit 1
	}
run_titlebars titlebars 1 6 >"$tb/out"
grep -Fqx "$(printf 'result\ttitlebars\t1\t6')" "$tb/out"
grep -Fqx 'titlebars = 1' "$tb/config/lyona/themes.toml"
grep -Fqx 'titlebar_tags = 6' "$tb/config/lyona/themes.toml"
[[ $(run_titlebars titlebars-status | tail -1) == "$(printf 'titlebars\t1\t6')" ]]
[[ -s $tb/reload.log ]]
# Everything else in the file is the shipped file's.
diff <(grep -v '^titlebar' "$tb/config/lyona/themes.toml") <(grep -v '^titlebar' "$managed_file") >/dev/null ||
	{
		printf 'titlebars changed other lines\n' >&2
		exit 1
	}
# A trailing comment is kept, and only the two keys change.
printf '[appearance]\nborderpx = 2\ntitlebars = 0   # mine\ntitlebar_tags = 511\n\n[active]\ntheme = "nord"\n' >"$tb/config/lyona/themes.toml"
run_titlebars titlebars 1 3 >/dev/null
[[ $(cat "$tb/config/lyona/themes.toml") == "$(printf '[appearance]\nborderpx = 2\ntitlebars = 1   # mine\ntitlebar_tags = 3\n\n[active]\ntheme = "nord"')" ]] ||
	{
		printf 'titlebars edit: %s\n' "$(cat "$tb/config/lyona/themes.toml")" >&2
		exit 1
	}
# Bad values, and a change while a toolkit preview is armed, are refused, with
# the file unchanged.
before=$(cat "$tb/config/lyona/themes.toml")
if run_titlebars titlebars 2 3 2>/dev/null; then
	printf 'titlebars accepted 2\n' >&2
	exit 1
fi
if run_titlebars titlebars 1 0 2>/dev/null; then
	printf 'titlebars accepted mask 0\n' >&2
	exit 1
fi
if run_titlebars titlebars 1 512 2>/dev/null; then
	printf 'titlebars accepted mask 512\n' >&2
	exit 1
fi
mkdir -p "$tb/state/lyona/appearance/toolkit"
printf 'token\n' >"$tb/state/lyona/appearance/toolkit/preview.current"
if run_titlebars titlebars 0 511 2>"$tb/err"; then
	printf 'titlebars changed during a toolkit preview\n' >&2
	exit 1
fi
grep -q 'toolkit preview' "$tb/err"
[[ $(cat "$tb/config/lyona/themes.toml") == "$before" ]]
rm -f "$tb/state/lyona/appearance/toolkit/preview.current"

printf 'dwm settings theme tests passed\n'
