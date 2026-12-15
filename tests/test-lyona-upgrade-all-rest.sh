#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all phase 3e (#568): remote hosts, system services,
# firmware, security databases, AI tools and the rest, against fake tools on
# PATH. Each step has the two tests D-37 decision 7 asks for: tool missing ->
# skipped with the reason; tool present -> the expected command lines, in
# order, with the expected sudo use.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
set -euo pipefail
make_workspace

bin=$repo/lyona-upgrade-all/build/lyona-upgrade-all
[[ -x $bin ]] || {
	printf 'SKIP: lyona-upgrade-all is not built (run make lyona-upgrade-all)\n'
	exit 77
}
if [[ $(id -u) -eq 0 ]]; then
	printf 'SKIP: run this test as an unprivileged user (lyona-upgrade-all refuses root)\n'
	exit 77
fi

# shellcheck source=tests/lib-upgrade-all.sh
. "$tests_dir/lib-upgrade-all.sh"

h=$work/home
x=$work/xdg

# ── Tool missing: skipped, with the reason ───────────────────────────────

# step|title|reason
while IFS='|' read -r step title reason; do
	[[ -n $step ]] || continue
	reset
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "$title: skipped: $reason"
	expect_log
done <<'EOF'
adless|Adless|adless is not installed
antigravity_cli|Antigravity CLI|agy is not installed
auto_cpufreq|auto-cpufreq|auto-cpufreq is not installed
certbot|Certbot|certbot is not installed
clam_av_db|ClamAV databases|freshclam is not installed
claude_code|Claude Code|claude is not installed
claude_code_plugins|Claude Code plugins|claude is not installed
codex|Codex|codex is not installed
crowdsec_hub|CrowdSec hub|cscli is not installed
cursor_agent|Cursor Agent|cursor-agent is not installed
firmware|Firmware|fwupdmgr is not installed
hermes_agent|Hermes Agent|hermes is not installed
jetpack|jetpack|jetpack is not installed
lensfun|Lensfun|lensfun-update-data is not installed
lerd|Lerd|lerd is not installed
lucid_link|LucidLink|lucid is not installed
mandb|Manual pages|mandb is not installed
ollama|Ollama|ollama is not installed
opencode|OpenCode|opencode is not installed
pi|pi|pi is not installed
pre_commit_gc|pre-commit gc|pre-commit is not installed
protonplus|ProtonPlus|neither protonplus nor its Flatpak (com.vysp3r.ProtonPlus) is installed
protonup|protonup|protonup is not installed
remotes|Remote hosts|no remote hosts (misc.remote_topgrades)
restarts|Restarts|needrestart is not installed
rtcl|rtcl|rupdate is not installed
skills|Skills|no global skills (no
EOF

# --list-steps: all 27 implemented; audit, tailscale and sera left out.
reset
run --list-steps
expect_status 0
listed=$(listed_available 'phase 3e, #568')
assert_equals 27 "$listed" 'phase 3e steps listed as implemented'
for name in audit tailscale sera; do
	grep -q "^$name"$'\t'"left-out" "$out" || fail "$name is not listed as left out"
done

# ── Tool present: fixed commands ─────────────────────────────────────────

# step|tools|args|expected lines (; separated)
while IFS='|' read -r step tools args wanted; do
	[[ -n $step ]] || continue
	reset
	for name in $tools; do tool "$name"; done
	# shellcheck disable=SC2086 # args are words
	run --only "$step" $args
	expect_status 0
	IFS=';' read -r -a expected <<<"${wanted//FAKE/$fake}"
	expect_log "${expected[@]}"
done <<'EOF'
adless|adless||sudo FAKE/adless update;adless update
antigravity_cli|agy||agy update
certbot|certbot||sudo FAKE/certbot renew;certbot renew
clam_av_db|freshclam||sudo FAKE/freshclam;freshclam
claude_code|claude||claude update
codex|codex||codex update
crowdsec_hub|cscli||sudo FAKE/cscli hub update;cscli hub update;sudo FAKE/cscli hub upgrade;cscli hub upgrade
firmware|fwupdmgr||fwupdmgr refresh;fwupdmgr get-updates
hermes_agent|hermes||hermes update
jetpack|jetpack||jetpack global update
lensfun|lensfun-update-data||lensfun-update-data
lerd|lerd||lerd update
lucid_link|lucid||sudo FAKE/lucid update;lucid update
opencode|opencode||opencode upgrade
protonup|protonup||protonup
protonup|protonup|-y|protonup --yes
restarts|needrestart||sudo FAKE/needrestart -r l;needrestart -r l
rtcl|rupdate||rupdate
EOF

# ── Self-updating tools: only their own install updates itself ───────────

for pair in agy:antigravity_cli claude:claude_code codex:codex hermes:hermes_agent lerd:lerd opencode:opencode; do
	name=${pair%%:*} step=${pair#*:}
	reset
	system_tool "$name"
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "$name is installed in a system folder ($sysbin/$name): the system step updates it"
	expect_log
done

# ── Steps that look before they update ───────────────────────────────────

# adless: the user's configuration, which root's HOME would not find.
reset
tool adless
mkdir -p "$x/adless"
: >"$x/adless/config.yml"
run --only adless
expect_status 0
expect_log "sudo $fake/adless --config-file $x/adless/config.yml update" "adless --config-file $x/adless/config.yml update"
reset
tool adless
: >"$work/mine.yml"
extra_env=(ADLESS_CONFIG_PATH="$work/mine.yml")
run --only adless
expect_status 0
expect_log "sudo $fake/adless --config-file $work/mine.yml update" "adless --config-file $work/mine.yml update"

# auto-cpufreq: only the installer's copy (/opt/auto-cpufreq).
reset
tool auto-cpufreq
root=$work/root
rm -rf "$root"
extra_env=(LYONA_UPGRADE_ALL_TEST_ROOT="$root")
run --only auto_cpufreq --show-skipped
expect_status 0
assert_contains "$out" "auto-cpufreq: skipped: auto-cpufreq was not installed by its installer (no $root/opt/auto-cpufreq): the system step updates it"
expect_log
mkdir -p "$root/opt/auto-cpufreq"
run --only auto_cpufreq
expect_status 0
expect_log "sudo $fake/auto-cpufreq --update" "auto-cpufreq --update"

# Claude Code plugins: the marketplaces, then each of the user's plugins
# from a configured marketplace (not built-in, skills-folder, project or
# managed ones).
plugins='[
  {"id": "engineering@market", "version": "1.2.0", "scope": "user", "enabled": true},
  {"id": "cc-plugin-easel@builtin", "version": "unknown", "scope": "user"},
  {"id": "local-tools@skills-dir", "scope": "user"},
  {"id": "team@market", "scope": "project"},
  {"id": "writer@other", "scope": "user"}
]'
markets='[
  {"name": "market", "source": "github", "repo": "o/market"},
  {"name": "other", "source": "git"}
]'
reset
tool claude "case \"\$*\" in
'plugin list --json') cat <<'JSON'
$plugins
JSON
;;
'plugin marketplace list --json') cat <<'JSON'
$markets
JSON
;; esac"
extra_env=(PATH="$fake:$sysbin:/usr/bin:/bin")
run --only claude_code_plugins
expect_status 0
expect_log "claude plugin list --json" "claude plugin marketplace list --json" "claude plugin marketplace update" \
	"claude plugin update engineering@market --scope user" "claude plugin update writer@other --scope user"
