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
# The program refuses to run as root without asking, and the cases need a
# user whose sudo is the fake one: CI runs the suite as nobody.
if [[ $(id -u) -eq 0 ]]; then
	printf 'SKIP: run this test as an unprivileged user (lyona-upgrade-all refuses root)\n'
	exit 77
fi

# shellcheck source=tests/lib-upgrade-all.sh
. "$tests_dir/lib-upgrade-all.sh"

# ── The step list (D-37 decision 10) ─────────────────────────────────────

reset
run --list-steps
expect_status 0
fixture=$repo/tests/fixtures/topgrade-18.0.0-steps.txt
cut -f1 "$out" | grep -vx lyona >"$work/listed"
diff -u "$fixture" "$work/listed" >"$work/diff" ||
	fail "the step list differs from Topgrade 18.0.0's: $(cat "$work/diff")"
grep -Eqv $'^[a-z0-9_]+\t(available|planned|left-out)\t.+$' "$out" &&
	fail "a --list-steps line is malformed: $(grep -Ev $'^[a-z0-9_]+\t(available|planned|left-out)\t.+$' "$out" | awk 'NR == 1')"
for name in lyona system self_update custom_commands; do
	assert_matches "$out" "^$name"$'\t'"available"$'\t'
done
# What a step updates, not the phase it was written in (#582).
assert_contains "$out" $'skills\tavailable\tSkills'
# A name covering several steps lists all their titles.
assert_contains "$out" $'system\tavailable\tSystem update, Pi-hole'
assert_contains "$out" $'custom_commands\tavailable\tYour own commands ([commands])'
grep -q 'phase 3\|#56[4-9]' "$out" && fail "--list-steps shows internal phase names: $(grep -m1 'phase 3\|#56[4-9]' "$out")"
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
run --only winget
expect_status 0
assert_contains "$out" 'winget is left out: it runs only on Windows'
assert_contains "$out" 'Nothing to run'
# Each reason reads after "it".
reset
run --only tailscale,app_man,jetbrains_toolbox,zed,sera
expect_status 0
assert_contains "$out" 'tailscale is left out: it is not run by Topgrade 18 on Linux'
assert_contains "$out" 'app_man is left out: it is deprecated in Topgrade 18'
assert_contains "$out" 'jetbrains_toolbox is left out: it is the Toolbox App, which updates itself'
assert_contains "$out" 'zed is left out: it updates itself, or through the package manager'
assert_contains "$out" 'sera is left out: it could not be identified'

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

# The news check never stops the upgrade, whatever it exits with.
reset
tool pacman
tool paru 'case $1 in -Pw) exit 1 ;; esac'
run --only system
expect_status 0
expect_log "paru -Pw" "paru -Syu"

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

# -c with aura cleans pacman's cache, as root, after both upgrades.
reset
tool pacman
tool aura
run --only system -c
expect_log "sudo $fake/aura -Syu" "aura -Syu" "aura -Au" "sudo $fake/pacman -Sc" "pacman -Sc"

# Shelly (#594): autodetect's last choice, so any AUR helper still wins; news,
# sync, then upgrade all with shelly_arguments and -y's --no-confirm.
reset
tool pacman
tool shelly
run --only system
expect_log "shelly news" "shelly sync" "shelly upgrade all"
reset
tool pacman
tool shelly
tool aura
run --only system
expect_log "sudo $fake/aura -Syu" "aura -Syu" "aura -Au"
# A dry run does not run shelly news: it may mark the news read.
reset
tool pacman
tool shelly
run -n --only system
expect_status 0
[[ ! -s $log ]] || fail "a dry run ran Shelly: $(cat "$log")"
assert_contains "$out" "would run: $fake/shelly news"
reset
tool pacman
tool shelly
printf '[linux]\narch_package_manager = "shelly"\nshelly_arguments = "--no-appimage"\n' | config
run --only system -y
expect_status 0
expect_log "shelly news" "shelly sync" "shelly upgrade all --no-appimage --no-confirm"
reset
tool pacman
printf '[linux]\narch_package_manager = "shelly"\n' | config
run --only system
expect_status 1
assert_contains "$out" 'linux.arch_package_manager picks shelly, but shelly is not installed'

# garuda-update first, and -y reaches it.
reset
tool pacman
tool yay
tool garuda-update
run --only system -y
expect_log "garuda-update --noconfirm"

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

# Pi-hole: skipped without it; sudo pihole -up with it, found in the root path (#580).
reset
tool pacman
run --only system --show-skipped
assert_contains "$out" 'Pi-hole: skipped: pihole is not installed'
reset
tool pacman
tool pihole
run --only system
expect_log "sudo $fake/pacman -Syu" "pacman -Syu" "sudo $fake/pihole -up" "pihole -up"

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
assert_contains "$out" "would run: $fake/sudo $fake/pacman -Syu"

