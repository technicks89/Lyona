#!/usr/bin/env bash
set -euo pipefail

# The full-suite workflow and scripts/ci-local.sh (its local twin) must not drift:
# they take the package set from one profile and the environment from one file.
# Nothing here runs Docker or the network.
# The aarch64 job (ARM1-05) is checked too: it reuses ci-local.sh rather than
# repeating it.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
# The package map's Xorg names, which are Arch's (#599): on a machine that
# runs XLibre the map names XLibre's packages, from XLibre's own repository.
LYONA_X_SERVER=xorg
export LYONA_X_SERVER

workflow=$repo/.github/workflows/full-suite.yml
local_runner=$repo/scripts/ci-local.sh
env_file=$repo/scripts/ci-env.sh
assert_file "$workflow"
assert_file "$local_runner"
assert_file "$env_file"

# shellcheck source=scripts/dwm-packages.sh
source "$repo/scripts/dwm-packages.sh"
# shellcheck source=scripts/ci-env.sh
source "$env_file"

# ── the package set ───────────────────────────────────────────────────────

# The x86_64 job's set, whichever machine runs this: on aarch64 the profile
# drops the packages Arch Linux ARM lacks (shellcheck, archiso; ARM1-02).
export ARCH=x86_64
ci_full=$(dwm_packages arch ci-full | awk 'NF' | LC_ALL=C sort -u)
[[ -n $ci_full ]] || fail 'the ci-full profile is empty'
for profile in full ci-smoke qml-validation ci-tools; do
	missing=$(LC_ALL=C comm -13 <(printf '%s\n' "$ci_full") \
		<(dwm_packages arch "$profile" | awk 'NF' | LC_ALL=C sort -u))
	[[ -z $missing ]] || fail "ci-full lacks packages of the $profile profile: $missing"
done
# What the suite needs beyond the desktop: named here on purpose, so removing one
# from the profile cannot go unnoticed.
for tool in shellcheck shfmt archiso python-dbus python-pillow xorg-server-xvfb \
	xorg-xauth xdotool inotify-tools jq dbus python-yaml tk; do
	grep -Fxq "$tool" <<<"$ci_full" || fail "ci-full does not install $tool"
done

# Both installers ask for the profile, and neither keeps a package list of its own.
for file in "$workflow" "$local_runner"; do
	[[ $(grep -Fc 'dwm_packages arch ci-full' "$file") -eq 1 ]] ||
		fail "$(basename "$file") must take its packages from 'dwm_packages arch ci-full' exactly once"
	for stale in 'dwm_packages arch ci-smoke' 'dwm_packages arch qml-validation' \
		'dwm_packages arch full' 'shellcheck shfmt'; do
		if grep -Fq "$stale" "$file"; then
			fail "$(basename "$file") still assembles the package set itself ($stale)"
		fi
	done
done

# ── the environment ───────────────────────────────────────────────────────

# The workflow's literals are the same values scripts/ci-env.sh defines.
grep -Fq "DWM_TEST_TMP_ROOT: $CI_TEST_ROOT" "$workflow" || fail 'workflow DWM_TEST_TMP_ROOT differs from ci-env.sh'
grep -Fq "image: $CI_BASE_IMAGE" "$workflow" || fail 'workflow container image differs from ci-env.sh'
# Every Arch container is that one image, by digest (#631).
[[ $CI_BASE_IMAGE =~ ^archlinux:base-devel@sha256:[0-9a-f]{64}$ ]] || fail "CI_BASE_IMAGE is not pinned by digest: $CI_BASE_IMAGE"
while IFS= read -r used; do
	[[ $used == "$CI_BASE_IMAGE" ]] || fail "a workflow uses $used, not the CI_BASE_IMAGE of ci-env.sh"
