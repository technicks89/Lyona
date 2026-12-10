#!/usr/bin/env bash
set -euo pipefail

# A host name change (#579): the display manager stores the X cookie under the
# host name (FamilyLocal), and clients look it up under the current one, so
# after a change new X clients are refused. dwm-settings-display
# xauth-hostname adds the cookie under the current name. Against a real X
# server (a private Xvfb that requires the cookie), with the helper and the
# clients in a UTS namespace of their own, where the host name can change
# without root. Skipped where any of that is missing.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
helper=$repo/scripts/dwm-settings-display

for tool in Xvfb xauth xprop unshare python3 od; do
	command -v "$tool" >/dev/null 2>&1 || {
		printf 'SKIP: xauth-hostname (%s is not installed)\n' "$tool"
		exit 0
	}
done
unshare -Ur --uts python3 -I -c 'import socket; socket.sethostname("lyona-probe")' 2>/dev/null || {
	printf 'SKIP: xauth-hostname (no user and UTS namespaces here)\n'
	exit 0
}

cookie=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
stale=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
old_name=lyona-before
new_name=lyona-after

# A private Xvfb on a display number nothing uses. Another test can take the
# same number between the check and the start: then this Xvfb exits, and the
# next number is tried. Ready only once a client gets in with this run's
# cookie, so a competing server is never mistaken for it.
number=
for candidate in $(seq 90 140); do
	[[ -e /tmp/.X11-unix/X$candidate || -e /tmp/.X$candidate-lock ]] && continue
	rm -f "$work/server"
	xauth -q -f "$work/server" add ":$candidate" . "$cookie" 2>/dev/null
	Xvfb ":$candidate" -auth "$work/server" -nolisten tcp >/dev/null 2>&1 &
	xvfb=$!
	cleanup_add "kill $xvfb 2>/dev/null || :"
	for _ in $(seq 100); do
		kill -0 "$xvfb" 2>/dev/null || break
		if XAUTHORITY=$work/server xprop -display ":$candidate" -root -len 0 WM_NAME >/dev/null 2>&1; then
			number=$candidate
			break
		fi
		sleep 0.05
	done
	[[ -n $number ]] && break
	kill "$xvfb" 2>/dev/null || :
	wait "$xvfb" 2>/dev/null || :
done
[[ -n $number ]] || fail 'no private Xvfb could start'

as_host() { # NAME COMMAND...: COMMAND with the host name NAME, as the session runs it
	local name=$1
	shift
	env -i PATH="$PATH" HOME="$work/home" TMPDIR="$work/tmp" DISPLAY=":$number" XAUTHORITY="$work/client" \
		unshare -Ur --uts python3 -I -c '
import os, socket, sys
socket.sethostname(sys.argv[1])
os.execvp(sys.argv[2], sys.argv[2:])
' "$name" "$@"
}
connects() { # NAME: whether a new client gets in with the host name NAME
	as_host "$1" xprop -root -len 0 WM_NAME >/dev/null 2>&1
}
mkdir -p "$work/home" "$work/tmp"

# The session's file: the cookie under the old name, and a stale one from an
# earlier session under another, which the server does not take.
xauth -q -f "$work/client" add "lyona-earlier/unix:$number" MIT-MAGIC-COOKIE-1 "$stale" 2>/dev/null
xauth -q -f "$work/client" add "$old_name/unix:$number" MIT-MAGIC-COOKIE-1 "$cookie" 2>/dev/null
connects "$old_name" || fail 'a client was refused before the host name changed'
[[ $(as_host "$old_name" "$helper" xauth-hostname) == $'xauth-hostname\tcurrent' ]] ||
	fail 'xauth-hostname changed a file that already worked'

# The host name changes: new clients are refused, as in a session.
if connects "$new_name"; then
	fail 'a client got in under the new host name without its cookie: the test proves nothing'
fi
result=$(as_host "$new_name" "$helper" xauth-hostname)
[[ $result == $'xauth-hostname\tadded' ]] || fail "xauth-hostname: expected added, got: $result"
connects "$new_name" || fail 'a client was still refused after xauth-hostname'
grep -Fq "$cookie" <<<"$(xauth -f "$work/client" list "$new_name/unix:$number")" ||
	fail 'the cookie added is not the one the server takes'
! grep -Fq "$stale" <<<"$(xauth -f "$work/client" list "$new_name/unix:$number")" ||
	fail 'the stale cookie was added under the new name'
connects "$old_name" || fail 'the entry for the old name was lost'
[[ $(as_host "$new_name" "$helper" xauth-hostname) == $'xauth-hostname\tcurrent' ]] ||
	fail 'xauth-hostname run again did not find it done'

# No cookie the server takes: nothing is added.
rm -f "$work/client"
xauth -q -f "$work/client" add "$old_name/unix:$number" MIT-MAGIC-COOKIE-1 "$stale" 2>/dev/null
result=$(as_host "$new_name" "$helper" xauth-hostname)
[[ $result == $'xauth-hostname\tnone' ]] || fail "xauth-hostname with only a stale cookie: got $result"
[[ -z $(xauth -f "$work/client" list "$new_name/unix:$number") ]] || fail 'a cookie the server refuses was added'

# Not a local display: left alone.
result=$(env -i PATH="$PATH" HOME="$work/home" DISPLAY="otherhost:$number" XAUTHORITY="$work/client" \
	"$helper" xauth-hostname)
[[ $result == $'xauth-hostname\tskipped' ]] || fail "xauth-hostname with a remote display: got $result"

# The copies of the cookie it tried with are gone.
[[ -z $(find "$work/tmp" -mindepth 1 -print -quit) ]] || fail "xauth-hostname left files behind: $(ls "$work/tmp")"

printf 'X cookie after a host name change: PASS\n'
