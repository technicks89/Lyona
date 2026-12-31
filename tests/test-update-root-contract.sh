#!/bin/sh
set -eu

# #337: an update is installed by the root helper already on the system, which
# reads the new release's tree through its Makefile. What it reads is a contract
# (SPEC.md section 6, "The release-tree contract"): the previous release's
# helper, taken from the newest tag reachable from HEAD (or, when HEAD is a
# release itself, from the one before it: the release that updates to HEAD),
# must still find every variable and target it names in the current tree.
# Without a reachable tag (a clone without tags) the current helper stands in,
# so its reads are checked against the tree all the same.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

make_workspace
helper_src=$work/previous-helper
head=$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)
tag=$(git -C "$repo" describe --tags --abbrev=0 HEAD 2>/dev/null || true)
if [ -n "$tag" ] && [ "$(git -C "$repo" rev-parse "$tag^{commit}" 2>/dev/null)" = "$head" ]; then
	tag=$(git -C "$repo" describe --tags --abbrev=0 "$head^" 2>/dev/null || true)
fi
if [ -n "$tag" ] && git -C "$repo" show "$tag:scripts/lyona-update-root" >"$helper_src" 2>/dev/null; then
	printf 'previous release: %s\n' "$tag"
else
	cp "$repo/scripts/lyona-update-root" "$helper_src"
	printf 'no previous release tag reachable; checking the current helper against the tree\n'
fi

make_values() { # EXPR: the words the tree's Makefile expands EXPR to, as the helper reads them
	make -s -C "$repo" --no-print-directory \
		--eval="lyona-root-print: ; @printf '%s\\n' $1" lyona-root-print
}

# Every Makefile expression the helper reads expands to something.
grep -o "tree_make_values \"\$[a-z_]*\" '[^']*'" "$helper_src" | sed "s/^[^']*'//; s/'\$//" |
	sort -u >"$work/exprs"
[ -s "$work/exprs" ] || fail 'the helper reads no Makefile values (the extraction found none)'
while IFS= read -r expr; do
	values=$(make_values "$expr" 2>"$work/make.err") ||
		fail "the tree's Makefile cannot expand $expr: $(cat "$work/make.err")"
	# The retired commands may be none: the helper reads that as nothing to back up.
	# shellcheck disable=SC2016 # the expression as the helper writes it
	[ "$expr" = '$(RETIRED_COMMAND_NAMES)' ] && continue
	[ -n "$(printf '%s' "$values" | tr -d '[:space:]')" ] ||
		fail "the tree's Makefile expands $expr to nothing, which the installed helper relies on"
done <"$work/exprs"

# Every path the tree names for a backup is one that helper takes: it leaves any
# other out, and a rollback would not cover it. A helper from before
# SYSTEM_FILES reads neither; this tree's own stands in.
forms=$helper_src
grep -q '^managed_system_file() {' "$forms" || forms=$repo/scripts/lyona-update-root
sed -n '/^managed_system_file() {$/,/^}$/p;/^shipped_system_file() {$/,/^}$/p' "$forms" >"$work/forms.sh"
takes() { # FUNCTION PATH
	# shellcheck disable=SC2016 # expanded by the inner bash
	bash -c '. "$1"; install_datadir=/usr/share install_manprefix=/usr/local/share/man; "$2" "$3"' bash "$work/forms.sh" "$1" "$2"
}
# shellcheck disable=SC2016 # expanded by make
make_values '$(SYSTEM_FILES)' >"$work/system-files"
[ "$(wc -l <"$work/system-files")" -ge 10 ] || fail 'the Makefile names too few SYSTEM_FILES'
while IFS= read -r path; do
	takes managed_system_file "${path#/}" || fail "the installed root helper would not back up $path (SYSTEM_FILES)"
done <"$work/system-files"
awk '!/^#/ && NF == 2 { print $2 }' "$repo/config/shipped-files" | sort -u >"$work/shipped"
[ -s "$work/shipped" ] || fail 'config/shipped-files names no file'
while IFS= read -r path; do
	takes shipped_system_file "$path" || fail "the installed root helper would not back up $path (config/shipped-files)"
done <"$work/shipped"
for path in etc/passwd etc/systemd/system/sshd.service usr/bin/lyona-x etc/systemd/system/a.d/b.d/lyona-x \
	etc/systemd/system/../lyona-x usr/share/applications/firefox.desktop etc/lightdm/lightdm.conf; do
	! takes managed_system_file "$path" || fail "the root helper takes $path from a release"
done
for path in etc/passwd boot/vmlinuz-linux usr/share/pixmaps/other.png etc/lightdm/../passwd.conf; do
	! takes shipped_system_file "$path" || fail "the root helper takes $path as a file lyona shipped"
done

# The targets the helper asks make for exist in the tree.
for target in all-root dwm clean install-system; do
	make -n -C "$repo" "$target" >/dev/null 2>"$work/make.err" ||
		fail "the tree has no $target target: $(head -3 "$work/make.err")"
