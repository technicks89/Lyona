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
# and flags: fail-swap, fail-partway, no-keyserver, wrong-key, no-lsign.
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
-Sy) exit 0 ;;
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
--add) echo "$fpr" >>"$state/keyring" ;;
--lsign-key) [[ ! -e $state/no-lsign ]] ;;
--delete)
	grep -v -x -e "$2" "$state/keyring" >"$state/keyring.new" || true
	mv "$state/keyring.new" "$state/keyring"
	;;
esac
EOF

cat >"$bin/gpg" <<'EOF'
#!/bin/bash
state=${LYONA_TEST_STATE:?}
want=${*: -1}
[[ $want == --list-keys ]] && want=
while read -r fpr; do
	[[ -n $fpr ]] || continue
	[[ -z $want || ${fpr^^} == "${want^^}" || -e $state/wrong-key ]] || continue
	printf 'pub:-:255:22:%s:1781921437::::\nfpr:::::::::%s:\n' "${fpr: -16}" "$fpr"
done <"$state/keyring"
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

# ── a failed transaction leaves Xorg and takes the repository away ───────

new_case swap-fails
touch "$state/fail-swap"
if run use xlibre; then
	fail 'use xlibre succeeded though pacman failed'
fi
assert_contains "$state/out" 'failed before pacman changed anything; Xorg is still installed'
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'the repository was left after a failed swap'
grep -q '^xorg-server ' "$state/installed" || fail 'a failed swap removed the server'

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
rm "$state/fail-partway"
run use xorg || fail "use xorg did not recover a part-way switch: $(cat "$state/out")"
grep -q '^xorg-server ' "$state/installed" || fail 'use xorg did not bring the server back'

# ── the key: the fingerprint is checked, a mismatch is not trusted ───────

new_case wrong-key
touch "$state/wrong-key"
if run use xlibre; then
	fail 'a key with the wrong fingerprint was trusted'
fi
assert_contains "$state/out" 'fingerprint mismatch'
assert_no_line "$state/calls.log" "pacman-key --lsign-key $fingerprint"
cmp -s "$state/pacman.conf" <(pacman_conf_text) || fail 'a wrong key still added the repository'
no_backup 'a wrong key'

# The keyserver unreachable: XLibre's own copy, over HTTPS only.
new_case no-keyserver
touch "$state/no-keyserver"
run use xlibre || fail "use xlibre failed without the keyserver: $(cat "$state/out")"
assert_contains "$state/calls.log" "curl -fsSL --proto =https --tlsv1.2 -o"
assert_contains "$state/calls.log" 'https://xlibre-arch.github.io/xlibre-archlinux.asc'
assert_contains "$state/calls.log" 'pacman-key --add'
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

# ── aarch64 stays on Xorg ────────────────────────────────────────────────

new_case aarch64
machine=aarch64
if run use xlibre; then
	fail 'use xlibre went ahead on aarch64'
fi
assert_contains "$state/out" 'XLibre publishes no aarch64 packages'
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

printf 'test-lyona-x-server.sh: ok\n'