# ── lyona ────────────────────────────────────────────────────────────────

reset
run --only lyona --show-skipped
expect_status 0
assert_contains "$out" 'Lyona: skipped: lyona-update is not installed'
expect_log

# behind: says so and asks before apply, which asks only once it has downloaded
# and built the release (#641). -y does not ask.
behind='{"state":"behind","message":"","channel":"stable","devScripts":null,"installed":{"version":"2026.12.0","commit":"a"},"available":{"version":"2027.01.0","commit":"b"}}'
available='Lyona 2027.01.0 is available (installed: 2026.12.0)'
reset
check_json "$behind"
run --only lyona -y
expect_status 0
expect_log "lyona-update check --json" "lyona-update apply --yes"
assert_contains "$out" "$available"
assert_not_contains "$out" '[s]kip'

# -n still runs the check; apply is only printed (its own --dry-run downloads
# and builds, and touches the update status).
reset
check_json "$behind"
run --only lyona -n
expect_status 0
expect_log "lyona-update check --json"
assert_contains "$out" "$available"
assert_contains "$out" "would run: $fake/lyona-update apply --version 2027.01.0 --yes"
assert_not_contains "$out" '[s]kip'

# Without a terminal nobody can be asked: not updated, and the summary says so.
reset
check_json "$behind"
run --only lyona
expect_status 0
expect_log "lyona-update check --json"
assert_contains "$out" "Lyona: skipped: $available; no terminal to ask in. Install it with: lyona-update apply"

# On one: u updates, to the version that was shown; s, Enter alone and the end
# of the input skip it, which is no failure, and the next step runs.
answer() { # ANSWER (as printf reads it)
	status=0
	# shellcheck disable=SC2059 # the answer is the format, for its \n
	printf "$1" | /usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
		SHELL=/bin/sh TERM=dumb /usr/bin/script -qec "$bin --notify-end never --only lyona,system" /dev/null >"$out" 2>&1 || status=$?
}
if [[ -x /usr/bin/script ]]; then
	for reply in 'u\n' 'x\nU\n'; do
		reset
		tool pacman
		check_json "$behind"
		answer "$reply"
		expect_status 0
		assert_contains "$out" "$available"
		expect_log "lyona-update check --json" "lyona-update apply --version 2027.01.0 --yes" \
			"sudo $fake/pacman -Syu" "pacman -Syu"
		assert_contains "$out" 'Lyona: OK'
	done
	for reply in 's\n' '\n' ''; do
		reset
		tool pacman
		check_json "$behind"
		answer "$reply"
		expect_status 0
		expect_log "lyona-update check --json" "sudo $fake/pacman -Syu" "pacman -Syu"
		assert_contains "$out" "Lyona: skipped: you chose not to update; $available"
		assert_not_contains "$out" 'FAILED'
	done
	# Ctrl-C at the question stops the run, and sudo forgets the password it was
	# given at the start; the same at the question after a failed step. Typed once
	# the question is there. And after part of an answer that Ctrl-D, not Enter,
	# has sent.
	key='\x03'
	interrupt() { # QUESTION ARGS...
		status=0
		/usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" TERM=dumb KEY="$key" \
			/usr/bin/python3 - "$out" "$@" <<'PY' || status=$?
import os, pty, select, signal, sys, time
out, question, *argv = sys.argv[1:]
pid, terminal = pty.fork()
if pid == 0:
    # Ignored when the tests run in the background, as in CI, and the program
    # leaves it so. At a terminal it is not.
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    os.execv(argv[0], argv)
shown, asked, status, deadline = b"", False, None, time.time() + 20
while status is None and time.time() < deadline:
    if select.select([terminal], [], [], 0.05)[0]:
        try:
            shown += os.read(terminal, 4096)
        except OSError:
            pass
    if not asked and question.encode() in shown:
        asked = True
        # One after the other: Ctrl-C drops what was typed and not read yet.
        for key in os.environ["KEY"].split("|"):
            os.write(terminal, key.encode().decode("unicode_escape").encode())
            time.sleep(0.3)
    ended, code = os.waitpid(pid, os.WNOHANG)
    if ended:
        status = code
while select.select([terminal], [], [], 0)[0]:
    try:
        shown += os.read(terminal, 4096)
    except OSError:
        break
open(out, "wb").write(shown)
if status is None:
    os.kill(pid, 9)
    sys.exit("still running")
sys.exit(f"ended by signal {os.WTERMSIG(status)}" if os.WIFSIGNALED(status) else os.WEXITSTATUS(status))
PY
	}
	for case in lyona system partial; do
		reset
		printf '[misc]\npre_sudo = true\n' | config
		check_json "$behind"
		question='[s]kip it? [s]'
		only=lyona,system key='\x03'
		tool pacman
		if [[ $case == system ]]; then
			tool pacman 'exit 1'
			question='or [q]uit? [c]' only=system,mandb
		elif [[ $case == partial ]]; then
			key='u\x04|\x03'
		fi
		interrupt "$question" "$bin" --notify-end never --only "$only"
		expect_status 130
		assert_contains "$out" 'FAILED (stopped by Ctrl-C)'
		assert_contains "$out" 'Stopped before the remaining steps.'
		[[ $(tail -n 1 "$sudo_log") == 'sudo -k' ]] || fail "Ctrl-C at $case's question left sudo's password: $(cat "$sudo_log")"
		if grep -Fq 'lyona-update apply' "$log"; then fail 'Ctrl-C at the question started the update'; fi
	done
	# Part of an answer and the end of the input: it counts.
	reset
	tool pacman
	check_json "$behind"
	key='u\x04|\x04'
	interrupt '[s]kip it? [s]' "$bin" --notify-end never --only lyona,system
	expect_status 0
	assert_contains "$out" 'Lyona: OK'
	# After Ctrl-D, the end of the input, a later question takes its default at
	# once, as nothing more can be answered.
	reset
	tool pacman 'exit 1'
	check_json "$behind"
	key='\x04'
	interrupt '[s]kip it? [s]' "$bin" --notify-end never --only lyona,system
	expect_status 1
	assert_contains "$out" "Lyona: skipped: you chose not to update; $available"
	assert_contains "$out" 'or [q]uit? [c]'
	assert_contains "$out" '== Summary =='
	# Nothing to update: nothing to ask.
	reset
	tool pacman
	check_json '{"state":"current","message":"","channel":"stable"}'
	answer ''
	assert_not_contains "$out" '[s]kip'
	# A check that gives no versions still asks, and lets apply find its own.
	reset
	tool pacman
	check_json '{"state":"behind","message":"","channel":"stable"}'
	answer 'u\n'
	assert_contains "$out" 'Lyona has an update'
	grep -Fxq 'lyona-update apply --yes' "$log" || fail "without a version, the log is: $(cat "$log")"
