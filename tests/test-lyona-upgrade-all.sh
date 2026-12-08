#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all (#551, #563, D-37 decision 7): the core, the config, and
# the phase 2 steps, against fake tools on PATH. Each step has the two tests the
# record asks for: tool missing -> skipped with the reason; tool present -> the
# expected command lines, in order, with the expected sudo use.
#
# Every run gets a PATH of only the fake tools, an empty HOME and its own
# XDG_CONFIG_HOME, so nothing on this machine is found or changed.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
set -euo pipefail
make_workspace

bin=$repo/lyona-upgrade-all/build/lyona-upgrade-all
[[ -x $bin ]] || {
	printf 'SKIP: lyona-upgrade-all is not built (run make lyona-upgrade-all)\n'
	exit 77
}

log=$work/log
out=$work/out
fake=$work/fake
mkdir -p "$fake" "$work/home"

# A fresh set of fake tools and config for each case.
reset() {
	rm -rf "$fake" "$work/xdg" "$log" "$out"
	mkdir -p "$fake" "$work/xdg/lyona"
	: >"$log"
	# sudo records itself, then runs the command with the fake PATH.
	tool sudo 'case $1 in -v) exit 0 ;; esac; exec "$@"'
}

# tool NAME [BODY]: a fake that logs "NAME ARGS" and then runs BODY.
tool() {
	{
		printf '#!/bin/sh\n'
		printf 'printf "%%s\\n" "${0##*/}${*:+ $*}" >>"%s"\n' "$log"
		printf '%s\n' "${2:-}"
	} >"$fake/$1"
	chmod +x "$fake/$1"
}

config() {
	cat >"$work/xdg/lyona/upgrade-all.toml"
}

# run ARGS...: the program, in a clean environment; sets $status.
run() {
	status=0
	/usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
		"$bin" --no-ask-retry --notify-end never "$@" </dev/null >"$out" 2>&1 || status=$?
}

expect_status() {
	[[ $status -eq $1 ]] && return 0
	printf '%s: expected exit %s, got %s\n' "$test_name" "$1" "$status" >&2
	lyona_show_file "$out"
	exit 1
}

# expect_log LINE...: the log is exactly these lines, in order.
expect_log() {
	local expected
	expected=$(printf '%s\n' "$@")
	[[ $(cat "$log") == "$expected" ]] && return 0
	printf '%s: commands differ\n  expected:\n%s\n  actual:\n%s\n' "$test_name" \
		"$(printf '%s\n' "$@" | sed 's/^/    /')" "$(sed 's/^/    /' "$log")" >&2
	lyona_show_file "$out"
	exit 1
}

check_json() {
	tool lyona-update "case \$1 in check) printf '%s\\n' '$1' ;; esac"
}

# ── The step list (D-37 decision 10) ─────────────────────────────────────

reset
run --list-steps
expect_status 0
fixture=$repo/tests/fixtures/topgrade-18.0.0-steps.txt
cut -f1 "$out" | grep -vx lyona >"$work/listed"
diff -u "$fixture" "$work/listed" >"$work/diff" ||
	fail "the step list differs from Topgrade 18.0.0's: $(cat "$work/diff")"
grep -Eqv $'^[a-z0-9_]+\t(implemented|planned|left-out)\t.+$' "$out" &&
	fail "a --list-steps line is malformed: $(grep -Ev $'^[a-z0-9_]+\t(implemented|planned|left-out)\t.+$' "$out" | awk 'NR == 1')"
for name in lyona system self_update custom_commands; do
	assert_matches "$out" "^$name"$'\t'"implemented"$'\t'
done
grep -E $'\tplanned\t' "$out" | grep -Ev $'\t#56[4-8]$' &&
	fail 'a planned step names no phase issue (#564-#568)'
# A newer Topgrade on this machine: every step it lists must be in the list.
if command -v topgrade >/dev/null 2>&1; then
	topgrade --help 2>/dev/null |
		sed -n 's/^ *\[possible values: \(.*\)\]$/\1/p' | awk 'NR == 1' | tr ',' '\n' | tr -d ' ' |
		awk 'NF' >"$work/installed-steps"
	if [[ -s $work/installed-steps ]]; then
		while read -r name; do
			grep -q "^$name"$'\t' "$out" ||
				fail "the installed Topgrade has a step not in the list: $name (add it to src/catalog.cpp)"
		done <"$work/installed-steps"
	fi
fi

# Unknown, planned and left-out names.
reset
run --only nope
expect_status 2
assert_contains "$out" 'no step called nope'
reset
run --only emacs
expect_status 0
assert_contains "$out" 'emacs is not written yet (#565)'
assert_contains "$out" 'Nothing to run'
reset
run --only winget
expect_status 0
assert_contains "$out" 'winget is left out: it runs only on Windows'

