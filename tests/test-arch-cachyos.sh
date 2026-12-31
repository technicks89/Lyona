#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

helper="$repo/scripts/lyona-cachyos"
bin="$work/bin"
mkdir -p "$bin"

cat >"$bin/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF
cat >"$bin/pacman" <<'EOF'
#!/bin/sh
printf 'pacman %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
# installed-package queries answer from LYONA_TEST_INSTALLED
case "$1 $2" in
"-Qq "*)
	case " ${LYONA_TEST_INSTALLED:-} " in
	*" $2 "*) exit 0 ;;
	esac
	exit 1
	;;
esac
if [ -n "${LYONA_TEST_PACMAN_FAIL:-}" ]; then
	case " $* " in
	*" $LYONA_TEST_PACMAN_FAIL "*) exit 1 ;;
	esac
fi
# Ctrl-C, a closed terminal or a stop during the run: a signal to the helper.
# KILL leaves it no time to clean up, as a power cut does.
if [ -n "${LYONA_TEST_SIGNAL:-}" ] && [ "$1" != -Qq ]; then
	kill -s "$LYONA_TEST_SIGNAL" "$PPID"
	# A terminal's Ctrl-C reaches pacman too.
	[ "$LYONA_TEST_SIGNAL" != INT ] || kill -s INT "$$"
fi
exit 0
EOF
cat >"$bin/pacman-key" <<'EOF'
#!/bin/sh
printf 'pacman-key %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
case "$1" in
--list-keys)
	printf 'pub   rsa3072 2021-08-10 [SC]\n'
	printf '      %s\n' "${LYONA_TEST_CACHYOS_KEY_FP:-882DCFE48E2051D48E2562ABF3B607488DB35A47}"
	;;
esac
exit 0
EOF
# The keyring's machine-readable listing: the received key, plus a second
# primary key when LYONA_TEST_CACHYOS_EXTRA_KEY is set (S12-18).
cat >"$bin/gpg" <<'EOF'
#!/bin/sh
printf 'gpg %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
for last_arg do :; done
if [ "$last_arg" = --list-keys ]; then
	[ "${LYONA_TEST_CACHYOS_LIST_FAIL:-}" != before ] || exit 1
	[ "${LYONA_TEST_CACHYOS_KEY_EXISTS:-0}" = 1 ] || exit 0
	printf 'pub:-:3072:1:F3B607488DB35A47:1628553600:::-:::scSC::::::23::0:\n'
	printf 'fpr:::::::::882DCFE48E2051D48E2562ABF3B607488DB35A47:\n'
	exit 0
fi
[ "${LYONA_TEST_CACHYOS_LIST_FAIL:-}" != after ] || exit 1
printf 'pub:-:3072:1:F3B607488DB35A47:1628553600:::-:::scSC::::::23::0:\n'
printf 'fpr:::::::::%s:\n' "${LYONA_TEST_CACHYOS_KEY_FP:-882DCFE48E2051D48E2562ABF3B607488DB35A47}"
if [ -n "${LYONA_TEST_CACHYOS_EXTRA_KEY:-}" ]; then
	printf 'pub:-:3072:1:1111111111111111:1628553600:::-:::scSC::::::23::0:\n'
	printf 'fpr:::::::::%s:\n' "$LYONA_TEST_CACHYOS_EXTRA_KEY"
fi
exit 0
EOF
cat >"$bin/grub-mkconfig" <<'EOF'
#!/bin/sh
printf 'grub-mkconfig %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
exit 0
EOF
# The machine the helper sees: x86_64, whatever the host is (ARM1-05).
cat >"$bin/uname" <<'EOF'
#!/bin/sh
if [ "${1:-}" = -m ]; then
	printf '%s\n' "${LYONA_TEST_MACHINE:-x86_64}"
	exit 0
