#!/usr/bin/env bash
set -euo pipefail

# lyona-upgrade-all replaced Topgrade (#569). install.sh's plan no longer
# offers Topgrade; its old option and DWM_INSTALL_TOPGRADE are accepted, said
# to do nothing, and change nothing, until the next release. Its headers are
# required packages, and nothing installs Topgrade any more.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
mkdir -p "$work/home"
printf 'ID=arch\nNAME="Arch Linux"\n' >"$work/os-release"

plan() { # OUTPUT [INSTALL.SH OPTIONS...]
	local output=$1
	shift
	env HOME="$work/home" DWM_TEST_MODE=1 DWM_OS_RELEASE="$work/os-release" \
		DWM_MACHINE=x86_64 \
		"$repo/install.sh" --dry-run --non-interactive --profile full "$@" \
		>"$work/$output" 2>&1
}

plan full.out
if grep -Fi topgrade "$work/full.out"; then
	printf 'The plan still mentions Topgrade.\n' >&2
	exit 1
fi
plan option.out --skip-topgrade
grep -Fq -- '--skip-topgrade does nothing now: lyona-upgrade-all replaced Topgrade' "$work/option.out"
diff <(grep -v 'does nothing now' "$work/option.out") "$work/full.out"
DWM_INSTALL_TOPGRADE=false plan env.out
grep -Fq 'DWM_INSTALL_TOPGRADE does nothing now' "$work/env.out"
diff <(grep -v 'does nothing now' "$work/env.out") "$work/full.out"

# Nothing installs Topgrade any more; install.sh fails rather than finish
# without lyona-upgrade-all.
[[ ! -e $repo/scripts/install-topgrade ]]
if grep -n 'scripts/install-topgrade\|install_topgrade_profile\|topgrade-bin' "$repo/install.sh" "$repo/Makefile" "$repo/scripts/dwm-aur.sh"; then
	printf 'Topgrade is still installed from somewhere.\n' >&2
	exit 1
fi
grep -Fq '[[ -x lyona-upgrade-all/build/lyona-upgrade-all ]] ||' "$repo/install.sh"
# An update or uninstall removes the old install-topgrade command.
grep -Eq '^RETIRED_COMMAND_NAMES = .*\binstall-topgrade\b' "$repo/Makefile"
# The headers are their own group, never `build`, which an installed
# lyona-update from before #569 requires of the release it updates to.
# shellcheck source=scripts/dwm-packages.sh
. "$repo/scripts/dwm-packages.sh"
[[ $(dwm_packages arch build-upgrade-all | paste -sd ' ') == 'tomlplusplus cli11' ]]
# A new install requires them: the required profile, and install.sh's
# required batch.
for package in tomlplusplus cli11; do
	grep -Fxq "$package" < <(dwm_packages arch required) || {
		printf 'The required profile lacks %s.\n' "$package" >&2
		exit 1
	}
done
grep -Fq 'dwm_collect_packages build build-upgrade-all x11 runtime-required' "$repo/install.sh"
if dwm_packages arch build | grep -Fx -e tomlplusplus -e cli11; then
	printf 'The build group holds lyona-upgrade-all headers.\n' >&2
	exit 1
fi

printf 'upgrade-all install tests: PASS\n'