# ── system ───────────────────────────────────────────────────────────────

# Missing: no pacman, not an Arch system.
reset
run --only system --show-skipped
expect_status 0
assert_contains "$out" 'System update: skipped: pacman is not installed'
expect_log

# pacman alone: sudo pacman -Syu; -y adds --noconfirm, -c cleans.
reset
tool pacman
run --only system
expect_status 0
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"
reset
tool pacman
run --only system -y -c
expect_status 0
expect_log "sudo $fake/pacman -Syu --noconfirm" "pacman -Syu --noconfirm" \
	"sudo $fake/pacman -Sc --noconfirm" "pacman -Sc --noconfirm"

# yay: news first, then the upgrade as the user (yay asks for sudo itself);
# yay_arguments are passed.
reset
tool pacman
tool yay
config <<'EOF'
[linux]
yay_arguments = "--nodevel --batchinstall"
EOF
run --only system
expect_status 0
expect_log "yay -Pw" "yay -Syu --nodevel --batchinstall"

# show_arch_news = false drops the news.
reset
tool pacman
tool yay
printf '[linux]\nshow_arch_news = false\n' | config
run --only system
expect_log "yay -Syu"

# The autodetect order: paru before yay; only one helper runs.
reset
tool pacman
tool yay
tool paru
run --only system -y
expect_log "paru -Pw" "paru -Syu --noconfirm"

# The order goes on: pikaur, then pamac, trizen, aura.
reset
tool pacman
tool pikaur
tool trizen
run --only system
expect_log "pikaur -Syu"

# arch_package_manager picks another installed helper.
reset
tool pacman
tool yay
tool paru
printf '[linux]\narch_package_manager = "yay"\nshow_arch_news = false\n' | config
run --only system
expect_log "yay -Syu"

# ...and a picked helper that is not installed fails, naming it.
reset
tool pacman
printf '[linux]\narch_package_manager = "trizen"\n' | config
run --only system
expect_status 1
assert_contains "$out" 'picks trizen, but trizen is not installed'
expect_log

# ...and "pacman" skips the helpers.
reset
tool pacman
tool yay
printf '[linux]\narch_package_manager = "pacman"\n' | config
run --only system
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"

# aura: the repository upgrade as root, then the AUR upgrade.
reset
tool pacman
tool aura
run --only system -y
expect_log "sudo $fake/aura -Syu --noconfirm" "aura -Syu --noconfirm" "aura -Au --noconfirm"

# pamac: its own command and confirmation flag.
reset
tool pacman
tool pamac
run --only system -y
expect_log "pamac upgrade --no-confirm"

# The pacdiff summary, read only.
reset
tool pacman
tool pacdiff 'echo /etc/pacman.conf.pacnew'
run --only system
expect_log "sudo $fake/pacman -Syu" "pacman -Syu" "pacdiff -o"
assert_contains "$out" '/etc/pacman.conf.pacnew'

# Pi-hole: skipped without it; sudo pihole -up with it.
reset
tool pacman
run --only system --show-skipped
assert_contains "$out" 'Pi-hole: skipped: pihole is not installed'
reset
tool pacman
tool pihole
run --only system
expect_log "sudo $fake/pacman -Syu" "pacman -Syu" "sudo pihole -up" "pihole -up"

# A dry run prints the upgrade and runs only what reads.
reset
tool pacman
tool yay
run --only system -n
expect_status 0
expect_log "yay -Pw"
assert_contains "$out" "would run: $fake/yay -Syu"
reset
tool pacman
run --only system -n
expect_log
assert_contains "$out" "would run: sudo $fake/pacman -Syu"

# ── lyona ────────────────────────────────────────────────────────────────

reset
run --only lyona --show-skipped
expect_status 0
assert_contains "$out" 'Lyona: skipped: lyona-update is not installed'
expect_log

# behind: check, then apply; -y passes --yes.
reset
check_json '{"state":"behind","message":"","channel":"stable"}'
run --only lyona
expect_status 0
expect_log "lyona-update check --json" "lyona-update apply"
reset
check_json '{"state":"behind","message":"","channel":"stable"}'
run --only lyona -y
expect_log "lyona-update check --json" "lyona-update apply --yes"

# -n still runs the check, and apply --dry-run (it only shows the plan).
reset
check_json '{"state":"behind","message":"","channel":"stable"}'
run --only lyona -n
expect_status 0
expect_log "lyona-update check --json" "lyona-update apply --dry-run"

