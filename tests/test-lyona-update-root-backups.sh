#!/usr/bin/env bash
set -euo pipefail

# Sync Sprint 12 S12-01 to S12-03: lyona-update-root keeps its own, root-only system
# backups, and a rollback restores only those. Runs the real helper as root, so
# it refuses to run anywhere but a disposable container (the same rule as
# tests/test-settings-display-security.sh).
#
# Part 1 needs only the helper and tar: restore-system refuses a path, a bad id,
# a backup store or backup that is not private to root, a non-root-owned archive
# and members outside the managed locations, and restores a good backup exactly.
# Part 2 builds a real release. install-system release refuses it without a
# signature it verifies itself (GHSA-x538-46gg-v37h). install-unverified release
# (the checksum-only path, on its own polkit prompt) installs it: the helper reads
# the tarball and config.h only with the invoking user's permissions into its own
# copy and refuses a wrong digest (S12-02), backs up the live files as root before
# installing, prunes old backups, and a rollback brings the live file back. Part 2
# needs the build dependencies; without them it is skipped and says so.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

[[ ${DWM_SECURITY_CONTAINER:-0} == 1 ]] || {
	printf 'SKIP: privileged update-helper backup test is container-only\n'
	exit 77
}
[[ -e /.dockerenv || -e /run/.containerenv ]] || {
	printf 'Refusing to modify installed paths outside a disposable container\n' >&2
	exit 1
}
[[ $EUID == 0 ]] || {
	printf 'The container backup test must run as root\n' >&2
	exit 1
}

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

prefix=/usr/local
helper=$prefix/libexec/lyona/lyona-update-root
store=/var/lib/lyona/backups
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

user=lyonabackuptest
id -u "$user" >/dev/null 2>&1 || useradd -m "$user"
uid=$(id -u "$user")
home=$(getent passwd "$user" | cut -d: -f6)

datadir=/usr/share
install_helper() { # as install-system does, for $prefix and $datadir
	sed -e "s|@PREFIX@|$prefix|g" -e "s|@MANPREFIX@|$prefix/share/man|g" \
		-e "s|@DATADIR@|$datadir|g" -e "s|@XSESSIONSDIR@|/usr/share/xsessions|g" \
		"$repo/scripts/lyona-update-root" |
		install -D -o root -g root -m 0755 /dev/stdin "$helper"
}

run_helper() {
	env -i PATH=/usr/bin:/bin PKEXEC_UID="$uid" "$helper" "$@"
}

refuses() { # MESSAGE-FRAGMENT ARGS...: the helper must fail, saying MESSAGE-FRAGMENT
	local want=$1
	shift
	if run_helper "$@" >"$work/out" 2>"$work/err"; then
		fail "helper accepted: $*"
	fi
	grep -Fq -- "$want" "$work/err" || {
		cat "$work/err" >&2
		fail "helper refused '$*' for the wrong reason (wanted: $want)"
	}
}

install_helper
rm -rf "$store"

# --- Part 1: restore-system ------------------------------------------------

bin_file=$prefix/bin/dwm-display-setup
install -D -o root -g root -m 0755 /dev/null "$bin_file"
printf 'v1\n' >"$bin_file"

good_id=20260927T101500Z-4242
# The manifest a backup records, as the helper writes it: every member of its
# archive is one of these paths or under one (#324).
seal_backup() { # ID
	tar -tf "$store/$1/system-files.tar" | sed 's|/$||' |
		install -o root -g root -m 0600 /dev/stdin "$store/$1/manifest"
}
make_root_backup() { # ID: a backup as the helper would make it, of $bin_file
	install -d -o root -g root -m 0700 "$store" "$store/$1"
	tar -C / --numeric-owner -cpf "$store/$1/system-files.tar" "${bin_file#/}"
	seal_backup "$1"
}

# A path, or anything that is not an id, is refused before anything is read.
user_backups=$home/.local/state/lyona/live-update-backups/$good_id
install -d -o "$uid" -g "$uid" -m 0700 "$user_backups"
refuses 'malformed backup id' restore-system "$user_backups"
refuses 'malformed backup id' restore-system ../../etc
refuses 'malformed backup id' restore-system "$good_id/.."
refuses 'malformed backup id' restore-system ''
refuses 'requires a backup id' restore-system

# No store yet, then a store without that backup.
refuses 'nothing to restore' restore-system "$good_id"
install -d -o root -g root -m 0700 "$store"
refuses 'no system backup was kept' restore-system "$good_id"

make_root_backup "$good_id"
printf 'v2\n' >"$bin_file"

# The store must be private to root.
chmod 0750 "$store"
refuses 'not a private root-owned directory' restore-system "$good_id"
chmod 0700 "$store"
chown "$uid" "$store"
refuses 'not a private root-owned directory' restore-system "$good_id"
chown root "$store"

# So must the backup: a user-owned one, or a symlink to one, is refused.
chown "$uid" "$store/$good_id"
refuses 'no system backup was kept' restore-system "$good_id"
chown root "$store/$good_id"
planted_id=20260927T101600Z-4343
planted=$home/planted
install -d -o "$uid" -g "$uid" -m 0700 "$planted"
cp -p "$store/$good_id/system-files.tar" "$planted/system-files.tar"
ln -s "$planted" "$store/$planted_id"
refuses 'no system backup was kept' restore-system "$planted_id"
rm "$store/$planted_id"

# The archive must be root's.
chown "$uid" "$store/$good_id/system-files.tar"
refuses 'missing or not root-owned' restore-system "$good_id"
chown root "$store/$good_id/system-files.tar"

# Defence in depth: members outside the managed locations are refused, and
# nothing is written.
bad_id=20260927T101700Z-4444
install -d -o root -g root -m 0700 "$store/$bad_id"
install -D -m 0644 /dev/null "$work/stage/etc/cron.d/lyona-planted"
tar -C "$work/stage" --numeric-owner -cpf "$store/$bad_id/system-files.tar" etc/cron.d/lyona-planted
seal_backup "$bad_id"
refuses 'outside the managed install locations' restore-system "$bad_id"
[[ ! -e /etc/cron.d/lyona-planted ]] || fail 'a refused archive wrote a file'
install -D -m 0755 /dev/null "$work/stage2/${bin_file#/}"
chmod 4755 "$work/stage2/${bin_file#/}"
tar -C "$work/stage2" --numeric-owner -cpf "$store/$bad_id/system-files.tar" "${bin_file#/}"
seal_backup "$bad_id"
refuses 'setuid, setgid, or sticky' restore-system "$bad_id"
install -d "$work/stage3/${prefix#/}/bin"
ln -s /etc/shadow "$work/stage3/${prefix#/}/bin/dwm-planted-link"
tar -C "$work/stage3" --numeric-owner -cpf "$store/$bad_id/system-files.tar" "${prefix#/}/bin/dwm-planted-link"
printf '%s\n' "${prefix#/}/bin" >"$store/$bad_id/manifest"
refuses 'symlink outside the cursor themes' restore-system "$bad_id"
[[ ! -L $prefix/bin/dwm-planted-link ]] || fail 'a refused archive wrote a symlink'
# #627: a managed file the administrator had replaced with a link, which the
# manifest names itself, comes back as that link instead of blocking every
# rollback.
seal_backup "$bad_id"
run_helper restore-system "$bad_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a managed file that was a link blocked the rollback'
}
[[ $(readlink "$prefix/bin/dwm-planted-link") == /etc/shadow ]] || fail 'the link was not restored as a link'
rm -f "$prefix/bin/dwm-planted-link"
rm -rf "${store:?}/$bad_id"

# Cursor themes, in DATADIR and in PREFIX/share where updates before
# 2026.10.0-beta.6 put them (#280 VM: a rollback refused usr/share/icons),
# restore.
cursor_id=20260927T101800Z-4545
install -d -o root -g root -m 0700 "$store/$cursor_id"
for icons in "$datadir/icons" "$prefix/share/icons"; do
	install -D -m 0644 /dev/null "$work/stage4$icons/Capitaine-Cursors/index.theme"
	printf 'from %s\n' "$icons" >"$work/stage4$icons/Capitaine-Cursors/index.theme"
