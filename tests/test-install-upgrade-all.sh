#!/usr/bin/env bash
set -euo pipefail

# lyona-upgrade-all replaced Topgrade (#569). install.sh's plan no longer
# offers Topgrade; its old option and DWM_INSTALL_TOPGRADE are accepted, said
# to do nothing, and change nothing, in the 2026.12 releases. Its headers are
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

# The live-install check (lyona-install-verify.sh, used by dev-sync-install.sh
# and lyona-update) compares the built tool and its man page with the
# installed ones, and backs them up; a tree without the build skips both.
verify_lines() { # PREFIX: the lines verify_install prints about the tool
	USER_HOME=$work/home PREFIX=$1 DATADIR=$1/share XSESSIONSDIR=$1/xsessions \
		XDG_DATA_HOME=$work/data XDG_STATE_HOME=$work/state XDG_CONFIG_HOME=$work/config \
		LYONA_INSTALL_REPO_DIR=$repo lyona_lib=$repo/scripts bash --posix -c '
		. "$LYONA_INSTALL_REPO_DIR/scripts/lyona-install-verify.sh"
		prepare_expected_files
		verify_install 2>&1 || :
		[ "${2:-}" != backup ] || { backup_live_install >/dev/null; tar -tf "$backup_dir/system-files.tar"; }
	' bash "$1" "${2:-}" | grep -F lyona-upgrade-all || :
}
built=$repo/lyona-upgrade-all/build/lyona-upgrade-all
if [[ -x $built ]]; then
	live=$work/live
	mkdir -p "$live/bin" "$live/share/man/man1"
	grep -Fq 'MISSING INSTALL: lyona-upgrade-all (' <<<"$(verify_lines "$live")"
	cp "$built" "$live/bin/lyona-upgrade-all"
	version=$(awk '$1 == "VERSION" && $2 == "=" { print $3; exit }' "$repo/config.mk")
	sed "s/VERSION/$version/g" "$repo/lyona-upgrade-all/lyona-upgrade-all.1" >"$live/share/man/man1/lyona-upgrade-all.1"
	[[ -z $(verify_lines "$live") ]] || {
		printf 'a current install was reported:\n%s\n' "$(verify_lines "$live")" >&2
		exit 1
	}
	printf 'changed\n' >>"$live/bin/lyona-upgrade-all"
	grep -Fq 'MISMATCH: lyona-upgrade-all (' <<<"$(verify_lines "$live")"
	backed_up=$(verify_lines "$live" backup)
	grep -Eq 'bin/lyona-upgrade-all$' <<<"$backed_up"
	grep -Eq 'man1/lyona-upgrade-all\.1$' <<<"$backed_up"
else
	printf 'SKIP: the live-install check (lyona-upgrade-all is not built)\n'
fi

printf 'upgrade-all install tests: PASS\n'