# None from a marketplace: nothing to do.
reset
tool claude 'case "$*" in "plugin list --json") echo "[{\"id\": \"x@builtin\", \"scope\": \"user\"}, {\"id\": \"y@skills-dir\", \"scope\": \"user\"}]" ;; "plugin marketplace list --json") echo "[]" ;; esac'
run --only claude_code_plugins --show-skipped
expect_status 0
assert_contains "$out" 'Claude Code plugins: skipped: no Claude Code plugins installed from a marketplace'
expect_log "claude plugin list --json" "claude plugin marketplace list --json"
# One failing does not stop the next.
reset
tool claude 'case "$*" in "plugin list --json") echo "[{\"id\": \"a@m\", \"scope\": \"user\"}, {\"id\": \"b@m\", \"scope\": \"user\"}]" ;; "plugin marketplace list --json") echo "[{\"name\": \"m\"}]" ;; "plugin update a@m"*) exit 1 ;; esac'
run --only claude_code_plugins
expect_status 1
assert_contains "$log" "claude plugin update b@m --scope user"
assert_contains "$out" 'Claude Code plugins: FAILED (a@m:'

# Cursor Agent: only the copy Cursor's installer links in ~/.local/bin.
reset
tool cursor-agent
run --only cursor_agent --show-skipped
expect_status 0
assert_contains "$out" "Cursor Agent: skipped: cursor-agent is not the one Cursor's installer puts in ~/.local/bin ($fake/cursor-agent)"
expect_log
mkdir -p "$h/.local/bin"
tool_in "$h/.local/bin" cursor-agent
extra_env=(PATH="$h/.local/bin:$fake:$sysbin")
run --only cursor_agent
expect_status 0
expect_log "cursor-agent update"

