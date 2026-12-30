#!/bin/sh
set -eu

# #627: an update brings the login screen, boot splash and Raspberry Pi boot
# files to its own version, and keeps each one that was changed
# (scripts/lyona-refresh-shipped, config/shipped-files).

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

# Every current version is on the list: without its line, the next update
# would take this release's file for one the user changed.
"$repo/scripts/lyona-refresh-shipped" --print "$repo" >"$work/current"
[ "$(wc -l <"$work/current")" -ge 12 ] || fail "too few files: $(cat "$work/current")"
while IFS= read -r line; do
	grep -Fxq -- "$line" "$repo/config/shipped-files" ||
		fail "config/shipped-files lacks this version (keep the old line, add this one): $line"
done <"$work/current"
if grep -Ev '^(#|[0-9a-f]{64}  [a-z])' "$repo/config/shipped-files"; then
	fail 'config/shipped-files has a malformed line'
fi

# The root helper backs up exactly these paths.
grep -v '^#' "$repo/config/shipped-files" | sed 's/^[0-9a-f]*  //' | sort -u >"$work/listed"
sed -n '/^shipped_files_rel=(/,/^)/p' "$repo/scripts/lyona-update-root" | sed '1d;$d;s/^[[:space:]]*//' |
	sort >"$work/backed-up"
cmp "$work/listed" "$work/backed-up" ||
	fail "the root helper's shipped_files_rel is not the paths of config/shipped-files"

# A release tree whose list also holds an older version of three files.
tree=$work/tree
mkdir -p "$tree/archiso/airootfs/etc" "$tree/assets"
cp -a "$repo/lightdm" "$repo/config" "$repo/scripts" "$repo/rpi" "$tree/"
cp -a "$repo/assets/logo" "$tree/assets/"
cp -a "$repo/archiso/airootfs/etc/plymouth" "$tree/archiso/airootfs/etc/"
printf 'an older release\n' >"$work/older"
older=$(sha256sum <"$work/older" | cut -d' ' -f1)
splash=usr/share/plymouth/themes/lyona/lyona.script
for path in etc/lightdm/slick-greeter.conf boot/lyona.txt $splash etc/plymouth/plymouthd.conf; do
	printf '%s  %s\n' "$older" "$path" >>"$tree/config/shipped-files"
done

root=$work/root
mkdir -p "$root/etc/lightdm" "$root/etc/plymouth" "$root/boot" "$root/${splash%/*}"
cp "$work/older" "$root/etc/lightdm/slick-greeter.conf"
cp "$work/older" "$root/boot/lyona.txt"
cp "$work/older" "$root/$splash"
printf 'dtparam=mine\n' >"$root/boot/custom.txt"
printf '[Seat:*]\nautologin-user=me\n' >"$root/etc/lightdm/lightdm.conf"
cp "$work/older" "$work/link-target"
ln -s "$work/link-target" "$root/etc/plymouth/plymouthd.conf"
"$tree/scripts/lyona-refresh-shipped" "$tree" "$root" >"$work/out"

cmp "$tree/lightdm/slick-greeter.conf" "$root/etc/lightdm/slick-greeter.conf" || fail 'the greeter was not refreshed'
cmp "$tree/rpi/lyona.txt" "$root/boot/lyona.txt" || fail 'the Raspberry Pi boot file was not refreshed'
[ "$(sha256sum <"$root/$splash" | cut -d' ' -f1)  $splash" = "$(grep -F "$splash" "$work/current")" ] ||
	fail 'the boot splash was not refreshed'
assert_contains "$work/out" 'once the initramfs is next built'
# Changed, linked, removed or the user's own: as it was.
assert_contains "$root/etc/lightdm/lightdm.conf" 'autologin-user=me'
assert_contains "$work/out" "Keeping $root/etc/lightdm/lightdm.conf"
[ -L "$root/etc/plymouth/plymouthd.conf" ] || fail 'a linked file was replaced'
cmp "$work/older" "$work/link-target" || fail 'a file was written through a link'
assert_equals 'dtparam=mine' "$(cat "$root/boot/custom.txt")" 'custom.txt'
[ ! -e "$root/usr/share/pixmaps" ] || fail 'a file that was not installed was added'
[ -z "$(find "$root" -name '*.lyona-new')" ] || fail 'a partial file was left behind'

# A second run finds nothing to do.
"$tree/scripts/lyona-refresh-shipped" "$tree" "$root" >"$work/out"
assert_not_contains "$work/out" 'Refreshed'

# A failed write leaves the old file whole, and says so.
if [ "$(id -u)" != 0 ]; then
	cp "$work/older" "$root/boot/lyona.txt"
	chmod a-w "$root/boot"
	status=0
	"$tree/scripts/lyona-refresh-shipped" "$tree" "$root" >"$work/out" 2>"$work/err" || status=$?
	chmod u+w "$root/boot"
	assert_equals 1 "$status" 'the exit status of a failed refresh'
	cmp "$work/older" "$root/boot/lyona.txt" || fail 'a failed refresh damaged the old file'
	assert_contains "$work/err" "could not refresh $root/boot/lyona.txt"
fi

printf 'Login screen and boot file refresh: PASS\n'