else
	printf 'SKIP: script (util-linux) is unavailable\n'
fi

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
# With what lyona-update said (#582).
reset
tool lyona-update 'echo "lyona-update: cannot reach the update server" >&2; exit 3'
run --only lyona
expect_status 1
assert_contains "$out" 'Lyona: FAILED (lyona-update check failed: lyona-update: cannot reach the update server)'
# A long line is cut to 200 bytes, never inside a UTF-8 character.
reset
long=$(printf 'a%.0s' $(seq 196))é$(printf 'b%.0s' $(seq 20))
tool lyona-update "echo '$long' >&2; exit 3"
run --only lyona
expect_status 1
assert_contains "$out" "lyona-update check failed: $(printf 'a%.0s' $(seq 196))...)"
iconv -f UTF-8 -t UTF-8 "$out" >/dev/null || fail "the shortened line is not valid UTF-8"
# -vv shows what a check said on standard error, also when it passed.
reset
tool lyona-update 'echo "lyona-update: using a cached release list" >&2; echo "{\"state\":\"current\",\"message\":\"\",\"channel\":\"stable\"}"'
run --only lyona -vv
expect_status 0
assert_contains "$out" 'lyona-update: using a cached release list'
run --only lyona
assert_not_contains "$out" 'using a cached release list'

# lyona runs before system, and --disable lyona drops it.
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run -y lyona
expect_log "lyona-update check --json" "lyona-update apply --yes" "sudo $fake/pacman -Syu" "pacman -Syu"
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run --disable lyona
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"
assert_not_contains "$out" 'Lyona'

# self_update: covered by lyona.
reset
run --only self_update --show-skipped
assert_contains "$out" "lyona-upgrade-all is part of Lyona: the lyona step's update installs it"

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

# --custom-commands wins over the file's `only`; with a --only that leaves
# custom_commands out, it is an error before anything runs.
reset
tool pacman
tool one
printf '[misc]\nonly = ["system"]\n[commands]\n"One" = "one"\n' | config
run --custom-commands One
expect_status 0
expect_log "one"
run --only system --custom-commands One
expect_status 2
assert_contains "$out" 'but --only leaves out custom_commands'
expect_log "one"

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

# ...and when the command catches Ctrl-C and exits 0, the run still stops.
reset
tool caught 'kill -INT $PPID 2>/dev/null; exit 0'
tool later
printf '[commands]\n"A caught" = "caught"\n"B later" = "later"\n' | config
run
expect_status 130
expect_log "caught"

# An exit status of 130 without Ctrl-C is an ordinary failure.
reset
tool exits130 'exit 130'
tool later
printf '[commands]\n"A exits130" = "exits130"\n"B later" = "later"\n' | config
run
expect_status 1
expect_log "exits130" "later"