done < <(sed -nE "s/^ *(image|container): *[\"']?(archlinux[^ \"']*).*/\2/p" "$repo"/.github/workflows/*.y*ml)
grep -Fq "$CI_HOME $CI_RUNTIME_DIR" "$workflow" || fail 'workflow runner directories differ from ci-env.sh'
grep -Fq "HOME=$CI_HOME XDG_RUNTIME_DIR=$CI_RUNTIME_DIR" "$workflow" ||
	fail 'workflow runner environment differs from ci-env.sh'
for option in "${CI_SECURITY_OPTS[@]}"; do
	[[ $option == --security-opt ]] && continue
	grep -Fq -- "--security-opt $option" "$workflow" || fail "workflow lacks --security-opt $option (ci-env.sh has it)"
done
# ci-local.sh reads them from there instead of repeating them.
grep -Fq 'ci-env.sh' "$local_runner" || fail 'ci-local.sh does not source ci-env.sh'
for literal in "$CI_TEST_ROOT" "$CI_HOME" "$CI_RUNTIME_DIR" 'seccomp=unconfined' 'apparmor=unconfined'; do
	if grep -Fq -- "$literal" "$local_runner"; then
		fail "ci-local.sh repeats $literal instead of using ci-env.sh"
	fi
done
[[ $CI_WORKSPACE == /__w/Lyona/Lyona ]] || fail 'the workspace path is the one GitHub mounts for this repository'

# ── the aarch64 job (ARM1-05) ─────────────────────────────────────────────

# It runs ci-local.sh itself, on the image the image script builds, so it has
# no package list or environment of its own to drift.
alarm_image=$repo/scripts/ci-archlinuxarm-image.sh
alarm_key=$repo/scripts/ci-archlinuxarm.asc
assert_file "$alarm_image"
assert_file "$alarm_key"
aarch64_job=$(awk '/^  full-suite-aarch64:/{f=1;print;next} f&&/^  [A-Za-z0-9_-]+:/{f=0} f' "$workflow")
[[ -n $aarch64_job ]] || fail 'the workflow has no full-suite-aarch64 job'
grep -Fq 'runs-on: ubuntu-24.04-arm' <<<"$aarch64_job" || fail 'the aarch64 job does not run on ubuntu-24.04-arm'
grep -Fq 'if: inputs.aarch64' <<<"$aarch64_job" || fail 'the aarch64 job is not behind its input'
grep -Fq 'scripts/ci-archlinuxarm-image.sh lyona-archlinuxarm:base-devel' <<<"$aarch64_job" ||
	fail 'the aarch64 job does not build its image with scripts/ci-archlinuxarm-image.sh'
grep -Fq 'scripts/ci-local.sh --base-image lyona-archlinuxarm:base-devel' <<<"$aarch64_job" ||
	fail 'the aarch64 job does not run ci-local.sh on that image'
if grep -Eq 'dwm_packages|pacman ' <<<"$aarch64_job"; then
	fail 'the aarch64 job assembles packages itself instead of through ci-local.sh'
fi
# Manual only until it has been green several times in a row (ARM1-05).
grep -Eq '^  (push|pull_request)' "$workflow" && fail 'the full-suite workflow runs on pushes or pull requests'
# The pinned signer is the key kept beside the script.
signer=$(sed -n 's/^signer=\([0-9A-F]\{40\}\)$/\1/p' "$alarm_image")
[[ $signer == 68B3537F39A313B3E574D06777193F152BDBE6A6 ]] ||
	fail "the image script pins $signer, not the Arch Linux ARM Build System key"
if command -v gpg >/dev/null 2>&1; then
	make_workspace
	mkdir -m 0700 "$work/gnupg"
	key_fprs=$(gpg --homedir "$work/gnupg" --batch --with-colons --import-options show-only \
		--import "$alarm_key" 2>/dev/null | awk -F: '$1 == "fpr" { print $10 }')
	grep -Fxq "$signer" <<<"$key_fprs" || fail "scripts/ci-archlinuxarm.asc is not the key $signer"
fi

printf 'CI parity: PASS\n'