# Firmware: nothing to do (exit 2) is not a failure; [firmware] upgrade
# updates, with -y unattended.
reset
tool fwupdmgr 'exit 2'
run --only firmware
expect_status 0
expect_log "fwupdmgr refresh" "fwupdmgr get-updates"
printf '[firmware]\nupgrade = true\n' | config
: >"$log"
run --only firmware -y
expect_status 0
expect_log "fwupdmgr refresh" "fwupdmgr update -y"
reset
tool fwupdmgr 'exit 1'
run --only firmware
expect_status 1
assert_contains "$out" 'Firmware: FAILED'

# Lensfun: no newer database (exit 1 with its message) is a note; use_sudo
# updates the system's database; any other exit 1 (an uncaught error) fails.
reset
tool lensfun-update-data 'echo "Info: No newer database was found for last installed Lensfun."; exit 1'
printf '[lensfun]\nuse_sudo = true\n' | config
run --only lensfun
expect_status 0
expect_log "sudo $fake/lensfun-update-data" "lensfun-update-data"
assert_contains "$out" 'Lensfun has no newer database'
: >"$log"
run --only lensfun -n
expect_status 0
expect_log
assert_contains "$out" "would run: $fake/sudo $fake/lensfun-update-data"
reset
tool lensfun-update-data 'echo "Traceback (most recent call last):"; exit 1'
run --only lensfun
expect_status 1
assert_contains "$out" 'Lensfun: FAILED'
expect_log "lensfun-update-data"

# man-db: off unless [mandb] enable; then the system's, then the user's.
reset
tool mandb
run --only mandb --show-skipped
expect_status 0
assert_contains "$out" 'Manual pages: skipped: [mandb] enable is false (man-db.timer keeps it up to date)'
expect_log
printf '[mandb]\nenable = true\n' | config
run --only mandb
expect_status 0
expect_log "sudo $fake/mandb" "mandb" "mandb --user-db"

# Ollama: pull each model it has.
reset
tool ollama 'case $1 in list) printf "NAME             ID      SIZE   MODIFIED\nllama3:latest    abc     4 GB   2 days ago\nqwen2.5:7b       def     4 GB   1 day ago\n" ;; esac'
run --only ollama
expect_status 0
expect_log "ollama list" "ollama pull llama3:latest" "ollama pull qwen2.5:7b"
reset
tool ollama 'case $1 in list) printf "NAME ID SIZE MODIFIED\n" ;; esac'
run --only ollama --show-skipped
expect_status 0
assert_contains "$out" 'Ollama: skipped: Ollama has no models'
# No server running (#597): a real run starts `ollama serve` for the update
# and stops it afterwards; a dry run skips with the reason.
ollama_body='case $1 in
list)
	if [ -e "$HOME/serving" ]; then printf "NAME ID SIZE MODIFIED\nllama3:latest abc 4 GB x\n"
	else echo "Error: could not connect to ollama server, run '"'"'ollama serve'"'"' to start it" >&2; exit 1; fi ;;
serve)
	[ ! -e "$HOME/serve-fails" ] || exit 1
	echo $$ >"$HOME/serve-pid"
	: >"$HOME/serving"
	exec /usr/bin/sleep 600 ;;