done
tar -C "$work/stage4" --numeric-owner -cpf "$store/$cursor_id/system-files.tar" \
	"${datadir#/}/icons/Capitaine-Cursors" "${prefix#/}/share/icons/Capitaine-Cursors"
seal_backup "$cursor_id"
run_helper restore-system "$cursor_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a backup of the cursor themes (DATADIR and PREFIX/share) did not restore'
}
for icons in "$datadir/icons" "$prefix/share/icons"; do
	grep -Fxq "from $icons" "$icons/Capitaine-Cursors/index.theme" ||
		fail "the cursor theme in $icons was not restored"
done
rm -rf "${store:?}/$cursor_id" "$datadir/icons/Capitaine-Cursors" "$prefix/share/icons/Capitaine-Cursors"
rm -f "$home/.local/state/lyona/update.log"

# #324: a member the backup's manifest does not list is refused, even under
# icons/, and a backup with no manifest restores nothing.
evil_id=20260927T101850Z-4550
install -d -o root -g root -m 0700 "$store/$evil_id"
install -D -m 0644 /dev/null "$work/stage6$datadir/icons/Capitaine-Cursors/index.theme"
install -D -m 0644 /dev/null "$work/stage6$datadir/icons/Adwaita-planted/index.theme"
tar -C "$work/stage6" --numeric-owner -cpf "$store/$evil_id/system-files.tar" \
	"${datadir#/}/icons/Capitaine-Cursors" "${datadir#/}/icons/Adwaita-planted"
printf '%s\n' "${datadir#/}/icons/Capitaine-Cursors" |
	install -o root -g root -m 0600 /dev/stdin "$store/$evil_id/manifest"
refuses 'its manifest does not list' restore-system "$evil_id"
[[ ! -e $datadir/icons/Adwaita-planted ]] || fail 'a member outside the manifest was restored'
rm -f "$store/$evil_id/manifest"
refuses 'has no root-owned manifest' restore-system "$evil_id"
rm -rf "${store:?}/$evil_id" "$datadir/icons/Capitaine-Cursors"

# The layout comes from /etc/lyona-release (#280 VM): only a root-owned record
# that nobody else can write, and only absolute plain paths, are used.
stamp=/etc/lyona-release
[[ ! -e $stamp ]] || mv "$stamp" "$work/stamp.saved"
write_stamp() { # LINE...
	printf '%s\n' 'LYONA_VERSION=test' "LYONA_PREFIX=$prefix" "$@" |
		install -o root -g root -m 0644 /dev/stdin "$stamp"
}
write_stamp "LYONA_DATADIR=$datadir"
chmod 0664 "$stamp"
refuses 'not a root-owned, root-only-writable record' restore-system "$good_id"
chmod 0644 "$stamp"
chown "$uid" "$stamp"
refuses 'not a root-owned, root-only-writable record' restore-system "$good_id"
write_stamp 'LYONA_DATADIR=relative/share'
refuses 'unusable LYONA_DATADIR' restore-system "$good_id"
write_stamp 'LYONA_DATADIR=/usr/share/../../etc'
refuses 'unusable LYONA_DATADIR' restore-system "$good_id"
write_stamp 'LYONA_MANPREFIX=/usr/share/man with space'
refuses 'unusable LYONA_MANPREFIX' restore-system "$good_id"
# A record for another PREFIX is not this install's: the standard layout stays,
# so this helper still refuses a DATADIR it was not installed for.
printf '%s\n' 'LYONA_VERSION=test' 'LYONA_PREFIX=/opt/elsewhere' 'LYONA_DATADIR=/srv/other' |
	install -o root -g root -m 0644 /dev/stdin "$stamp"
other_id=20260927T101900Z-4646
install -d -o root -g root -m 0700 "$store/$other_id"
install -D -m 0644 /dev/null "$work/stage5/srv/other/icons/Capitaine-Cursors/index.theme"
tar -C "$work/stage5" --numeric-owner -cpf "$store/$other_id/system-files.tar" srv/other/icons/Capitaine-Cursors
seal_backup "$other_id"
refuses 'outside the managed install locations' restore-system "$other_id"
# ... and the record for this PREFIX moves it.
write_stamp 'LYONA_DATADIR=/srv/other'
run_helper restore-system "$other_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a backup of the cursor themes in the recorded DATADIR did not restore'
}
rm -rf "${store:?}/$other_id" /srv/other "$stamp"
[[ ! -e $work/stamp.saved ]] || mv "$work/stamp.saved" "$stamp"
rm -f "$home/.local/state/lyona/update.log"

# A good backup restores the live file exactly as it was recorded.
chown -R "$uid:$uid" "$home/.local"
run_helper restore-system "$good_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a good root-held backup did not restore'
}
[[ $(cat "$bin_file") == v1 ]] || fail 'restore did not bring back the backed-up contents'
[[ $(stat -c '%u %a' "$bin_file") == '0 755' ]] || fail "restored owner/mode: $(stat -c '%u %a' "$bin_file")"

# #456: what the backup recorded as added by the release it was taken for goes
# with the rollback, and is named; a list that is not root's, or names a path
# outside the managed locations or one the backup holds, stops the restore
# before anything is written.
added_id=20260927T102000Z-4747
make_root_backup "$added_id"
added_cmd=$prefix/bin/dwm-added-by-the-release
added_helper=$prefix/libexec/lyona/lyona-added-by-the-release
install -D -o root -g root -m 0755 /dev/null "$added_cmd"
install -D -o root -g root -m 0755 /dev/null "$added_helper"
printf '%s\n' "${added_cmd#/}" "${added_helper#/}" "${prefix#/}/bin/dwm-never-installed" |
	install -o root -g root -m 0600 /dev/stdin "$store/$added_id/added"
printf 'v2\n' >"$bin_file"
run_helper restore-system "$added_id" >"$work/out" 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a restore with an added-paths list failed'
}
[[ $(cat "$bin_file") == v1 ]] || fail 'the restore with an added-paths list did not restore the backup'
[[ ! -e $added_cmd && ! -e $added_helper ]] || fail 'a path the release added survived the rollback'
grep -Fq "removed $added_cmd, which the release rolled back had added" "$work/out" ||
	fail "the rollback did not name the removed command: $(cat "$work/out")"
printf 'v2\n' >"$bin_file"
# Failing once the backup's files are back is part-way (3), not a refusal, also
# when its own copy cannot be cleared away.
install -D -o root -g root -m 0755 /dev/null "$added_cmd"
mv /usr/bin/rm /usr/bin/rm.real
cat >/usr/bin/rm <<EOF
#!/bin/sh
case "\$*" in *"$added_cmd" | *.undo.*) exit 1 ;; esac
exec /usr/bin/rm.real "\$@"
EOF
chmod 0755 /usr/bin/rm
part_way=0
run_helper restore-system "$added_id" >"$work/out" 2>"$work/err" || part_way=$?
/usr/bin/mv -f /usr/bin/rm.real /usr/bin/rm
rm -rf -- "$store"/.undo.*
((part_way == 3)) || fail "a restore that failed after the backup's files were back gave $part_way, not 3"
printf 'v2\n' >"$bin_file"
install -D -o root -g root -m 0644 /dev/null "$added_cmd"
printf '%s\n' etc/shadow | install -o root -g root -m 0600 /dev/stdin "$store/$added_id/added"
refuses 'outside the managed install locations' restore-system "$added_id"
printf '%s\n' "${prefix#/}/bin/sub/dir" | install -o root -g root -m 0600 /dev/stdin "$store/$added_id/added"
refuses 'nested path under a flat directory' restore-system "$added_id"
printf '%s\n' "${bin_file#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$added_id/added"
refuses 'names a path the backup holds' restore-system "$added_id"
printf '%s\n' "${added_cmd#/}" | install -o "$uid" -g "$uid" -m 0600 /dev/stdin "$store/$added_id/added"
refuses 'not a root-owned file' restore-system "$added_id"
[[ $(cat "$bin_file") == v2 && -e $added_cmd ]] || fail 'a refused added-paths list still changed the system'
rm -rf "${store:?}/$added_id" "$added_cmd"
printf 'v1\n' >"$bin_file"