fi
exec /usr/bin/uname "$@"
EOF
cat >"$bin/gcc" <<'EOF'
#!/bin/sh
printf '  -march=                    \t\t%s\n' "${LYONA_TEST_MARCH:-x86-64}"
exit 0
EOF
# pacman's architectures: one per line, as pacman 7 expands "auto" (#541).
cat >"$bin/pacman-conf" <<'EOF'
#!/bin/sh
printf 'pacman-conf %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
[ "${LYONA_TEST_PACMAN_CONF_FAIL:-0}" = 0 ] || exit 1
for arch in ${LYONA_TEST_ARCHES:-x86_64}; do printf '%s\n' "$arch"; done
EOF
# Never the real system bus: a test must not ask this machine's PackageKit to quit.
cat >"$bin/busctl" <<'EOF'
#!/bin/sh
printf 'busctl %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
exit 0
EOF
chmod +x "$bin"/*

make_ldso() {
	local path=$1 level=${2:-}
	cat >"$path" <<EOF
#!/bin/sh
cat <<'HELP'
Legacy HWCAP subdirectories under library search path directories:
  x86-64-v4
  x86-64-v3
HELP
EOF
	if [[ -n $level ]]; then
		printf 'printf "  %s (supported, searched)\\n"\n' "$level" >>"$path"
	fi
	chmod +x "$path"
}

fixture_pacman_conf() {
	cat >"$1" <<'EOF'
[options]
HoldPkg     = pacman glibc
Architecture = x86_64
ParallelDownloads = 5

[core]
Include = /etc/pacman.d/mirrorlist

[extra]
Include = /etc/pacman.d/mirrorlist

[multilib]
Include = /etc/pacman.d/mirrorlist
EOF
}

fail() {
	printf 'lyona-cachyos: %s\n' "$1" >&2
	[[ -n ${2:-} ]] && cat "$2" >&2
	exit 1
}

run_helper() {
	local case_dir=$1
	shift
	# INT as a terminal has it: run-tests runs this in the background, where it
	# is ignored, and a shell cannot trap an ignored signal.
	PATH="$bin:$PATH" \
		LYONA_TEST_LOG="$case_dir/calls.log" \
		LYONA_TEST_PACMAN_FAIL="${pacman_fail:-}" \
		LYONA_TEST_INSTALLED="${installed:-}" \
		LYONA_TEST_MARCH="${march:-x86-64}" \
		LYONA_TEST_MACHINE="${machine:-x86_64}" \
		LYONA_TEST_CACHYOS_KEY_FP="${cachyos_key_fp:-}" \
		LYONA_TEST_CACHYOS_EXTRA_KEY="${cachyos_extra_key:-}" \
		LYONA_TEST_CACHYOS_KEY_EXISTS="${cachyos_key_exists:-0}" \
		LYONA_TEST_CACHYOS_LIST_FAIL="${cachyos_list_fail:-}" \
		LYONA_TEST_ARCHES="${arches:-x86_64}" \
		LYONA_TEST_PACMAN_CONF_FAIL="${pacman_conf_fail:-0}" \
		LYONA_CACHYOS_PACMAN_CONF="$case_dir/pacman.conf" \
		LYONA_CACHYOS_PACKAGEKIT_CONF="$case_dir/packagekit-pacman.conf" \
		LYONA_CACHYOS_PACKAGEKIT_LOCK="$case_dir/packagekit.lock" \
		LYONA_CACHYOS_BOOT_DIR="$case_dir/boot" \
		LYONA_CACHYOS_GRUB_DEFAULTS="$case_dir/etc-default-grub" \
		LYONA_CACHYOS_LDSO="$case_dir/ldso" \
		LYONA_CACHYOS_NONINTERACTIVE=1 \
		env --default-signal=INT "$helper" "$@"
}

new_case() {
	local name=$1 level=${2-x86-64-v3}
	local case_dir="$work/$name"
	mkdir -p "$case_dir/boot"
	fixture_pacman_conf "$case_dir/pacman.conf"
	make_ldso "$case_dir/ldso" "$level"
	: >"$case_dir/calls.log"
	printf '%s\n' "$case_dir"
}

# /etc/PackageKit/alpm.d/pacman.conf as PackageKit 1.4 ships it.
fixture_packagekit_conf() {
	printf '%s\n' '# PackageKit alpm backend configuration' '[options]' \
		'Include = /etc/pacman.conf' 'HoldPkg = packagekit' >"$1"
}

section_order() {
	command grep -E '^\[' "$1" | tr '\n' ' '
}

# --- status reports an unconfigured system -----------------------------------
case_dir=$(new_case status)
run_helper "$case_dir" status >"$case_dir/out" 2>&1
grep -Fqx 'cachyos-repos: not configured' "$case_dir/out" ||
	fail 'status did not report an unconfigured system' "$case_dir/out"

# --- the repositories are x86_64 only ----------------------------------------
case_dir=$(new_case aarch64)
cp "$case_dir/pacman.conf" "$case_dir/pacman.conf.orig"
if machine=aarch64 run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1; then
	fail 'add-repos succeeded on aarch64' "$case_dir/out"
fi
grep -Fq 'x86_64 only (this machine is aarch64)' "$case_dir/out" ||
	fail 'add-repos on aarch64 did not say why it refused' "$case_dir/out"
cmp -s "$case_dir/pacman.conf" "$case_dir/pacman.conf.orig" ||
	fail 'add-repos on aarch64 changed pacman.conf'

# --- add-repos on a v3 machine ------------------------------------------------
case_dir=$(new_case v3)
cp "$case_dir/pacman.conf" "$case_dir/pacman.conf.orig"
run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'add-repos failed on a v3 fixture' "$case_dir/out"

expected_order='[cachyos-v3] [cachyos-core-v3] [cachyos-extra-v3] [cachyos] [core] [extra] [multilib] '
[[ $(section_order "$case_dir/pacman.conf") == "[options] $expected_order" ]] ||
	fail "unexpected repository order: $(section_order "$case_dir/pacman.conf")"

grep -Fqx 'Include = /etc/pacman.d/cachyos-v3-mirrorlist' "$case_dir/pacman.conf" ||
	fail 'the v3 blocks do not include the v3 mirrorlist'
grep -Fqx 'Architecture = auto' "$case_dir/pacman.conf" ||
	fail 'Architecture was not switched to auto'
# shellcheck disable=SC2016 # the literal pacman variables are what we look for
grep -Fq 'Server = https://cdn77.cachyos.org/repo/$arch/$repo' "$case_dir/pacman.conf" &&
	fail 'the bootstrap Server line was left in the final configuration'

backup=$(printf '%s\n' "$case_dir/pacman.conf.lyona-backup-"* | head -n1)
[[ -f $backup ]] || fail 'add-repos did not back up pacman.conf'
cmp -s "$backup" "$case_dir/pacman.conf.orig" ||
	fail 'the backup does not match the original pacman.conf'

grep -Fq 'pacman-key --recv-keys 882DCFE48E2051D48E2562ABF3B607488DB35A47 --keyserver keyserver.ubuntu.com' \
	"$case_dir/calls.log" || fail 'the signing key was not received' "$case_dir/calls.log"
grep -Fq 'pacman-key --lsign-key 882DCFE48E2051D48E2562ABF3B607488DB35A47' "$case_dir/calls.log" ||
	fail 'the signing key was not locally signed' "$case_dir/calls.log"

mapfile -t pacman_calls < <(grep '^pacman ' "$case_dir/calls.log")
[[ ${pacman_calls[0]} == 'pacman -Sy' ]] ||
	fail "first pacman call was ${pacman_calls[0]}"
[[ ${pacman_calls[1]} == 'pacman -S --needed --noconfirm cachyos-keyring cachyos-mirrorlist cachyos-v3-mirrorlist cachyos-v4-mirrorlist' ]] ||
	fail "keyring install call was ${pacman_calls[1]}"
[[ ${pacman_calls[2]} == 'pacman -S --needed --noconfirm cachyos/pacman' ]] ||
	fail "pacman replacement call was ${pacman_calls[2]}"
[[ ${pacman_calls[3]} == 'pacman -Syu --noconfirm' ]] ||
	fail "upgrade call was ${pacman_calls[3]}"

# --- a fingerprint mismatch refuses to trust the received key ----------------
case_dir=$(new_case bad-fingerprint)
cachyos_key_fp=0000000000000000000000000000000000000000 \
	run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 &&
	fail 'add-repos succeeded despite a signing-key fingerprint mismatch' "$case_dir/out"
grep -Fq 'pacman-key --recv-keys 882DCFE48E2051D48E2562ABF3B607488DB35A47 --keyserver keyserver.ubuntu.com' \
	"$case_dir/calls.log" || fail 'the signing key was not received' "$case_dir/calls.log"
grep -Fq 'pacman-key --delete 882DCFE48E2051D48E2562ABF3B607488DB35A47' "$case_dir/calls.log" &&
	fail 'a key absent from the received listing must not be deleted' "$case_dir/calls.log"
grep -Fq 'pacman-key --lsign-key 882DCFE48E2051D48E2562ABF3B607488DB35A47' "$case_dir/calls.log" &&
	fail 'a fingerprint mismatch must not be locally signed' "$case_dir/calls.log"

# --- a second primary key in the listing is refused too (S12-18) -------------
case_dir=$(new_case two-keys)
cachyos_extra_key=1111111111111111111111111111111111111111 \
	run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 &&
	fail 'add-repos trusted a listing with two primary keys' "$case_dir/out"
grep -Fq 'pacman-key --lsign-key' "$case_dir/calls.log" &&
	fail 'a listing with two primary keys must not be locally signed' "$case_dir/calls.log"
grep -Fq -- '--with-colons --list-keys 882DCFE48E2051D48E2562ABF3B607488DB35A47' "$case_dir/calls.log" ||
	fail 'the key was not checked in the machine-readable listing' "$case_dir/calls.log"

# Only a key absent before import and present afterwards may be removed.
grep -Fq 'pacman-key --delete 882DCFE48E2051D48E2562ABF3B607488DB35A47' "$case_dir/calls.log" ||
	fail 'the newly imported key was not deleted after verification failed' "$case_dir/calls.log"

case_dir=$(new_case existing-two-keys)
cachyos_key_exists=1 cachyos_extra_key=1111111111111111111111111111111111111111 \
	run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 &&
	fail 'add-repos trusted a listing with two primary keys' "$case_dir/out"
grep -Eq 'pacman-key --(delete|lsign-key)' "$case_dir/calls.log" &&
	fail 'verification failure modified an existing key' "$case_dir/calls.log"

# Listing failures before or after import preserve keys and stop configuration.
for phase in before after; do
	for existing in 0 1; do
		case_dir=$(new_case "list-failure-$phase-$existing")
		cp "$case_dir/pacman.conf" "$case_dir/original.conf"
		cachyos_key_exists=$existing cachyos_list_fail=$phase \
			run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 &&
			fail 'add-repos succeeded despite a key listing failure' "$case_dir/out"
		grep -Fq 'Could not list' "$case_dir/out" || fail 'listing error was not reported'
		grep -Eq 'pacman-key --(delete|lsign-key)|^pacman ' "$case_dir/calls.log" &&
			fail 'listing failure modified trust or installed packages' "$case_dir/calls.log"
		if [[ $phase == before ]]; then
			grep -Fq 'pacman-key --recv-keys' "$case_dir/calls.log" &&
				fail 'import proceeded after the initial listing failed'
		fi
		cmp -s "$case_dir/pacman.conf" "$case_dir/original.conf" ||
			fail 'listing failure changed pacman.conf'
	done
done

# --- --no-upgrade syncs but does not upgrade the running system --------------
case_dir=$(new_case no-upgrade)
run_helper "$case_dir" add-repos --no-upgrade >"$case_dir/out" 2>&1 ||
	fail 'add-repos --no-upgrade failed' "$case_dir/out"
grep -Fq 'pacman -Syu' "$case_dir/calls.log" &&
	fail '--no-upgrade still upgraded the system' "$case_dir/calls.log"
grep -Fqx 'pacman -Sy' "$case_dir/calls.log" ||
	fail '--no-upgrade did not sync the databases' "$case_dir/calls.log"
[[ $(section_order "$case_dir/pacman.conf") == '[options] [cachyos-v3] [cachyos-core-v3] [cachyos-extra-v3] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "--no-upgrade did not add the repositories: $(section_order "$case_dir/pacman.conf")"

# --- #328: --baseline on the live medium, raise-level on the new system ------
# The live medium cannot be upgraded: with --no-upgrade --baseline it gets only
# the baseline repository, and never the CachyOS pacman (a partial upgrade).
base_case=$(new_case baseline-only)
run_helper "$base_case" add-repos --no-upgrade --baseline >"$base_case/out" 2>&1 ||
	fail 'add-repos --no-upgrade --baseline failed' "$base_case/out"
grep -Fq 'cachyos/pacman' "$base_case/calls.log" &&
	fail '--baseline installed the CachyOS pacman' "$base_case/calls.log"
grep -Fq 'pacman -Syu' "$base_case/calls.log" &&
	fail '--baseline --no-upgrade upgraded the system' "$base_case/calls.log"
[[ $(section_order "$base_case/pacman.conf") == '[options] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "--baseline added more than the baseline repository: $(section_order "$base_case/pacman.conf")"
# The new system then moves to its level, the CachyOS pacman between full upgrades.
: >"$base_case/calls.log"
run_helper "$base_case" raise-level >"$base_case/raise.out" 2>&1 ||
	fail 'raise-level failed' "$base_case/raise.out"
mapfile -t pacman_calls < <(grep '^pacman ' "$base_case/calls.log")
[[ ${pacman_calls[*]} == 'pacman -Syu --noconfirm pacman -S --needed --noconfirm cachyos/pacman pacman -Syu --noconfirm' ]] ||
	fail "raise-level ran: ${pacman_calls[*]}"
[[ $(section_order "$base_case/pacman.conf") == '[options] [cachyos-v3] [cachyos-core-v3] [cachyos-extra-v3] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "raise-level did not add the v3 repositories: $(section_order "$base_case/pacman.conf")"
: >"$base_case/calls.log"
run_helper "$base_case" raise-level >"$base_case/raise2.out" 2>&1 ||
	fail 'a second raise-level failed' "$base_case/raise2.out"
if ! grep -Fq 'already configured' "$base_case/raise2.out" || grep -q '^pacman ' "$base_case/calls.log"; then
	fail 'a second raise-level did more than report the level' "$base_case/calls.log"
fi

set +e
run_helper "$case_dir" add-repos --bogus >"$case_dir/bogus.out" 2>&1
status=$?
set -e
[[ $status -ne 0 ]] || fail 'add-repos accepted an unknown option'

# --- add-repos is idempotent --------------------------------------------------
cp "$case_dir/pacman.conf" "$case_dir/pacman.conf.configured"
: >"$case_dir/calls.log"
run_helper "$case_dir" add-repos >"$case_dir/out2" 2>&1 ||
	fail 'a second add-repos failed' "$case_dir/out2"
grep -Fq 'already configured' "$case_dir/out2" ||
	fail 'a second add-repos did not report the existing configuration' "$case_dir/out2"
cmp -s "$case_dir/pacman.conf" "$case_dir/pacman.conf.configured" ||
	fail 'a second add-repos rewrote pacman.conf'
[[ ! -s $case_dir/calls.log ]] ||
	fail 'a second add-repos ran pacman' "$case_dir/calls.log"

run_helper "$case_dir" status >"$case_dir/out3" 2>&1
grep -Fqx 'cachyos-repos: configured' "$case_dir/out3" ||
	fail 'status did not report the configured system' "$case_dir/out3"

# --- v4 and znver4 detection --------------------------------------------------
case_dir=$(new_case v4 x86-64-v4)
run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'add-repos failed on a v4 fixture' "$case_dir/out"
[[ $(section_order "$case_dir/pacman.conf") == '[options] [cachyos-v4] [cachyos-core-v4] [cachyos-extra-v4] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "unexpected v4 repository order: $(section_order "$case_dir/pacman.conf")"
grep -Fqx 'Include = /etc/pacman.d/cachyos-v4-mirrorlist' "$case_dir/pacman.conf" ||
	fail 'the v4 blocks do not include the v4 mirrorlist'

case_dir=$(new_case znver4 x86-64-v4)
march=znver5 run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'add-repos failed on a znver4 fixture' "$case_dir/out"
[[ $(section_order "$case_dir/pacman.conf") == '[options] [cachyos-znver4] [cachyos-core-znver4] [cachyos-extra-znver4] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "unexpected znver4 repository order: $(section_order "$case_dir/pacman.conf")"
grep -Fqx 'Include = /etc/pacman.d/cachyos-v4-mirrorlist' "$case_dir/pacman.conf" ||
	fail 'the znver4 blocks do not include the v4 mirrorlist'

# --- a baseline machine gets the plain repository only ------------------------
case_dir=$(new_case baseline "")
run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'add-repos failed on a baseline fixture' "$case_dir/out"
[[ $(section_order "$case_dir/pacman.conf") == '[options] [cachyos] [core] [extra] [multilib] ' ]] ||
	fail "unexpected baseline repository order: $(section_order "$case_dir/pacman.conf")"
grep -Fq 'cachyos/pacman' "$case_dir/calls.log" &&
	fail 'a baseline machine should not need the CachyOS pacman build'

# --- a failed step restores pacman.conf --------------------------------------
case_dir=$(new_case rollback)
cp "$case_dir/pacman.conf" "$case_dir/pacman.conf.orig"
set +e
pacman_fail=cachyos-keyring run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1
status=$?
set -e
[[ $status -ne 0 ]] || fail 'add-repos reported success after a failed package install'
grep -Fq 'Restored' "$case_dir/out" || fail 'add-repos did not report the restore' "$case_dir/out"
cmp -s "$case_dir/pacman.conf" "$case_dir/pacman.conf.orig" ||
	fail 'pacman.conf was not restored after a failed add-repos'
grep -Fq 'pacman -Syu' "$case_dir/calls.log" &&
	fail 'add-repos upgraded the system after a failed step'

# --- install-kernel requires the repositories --------------------------------
case_dir=$(new_case kernel-without-repos)
set +e
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1
status=$?
set -e
[[ $status -ne 0 ]] || fail 'install-kernel ran without the CachyOS repositories'
grep -Fq 'add-repos' "$case_dir/out" ||
	fail 'install-kernel did not point at add-repos' "$case_dir/out"
[[ ! -s $case_dir/calls.log ]] ||
	fail 'install-kernel ran pacman without the repositories' "$case_dir/calls.log"

# --- install-kernel clones the systemd-boot entry ----------------------------
case_dir=$(new_case kernel-sdboot)
run_helper "$case_dir" add-repos >/dev/null 2>&1
mkdir -p "$case_dir/boot/loader/entries"
entries="$case_dir/boot/loader/entries"
cat >"$entries/2026-08-26_10-00-00_linux.conf" <<'EOF'
# Created by: archinstall
# Created on: 2026-08-26_10-00-00
title	Arch Linux (linux)
linux	/vmlinuz-linux
initrd	/initramfs-linux.img
options root=PARTUUID=1234 rw rootfstype=btrfs
EOF
cp "$entries/2026-08-26_10-00-00_linux.conf" "$case_dir/entry.orig"
: >"$case_dir/calls.log"
touch "$case_dir/boot/vmlinuz-linux-cachyos"
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed with a systemd-boot layout' "$case_dir/out"

new_entry="$entries/2026-08-26_10-00-00_linux-cachyos.conf"
[[ -f $new_entry ]] || {
	printf 'entries: %s\n' "$(ls "$entries")" >&2
	fail 'install-kernel did not add a systemd-boot entry'
}
grep -Fqx 'linux	/vmlinuz-linux-cachyos' "$new_entry" ||
	fail 'the cloned entry does not point at the CachyOS kernel image' "$new_entry"
grep -Fqx 'initrd	/initramfs-linux-cachyos.img' "$new_entry" ||
	fail 'the cloned entry does not point at the CachyOS initramfs' "$new_entry"
grep -Fqx 'title	Arch Linux (linux-cachyos)' "$new_entry" ||
	fail 'the cloned entry kept the old title' "$new_entry"
grep -Fqx 'options root=PARTUUID=1234 rw rootfstype=btrfs' "$new_entry" ||
	fail 'the cloned entry lost the kernel command line' "$new_entry"
cmp -s "$entries/2026-08-26_10-00-00_linux.conf" "$case_dir/entry.orig" ||
	fail 'install-kernel modified the existing boot entry'
grep -Fq 'pacman -S --needed --noconfirm linux-cachyos' "$case_dir/calls.log" ||
	fail 'install-kernel did not install the kernel' "$case_dir/calls.log"
grep -Fq 'linux-cachyos-headers' "$case_dir/calls.log" &&
	fail 'install-kernel installed headers nothing asked for' "$case_dir/calls.log"

: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel >"$case_dir/out2" 2>&1 ||
	fail 'a second install-kernel failed' "$case_dir/out2"
grep -Fq 'already exists' "$case_dir/out2" ||
	fail 'a second install-kernel did not detect the existing entry' "$case_dir/out2"
[[ $(find "$entries" -name '*linux-cachyos*' | wc -l) -eq 1 ]] ||
	fail 'a second install-kernel added a duplicate boot entry'

# --- the default boot entry is pinned, never handed to the new kernel --------
case_dir=$(new_case kernel-default-pin)
run_helper "$case_dir" add-repos >/dev/null 2>&1
entries="$case_dir/boot/loader/entries"
mkdir -p "$entries"
cat >"$entries/2026-08-26_10-00-00_linux.conf" <<'EOF'
title	Arch Linux (linux)
linux	/vmlinuz-linux
initrd	/initramfs-linux.img
options root=PARTUUID=1234 rw
EOF
printf 'timeout 5\nconsole-mode keep\n' >"$case_dir/boot/loader/loader.conf"
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed while pinning the default entry' "$case_dir/out"
grep -Fqx 'default 2026-08-26_10-00-00_linux.conf' "$case_dir/boot/loader/loader.conf" ||
	fail 'the default boot entry was not pinned to the existing kernel' "$case_dir/boot/loader/loader.conf"
grep -Fq 'timeout 5' "$case_dir/boot/loader/loader.conf" ||
	fail 'pinning the default entry discarded the existing loader.conf'

# --- an explicit default is left alone ---------------------------------------
case_dir=$(new_case kernel-default-kept)
run_helper "$case_dir" add-repos >/dev/null 2>&1
entries="$case_dir/boot/loader/entries"
mkdir -p "$entries"
cat >"$entries/2026-08-26_10-00-00_linux.conf" <<'EOF'
title	Arch Linux (linux)
linux	/vmlinuz-linux
initrd	/initramfs-linux.img
EOF
printf 'default 2026-08-26_10-00-00_linux.conf\ntimeout 3\n' \
	>"$case_dir/boot/loader/loader.conf"
cp "$case_dir/boot/loader/loader.conf" "$case_dir/loader.orig"
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed with an explicit default entry' "$case_dir/out"
cmp -s "$case_dir/boot/loader/loader.conf" "$case_dir/loader.orig" ||
	fail 'install-kernel rewrote an explicit default boot entry'

# --- --make-default: the image install boots CachyOS by default -------------
# The first kernel named becomes the default, replacing an explicit default;
# the stock kernel stays in the menu, and the rest of loader.conf is kept.
case_dir=$(new_case kernel-make-default)
run_helper "$case_dir" add-repos >/dev/null 2>&1
entries="$case_dir/boot/loader/entries"
mkdir -p "$entries"
cat >"$entries/2026-08-26_10-00-00_linux.conf" <<'EOF'
title	Arch Linux (linux)
linux	/vmlinuz-linux
initrd	/initramfs-linux.img
EOF
printf 'default 2026-08-26_10-00-00_linux.conf\ntimeout 3\n' >"$case_dir/boot/loader/loader.conf"
run_helper "$case_dir" install-kernel --make-default linux-cachyos linux-cachyos-lts >"$case_dir/out" 2>&1 ||
	fail 'install-kernel --make-default failed' "$case_dir/out"
if [[ $(grep -c '^default ' "$case_dir/boot/loader/loader.conf") -ne 1 ]] ||
	! grep -Fqx 'default 2026-08-26_10-00-00_linux-cachyos.conf' "$case_dir/boot/loader/loader.conf"; then
	fail 'the CachyOS kernel is not the one default entry' "$case_dir/boot/loader/loader.conf"
fi
grep -Fqx 'timeout 3' "$case_dir/boot/loader/loader.conf" ||
	fail 'making CachyOS the default discarded the rest of loader.conf'
test -f "$entries/2026-08-26_10-00-00_linux.conf" ||
	fail 'the stock kernel entry is gone'
# Again, with the entries there: still linux-cachyos, never the -lts one.
run_helper "$case_dir" install-kernel --make-default linux-cachyos linux-cachyos-lts >"$case_dir/out2" 2>&1 ||
	fail 'a second install-kernel --make-default failed' "$case_dir/out2"
grep -Fqx 'default 2026-08-26_10-00-00_linux-cachyos.conf' "$case_dir/boot/loader/loader.conf" ||
	fail 'a rerun moved the default off linux-cachyos' "$case_dir/boot/loader/loader.conf"

# --- several kernels can be installed at once --------------------------------
case_dir=$(new_case kernel-multiple)
run_helper "$case_dir" add-repos >/dev/null 2>&1
entries="$case_dir/boot/loader/entries"
mkdir -p "$entries"
cat >"$entries/2026-08-26_10-00-00_linux.conf" <<'EOF'
title	Arch Linux (linux)
linux	/vmlinuz-linux
initrd	/initramfs-linux.img
EOF
: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel linux-cachyos linux-cachyos-lts \
	>"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed with several kernels' "$case_dir/out"
grep -Fq 'pacman -S --needed --noconfirm linux-cachyos linux-cachyos-lts' \
	"$case_dir/calls.log" ||
	fail 'install-kernel did not install every kernel' "$case_dir/calls.log"
[[ -f $entries/2026-08-26_10-00-00_linux-cachyos.conf ]] ||
	fail 'no boot entry for linux-cachyos'
[[ -f $entries/2026-08-26_10-00-00_linux-cachyos-lts.conf ]] ||
	fail 'no boot entry for linux-cachyos-lts'
grep -Fqx 'default 2026-08-26_10-00-00_linux.conf' "$case_dir/boot/loader/loader.conf" ||
	fail 'installing several kernels changed the default boot entry'

# --- headers come only when asked for, or when DKMS is present ---------------
case_dir=$(new_case kernel-with-headers)
run_helper "$case_dir" add-repos >/dev/null 2>&1
: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel --with-headers >"$case_dir/out" 2>&1 ||
	fail 'install-kernel --with-headers failed' "$case_dir/out"
grep -Fq 'pacman -S --needed --noconfirm linux-cachyos linux-cachyos-headers' \
	"$case_dir/calls.log" ||
	fail '--with-headers did not install the headers' "$case_dir/calls.log"

case_dir=$(new_case kernel-dkms-present)
run_helper "$case_dir" add-repos >/dev/null 2>&1
: >"$case_dir/calls.log"
installed=dkms run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed with DKMS installed' "$case_dir/out"
grep -Fq 'pacman -S --needed --noconfirm linux-cachyos linux-cachyos-headers' \
	"$case_dir/calls.log" ||
	fail 'headers were not installed even though DKMS is present' "$case_dir/calls.log"

# --- install-kernel regenerates the GRUB configuration -----------------------
case_dir=$(new_case kernel-grub)
run_helper "$case_dir" add-repos >/dev/null 2>&1
mkdir -p "$case_dir/boot/grub"
: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed with a GRUB layout' "$case_dir/out"
grep -Fq "grub-mkconfig -o $case_dir/boot/grub/grub.cfg" "$case_dir/calls.log" ||
	fail 'install-kernel did not regenerate the GRUB configuration' "$case_dir/calls.log"

# --- --make-default under GRUB: GRUB_TOP_LEVEL leads the menu with it (#235) -
case_dir=$(new_case kernel-grub-default)
run_helper "$case_dir" add-repos >/dev/null 2>&1
mkdir -p "$case_dir/boot/grub"
printf 'GRUB_DEFAULT=saved\nGRUB_TIMEOUT=5\nGRUB_TOP_LEVEL="/boot/vmlinuz-linux"\n' >"$case_dir/etc-default-grub"
: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel --make-default linux-cachyos linux-cachyos-lts >"$case_dir/out" 2>&1 ||
	fail 'install-kernel --make-default failed with a GRUB layout' "$case_dir/out"
grep -Fqx 'GRUB_TOP_LEVEL="/boot/vmlinuz-linux-cachyos"' "$case_dir/etc-default-grub" ||
	fail 'GRUB does not lead with linux-cachyos' "$case_dir/etc-default-grub"
[[ $(grep -c '^GRUB_TOP_LEVEL=' "$case_dir/etc-default-grub") -eq 1 ]] ||
	fail 'GRUB_TOP_LEVEL is set more than once' "$case_dir/etc-default-grub"
grep -Fqx 'GRUB_DEFAULT=0' "$case_dir/etc-default-grub" ||
	fail 'GRUB does not boot its first entry' "$case_dir/etc-default-grub"
grep -Fqx 'GRUB_TIMEOUT=5' "$case_dir/etc-default-grub" ||
	fail 'making linux-cachyos the default discarded the rest of the GRUB defaults'
grep -Fq "grub-mkconfig -o $case_dir/boot/grub/grub.cfg" "$case_dir/calls.log" ||
	fail 'the GRUB configuration was not regenerated' "$case_dir/calls.log"
if grep -q 'GRUB may order' "$case_dir/out"; then
	fail 'install-kernel --make-default still warned about the GRUB menu order' "$case_dir/out"
fi

# --- an unknown bootloader is reported, not guessed at -----------------------
case_dir=$(new_case kernel-unknown-bootloader)
run_helper "$case_dir" add-repos >/dev/null 2>&1
: >"$case_dir/calls.log"
run_helper "$case_dir" install-kernel >"$case_dir/out" 2>&1 ||
	fail 'install-kernel failed without a bootloader layout' "$case_dir/out"
grep -Fq 'No GRUB or systemd-boot layout' "$case_dir/out" ||
	fail 'install-kernel did not warn about the unknown bootloader' "$case_dir/out"

# --- PackageKit gets pacman's architectures (#541) ---------------------------
v3_arches='x86_64 x86_64_v2 x86_64_v3'
packagekit_mark='# Lyona: the architectures pacman uses (lyona-cachyos sync-packagekit, #541)'
quit_call='busctl --system --auto-start=no call org.freedesktop.PackageKit /org/freedesktop/PackageKit org.freedesktop.PackageKit SuggestDaemonQuit'

case_dir=$(new_case packagekit-sync)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed' "$case_dir/out"
# After the Include, so the mirrorlists' $arch is expanded before the list is set.
printf '%s\n' '# PackageKit alpm backend configuration' '[options]' \
	'Include = /etc/pacman.conf' "$packagekit_mark" \
	'Architecture = x86_64,x86_64_v2,x86_64_v3' 'HoldPkg = packagekit' >"$case_dir/expected"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/expected" ||
	fail 'PackageKit was not given the architectures after its Include' "$case_dir/packagekit-pacman.conf"
grep -Fq "pacman-conf --config $case_dir/pacman.conf Architecture" "$case_dir/calls.log" ||
	fail 'the architectures were not read from pacman.conf' "$case_dir/calls.log"
[[ $(grep -Fxc "$quit_call" "$case_dir/calls.log") -eq 1 ]] ||
	fail 'a running PackageKit was not asked to quit once after the change' "$case_dir/calls.log"
grep -Fq 'x86_64,x86_64_v2,x86_64_v3' "$case_dir/out" ||
	fail 'sync-packagekit did not say what it set' "$case_dir/out"

# Run again (the pacman hook, every PackageKit or pacman upgrade): nothing changes.
: >"$case_dir/calls.log"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'a second sync-packagekit failed' "$case_dir/out"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/expected" ||
	fail 'a second sync-packagekit changed the file' "$case_dir/packagekit-pacman.conf"
grep -Fq busctl "$case_dir/calls.log" &&
	fail 'PackageKit was asked to quit with nothing changed' "$case_dir/calls.log"
[[ ! -s $case_dir/out ]] || fail 'an unchanged sync-packagekit printed something' "$case_dir/out"

# pacman's list changes: the line follows it.
arches='x86_64 x86_64_v2 x86_64_v3 x86_64_v4' run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 ||
	fail 'sync-packagekit failed on a v4 list'
grep -Fxq 'Architecture = x86_64,x86_64_v2,x86_64_v3,x86_64_v4' "$case_dir/packagekit-pacman.conf" ||
	fail 'the line did not follow pacman' "$case_dir/packagekit-pacman.conf"
[[ $(grep -c '^Architecture' "$case_dir/packagekit-pacman.conf") -eq 1 ]] ||
	fail 'the old line was left beside the new one' "$case_dir/packagekit-pacman.conf"

# One architecture is what PackageKit works out itself: the line goes.
: >"$case_dir/calls.log"
arches=x86_64 run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 ||
	fail 'sync-packagekit failed on one architecture'
fixture_packagekit_conf "$case_dir/clean"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/clean" ||
	fail 'one architecture did not put the file back' "$case_dir/packagekit-pacman.conf"
grep -Fxq "$quit_call" "$case_dir/calls.log" ||
	fail 'PackageKit was not asked to quit after the line went' "$case_dir/calls.log"

# --remove (make uninstall) takes it out whatever pacman says.
arches=$v3_arches run_helper "$case_dir" sync-packagekit >/dev/null 2>&1
arches=$v3_arches run_helper "$case_dir" sync-packagekit --remove >/dev/null 2>&1 ||
	fail 'sync-packagekit --remove failed'
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/clean" ||
	fail '--remove did not put the file back' "$case_dir/packagekit-pacman.conf"
run_helper "$case_dir" sync-packagekit --bogus >"$case_dir/out" 2>&1 &&
	fail 'sync-packagekit accepted an unknown option'
grep -Fq 'Unknown sync-packagekit option' "$case_dir/out" ||
	fail 'the unknown option was not named' "$case_dir/out"

# Nothing is guessed: no PackageKit, an unknown layout, an unreadable pacman.conf
# or an odd architecture leave the file alone, and the hook does not fail.
case_dir=$(new_case packagekit-absent)
arches=$v3_arches run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed without PackageKit' "$case_dir/out"
[[ ! -e $case_dir/packagekit-pacman.conf && ! -s $case_dir/out ]] ||
	fail 'sync-packagekit acted without PackageKit installed' "$case_dir/out"
grep -Fq busctl "$case_dir/calls.log" && fail 'PackageKit was asked to quit without being installed'

case_dir=$(new_case packagekit-layout)
printf '[options]\nHoldPkg = packagekit\n' >"$case_dir/packagekit-pacman.conf"
cp "$case_dir/packagekit-pacman.conf" "$case_dir/orig"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed on an unknown layout' "$case_dir/out"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/orig" ||
	fail 'sync-packagekit changed a file it does not recognise'
grep -Fq 'does not include /etc/pacman.conf' "$case_dir/out" ||
	fail 'the unknown layout was not reported' "$case_dir/out"

case_dir=$(new_case packagekit-unreadable)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
cp "$case_dir/packagekit-pacman.conf" "$case_dir/orig"
pacman_conf_fail=1 arches=$v3_arches run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed when pacman-conf did' "$case_dir/out"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/orig" ||
	fail "sync-packagekit changed the file without pacman's list"
grep -Fq 'pacman-conf could not read' "$case_dir/out" ||
	fail 'the pacman-conf failure was not reported' "$case_dir/out"
# shellcheck disable=SC2016 # a literal $ in an architecture name is the point
arches='x86_64 x86_64$v3' run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed on an odd architecture' "$case_dir/out"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/orig" ||
	fail "an odd architecture name was written to PackageKit's file"

# add-repos and raise-level bring PackageKit along.
case_dir=$(new_case packagekit-add-repos)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
arches=$v3_arches run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'add-repos failed with PackageKit installed' "$case_dir/out"
grep -Fxq 'Architecture = x86_64,x86_64_v2,x86_64_v3' "$case_dir/packagekit-pacman.conf" ||
	fail 'add-repos did not give PackageKit the architectures' "$case_dir/packagekit-pacman.conf"

case_dir=$(new_case packagekit-raise-level)
run_helper "$case_dir" add-repos --baseline >/dev/null 2>&1 || fail 'add-repos --baseline failed'
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
arches=$v3_arches run_helper "$case_dir" raise-level >"$case_dir/out" 2>&1 ||
	fail 'raise-level failed with PackageKit installed' "$case_dir/out"
grep -Fxq 'Architecture = x86_64,x86_64_v2,x86_64_v3' "$case_dir/packagekit-pacman.conf" ||
	fail 'raise-level did not give PackageKit the architectures' "$case_dir/packagekit-pacman.conf"

# A written-out list in pacman.conf: PackageKit would put it whole into the
# server URLs, so it reads a copy with $arch as pacman expands it, the first one.
# shellcheck disable=SC2016 # pacman's own variables, not the shell's
copy_mark='# Lyona: pacman.conf with $arch as pacman expands it (lyona-cachyos sync-packagekit, #541)'
case_dir=$(new_case packagekit-written-list)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
sed -i 's/^Architecture = x86_64$/Architecture = x86_64 x86_64_v2 x86_64_v3 x86_64_v4   # by hand/' "$case_dir/pacman.conf"
arches='x86_64 x86_64_v2 x86_64_v3 x86_64_v4' run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed on a written-out list' "$case_dir/out"
copy="$case_dir/lyona-pacman.conf"
printf '%s\n' '# PackageKit alpm backend configuration' '[options]' "$copy_mark" "Include = $copy" \
	"$packagekit_mark" 'Architecture = x86_64,x86_64_v2,x86_64_v3,x86_64_v4' 'HoldPkg = packagekit' \
	>"$case_dir/expected"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/expected" ||
	fail 'PackageKit was not pointed at the copy' "$case_dir/packagekit-pacman.conf"
# The copy is pacman.conf line for line, but for one Architecture: the first.
diff <(grep -v '^#' "$copy") <(sed 's/^Architecture = .*/Architecture = x86_64/' "$case_dir/pacman.conf") >"$case_dir/diff" ||
	fail 'the copy is not pacman.conf with the first architecture' "$case_dir/diff"
