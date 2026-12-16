#!/usr/bin/env bash
# Covers scripts/lyona-x-server (#599), which switches the X server between
# Arch's Xorg and XLibre, and the package map's choice of names for it.
#
# pacman, pacman-key, gpg and curl are stubs that keep their state in files:
# the installed packages (and which are dependencies), the packages the
# repositories have (XLibre's only while pacman.conf has [xlibre-stable]),
# and the keyring. This covers every way a switch can refuse or fail, which a
# real repository cannot be made to do; a real round trip against XLibre's
# repository is the PR's container check.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

helper="$repo/scripts/lyona-x-server"
assert_executable "$helper"
fingerprint=0C92313001CFCA27627B9098B97F7C613F359424
bin="$work/bin"
mkdir -p "$bin"

cat >"$bin/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF

# The state: installed (NAME dep|explicit per line), xorg.sync and
# xlibre.sync (the repositories' packages), keyring (FINGERPRINT per line),
# and flags: fail-swap, fail-partway, fail-sync, no-keyserver, wrong-key,
# no-lsign, extra-key, two-primaries, fail-backup, fail-restore, fail-record,
# no-delete-extra, list-fails-after, fail-asdeps, show-keys-fails.
cat >"$bin/pacman" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
printf 'pacman %s\n' "$*" >>"$state/calls.log"
conf=${LYONA_X_SERVER_PACMAN_CONF:?}
installed() { cut -d' ' -f1 "$state/installed"; }
in_sync() {
	grep -Fxq -- "$1" "$state/xorg.sync" && return 0
	grep -Fxq '[xlibre-stable]' "$conf" && grep -Fxq -- "$1" "$state/xlibre.sync"
}
remove() { grep -v -x -e "$1 dep" -e "$1 explicit" "$state/installed" >"$state/installed.new" || true; mv "$state/installed.new" "$state/installed"; }
# The package a target replaces: its counterpart in the other server.
replaced() {
	case $1 in
	xlibre-xserver) echo xorg-server ;;
	xlibre-xserver-*) echo "xorg-server-${1#xlibre-xserver-}" ;;
	xlibre-input-*) echo "xf86-input-${1#xlibre-input-}" ;;
	xlibre-video-*) echo "xf86-video-${1#xlibre-video-}" ;;
	xorg-server) echo xlibre-xserver ;;
	xorg-server-*) echo "xlibre-xserver-${1#xorg-server-}" ;;
	xf86-input-*) echo "xlibre-input-${1#xf86-input-}" ;;
	xf86-video-*) echo "xlibre-video-${1#xf86-video-}" ;;
	esac
}
args=()
for arg; do
	case $arg in
	--noconfirm | --ask=* | --) ;;
	*) args+=("$arg") ;;
	esac
done
set -- "${args[@]}"
case $1 in
-Qq)
	if (($# == 1)); then installed; exit 0; fi
	installed | grep -Fxq -- "$2"
	;;
-Qqd) grep -Fxq -- "$2 dep" "$state/installed" ;;
-Si) in_sync "$2" ;;
-Sy) [[ ! -e $state/fail-sync ]] ;;
-Syu)
	shift
	[[ ! -e $state/fail-swap ]] || exit 1
	# Cut off part-way: the first package replaced is gone, nothing installed.
	if [[ -e $state/fail-partway ]]; then
		remove "$(replaced "$1")"
		exit 1
	fi
	for target; do in_sync "$target" || exit 1; done
	for target; do
		old=$(replaced "$target")
		[[ -z $old ]] || remove "$old"
		remove "$target"
		echo "$target explicit" >>"$state/installed"
	done
	;;
-R)
	shift
	for target; do remove "$target"; done
	;;
-D)
	[[ ! -e $state/fail-asdeps ]] || exit 1
	shift 2
	for target; do
		remove "$target"
		echo "$target dep" >>"$state/installed"
	done
	;;
*) exit 2 ;;
esac
EOF

cat >"$bin/pacman-key" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
printf 'pacman-key %s\n' "$*" >>"$state/calls.log"
fpr=0C92313001CFCA27627B9098B97F7C613F359424
[[ ! -e $state/wrong-key ]] || fpr=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
case $1 in
--recv-keys)
	[[ ! -e $state/no-keyserver ]] || exit 1
	echo "$fpr" >>"$state/keyring"
	;;
--add)
	echo "$fpr" >>"$state/keyring"
	[[ ! -e $state/extra-key ]] || echo BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB >>"$state/keyring"
	;;
--lsign-key) [[ ! -e $state/no-lsign ]] ;;
--delete)
	[[ ! -e $state/no-delete-extra || $2 != BBBB* ]] || exit 1
	grep -v -x -e "$2" "$state/keyring" >"$state/keyring.new" || true
	mv "$state/keyring.new" "$state/keyring"
	;;
esac
EOF

cat >"$bin/gpg" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
key() { printf 'pub:-:255:22:%s:1781921437::::\nfpr:::::::::%s:\n' "${1: -16}" "$1"; }
# A downloaded key file, read without importing it.
if [[ " $* " == *' --show-keys '* ]]; then
	[[ ! -e $state/show-keys-fails ]] || exit 2
	if [[ -e $state/wrong-key ]]; then key AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA; else key 0C92313001CFCA27627B9098B97F7C613F359424; fi
	[[ ! -e $state/extra-key ]] || key BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB
	exit 0
fi
want=${*: -1}
[[ $want == --list-keys ]] && want=
# The whole keyring cannot be listed once a key is in it.
[[ -n $want || ! -e $state/list-fails-after || ! -s $state/keyring ]] || exit 2
while read -r fpr; do
	[[ -n $fpr ]] || continue
	[[ -z $want || ${fpr^^} == "${want^^}" || -e $state/wrong-key ]] || continue
	printf 'pub:-:255:22:%s:1781921437::::\nfpr:::::::::%s:\n' "${fpr: -16}" "$fpr"
	# Asked for the pinned key, a second primary key answers too.
	[[ -z $want || ! -e $state/two-primaries ]] ||
		printf 'pub:-:255:22:CCCCCCCCCCCCCCCC:1781921437::::\nfpr:::::::::CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC:\n'
done <"$state/keyring"
EOF

# install, failing on request for the pacman.conf backup (fail-backup), for
# restoring it (fail-restore), or for the switch record (fail-record).
cat >"$bin/install" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
case ${*: -1} in
*.lyona-backup-*) [[ ! -e $state/fail-backup ]] || exit 1 ;;
*/x-server-switch.new) [[ ! -e $state/fail-record ]] || exit 1 ;;
esac
case ${*: -2:1} in *.lyona-backup-*) [[ ! -e $state/fail-restore ]] || exit 1 ;; esac
exec /usr/bin/install "$@"
EOF

cat >"$bin/pacman-conf" <<'EOF'
#!/bin/sh
echo /nonexistent/gnupg
EOF