# #594: lyona-upgrade-all's completions, each by its exact path in the shell's
# own folder: restored by a rollback, removed when the release rolled back
# added them; any other file in those folders is refused.
comp_bash=$datadir/bash-completion/completions/lyona-upgrade-all
comp_fish=$datadir/fish/vendor_completions.d/lyona-upgrade-all.fish
comp_id=20260927T102050Z-4790
install -d -o root -g root -m 0700 "$store/$comp_id"
install -D -m 0644 /dev/null "$work/stage-comp$comp_bash"
printf 'from the backup\n' >"$work/stage-comp$comp_bash"
tar -C "$work/stage-comp" --numeric-owner -cpf "$store/$comp_id/system-files.tar" "${comp_bash#/}"
seal_backup "$comp_id"
printf '%s\n' "${comp_fish#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$comp_id/added"
install -D -o root -g root -m 0644 /dev/null "$comp_bash"
printf 'from the newer release\n' >"$comp_bash"
install -D -o root -g root -m 0644 /dev/null "$comp_fish"
run_helper restore-system "$comp_id" >"$work/out" 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a backup of the lyona-upgrade-all completions did not restore'
}
[[ $(cat "$comp_bash") == 'from the backup' ]] || fail 'the bash completion was not restored'
[[ ! -e $comp_fish ]] || fail 'a completion the release added survived the rollback'
other_comp=$datadir/bash-completion/completions/another-tool
printf '%s\n' "${other_comp#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$comp_id/added"
refuses 'outside the managed install locations' restore-system "$comp_id"
other_id=20260927T102055Z-4791
install -d -o root -g root -m 0700 "$store/$other_id"
install -D -m 0644 /dev/null "$work/stage-comp2$other_comp"
tar -C "$work/stage-comp2" --numeric-owner -cpf "$store/$other_id/system-files.tar" "${other_comp#/}"
seal_backup "$other_id"
refuses 'path outside the managed install locations' restore-system "$other_id"
[[ ! -e $other_comp ]] || fail 'a refused backup still wrote another completion'
rm -rf "${store:?}/$comp_id" "${store:?}/$other_id" "$comp_bash"
# A completion the administrator linked there is backed up as a link and put
# back as one, rather than blocking the rollback.
comp_zsh=$datadir/zsh/site-functions/_lyona-upgrade-all
link_id=20260927T102056Z-4792
install -d -o root -g root -m 0700 "$store/$link_id"
mkdir -p "$work/stage-comp3${comp_zsh%/*}"
ln -s /etc/hostname "$work/stage-comp3$comp_zsh"
tar -C "$work/stage-comp3" --numeric-owner -cpf "$store/$link_id/system-files.tar" "${comp_zsh#/}"
seal_backup "$link_id"
install -D -o root -g root -m 0644 /dev/null "$comp_zsh"
run_helper restore-system "$link_id" >"$work/out" 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a backup with a linked completion did not restore'
}
[[ -L $comp_zsh && $(readlink "$comp_zsh") == /etc/hostname ]] || fail 'the linked completion was not put back as a link'
rm -rf "${store:?}/$link_id" "$comp_zsh"
# A backup from a helper before #594 lists the completions neither as kept nor
# as added: no release before it installed them, so a rollback removes them,
# and leaves everything else of the folders alone.
legacy_id=20260927T102057Z-4793
make_root_backup "$legacy_id"
: | install -o root -g root -m 0600 /dev/stdin "$store/$legacy_id/added"
for completion in "$comp_bash" "$comp_zsh" "$comp_fish"; do
	install -D -o root -g root -m 0644 /dev/null "$completion"
done
install -D -o root -g root -m 0644 /dev/null "$other_comp"
run_helper restore-system "$legacy_id" >"$work/out" 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a rollback to a backup from an older helper failed'
}
for completion in "$comp_bash" "$comp_zsh" "$comp_fish"; do
	[[ ! -e $completion ]] || fail "a rollback to a backup from an older helper left $completion"
	grep -Fxq "removed $completion, which the release rolled back had added" "$work/out" ||
		fail "the rollback did not say it removed $completion"
done
[[ -e $other_comp ]] || fail "a rollback removed another tool's completion"
rm -rf "${store:?}/$legacy_id" "$other_comp"
printf 'v1\n' >"$bin_file"

# #541: PackageKit's service drop-in, outside PREFIX, is restored by a rollback,
# and goes, with its folder once empty, when the release rolled back added it.
dropin_dir=/etc/systemd/system/packagekit.service.d
dropin=$dropin_dir/lyona-architectures.conf
dropin_id=20260927T102100Z-4848
install -d -o root -g root -m 0700 "$store/$dropin_id"
install -D -m 0644 /dev/null "$work/stage7$dropin"
printf 'from the backup\n' >"$work/stage7$dropin"
tar -C "$work/stage7" --numeric-owner -cpf "$store/$dropin_id/system-files.tar" "${dropin#/}"
seal_backup "$dropin_id"
install -D -o root -g root -m 0644 /dev/null "$dropin"
printf 'from the newer release\n' >"$dropin"
run_helper restore-system "$dropin_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a backup of the PackageKit drop-in did not restore'
}
grep -Fxq 'from the backup' "$dropin" || fail 'the PackageKit drop-in was not restored'
rm -rf "${store:?}/$dropin_id"
make_root_backup "$dropin_id"
printf '%s\n' "${dropin#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$dropin_id/added"
run_helper restore-system "$dropin_id" >"$work/out" 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a restore with the PackageKit drop-in as added failed'
}
[[ ! -e $dropin ]] || fail 'the PackageKit drop-in the release added survived the rollback'
[[ ! -e $dropin_dir ]] || fail 'the empty PackageKit drop-in folder survived the rollback'
# Only that file: a neighbour in /etc/systemd is still outside the managed paths.
printf '%s\n' etc/systemd/system/packagekit.service.d/other.conf |
	install -o root -g root -m 0600 /dev/stdin "$store/$dropin_id/added"
refuses 'outside the managed install locations' restore-system "$dropin_id"
rm -rf "${store:?}/$dropin_id"
printf 'v1\n' >"$bin_file"

# #623: Avahi's host name watch, the same: its drop-in and two units go when the
# release rolled back added them, also with a backup whose helper did not know
# them, and come back when the backup holds them.
avahi_files=(/etc/systemd/system/avahi-daemon.service.d/lyona-hostname.conf
	/etc/systemd/system/lyona-avahi-hostname.path /etc/systemd/system/lyona-avahi-hostname.service)