[[ $(grep -c '^Architecture' "$copy") -eq 1 ]] || fail 'the copy has more than one Architecture' "$copy"
grep -Fq 'reading' "$case_dir/out" || fail 'sync-packagekit did not say PackageKit reads a copy' "$case_dir/out"

# Unchanged: nothing is written and PackageKit is not asked to quit.
: >"$case_dir/calls.log"
arches='x86_64 x86_64_v2 x86_64_v3 x86_64_v4' run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1
grep -Fq busctl "$case_dir/calls.log" && fail 'an unchanged copy asked PackageKit to quit' "$case_dir/calls.log"
[[ ! -s $case_dir/out ]] || fail 'an unchanged copy printed something' "$case_dir/out"

# A hand edit of pacman.conf (a repository added) reaches the copy at the next run.
# shellcheck disable=SC2016 # pacman's own variables, not the shell's
printf '\n[lyona-test]\nServer = https://example.invalid/$arch/$repo\n' >>"$case_dir/pacman.conf"
arches='x86_64 x86_64_v2 x86_64_v3 x86_64_v4' run_helper "$case_dir" sync-packagekit >/dev/null 2>&1
grep -Fqx '[lyona-test]' "$copy" || fail 'the copy did not follow an edit of pacman.conf' "$copy"
grep -Fq busctl "$case_dir/calls.log" || fail 'a changed copy did not ask PackageKit to quit' "$case_dir/calls.log"