# pre_sudo asks for the password first.
reset
tool pacman
printf '[misc]\npre_sudo = true\n' | config
run --only system
expect_log "sudo -v" "sudo $fake/pacman -Syu" "pacman -Syu"

# sudo -k after the last step (#581): unless sudo had a password cached before
# the run, whatever gave it one; never in a dry run, or for doas.
expect_sudo_log() {
	local expected actual
	expected=$(printf '%s\n' "$@")
	actual=$(cat "$sudo_log" 2>/dev/null || :)
	[[ $actual == "$expected" ]] && return 0
	printf '%s: sudo checks differ\n  expected:\n%s\n  actual:\n%s\n' "$test_name" "$expected" "$actual" >&2
	exit 1
}
reset
tool pacman
run --only system
expect_status 0
expect_sudo_log "sudo -N -n -v" "sudo -k"
# A password cached before the run stays cached.
reset
tool pacman
: >"$work/sudo-cached"
run --only system
expect_sudo_log "sudo -N -n -v"
# A failed root step still forgets it.
reset
tool pacman 'exit 1'
run --only system
expect_status 1
expect_sudo_log "sudo -N -n -v" "sudo -k"
# A tool that runs sudo itself (an AUR helper, a custom command): the run
# never adds sudo, and still forgets the password it cached.
reset
tool pacman
tool paru
printf '[linux]\nshow_arch_news = false\n' | config
run --only system
expect_status 0
expect_log "paru -Syu"
expect_sudo_log "sudo -N -n -v" "sudo -k"
reset
tool later
printf '[commands]\n"B later" = "later"\n' | config
run
expect_sudo_log "sudo -N -n -v" "sudo -k"
# A dry run never checks.
reset
tool pacman
run --only system --dry-run
expect_sudo_log
# Options in sudo_command stay out of sudo's own checks.
reset
tool pacman
printf '[misc]\nsudo_command = "sudo -E"\n' | config
run --only system
expect_status 0
expect_sudo_log "sudo -N -n -v" "sudo -k"
# Another sudo command (doas) is left alone.
reset
tool pacman
tool doas 'exec "$@"'
printf '[misc]\nsudo_command = "doas"\n' | config
run --only system
expect_status 0
expect_sudo_log
expect_log "doas $fake/pacman -Syu" "pacman -Syu"

# Root commands come from the root path (#580: /usr/local/sbin,
# /usr/local/bin and /usr/bin; $fake and $sysbin here), never from a folder
# on the user's PATH, which the user can write. The user's own copy of a tool
# is passed over for the root path's; a tool only the user has is not run as
# root at all; and the user's own sudo is never the one used.
userbin=$work/userbin
mkdir -p "$userbin"
reset
tool pacman
tool_in "$userbin" pacman 'echo "user pacman ran" >&2'
extra_env=(PATH="$userbin:$fake:$sysbin")
run --only system
expect_status 0
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"
assert_not_contains "$out" 'user pacman ran'
reset
rm -f "$fake/pacman"
tool_in "$userbin" pacman
extra_env=(PATH="$userbin:$fake:$sysbin")
run --only system
expect_status 1
assert_contains "$out" "pacman is not in $fake:$sysbin, where commands run as root are looked up; not run"
expect_log
reset
tool pacman
tool_in "$userbin" sudo 'echo "user sudo ran" >&2'
extra_env=(PATH="$userbin:$fake:$sysbin")
run --only system
expect_status 0
expect_log "sudo $fake/pacman -Syu" "pacman -Syu"
assert_not_contains "$out" 'user sudo ran'
# A sudo_command named without a path and found only on the user's PATH is
# not run either: not with the password up front, and not for a step.
reset
tool pacman
tool_in "$userbin" doas 'echo "user doas ran" >&2'
printf '[misc]\nsudo_command = "doas"\npre_sudo = true\n' | config
extra_env=(PATH="$userbin:$fake:$sysbin")
run --only system
expect_status 1
assert_contains "$out" "doas is not in $fake:$sysbin, where commands run as root are looked up"
assert_not_contains "$out" 'user doas ran'
reset
tool pacman
tool_in "$userbin" doas 'echo "user doas ran" >&2'
printf '[misc]\nsudo_command = "doas"\n' | config
extra_env=(PATH="$userbin:$fake:$sysbin")
run --only system
expect_status 1
assert_contains "$out" "doas is not in $fake:$sysbin, where commands run as root are looked up; not run"
assert_not_contains "$out" 'user doas ran'
rm -rf "$userbin"
# --env PATH= is an empty PATH, the starting folder: replaced as well.
reset
printf '[commands]\npath = "printf %%s \\"$PATH\\" >%s"\n' "$work/custom.path" | config
run --only custom_commands --env PATH=
expect_status 0
assert_equals /dev/null "$(cat "$work/custom.path")" '--env PATH= leaves no empty PATH'
extra_env=()