# Every other state skips apply and shows why.
for case in 'current:0:OK (Lyona is up to date' \
	'ahead:0:OK (a development checkout' \
	'downgrade-offered:0:OK (the release is older' \
	'offline:0:skipped: the release server could not be reached (no route)' \
	'unknown:0:skipped: the installed Lyona could not be identified' \
	'unavailable:0:skipped: the installed Lyona could not be identified'; do
	state=${case%%:*}
	rest=${case#*:}
	text=${rest#*:}
	reset
	message=
	[[ $state != offline ]] || message='no route'
	check_json "{\"state\":\"$state\",\"message\":\"$message\",\"channel\":\"stable\"}"
	run --only lyona --show-skipped
	expect_status "${rest%%:*}"
	assert_contains "$out" "Lyona: $text"
	expect_log "lyona-update check --json"
done

# A failed check fails the step.
reset
tool lyona-update 'exit 3'
run --only lyona
expect_status 1
assert_contains "$out" 'Lyona: FAILED (lyona-update check failed)'

# lyona runs before system, and --disable lyona drops it.
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run
expect_log "lyona-update check --json" "lyona-update apply" "sudo $fake/pacman -Syu" "pacman -Syu"
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run --disable lyona
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"
assert_not_contains "$out" 'Lyona'

# self_update: covered by lyona.
reset
run --only self_update --show-skipped
assert_contains "$out" 'the lyona step updates it'

# ── custom commands ──────────────────────────────────────────────────────

reset
tool one
tool two
tool before
tool after
config <<'EOF'
[pre_commands]
"Before" = "before x"
[commands]
"B second" = "two $GREETING"
"A first" = "one"
[post_commands]
"After" = "after"
EOF
run --env GREETING=hello
expect_status 0
expect_log "before x" "one" "two hello" "after"
assert_contains "$out" 'A first: OK'
reset
tool one
tool two
printf '[commands]\n"A first" = "one"\n"B second" = "two"\n' | config
run --custom-commands 'B second'
expect_log "two"
run --custom-commands nope
expect_status 2
assert_contains "$out" 'no [commands] entry called nope'

# ── the core: failures, retry, ignore, Ctrl-C ────────────────────────────

# A failure is reported, the next step still runs, and the run fails.
reset
tool broken 'exit 4'
tool fine
printf '[commands]\n"A broken" = "broken"\n"B fine" = "fine"\n' | config
run
expect_status 1
expect_log "broken" "fine"
assert_contains "$out" 'A broken: FAILED (/bin/sh -c broken exited with 4)'
assert_contains "$out" 'B fine: OK'

# ignore_failures keeps it out of the exit status.
reset
tool broken 'exit 4'
printf '[misc]\nignore_failures = ["custom_commands"]\n[commands]\n"A broken" = "broken"\n' | config
run
expect_status 0
assert_contains "$out" 'ignored (misc.ignore_failures)'

# --auto-retry: fails once, then works.
reset
tool flaky "[ -e '$work/flaky' ] && exit 0; : >'$work/flaky'; exit 1"
printf '[commands]\n"Flaky" = "flaky"\n' | config
run --auto-retry 2
expect_status 0
expect_log "flaky" "flaky"
rm -f "$work/flaky"

# Ctrl-C during a step: with nobody to ask, the run stops (exit 130) and the
# later steps do not run.
reset
tool interrupted 'kill -INT $PPID 2>/dev/null; kill -INT $$'
tool later
printf '[commands]\n"A interrupted" = "interrupted"\n"B later" = "later"\n' | config
run
expect_status 130
expect_log "interrupted"
assert_contains "$out" 'stopped by Ctrl-C'
assert_contains "$out" 'Stopped before the remaining steps.'

# pre_sudo asks for the password first.
reset
tool pacman
printf '[misc]\npre_sudo = true\n' | config
run --only system
expect_log "sudo -v" "sudo $fake/pacman -Syu" "pacman -Syu"

# -y with steps: yes only for those.
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run -y system --show-skipped
expect_log "lyona-update check --json" "lyona-update apply" \
	"sudo $fake/pacman -Syu --noconfirm" "pacman -Syu --noconfirm"

# misc.first / misc.last reorder.
reset
tool pacman
tool one
check_json '{"state":"behind","message":"","channel":"stable"}'
printf '[misc]\nfirst = ["custom_commands"]\nlast = ["lyona"]\n[commands]\n"One" = "one"\n' | config
run
expect_log "one" "sudo $fake/pacman -Syu" "pacman -Syu" "lyona-update check --json" "lyona-update apply"

# ── config ───────────────────────────────────────────────────────────────

# A wrong type and a syntax error name the file.
reset
printf '[misc]\nauto_retry = "two"\n' | config
run --only system
expect_status 2
assert_contains "$out" 'upgrade-all.toml: misc.auto_retry must be a whole number'
reset
printf '[misc\n' | config
run --only system
expect_status 2
assert_matches "$out" 'upgrade-all\.toml:1:'

# upgrade-all.d/ first, then [include], then the file; tables merge.
reset
tool pacman
tool yay
tool paru
mkdir -p "$work/xdg/lyona/upgrade-all.d"
printf '[linux]\narch_package_manager = "paru"\nshow_arch_news = false\n' >"$work/xdg/lyona/upgrade-all.d/10-base.toml"
printf '[linux]\nyay_arguments = "--included"\n' >"$work/extra.toml"
printf '[include]\npaths = ["%s"]\n[linux]\narch_package_manager = "yay"\n' "$work/extra.toml" | config
run --only system
expect_log "yay -Syu --included"

# Topgrade's keys a later phase reads are accepted now.
reset
tool pacman
printf '[git]\nrepos = ["~/src/*/"]\n[vim]\nforce_plug_update = true\n' | config
run --only system
expect_status 0

# The import from Topgrade (D-37 decision 6): not offered without a terminal,
# and nothing is written.
reset
tool pacman
printf '[misc]\nassume_yes = true\n' >"$work/xdg/topgrade.toml"
cp "$work/xdg/topgrade.toml" "$work/topgrade.before"
rm -f "$work/xdg/lyona/upgrade-all.toml"
run --only system
assert_contains "$out" 'run lyona-upgrade-all in a terminal once to import them'
assert_no_file "$work/xdg/lyona/upgrade-all.toml"

# On a terminal: yes copies it, Topgrade's file is unchanged, and it is asked
# once; no writes a file that records the answer.
if [[ -x /usr/bin/script ]]; then
	for answer in y n; do
		reset
		tool pacman
		cp "$work/topgrade.before" "$work/xdg/topgrade.toml"
		rm -f "$work/xdg/lyona/upgrade-all.toml"
		printf '%s\n' "$answer" | /usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
			TERM=dumb /usr/bin/script -qec "$bin --no-ask-retry --notify-end never --only system" /dev/null >"$out" 2>&1 ||
			fail "the import run failed: $(cat "$out")"
		cmp -s "$work/topgrade.before" "$work/xdg/topgrade.toml" || fail "Topgrade's file was changed"
		assert_file "$work/xdg/lyona/upgrade-all.toml"
		if [[ $answer == y ]]; then
			assert_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
			# Imported assume_yes applies.
			assert_contains "$log" "pacman -Syu --noconfirm"
		else
			assert_contains "$work/xdg/lyona/upgrade-all.toml" 'were not imported (asked once)'
			assert_not_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
		fi
		: >"$log"
		printf '' | /usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
			TERM=dumb /usr/bin/script -qec "$bin --no-ask-retry --notify-end never --only system" /dev/null >"$out" 2>&1 || true
		assert_not_contains "$out" 'Import Topgrade'
	done
else
	printf 'note: script(1) is missing; the terminal import cases were not run\n'
fi

# --config-reference lists the keys this version reads.
reset
run --config-reference
expect_status 0
for key in arch_package_manager sudo_loop ignore_failures notify_end '[commands]'; do
	assert_contains "$out" "$key"
done

# ── packaging: its own targets, not the default install ─────────────────

grep -A40 '^INSTALL_COMMANDS = ' "$repo/Makefile" | sed '/^$/q' >"$work/install-commands"
assert_not_contains "$work/install-commands" 'lyona-upgrade-all'
make -s -C "$repo" install-upgrade-all DESTDIR="$work/dest" PREFIX=/usr >"$work/make.log" 2>&1 ||
	fail "make install-upgrade-all failed: $(cat "$work/make.log")"
assert_executable "$work/dest/usr/bin/lyona-upgrade-all"
assert_file "$work/dest/usr/share/man/man1/lyona-upgrade-all.1"
assert_not_contains "$work/dest/usr/share/man/man1/lyona-upgrade-all.1" 'VERSION'
make -s -C "$repo" uninstall-upgrade-all DESTDIR="$work/dest" PREFIX=/usr >"$work/make.log" 2>&1 ||
	fail "make uninstall-upgrade-all failed: $(cat "$work/make.log")"
assert_no_file "$work/dest/usr/bin/lyona-upgrade-all"
assert_no_file "$work/dest/usr/share/man/man1/lyona-upgrade-all.1"

printf 'PASS: lyona-upgrade-all\n'