# Back to "auto": PackageKit reads pacman.conf itself again, and the copy goes.
sed -i 's/^Architecture = .*/Architecture = auto/' "$case_dir/pacman.conf"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 ||
	fail 'sync-packagekit failed going back to auto'
printf '%s\n' '# PackageKit alpm backend configuration' '[options]' 'Include = /etc/pacman.conf' \
	"$packagekit_mark" 'Architecture = x86_64,x86_64_v2,x86_64_v3' 'HoldPkg = packagekit' >"$case_dir/expected"
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/expected" ||
	fail 'going back to auto did not restore the Include' "$case_dir/packagekit-pacman.conf"
[[ ! -e $copy ]] || fail 'the copy was left behind once PackageKit no longer reads it'

# Two Architecture lines: pacman joins them, PackageKit would keep the last.
case_dir=$(new_case packagekit-two-lines)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
sed -i 's/^Architecture = x86_64$/Architecture = x86_64\nArchitecture = x86_64_v3/' "$case_dir/pacman.conf"
arches='x86_64 x86_64_v3' run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 ||
	fail 'sync-packagekit failed on two Architecture lines'
grep -Fxq "Include = $case_dir/lyona-pacman.conf" "$case_dir/packagekit-pacman.conf" ||
	fail 'two Architecture lines did not use the copy' "$case_dir/packagekit-pacman.conf"
