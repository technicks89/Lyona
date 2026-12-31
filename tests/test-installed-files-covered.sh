#!/bin/sh
set -eu

# #627: the check after an update compares every file make install-system
# installs, and a copy that fails inside it stops the install. A file added to
# install-system only was neither checked nor rolled back; the rollback half is
# in tests/test-lyona-update-root-backups.sh, which needs root.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

# Installed with a prefix inside the workspace, which the files name, and a
# DESTDIR for the fixed system paths; then the two are taken apart.
prefix=$work/prefix
dest=$work/system
data=$prefix/data
staged_install() {
	make -s -C "$repo" install-system DESTDIR="$dest" PREFIX="$prefix" MANPREFIX="$prefix/share/man" \
		DATADIR="$data" XSESSIONSDIR="$prefix/xsessions"
}
# What is installed is for every account, whatever umask the installer has: with
# 077 other accounts could not read the themes, with 000 they could write them.
for mask in 000 077; do
	rm -rf "$dest"
	(umask "$mask" && staged_install) >"$work/install.log" 2>&1 || {
		lyona_show_file "$work/install.log"
		fail "the staged install failed (umask $mask)"
	}
	(cd "$dest" && find ".$prefix" etc usr ! -type l \( -perm /022 -o ! -perm -444 -o -type d ! -perm -111 \) \
		-printf '%m %p\n') | grep -vE '^[0-7]+ \./.*/prefix$' >"$work/modes" || :
	[ ! -s "$work/modes" ] || fail "installed with the wrong mode under umask $mask: $(head -5 "$work/modes")"
done
# What lies outside PREFIX's own folders is named in SYSTEM_FILES, which the
# root helper of an earlier release reads; the polkit actions have their list.
make -s --no-print-directory -C "$repo" PREFIX="$prefix" DATADIR="$data" MANPREFIX="$prefix/share/man" \
	--eval="lyona-test-print: ; @printf '%s\n' \$(SYSTEM_FILES)" lyona-test-print >"$work/system-files"
[ "$(wc -l <"$work/system-files")" -ge 10 ] || fail 'the Makefile names too few SYSTEM_FILES'
unnamed=$(cd "$dest" && find etc usr -type f -printf '/%p\n' | grep -v '^/usr/share/polkit-1/actions/' |
	grep -vFx /etc/lyona-release | grep -vFx -f "$work/system-files" || :)
[ -z "$unnamed" ] || fail "installed outside PREFIX and not in the Makefile's SYSTEM_FILES:
$unnamed"
mv "$dest$prefix" "$prefix"

# verify [LIBRARY-DIR [TREE]]: the check's messages, with this tree's library or
# another, for this tree or another. Backed up in between, as an update does.
verify() {
	USER_HOME=$work/home PREFIX=$prefix MANPREFIX=$prefix/share/man DATADIR=$data \
		XSESSIONSDIR=$prefix/xsessions XDG_DATA_HOME=$work/home/data XDG_STATE_HOME=$work/home/state \
		XDG_CONFIG_HOME=$work/home/config DWM_DEV_SYNC_SKIP_PRIVILEGED_TRUST=1 DWM_TEST_MODE=1 \
		LYONA_INSTALL_SYSTEM_ROOT=$dest LYONA_INSTALL_REPO_DIR=${2:-$repo} lyona_lib=${1:-$repo/scripts} \
		bash --posix -c '. "$lyona_lib/lyona-install-verify.sh"
			prepare_expected_files; backup_live_install >/dev/null; verify_install' 2>&1 || :
}

mkdir -p "$work/home/config" "$work/home/data"
cp -aL "$repo/config/quickshell" "$work/home/config/quickshell"
verify >"$work/clean"
if grep -E '^(MISSING|MISMATCH|STALE)' "$work/clean"; then
	fail 'a complete install was reported as wrong'
fi

