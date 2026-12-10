#!/usr/bin/env bash
set -euo pipefail

# The terminal workspace (#552): tmux replaced Herdr. install.sh's plan names
# the terminals and tmux; the old Herdr options (--install-herdr,
# --skip-herdr, DWM_INSTALL_HERDR) are accepted, said to do nothing, and
# change nothing, in the 2026.12 releases.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
mkdir -p "$work/home"
printf 'ID=arch\nNAME="Arch Linux"\n' >"$work/os-release"

plan() { # MACHINE OUTPUT [INSTALL.SH OPTIONS...]
	local machine=$1 output=$2
	shift 2
	env HOME="$work/home" DWM_TEST_MODE=1 DWM_OS_RELEASE="$work/os-release" \
		DWM_MACHINE="$machine" \
		"$repo/install.sh" --dry-run --non-interactive --profile recommended "$@" \
		>"$work/$output" 2>&1
}

plan x86_64 x86.out
grep -Fq 'Terminal: ghostty, kitty or xfce4-terminal, chosen when one opens by what the GPU can run' "$work/x86.out"
grep -Fq 'Terminal workspace: tmux (set DWM_TMUX=1 to open it in every terminal)' "$work/x86.out"
if grep -Fqi herdr "$work/x86.out"; then
	printf 'The plan still mentions Herdr:\n%s\n' "$(grep -Fi herdr "$work/x86.out")" >&2
	exit 1
fi

# Ghostty is not packaged for Arch Linux ARM.
printf 'ID=archarm\nNAME="Arch Linux ARM"\nID_LIKE=arch\n' >"$work/os-release"
plan aarch64 aarch64.out
grep -Fq 'Terminal: kitty or xfce4-terminal, chosen when one opens by what the GPU can run' "$work/aarch64.out"
printf 'ID=arch\nNAME="Arch Linux"\n' >"$work/os-release"

for option in --install-herdr --skip-herdr; do
	plan x86_64 "option$option.out" "$option"
	grep -Fq -- "$option does nothing now: Herdr was replaced by tmux" "$work/option$option.out"
	# Otherwise the same plan.
	diff <(grep -v 'does nothing now' "$work/option$option.out") "$work/x86.out"
done
DWM_INSTALL_HERDR=true plan x86_64 env.out
grep -Fq 'DWM_INSTALL_HERDR does nothing now' "$work/env.out"

# Nothing installs Herdr any more.
[[ ! -e $repo/scripts/install-herdr ]]
if grep -nE 'herdr\.dev|install-herdr"?$|scripts/install-herdr' "$repo/install.sh" "$repo/Makefile"; then
	printf 'Herdr is still installed from somewhere.\n' >&2
	exit 1
fi
# An update removes the install-herdr an earlier release installed.
grep -Eq '^RETIRED_COMMAND_NAMES = .*\binstall-herdr\b' "$repo/Makefile"

printf 'terminal workspace tests: PASS\n'