avahi_id=20260927T102200Z-4849
for listed in true false; do
	make_root_backup "$avahi_id"
	for file in "${avahi_files[@]}"; do
		printf 'from the newer release\n' | install -D -o root -g root -m 0644 /dev/stdin "$file"
	done
	[[ $listed == false ]] || printf '%s\n' "${avahi_files[@]#/}" |
		install -o root -g root -m 0600 /dev/stdin "$store/$avahi_id/added"
	run_helper restore-system "$avahi_id" >"$work/out" 2>"$work/err" || {
		cat "$work/err" >&2
		fail "a rollback of a release that added the Avahi units failed (listed: $listed)"
	}
	for file in "${avahi_files[@]}"; do
		[[ ! -e $file ]] || fail "$file survived the rollback (listed: $listed)"
		grep -Fxq "removed $file, which the release rolled back had added" "$work/out" ||
			fail "the rollback did not say it removed $file (listed: $listed)"
	done
	[[ ! -e ${avahi_files[0]%/*} ]] || fail 'the empty Avahi drop-in folder survived the rollback'
	rm -rf "${store:?}/$avahi_id"
done
install -d -o root -g root -m 0700 "$store/$avahi_id"
for file in "${avahi_files[@]}"; do
	printf 'from the backup\n' | install -D -m 0644 /dev/stdin "$work/stage8$file"
	printf 'from the newer release\n' | install -D -o root -g root -m 0644 /dev/stdin "$file"
done
tar -C "$work/stage8" --numeric-owner -cpf "$store/$avahi_id/system-files.tar" "${avahi_files[@]#/}"
seal_backup "$avahi_id"
run_helper restore-system "$avahi_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a restore of the Avahi units failed'
}
for file in "${avahi_files[@]}"; do
	grep -Fxq 'from the backup' "$file" || fail "$file was not restored"
done
rm -rf "${store:?}/$avahi_id" "${avahi_files[@]}"
# One an administrator replaced with a link comes back as that link.
install -d -o root -g root -m 0700 "$store/$avahi_id"
ln -sfn /dev/null "$work/stage8${avahi_files[1]}"
tar -C "$work/stage8" --numeric-owner -cpf "$store/$avahi_id/system-files.tar" "${avahi_files[@]#/}"
seal_backup "$avahi_id"
run_helper restore-system "$avahi_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a restore with a linked Avahi unit failed'
}
[[ $(readlink "${avahi_files[1]}") == /dev/null ]] || fail 'the linked Avahi unit was not restored as a link'
rm -rf "${store:?}/$avahi_id" "${avahi_files[@]}"
printf 'v1\n' >"$bin_file"

# S12-03: the helper's log, in the user's home, is written as the user, so a
# symlink planted there never makes root create or append to another file.
log=$home/.local/state/lyona/update.log
[[ -f $log && $(stat -c '%u %a' "$log") == "$uid 600" ]] ||
	fail "the helper log is not the user's own 0600 file: $(stat -c '%u %a' "$log" 2>&1)"
grep -Fq "$(printf 'restore-system\tunknown\t%s\tsucceeded' "$good_id")" "$log" ||
	fail 'the helper did not log the restore'
rm -f "$log"
ln -s /etc/lyona-planted-log "$log"
run_helper restore-system "$good_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'a restore with a planted log symlink failed'
}
[[ ! -e /etc/lyona-planted-log ]] || fail 'root wrote through a symlink planted at the log path'
rm -f "$log"
# #627: one install or restore at a time.
exec 7>/run/lyona-update.lock
flock -n 7
refuses 'another lyona update or rollback is running' restore-system "$good_id"
exec 7>&-
# Only root can hold it: one an earlier release left open to all is closed.
chmod 0644 /run/lyona-update.lock
run_helper restore-system "$good_id" >/dev/null 2>"$work/err" || fail "a restore after an earlier release's lock failed: $(cat "$work/err")"
[[ $(stat -c '%u %a' /run/lyona-update.lock) == '0 600' ]] ||
	fail "the update lock is open to other accounts: $(stat -c '%u %a' /run/lyona-update.lock)"

# The caller's log is gone (a closed terminal): the restore still removes all
# the release added, not only up to the first line it cannot write.
make_root_backup "$good_id"
gone_added=("$prefix/bin/dwm-gone-1" "$prefix/bin/dwm-gone-2" "$prefix/bin/dwm-gone-3")
for file in "${gone_added[@]}"; do install -m 0755 /dev/null "$file"; done
printf '%s\n' "${gone_added[@]#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$good_id/added"
{
	sleep 0.5
	gone_status=0
	run_helper restore-system "$good_id" || gone_status=$?
	printf '%s\n' "$gone_status" >"$work/gone-status"
} 2>&1 | true || :
[[ $(cat "$work/gone-status") == 0 ]] || fail "a restore whose reader was gone exited $(cat "$work/gone-status")"
for file in "${gone_added[@]}"; do
	[[ ! -e $file ]] || fail "a restore whose reader was gone stopped before $file"
done
rm -f "$store/$good_id/added"

# #627: a restore that fails part way puts back what was there: a file it had
# replaced, and one it had added. This container's tar, failing after it has
# extracted the backup.
undo_id=20260927T102300Z-4950
absent=$prefix/bin/dwm-restored-by-half
install -m 0755 /dev/null "$absent"
printf 'v1\n' >"$bin_file"
install -d -o root -g root -m 0700 "$store/$undo_id"
# And a theme folder, whose file the update dropped: it must not come back into
# the folder that is there now.
theme=/usr/share/grub/themes/CyberRe
install -D -m 0644 /dev/null "$theme/obsolete"
tar -C / --numeric-owner -cpf "$store/$undo_id/system-files.tar" "${bin_file#/}" "${absent#/}" "${theme#/}"
printf '%s\n' "${bin_file#/}" "${absent#/}" "${theme#/}" |
	install -o root -g root -m 0600 /dev/stdin "$store/$undo_id/manifest"
rm -f "$absent" "$theme/obsolete"
printf 'current\n' >"$theme/current"
printf 'v2\n' >"$bin_file"
mv /usr/bin/tar /usr/bin/tar.real
cat >/usr/bin/tar <<EOF
#!/bin/sh
/usr/bin/tar.real "\$@" || exit
case "\$*" in *-xpf*"${undo_id%-*}"*) exit 2 ;; esac
[ ! -e "$work/undo-fails" ] || case "\$*" in *-xpf*.undo.*) exit 2 ;; esac
EOF
chmod 0755 /usr/bin/tar
# When putting the files back fails too, their only copy is kept and named.
: >"$work/undo-fails"
undo_status=0
run_helper restore-system "$undo_id" >/dev/null 2>"$work/err" || undo_status=$?
((undo_status == 3)) || fail "a restore whose undo failed gave $undo_status, not 3"
rm -f "$work/undo-fails"
grep -Fq 'could not all be put back' "$work/err" || fail "a failed undo said: $(cat "$work/err")"
kept_copy=$(grep -o "$store/[.]undo[^ ]*current.tar" "$work/err") || fail 'a failed undo does not name the copy it kept'
/usr/bin/tar.real -tf "$kept_copy" >/dev/null || fail 'the copy a failed undo kept is not readable'
rm -rf "${kept_copy%/*}"
printf 'v2\n' >"$bin_file"
rm -f "$absent" "$theme/obsolete"
printf 'current\n' >"$theme/current"
# So is it when a file the restore had added cannot be taken away again.
mv /usr/bin/rm /usr/bin/rm.real
cat >/usr/bin/rm <<EOF
#!/bin/sh
case "\$*" in *"$absent") exit 1 ;; esac
exec /usr/bin/rm.real "\$@"
EOF
chmod 0755 /usr/bin/rm
undo_status=0
run_helper restore-system "$undo_id" >/dev/null 2>"$work/err" || undo_status=$?
/usr/bin/mv -f /usr/bin/rm.real /usr/bin/rm
((undo_status == 3)) || fail "a restore that left a file it had added gave $undo_status, not 3"
kept_copy=$(grep -o "$store/[.]undo[^ ]*current.tar" "$work/err") || fail 'a file that could not be taken away: no copy is named'
rm -rf "${kept_copy%/*}"
printf 'v2\n' >"$bin_file"
rm -f "$absent" "$theme/obsolete"
printf 'current\n' >"$theme/current"
# Nor is it put back when a folder set aside cannot return: the copy is kept.
whole=$prefix/lib/lyona
install -D -m 0644 /dev/null "$whole/undo-probe"
whole_id=20260927T102300Z-4951
install -d -o root -g root -m 0700 "$store/$whole_id"
/usr/bin/tar.real -C / --numeric-owner -cpf "$store/$whole_id/system-files.tar" "${whole#/}"
printf '%s\n' "${whole#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$whole_id/manifest"
mv /usr/bin/mv /usr/bin/mv.real
cat >/usr/bin/mv <<'EOF'
#!/bin/sh
case "$3" in *.lyona-restore-old) exit 1 ;; esac
exec /usr/bin/mv.real "$@"
EOF
chmod 0755 /usr/bin/mv
undo_status=0
run_helper restore-system "$whole_id" >/dev/null 2>"$work/err" || undo_status=$?
/usr/bin/mv.real -f /usr/bin/mv.real /usr/bin/mv
((undo_status == 3)) || fail "a folder that could not return gave $undo_status, not 3: $(cat "$work/err")"
kept_copy=$(grep -o "$store/[.]undo[^ ]*current.tar" "$work/err") || fail 'a folder that could not return: no copy is named'
[[ -e $whole/undo-probe ]] || fail 'the folder that could not return was not put back from the copy'
rm -rf "${kept_copy%/*}" "${store:?}/$whole_id" "$whole.lyona-restore-old" "$whole/undo-probe"
undo_status=0
run_helper restore-system "$undo_id" >/dev/null 2>"$work/err" || undo_status=$?
/usr/bin/mv -f /usr/bin/tar.real /usr/bin/tar
((undo_status == 1)) || fail "a restore that was undone gave $undo_status, not 1"
grep -Fq 'were put back as they were' "$work/err" || fail "a failed restore said: $(cat "$work/err")"
grep -Fxq v2 "$bin_file" || fail 'a failed restore left the file it had replaced'
[[ ! -e $absent ]] || fail 'a failed restore left the file it had added'
[[ -e $theme/current && ! -e $theme/obsolete ]] || fail 'a failed restore left a theme folder with files of both releases'
[[ -z $(find "$store" -name '.undo.*') ]] || fail 'the restore left its copy of the current files behind'
# The copy an earlier failed undo kept stays: it may hold the only good copy of
# a file that no restore puts back.
install -d -m 0700 "$store/.undo.AbCdEf"
run_helper restore-system "$undo_id" >/dev/null 2>"$work/err" || fail "a restore after a failed one failed: $(cat "$work/err")"
grep -Fxq v1 "$bin_file" || fail 'a restore after a failed one did not restore'
[[ -d $store/.undo.AbCdEf ]] || fail 'a restore that succeeded removed the copy an earlier one had kept'
rm -rf "$store/.undo.AbCdEf"
rm -rf "${store:?}/$undo_id" "$absent" "$theme"

# #627: the login screen and boot files go back while they are lyona's own; one
# changed since the update is the user's and is kept.
greeter=/etc/lightdm/slick-greeter.conf
shipped_id=20260927T102400Z-5051
list=$prefix/share/lyona/shipped-files
install -D -m 0644 /dev/null "$list"
printf 'before the update\n' | install -D -o root -g root -m 0644 /dev/stdin "$greeter"
install -d -o root -g root -m 0700 "$store/$shipped_id"
tar -C / --numeric-owner -cpf "$store/$shipped_id/system-files.tar" "${greeter#/}"
seal_backup "$shipped_id"
printf 'from the update\n' >"$greeter"
printf '%s  %s\n' "$(sha256sum <"$greeter" | cut -d' ' -f1)" "${greeter#/}" >"$list"
printf 'changed by the user\n' >"$greeter"
run_helper restore-system "$shipped_id" >"$work/out" 2>"$work/err" || fail "a rollback with a changed greeter failed: $(cat "$work/err")"
grep -Fxq 'changed by the user' "$greeter" || fail 'the rollback replaced a greeter file changed since the update'
grep -Fq "kept $greeter" "$work/out" || fail 'the rollback did not say it kept the changed greeter file'
printf 'from the update\n' >"$greeter"
run_helper restore-system "$shipped_id" >"$work/out" 2>"$work/err" || fail "a rollback with lyona's greeter failed: $(cat "$work/err")"
grep -Fxq 'before the update' "$greeter" || fail "the rollback did not restore lyona's own greeter file"
# One only the release being rolled back shipped, whose install failed before its
# list was installed: the backup is still restored.
later_greeter=/etc/lightdm/lyona-later.conf
rm -rf "${store:?}/$shipped_id"
printf 'before the update\n' | install -D -o root -g root -m 0644 /dev/stdin "$later_greeter"
install -d -o root -g root -m 0700 "$store/$shipped_id"
printf 'v1\n' >"$bin_file"
tar -C / --numeric-owner -cpf "$store/$shipped_id/system-files.tar" "${later_greeter#/}" "${bin_file#/}"
seal_backup "$shipped_id"
printf 'v2\n' >"$bin_file"
run_helper restore-system "$shipped_id" >"$work/out" 2>"$work/err" || fail "a file only the failed release shipped blocked the rollback: $(cat "$work/err")"
grep -Fxq v1 "$bin_file" || fail 'the rollback of a failed release did not restore'
rm -rf "${store:?}/$shipped_id" "$greeter" "$later_greeter" "$list"

# #627: autorandr's hooks are removed when the release added them, and nothing
# else in autorandr's folder is.
hook=/etc/xdg/autorandr/block.d/40-lyona-lid-sync
make_root_backup "$good_id"
install -D -m 0755 /dev/null "$hook"
printf '%s\n' "${hook#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$good_id/added"
run_helper restore-system "$good_id" >/dev/null 2>"$work/err" || fail "a rollback of an autorandr hook failed: $(cat "$work/err")"
[[ ! -e $hook ]] || fail 'the autorandr hook the release added survived the rollback'
printf '%s\n' etc/xdg/autorandr/block.d/mine | install -o root -g root -m 0600 /dev/stdin "$store/$good_id/added"
refuses 'outside the managed install locations' restore-system "$good_id"
rm -f "$store/$good_id/added"

# What a later release adds: a unit this helper does not name goes with the
# release that added it, by where it is and what it is called.
later_unit=/etc/systemd/system/lyona-later.service
install -D -m 0644 /dev/null "$later_unit"
printf '%s\n' "${later_unit#/}" | install -o root -g root -m 0600 /dev/stdin "$store/$good_id/added"
run_helper restore-system "$good_id" >/dev/null 2>"$work/err" || fail "a rollback of a later release's unit failed: $(cat "$work/err")"
[[ ! -e $later_unit ]] || fail "a later release's unit survived the rollback"
for outside in etc/systemd/system/sshd.service etc/lyona.conf etc/systemd/system/lyona-x/../../passwd; do
	printf '%s\n' "$outside" | install -o root -g root -m 0600 /dev/stdin "$store/$good_id/added"
	! run_helper restore-system "$good_id" >/dev/null 2>&1 || fail "a rollback accepted $outside as added by a release"
done
rm -f "$store/$good_id/added"

# #627: keep_backups=0 keeps every backup.
prune_dir=$work/prune
mkdir -p "$prune_dir"/20260101T00000{1,2,3,4,5,6,7}Z-1
prune_kept() { # KEEP
	bash -c 'system_backups_root=$2 system_backups_keep=$3
		die() { exit 1; }
		. <(sed -n "/^valid_backup_id() {\$/,/^}\$/p;/^prune_system_backups() {\$/,/^}\$/p" "$1")
		prune_system_backups 20260101T000001Z-1' bash "$helper" "$prune_dir" "$1"
	find "$prune_dir" -mindepth 1 -maxdepth 1 | wc -l
}
# A copy a failed restore kept goes with the backups of its time, not before.
touch -d '2026-01-01 12:00' "$prune_dir"/2026*
touch -d '2026-01-02 12:00' "$prune_dir/20260101T000007Z-1"
mkdir "$prune_dir/.undo.older" "$prune_dir/.undo.newer"
touch -d '2025-12-31 12:00' "$prune_dir/.undo.older"
[[ $(prune_kept 0) == 9 ]] || fail 'keep_backups=0 removed a system backup'
prune_kept 8 >/dev/null
[[ -d $prune_dir/.undo.older ]] || fail 'the copy of a failed restore was removed before there were backups to remove'
[[ $(prune_kept 2) == 3 && -d $prune_dir/20260101T000001Z-1 ]] || fail 'keep_backups=2 did not keep the new backup and one more'
[[ ! -e $prune_dir/.undo.older && -d $prune_dir/.undo.newer ]] ||
	fail "the copies of failed restores after pruning: $(find "$prune_dir" -name '.undo.*')"
printf 'restore-system checks: PASS\n'

# --- Part 2: install-unverified release takes the backup; install-system needs a signature -------------------------

if ! command -v pkg-config >/dev/null 2>&1 || ! make -s -C "$repo" check-build-deps >/dev/null 2>&1; then
	printf 'SKIP: part 2 (install-system release backups) needs the build dependencies\n'
	printf 'Update-helper backups: PASS (part 1 only)\n'
	exit 0
fi

rm -rf "$store"
# A DATADIR that is not the Makefile default: the helper must install the
# update there too, and record it in the helper it installs (#280 VM).
datadir=/srv/lyona-data
src=$work/src
cp -a "$repo/." "$src"
rm -f "$src/config.h"
make -s -C "$src" clean >/dev/null
# The live install the update will replace, with a marker the release lacks.
make -s -C "$src" all >/dev/null
make -s -C "$src" install-system DATADIR="$datadir" >/dev/null
# #336: install-system declares and creates the account the helper builds as.
[[ -f /usr/lib/sysusers.d/lyona-update.conf ]] || fail 'install-system did not install the sysusers entry for lyona-build'
getent passwd lyona-build >/dev/null || fail 'install-system did not create the lyona-build user'
# S12-03: the source tree is owned by the building user, not root; the cursor
# themes it installs as root must still come out root-owned.
[[ $(stat -c %u "$src/assets/cursors") != 0 ]] || chown -R "$uid:$uid" "$src/assets/cursors"
make -s -C "$src" install-cursors DATADIR="$datadir" >/dev/null
not_root=$(find "$datadir/icons/Capitaine-Cursors" "$datadir/icons/Capitaine-Cursors-White" \
	! -uid 0 -print -quit)
[[ -z $not_root ]] || fail "install-cursors left a file not owned by root: $not_root"
install_helper
live=$prefix/bin/dwm-status
printf '# live-before-update\n' >>"$live"
# #324: the shared code and the shipped defaults are backed up too, and come
# back as they were.
live_lib=$prefix/lib/lyona/dwm-xdg.sh
live_default=$prefix/share/lyona/config/hotkeys.toml
printf '# lib-before-update\n' >>"$live_lib"
printf '# default-before-update\n' >>"$live_default"
version=$(awk '$1 == "VERSION" && $2 == "=" { print $3; exit }' "$src/config.mk")
# The real release asset (Sync Sprint 12 S12-19): make release's source archive,
# which install-system release builds and installs. The copy keeps its owner from
# the checkout, so git is told, for this one call, to trust it as root.
updates=$home/.local/state/lyona/updates
install -d -o "$uid" -g "$uid" -m 0700 "$home/.local" "$home/.local/state" \
	"$home/.local/state/lyona" "$updates"
tarball=$updates/lyona-$version.tar.gz
# As a later release would, this one names a file this helper does not know, and
# one it must not take.
sed -i 's|^SYSTEM_FILES = |&/etc/systemd/system/lyona-later.service /etc/lyona-not-taken.conf |' "$src/Makefile"
grep -q '^SYSTEM_FILES = /etc/systemd/system/lyona-later' "$src/Makefile" || fail 'the Makefile has no SYSTEM_FILES to add to'
printf 'later unit, before the update\n' | install -D -m 0644 /dev/stdin "$later_unit"
: >/etc/lyona-not-taken.conf
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$src" \
	make -s -C "$src" release RELEASE_ARCHIVE="$tarball" >/dev/null
chown "$uid:$uid" "$tarball"
chmod 0644 "$tarball"
sha=$(sha256sum "$tarball" | awk '{ print $1 }')

# Six backups dated after the new one, so pruning must reserve its slot.
install -d -o root -g root -m 0700 "$store"
for n in 1 2 3 4 5 6; do
	install -d -o root -g root -m 0700 "$store/20000101T00000${n}Z-1"
done

new_id=19990101T000000Z-$$

# GHSA-x538-46gg-v37h: install-system installs only a release whose signature
# it verifies itself: no bundle, a bundle outside the updates area, or one that
# does not verify, and nothing is installed or backed up.
refuses 'signature bundle' install-system release "$tarball" "$sha" "$version" - "$new_id"
outside_bundle=$home/outside.sigstore.json
install -o "$uid" -g "$uid" -m 0600 /dev/null "$outside_bundle"
refuses 'not under the invoking user' install-system release "$tarball" "$sha" "$version" - "$new_id" "$outside_bundle"
bad_bundle=$updates/lyona-$version.sigstore.json
printf 'not a sigstore bundle\n' | install -o "$uid" -g "$uid" -m 0600 /dev/stdin "$bad_bundle"
if run_helper install-system release "$tarball" "$sha" "$version" - "$new_id" "$bad_bundle" >/dev/null 2>"$work/err"; then
	fail 'install-system installed a release whose signature does not verify'
fi
grep -Eq "signature does not verify|a trusted cosign" "$work/err" ||
	fail "an unverifiable release was refused for another reason: $(cat "$work/err")"
[[ ! -e $store/$new_id ]] || fail 'a release refused for its signature left a system backup behind'
rm -f "$outside_bundle" "$bad_bundle"
refuses 'malformed backup id' install-unverified release "$tarball" "$sha" "$version" - ../x
refuses 'requires a tarball' install-unverified release "$tarball" "$sha" "$version" -

# S12-02: the digest is checked on root's own copy, and both inputs are read with
# the invoking user's permissions. Root could read a mode-000 file; the user cannot.
wrong_sha=$(printf '%064d' 0)
# #627: the updates area may be anywhere XDG_STATE_HOME puts it. This one gets
# as far as its checksum; a file outside such an area does not.
other_updates=$home/other-state/lyona/updates
install -d -o "$uid" -g "$uid" -m 0700 "$home/other-state" "$home/other-state/lyona" "$other_updates"
install -o "$uid" -g "$uid" -m 0644 "$tarball" "$other_updates/${tarball##*/}"
refuses 'checksum does not match' install-unverified release "$other_updates/${tarball##*/}" "$wrong_sha" "$version" - "$new_id"
install -o "$uid" -g "$uid" -m 0644 "$tarball" "$home/${tarball##*/}"
refuses 'managed updates area' install-unverified release "$home/${tarball##*/}" "$sha" "$version" - "$new_id"
refuses 'managed updates area' install-unverified release "$updates/../${tarball##*/}" "$sha" "$version" - "$new_id"
rm -rf "$home/other-state" "${home:?}/${tarball##*/}"
refuses 'malformed number of backups' install-unverified release "$tarball" "$sha" "$version" - "$new_id" 5x
# What update.conf may hold is taken as lyona-update reads it.
refuses 'checksum does not match' install-unverified release "$tarball" "$wrong_sha" "$version" - "$new_id" 00005
refuses 'checksum does not match' install-unverified release "$tarball" "$wrong_sha" "$version" - "$new_id"
chmod 0000 "$tarball"
refuses 'could not read the tarball as the invoking user' \
	install-unverified release "$tarball" "$sha" "$version" - "$new_id"
chmod 0644 "$tarball"
ln -s "$tarball" "$updates/linked.tar.gz"
refuses 'not a safe, user-owned file' install-unverified release "$updates/linked.tar.gz" "$sha" "$version" - "$new_id"
rm "$updates/linked.tar.gz"
config_h=$home/config.h
install -o "$uid" -g "$uid" -m 0000 "$repo/config.def.h" "$config_h"
refuses 'could not read config.h as the invoking user' \
	install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id"
chmod 0644 "$config_h"
[[ ! -e $store/$new_id ]] || fail 'a refused install left a system backup behind'

# #327: a release older than the installed one is refused on the routine and
# the unverified prompts; it needs install-downgrade, its own action.
cp -p /etc/lyona-release "$work/stamp.part2"
sed -i 's/^LYONA_VERSION=.*/LYONA_VERSION=2099.01.0/' /etc/lyona-release
refuses 'older than the installed 2099.01.0' install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id"
cp -p "$work/stamp.part2" /etc/lyona-release
[[ ! -e $store/$new_id ]] || fail 'a refused downgrade left a system backup behind'

# #336: an installed version that cannot be compared refuses every install,
# rather than skipping the age check.
sed -i 's/^LYONA_VERSION=.*/LYONA_VERSION=2099.01+hotfix/' /etc/lyona-release
refuses 'cannot compare' install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id"
cp -p "$work/stamp.part2" /etc/lyona-release

# #336: nothing else may run as the build user while dwm is built as it: such
# a process could rewrite the sources or the result that root then installs.
runuser -u lyona-build -- sleep 120 &
squatter=$!
sleep 0.5
refuses 'a process is running as lyona-build' install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id"
kill "$squatter" 2>/dev/null || :
wait "$squatter" 2>/dev/null || :
[[ ! -e $store/$new_id ]] || fail 'a refused build left a system backup behind'

# #327, #336: dwm, which includes config.h, is built as lyona-build: a config.h
# that includes a root-only file fails to build, and shows none of it.
evil_config_h=$home/evil-config.h
{
	cat "$repo/config.def.h"
	printf '#include "/etc/shadow"\n'
} | install -o "$uid" -g "$uid" -m 0644 /dev/stdin "$evil_config_h"
if run_helper install-unverified release "$tarball" "$sha" "$version" "$evil_config_h" "$new_id" \
	>"$work/evil.out" 2>&1; then
	fail 'a config.h including /etc/shadow was built and installed'
fi
grep -q 'Permission denied' "$work/evil.out" || fail "the root-only include did not fail on permission: $(tail -5 "$work/evil.out")"
if grep -q '^root:' "$work/evil.out"; then
	fail 'the build output shows /etc/shadow'
fi
rm -rf "${store:?}/$new_id"

# #333: a failure once install-system has begun writing exits 3, not die's 1,
# names the backup and says to roll back: the live install may now mix two
# releases. A file where DATADIR/applications should be fails the install
# right after dwm, the man page and the session file were written, before
# the commands and the shared code.
mv "$datadir/applications" "$work/applications.aside"
install -m 0644 /dev/null "$datadir/applications"
dwm_before=$(stat -c %Y "$prefix/bin/dwm")
sleep 1
part_way_status=0
run_helper install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id" \
	>"$work/part-way.out" 2>&1 || part_way_status=$?
rm -f "$datadir/applications"
mv "$work/applications.aside" "$datadir/applications"
[[ $part_way_status == 3 ]] ||
	fail "a part-way install-system failure exited $part_way_status, not 3: $(tail -5 "$work/part-way.out")"
grep -Fq "backed up first as $new_id" "$work/part-way.out" ||
	fail "the part-way failure did not name the backup: $(tail -3 "$work/part-way.out")"
grep -Fq 'run lyona-update rollback' "$work/part-way.out" || fail 'the part-way failure did not say to roll back'
[[ -d $store/$new_id ]] || fail 'the part-way failure left no system backup to roll back to'
# Mixed indeed: a new dwm over the old commands.
[[ $(stat -c %Y "$prefix/bin/dwm") -gt $dwm_before ]] ||
	fail 'the part-way install did not reach bin/dwm (the test needs a failure after it)'
grep -Fxq '# live-before-update' "$live" || fail 'the part-way install reached the commands (the test needs an earlier failure)'
run_helper restore-system "$new_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'rolling back the part-way install failed'
}
[[ $(stat -c %Y "$prefix/bin/dwm") -le $dwm_before ]] ||
	fail 'the rollback after a part-way install did not bring the old dwm back'
rm -rf "${store:?}/$new_id"

# The caller's log goes away once the backup is taken: the install is finished,
# not stopped at the next line it cannot write.
{
	gone_status=0
	run_helper install-unverified release "$tarball" "$sha" "$version" "$config_h" "$new_id" || gone_status=$?
	printf '%s\n' "$gone_status" >"$work/gone-status"
} 2>&1 | {
	cat >"$work/until-gone.out" &
	until [[ -e $store/$new_id/backup.txt || -e $work/gone-status.done ]] || ! kill -0 "$!" 2>/dev/null; do sleep 0.01; done
	kill "$!" 2>/dev/null || :
} || :
[[ $(cat "$work/gone-status") == 0 ]] ||
	fail "an install whose reader went away exited $(cat "$work/gone-status"): $(tail -5 "$work/until-gone.out")"
! grep -Fxq '# live-before-update' "$live" || fail 'an install whose reader went away did not reach the commands'
run_helper restore-system "$new_id" >/dev/null 2>"$work/err" || fail "rolling that install back failed: $(cat "$work/err")"
grep -Fxq '# live-before-update' "$live" || fail 'rolling that install back did not restore the commands'
rm -rf "${store:?}/$new_id"

# What an update before 2026.10.0-beta.6 left under PREFIX/share, which this
# install removes: the backup keeps it, so the rollback puts it back.

legacy_cursor=$prefix/share/icons/Capitaine-Cursors/index.theme
install -D -m 0644 /dev/null "$legacy_cursor"
printf 'legacy cursor\n' >"$legacy_cursor"
install -D -m 0644 /dev/null "$prefix/share/licenses/lyona/capitaine-cursors/COPYING"
# #456: a command the live install lacks, which the release adds: recorded as
# such, and gone again after the rollback.
added_by_release=$prefix/bin/install-yay
rm -f "$added_by_release"
# A command the release retires, which its install-system removes: backed up
# when installed, so the rollback puts it back; one not installed is neither
# backed up nor counted as added.
retired_cmd=$prefix/bin/install-topgrade
install -D -o root -g root -m 0755 /dev/null "$retired_cmd"
printf '# retired-before-update\n' >"$retired_cmd"
retired_absent=$prefix/bin/power-management.sh
rm -f "$retired_absent"

# With three backups to keep, as keep_backups=3 passes it (#627), and from a
# state folder whose name make would run as root, were it given to make.
make_ran=$work/make-ran-it
# shellcheck disable=SC2016 # the text itself is the folder's name
hostile_state=$home/'$(shell touch '$make_ran')'
runuser -u "$user" -- mkdir -p "$hostile_state/lyona/updates"
runuser -u "$user" -- cp "$tarball" "$hostile_state/lyona/updates/"
# What each cat writes to: one run as another user must write to a pipe, never to
# a file of root's.
cat_log=/tmp/lyona-cat-calls
install -m 0666 /dev/null "$cat_log"
/usr/bin/cp -p /usr/bin/cat /usr/bin/cat.real
# shellcheck disable=SC2016 # expanded by the stand-in cat
printf '#!/bin/bash\nprintf "%%s %%s %%s\\n" "$(id -u)" "$(readlink /proc/$$/fd/1)" "$*" >>%s\nexec /usr/bin/cat.real "$@"\n' \
	"$cat_log" >"$work/cat"
install -m 0755 "$work/cat" /usr/bin/cat
install_status=0
run_helper install-unverified release "$hostile_state/lyona/updates/${tarball##*/}" "$sha" "$version" \
	"$config_h" "$new_id" 3 >"$work/install.out" 2>&1 || install_status=$?
/usr/bin/mv -f /usr/bin/cat.real /usr/bin/cat
((install_status == 0)) || {
	tail -40 "$work/install.out" >&2
	fail 'install-unverified release failed'
}
for read_as_user in "${tarball##*/}" "${config_h##*/}" dwm.o dwm; do
	grep -Eq "^[1-9][0-9]* pipe:\S+ -- .*/${read_as_user//./\\.}\$" "$cat_log" ||
		fail "$read_as_user was not read through a pipe as its owner: $(cat "$cat_log")"
done
! grep -E '^[1-9][0-9]* /\S* -- ' "$cat_log" || fail "a user's process held a copy of root's open for writing"
rm -f "$cat_log"
[[ ! -e $make_ran ]] || fail "the name of the user's state folder was run as a command by root's make"
grep -q succeeded "$hostile_state/lyona/update.log" || fail 'the install was not logged in the state folder used'

[[ $(stat -c '%u %a' "$store/$new_id") == '0 700' ]] || fail 'the new system backup is not private to root'
# Listed into files first: under pipefail, grep -q closing the pipe early would
# make tar's SIGPIPE fail the check.
tar -xOf "$store/$new_id/system-files.tar" "${live#/}" >"$work/backed-up-live"
grep -Fxq '# live-before-update' "$work/backed-up-live" ||
	fail 'the backup does not hold the live file as it was before the update'
tar -tf "$store/$new_id/system-files.tar" >"$work/backup-list"
grep -q "^${prefix#/}/lib/lyona/" "$work/backup-list" ||
	fail 'the backup does not hold PREFIX/lib/lyona (#324)'
grep -q "^${prefix#/}/share/lyona/config/" "$work/backup-list" ||
	fail 'the backup does not hold the shipped defaults in PREFIX/share/lyona (#324)'
grep -q '^usr/share/polkit-1/actions/com.lyona.update.policy$' "$work/backup-list" ||
	fail 'the backup does not hold the polkit actions (#324)'
grep -Fxq "${later_unit#/}" "$work/backup-list" || fail 'the backup does not hold a file only the new release names'
! grep -q 'lyona-not-taken' "$store/$new_id/manifest" "$store/$new_id/added" ||
	fail 'the backup took a path from the release that is not of a known form'
rm -f "$later_unit" /etc/lyona-not-taken.conf
# #627: every file install-system installs is in the backup, or on its list of
# files the release adds; one that is not would stay after a rollback.
make -s -C "$src" all >/dev/null
make -s -C "$src" install-system DESTDIR="$work/staged" DATADIR="$datadir" >/dev/null
sort -u "$store/$new_id/manifest" "$store/$new_id/added" >"$work/covered"
(cd "$work/staged" && find . -type f -printf '%P\n') | awk '
	NR == FNR { covered[$0] = 1; next }
	{
		path = $0
		while (!(path in covered)) {
			if (!sub(/\/[^\/]*$/, "", path)) { print; next }
		}
	}
' "$work/covered" - >"$work/uncovered"
[[ ! -s $work/uncovered ]] || fail "installed files that a rollback would leave as they are:
$(cat "$work/uncovered")"
# A file only the newer release has: the rollback must not leave it behind.
install -m 0644 /dev/null "$prefix/lib/lyona/added-by-the-update.sh"
grep -Fxq "${helper#/}" "$work/backup-list" ||
	fail 'the backup does not hold the privileged helper'
[[ -x $added_by_release ]] || fail 'the update did not install the command the live install lacked'
[[ $(stat -c '%u %a' "$store/$new_id/added") == '0 600' ]] || fail 'the added-paths list is not root-only'
grep -Fxq "${added_by_release#/}" "$store/$new_id/added" ||
	fail "the backup did not record the command the release adds: $(cat "$store/$new_id/added")"
! grep -Fxq "${live#/}" "$store/$new_id/added" || fail 'the backup recorded a live command as added'
[[ ! -e $retired_cmd ]] || fail 'the update did not remove the command the release retires'
grep -Fxq "${retired_cmd#/}" "$work/backup-list" ||
	fail 'the backup does not hold the installed command the release retires'
! grep -Fxq "${retired_cmd#/}" "$store/$new_id/added" || fail 'the backup recorded a retired command as added'
! grep -Fxq "${retired_absent#/}" "$store/$new_id/added" ||
	fail 'the backup recorded a retired command that was not installed as added'
! grep -Fxq "${retired_absent#/}" "$store/$new_id/manifest" ||
	fail 'the backup lists a retired command that was not installed'
# #541: the live install has PackageKit's drop-in, so the backup holds it.
grep -Fxq etc/systemd/system/packagekit.service.d/lyona-architectures.conf "$store/$new_id/manifest" ||
	fail 'the backup did not record the PackageKit drop-in'
grep -q "^${datadir#/}/icons/Capitaine-Cursors/" "$work/backup-list" ||
	fail 'the backup does not hold the cursor themes from DATADIR'
grep -Fxq "${legacy_cursor#/}" "$work/backup-list" ||
	fail 'the backup does not hold the PREFIX/share cursor theme the install removes'
grep -q "^${prefix#/}/share/licenses/lyona/" "$work/backup-list" ||
	fail 'the backup does not hold the PREFIX/share license directory the install removes'
grep -Fxq "LYONA_DATADIR=$datadir" /etc/lyona-release ||
	fail "the update did not keep DATADIR $datadir in /etc/lyona-release: $(cat /etc/lyona-release)"
! grep -q '@[A-Z_]*@' "$helper" || fail 'the installed helper still has an install placeholder'
[[ $(sed "s|@PREFIX@|$prefix|g" "$src/scripts/lyona-update-root") == "$(cat "$helper")" ]] ||
	fail 'the installed helper is not the source with @PREFIX@ filled in (what an older update check expects)'
[[ ! -e /usr/share/icons/Capitaine-Cursors && ! -e $prefix/share/icons/Capitaine-Cursors ]] ||
	fail 'the update installed the cursor themes outside DATADIR'
! grep -Fxq '# live-before-update' "$live" || fail 'the update did not replace the live file'
kept=$(find "$store" -mindepth 1 -maxdepth 1 -type d | wc -l)
[[ $kept == 3 ]] || fail "pruning kept $kept backups, not 3"
[[ -d $store/$new_id ]] || fail 'pruning removed the newly created backup'

# A set-aside that fails part way puts back what it already moved: lib/lyona
# set aside, then share/lyona's move fails (this container's mv, swapped).
mv /usr/bin/mv /usr/bin/mv.real
cat >/usr/bin/mv <<'EOF'
#!/bin/sh
for last; do :; done
case $last in */share/lyona.lyona-restore-old) exit 1 ;; esac
exec /usr/bin/mv.real "$@"
EOF
chmod 0755 /usr/bin/mv
set_aside_status=0
run_helper restore-system "$new_id" >/dev/null 2>"$work/err" || set_aside_status=$?
/usr/bin/mv.real -f /usr/bin/mv.real /usr/bin/mv
((set_aside_status != 0)) || fail 'a restore whose set-aside failed reported success'
grep -Fq 'could not set aside' "$work/err" || fail "a failed set-aside said: $(cat "$work/err")"
[[ -e $prefix/lib/lyona/added-by-the-update.sh && ! -e $prefix/lib/lyona.lyona-restore-old ]] ||
	fail 'a failed set-aside left PREFIX/lib/lyona moved aside'