grep -Fxq 'Architecture = x86_64' "$case_dir/lyona-pacman.conf" ||
	fail 'the copy does not keep the first architecture' "$case_dir/lyona-pacman.conf"
[[ $(grep -c '^Architecture' "$case_dir/lyona-pacman.conf") -eq 1 ]] ||
	fail 'the copy kept both Architecture lines' "$case_dir/lyona-pacman.conf"

# A single written-out architecture is read the same by both: no copy.
case_dir=$(new_case packagekit-one-word)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >/dev/null 2>&1
grep -Fxq 'Include = /etc/pacman.conf' "$case_dir/packagekit-pacman.conf" ||
	fail 'one architecture in pacman.conf used the copy' "$case_dir/packagekit-pacman.conf"
[[ ! -e $case_dir/lyona-pacman.conf ]] || fail 'one architecture in pacman.conf wrote a copy'

# --remove (make uninstall) puts the packaged file back from the copy mode too.
case_dir=$(new_case packagekit-remove-copy)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
fixture_packagekit_conf "$case_dir/clean"
sed -i 's/^Architecture = x86_64$/Architecture = x86_64 x86_64_v3/' "$case_dir/pacman.conf"
arches='x86_64 x86_64_v3' run_helper "$case_dir" sync-packagekit >/dev/null 2>&1
[[ -e $case_dir/lyona-pacman.conf ]] || fail 'the copy was not written before --remove'
run_helper "$case_dir" sync-packagekit --remove >/dev/null 2>&1 || fail 'sync-packagekit --remove failed on the copy'
cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/clean" ||
	fail '--remove did not put the packaged file back' "$case_dir/packagekit-pacman.conf"