cat >"$bin/curl" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
printf 'curl %s\n' "$*" >>"$state/calls.log"
[[ ! -e $state/no-curl ]] || exit 22
while (($# > 0)); do
	[[ $1 == -o ]] && { echo 'armored key' >"$2"; exit 0; }
	shift
done
EOF
chmod +x "$bin"/*

pacman_conf_text() {
	printf '%s\n' '[options]' 'HoldPkg = pacman glibc' '' '[core]' 'Include = /etc/pacman.d/mirrorlist' '' \
		'[extra]' 'Include = /etc/pacman.d/mirrorlist'
}

# A fresh machine: Xorg's server, its Xvfb (a dependency), libinput and
# amdgpu; the repositories have every counterpart.
case_count=0
new_case() {
	case_count=$((case_count + 1))
	state="$work/case-$case_count-$1"
	mkdir -p "$state"
	pacman_conf_text >"$state/pacman.conf"
	printf '%s\n' 'xorg-server explicit' 'xorg-server-common dep' 'xorg-server-xvfb dep' \
		'xf86-input-libinput dep' 'xf86-video-amdgpu explicit' 'xorg-xinit explicit' >"$state/installed"
	printf '%s\n' xorg-server xorg-server-common xorg-server-xvfb xf86-input-libinput xf86-video-amdgpu \
		xf86-video-qxl xorg-xinit >"$state/xorg.sync"
	printf '%s\n' xlibre-xserver xlibre-xserver-common xlibre-xserver-xvfb xlibre-input-libinput \
		xlibre-video-amdgpu xlibre-video-qxl xlibre-meta >"$state/xlibre.sync"
	: >"$state/keyring"
	: >"$state/calls.log"
}

run() { # ARGS... (output in $state/out)
	local status=0
	env PATH="$bin:$PATH" LYONA_TEST_STATE="$state" LYONA_X_SERVER_PACMAN_CONF="$state/pacman.conf" \
		LYONA_X_SERVER_STATE_DIR="${state_dir:-$state/lib}" \
		LYONA_X_SERVER_MACHINE="${machine:-x86_64}" LYONA_X_SERVER_NONINTERACTIVE=1 \
		"$helper" "$@" >"$state/out" 2>&1 || status=$?
	return "$status"
}

installed_has() { grep -Fxq -- "$1" "$state/installed"; }
no_backup() {
	[[ -z $(find "$state" -name 'pacman.conf.lyona-backup-*' -print -quit) ]] ||
		fail "$1: a pacman.conf backup was left"
}

# ── status and plan on an Xorg machine ───────────────────────────────────

new_case status
run status || fail 'status failed'
assert_line "$state/out" 'x-server: xorg'
assert_line "$state/out" 'xlibre-repo: none'
run plan xlibre || fail 'plan xlibre failed without the repository'
assert_contains "$state/out" 'xorg-server -> xlibre-xserver'
assert_contains "$state/out" 'xorg-server-common -> xlibre-xserver-common'
assert_contains "$state/out" 'xf86-video-amdgpu -> xlibre-video-amdgpu'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'plan changed pacman.conf'
assert_no_line "$state/calls.log" 'pacman -Sy'

# ── use xlibre: key, repository, one swap transaction ────────────────────

run use xlibre || fail "use xlibre failed: $(cat "$state/out")"
assert_contains "$state/calls.log" "pacman-key --recv-keys $fingerprint --keyserver keyserver.ubuntu.com"
assert_contains "$state/calls.log" "pacman-key --lsign-key $fingerprint"
assert_contains "$state/pacman.conf" '# Lyona: the XLibre X server (lyona-x-server, #599)'
assert_line "$state/pacman.conf" '[xlibre-stable]'
# shellcheck disable=SC2016 # pacman's $arch
assert_line "$state/pacman.conf" 'Server = https://packages.xlibre.net/arch/stable/$arch'
# After Arch's repositories, as XLibre asks.
[[ $(grep -n '^\[' "$state/pacman.conf" | tail -n 1) == *'[xlibre-stable]' ]] ||
	fail '[xlibre-stable] is not the last repository'
# One transaction for every package, upgrading the system with it, with the
# conflict questions answered.
swap=$(grep '^pacman -Syu' "$state/calls.log")
[[ $(wc -l <<<"$swap") == 1 ]] || fail "not one swap transaction: $swap"
for package in xlibre-xserver xlibre-xserver-common xlibre-xserver-xvfb xlibre-input-libinput xlibre-video-amdgpu; do
	[[ " $swap " == *" $package "* ]] || fail "the swap left out $package: $swap"
	grep -q "^$package " "$state/installed" || fail "$package was not installed"
done
[[ $swap == *--ask=4* && $swap == *--noconfirm* ]] || fail "the swap does not answer the conflict questions: $swap"
for package in xorg-server xorg-server-common xorg-server-xvfb xf86-input-libinput xf86-video-amdgpu; do
	! grep -q "^$package " "$state/installed" || fail "$package is still installed"
done
# Dependencies stay dependencies; what was explicit stays explicit.
installed_has 'xlibre-xserver-xvfb dep' || fail 'Xvfb was not kept a dependency'
installed_has 'xlibre-input-libinput dep' || fail 'libinput was not kept a dependency'
installed_has 'xlibre-video-amdgpu explicit' || fail 'amdgpu became a dependency'
installed_has 'xorg-xinit explicit' || fail 'a client tool was touched'
assert_contains "$state/out" 'sudo lyona-x-server use xorg'
[[ ! -e $state/lib/x-server-switch ]] || fail 'a finished switch left its record'
run status || fail 'status failed on XLibre'
assert_line "$state/out" 'x-server: xlibre'
assert_line "$state/out" 'xlibre-repo: lyona'

# Again: nothing to swap, the repository is not added twice.
: >"$state/calls.log"
run use xlibre || fail 'a second use xlibre failed'
assert_no_line "$state/calls.log" "pacman-key --recv-keys $fingerprint --keyserver keyserver.ubuntu.com"
! grep -q '^pacman -Syu' "$state/calls.log" || fail 'a second use xlibre swapped again'
[[ $(grep -c '^\[xlibre-stable\]$' "$state/pacman.conf") == 1 ]] || fail 'the repository was added twice'

# ── use xorg: back, and the repository section goes ──────────────────────

xlibre_conf=$(cat "$state/pacman.conf")
run use xorg || fail "use xorg failed: $(cat "$state/out")"
for package in xorg-server xorg-server-common xorg-server-xvfb xf86-input-libinput xf86-video-amdgpu; do
	grep -q "^$package " "$state/installed" || fail "$package is not back"
done
! grep -q '^xlibre-' "$state/installed" || fail "XLibre packages are left: $(grep '^xlibre-' "$state/installed")"
installed_has 'xorg-server-xvfb dep' || fail 'Xvfb did not go back as a dependency'
cmp -s "$state/pacman.conf" <(pacman_conf_text) ||
	fail "pacman.conf is not as it was before XLibre: $(diff <(pacman_conf_text) "$state/pacman.conf")"
grep -Fxq "$fingerprint" "$state/keyring" || fail 'the signing key was deleted'
assert_no_line "$state/calls.log" "pacman-key --delete $fingerprint"
assert_contains "$state/out" 'The XLibre signing key stays trusted'
assert_contains "$state/out" "sudo pacman-key --delete $fingerprint"
backup=$(find "$state" -name 'pacman.conf.lyona-backup-*' -newer "$state/xorg.sync" | sort | tail -n 1)
[[ $(cat "$backup") == "$xlibre_conf" ]] || fail 'use xorg did not back up pacman.conf first'
run status || fail 'status failed back on Xorg'
assert_line "$state/out" 'x-server: xorg'
assert_line "$state/out" 'xlibre-repo: none'

# ── xlibre-meta goes first: it depends on what is replaced ───────────────

new_case meta
run use xlibre || fail 'use xlibre failed for the meta case'
echo 'xlibre-meta explicit' >>"$state/installed"
: >"$state/calls.log"
run use xorg || fail "use xorg failed with xlibre-meta: $(cat "$state/out")"
[[ $(grep -n '^pacman -R' "$state/calls.log" | cut -d: -f1) -lt $(grep -n '^pacman -Syu' "$state/calls.log" | cut -d: -f1) ]] ||
	fail 'xlibre-meta was not removed before the swap'
! installed_has 'xlibre-meta explicit' || fail 'xlibre-meta is left'

# ── the proprietary NVIDIA driver needs --force ──────────────────────────

for driver in nvidia-utils nvidia-580xx-utils nvidia-470xx-utils; do
	new_case "nvidia-$driver"
	echo "$driver explicit" >>"$state/installed"
	if run use xlibre; then
		fail "use xlibre went ahead with $driver"
	fi
	assert_contains "$state/out" "($driver) is installed"
	assert_contains "$state/out" 'use xlibre --force'
	[[ ! -e $state/lib ]] || fail "the refusal with $driver created the switch state"
	cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail "the refusal with $driver changed pacman.conf"
	[[ ! -s $state/keyring ]] || fail "the refusal with $driver imported the key"
	no_backup "the refusal with $driver"
done
run use xlibre --force || fail "use xlibre --force failed: $(cat "$state/out")"
assert_contains "$state/out" 'untested by Lyona'
assert_contains "$state/out" 'sudo lyona-x-server use xorg'
grep -q '^xlibre-xserver ' "$state/installed" || fail '--force did not switch'
if run use xorg --force; then
	fail '--force was accepted for use xorg'
fi

# ── a driver with no counterpart stops it before anything changes ────────

new_case no-counterpart
echo 'xf86-video-legacy explicit' >>"$state/installed"
echo xf86-video-legacy >>"$state/xorg.sync"
if run use xlibre; then
	fail 'use xlibre went ahead with a driver XLibre has no counterpart for'
fi
assert_contains "$state/out" 'No XLibre counterpart for: xf86-video-legacy'
assert_contains "$state/out" 'sudo pacman -R xf86-video-legacy'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'the repository was left after the refusal'
! grep -q '^pacman -Syu' "$state/calls.log" || fail 'a refused switch ran the swap'
grep -q '^xorg-server ' "$state/installed" || fail 'the refusal touched the server'
[[ ! -s $state/keyring ]] || fail "the refusal left the key it imported: $(cat "$state/keyring")"

# ── a failed transaction leaves Xorg and takes the repository away ───────

new_case swap-fails
touch "$state/fail-swap"
if run use xlibre; then
	fail 'use xlibre succeeded though pacman failed'
fi
assert_contains "$state/out" 'failed before pacman changed anything; Xorg is still installed'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'the repository was left after a failed swap'
grep -q '^xorg-server ' "$state/installed" || fail 'a failed swap removed the server'
[[ ! -s $state/keyring ]] || fail 'a failed swap left the key it imported'
[[ ! -e $state/lib/x-server-switch ]] || fail 'a switch that changed nothing left its record'

# Cut off part-way: said as such, with the way to finish and the way back,
# and the repository kept for them.
new_case swap-partway
touch "$state/fail-partway"
if run use xlibre; then
	fail 'use xlibre succeeded though the transaction stopped part-way'
fi
assert_contains "$state/out" 'The package switch stopped part-way'
assert_contains "$state/out" 'Finish it with: sudo lyona-x-server use xlibre'
assert_contains "$state/out" 'or go back with: sudo lyona-x-server use xorg'
assert_no_line "$state/out" 'Xorg is still installed'
assert_line "$state/pacman.conf" '[xlibre-stable]'
grep -Fxq "$fingerprint" "$state/keyring" || fail 'the key the unfinished switch needs was deleted'
assert_line "$state/lib/x-server-switch" 'target xlibre'
assert_line "$state/lib/x-server-switch" 'package xorg-server-xvfb xlibre-xserver-xvfb dep'
run status || fail 'status failed after a part-way switch'
assert_contains "$state/out" 'A switch to XLibre did not finish'
assert_contains "$state/out" 'sudo lyona-x-server use xlibre; or go back: sudo lyona-x-server use xorg'
# Power lost later in the transaction: Xorg's Xvfb is gone, XLibre's was
# installed, as explicit (the dependency marking comes after the transaction).
grep -v '^xorg-server-xvfb ' "$state/installed" >"$state/installed.new"
mv "$state/installed.new" "$state/installed"
echo 'xlibre-xserver-xvfb explicit' >>"$state/installed"
rm "$state/fail-partway"
run use xorg || fail "use xorg did not recover a part-way switch: $(cat "$state/out")"
installed_has 'xorg-server explicit' || fail 'use xorg did not bring the server back as it was'
installed_has 'xorg-server-xvfb dep' || fail "use xorg did not bring Xvfb back as a dependency: $(cat "$state/installed")"
! grep -q '^xlibre-' "$state/installed" || fail 'recovery left XLibre packages'
[[ ! -e $state/lib/x-server-switch ]] || fail 'the recovered switch left its record'
run status || fail 'status failed after recovery'
assert_line "$state/out" 'x-server: xorg'
assert_no_line "$state/out" 'did not finish'
# Or finished instead, from the same part-way state.
new_case swap-partway-finish
touch "$state/fail-partway"
run use xlibre || true
rm "$state/fail-partway"
run use xlibre || fail "use xlibre did not finish a part-way switch: $(cat "$state/out")"
installed_has 'xlibre-xserver explicit' || fail 'finishing did not install the server'
installed_has 'xlibre-xserver-xvfb dep' || fail 'finishing did not keep Xvfb a dependency'
! grep -q '^xorg-server' "$state/installed" || fail 'finishing left Xorg packages'
[[ ! -e $state/lib/x-server-switch ]] || fail 'the finished switch left its record'

# Cut off after XLibre's Xvfb was installed (as explicit: the marking comes
# after the transaction): finishing gives it back its dependency status, also
# with nothing left to install.
new_case swap-partway-installed
touch "$state/fail-partway"
run use xlibre || true
rm "$state/fail-partway"
grep -v '^xorg-server-xvfb ' "$state/installed" >"$state/installed.new"
mv "$state/installed.new" "$state/installed"
echo 'xlibre-xserver-xvfb explicit' >>"$state/installed"
run use xlibre || fail "use xlibre did not finish: $(cat "$state/out")"
installed_has 'xlibre-xserver-xvfb dep' || fail "an installed replacement did not get its dependency status back: $(cat "$state/installed")"
[[ ! -e $state/lib/x-server-switch ]] || fail 'the finished switch left its record'

# The dependency marking fails: said, and the record kept until a rerun
# finishes it.
new_case asdeps-fails
touch "$state/fail-asdeps"
if run use xlibre; then
	fail 'use xlibre reported success though the dependency marking failed'
fi
assert_contains "$state/out" 'dependency status is not restored'
assert_line "$state/lib/x-server-switch" 'target xlibre'
rm "$state/fail-asdeps"
run use xlibre || fail "the rerun did not finish the marking: $(cat "$state/out")"
installed_has 'xlibre-xserver-xvfb dep' || fail 'the rerun did not mark Xvfb a dependency'
[[ ! -e $state/lib/x-server-switch ]] || fail 'the finished switch left its record'

# A record that cannot be rewritten: the one there stays whole.
new_case record-kept
touch "$state/fail-partway"
run use xlibre || true
rm "$state/fail-partway"
cp "$state/lib/x-server-switch" "$state/record-before"
touch "$state/fail-record"
if run use xorg; then
	fail 'use xorg went ahead without recording the switch'
fi
cmp -s "$state/lib/x-server-switch" "$state/record-before" || fail 'a failed write damaged the switch record'

# One switch at a time.
new_case locked
mkdir -p "$state/lib"
: >"$state/lib/x-server-switch.lock"
flock "$state/lib/x-server-switch.lock" sleep 30 &
holder=$!
for _ in $(seq 50); do
	! flock -n "$state/lib/x-server-switch.lock" true 2>/dev/null || {
		sleep 0.1
		continue
	}
	break
done
if run use xlibre; then
	fail 'use xlibre ran beside another switch'
fi
kill "$holder" 2>/dev/null || true
wait "$holder" 2>/dev/null || true
assert_contains "$state/out" 'Another lyona-x-server switch is running'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'a locked-out switch changed pacman.conf'

# A switch to Xorg that removed xlibre-meta and then failed: recorded, and
# back on XLibre it is installed again.
new_case meta-recorded
run use xlibre || fail 'use xlibre failed for the meta-record case'
echo 'xlibre-meta explicit' >>"$state/installed"
touch "$state/fail-swap"
if run use xorg; then
	fail 'use xorg succeeded though pacman failed'
fi
! installed_has 'xlibre-meta explicit' || fail 'xlibre-meta was not removed first'
assert_line "$state/lib/x-server-switch" 'meta xlibre-meta explicit'
rm "$state/fail-swap"
run use xlibre || fail "use xlibre did not finish after the failed switch: $(cat "$state/out")"
installed_has 'xlibre-meta explicit' || fail "xlibre-meta did not come back: $(cat "$state/installed")"
[[ ! -e $state/lib/x-server-switch ]] || fail 'the finished switch left its record'

# The recorded reason of xlibre-meta wins over the installed one, which a
# reinstall whose dependency marking failed leaves explicit: a rerun marks
# it, and a switch back to Xorg records the reason it had.
for direction in xlibre xorg; do
	new_case "meta-dep-$direction"
	run use xlibre || fail 'use xlibre failed for the meta-dependency case'
	echo 'xlibre-meta dep' >>"$state/installed"
	touch "$state/fail-swap"
	run use xorg || true
	rm "$state/fail-swap"
	assert_line "$state/lib/x-server-switch" 'meta xlibre-meta dep'
	touch "$state/fail-asdeps"
	run use xlibre || true
	rm "$state/fail-asdeps"
	installed_has 'xlibre-meta explicit' || fail "xlibre-meta was not reinstalled: $(cat "$state/installed")"
	if [[ $direction == xlibre ]]; then
		run use xlibre || fail "the rerun did not finish: $(cat "$state/out")"
		installed_has 'xlibre-meta dep' || fail "an installed xlibre-meta did not get its dependency status back: $(cat "$state/installed")"
		[[ ! -e $state/lib/x-server-switch ]] || fail 'the finished switch left its record'
	else
		touch "$state/fail-swap"
		run use xorg || true
		assert_line "$state/lib/x-server-switch" 'meta xlibre-meta dep'
	fi
done

# The lock file, created on the first switch: readable by the user who runs
# the helper, whatever root's umask.
new_case lock-mode
(
	umask 077
	run use xlibre
) || fail "use xlibre failed under umask 077: $(cat "$state/out")"
[[ $(stat -c %a "$state/lib/x-server-switch.lock") == 644 ]] ||
	fail "the lock file has mode $(stat -c %a "$state/lib/x-server-switch.lock")"

# ── the key: the fingerprint is checked, a mismatch is not trusted ───────

new_case wrong-key
touch "$state/wrong-key"
if run use xlibre; then
	fail 'a key with the wrong fingerprint was trusted'
fi
assert_contains "$state/out" 'fingerprint mismatch'
[[ ! -s $state/keyring ]] || fail "a key with the wrong fingerprint was left: $(cat "$state/keyring")"
assert_no_line "$state/calls.log" "pacman-key --lsign-key $fingerprint"
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'a wrong key still added the repository'
no_backup 'a wrong key'

# The pinned fingerprint, but not alone: refused, and the key imported now
# is deleted again.
new_case two-primaries
touch "$state/two-primaries"
if run use xlibre; then
	fail 'a listing with two primary keys was trusted'
fi
assert_contains "$state/out" 'fingerprint mismatch'
[[ ! -s $state/keyring ]] || fail "the refused key was left: $(cat "$state/keyring")"

# The keyserver unreachable: XLibre's own copy, over HTTPS only.
new_case no-keyserver
touch "$state/no-keyserver"
run use xlibre || fail "use xlibre failed without the keyserver: $(cat "$state/out")"
assert_contains "$state/calls.log" "curl -fsSL --proto =https --tlsv1.2 -o"
assert_contains "$state/calls.log" 'https://xlibre-arch.github.io/xlibre-archlinux.asc'
assert_contains "$state/calls.log" 'pacman-key --add'
# A download that holds another key as well: only XLibre's is kept.
new_case extra-key
touch "$state/no-keyserver" "$state/extra-key"
run use xlibre || fail "use xlibre failed with an extra key in the download: $(cat "$state/out")"
[[ $(cat "$state/keyring") == "$fingerprint" ]] || fail "the extra key was kept: $(cat "$state/keyring")"
assert_contains "$state/out" 'which is not XLibre'"'"'s; deleting it'
# Its deletion fails: said, with the command, and not claimed as done.
new_case extra-key-kept
touch "$state/no-keyserver" "$state/extra-key" "$state/no-delete-extra"
run use xlibre || fail "use xlibre failed when an extra key could not be deleted: $(cat "$state/out")"
assert_contains "$state/out" 'Could not delete the key BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB'
assert_contains "$state/out" 'sudo pacman-key --delete BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB'
# The switch is then refused: the extra key is tried again, beside XLibre's.
new_case extra-key-refused
touch "$state/no-keyserver" "$state/extra-key" "$state/no-delete-extra"
echo 'xf86-video-legacy explicit' >>"$state/installed"
if run use xlibre; then
	fail 'use xlibre went ahead with a driver XLibre has no counterpart for'
fi
[[ $(grep -c '^pacman-key --delete BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB$' "$state/calls.log") == 2 ]] ||
	fail "the extra key was not tried again when the switch was refused: $(grep -- '--delete' "$state/calls.log")"
! grep -Fxq "$fingerprint" "$state/keyring" || fail 'the refused switch left XLibre'"'"'s key'
# The keyring cannot be listed after the import: every key the download held
# is deleted, read from the file before it was imported.
new_case list-fails-after
touch "$state/no-keyserver" "$state/extra-key" "$state/list-fails-after"
if run use xlibre; then
	fail 'use xlibre went ahead though the keyring could not be listed after import'
fi
assert_contains "$state/out" 'Could not list the package signing keys after import'
[[ ! -s $state/keyring ]] || fail "keys were left after a failed listing: $(cat "$state/keyring")"
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'a failed listing still added the repository'
# The download's keys cannot be read: not imported, since an extra key in
# it could not be found again.
new_case show-keys-fails
touch "$state/no-keyserver" "$state/extra-key" "$state/show-keys-fails"
if run use xlibre; then
	fail 'use xlibre went ahead though the downloaded keys could not be read'
fi
assert_contains "$state/out" 'Could not read the keys in'
! grep -q '^pacman-key --add' "$state/calls.log" || fail 'the unread key file was imported'
[[ ! -s $state/keyring ]] || fail "keys were left: $(cat "$state/keyring")"
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'an unread key file still added the repository'
# Neither: refused, nothing changed.
new_case no-key-at-all
touch "$state/no-keyserver" "$state/no-curl"
if run use xlibre; then
	fail 'use xlibre went ahead with no key'
fi
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'no key still added the repository'
# A key imported now that cannot be signed locally is taken out again.
new_case no-lsign
touch "$state/no-lsign"
if run use xlibre; then
	fail 'use xlibre went ahead with a key it could not sign'
fi
[[ ! -s $state/keyring ]] || fail 'a key that could not be signed was left in the keyring'

# The switch cannot be recorded (a full or read-only /var): it does not go
# ahead, and takes back the repository and key it added.
new_case no-record
touch "$state/fail-record"
if run use xlibre; then
	fail 'use xlibre went ahead without recording the switch'
fi
assert_contains "$state/out" 'Could not record the switch'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'the repository was left when the switch could not be recorded'
[[ ! -s $state/keyring ]] || fail 'the key was left when the switch could not be recorded'
grep -q '^xorg-server ' "$state/installed" || fail 'an unrecorded switch touched the server'

# ── pacman.conf: no backup, no change; a failed restore is said ─────────

new_case no-backup
touch "$state/fail-backup"
if run use xlibre; then
	fail 'use xlibre went ahead without a backup of pacman.conf'
fi
assert_contains "$state/out" 'Could not save a copy of'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'pacman.conf was changed without a backup'
[[ ! -s $state/keyring ]] || fail 'a switch stopped for its backup left the key'
new_case no-restore
touch "$state/fail-sync" "$state/fail-restore"
if run use xlibre; then
	fail 'use xlibre went ahead though the database could not be synced'
fi
assert_contains "$state/out" 'Could not restore'
assert_contains "$state/out" "Restore it by hand: sudo cp $state/pacman.conf.lyona-backup-"
! grep -q 'Restored ' "$state/out" || fail 'a failed restore was reported as done'
new_case restore
touch "$state/fail-sync"
if run use xlibre; then
	fail 'use xlibre went ahead though the database could not be synced'
fi
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'pacman.conf was not restored'
[[ ! -s $state/keyring ]] || fail 'a switch whose sync failed left the key'

# A section after lyona's, its header indented (pacman accepts that): kept.
new_case indented-header
run use xlibre || fail 'use xlibre failed for the indented-header case'
printf '  [custom]\nServer = https://example.invalid/custom\n' >>"$state/pacman.conf"
run use xorg || fail "use xorg failed with an indented header: $(cat "$state/out")"
assert_line "$state/pacman.conf" '  [custom]'
assert_line "$state/pacman.conf" 'Server = https://example.invalid/custom'
assert_no_line "$state/pacman.conf" '[xlibre-stable]'

# ── add-repo: re-run, it syncs again ─────────────────────────────────────

new_case add-repo
run add-repo || fail "add-repo failed: $(cat "$state/out")"
assert_line "$state/pacman.conf" '[xlibre-stable]'
: >"$state/calls.log"
run add-repo || fail 'add-repo failed with the repository already there'
assert_line "$state/calls.log" 'pacman -Sy'
[[ $(grep -c '^\[xlibre-stable\]$' "$state/pacman.conf") == 1 ]] || fail 'add-repo added the section twice'

# ── a repository section the user wrote is theirs ────────────────────────

new_case user-repo
# shellcheck disable=SC2016 # pacman's $arch
printf '\n[xlibre-stable]\nServer = https://example.invalid/$arch\n' >>"$state/pacman.conf"
user_conf=$(cat "$state/pacman.conf")
run status || fail 'status failed with the user'"'"'s repository'
assert_line "$state/out" 'xlibre-repo: user'
run use xlibre || fail "use xlibre failed with the user's repository: $(cat "$state/out")"
[[ $(grep -c '^\[xlibre-stable\]$' "$state/pacman.conf") == 1 ]] || fail 'a second section was added'
run use xorg || fail 'use xorg failed with the user'"'"'s repository'
[[ $(cat "$state/pacman.conf") == "$user_conf" ]] || fail 'the user'"'"'s section was removed'
assert_contains "$state/out" 'was not added by lyona'

# The legacy [xlibre] section, which XLibre stops serving: said, not touched.
new_case legacy-repo
# shellcheck disable=SC2016 # pacman's $arch
printf '\n[xlibre]\nServer = https://example.invalid/$arch\n' >>"$state/pacman.conf"
run status || fail 'status failed with the legacy section'
assert_contains "$state/out" 'legacy [xlibre] section'

# ── default: the server an install leaves ────────────────────────────────

# The installed server; with none, XLibre, but Xorg with a proprietary NVIDIA
# driver and on aarch64.
new_case default
run default || fail 'default failed'
[[ $(cat "$state/out") == xorg ]] || fail "an Xorg machine's default is $(cat "$state/out")"
: >"$state/installed"
run default || fail 'default failed with no server'
[[ $(cat "$state/out") == xlibre ]] || fail "a machine with no server defaults to $(cat "$state/out")"
echo 'nvidia-utils explicit' >"$state/installed"
run default || fail 'default failed with the NVIDIA driver'
[[ $(cat "$state/out") == xorg ]] || fail "the proprietary NVIDIA driver's default is $(cat "$state/out")"
printf '%s\n' 'xlibre-xserver explicit' 'xlibre-xserver-common dep' >"$state/installed"
run default || fail 'default failed on XLibre'
[[ $(cat "$state/out") == xlibre ]] || fail "an XLibre machine's default is $(cat "$state/out")"
: >"$state/installed"
machine=aarch64 run default || fail 'default failed on aarch64'
[[ $(cat "$state/out") == xorg ]] || fail "aarch64 defaults to $(cat "$state/out")"

# ── aarch64 stays on Xorg ────────────────────────────────────────────────

new_case aarch64
machine=aarch64
if run use xlibre; then
	fail 'use xlibre went ahead on aarch64'
fi
assert_contains "$state/out" 'XLibre publishes no aarch64 packages'
[[ ! -e $state/lib ]] || fail 'a refusal on aarch64 created the switch state (and so needed root)'
if run add-repo; then
	fail 'add-repo went ahead on aarch64'
fi
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'aarch64 got the repository'
machine=

# ── the package map names the chosen server's packages ───────────────────

map() { # SERVER ARCH PROFILE
	env -u LYONA_X_SERVER ${1:+LYONA_X_SERVER=$1} ARCH="$2" PATH="$bin:$PATH" LYONA_TEST_STATE="$state" \
		LYONA_X_SERVER_PACMAN_CONF="$state/pacman.conf" bash -c \
		'. "$1"; dwm_packages arch "$2"' _ "$repo/scripts/dwm-packages.sh" "$3"
}
new_case package-map
for profile in x11 desktop gpu-amd ci-smoke ci-tools; do
	out=$(map xlibre x86_64 "$profile")
	! grep -Eq '^(xorg-server.*|xf86-.*)$' <<<"$out" || fail "the $profile profile names Xorg packages for XLibre: $out"
	out=$(map xorg x86_64 "$profile")
	! grep -q '^xlibre-' <<<"$out" || fail "the $profile profile names XLibre packages for Xorg"
done
grep -Fxq xlibre-xserver <<<"$(map xlibre x86_64 x11)" || fail 'x11 does not name xlibre-xserver'
grep -Fxq xlibre-input-libinput <<<"$(map xlibre x86_64 desktop)" || fail 'desktop does not name xlibre-input-libinput'
grep -Fxq xlibre-video-amdgpu <<<"$(map xlibre x86_64 gpu-amd)" || fail 'gpu-amd does not name xlibre-video-amdgpu'
grep -Fxq xlibre-xserver-xvfb <<<"$(map xlibre x86_64 ci-smoke)" || fail 'ci-smoke does not name xlibre-xserver-xvfb'
# aarch64 stays on Xorg's names, even when asked.
grep -Fxq xorg-server <<<"$(map xlibre aarch64 x11)" || fail 'aarch64 was given XLibre names'
# Unset, the installed server decides: an XLibre machine gets XLibre's names,
# so pacman -S never asks to put Xorg back.
grep -Fxq xorg-server <<<"$(map '' x86_64 x11)" || fail 'an Xorg machine was not given Xorg names'
run use xlibre || fail 'use xlibre failed for the package-map case'
grep -Fxq xlibre-xserver <<<"$(map '' x86_64 x11)" || fail 'an XLibre machine was not given XLibre names'
# The map's names are the ones the helper swaps to.
for package in xorg-server xorg-server-xvfb xf86-input-libinput xf86-video-amdgpu; do
	mapped=$(env LYONA_X_SERVER=xlibre ARCH=x86_64 bash -c \
		'. "$1"; dwm_x_server_packages "$2"' _ "$repo/scripts/dwm-packages.sh" "$package")
	new_case "agree-$package"
	sed -i "/^xorg-server explicit$/d; /^xf86-video-amdgpu explicit$/d; /^xf86-input-libinput dep$/d; /^xorg-server-xvfb dep$/d" "$state/installed"
	echo "$package explicit" >>"$state/installed"
	run plan xlibre || fail "plan failed for $package"
	assert_contains "$state/out" "$package -> $mapped"
done

# ── the test displays: an Xvfb output fixed to the screen's size ─────────
#
# XLibre's Xvfb reports a 1280x1024 output on any screen; lib.sh's helper
# gives the output the screen's size, and leaves Xorg's (already right) alone.
xr="$work/xrandr-bin"
mkdir -p "$xr"
cat >"$xr/xrandr" <<'EOF'
#!/bin/sh
printf 'xrandr %s\n' "$*" >>"$XRANDR_LOG"
case $1 in
--query)
	printf 'Screen 0: minimum 1 x 1, current 1024 x 768, maximum 1024 x 768\n'
	printf 'screen connected %s+0+0 338mm x 270mm\n   %s      0.00*\n' "$XRANDR_MODE" "$XRANDR_MODE"
	;;
esac
EOF
chmod +x "$xr/xrandr"
XRANDR_LOG="$work/xrandr.log" XRANDR_MODE=1280x1024 PATH="$xr:$PATH" lyona_xvfb_match_screen :9 ||
	fail 'the Xvfb output could not be matched to the screen'
assert_line "$work/xrandr.log" 'xrandr --newmode lyona-1024x768 60 1024 1024 1024 1024 768 768 768 768'
assert_line "$work/xrandr.log" 'xrandr --addmode screen lyona-1024x768'
assert_line "$work/xrandr.log" 'xrandr --output screen --mode lyona-1024x768'
: >"$work/xrandr.log"
XRANDR_LOG="$work/xrandr.log" XRANDR_MODE=1024x768 PATH="$xr:$PATH" lyona_xvfb_match_screen :9 ||
	fail 'a matching Xvfb output was reported as a failure'
[[ $(cat "$work/xrandr.log") == 'xrandr --query' ]] || fail "a matching output was changed: $(cat "$work/xrandr.log")"

# ── the image's postinstall: its child shells have the package map ───────
#
# run_logged runs each step in a fresh bash, which has only the functions the
# postinstall exports. Each profile the postinstall names is resolved there as
# it is in the postinstall, so a helper the package map calls but the export
# leaves out (dwm_x_server_packages, for gpu-amd) shows up as "command not
# found".
postinstall="$repo/archiso/airootfs/root/lyona-postinstall.sh"
# shellcheck disable=SC1003 # a backslash, not a quote
exported=$(sed -n '/^export -f /,/[^\\]$/p' "$postinstall" | tr -d '\\' | sed 's/^export -f //' | tr -s ' \t\n' ' ')
[[ " $exported " == *' dwm_packages '* ]] || fail 'the postinstall no longer exports dwm_packages'
mapfile -t profiles < <(grep -o 'dwm_packages arch [a-z0-9-]*[a-z0-9]\b' "$postinstall" | cut -d' ' -f3 | sort -u)
[[ " ${profiles[*]} " == *' gpu-amd '* ]] || fail "the postinstall's profiles were not found: ${profiles[*]}"
for arch in x86_64 aarch64; do
	# shellcheck disable=SC2086 # the exported names, one word each
	out=$(env -i PATH="$bin:/usr/bin:/bin" LYONA_TEST_STATE="$state" ARCH="$arch" bash -c '
		. "$1"; shift
		export -f $1 2>/dev/null; shift
		for profile; do
			bash -c "dwm_packages arch $profile" || echo "FAILED $profile"
		done
	' _ "$repo/scripts/dwm-packages.sh" "$exported" "${profiles[@]}" 2>&1)
	! grep -Eq 'command not found|FAILED' <<<"$out" ||
		fail "a package profile fails in the postinstall's child shell on $arch: $(grep -E 'command not found|FAILED' <<<"$out" | head -n 3)"
done
out=$(env -i PATH="$bin:/usr/bin:/bin" LYONA_TEST_STATE="$state" ARCH=x86_64 bash -c '. "$1"; export -f $2 2>/dev/null; bash -c "dwm_packages arch gpu-amd"' \
	_ "$repo/scripts/dwm-packages.sh" "$exported" 2>&1)
[[ $out == xf86-video-amdgpu ]] || fail "the image's AMD driver resolves to: $out"

# ── install.sh: the option ───────────────────────────────────────────────

out=$("$repo/install.sh" --dry-run --x-server bogus 2>&1) && fail 'install.sh accepted --x-server bogus'
grep -Fq 'Unsupported X server: bogus' <<<"$out" || fail "install.sh did not name the bad value: $out"
out=$("$repo/install.sh" --dry-run --x-server-force 2>&1) && fail 'install.sh accepted --x-server-force alone'
grep -Fq -- '--x-server-force applies to --x-server xlibre only' <<<"$out" || fail "install.sh did not explain --x-server-force: $out"

# The plan says which server, and names its packages.
if [[ $(uname -m) == x86_64 ]] && command -v pacman >/dev/null 2>&1; then
	out=$("$repo/install.sh" --dry-run --non-interactive --x-server xlibre 2>&1) ||
		fail "install.sh --dry-run --x-server xlibre failed: $out"
	grep -Fq 'X server: XLibre' <<<"$out" || fail "the plan does not name XLibre: $out"
	grep -Eq '(^| )xlibre-xserver( |$)' <<<"$out" || fail 'the plan does not install xlibre-xserver'
	! grep -Eq '(^| )xorg-server( |$)' <<<"$out" || fail 'the XLibre plan still installs xorg-server'
	out=$("$repo/install.sh" --dry-run --non-interactive --x-server xorg 2>&1) ||
		fail "install.sh --dry-run --x-server xorg failed: $out"
	grep -Fq 'X server: Xorg' <<<"$out" || fail "the plan does not name Xorg: $out"
fi

# install.sh's default: XLibre with no server installed, Xorg with the
# proprietary NVIDIA driver or an installed Xorg. pacman reports only
# FAKE_INSTALLED installed; everything else goes to the real one.
if [[ $(uname -m) == x86_64 ]] && command -v pacman >/dev/null 2>&1; then
	mkdir -p "$work/fake-installed"
	printf '#!/bin/bash\nexec bash %q "$@"\n' "$work/fake-installed.sh" >"$work/fake-installed/pacman"
	cat >"$work/fake-installed.sh" <<'PACMAN'
args=()
for a; do [[ $a == -- ]] || args+=("$a"); done
if [[ ${args[0]} == -Qq ]]; then
	if ((${#args[@]} == 1)); then
		[[ -z ${FAKE_INSTALLED:-} ]] || printf '%s\n' $FAKE_INSTALLED
		exit 0
	fi
	for want in "${args[@]:1}"; do
		[[ " ${FAKE_INSTALLED:-} " == *" $want "* ]] || exit 1
	done
	exit 0
fi
exec "$REAL_PACMAN" "$@"
PACMAN
	chmod +x "$work/fake-installed/pacman"
	plan() { # INSTALLED [OPTION...]
		FAKE_INSTALLED=$1 REAL_PACMAN=$(command -v pacman) PATH="$work/fake-installed:$PATH" \
			"$repo/install.sh" --dry-run --non-interactive "${@:2}" 2>&1
	}
	out=$(plan '') || fail "the dry run with no server failed: $out"
	grep -Fq 'X server: XLibre' <<<"$out" || fail "a system with no server does not get XLibre: $(grep 'X server' <<<"$out")"
	grep -Eq '(^| )xlibre-xserver( |$)' <<<"$out" || fail 'the default plan does not install xlibre-xserver'
	out=$(plan nvidia-utils) || fail "the dry run with the NVIDIA driver failed: $out"
	grep -Fq 'X server: Xorg, with the proprietary NVIDIA driver' <<<"$out" ||
		fail "the NVIDIA driver does not keep Xorg: $(grep 'X server' <<<"$out")"
	out=$(plan 'xorg-server xorg-server-common') || fail "the dry run on Xorg failed: $out"
	grep -Fq 'X server: Xorg (XLibre:' <<<"$out" || fail "an installed Xorg is not kept: $(grep 'X server' <<<"$out")"
	out=$(plan '' --x-server xorg) || fail "the dry run with --x-server xorg failed: $out"
	grep -Fq 'X server: Xorg' <<<"$out" || fail '--x-server xorg did not choose Xorg on a system with no server'
fi

# The default's setup failing: Xorg instead, said, unless some of XLibre's
# packages did get installed, which Xorg's would conflict with.
sed -n '/^setup_default_x_server() {$/,/^}$/p' "$repo/install.sh" >"$work/default-setup.sh"
[[ -s $work/default-setup.sh ]] || fail 'setup_default_x_server not found in install.sh'
mkdir -p "$work/fake-repo/scripts" "$work/fake-pacman"
# shellcheck disable=SC2016 # the stubs' own text
printf '#!/bin/sh\n[ "$1" != status ] || echo "x-server: ${FAKE_STATUS:-none}"\nexit "${FAKE_USE_STATUS:-0}"\n' \
	>"$work/fake-repo/scripts/lyona-x-server"
# shellcheck disable=SC2016 # the stub's own text
printf '#!/bin/sh\n[ -n "${FAKE_XLIBRE_INSTALLED:-}" ]\n' >"$work/fake-pacman/pacman"
chmod +x "$work/fake-repo/scripts/lyona-x-server" "$work/fake-pacman/pacman"
default_setup() { # USE-STATUS SERVER-AFTER
	# shellcheck disable=SC2016 # expanded by the inner bash
	FAKE_USE_STATUS=$1 FAKE_STATUS=$2 PATH="$work/fake-pacman:$PATH" REPO_DIR="$work/fake-repo" \
		NON_INTERACTIVE=true LYONA_X_SERVER=xlibre bash -c '
		info() { :; }
		warn() { printf "WARN %s\n" "$1"; }
		. "$1"
		setup_default_x_server
		printf "server=%s\n" "$LYONA_X_SERVER"' _ "$work/default-setup.sh"
}
out=$(default_setup 0 xlibre)
[[ $out == server=xlibre ]] || fail "a working default setup gave: $out"
out=$(default_setup 1 none)
grep -Fxq server=xorg <<<"$out" || fail "a failed default setup did not fall back to Xorg: $out"
grep -Fq 'installing Xorg instead' <<<"$out" || fail "the fallback was not said: $out"
# Cut off with only xlibre-xserver-common installed: XLibre, said.
out=$(default_setup 1 xlibre)
grep -Fxq server=xlibre <<<"$out" || fail "a setup that installed part of XLibre fell back to Xorg: $out"
grep -Fq 'Finish it with: sudo lyona-x-server use xlibre' <<<"$out" || fail "the unfinished setup was not said: $out"

# Which default install.sh sets up: XLibre, with no server installed yet, as
# a switch setup_x_server makes; the NVIDIA driver's Xorg, said.
sed -n '/^X_SERVER_DEFAULT=false$/,/^fi$/p' "$repo/install.sh" >"$work/default-choice.sh"
[[ -s $work/default-choice.sh ]] || fail "install.sh's default choice was not found"
# shellcheck disable=SC2016 # the stub's own text
printf '#!/bin/sh\ncase $1 in\ndefault) echo "$FAKE_DEFAULT" ;;\nstatus) echo "x-server: $FAKE_STATUS" ;;\nesac\n' \
	>"$work/fake-repo/scripts/lyona-x-server"
default_choice() { # DEFAULT STATUS XLIBRE-INSTALLED
	# shellcheck disable=SC2016 # expanded by the inner bash
	FAKE_DEFAULT=$1 FAKE_STATUS=$2 FAKE_XLIBRE_INSTALLED=$3 PATH="$work/fake-pacman:$PATH" REPO_DIR="$work/fake-repo" \
		X_SERVER='' ARCH=x86_64 bash -c '
		is_arch_family() { :; }
		. "$1"
		printf "%s %s %s" "$LYONA_X_SERVER" "$X_SERVER_DEFAULT" "$X_SERVER_NVIDIA"' _ "$work/default-choice.sh"
}
[[ $(default_choice xlibre none '') == 'xlibre true false' ]] || fail "no server: $(default_choice xlibre none '')"
[[ $(default_choice xlibre xlibre yes) == 'xlibre false false' ]] || fail "XLibre installed: $(default_choice xlibre xlibre yes)"
[[ $(default_choice xorg none '') == 'xorg false true' ]] || fail "the NVIDIA driver: $(default_choice xorg none '')"
[[ $(default_choice xorg xorg '') == 'xorg false false' ]] || fail "Xorg installed: $(default_choice xorg xorg '')"
[[ $(default_choice bogus none '') == 'xorg false true' ]] || fail "an unknown default: $(default_choice bogus none '')"
# setup_x_server sets that default up, and only it, without --x-server.
sed -n '/^setup_x_server() {$/,/^}$/p' "$repo/install.sh" >"$work/setup-x.sh"
setup_x() { # X_SERVER_DEFAULT
	# shellcheck disable=SC2016 # expanded by the inner bash
	X_SERVER='' X_SERVER_DEFAULT=$1 bash -c '
		setup_default_x_server() { echo default-setup; }
		. "$1"
		setup_x_server' _ "$work/setup-x.sh"
}
[[ $(setup_x true) == default-setup ]] || fail 'setup_x_server did not set up the default XLibre'
[[ -z $(setup_x false) ]] || fail 'setup_x_server set up XLibre that was not the default'

# ── the image's postinstall: XLibre's repository, before the GPU drivers ─

# The default when run without the wizard, as the wizard's.
# shellcheck disable=SC2016 # the literal text in the postinstall
sed -n '/^case \$MACHINE_ARCH:\${LYONA_X_SERVER:-} in$/,/^esac$/p' "$postinstall" >"$work/pi-default.sh"
[[ -s $work/pi-default.sh ]] || fail "the postinstall's X server default was not found"
pi_default() { # MACHINE LYONA_X_SERVER LYONA_NVIDIA_DRIVER
	# shellcheck disable=SC2016 # expanded by the inner bash
	MACHINE_ARCH=$1 LYONA_X_SERVER=$2 LYONA_NVIDIA_DRIVER=$3 bash -c '. "$1"; printf "%s" "$LYONA_X_SERVER"' _ "$work/pi-default.sh"
}
[[ $(pi_default x86_64 '' '') == xlibre ]] || fail 'the postinstall alone does not default to XLibre'
[[ $(pi_default x86_64 '' 1) == xorg ]] || fail 'the postinstall alone chose XLibre with the NVIDIA driver'
[[ $(pi_default x86_64 xorg '') == xorg ]] || fail "the postinstall overrode the wizard's Xorg"
[[ $(pi_default x86_64 xlibre 1) == xlibre ]] || fail "the postinstall overrode the wizard's answer"
[[ $(pi_default aarch64 xlibre '') == xorg ]] || fail 'the postinstall chose XLibre on aarch64'
[[ $(pi_default x86_64 bogus '') == xorg ]] || fail 'the postinstall kept an unknown X server'

# The step: a no-op with Xorg; with XLibre, add-repo in the new system, from
# a copy of the helper it removes again, also when add-repo fails.
sed -n '/^setup_x_server_repo() {$/,/^}$/p' "$postinstall" >"$work/pi-repo.sh"
[[ -s $work/pi-repo.sh ]] || fail 'setup_x_server_repo not found in the postinstall'
mkdir -p "$work/pi-bin" "$work/pi-target"
cat >"$work/pi-bin/arch-chroot" <<'CHROOT'
#!/bin/bash
target=$1
shift
printf '%s\n' "$*" >>"$PI_CALLS"
[[ -x $target${*: -2:1} ]] || exit 9
exit "${FAKE_ADD_REPO_STATUS:-0}"
CHROOT
chmod +x "$work/pi-bin/arch-chroot"
pi_repo() { # LYONA_X_SERVER ADD-REPO-STATUS
	: >"$work/pi-calls"
	# shellcheck disable=SC2016 # expanded by the inner bash
	PI_CALLS="$work/pi-calls" FAKE_ADD_REPO_STATUS=$2 LYONA_X_SERVER=$1 TARGET="$work/pi-target" REPO_SRC="$repo" \
		PATH="$work/pi-bin:$PATH" bash -c '. "$1"; setup_x_server_repo' _ "$work/pi-repo.sh"
}
pi_repo xorg 0 >/dev/null || fail 'the X server step failed with Xorg'
[[ ! -s $work/pi-calls ]] || fail "the X server step ran something with Xorg: $(cat "$work/pi-calls")"
pi_repo xlibre 0 >/dev/null || fail 'the X server step failed with XLibre'
grep -Fxq 'env LYONA_X_SERVER_NONINTERACTIVE=1 /root/lyona-x-server add-repo' "$work/pi-calls" ||
	fail "the X server step did not add the repository: $(cat "$work/pi-calls")"
[[ ! -e $work/pi-target/root/lyona-x-server ]] || fail 'the helper copy was left in the new system'
if pi_repo xlibre 1 >/dev/null; then fail 'a failed add-repo was not reported'; fi
[[ ! -e $work/pi-target/root/lyona-x-server ]] || fail 'a failed step left the helper copy'
# Before the GPU drivers, which then come from XLibre's repository; its
# failure is said and falls back to Xorg; install.sh is told the server.
xs_line=$(grep -n 'run_logged "Setting up the X server..." setup_x_server_repo' "$postinstall" | cut -d: -f1)
gpu_line=$(grep -n '^run_logged "Installing GPU drivers..."' "$postinstall" | cut -d: -f1)
if [[ -z $xs_line || -z $gpu_line ]] || ((xs_line > gpu_line)); then
	fail 'the X server step does not come before the GPU drivers'
fi
grep -Fq "XLibre's repository could not be added; the new system uses Xorg" "$postinstall" ||
	fail 'a failed X server step is not said'
# shellcheck disable=SC2016 # the literal text in the postinstall
grep -Fq -- '--skip-yay$x_server_arg"' "$postinstall" || fail 'install.sh is not told the X server'
# The step failing: Xorg from then on, and said.
sed -n '/^if ! run_logged "Setting up the X server..." setup_x_server_repo; then$/,/^fi$/p' "$postinstall" >"$work/pi-fallback.sh"
[[ -s $work/pi-fallback.sh ]] || fail "the postinstall's X server fallback was not found"
pi_fallback() { # STEP-STATUS
	# shellcheck disable=SC2016 # expanded by the inner bash
	: >"$work/noted"
	NOTED="$work/noted" STEP_STATUS=$1 LYONA_X_SERVER=xlibre bash -c '
		run_logged() { return "$STEP_STATUS"; }
		note_warning() { echo "noted" >"$NOTED"; }
		. "$1"
		printf "%s" "$LYONA_X_SERVER"' _ "$work/pi-fallback.sh"
}
[[ $(pi_fallback 0) == xlibre ]] || fail "a working X server step changed the server: $(pi_fallback 0)"
[[ $(pi_fallback 1) == xorg ]] || fail "a failed X server step gave: $(pi_fallback 1)"
[[ $(cat "$work/noted") == noted ]] || fail 'a failed X server step was not said'
# x_server_arg: the server, by name, on x86_64 only.
sed -n '/^x_server_arg=$/,/x_server_arg=" --x-server/p' "$postinstall" >"$work/pi-arg.sh"
# shellcheck disable=SC2016 # expanded by the inner bash
[[ $(MACHINE_ARCH=x86_64 LYONA_X_SERVER=xorg bash -c '. "$1"; printf "%s" "$x_server_arg"' _ "$work/pi-arg.sh") == ' --x-server xorg' ]] ||
	fail 'install.sh is not told Xorg on x86_64'
# shellcheck disable=SC2016 # expanded by the inner bash
[[ -z $(MACHINE_ARCH=aarch64 LYONA_X_SERVER=xorg bash -c '. "$1"; printf "%s" "$x_server_arg"' _ "$work/pi-arg.sh") ]] ||
	fail 'install.sh is told an X server on aarch64'

printf 'test-lyona-x-server.sh: ok\n'