# A system file only a later release knows of, from its Makefile's list, has to
# be there.
mkdir "$work/later"
ln -s "$repo"/* "$work/later/"
rm "$work/later/Makefile"
sed 's|^SYSTEM_FILES = |&/etc/systemd/system/lyona-later.service |' "$repo/Makefile" >"$work/later/Makefile"
verify "$repo/scripts" "$work/later" >"$work/later.out"
[ "$(grep -cE '^(MISSING|MISMATCH|STALE)' "$work/later.out")" = 1 ] || {
	lyona_show_file "$work/later.out"
	fail 'one system file is missing, and the check reports something else'
}
assert_contains "$work/later.out" "MISSING INSTALL: system file ($dest/etc/systemd/system/lyona-later.service)"

# An update to this release is checked by the library of the release before it,
# with its own list of what goes where: it must find this install complete too.
tag=$(git -C "$repo" describe --tags --abbrev=0 HEAD 2>/dev/null || true)
if [ -n "$tag" ] && [ "$(git -C "$repo" rev-parse "$tag^{commit}")" = "$(git -C "$repo" rev-parse HEAD)" ]; then
	tag=$(git -C "$repo" describe --tags --abbrev=0 HEAD^ 2>/dev/null || true)
fi
if [ -n "$tag" ]; then
	mkdir -p "$work/previous"
	git -C "$repo" archive "$tag" scripts | tar -x -C "$work/previous"
	verify "$work/previous/scripts" >"$work/previous.out"
	if grep -E '^(MISSING|MISMATCH|STALE)' "$work/previous.out"; then
		fail "the check of $tag, which installs this release as an update, reports it as wrong"
	fi
	printf 'checked with the library of %s\n' "$tag"
else
	printf 'no previous release tag reachable; not checked with an earlier library\n'
fi

# A downgrade to a release from before lyona-upgrade-all's completions: none are
# installed, and none are missing.
if [ -x "$repo/lyona-upgrade-all/build/lyona-upgrade-all" ]; then
	mkdir "$work/older" "$work/completions"
	ln -s "$repo"/* "$work/older/"
	rm "$work/older/Makefile"
	sed 's/UPGRADE_ALL_BASH_COMPLETION/OTHER_NAME/g' "$repo/Makefile" >"$work/older/Makefile"
	mv "$data/bash-completion" "$data/zsh" "$data/fish" "$work/completions/"
	verify "$repo/scripts" "$work/older" >"$work/older.out"
	if grep -E '^(MISSING|MISMATCH|STALE)' "$work/older.out"; then
		fail 'an install of a release without completions was reported as wrong'
	fi
	verify >"$work/no-completions"
	assert_contains "$work/no-completions" 'lyona-upgrade-all bash completion'
	mv "$work/completions"/* "$data/"
fi

# Every installed file changed at once: each must be named, or be in a
# directory that is compared whole.
find "$prefix" "$dest" -type f ! -path "$dest/etc/lyona-release" >"$work/files"
[ "$(wc -l <"$work/files")" -gt 200 ] || fail 'the staged install has too few files'
while IFS= read -r file; do
	chmod u+w "$file"
	printf 'changed\n' >>"$file"
done <"$work/files"
verify >"$work/changed"
missed=$(awk '
	NR == FNR {
		if ($0 ~ /^MISMATCH.*\(\/.*\)$/) { sub(/^.*\(/, ""); sub(/\)$/, ""); named[$0] = 1 }
		else if ($0 ~ /^  Files .* differ$/) { sub(/ differ$/, ""); sub(/^.* and /, ""); named[$0] = 1 }
		next
	}
	!($0 in named)
' "$work/changed" "$work/files")
[ -z "$missed" ] || fail "install-system installs files that the check after an update does not compare:
$missed"

# A copy that fails in the middle of a loop fails the install, before the record
# that says it is complete. An install that fails for one command only.
rm -rf "$prefix" "$dest"
stub_dir=$work/stub
mkdir -p "$stub_dir"
real_install=$(command -v install)
cat >"$stub_dir/install" <<EOF
#!/bin/sh
case "\$*" in *"\$LYONA_TEST_FAIL"*) echo 'install: no space left' >&2; exit 1 ;; esac
exec "$real_install" "\$@"
EOF
chmod +x "$stub_dir/install"
for failing in scripts/dwm-status scripts/dwm-xdg.sh libexec/lyona/lyona-update-root actions/com.lyona.update.policy; do
	rm -rf "$dest"
	if (PATH=$stub_dir:$PATH LYONA_TEST_FAIL=$failing && export PATH LYONA_TEST_FAIL && staged_install) >"$work/install.log" 2>&1; then
		fail "install-system succeeded although $failing could not be copied"
	fi
	assert_contains "$work/install.log" 'no space left'
	[ ! -e "$dest/etc/lyona-release" ] || fail "a failed install ($failing) was recorded as complete"
done

# Nor does an uninstall succeed that could not remove one of the system files,
# also when it removes those after it.
cat >"$stub_dir/rm" <<EOF
#!/bin/sh
case "\$*" in *"\$LYONA_TEST_FAIL"*) echo 'rm: not permitted' >&2; exit 1 ;; esac
exec "$(command -v rm)" "\$@"
EOF
chmod +x "$stub_dir/rm"
uninstall_staged() {
	(PATH=$stub_dir:$PATH LYONA_TEST_FAIL=$1 && export PATH LYONA_TEST_FAIL &&
		make -s -C "$repo" uninstall DESTDIR="$work/uninstall" PREFIX=/usr) >"$work/uninstall.log" 2>&1
}
mkdir "$work/uninstall"
uninstall_staged nothing-fails || {
	lyona_show_file "$work/uninstall.log"
	fail 'the staged uninstall failed'
}
if uninstall_staged sysusers.d/lyona-update.conf; then
	fail 'uninstall succeeded although a system file could not be removed'
fi
assert_contains "$work/uninstall.log" 'not permitted'

printf 'Installed files are all checked: PASS\n'