[[ ! -e $case_dir/lyona-pacman.conf ]] || fail '--remove left the copy'

# An Architecture set in a file pacman.conf's [options] includes: pacman reads
# it as its own, so PackageKit gets the copy, with that file written in.
case_dir=$(new_case packagekit-included-arch)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
mkdir -p "$case_dir/options.d"
printf '%s\n' 'ParallelDownloads = 5' 'Architecture = x86_64 x86_64_v3' >"$case_dir/options.d/10-arch.conf"
printf '%s\n' 'Color' >"$case_dir/options.d/20-color.conf"
sed -i "s|^Architecture = x86_64\$|Include = $case_dir/options.d/*.conf|" "$case_dir/pacman.conf"
arches='x86_64 x86_64_v3' run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
	fail 'sync-packagekit failed on an included Architecture' "$case_dir/out"
copy="$case_dir/lyona-pacman.conf"
grep -Fxq "Include = $copy" "$case_dir/packagekit-pacman.conf" ||
	fail 'an included Architecture did not use the copy' "$case_dir/packagekit-pacman.conf"
grep -Fq "$case_dir/options.d" "$copy" && fail 'the copy still includes the [options] files' "$copy"
for want in 'ParallelDownloads = 5' 'Color' 'Architecture = x86_64'; do
	grep -Fxq "$want" "$copy" || fail "the copy lacks '$want' from the included files" "$copy"
done
[[ $(grep -c '^Architecture' "$copy") -eq 1 ]] || fail 'the copy has more than one Architecture' "$copy"
grep -Fxq '[core]' "$copy" || fail 'the copy lost the repositories after the Include' "$copy"

# Included options with one word, or none: PackageKit reads pacman.conf itself.
case_dir=$(new_case packagekit-included-plain)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
printf '%s\n' 'Architecture = auto' 'ParallelDownloads = 5' >"$case_dir/options.conf"
sed -i "s|^Architecture = x86_64\$|Include = $case_dir/options.conf|" "$case_dir/pacman.conf"
arches=$v3_arches run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 ||
	fail 'sync-packagekit failed on included plain options'
grep -Fxq 'Include = /etc/pacman.conf' "$case_dir/packagekit-pacman.conf" ||
	fail 'included plain options used the copy' "$case_dir/packagekit-pacman.conf"
[[ ! -e $case_dir/lyona-pacman.conf ]] || fail 'included plain options wrote a copy'