done
# all-root never includes config.h: its prerequisites, as make's database
# records them for this tree, hold every object but dwm.o, the three helper
# programs, and neither dwm nor dwm.o; and only dwm.c includes config.h.
prereqs=$(make -pqn -C "$repo" all-root 2>/dev/null | sed -n 's/^all-root: //p')
[ -n "$prereqs" ] || fail 'make lists no prerequisites for all-root'
case " $prereqs " in
*" dwm.o "* | *" dwm "*) fail "all-root would build dwm or dwm.o as root: $prereqs" ;;
esac
# shellcheck disable=SC2016 # make variables, expanded by make
for want in $(make_values '$(filter-out dwm.o,$(OBJ)) $(THUMB) $(TOML_TOOL) $(XWATCH)'); do
	case " $prereqs " in
	*" $want "*) ;;
	*) fail "all-root does not build $want, which the root helper needs built: $prereqs" ;;
	esac
done
[ "$(grep -l '#include "config.h"' "$repo"/*.c)" = "$repo/dwm.c" ] ||
	fail 'a source other than dwm.c includes config.h, so all-root would compile it as root'

# The record fields the helper reads are the ones stamp-system writes.
for key in LYONA_PREFIX LYONA_MANPREFIX LYONA_DATADIR LYONA_XSESSIONSDIR; do
	grep -Fq "$key" "$helper_src" || continue
	grep -Fq "'$key=%s" "$repo/Makefile" || fail "stamp-system no longer writes $key, which the helper reads"
done

# What the user's half reads (#627): the installed lyona-update and its library
# build, install and check the new tree the same way. Taken from the same tag.
for part in lyona-update lyona-install-verify.sh; do
	if [ -z "$tag" ] || ! git -C "$repo" show "$tag:scripts/$part" >"$work/previous-$part" 2>/dev/null; then
		cp "$repo/scripts/$part" "$work/previous-$part"
	fi
done
library=$work/previous-lyona-install-verify.sh
# shellcheck disable=SC2016 # make expressions, as the library writes them
grep -o "@printf \"%s.n\" \$([A-Z_]*)" "$library" | sed 's/^.* //' | sort -u >"$work/exprs"
[ "$(wc -l <"$work/exprs")" -ge 6 ] || fail 'the library reads too few Makefile lists (the extraction missed them)'
while IFS= read -r expr; do
	[ -n "$(make_values "$expr" 2>/dev/null | tr -d '[:space:]')" ] ||
		fail "the tree's Makefile expands $expr to nothing, which the installed lyona-update checks"
	# shellcheck disable=SC2016 # the variable's name, in the document
	name=$(printf '%s' "$expr" | tr -d '$()')
	sed -n '/^\*\*The release-tree contract/,/^Default user locations/p' "$repo/SPEC.md" | grep -Fq "\`$name\`" ||
		fail "SPEC.md's release-tree contract does not name $name"
done <"$work/exprs"
for target in all clean install-user; do
	make -n -C "$repo" "$target" USER_HOME="$work" OWNER="$(id -un)" >/dev/null 2>"$work/make.err" ||
		fail "the tree has no $target target: $(head -3 "$work/make.err")"
done
# The files both read by name.
for file in config.mk config.def.h dwm.1 dwm.desktop config/themes.toml config/quickshell/shell.qml \
	assets/cursors/Capitaine-Cursors assets/cursors/COPYING scripts/dwm-packages.sh \
	scripts/configure-build.sh lyona-upgrade-all/lyona-upgrade-all.1; do
	[ -e "$repo/$file" ] || fail "the tree lacks $file, which the installed lyona-update reads"
done
# The package groups it asks the release's map for, as it names them itself.
sed -n 's/.*(missing_packages "[^"]*" \([a-z0-9 -]*\)).*/\1/p' "$work/previous-lyona-update" |
	tr ' ' '\n' | sort -u >"$work/groups"
for group in build x11 runtime-required desktop build-upgrade-all terminal-primary; do
	grep -Fxq "$group" "$work/groups" || fail "the package groups lyona-update reads were not all found: no $group"
done
while IFS= read -r group; do
	# shellcheck disable=SC2016 # expanded by the inner bash
	bash -c '. "$1" && [ -n "$(dwm_packages arch "$2")" ]' bash "$repo/scripts/dwm-packages.sh" "$group" ||
		fail "scripts/dwm-packages.sh has no $group group, which the installed lyona-update reads"
done <"$work/groups"
for binary in dwm lyona-toml dwm-xwatch; do
	grep -Eq "repo_dir/$binary\"" "$library" || continue
	make -pqn -C "$repo" all 2>/dev/null | grep -Eq "^all:(.* )?$binary( |\$)" ||
		fail "make all does not build $binary, which the installed lyona-update checks"
done

printf 'Update root helper contract: PASS\n'