run_helper restore-system "$new_id" >/dev/null 2>"$work/err" || {
	cat "$work/err" >&2
	fail 'rolling back to the new backup failed'
}
grep -Fxq '# live-before-update' "$live" || fail 'the rollback did not bring the live file back'
grep -Fxq 'legacy cursor' "$legacy_cursor" || fail 'the rollback did not bring the PREFIX/share cursor theme back'
grep -Fxq '# lib-before-update' "$live_lib" || fail 'the rollback did not bring PREFIX/lib/lyona back'
grep -Fxq '# default-before-update' "$live_default" || fail 'the rollback did not bring PREFIX/share/lyona back'
[[ ! -e $prefix/lib/lyona/added-by-the-update.sh ]] ||
	fail 'a file the update added to PREFIX/lib/lyona stayed after the rollback'
[[ ! -e $added_by_release ]] || fail 'the command the release added stayed after the rollback (#456)'
grep -Fxq '# retired-before-update' "$retired_cmd" 2>/dev/null ||
	fail 'the rollback did not bring back the command the release retired'
[[ ! -e $retired_absent ]] || fail 'the rollback created a retired command that was not installed'
[[ ! -e $prefix/lib/lyona.lyona-restore-old && ! -e $prefix/share/lyona.lyona-restore-old ]] ||
	fail 'the rollback left a set-aside copy behind'
printf 'install-system signature refusals, install-unverified inputs and backups: PASS\n'
printf 'Update-helper backups: PASS\n'