esac'
# Stopped when its step ends, before the next step runs (rtcl's rupdate,
# later in the order, looks).
reset
tool ollama "$ollama_body"
tool rupdate 'read -r pid <"$HOME/serve-pid" && ! kill -0 "$pid" 2>/dev/null || : >"$HOME/server-was-running"'
run --only ollama,rtcl
expect_status 0
[[ ! -e $work/home/server-was-running ]] || fail 'the ollama serve started for the update ran on into the next step'
assert_contains "$log" 'ollama serve'
assert_contains "$log" 'ollama pull llama3:latest'
serve_pid=$(cat "$work/home/serve-pid")
! kill -0 "$serve_pid" 2>/dev/null || {
	kill "$serve_pid"
	fail 'the ollama serve started for the update was left running'
}
reset
tool ollama "$ollama_body"
run -n --only ollama --show-skipped
expect_status 0
assert_contains "$out" 'Ollama: skipped: the Ollama server is not running (a real run starts one for the update)'
assert_not_contains "$log" 'ollama serve'
# A server elsewhere (OLLAMA_HOST) is not started here.
reset
tool ollama "$ollama_body"
extra_env=(OLLAMA_HOST=http://gpu-box:11434)
run --only ollama --show-skipped
extra_env=()
expect_status 0
assert_contains "$out" 'Ollama: skipped: the Ollama server OLLAMA_HOST names is not running'
assert_not_contains "$log" 'ollama serve'
# Addresses are parsed, not matched as text: the long form of ::1 is this
# machine (a server is started), a name that starts with 127. is not.
reset
tool ollama "$ollama_body"
extra_env=(OLLAMA_HOST='http://[0:0:0:0:0:0:0:1]:11434')
run --only ollama
extra_env=()
expect_status 0
assert_contains "$log" 'ollama serve'
pid=$(cat "$work/home/serve-pid")
! kill -0 "$pid" 2>/dev/null || {
	kill "$pid"
	fail 'the ollama serve started for [0:0:0:0:0:0:0:1] was left running'
}
reset
tool ollama "$ollama_body"
extra_env=(OLLAMA_HOST=127.example.net:11434)
run --only ollama --show-skipped
extra_env=()
expect_status 0
assert_contains "$out" 'Ollama: skipped: the Ollama server OLLAMA_HOST names is not running'
assert_not_contains "$log" 'ollama serve'
# A serve that ends at once: a skip, said.
reset
tool ollama "$ollama_body"
touch "$work/home/serve-fails"
run --only ollama --show-skipped
expect_status 0
assert_contains "$out" 'Ollama: skipped: the Ollama server is not running, and ollama serve did not start answering'
# A server that takes the connection and never answers: the wait ends at its
# 30 s deadline, the stuck ollama list is killed and reaped, and the server
# stopped.
reset
tool ollama "${ollama_body/'printf "NAME ID SIZE MODIFIED\nllama3:latest abc 4 GB x\n"'/'echo $$ >"$HOME/list-pid"; exec /usr/bin/sleep 600'}"
started=$SECONDS
run --only ollama --show-skipped
expect_status 0
((SECONDS - started < 45)) || fail "the Ollama wait took $((SECONDS - started)) s, past its 30 s deadline"
assert_contains "$out" 'Ollama: skipped: the Ollama server is not running, and ollama serve did not start answering'
for pid_file in list-pid serve-pid; do
	pid=$(cat "$work/home/$pid_file")
	! kill -0 "$pid" 2>/dev/null || {
		kill -9 "$pid"
		fail "the $pid_file process was left running after the Ollama wait"
	}
done
# Any other error from ollama list is still a failure.
reset
tool ollama 'echo "Error: permission denied" >&2; exit 1'
run --only ollama
expect_status 1
assert_contains "$out" 'Ollama: FAILED'
assert_not_contains "$log" 'ollama serve'

# Pi: only the coding agent; a package's Pi updates its packages only.
pi_body='case "$*" in "update --help") echo "pi update [target] [--extensions] [--models] [--all]" ;; esac'
reset
tool pi "$pi_body"
run --only pi
expect_status 0
expect_log "pi update --help" "pi update --all"
reset
system_tool pi "$pi_body"
run --only pi
expect_status 0
expect_log "pi update --help" "pi update --extensions"
reset
tool pi 'echo "usage: pi [digits]"'
run --only pi --show-skipped
expect_status 0
assert_contains "$out" 'pi: skipped: this pi is not the Pi coding agent (pi update --help has no --extensions)'
expect_log "pi update --help"

# pre-commit gc: only with cleanup.
reset
tool pre-commit
run --only pre_commit_gc --show-skipped
expect_status 0
assert_contains "$out" 'pre-commit gc: skipped: cleanup is off (-c, or misc.cleanup)'
expect_log
run --only pre_commit_gc -c
expect_status 0
expect_log "pre-commit gc"

# ProtonPlus: one with a command line, native or Flatpak.
reset
tool protonplus 'case $1 in --help) echo "Error: Unknown command"; echo "  update all | update <launcher_id> [runner_id]"; exit 1 ;; esac'
run --only protonplus
expect_status 0
expect_log "protonplus --help" "protonplus update all"
reset
tool protonplus 'case $1 in --help) echo "Usage: protonplus [OPTION...]" ;; esac'
run --only protonplus --show-skipped
expect_status 0
assert_contains "$out" 'ProtonPlus: skipped: this ProtonPlus has no command line (--help lists no update all)'
expect_log "protonplus --help"
reset
tool flatpak 'case "$*" in "run com.vysp3r.ProtonPlus --help") echo "  update all | update <launcher_id>" ;; esac'
run --only protonplus
expect_status 0
expect_log "flatpak info com.vysp3r.ProtonPlus" "flatpak run com.vysp3r.ProtonPlus --help" \
	"flatpak run com.vysp3r.ProtonPlus update all"
reset
tool flatpak 'case $1 in info) exit 1 ;; esac'
run --only protonplus --show-skipped
expect_status 0
assert_contains "$out" 'neither protonplus nor its Flatpak (com.vysp3r.ProtonPlus) is installed'
expect_log "flatpak info com.vysp3r.ProtonPlus"

# Remote hosts: lyona-upgrade-all in each host's login shell, ssh options
# before the host, one host failing does not stop the next; the program and
# --remote-host-limit; a dry run only shows the ssh lines.
reset
tool ssh 'case "$*" in *hostA*) exit 1 ;; esac'
printf '[misc]\nremote_topgrades = ["hostA", "hostB"]\nssh_arguments = "-o ConnectTimeout=2"\n' | config
run --only remotes
expect_status 1
expect_log "ssh -o ConnectTimeout=2 -t -- hostA \$SHELL -lc 'lyona-upgrade-all --disable remotes'" \
	"ssh -o ConnectTimeout=2 -t -- hostB \$SHELL -lc 'lyona-upgrade-all --disable remotes'"
assert_contains "$out" 'Remote hosts: FAILED (Remote (hostA):'
# Flags come from the command line in the config; a lyona-upgrade-all there,
# by any path, still leaves its own remotes out (two hosts could loop).
reset
tool ssh
printf '[misc]\nremote_topgrades = ["hostA"]\nremote_topgrade_path = "~/bin/lyona-upgrade-all -y"\n' | config
run --only remotes -y
expect_status 0
expect_log "ssh -t -- hostA \$SHELL -lc '~/bin/lyona-upgrade-all -y --disable remotes'"
reset
tool ssh
printf '[misc]\nremote_topgrades = ["box1", "pi", "box2"]\nremote_topgrade_path = ".cargo/bin/topgrade --yes"\n' | config
run --only remotes --remote-host-limit '^box'
expect_status 0
expect_log "ssh -t -- box1 \$SHELL -lc '.cargo/bin/topgrade --yes'" "ssh -t -- box2 \$SHELL -lc '.cargo/bin/topgrade --yes'"
: >"$log"
run --only remotes --remote-host-limit 'nomatch' --show-skipped
expect_status 0
assert_contains "$out" 'Remote hosts: skipped: no remote host matches --remote-host-limit'
expect_log
run --only remotes -n
expect_status 0
expect_log
assert_contains "$out" "would run: $fake/ssh -t -- pi"
run --only remotes --remote-host-limit '('
expect_status 2
assert_contains "$out" '--remote-host-limit: not a regular expression: ('

# Skills: only with a global lock; skills itself, else the configured runner.
reset
tool skills
mkdir -p "$h/.agents"
: >"$h/.agents/.skill-lock.json"
run --only skills
expect_status 0
expect_log "skills update -g"
reset
tool npx
tool bunx
mkdir -p "$work/state/skills"
: >"$work/state/skills/.skill-lock.json"
extra_env=(XDG_STATE_HOME="$work/state")
run --only skills
expect_status 0
expect_log "npx --yes skills@1.10.1 update -g"
printf '[skills]\npackage_manager = "bun"\n' | config
: >"$log"
run --only skills
expect_status 0
expect_log "bunx skills@1.10.1 update -g"
printf '[skills]\npackage_manager = "pnpm"\nversion = "1.11.0"\n' | config
tool pnpx
: >"$log"
run --only skills
expect_status 0
expect_log "pnpx skills@1.11.0 update -g"
for bad in latest '^1.10.0' 1.10 1.10.1-rc..1 01.10.1 1.10.1-01 1.10.1-rc.01; do
	printf '[skills]\nversion = "%s"\n' "$bad" | config
	run --only skills
	expect_status 1
	assert_contains "$out" "[skills] version must be a release such as 1.10.1, not \"$bad\""
done
for good in 1.11.0-rc-1.2 1.11.0-0 1.11.0-0a.10 1.11.0-01a; do
	printf '[skills]\nversion = "%s"\n' "$good" | config
	: >"$log"
	run --only skills
	expect_status 0
	expect_log "npx --yes skills@$good update -g"
done

printf '[skills]\npackage_manager = "yarn"\n' | config
run --only skills --show-skipped
expect_status 0
assert_contains "$out" 'Skills: skipped: neither skills nor yarn ([skills] package_manager) is installed'
printf '[skills]\npackage_manager = "pip"\n' | config
run --only skills
expect_status 1
assert_contains "$out" '[skills] package_manager must be npm, pnpm, bun or yarn, not "pip"'

printf 'PASS: lyona-upgrade-all rest\n'