# A file pacman.conf includes that cannot be read: nothing changes, nothing
# half-written is left for PackageKit.
case_dir=$(new_case packagekit-included-unreadable)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
fixture_packagekit_conf "$case_dir/clean"
printf '%s\n' 'Architecture = x86_64 x86_64_v3' >"$case_dir/options.conf"
chmod 000 "$case_dir/options.conf"
sed -i "s|^Architecture = x86_64\$|Include = $case_dir/options.conf|" "$case_dir/pacman.conf"
if [[ ! -r $case_dir/options.conf ]]; then
	arches='x86_64 x86_64_v3' run_helper "$case_dir" sync-packagekit >"$case_dir/out" 2>&1 ||
		fail 'an unreadable included file failed sync-packagekit' "$case_dir/out"
	grep -Fq 'left as they are' "$case_dir/out" || fail 'an unreadable included file was not reported' "$case_dir/out"
	cmp -s "$case_dir/packagekit-pacman.conf" "$case_dir/clean" ||
		fail 'an unreadable included file changed PackageKit' "$case_dir/packagekit-pacman.conf"
	[[ ! -e $case_dir/lyona-pacman.conf ]] || fail 'an unreadable included file left a copy'
fi
chmod 644 "$case_dir/options.conf"

# One sync at a time: a second waits for the lock the first holds.
case_dir=$(new_case packagekit-lock)
fixture_packagekit_conf "$case_dir/packagekit-pacman.conf"
: >"$case_dir/packagekit.lock"
flock "$case_dir/packagekit.lock" sh -c 'sleep 2; echo released >"$1"' sh "$case_dir/released" &
holder=$!
sleep 0.5
arches=$v3_arches run_helper "$case_dir" sync-packagekit >/dev/null 2>&1 || fail 'sync-packagekit failed behind the lock'
[[ -e $case_dir/released ]] || fail 'sync-packagekit did not wait for the lock'
grep -Fq "$packagekit_mark" "$case_dir/packagekit-pacman.conf" ||
	fail 'sync-packagekit did not sync once the lock was free' "$case_dir/packagekit-pacman.conf"
wait "$holder"

# The drop-in: PackageKit's service syncs before it starts, never failing it.
dropin="$repo/config/systemd/packagekit-lyona-architectures.conf"
grep -Fxq '[Service]' "$dropin" || fail 'the drop-in has no [Service] section' "$dropin"
grep -Fxq 'ExecStartPre=-@PREFIX@/bin/lyona-cachyos sync-packagekit' "$dropin" ||
	fail 'the drop-in does not sync before PackageKit starts, failure allowed' "$dropin"

# --- install.sh exposes the options and defaults to leaving Arch alone -------
os_release="$work/os-release"
printf 'ID=arch\nPRETTY_NAME="Arch Linux"\n' >"$os_release"
clean_conf="$work/clean-pacman.conf"
fixture_pacman_conf "$clean_conf"
configured_conf="$work/configured-pacman.conf"
{
	printf '[options]\n\n[cachyos-v3]\nInclude = /etc/pacman.d/cachyos-v3-mirrorlist\n\n'
	printf '[core]\nInclude = /etc/pacman.d/mirrorlist\n'
} >"$configured_conf"

# The CachyOS options are x86_64 only, so the summary is taken for that machine
# whatever the host is.
installer_summary() {
	local conf=$1
	shift
	DWM_TEST_MODE=1 DWM_OS_RELEASE="$os_release" DWM_MACHINE=x86_64 \
		LYONA_CACHYOS_PACMAN_CONF="$conf" \
		"$repo/install.sh" --dry-run --profile full "$@" 2>&1
}

installer_summary "$clean_conf" >"$work/summary-default.out" ||
	fail 'install.sh --dry-run failed' "$work/summary-default.out"
grep -Fq 'CachyOS repositories: not requested' "$work/summary-default.out" ||
	fail 'the default summary does not report the CachyOS option' "$work/summary-default.out"
grep -Fq 'CachyOS kernel: not requested' "$work/summary-default.out" ||
	fail 'the default summary does not report the kernel option' "$work/summary-default.out"

installer_summary "$clean_conf" --enable-cachyos-repos >"$work/summary-repos.out" ||
	fail 'install.sh --enable-cachyos-repos failed' "$work/summary-repos.out"
grep -Fq 'CachyOS repositories: approved' "$work/summary-repos.out" ||
	fail '--enable-cachyos-repos was not recorded' "$work/summary-repos.out"
grep -Fq 'CachyOS kernel: not requested' "$work/summary-repos.out" ||
	fail '--enable-cachyos-repos should not select the kernel' "$work/summary-repos.out"

installer_summary "$clean_conf" --cachyos-kernel >"$work/summary-kernel.out" ||
	fail 'install.sh --cachyos-kernel failed' "$work/summary-kernel.out"
grep -Fq 'CachyOS repositories: approved' "$work/summary-kernel.out" ||
	fail '--cachyos-kernel does not imply the repositories' "$work/summary-kernel.out"
grep -Fq 'CachyOS kernel: linux-cachyos with a boot entry' "$work/summary-kernel.out" ||
	fail '--cachyos-kernel was not recorded' "$work/summary-kernel.out"

installer_summary "$configured_conf" >"$work/summary-configured.out" ||
	fail 'install.sh --dry-run failed on a configured system' "$work/summary-configured.out"
grep -Fq 'CachyOS repositories: already configured' "$work/summary-configured.out" ||
	fail 'an existing CachyOS setup was not detected' "$work/summary-configured.out"

set +e
DWM_TEST_MODE=1 DWM_OS_RELEASE="$os_release" DWM_INSTALL_CACHYOS_REPOS=bogus \
	"$repo/install.sh" --dry-run >"$work/summary-bogus.out" 2>&1
status=$?
set -e
[[ $status -ne 0 ]] || fail 'install.sh accepted an invalid DWM_INSTALL_CACHYOS_REPOS'
grep -Fq 'Unsupported CACHYOS_REPOS_APPROVED value' "$work/summary-bogus.out" ||
	fail 'install.sh did not reject the invalid value' "$work/summary-bogus.out"

# --- add-repos interrupted (#625) ------------------------------------------------
for signal in HUP INT TERM; do
	case_dir=$work/interrupted-$signal
	mkdir -p "$case_dir/boot"
	fixture_pacman_conf "$case_dir/pacman.conf"
	cp "$case_dir/pacman.conf" "$case_dir/before"
	if LYONA_TEST_SIGNAL=$signal run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1; then
		fail "add-repos interrupted by $signal reported success" "$case_dir/out"
	fi
	cmp -s "$case_dir/before" "$case_dir/pacman.conf" ||
		fail "add-repos interrupted by $signal left pacman.conf changed" "$case_dir/pacman.conf"
	grep -Fq 'Interrupted; restored' "$case_dir/out" || fail "$signal was not explained" "$case_dir/out"
done
# Killed: the half-made setup is not taken for a finished one, and the next run
# finishes it, with a backup that does not have it.
case_dir=$work/interrupted-KILL
mkdir -p "$case_dir/boot"
fixture_pacman_conf "$case_dir/pacman.conf"
! LYONA_TEST_SIGNAL=KILL run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a killed add-repos reported success' "$case_dir/out"
grep -Fxq '[cachyos]' "$case_dir/pacman.conf" || fail 'the killed run left no half-made setup to test'
rm -f "$case_dir"/pacman.conf.lyona-backup-*
run_helper "$case_dir" status >"$case_dir/out" 2>&1 || :
! grep -Fxq 'cachyos-repos: configured' "$case_dir/out" ||
	fail 'a half-made CachyOS setup counts as configured' "$case_dir/out"
run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 || fail 'add-repos failed after a killed run' "$case_dir/out"
if ! grep -Fxq 'Include = /etc/pacman.d/cachyos-mirrorlist' "$case_dir/pacman.conf" ||
	grep -Fq 'cdn77.cachyos.org' "$case_dir/pacman.conf"; then
	fail 'add-repos after a killed run did not finish the setup' "$case_dir/pacman.conf"