# -y with steps: yes only for those.
reset
tool pacman
check_json '{"state":"behind","message":"","channel":"stable"}'
run -y system --show-skipped
expect_log "lyona-update check --json" \
	"sudo $fake/pacman -Syu --noconfirm" "pacman -Syu --noconfirm"

# misc.first / misc.last reorder.
reset
tool pacman
tool one
check_json '{"state":"behind","message":"","channel":"stable"}'
printf '[misc]\nfirst = ["custom_commands"]\nlast = ["lyona"]\n[commands]\n"One" = "one"\n' | config
run -y lyona
expect_log "one" "sudo $fake/pacman -Syu" "pacman -Syu" "lyona-update check --json" "lyona-update apply --yes"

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

# A wrong value in an included file names that file.
reset
printf '[misc]\nauto_retry = "two"\n' >"$work/bad.toml"
printf '[include]\npaths = ["%s"]\n' "$work/bad.toml" | config
run --only system
expect_status 2
assert_contains "$out" "$work/bad.toml: misc.auto_retry must be a whole number"

# Includes are capped in total (64 files), repeats included.
reset
printf '[misc]\n' >"$work/small.toml"
{
	printf '[include]\npaths = ['
	for _ in $(seq 70); do printf '"%s", ' "$work/small.toml"; done
	printf ']\n'
} | config
run --only system
expect_status 2
assert_contains "$out" 'reads more than 64 files in all'

