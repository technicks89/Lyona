#!/usr/bin/env bash
# shellcheck disable=SC2016 # the stand-ins' bodies expand when they run
set -euo pipefail

# One owner of the display layout on hotplug (#579): autorandr's block.d hook
# blocks the profiles of autorandr.service's batch run (AUTORANDR_BATCH_PID)
# on a display whose dwm-lid-watch runs (its lock held), and nothing else:
# lid-sync's own autorandr --change, a run you start yourself, a display with
# no watcher, and root all go through. autorandr blocks a profile when a block
# script exits 0.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
hook=$repo/config/autorandr/40-lyona-lid-sync
watch=$repo/scripts/dwm-lid-watch
mkdir -p "$work/run" "$work/bin"
chmod 700 "$work/run"

hook_status() { # [NAME=VALUE...]: the hook's exit status, in a clean environment
	local status=0
	env -i PATH="$work/bin:/usr/bin:/bin" XDG_RUNTIME_DIR="$work/run" "$@" "$hook" </dev/null >/dev/null 2>&1 ||
		status=$?
	printf '%s\n' "$status"
}
expect() { # STATUS WHAT [NAME=VALUE...]
	local want=$1 what=$2 got
	shift 2
	got=$(hook_status "$@")
	[[ $got == "$want" ]] || fail "40-lyona-lid-sync: $what: exit $got, expected $want"
}
hold() { # LOCK: held until release, by the process release stops (flock CMD
	# would leave CMD holding it)
	(
		exec 9>>"$1"
		flock -x 9
		exec sleep 60
	) &
	holder=$!
	cleanup_add "kill $holder 2>/dev/null || :"
	for _ in $(seq 50); do
		flock -n -s "$1" true 2>/dev/null || return 0
		sleep 0.02
	done
	fail "could not hold $1"
}
release() {
	kill "$holder" 2>/dev/null || :
	wait "$holder" 2>/dev/null || :
}

lock=$work/run/lyona-lid-watch._0.lock
batch=(AUTORANDR_BATCH_PID=4242 DISPLAY=:0)

# No watcher: never blocked.
expect 1 'no lock file' "${batch[@]}"
(umask 077 && : >"$lock")
expect 1 'a lock nobody holds' "${batch[@]}"

hold "$lock"
expect 0 "the service's run, watcher running" "${batch[@]}"
expect 1 "lid-sync's own run (no AUTORANDR_BATCH_PID)" DISPLAY=:0
expect 1 'another display' AUTORANDR_BATCH_PID=4242 DISPLAY=:1
expect 1 'no DISPLAY' AUTORANDR_BATCH_PID=4242
# The lid rules turned off (follow_lid=false): lid-sync applies nothing, so
# autorandr keeps the change.
mkdir -p "$work/config/lyona"
for off in false off no 0 ' FALSE '; do
	printf 'follow_lid=%s\n' "$off" >"$work/config/lyona/display.conf"
	expect 1 "follow_lid=$off" "${batch[@]}" XDG_CONFIG_HOME="$work/config"
done
printf 'follow_lid=true\n' >"$work/config/lyona/display.conf"
expect 0 'follow_lid=true' "${batch[@]}" XDG_CONFIG_HOME="$work/config"
mkdir -p "$work/home/.config/lyona"
printf 'follow_lid=false\n' >"$work/home/.config/lyona/display.conf"
expect 1 'follow_lid=false under HOME' "${batch[@]}" HOME="$work/home"
# Never as root (#529).
cat >"$work/bin/id" <<'SH'
#!/bin/sh
[ "$1" = -u ] && { echo 0; exit 0; }
exec /usr/bin/id "$@"
SH
chmod +x "$work/bin/id"
expect 1 'root' "${batch[@]}"
rm -f "$work/bin/id"
# The probe leaves the lock as it was.
! flock -n -s "$lock" true 2>/dev/null || fail '40-lyona-lid-sync: the held lock was let go'
release

# The session's DISPLAY had a screen number, which autorandr leaves out.
rm -f "$lock"
(umask 077 && : >"$work/run/lyona-lid-watch._0.0.lock")
hold "$work/run/lyona-lid-watch._0.0.lock"
expect 0 'a session DISPLAY of :0.0' "${batch[@]}"
release
rm -f "$work/run/lyona-lid-watch._0.0.lock"

# A link in place of the lock file is not trusted.
ln -s /etc/hostname "$lock"
expect 1 'a symbolic link' "${batch[@]}"
rm -f "$lock"

# Against the real watcher: the hook finds the lock it holds, and lets go of
# the display once the watcher ends with it.
: >"$work/x-alive"
mkdir -p "$work/drm/card0-eDP-1"
cat >"$work/bin/dbus-monitor" <<'SH'
#!/bin/sh
exec sleep 60
SH
cat >"$work/bin/udevadm" <<'SH'
#!/bin/sh
exec sleep 60
SH
cat >"$work/bin/xprop" <<'SH'
#!/bin/sh
while [ -e "$STUB_DIR/x-alive" ]; do sleep 0.05; done
SH
cat >"$work/helper" <<'SH'
#!/bin/sh
printf 'lid-sync\tunchanged\n'
SH
chmod +x "$work/bin/"* "$work/helper"
env PATH="$work/bin:$PATH" STUB_DIR="$work" DISPLAY=:0 XDG_RUNTIME_DIR="$work/run" \
	DWM_LID_WATCH_DRM_DIR="$work/drm" DWM_LID_WATCH_HELPER="$work/helper" "$watch" &
watcher=$!
cleanup_add "rm -f $work/x-alive; kill $watcher 2>/dev/null || :"
for _ in $(seq 100); do
	[[ -e $lock ]] && ! flock -n -s "$lock" true 2>/dev/null && break
	sleep 0.05
done
expect 0 'the real watcher running' "${batch[@]}"
rm -f "$work/x-alive"
wait "$watcher" 2>/dev/null || :
expect 1 'the real watcher gone' "${batch[@]}"

printf 'autorandr lid-sync block hook: PASS\n'
