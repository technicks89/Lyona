#!/usr/bin/env bash
# Covers scripts/lyona-grub-theme, which selects the GRUB boot-menu theme.
#
# Whether the menu actually renders needs a real boot and cannot be proven
# here. What is checkable is the part that edits a root-owned file the machine
# boots from: which keys are rewritten, that the previous contents survive in
# a backup, that a second run changes nothing, and that a machine without GRUB
# is left completely alone.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

make_workspace

helper="$repo/scripts/lyona-grub-theme"
assert_executable "$helper"
assert_file "$repo/assets/grub/CyberRe/theme.txt" 'the vendored theme'
assert_file "$repo/assets/grub/LICENSE" 'the vendored theme licence'

bin="$work/bin"
# LYONA_TEST_ROOT_ONLY names a directory only root can read (a UEFI /boot):
# this sudo opens it for the one command it runs, as root sees it.
cat >"$bin/sudo" <<'EOF'
#!/bin/sh
[ -n "${LYONA_TEST_ROOT_ONLY:-}" ] || exec "$@"
chmod 755 "$LYONA_TEST_ROOT_ONLY"
"$@"
status=$?
chmod 000 "$LYONA_TEST_ROOT_ONLY"
exit "$status"
EOF
cat >"$bin/grub-mkconfig" <<'EOF'
#!/bin/sh
printf 'grub-mkconfig %s\n' "$*" >>"${LYONA_TEST_LOG:?}"
exit "${LYONA_TEST_MKCONFIG_STATUS:-0}"
EOF
chmod +x "$bin"/*

# A fresh case: a themes root holding CyberRe, a /boot/grub, a defaults file
# with the contents given on stdin, and an empty call log. Always a new
# directory: new_case runs in a command substitution, so a counter kept here
# would never advance, and a case named twice would reuse the first one's
# files.
new_case() {
	local name=$1 dir
	dir=$(mktemp -d "$work/case-$name.XXXXXX")
	mkdir -p "$dir/themes/CyberRe" "$dir/boot/grub"
	cp "$repo/assets/grub/CyberRe/theme.txt" "$dir/themes/CyberRe/theme.txt"
	cat >"$dir/default-grub"
	: >"$dir/calls.log"
	printf '%s\n' "$dir"
}

# Runs the helper against a case directory, capturing output for assertions.
run_helper() {
	local dir=$1
	shift
	PATH="$bin:$PATH" \
		LYONA_TEST_LOG="$dir/calls.log" \
		LYONA_GRUB_DEFAULTS="$dir/default-grub" \
		LYONA_GRUB_THEME_DIR="$dir/themes" \
		LYONA_GRUB_BOOT_DIR="$dir/boot" \
		"$helper" "$@" >"$dir/out" 2>&1
}

backup_of() {
	find "$1" -maxdepth 1 -name 'default-grub.lyona-backup-*' | head -n 1
}

default_grub_fixture() {
	cat <<'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_TERMINAL_OUTPUT="console"
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet"
EOF
}

# ── apply rewrites exactly the three keys a theme needs ──────────────────

case_dir=$(default_grub_fixture | new_case apply)
run_helper "$case_dir" apply || fail 'apply failed on a GRUB machine'

assert_line "$case_dir/default-grub" \
	"GRUB_THEME=\"$case_dir/themes/CyberRe/theme.txt\""

# GRUB draws themes only on gfxterm, so a console output left in place would
# leave the theme installed and invisible. It is commented, not deleted, so
# the previous value stays readable in the file itself.
assert_no_line "$case_dir/default-grub" 'GRUB_TERMINAL_OUTPUT="console"'
assert_contains "$case_dir/default-grub" \
	'# Commented by lyona-grub-theme: GRUB_TERMINAL_OUTPUT="console"'

# The 640x480 fallback would letterbox a 1920x1080 background.
assert_line "$case_dir/default-grub" 'GRUB_GFXMODE="auto"'

# Unrelated keys are the ones a user is most likely to have edited.
assert_line "$case_dir/default-grub" 'GRUB_DEFAULT=0'
assert_line "$case_dir/default-grub" 'GRUB_TIMEOUT=5'
assert_line "$case_dir/default-grub" 'GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet"'

assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"

# On UEFI /boot is the EFI system partition, which Arch mounts root-only: the
# helper runs as the user, so it must look for grub/ as root, or it skips
# grub-mkconfig and the theme never reaches the menu (#235, found in a VM).
private_case=$(default_grub_fixture | new_case root-only-boot)
chmod 000 "$private_case/boot"
LYONA_TEST_ROOT_ONLY="$private_case/boot" run_helper "$private_case" apply ||
	fail 'apply failed with a root-only /boot'
chmod 755 "$private_case/boot"
assert_contains "$private_case/calls.log" "grub-mkconfig -o $private_case/boot/grub/grub.cfg"

# The backup is what makes the edit reversible, so it must hold the original.
backup=$(backup_of "$case_dir")
[ -n "$backup" ] || fail 'apply did not back up the defaults file'
assert_line "$backup" 'GRUB_TERMINAL_OUTPUT="console"'
assert_no_line "$backup" "GRUB_THEME=\"$case_dir/themes/CyberRe/theme.txt\""

run_helper "$case_dir" status || fail 'status failed after apply'
assert_line "$case_dir/out" "grub-theme: $case_dir/themes/CyberRe/theme.txt"

# ── apply hides the "(EFI BootNext)" firmware entries (#239) ─────────────
#
# In a drop-in grub-mkconfig reads after the defaults file, so the defaults
# file is not edited for it, and remove can simply delete it.
dropin="$case_dir/default-grub.d/90-lyona-menu.cfg"
assert_line "$dropin" 'GRUB_DISABLE_BOOTNEXT=true'
assert_no_line "$case_dir/default-grub" 'GRUB_DISABLE_BOOTNEXT=true'
assert_line "$case_dir/out" 'grub-bootnext: hidden'

# ── applying twice is a no-op ────────────────────────────────────────────

before=$(cat "$case_dir/default-grub")
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'the second apply failed'
assert_equals "$before" "$(cat "$case_dir/default-grub")" \
	'a second apply rewrote the defaults file'
[ ! -s "$case_dir/calls.log" ] ||
	fail 'a second apply regenerated the GRUB configuration for no reason'

# ── remove puts the menu back ────────────────────────────────────────────

run_helper "$case_dir" remove || fail 'remove failed'
assert_no_line "$case_dir/default-grub" \
	"GRUB_THEME=\"$case_dir/themes/CyberRe/theme.txt\""
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
run_helper "$case_dir" status || fail 'status failed after remove'
assert_line "$case_dir/out" 'grub-theme: none'
assert_no_file "$dropin" 'remove left the BootNext drop-in behind'
assert_line "$case_dir/out" 'grub-bootnext: shown'

# A theme already selected, from before the drop-in existed: apply still adds
# the drop-in, and regenerates for it, without touching the defaults file.
case_dir=$(default_grub_fixture | new_case upgrade-adds-dropin)
run_helper "$case_dir" apply || fail 'the first apply failed'
rm -f "$case_dir/default-grub.d/90-lyona-menu.cfg"
before=$(cat "$case_dir/default-grub")
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'apply failed over an already selected theme'
assert_line "$case_dir/default-grub.d/90-lyona-menu.cfg" 'GRUB_DISABLE_BOOTNEXT=true'
assert_equals "$before" "$(cat "$case_dir/default-grub")" \
	'adding the drop-in rewrote the defaults file'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"

# Remove with no theme selected and only the drop-in left: it goes, and the
# menu is regenerated for it.
case_dir=$(default_grub_fixture | new_case dropin-only)
mkdir -p "$case_dir/default-grub.d"
printf '%s\n' '# Written by lyona-grub-theme (lyona-grub-theme remove deletes it).' \
	'# No "(EFI BootNext)" menu entry for every firmware boot entry.' \
	'GRUB_DISABLE_BOOTNEXT=true' >"$case_dir/default-grub.d/90-lyona-menu.cfg"
run_helper "$case_dir" remove || fail 'remove failed with only the drop-in'
assert_no_file "$case_dir/default-grub.d/90-lyona-menu.cfg" 'remove left the drop-in behind'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
[ -z "$(backup_of "$case_dir")" ] || fail 'removing only the drop-in backed up the defaults file'

# A GRUB_DISABLE_BOOTNEXT the user set is theirs: no drop-in overrides it.
case_dir=$(
	new_case user-bootnext <<'EOF'
GRUB_TIMEOUT=5
GRUB_DISABLE_BOOTNEXT=false
EOF
)
run_helper "$case_dir" apply || fail 'apply failed with GRUB_DISABLE_BOOTNEXT set by the user'
assert_no_file "$case_dir/default-grub.d/90-lyona-menu.cfg" \
	'apply overrode the GRUB_DISABLE_BOOTNEXT the user set'
assert_line "$case_dir/default-grub" 'GRUB_DISABLE_BOOTNEXT=false'
run_helper "$case_dir" status || fail 'status failed with GRUB_DISABLE_BOOTNEXT set by the user'
assert_line "$case_dir/out" 'grub-bootnext: user'

# The user sets it after lyona's drop-in was written: the drop-in, read after
# the defaults file, would override it, so apply removes it and regenerates.
case_dir=$(default_grub_fixture | new_case user-bootnext-later)
run_helper "$case_dir" apply || fail 'the first apply failed'
assert_line "$case_dir/default-grub.d/90-lyona-menu.cfg" 'GRUB_DISABLE_BOOTNEXT=true'
printf 'GRUB_DISABLE_BOOTNEXT=false\n' >>"$case_dir/default-grub"
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'apply failed after the user set GRUB_DISABLE_BOOTNEXT'
assert_no_file "$case_dir/default-grub.d/90-lyona-menu.cfg" \
	'the drop-in was kept over the GRUB_DISABLE_BOOTNEXT the user set'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"

# A file at the drop-in's path that is not lyona's copy is never replaced.
case_dir=$(default_grub_fixture | new_case foreign-dropin)
mkdir -p "$case_dir/default-grub.d"
printf 'GRUB_DISABLE_BOOTNEXT=false\n' >"$case_dir/default-grub.d/90-lyona-menu.cfg"
run_helper "$case_dir" apply || fail 'apply failed beside a drop-in that is not lyona'"'"'s'
assert_line "$case_dir/default-grub.d/90-lyona-menu.cfg" 'GRUB_DISABLE_BOOTNEXT=false'
assert_no_line "$case_dir/default-grub.d/90-lyona-menu.cfg" 'GRUB_DISABLE_BOOTNEXT=true'
assert_contains "$case_dir/out" "is not lyona's copy"
run_helper "$case_dir" remove || fail 'remove failed beside a drop-in that is not lyona'"'"'s'
assert_file "$case_dir/default-grub.d/90-lyona-menu.cfg" 'remove deleted a drop-in that is not lyona'"'"'s'

# ── apply names the entries "Lyona Linux" (#600) ─────────────────────────
#
# GRUB's 10_linux titles each entry "${GRUB_DISTRIBUTOR} Linux"; Arch's
# defaults file says "Arch". A drop-in read after it says "Lyona".
arch_grub_fixture() {
	default_grub_fixture
	printf 'GRUB_DISTRIBUTOR="Arch"\n'
}
case_dir=$(arch_grub_fixture | new_case distributor)
distributor="$case_dir/default-grub.d/90-lyona-distributor.cfg"
run_helper "$case_dir" apply || fail 'apply failed on an Arch defaults file'
assert_line "$distributor" 'GRUB_DISTRIBUTOR="Lyona"'
assert_line "$case_dir/default-grub" 'GRUB_DISTRIBUTOR="Arch"'
assert_contains "$case_dir/out" '"Lyona Linux"'
run_helper "$case_dir" status || fail 'status failed after naming the entries'
assert_line "$case_dir/out" 'grub-distributor: lyona'
# GRUB itself reads it: the defaults file, then the drop-ins, as grub-mkconfig
# sources them.
# shellcheck disable=SC1090,SC1091
named=$(
	. "$case_dir/default-grub"
	for dropin in "$case_dir/default-grub.d"/*.cfg; do . "$dropin"; done
	printf '%s Linux' "$GRUB_DISTRIBUTOR"
)
assert_equals 'Lyona Linux' "$named" 'the entries are not titled "Lyona Linux"'
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'the second apply failed'
[ ! -s "$case_dir/calls.log" ] ||
	fail 'a second apply regenerated the GRUB configuration for the name'
run_helper "$case_dir" remove || fail 'remove failed with the name drop-in'
assert_no_file "$distributor" 'remove left the name drop-in behind'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
run_helper "$case_dir" status || fail 'status failed after remove'
assert_line "$case_dir/out" 'grub-distributor: default'

# Only the name drop-in installed (an install from before the theme step
# wrote it, the theme then removed by hand): remove still deletes it.
case_dir=$(arch_grub_fixture | new_case distributor-only)
mkdir -p "$case_dir/default-grub.d"
printf '%s\n' '# Written by lyona-grub-theme (lyona-grub-theme remove deletes it).' \
	'# The boot menu entries read "Lyona Linux": GRUB adds " Linux" itself.' \
	'GRUB_DISTRIBUTOR="Lyona"' >"$case_dir/default-grub.d/90-lyona-distributor.cfg"
run_helper "$case_dir" remove || fail 'remove failed with only the name drop-in'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'remove left the only drop-in behind'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"

# A name the user chose is theirs, in the defaults file (quoted either way)
# or in a drop-in of their own.
for chosen in 'GRUB_DISTRIBUTOR="CachyOS"' "GRUB_DISTRIBUTOR='My Box'" 'GRUB_DISTRIBUTOR=Workstation' \
	'export GRUB_DISTRIBUTOR="Exported"'; do
	case_dir=$(
		{
			default_grub_fixture
			printf '%s\n' "$chosen"
		} | new_case user-distributor
	)
	run_helper "$case_dir" apply || fail "apply failed with $chosen"
	assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" "apply overrode $chosen"
	assert_line "$case_dir/default-grub" "$chosen"
	run_helper "$case_dir" status || fail "status failed with $chosen"
	assert_line "$case_dir/out" 'grub-distributor: user'
done
# Arch's own name, however it is quoted, is not a choice.
for arch in "GRUB_DISTRIBUTOR='Arch'" 'GRUB_DISTRIBUTOR=Arch' 'GRUB_DISTRIBUTOR=""'; do
	case_dir=$(
		{
			default_grub_fixture
			printf '%s\n' "$arch"
		} | new_case arch-distributor
	)
	run_helper "$case_dir" apply || fail "apply failed with $arch"
	assert_line "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'GRUB_DISTRIBUTOR="Lyona"'
done
case_dir=$(arch_grub_fixture | new_case user-distributor-dropin)
mkdir -p "$case_dir/default-grub.d"
printf 'GRUB_DISTRIBUTOR="Mine"\n' >"$case_dir/default-grub.d/50-mine.cfg"
run_helper "$case_dir" apply || fail 'apply failed beside the user'"'"'s own name drop-in'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" \
	'apply overrode the name in the user'"'"'s own drop-in'
# A later drop-in that puts Arch's name back is the last word: lyona names it.
printf 'GRUB_DISTRIBUTOR="Arch"\n' >"$case_dir/default-grub.d/60-arch.cfg"
run_helper "$case_dir" apply || fail 'apply failed after a drop-in restored Arch'"'"'s name'
assert_line "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'GRUB_DISTRIBUTOR="Lyona"'

# The user names the entries after lyona's drop-in was written: apply removes
# the drop-in, which would override them, and regenerates.
case_dir=$(arch_grub_fixture | new_case user-distributor-later)
run_helper "$case_dir" apply || fail 'the first apply failed'
assert_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"
sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="Studio"/' "$case_dir/default-grub"
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'apply failed after the user named the entries'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" \
	'the name drop-in was kept over the user'"'"'s name'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"

# status reports the name grub-mkconfig will use: a user drop-in read after
# lyona's, before the next apply removes lyona's, names the entries.
case_dir=$(arch_grub_fixture | new_case distributor-status-order)
run_helper "$case_dir" apply || fail 'apply failed for the status-order case'
printf 'GRUB_DISTRIBUTOR="Custom"\n' >"$case_dir/default-grub.d/99-custom.cfg"
run_helper "$case_dir" status || fail 'status failed with a later user drop-in'
assert_line "$case_dir/out" 'grub-distributor: user'
# Read after lyona's, even Arch's name is the user's last word: apply says so
# and takes its drop-in away instead of claiming "Lyona Linux".
printf 'GRUB_DISTRIBUTOR="Arch"\n' >"$case_dir/default-grub.d/99-custom.cfg"
run_helper "$case_dir" status || fail 'status failed with a later Arch drop-in'
assert_line "$case_dir/out" 'grub-distributor: user'
run_helper "$case_dir" apply || fail 'apply failed with a later Arch drop-in'
assert_contains "$case_dir/out" "99-custom.cfg sets GRUB_DISTRIBUTOR=\"Arch\" after"
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" \
	'the name drop-in was kept under a later drop-in'
if grep -Fq '"Lyona Linux"' "$case_dir/out"; then
	fail 'apply claimed "Lyona Linux" under a later drop-in'
fi
# A file at lyona's path that is not lyona's copy names the entries too.
case_dir=$(arch_grub_fixture | new_case distributor-status-foreign)
mkdir -p "$case_dir/default-grub.d"
printf '# mine\n' >"$case_dir/default-grub.d/90-lyona-distributor.cfg"
run_helper "$case_dir" status || fail 'status failed with a foreign file at the drop-in path'
assert_line "$case_dir/out" 'grub-distributor: user'

# A comment or blanks after the value are not part of it: Arch's name with a
# comment is still Arch's, and a chosen name with one is still that name.
for line in 'GRUB_DISTRIBUTOR="Arch"  # the default' 'GRUB_DISTRIBUTOR=Arch # x' "GRUB_DISTRIBUTOR='Arch'   "; do
	case_dir=$(
		{
			default_grub_fixture
			printf '%s\n' "$line"
		} | new_case distributor-comment
	)
	run_helper "$case_dir" apply || fail "apply failed with $line"
	assert_line "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'GRUB_DISTRIBUTOR="Lyona"'
done
case_dir=$(
	{
		default_grub_fixture
		printf '%s\n' 'GRUB_DISTRIBUTOR="My # Box"  # named'
	} | new_case distributor-comment-chosen
)
run_helper "$case_dir" apply || fail 'apply failed with a commented chosen name'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"
assert_contains "$case_dir/out" 'GRUB_DISTRIBUTOR is set to "My # Box"'
# A quoted part with more glued to it is one word, and not Arch's name.
case_dir=$(
	{
		default_grub_fixture
		printf '%s\n' 'GRUB_DISTRIBUTOR="Arch"Linux # glued'
	} | new_case distributor-glued
)
run_helper "$case_dir" apply || fail 'apply failed with a glued name'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'apply overrode "Arch"Linux'
assert_contains "$case_dir/out" 'GRUB_DISTRIBUTOR is set to "ArchLinux"'

# A failed grub-mkconfig is retried by the next run, though it finds nothing
# left to change: apply, then remove.
case_dir=$(arch_grub_fixture | new_case regenerate-retry)
if LYONA_TEST_MKCONFIG_STATUS=1 run_helper "$case_dir" apply; then
	fail 'apply succeeded though grub-mkconfig failed'
fi
assert_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"
assert_file "$case_dir/default-grub.d/.lyona-regenerate-pending" 'a failed regeneration was not recorded'
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'the apply retry failed'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
assert_no_file "$case_dir/default-grub.d/.lyona-regenerate-pending" 'a regeneration that succeeded is still pending'
: >"$case_dir/calls.log"
run_helper "$case_dir" apply || fail 'the apply after the retry failed'
[ ! -s "$case_dir/calls.log" ] || fail 'apply regenerated again after a successful retry'
if LYONA_TEST_MKCONFIG_STATUS=1 run_helper "$case_dir" remove; then
	fail 'remove succeeded though grub-mkconfig failed'
fi
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"
: >"$case_dir/calls.log"
run_helper "$case_dir" remove || fail 'the remove retry failed'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
assert_no_file "$case_dir/default-grub.d/.lyona-regenerate-pending"

# A run that stops part-way, after one drop-in and before the other, leaves
# the regeneration pending: the retry, finding the first already written,
# still regenerates for it.
case_dir=$(arch_grub_fixture | new_case regenerate-part-way)
# The second mktemp, the name drop-in's, fails: that step stops before it
# changes anything, after the menu drop-in was written.
cat >"$work/bin/mktemp" <<EOF
#!/bin/sh
count=\$(cat "$work/mktemp.count" 2>/dev/null || echo 0)
count=\$((count + 1))
echo "\$count" >"$work/mktemp.count"
[ "\$count" -ne 2 ] || exit 1
exec /usr/bin/mktemp "\$@"
EOF
chmod +x "$work/bin/mktemp"
if run_helper "$case_dir" apply; then
	fail 'apply succeeded though the name drop-in could not be written'
fi
rm -f "$work/bin/mktemp" "$work/mktemp.count"
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"
assert_file "$case_dir/default-grub.d/90-lyona-menu.cfg"
assert_file "$case_dir/default-grub.d/.lyona-regenerate-pending" 'a part-way run left nothing pending'
[ ! -s "$case_dir/calls.log" ] || fail 'a part-way run regenerated'
run_helper "$case_dir" apply || fail 'the retry after a part-way run failed'
assert_contains "$case_dir/calls.log" "grub-mkconfig -o $case_dir/boot/grub/grub.cfg"
assert_no_file "$case_dir/default-grub.d/.lyona-regenerate-pending"

# A file at the drop-in's path that is not lyona's copy is never replaced.
case_dir=$(arch_grub_fixture | new_case foreign-distributor-dropin)
mkdir -p "$case_dir/default-grub.d"
printf 'GRUB_DISTRIBUTOR="Arch"\n' >"$case_dir/default-grub.d/90-lyona-distributor.cfg"
run_helper "$case_dir" apply || fail 'apply failed beside a name drop-in that is not lyona'"'"'s'
assert_line "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'GRUB_DISTRIBUTOR="Arch"'
run_helper "$case_dir" remove || fail 'remove failed beside a name drop-in that is not lyona'"'"'s'
assert_file "$case_dir/default-grub.d/90-lyona-distributor.cfg"

# ── an existing GRUB_THEME is replaced, not duplicated ───────────────────

case_dir=$(
	new_case replace <<'EOF'
GRUB_TIMEOUT=5
GRUB_THEME="/usr/share/grub/themes/starfield/theme.txt"
EOF
)
run_helper "$case_dir" apply || fail 'apply failed over an existing theme'
assert_equals 1 \
	"$(grep -c '^GRUB_THEME=' "$case_dir/default-grub")" \
	'apply left more than one active GRUB_THEME assignment'
assert_line "$case_dir/default-grub" \
	"GRUB_THEME=\"$case_dir/themes/CyberRe/theme.txt\""
assert_contains "$case_dir/default-grub" \
	'# Commented by lyona-grub-theme: GRUB_THEME="/usr/share/grub/themes/starfield/theme.txt"'

# ── remove keeps a theme that is not lyona's ─────────────────────────────

# Installed with --skip-grub-theme, or another theme chosen since: only
# lyona's drop-ins go.
case_dir=$(
	new_case remove-other-theme <<'EOF'
GRUB_THEME="/usr/share/grub/themes/starfield/theme.txt"
EOF
)
cp "$case_dir/default-grub" "$case_dir/before"
run_helper "$case_dir" remove || fail 'remove failed with another theme selected'
cmp -s "$case_dir/before" "$case_dir/default-grub" || fail 'remove changed another theme'
[ ! -s "$case_dir/calls.log" ] || fail 'remove regenerated though nothing of lyona was there'
run_helper "$case_dir" apply || fail 'apply failed before another theme was chosen'
cp "$case_dir/before" "$case_dir/default-grub"
: >"$case_dir/calls.log"
run_helper "$case_dir" remove || fail 'remove failed with another theme and the drop-ins'
cmp -s "$case_dir/before" "$case_dir/default-grub" || fail 'remove changed another theme beside the drop-ins'
assert_no_file "$case_dir/default-grub.d/90-lyona-menu.cfg" 'remove left the BootNext drop-in beside another theme'
assert_no_file "$case_dir/default-grub.d/90-lyona-distributor.cfg" 'remove left the name drop-in beside another theme'
[ -s "$case_dir/calls.log" ] || fail 'remove did not regenerate for the drop-ins'

# CyberRe is still lyona's however its line is quoted, with a comment after it.
for quote in '"' "'" ''; do
	case_dir=$(new_case remove-commented-theme </dev/null)
	theme=$case_dir/themes/CyberRe/theme.txt
	printf 'GRUB_THEME=%s%s%s  # boot theme\n' "$quote" "$theme" "$quote" >"$case_dir/default-grub"
	run_helper "$case_dir" status || fail 'status failed with a comment after the theme'
	assert_line "$case_dir/out" "grub-theme: $theme"
	run_helper "$case_dir" remove || fail 'remove failed with a comment after the theme'
	if grep -q '^GRUB_THEME=' "$case_dir/default-grub"; then
		fail "remove kept CyberRe, quoted with <$quote> and commented"
	fi
done

# ── a GRUB_GFXMODE the user chose is left alone ──────────────────────────

case_dir=$(
	new_case keep-gfxmode <<'EOF'
GRUB_GFXMODE="1280x1024x32"
EOF
)
run_helper "$case_dir" apply || fail 'apply failed with a preset GRUB_GFXMODE'
assert_line "$case_dir/default-grub" 'GRUB_GFXMODE="1280x1024x32"'
assert_no_line "$case_dir/default-grub" 'GRUB_GFXMODE="auto"'

# ── a machine without GRUB is not touched, and does not fail the caller ──
#
# The installer calls apply unconditionally, so a systemd-boot machine has to
# come back successfully rather than aborting an otherwise good install.

case_dir=$(default_grub_fixture | new_case no-grub)
mv "$case_dir/default-grub" "$case_dir/elsewhere"
run_helper "$case_dir" apply || fail 'apply failed on a machine without GRUB'
assert_contains "$case_dir/out" 'No GRUB installation found'
[ ! -s "$case_dir/calls.log" ] || fail 'apply ran grub-mkconfig without GRUB'
assert_no_file "$case_dir/default-grub" 'apply created a defaults file from nothing'
assert_no_file "$case_dir/default-grub.d" 'apply wrote a GRUB drop-in without GRUB'

run_helper "$case_dir" status || fail 'status failed on a machine without GRUB'
assert_line "$case_dir/out" 'grub-theme: no-grub'

run_helper "$case_dir" remove || fail 'remove failed on a machine without GRUB'
[ ! -s "$case_dir/calls.log" ] || fail 'remove ran grub-mkconfig without GRUB'

# ── an uninstalled theme is an error, not a broken boot menu ─────────────
#
# Selecting a theme.txt that does not exist gives a menu that silently falls
# back to plain text, so it has to fail loudly instead of being written out.

case_dir=$(default_grub_fixture | new_case missing-theme)
if run_helper "$case_dir" apply Nonexistent; then
	fail 'apply accepted a theme that is not installed'
fi
assert_no_file "$case_dir/default-grub.d" 'a failed apply wrote the BootNext drop-in'
assert_contains "$case_dir/out" 'is not installed'
assert_no_line "$case_dir/default-grub" 'GRUB_THEME="Nonexistent"'
[ ! -s "$case_dir/calls.log" ] || fail 'apply regenerated GRUB for a missing theme'

# ── a theme name cannot escape the theme root ────────────────────────────
#
# The name becomes a path in a file GRUB parses as root at boot.
for bad in ../../etc/passwd 'a b' '' /abs; do
	case_dir=$(default_grub_fixture | new_case "reject")
	if run_helper "$case_dir" apply "$bad"; then
		fail "apply accepted the unsafe theme name '$bad'"
	fi
	assert_not_contains "$case_dir/default-grub" 'GRUB_THEME='
done

# ── a failed grub-mkconfig is reported ───────────────────────────────────

case_dir=$(default_grub_fixture | new_case mkconfig-fails)
if PATH="$bin:$PATH" LYONA_TEST_MKCONFIG_STATUS=1 \
	LYONA_TEST_LOG="$case_dir/calls.log" \
	LYONA_GRUB_DEFAULTS="$case_dir/default-grub" \
	LYONA_GRUB_THEME_DIR="$case_dir/themes" \
	LYONA_GRUB_BOOT_DIR="$case_dir/boot" \
	"$helper" apply >"$case_dir/out" 2>&1; then
	fail 'apply reported success after grub-mkconfig failed'
fi
assert_contains "$case_dir/out" 'grub-mkconfig failed'
[ -n "$(backup_of "$case_dir")" ] ||
	fail 'a failed apply left no backup to restore from'

# ── list reports what install-grub-theme put on disk ─────────────────────

case_dir=$(default_grub_fixture | new_case list)
run_helper "$case_dir" list || fail 'list failed'
assert_line "$case_dir/out" 'CyberRe'

# ── the installer wiring stays in step with the helper ───────────────────
#
# The theme is meant to be on by default; a silently dropped call or a renamed
# flag would leave that claim in the docs and nowhere else.
assert_contains "$repo/install.sh" 'apply_grub_theme'
assert_contains "$repo/install.sh" 'DWM_INSTALL_GRUB_THEME:-true'
assert_contains "$repo/Makefile" 'install-grub-theme'

# --dry-run resolves the flags without touching anything, so the three modes
# can be asserted against the installer's own summary. An earlier revision had
# --skip-grub-theme setting the mode to true, which the name alone hides.
grub_summary() {
	(cd "$repo" && PATH="$bin:$PATH" ./install.sh --dry-run "$@" 2>&1) |
		sed -n 's/^  GRUB theme: //p'
}

assert_string_contains "$(grub_summary --skip-grub-theme)" \
	'bootloader left unchanged' '--skip-grub-theme did not skip the bootloader edit'
assert_string_contains "$(DWM_INSTALL_GRUB_THEME=false grub_summary)" \
	'bootloader left unchanged' 'DWM_INSTALL_GRUB_THEME=false did not skip the bootloader edit'

# The default has to stay on, since that is the whole feature. Both branches
# are forced rather than left to whatever the machine running the tests boots
# with, so the assertion means the same thing everywhere.
case_dir=$(default_grub_fixture | new_case installer-summary)
default_summary=$(LYONA_GRUB_DEFAULTS="$case_dir/default-grub" grub_summary)
assert_string_contains "$default_summary" 'CyberRe' \
	'the GRUB theme is not selected by default on a GRUB machine'

firmware_summary() {
	(cd "$repo" && PATH="$bin:$PATH" ./install.sh --dry-run 2>&1) |
		sed -n 's/^  GRUB firmware entries: //p'
}
assert_string_contains "$(LYONA_GRUB_DEFAULTS="$case_dir/default-grub" firmware_summary)" \
	'entries hidden' 'the installer summary does not say the BootNext entries are hidden'
printf 'GRUB_DISABLE_BOOTNEXT=false\n' >>"$case_dir/default-grub"
assert_string_contains "$(LYONA_GRUB_DEFAULTS="$case_dir/default-grub" firmware_summary)" \
	'(kept)' 'the installer summary does not report the GRUB_DISABLE_BOOTNEXT the user set'

no_grub_summary=$(LYONA_GRUB_DEFAULTS="$case_dir/absent" grub_summary)
assert_string_contains "$no_grub_summary" 'does not boot with GRUB' \
	'the installer did not report a machine without GRUB'
case $no_grub_summary in
*'backed up'*) fail 'the installer offered to edit a bootloader that is not GRUB' ;;
esac

if (cd "$repo" && DWM_INSTALL_GRUB_THEME=maybe ./install.sh --dry-run >/dev/null 2>&1); then
	fail 'the installer accepted a non-boolean DWM_INSTALL_GRUB_THEME'
fi

printf 'test-lyona-grub-theme.sh: ok\n'