# A settings folder that cannot be read stops the run, rather than running
# without the user's settings.
reset
tool pacman
mkdir -p "$work/xdg/lyona/upgrade-all.d"
printf '[misc]\ndisable = ["system"]\n' >"$work/xdg/lyona/upgrade-all.d/10.toml"
chmod 000 "$work/xdg/lyona/upgrade-all.d"
run --only system
chmod 700 "$work/xdg/lyona/upgrade-all.d"
expect_status 2
assert_contains "$out" "cannot read $work/xdg/lyona/upgrade-all.d"
expect_log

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
# script(1) starts $SHELL, else the account's login shell: nologin for CI's
# nobody. Hence SHELL=/bin/sh, as the other script(1) tests set it.
import_run() {
	printf '%s\n' "$1" | /usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
		SHELL=/bin/sh TERM=dumb /usr/bin/script -qec "$bin --no-ask-retry --notify-end never --only system" /dev/null >"$out" 2>&1
}
if [[ -x /usr/bin/script ]]; then
	for answer in y n; do
		reset
		tool pacman
		cp "$work/topgrade.before" "$work/xdg/topgrade.toml"
		rm -f "$work/xdg/lyona/upgrade-all.toml"
		printf '%s\n' "$answer" | /usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
			SHELL=/bin/sh TERM=dumb /usr/bin/script -qec "$bin --no-ask-retry --notify-end never --only system" /dev/null >"$out" 2>&1 ||
			fail "the import run failed: $(cat "$out")"
		cmp -s "$work/topgrade.before" "$work/xdg/topgrade.toml" || fail "Topgrade's file was changed"
		assert_file "$work/xdg/lyona/upgrade-all.toml"
		assert_equals 600 "$(stat -c %a "$work/xdg/lyona/upgrade-all.toml")" 'the imported file is private'
		if [[ $answer == y ]]; then
			assert_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
			# Imported assume_yes applies.
			assert_contains "$log" "pacman -Syu --noconfirm"
		else
			assert_contains "$work/xdg/lyona/upgrade-all.toml" 'were not imported (asked once)'
			assert_not_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
		fi
		: >"$log"
		printf '' | /usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" \
			SHELL=/bin/sh TERM=dumb /usr/bin/script -qec "$bin --no-ask-retry --notify-end never --only system" /dev/null >"$out" 2>&1 || true
		assert_not_contains "$out" 'Import Topgrade'
	done

	# An empty Topgrade file imports, and the defaults apply.
	reset
	tool pacman
	: >"$work/xdg/topgrade.toml"
	import_run y || fail "importing an empty file failed: $(cat "$out")"
	assert_contains "$work/xdg/lyona/upgrade-all.toml" 'Imported from'
	assert_contains "$log" "pacman -Syu"

	# A relative [include] still points at Topgrade's folder after the import.
	reset
	tool pacman
	printf '[misc]\nassume_yes = true\n' >"$work/xdg/extra.toml"
	printf '[misc]\nshow_skipped = true\n' >"$work/xdg/~shared.toml"
	printf '# a comment\n[include]\npaths = ["extra.toml", "~shared.toml"]\n' >"$work/xdg/topgrade.toml"
	cp "$work/xdg/topgrade.toml" "$work/topgrade.before"
	import_run y || fail "importing a relative include failed: $(cat "$out")"
	cmp -s "$work/topgrade.before" "$work/xdg/topgrade.toml" || fail "Topgrade's file was changed"
	assert_contains "$work/xdg/lyona/upgrade-all.toml" "$work/xdg/extra.toml"
	assert_contains "$work/xdg/lyona/upgrade-all.toml" "$work/xdg/~shared.toml"
	assert_contains "$work/xdg/lyona/upgrade-all.toml" 'made absolute'
	assert_contains "$log" "pacman -Syu --noconfirm"

	# --edit-config asks first: the default file it would otherwise write
	# would stop the import from ever being offered. The editor gets the
	# imported file.
	reset
	printf '[misc]\nassume_yes = true\n' >"$work/xdg/topgrade.toml"
	rm -rf "$work/edited" && mkdir "$work/edited"
	# The stand-in editor copies the file it is given into the current folder:
	# EDITOR is split on spaces, so it names no path of the workspace.
	(cd "$work/edited" && printf 'y\n' | /usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" \
		PATH="$fake:/usr/bin" EDITOR="cp -f -t . --" \
		SHELL=/bin/sh TERM=dumb /usr/bin/script -qec "$bin --edit-config" /dev/null >"$out" 2>&1) ||
		fail "--edit-config with a Topgrade file failed: $(cat "$out")"
	assert_contains "$out" 'Import Topgrade'
	assert_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
	assert_contains "$work/edited/upgrade-all.toml" 'assume_yes = true'
	# Without a terminal it does not ask, and does not say to import later:
	# the default file it writes would stop that.
	reset
	printf '[misc]\nassume_yes = true\n' >"$work/xdg/topgrade.toml"
	/usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" EDITOR=/usr/bin/true \
		"$bin" --edit-config </dev/null >"$out" 2>&1 || fail "--edit-config without a terminal failed: $(cat "$out")"
	assert_not_contains "$out" 'Import Topgrade'
	assert_not_contains "$out" 'in a terminal once to import'
	assert_not_contains "$work/xdg/lyona/upgrade-all.toml" 'assume_yes = true'
else
	printf 'note: script(1) is missing; the terminal import cases were not run\n'
fi

# --edit-config with a bare file name creates it in the current folder.
reset
mkdir -p "$work/cwd"
(cd "$work/cwd" && /usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake" EDITOR=/usr/bin/true \
	"$bin" --config local.toml --edit-config </dev/null >"$out" 2>&1) ||
	fail "--edit-config with a bare file name failed: $(cat "$out")"
assert_file "$work/cwd/local.toml"

# --config-reference lists the keys this version reads.
reset
run --config-reference
expect_status 0
for key in arch_package_manager sudo_loop ignore_failures notify_end '[commands]'; do
	assert_contains "$out" "$key"
done
for key in shelly_arguments nix_arguments bashit_branch log_filters show_output cleanup_obsolete_extensions \
	'[flutter]' '[doom]' install_dir path_link; do
	assert_contains "$out" "$key"
done

# ── Topgrade's remaining flags (#594) ─────────────────────────────────────

reset
run -V
expect_status 0
assert_matches "$out" '^lyona-upgrade-all '
# --gen-manpage prints the shipped page, its version filled in.
reset
run --gen-manpage
expect_status 0
version=$(awk '$1 == "VERSION" && $2 == "=" { print $3; exit }' "$repo/config.mk")
sed "s/VERSION/$version/g" "$repo/lyona-upgrade-all/lyona-upgrade-all.1" >"$work/expected-man"
cmp -s "$work/expected-man" "$out" || fail "--gen-manpage differs from lyona-upgrade-all.1: $(diff "$work/expected-man" "$out" | head -5)"
# --gen-completion: bash, zsh, fish, elvish and PowerShell (Lyona installs
# the first three); their options and the step names.
for shell in bash zsh fish elvish powershell; do
	reset
	run --gen-completion "$shell"
	expect_status 0
	assert_contains "$out" 'lyona-upgrade-all'
	assert_contains "$out" 'flatpak'
	assert_contains "$out" 'gen-completion'
	assert_not_contains "$out" 'winget'
done
reset
run --gen-completion nushell
expect_status 105
reset
run --gen-completion elvish
assert_contains "$out" 'set edit:completion:arg-completer[lyona-upgrade-all] = $complete-lyona-upgrade-all~'
assert_contains "$out" "if (not (str:has-prefix \$cur '-')) {"
reset
run --gen-completion powershell
assert_contains "$out" "Register-ArgumentCompleter -Native -CommandName 'lyona-upgrade-all'"
assert_contains "$out" "elseif (\$prev -cin @('-y', '--yes') -and -not \$wordToComplete.StartsWith('-')) { \$values = \$steps }"
bash -n <("$bin" --gen-completion bash) || fail 'the bash completion does not parse'
completed=$(bash -c 'source <("$1" --gen-completion bash)
COMP_WORDS=(lyona-upgrade-all --only flat); COMP_CWORD=2; _lyona_upgrade_all; printf "%s\n" "${COMPREPLY[*]}"
COMP_WORDS=(lyona-upgrade-all --notify-end ""); COMP_CWORD=2; _lyona_upgrade_all; printf "%s\n" "${COMPREPLY[*]}"
COMP_WORDS=(lyona-upgrade-all -y --no-ask); COMP_CWORD=2; _lyona_upgrade_all; printf "%s\n" "${COMPREPLY[*]}"
COMP_WORDS=(lyona-upgrade-all -y flat); COMP_CWORD=2; _lyona_upgrade_all; printf "%s\n" "${COMPREPLY[*]}"' _ "$bin")
assert_equals $'flatpak\nalways never on_failure\n--no-ask-retry\nflatpak' "$completed" 'bash completion'
if command -v zsh >/dev/null 2>&1; then
	zsh -n <("$bin" --gen-completion zsh) || fail 'the zsh completion does not parse'
fi
if command -v fish >/dev/null 2>&1; then
	"$bin" --gen-completion fish | fish -n || fail 'the fish completion does not parse'
fi
# Elvish's editor exists only in an interactive shell: the completer itself is
# compiled and run here.
if command -v elvish >/dev/null 2>&1; then
	"$bin" --gen-completion elvish | grep -v '^set edit:' >"$work/completion.elv"
	printf '%s\n' 'complete-lyona-upgrade-all lyona-upgrade-all --notify-end "" | to-lines' >>"$work/completion.elv"
	assert_equals $'always\nnever\non_failure' "$(elvish -norc "$work/completion.elv")" 'elvish completion'
fi
if command -v pwsh >/dev/null 2>&1; then
	"$bin" --gen-completion powershell >"$work/completion.ps1"
	printf '%s\n' '$line = "lyona-upgrade-all --only fla"' \
		'(TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches.CompletionText' >>"$work/completion.ps1"
	completed=$(pwsh -NoProfile -NonInteractive -File "$work/completion.ps1")
	assert_equals 'flatpak' "$completed" 'PowerShell completion'
fi
# --log-filter, and misc.log_filters before it: debug is -v (each command
# shown), trace -vv; other levels change nothing.
reset
tool tldr
run --only tldr --log-filter 'topgrade::command=debug'
expect_status 0
assert_contains "$out" "running: $fake/tldr --update"
reset
tool tldr
run --only tldr --log-filter warn
expect_status 0
assert_not_contains "$out" 'running:'
reset
tool tldr
printf '[misc]\nlog_filters = ["info", "topgrade=debug"]\n' | config
run --only tldr
expect_status 0
assert_contains "$out" "running: $fake/tldr --update"
# --allow-root and --disable-predefined-git-repos are accepted (their effect
# is tested with root and in the shells test).
reset
run -n --allow-root --disable-predefined-git-repos --only tldr
expect_status 0
# Firmware and Flatpak right after the system update (#598), as Topgrade
# orders them, before the toolchains and the rest.
reset
tool pacman
tool fwupdmgr
tool flatpak
tool tldr
tool cargo
run -n --show-skipped
expect_status 0
order=$(grep -E '^== (System update|Firmware|Flatpak|tldr) ' "$out" | sed 's/^== \(.*\) (.*/\1/')
assert_equals $'System update\nFirmware\nFlatpak\ntldr' "$order" 'step order'
# -k (#594): reboot, power off, a shell (then the menu again) or quit; other
# keys are ignored. Through a terminal (script), with systemctl a fake.
# script(1) starts $SHELL, else the account's login shell (nologin for CI's
# nobody): SHELL=/bin/sh for it, and the program's own SHELL apart.
if script=$(command -v script); then
	for key in r p; do
		reset
		tool tldr
		tool systemctl
		{
			sleep 2
			printf 'x'
			sleep 0.5
			printf '%s' "$key"
		} |
			/usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake:$sysbin" SHELL=/bin/sh TERM=dumb \
				LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" \
				"$script" -qfec "$bin -k --only tldr --no-ask-retry --notify-end never" /dev/null >"$out" 2>&1 ||
			fail "-k with $key failed: $(cat "$out")"
		assert_contains "$out" '(R)eboot'
		case $key in
		r) assert_contains "$log" 'systemctl reboot' ;;
		p) assert_contains "$log" 'systemctl poweroff' ;;
		esac
	done
	reset
	tool tldr
	tool systemctl
	tool usershell
	{
		sleep 2
		printf 's'
		sleep 1
		printf 'q'
	} |
		/usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake:$sysbin" SHELL=/bin/sh TERM=dumb \
			LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" \
			"$script" -qfec "/usr/bin/env SHELL=$fake/usershell $bin -k --only tldr --no-ask-retry --notify-end never" \
			/dev/null >"$out" 2>&1 ||
		fail "-k with s then q failed: $(cat "$out")"
	assert_contains "$log" 'usershell'
	assert_not_contains "$log" 'systemctl'
	[[ $(grep -c '(R)eboot' "$out") == 2 ]] || fail "-k did not show the menu again after the shell: $(cat "$out")"
	# A function or arrow key is one key, not its letters: F3 (ESC O R) does
	# not reboot, F1 (ESC O P) does not power off.
	reset
	tool tldr
	tool systemctl
	{
		sleep 2
		printf '\033OR'
		sleep 0.5
		printf '\033OP'
		sleep 0.5
		printf '\033[A'
		sleep 0.5
		printf 'q'
	} |
		/usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake:$sysbin" SHELL=/bin/sh TERM=dumb \
			LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" \
			"$script" -qfec "$bin -k --only tldr --no-ask-retry --notify-end never" /dev/null >"$out" 2>&1 ||
		fail "-k with function keys then q failed: $(cat "$out")"
	assert_contains "$out" '(R)eboot'
	assert_not_contains "$log" 'systemctl'
fi

# ── packaging: in the default install since #569 ─────────────────────────

# A compiled command: never in INSTALL_COMMANDS, the scripts installed from
# source, but in INSTALL_COMMAND_NAMES, so uninstall removes it and an
# update's backup covers it. `all` and `all-root` build it.
awk '/^INSTALL_COMMANDS = /{f = 1} f {print; if ($0 !~ /\\$/) exit}' "$repo/Makefile" >"$work/install-commands"
[[ $(wc -l <"$work/install-commands") -gt 40 ]] || fail "INSTALL_COMMANDS was not read whole: $(wc -l <"$work/install-commands") lines"
assert_not_contains "$work/install-commands" 'lyona-upgrade-all'
# shellcheck disable=SC2016 # make variables, expanded by make
names=$(make -s -C "$repo" --no-print-directory --eval='print-names: ; @printf "%s\n" $(INSTALL_COMMAND_NAMES)' print-names)
grep -Fxq lyona-upgrade-all <<<"$names" || fail 'lyona-upgrade-all is not in INSTALL_COMMAND_NAMES'
for target in all all-root; do
	# make -q exits 1 when the target is not up to date.
	database=$(make -pqn -C "$repo" "$target" 2>/dev/null || :)
	grep -Eq "^$target: .*\bupgrade-all-if-headers\b" <<<"$database" ||
		fail "make $target does not build lyona-upgrade-all"
done
# install-system and uninstall, into a stage: the binary and its man page.
make -s -C "$repo" install-system DESTDIR="$work/dest" PREFIX=/usr >"$work/make.log" 2>&1 ||
	fail "make install-system failed: $(cat "$work/make.log")"
assert_executable "$work/dest/usr/bin/lyona-upgrade-all"
assert_file "$work/dest/usr/share/man/man1/lyona-upgrade-all.1"
assert_not_contains "$work/dest/usr/share/man/man1/lyona-upgrade-all.1" 'VERSION'
# Its completions (#594), as --gen-completion prints them.
completions=(bash:usr/share/bash-completion/completions/lyona-upgrade-all
	zsh:usr/share/zsh/site-functions/_lyona-upgrade-all
	fish:usr/share/fish/vendor_completions.d/lyona-upgrade-all.fish)
for entry in "${completions[@]}"; do
	"$bin" --gen-completion "${entry%%:*}" >"$work/expected-completion"
	cmp -s "$work/expected-completion" "$work/dest/${entry#*:}" ||
		fail "the installed ${entry%%:*} completion differs from --gen-completion ${entry%%:*}"
done
make -s -C "$repo" uninstall DESTDIR="$work/dest" PREFIX=/usr >"$work/make.log" 2>&1 ||
	fail "make uninstall failed: $(cat "$work/make.log")"
assert_no_file "$work/dest/usr/bin/lyona-upgrade-all"
assert_no_file "$work/dest/usr/share/man/man1/lyona-upgrade-all.1"
for entry in "${completions[@]}"; do
	assert_no_file "$work/dest/${entry#*:}"
done
# Without its headers, the rest still builds and installs; this tool is left
# out with a warning saying how to get them (an install from before #569).
make -s -C "$repo" upgrade-all-if-headers CXX=false >"$work/make.log" 2>&1 ||
	fail "a build without the headers failed: $(cat "$work/make.log")"
assert_contains "$work/make.log" 'sudo pacman -S --needed tomlplusplus cli11'
make -s -C "$repo" upgrade-all-if-headers CXX=false WITH_UPGRADE_ALL=no >"$work/make.log" 2>&1
[[ ! -s $work/make.log ]] || fail "WITH_UPGRADE_ALL=no still warned: $(cat "$work/make.log")"

printf 'PASS: lyona-upgrade-all\n'