fi
status=0
grep -q '^\[cachyos' "$case_dir"/pacman.conf.lyona-backup-* || status=$?
[[ $status == 1 ]] || fail 'the backup after a killed run is missing, or holds the half-made setup'
# A finished setup that names the same server is a finished one.
# shellcheck disable=SC2016 # pacman's own variables
sed -i 's|^Include = /etc/pacman.d/cachyos-mirrorlist$|&\nServer = https://cdn77.cachyos.org/repo/$arch/$repo|' "$case_dir/pacman.conf"
run_helper "$case_dir" status >"$case_dir/out" 2>&1 || :
grep -Fxq 'cachyos-repos: configured' "$case_dir/out" ||
	fail 'a setup with the CDN as its server does not count as configured' "$case_dir/out"
# What a run of 2026.12.0 that was killed left, before or after it installed the
# mirrorlists: no mark.
case_dir=$work/interrupted-legacy
mkdir -p "$case_dir/boot"
fixture_pacman_conf "$case_dir/pacman.conf"
! LYONA_TEST_SIGNAL=KILL run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a killed add-repos reported success' "$case_dir/out"
sed -i '/^# lyona: the CachyOS setup/d' "$case_dir/pacman.conf"
rm -f "$case_dir"/pacman.conf.lyona-backup-*
installed=cachyos-mirrorlist run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail "add-repos failed after 2026.12.0's killed run" "$case_dir/out"
grep -Fxq 'Include = /etc/pacman.d/cachyos-mirrorlist' "$case_dir/pacman.conf" ||
	fail "add-repos took 2026.12.0's half-made setup for a finished one" "$case_dir/pacman.conf"
# Also when that next run fails at the signing key.
case_dir=$work/interrupted-key
mkdir -p "$case_dir/boot"
fixture_pacman_conf "$case_dir/pacman.conf"
! LYONA_TEST_SIGNAL=KILL run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a killed add-repos reported success' "$case_dir/out"
grep -Fxq '[cachyos]' "$case_dir/pacman.conf" || fail 'the killed run left no half-made setup to test'
! cachyos_key_fp=0000000000000000000000000000000000000000 run_helper "$case_dir" add-repos \
	>"$case_dir/out" 2>&1 || fail 'add-repos went on with a wrong signing key' "$case_dir/out"
! grep -q '^\[cachyos' "$case_dir/pacman.conf" ||
	fail 'a failed key import kept the half-made setup' "$case_dir/pacman.conf"
# Interrupted while it writes the clean pacman.conf back: the first install of
# that file, in place or staged beside it, leaves half of it and is stopped.
case_dir=$work/interrupted-retry
mkdir -p "$case_dir/boot"
fixture_pacman_conf "$case_dir/pacman.conf"
# The first run set Architecture, which stays: the clean copy is made from it.
sed 's/^Architecture = .*/Architecture = auto/' "$case_dir/pacman.conf" >"$case_dir/before"
! LYONA_TEST_SIGNAL=KILL run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a killed add-repos reported success' "$case_dir/out"
real_install=$(command -v install)
cat >"$bin/install" <<STUB
#!/bin/sh
for target do :; done
if [ "\${target%.lyona-new}" = "$case_dir/pacman.conf" ] && [ ! -e "$case_dir/torn" ]; then
	: >"$case_dir/torn"
	printf '[options]\n' >"\$target"
	kill -s TERM "\$PPID"
	exit 0
fi
exec "$real_install" "\$@"
STUB
chmod +x "$bin/install"
! run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'an interrupted retry reported success' "$case_dir/out"
rm -f "$bin/install"
[[ -e $case_dir/torn ]] || fail 'the retry never wrote the clean pacman.conf'
cmp -s "$case_dir/before" "$case_dir/pacman.conf" ||
	fail 'an interrupted retry left pacman.conf half written' "$case_dir/pacman.conf"
[[ ! -e $case_dir/pacman.conf.lyona-new ]] || fail 'an interrupted retry left its staged file'
# When that write fails (a full disk), pacman.conf is left whole and the backup named.
case_dir=$work/failed-retry
mkdir -p "$case_dir/boot"
fixture_pacman_conf "$case_dir/pacman.conf"
! LYONA_TEST_SIGNAL=KILL run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a killed add-repos reported success' "$case_dir/out"
rm -f "$case_dir"/pacman.conf.lyona-backup-*
cp "$case_dir/pacman.conf" "$case_dir/before"
cat >"$bin/install" <<STUB
#!/bin/sh
for target do :; done
if [ "\${target%.lyona-new}" = "$case_dir/pacman.conf" ]; then
	printf '[options]\n' >"\$target"
	exit 1
fi
exec "$real_install" "\$@"
STUB
chmod +x "$bin/install"
! run_helper "$case_dir" add-repos >"$case_dir/out" 2>&1 ||
	fail 'a retry that could not write pacman.conf reported success' "$case_dir/out"
rm -f "$bin/install"
cmp -s "$case_dir/before" "$case_dir/pacman.conf" ||
	fail 'a failed write left pacman.conf changed' "$case_dir/pacman.conf"
[[ ! -e $case_dir/pacman.conf.lyona-new ]] || fail 'a failed write left its staged file'
backup=$(compgen -G "$case_dir/pacman.conf.lyona-backup-*") || fail 'a failed write kept no backup'
grep -Fq "$backup" "$case_dir/out" || fail 'a failed write did not name the backup' "$case_dir/out"
# The same for every other write of pacman.conf, by add-repos and raise-level:
# the writes from FROM to TO (counted from 1) fail halfway.
failing_writes() { # FROM TO CASE_DIR HELPER_ARGS...
	local from=$1 to=$2 case_dir=$3 status=0
	shift 3
	rm -f "$case_dir/writes" "$case_dir"/pacman.conf.lyona-backup-*
	cat >"$bin/install" <<STUB
#!/bin/sh
for target do :; done
if [ "\${target%.lyona-new}" = "$case_dir/pacman.conf" ]; then
	printf 'write\n' >>"$case_dir/writes"
	n=\$(wc -l <"$case_dir/writes")
	if [ "\$n" -ge $from ] && [ "\$n" -le $to ]; then
		printf '[options]\n' >"\$target"
		exit 1
	fi
fi
exec "$real_install" "\$@"
STUB
	chmod +x "$bin/install"
	run_helper "$case_dir" "$@" >"$case_dir/out" 2>&1 || status=$?
	rm -f "$bin/install"
	[[ $status != 0 ]] || fail "$1 reported success although pacman.conf could not be written" "$case_dir/out"
	[[ ! -e $case_dir/pacman.conf.lyona-new ]] || fail "$1 left its staged file after a failed write"
	backup=$(compgen -G "$case_dir/pacman.conf.lyona-backup-*") || fail "$1 kept no backup after a failed write"
	grep -Fq "$backup" "$case_dir/out" || fail "$1 did not name the backup after a failed write" "$case_dir/out"
}
for write in 1 2; do
	case_dir=$(new_case "failed-write-$write")
	cp "$case_dir/pacman.conf" "$case_dir/before"
	failing_writes "$write" "$write" "$case_dir" add-repos
	cmp -s "$case_dir/before" "$case_dir/pacman.conf" ||
		fail "add-repos did not restore pacman.conf when write $write failed" "$case_dir/pacman.conf"
done
# The restore fails too: the file is still whole, and the message says so.
case_dir=$(new_case failed-restore)
failing_writes 2 99 "$case_dir" add-repos
grep -Fxq '[multilib]' "$case_dir/pacman.conf" ||
	fail 'a failed restore left pacman.conf half written' "$case_dir/pacman.conf"
grep -Fq 'could not be restored' "$case_dir/out" || fail 'a failed restore was not reported' "$case_dir/out"
for last in 1 99; do
	case_dir=$(new_case "failed-raise-$last")
	run_helper "$case_dir" add-repos --no-upgrade --baseline >"$case_dir/out" 2>&1 ||
		fail 'add-repos --baseline failed' "$case_dir/out"
	cp "$case_dir/pacman.conf" "$case_dir/before"
	failing_writes 1 "$last" "$case_dir" raise-level
	cmp -s "$case_dir/before" "$case_dir/pacman.conf" ||
		fail 'raise-level left pacman.conf changed after a failed write' "$case_dir/pacman.conf"
done
grep -Fq 'could not be restored' "$case_dir/out" || fail 'a failed restore was not reported' "$case_dir/out"

printf 'CachyOS repository and kernel helper: PASS\n'
