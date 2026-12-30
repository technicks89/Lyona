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
staged_install >"$work/install.log" 2>&1 || {
	lyona_show_file "$work/install.log"
	fail 'the staged install failed'
}
mv "$dest$prefix" "$prefix"

verify() { # the check's messages
	USER_HOME=$work/home PREFIX=$prefix MANPREFIX=$prefix/share/man DATADIR=$data \
		XSESSIONSDIR=$prefix/xsessions XDG_DATA_HOME=$work/home/data XDG_STATE_HOME=$work/home/state \
		XDG_CONFIG_HOME=$work/home/config DWM_DEV_SYNC_SKIP_PRIVILEGED_TRUST=1 DWM_TEST_MODE=1 \
		LYONA_INSTALL_SYSTEM_ROOT=$dest LYONA_INSTALL_REPO_DIR=$repo lyona_lib=$repo/scripts \
		bash --posix -c '. "$LYONA_INSTALL_REPO_DIR/scripts/lyona-install-verify.sh"
			prepare_expected_files; verify_install' 2>&1 || :
}

mkdir -p "$work/home/config" "$work/home/data"
cp -aL "$repo/config/quickshell" "$work/home/config/quickshell"
verify >"$work/clean"
if grep -E '^(MISSING|MISMATCH|STALE)' "$work/clean"; then
	fail 'a complete install was reported as wrong'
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

printf 'Installed files are all checked: PASS\n'
