#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all phase 3d (#567): shells, plugins, dotfiles and CLI
# extensions, against fake tools on PATH. Each step has the two tests D-37
# decision 7 asks for: tool missing -> skipped with the reason; tool present
# -> the expected command lines, in order, with the expected sudo use.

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
atuin|Atuin|neither atuin-update nor atuin is installed
chezmoi|chezmoi|chezmoi is not installed
cinnamon_spices|Cinnamon spices|cinnamon-spice-updater is not installed
dms_plugins|DankMaterialShell plugins|dms is not installed
fossil|Fossil|fossil is not installed
gcloud|Google Cloud CLI|gcloud is not installed
getnf|getnf|getnf is not installed
git_repos|Git repositories|git is not installed
github_cli_extensions|GitHub CLI extensions|gh is not installed
github_cli_skills|GitHub CLI skills|gh is not installed
gnome_shell_extensions|GNOME Shell extensions|gdbus is not installed
helm|Helm|helm is not installed
hyprpm|hyprpm|hyprpm is not installed
krew|krew|kubectl-krew is not installed
maza|maza|maza is not installed
myrepos|myrepos|mr is not installed
pearl|Pearl|pearl is not installed
powershell|PowerShell|pwsh is not installed
rcm|rcm|rcup is not installed
sheldon|sheldon|sheldon is not installed
shell|Shell plugins|no shell plugin manager found
spicetify|Spicetify|spicetify is not installed
tldr|tldr|tldr is not installed
tmux|tmux plugins|tpm is not installed (no
tpack|tpack|tpack is not installed
yadm|yadm|yadm is not installed
yazi|Yazi|ya is not installed
EOF

# --list-steps: all 27 implemented.
reset
run --list-steps
expect_status 0
listed=$(listed_available 'phase 3d, #567')
assert_equals 27 "$listed" 'phase 3d steps listed as implemented'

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
atuin|atuin-update atuin||atuin-update
atuin|atuin||atuin update
cinnamon_spices|cinnamon-spice-updater||cinnamon-spice-updater --update-all
fossil|fossil||fossil all sync
gcloud|gcloud||gcloud components update
gcloud|gcloud|-y|gcloud components update --quiet
getnf|getnf||getnf -U
helm|helm||helm repo update
hyprpm|hyprpm||hyprpm update
krew|kubectl-krew||kubectl-krew upgrade
maza|maza||sudo FAKE/maza update;maza update
pearl|pearl||pearl update
pearl|pearl|-y|pearl --no-confirm update
powershell|pwsh||pwsh -NoProfile -Command Update-Module
powershell|pwsh|-y|pwsh -NoProfile -Command Update-Module -Confirm:$false -AcceptLicense
rcm|rcup||rcup -v
spicetify|spicetify||spicetify upgrade
spicetify|spicetify-cli||spicetify-cli upgrade
tldr|tldr||tldr --update
tpack|tpack||tpack update all
yazi|ya||ya pkg upgrade
EOF
# (FAKE stands for the fake folder in the table above.)

# ── Self-updating tools: only their own install updates itself ───────────

for name in gcloud spicetify atuin; do
	reset
	system_tool "$name"
	step=$name
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "$name is installed in a system folder ($sysbin/$name): the system step updates it"
	expect_log
done

# Atuin's own refusal (a package manager's atuin) is a note.
reset
tool atuin 'echo "Error: \`atuin update\` is only available when atuin was installed via the standalone installer (https://setup.atuin.sh)."; exit 1'
run --only atuin
expect_status 0
expect_log "atuin update"
assert_contains "$out" 'atuin was not installed by its standalone installer, so it was not updated'
# Any other failure is one.
reset
tool atuin 'exit 3'
run --only atuin
expect_status 1
assert_contains "$out" 'Atuin: FAILED'

# Helm with no repositories: a note.
reset
tool helm 'echo "Error: no repositories found. You must add one before updating" >&2; exit 1'
run --only helm
expect_status 0
expect_log "helm repo update"
assert_contains "$out" 'Helm has no repositories to update'

# ── Steps that look before they update ───────────────────────────────────

# chezmoi: only with a source folder; exclude_encrypted.
reset
tool chezmoi 'case $1 in source-path) echo "$HOME/.local/share/chezmoi" ;; esac'
run --only chezmoi --show-skipped
expect_status 0
assert_contains "$out" "chezmoi: skipped: chezmoi has no source folder ($h/.local/share/chezmoi)"
expect_log "chezmoi source-path"
mkdir -p "$h/.local/share/chezmoi"
printf '[chezmoi]\nexclude_encrypted = true\n' | config
: >"$log"
run --only chezmoi
expect_status 0
expect_log "chezmoi source-path" "chezmoi update --exclude=encrypted"

# DankMaterialShell: only a dms that can update all its plugins.
reset
tool dms 'case "$*" in "plugins update --help") echo "  -a, --all     Update all installed plugins" ;; esac'
run --only dms_plugins
expect_status 0
expect_log "dms plugins update --help" "dms plugins update --all"
reset
tool dms 'case "$*" in "plugins update --help") echo "Usage: dms plugins update <plugin-id>" ;; esac'
run --only dms_plugins --show-skipped
expect_status 0
assert_contains "$out" 'DankMaterialShell plugins: skipped: this dms cannot update all its plugins (no plugins update --all)'
expect_log "dms plugins update --help"

# GitHub CLI extensions: only when some are installed.
reset
tool gh 'case "$*" in "extension list") echo "gh dash  dlvhdr/gh-dash  v4.0.0" ;; esac'
run --only github_cli_extensions
expect_status 0
expect_log "gh extension list" "gh extension upgrade --all"
reset
tool gh
run --only github_cli_extensions --show-skipped
expect_status 0
assert_contains "$out" 'GitHub CLI extensions: skipped: no gh extensions are installed'
expect_log "gh extension list"

# A failed check (#582): the tool's error line, picked over the hints around
# it, then its last line;
# under the step's own heading, not the step before; a dry run says "check
# failed", since it ran only checks.
reset
tool pacman
tool gh 'case "$*" in "extension list") echo "hint: see gh help" >&2; echo "error: not logged in, run gh auth login" >&2; echo "Or set GH_TOKEN" >&2; exit 4 ;; esac'
run --only system,github_cli_extensions
expect_status 1
assert_contains "$out" 'GitHub CLI extensions failed: '"$fake"'/gh extension list exited with 4: error: not logged in, run gh auth login; last: Or set GH_TOKEN'
assert_contains "$out" 'GitHub CLI extensions: FAILED ('
heading=$(grep -n '^== GitHub CLI extensions' "$out" | cut -d: -f1)
failure=$(grep -n 'GitHub CLI extensions failed' "$out" | cut -d: -f1)
[[ -n $heading && $heading -lt $failure ]] || fail "the failure is not under its own heading: $(cat "$out")"
run --only github_cli_extensions --dry-run
expect_status 1
assert_contains "$out" 'GitHub CLI extensions check failed: '
assert_contains "$out" 'GitHub CLI extensions: CHECK FAILED ('
assert_not_contains "$out" 'GitHub CLI extensions: FAILED'

# GitHub CLI skills: only a gh that has the (preview) skill command.
reset
tool gh
run --only github_cli_skills
expect_status 0
expect_log "gh skill update --help" "gh skill update --all"
reset
tool gh 'echo "unknown command \"skill\" for \"gh\"" >&2; exit 1'
run --only github_cli_skills --show-skipped
expect_status 0
assert_contains "$out" 'GitHub CLI skills: skipped: this gh has no skill command'
expect_log "gh skill update --help"

# GNOME Shell extensions: a GNOME session whose bus has the service.
list_names="gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.ListActivatableNames"
check="gdbus call --session --dest org.gnome.Shell.Extensions --object-path /org/gnome/Shell/Extensions --method org.gnome.Shell.Extensions.CheckForUpdates"
reset
tool gdbus 'case "$*" in *ListActivatableNames*) echo "([\"org.freedesktop.DBus\", '"'org.gnome.Shell.Extensions'"'],)" ;; esac'
extra_env=(XDG_CURRENT_DESKTOP=ubuntu:GNOME)
run --only gnome_shell_extensions
expect_status 0
expect_log "$list_names" "$check"
reset
tool gdbus
extra_env=(XDG_CURRENT_DESKTOP=GNOME)
run --only gnome_shell_extensions --show-skipped
expect_status 0
assert_contains "$out" "GNOME Shell extensions: skipped: GNOME Shell's extensions service is not on the session bus"
expect_log "$list_names"
reset
tool gdbus
extra_env=(XDG_CURRENT_DESKTOP=X-Cinnamon)
run --only gnome_shell_extensions --show-skipped
expect_status 0
assert_contains "$out" 'GNOME Shell extensions: skipped: the desktop is not GNOME (XDG_CURRENT_DESKTOP)'
expect_log

# myrepos: only with ~/.mrconfig.
reset
tool mr
run --only myrepos --show-skipped
expect_status 0
assert_contains "$out" 'myrepos: skipped: mr has no ~/.mrconfig'
expect_log
: >"$h/.mrconfig"
run --only myrepos
expect_status 0
expect_log "mr --directory $h update"

# sheldon: only with its plugins.toml; quiet and verbose.
reset
tool sheldon
run --only sheldon --show-skipped
expect_status 0
assert_contains "$out" "sheldon: skipped: sheldon has no plugins.toml ($x/sheldon/plugins.toml)"
expect_log
mkdir -p "$x/sheldon"
: >"$x/sheldon/plugins.toml"
run --only sheldon
expect_status 0
expect_log "sheldon lock --update"
printf '[sheldon]\nquiet = true\nverbose = true\n' | config
: >"$log"
run --only sheldon
expect_status 0
expect_log "sheldon --quiet --verbose lock --update"
# SHELDON_CONFIG_FILE names it elsewhere.
reset
tool sheldon
: >"$work/elsewhere.toml"
extra_env=(SHELDON_CONFIG_FILE="$work/elsewhere.toml")
run --only sheldon
expect_status 0
expect_log "sheldon lock --update"

# tmux: tpm under ~/.tmux, or under $XDG_CONFIG_HOME/tmux when tmux.conf is there.
reset
mkdir -p "$h/.tmux/plugins/tpm/bin"
tool_in "$h/.tmux/plugins/tpm/bin" update_plugins
run --only tmux
expect_status 0
expect_log "update_plugins all"
reset
mkdir -p "$h/.tmux/plugins/tpm/bin" "$x/tmux/plugins/tpm/bin"
tool_in "$h/.tmux/plugins/tpm/bin" update_plugins 'echo home >>"$HOME/ran"'
: >"$x/tmux/tmux.conf"
run --only tmux --show-skipped
expect_status 0
assert_contains "$out" "tmux plugins: skipped: tpm is not installed (no $x/tmux/plugins/tpm/bin/update_plugins)"
tool_in "$x/tmux/plugins/tpm/bin" update_plugins 'echo xdg >>"$HOME/ran"'
run --only tmux
expect_status 0
assert_equals xdg "$(cat "$h/ran")" 'the XDG tpm ran'

# tpm's own folder, from tmux's global environment (set by tmux.conf); not
# asked in a dry run.
reset
tool tmux 'case "$*" in *show-environment*) echo "TMUX_PLUGIN_MANAGER_PATH=~/custom/" ;; esac'
mkdir -p "$h/custom/tpm/bin"
tool_in "$h/custom/tpm/bin" update_plugins
run --only tmux
expect_status 0
expect_log "tmux start-server ; show-environment -g TMUX_PLUGIN_MANAGER_PATH" "update_plugins all"
: >"$log"
run --only tmux -n --show-skipped
expect_status 0
expect_log
assert_contains "$out" "tpm is not installed (no $h/.tmux/plugins/tpm/bin/update_plugins) (dry run: tmux was not asked for TMUX_PLUGIN_MANAGER_PATH, so only the default folder was checked)"
# Unset there: the default folders.
reset
tool tmux 'echo "unknown variable: TMUX_PLUGIN_MANAGER_PATH" >&2; exit 1'
mkdir -p "$h/.tmux/plugins/tpm/bin"
tool_in "$h/.tmux/plugins/tpm/bin" update_plugins
run --only tmux
expect_status 0
expect_log "tmux start-server ; show-environment -g TMUX_PLUGIN_MANAGER_PATH" "update_plugins all"

# yadm: only with a repository (yadm 3's, or yadm 2's).
reset
tool yadm
run --only yadm --show-skipped
expect_status 0
assert_contains "$out" "yadm: skipped: yadm has no repository ($h/.local/share/yadm/repo.git)"
expect_log
mkdir -p "$h/.local/share/yadm/repo.git"
run --only yadm
expect_status 0
expect_log "yadm pull"
reset
tool yadm
mkdir -p "$x/yadm/repo.git"
run --only yadm
expect_status 0
expect_log "yadm pull"
# A relative XDG_DATA_HOME is ignored (XDG Base Directory spec).
reset
tool yadm
mkdir -p "$h/.local/share/yadm/repo.git" "$h/rel/yadm"
extra_env=(XDG_DATA_HOME=rel)
run --only yadm
expect_status 0
expect_log "yadm pull"

# ── Git repositories ─────────────────────────────────────────────────────

# A fake git: a folder is a repository when it has .git; .remote lists its
# remotes, .branch its branch, .fail makes pull fail, .bare makes it bare;
# .distrust and .remote-fail make rev-parse and remote fail, .no-head hides
# the remote's default branch. rev-parse and remote also warn on standard
# error, which must not be taken for their output. Only shell builtins: PATH
# has nothing but the fakes.
git_body='
show() { [ -e "$1" ] || return 1; while IFS= read -r line; do printf "%s\n" "$line"; done <"$1"; }
[ "$1" = -C ] && { dir=$2; shift 2; }
case "$1" in
rev-parse)
	# Translated unless in the C locale, as git does.
	[ "${LC_ALL:-}" = C ] || { echo "fatal: kein Git-Repository" >&2; exit 128; }
	[ ! -e "$dir/.bare" ] || { echo "fatal: this operation must be run in a work tree" >&2; exit 128; }
	[ -e "$dir/.git" ] || { echo "fatal: not a git repository" >&2; exit 128; }
	[ ! -e "$dir/.distrust" ] || { echo "fatal: detected dubious ownership in repository" >&2; exit 128; }
	echo "warning: /not/the/root" >&2
	printf "%s\n" "$dir" ;;
remote) [ ! -e "$dir/.remote-fail" ] || exit 1; echo "warning: notaremote" >&2; show "$dir/.remote" || : ;;
symbolic-ref)
	case "$3" in
	HEAD) printf "refs/heads/"; show "$dir/.branch" ;;
	refs/remotes/origin/HEAD) [ ! -e "$dir/.no-head" ] || exit 1; echo refs/remotes/origin/main ;;
	*) exit 1 ;;
	esac ;;
pull) [ ! -e "$dir/.fail" ] || exit 1 ;;
esac'
repo_at() {
	mkdir -p "$1"
	: >"$1/.git"
	[[ -z ${2:-} ]] || printf '%s\n' "$2" >"$1/.remote"
	[[ -z ${3:-} ]] || printf '%s\n' "$3" >"$1/.branch"
}

# The predefined folders: one with a remote pulled, one without noted, a
# folder that is no repository and a bare one passed by, whatever the
# locale.
reset
tool git "$git_body"
repo_at "$x/i3"
repo_at "$x/fish" origin
mkdir -p "$x/sway" "$x/bspwm"
: >"$x/bspwm/.bare"
extra_env=(LANG=de_DE.UTF-8)
run --only git_repos
expect_status 0
expect_log "git -C $x/i3 rev-parse --show-toplevel" "git -C $x/i3 remote" \
	"git -C $x/fish rev-parse --show-toplevel" "git -C $x/fish remote" \
	"git -C $x/bspwm rev-parse --show-toplevel" "git -C $x/sway rev-parse --show-toplevel" \
	"git -C $x/fish pull --ff-only --recurse-submodules"
assert_contains "$out" "$x/i3 has no remote"
! grep -q "not a git repository" "$out" || fail "git rev-parse error output was shown"
! grep -q "notaremote" "$log" || fail "git's standard error was taken for a remote"
# --disable-predefined-git-repos (#594): as pull_predefined = false.
reset
tool git "$git_body"
repo_at "$x/fish" origin
run --only git_repos --disable-predefined-git-repos --show-skipped
expect_status 0
expect_log

# Only an absolute XDG_CONFIG_HOME counts (XDG Base Directory spec).
reset
tool git "$git_body"
repo_at "$h/.config/fish" origin
extra_env=(XDG_CONFIG_HOME=rel)
run --only git_repos
expect_status 0
assert_contains "$log" "git -C $h/.config/fish pull --ff-only --recurse-submodules"

# [git] repos: globs and ~, each repository once, arguments added (a
# --rebase in them replaces --ff-only); no predefined folders.
reset
tool git "$git_body"
repo_at "$x/fish" origin
repo_at "$h/src/a" origin
repo_at "$h/src/b" origin
printf '[git]\npull_predefined = false\nrepos = ["~/src/*", "~/src/a"]\narguments = "--rebase --autostash"\n' | config
run --only git_repos
expect_status 0
expect_log "git -C $h/src/a rev-parse --show-toplevel" "git -C $h/src/a remote" \
	"git -C $h/src/b rev-parse --show-toplevel" "git -C $h/src/b remote" \
	"git -C $h/src/a rev-parse --show-toplevel" \
	"git -C $h/src/a pull --recurse-submodules --rebase --autostash" \
	"git -C $h/src/b pull --recurse-submodules --rebase --autostash"

# fetch_only.
reset
tool git "$git_body"
repo_at "$h/src/a" origin
printf '[git]\npull_predefined = false\nrepos = ["~/src/a"]\nfetch_only = true\n' | config
run --only git_repos
expect_status 0
expect_log "git -C $h/src/a rev-parse --show-toplevel" "git -C $h/src/a remote" \
	"git -C $h/src/a fetch --recurse-submodules"

# fallback_to_fetch_default: off the default branch, fetch it (full refs,
# without git.arguments); on it, pull; with the default branch unknown, pull
# and say so.
reset
tool git "$git_body"
repo_at "$h/src/a" "$(printf 'upstream\norigin')" feature
repo_at "$h/src/b" origin main
repo_at "$h/src/c" origin feature
: >"$h/src/c/.no-head"
printf '[git]\npull_predefined = false\nrepos = ["~/src/*"]\nfallback_to_fetch_default = true\narguments = "--autostash"\n' | config
run --only git_repos
expect_status 0
expect_log "git -C $h/src/a rev-parse --show-toplevel" "git -C $h/src/a remote" \
	"git -C $h/src/a symbolic-ref --quiet HEAD" \
	"git -C $h/src/a symbolic-ref --quiet refs/remotes/origin/HEAD" \
	"git -C $h/src/b rev-parse --show-toplevel" "git -C $h/src/b remote" \
	"git -C $h/src/b symbolic-ref --quiet HEAD" \
	"git -C $h/src/b symbolic-ref --quiet refs/remotes/origin/HEAD" \
	"git -C $h/src/c rev-parse --show-toplevel" "git -C $h/src/c remote" \
	"git -C $h/src/c symbolic-ref --quiet HEAD" \
	"git -C $h/src/c symbolic-ref --quiet refs/remotes/origin/HEAD" \
	"git -C $h/src/a fetch origin refs/heads/main:refs/heads/main" \
	"git -C $h/src/b pull --ff-only --recurse-submodules --autostash" \
	"git -C $h/src/c pull --ff-only --recurse-submodules --autostash"
assert_contains "$out" "$h/src/c: origin's default branch is not known here (git remote set-head origin --auto), so its current branch is pulled"

# Which git.arguments replace --ff-only: later options win, abbreviations count.
while IFS='|' read -r arguments wanted; do
	reset
	tool git "$git_body"
	repo_at "$h/src/a" origin
	printf '[git]\npull_predefined = false\nrepos = ["~/src/a"]\narguments = "%s"\n' "$arguments" | config
	run --only git_repos
	expect_status 0
	expect_log "git -C $h/src/a rev-parse --show-toplevel" "git -C $h/src/a remote" "git -C $h/src/a pull $wanted"
done <<'EOF'
--squash --no-squash|--ff-only --recurse-submodules --squash --no-squash
--no-squash --squash|--recurse-submodules --no-squash --squash
--reb|--recurse-submodules --reb
--rebase=merges|--recurse-submodules --rebase=merges
--no-ff|--recurse-submodules --no-ff
--verbose|--ff-only --recurse-submodules --verbose
EOF

# A repository git will not trust, or whose remotes cannot be listed, fails
# the step naming it; the others are still pulled.
reset
tool git "$git_body"
repo_at "$h/src/a" origin
repo_at "$h/src/b" origin
repo_at "$h/src/c" origin
: >"$h/src/a/.distrust"
: >"$h/src/b/.remote-fail"
printf '[git]\npull_predefined = false\nrepos = ["~/src/*"]\n' | config
run --only git_repos
expect_status 1
assert_contains "$log" "git -C $h/src/c pull --ff-only --recurse-submodules"
assert_contains "$out" "$h/src/a: $fake/git -C $h/src/a rev-parse --show-toplevel exited with 128 (fatal: detected dubious ownership in repository)"
assert_contains "$out" "$h/src/b: $fake/git -C $h/src/b remote exited with 1"

# One repository failing does not stop the next; the step fails naming it.
reset
tool git "$git_body"
repo_at "$h/src/a" origin
repo_at "$h/src/b" origin
: >"$h/src/a/.fail"
printf '[git]\npull_predefined = false\nrepos = ["~/src/*"]\n' | config
run --only git_repos
expect_status 1
assert_contains "$log" "git -C $h/src/b pull --ff-only --recurse-submodules"
assert_contains "$out" "Git repositories: FAILED ($h/src/a:"
# Its notes are still shown.
reset
tool git "$git_body"
repo_at "$h/src/a" origin
repo_at "$h/src/b"
: >"$h/src/a/.fail"
printf '[git]\npull_predefined = false\nrepos = ["~/src/*"]\n' | config
run --only git_repos
expect_status 1
assert_contains "$out" "($h/src/b has no remote)"

# Real git, diverged from its remote: the default refuses to merge; a
# --rebase in git.arguments rebases (an explicit --ff-only would refuse).
if real_git=$(command -v git); then
	reset
	ln -s "$real_git" "$fake/git"
	export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
	git init -q -b main "$work/up"
	git -C "$work/up" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
	git clone -q "$work/up" "$h/src/down"
	git -C "$h/src/down" config user.name t
	git -C "$h/src/down" config user.email t@t
	git -C "$work/up" -c user.name=t -c user.email=t@t commit -q --allow-empty -m upstream
	git -C "$h/src/down" commit -q --allow-empty -m local
	unset GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
	printf '[git]\npull_predefined = false\nrepos = ["~/src/down"]\n' | config
	# Real git runs shell helpers (git-submodule) that need sed and the like.
	extra_env=(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PATH="$fake:$sysbin:/usr/bin:/bin")
	run --only git_repos
	expect_status 1
	assert_contains "$out" 'Not possible to fast-forward'
	printf '[git]\npull_predefined = false\nrepos = ["~/src/down"]\narguments = "--rebase"\n' | config
	run --only git_repos
	expect_status 0
	assert_equals 'local upstream one' "$(git -C "$h/src/down" log --format=%s | tr '\n' ' ' | sed 's/ $//')" 'rebased onto upstream'
fi

# None at all.
reset
tool git "$git_body"
run --only git_repos --show-skipped
expect_status 0
assert_contains "$out" 'Git repositories: skipped: no git repositories with a remote to update'
expect_log

# ── Shell plugin managers ────────────────────────────────────────────────

zsh_startup='print -r -- "lyona-zdotdir:${ZDOTDIR:-$HOME}"'
zsh_probe='whence antidote >/dev/null && print -r -- lyona-has:antidote; print -r -- "lyona-zim:$ZIM_HOME"; print -r -- "lyona-zsh:$ZSH"'
fish_probe='echo "lyona-config:$__fish_config_dir"; echo "lyona-data:$__fish_user_data_dir"; type -q fisher; and echo lyona-has:fisher'

# zsh: the probe reads .zshrc once (its other output ignored); each manager
# found runs in an interactive zsh; Oh My Zsh's script gets $ZSH.
reset
zsh_body='
case "$2" in
*lyona-zdotdir*)
	z=$HOME; [ ! -e "$HOME/zdotdir-is" ] || IFS= read -r z <"$HOME/zdotdir-is"
	echo "lyona-zdotdir:$z" ;;
esac
case "$3" in
*lyona-zim*)
	echo "Welcome back"
	[ ! -e "$HOME/antidote-on" ] || echo lyona-has:antidote
	zim=; [ ! -e "$HOME/zim-home" ] || IFS= read -r zim <"$HOME/zim-home"
	echo "lyona-zim:$zim"
	echo "lyona-zsh:" ;;
esac
case "$1" in *upgrade.sh) printf "%s\n" "$ZSH" >"$HOME/zsh-var" ;; esac'
tool zsh "$zsh_body"
tool zr
touch "$h/.zshrc" "$h/antidote-on" "$h/antigen.zsh"
mkdir -p "$h/.zgenom" "$h/.zplug" "$h/.local/share/zinit" "$h/.zi" "$h/zim" "$h/.oh-my-zsh/tools"
touch "$h/zim/zimfw.zsh" "$h/.oh-my-zsh/tools/upgrade.sh"
printf '%s\n' "$h/zim" >"$h/zim-home"
run --only shell
expect_status 0
expect_log "zsh -c $zsh_startup" "zsh -i -c $zsh_probe" \
	"zsh -i -c zr +update" \
	"zsh -i -c antidote update" \
	"zsh -i -c antigen selfupdate && antigen update" \
	"zsh -i -c zgenom selfupdate && zgenom update" \
	"zsh -i -c zplug update" \
	"zsh -i -c zinit self-update && zinit update --all" \
	"zsh -i -c zi self-update && zi update --all" \
	"zsh -i -c zimfw upgrade && zimfw update" \
	"zsh $h/.oh-my-zsh/tools/upgrade.sh"
assert_equals "$h/.oh-my-zsh" "$(cat "$h/zsh-var")" 'Oh My Zsh upgrade.sh got $ZSH'
# No .zshrc: only the startup folder is asked.
reset
tool zsh "$zsh_body"
run --only shell --show-skipped
expect_status 0
assert_contains "$out" 'Shell plugins: skipped: no shell plugin manager found'
expect_log "zsh -c $zsh_startup"
# ZDOTDIR set by .zshenv: .zshrc and zgenom are looked for there.
reset
tool zsh "$zsh_body"
mkdir -p "$h/.config/zsh/.zgenom"
touch "$h/.config/zsh/.zshrc"
printf '%s\n' "$h/.config/zsh" >"$h/zdotdir-is"
run --only shell
expect_status 0
expect_log "zsh -c $zsh_startup" "zsh -i -c $zsh_probe" "zsh -i -c zgenom selfupdate && zgenom update"

# Nushell's packer.nu, antibody, Oh My Bash ($OSH) and Bash-it.
reset
tool nu
tool antibody
tool bash 'case "$1" in *upgrade.sh) printf "%s\n" "$OSH" >"$HOME/osh-var" ;; esac'
packer=$h/.local/share/nushell/packer/start/packer.nu/api_layer/packer.nu
mkdir -p "${packer%/*}" "$h/.oh-my-bash/tools" "$h/.bash_it"
touch "$packer" "$h/.oh-my-bash/tools/upgrade.sh" "$h/.bash_it/bash_it.sh"
run --only shell
expect_status 0
expect_log "nu -c use '$packer'; packer update" "antibody update" \
	"bash $h/.oh-my-bash/tools/upgrade.sh" 'bash -i -c bash-it update "$1" bash stable'
assert_equals "$h/.oh-my-bash" "$(cat "$h/osh-var")" 'Oh My Bash upgrade.sh got $OSH'
: >"$log"
run --only shell -y
expect_status 0
assert_contains "$log" 'bash -i -c bash-it update "$1" --silent bash stable'
# misc.bashit_branch (#594): the branch reaches bash-it as one argument, never
# as shell code (bash here runs the command line it is given, through sh).
reset
tool bash 'shift 2; exec /bin/sh -c "$@"'
tool bash-it
mkdir -p "$h/.bash_it"
touch "$h/.bash_it/bash_it.sh"
config <<'TOML'
[misc]
bashit_branch = "dev; touch pwned"
TOML
run --only shell
expect_status 0
expect_log 'bash -i -c bash-it update "$1" bash dev; touch pwned' 'bash-it update dev; touch pwned'
[[ ! -e $h/pwned && ! -e $work/pwned ]] || {
	printf '%s: misc.bashit_branch ran as shell code\n' "$test_name" >&2
	exit 1
}

# fish: the folders fish reports; every manager; completions always.
reset
tool fish '
case "$2" in
*lyona-config*)
	echo "lyona-config:$HOME/fishconf"
	echo "lyona-data:$HOME/fishdata"
	[ ! -e "$HOME/fisher-on" ] || echo lyona-has:fisher ;;
esac'
run --only shell
expect_status 0
expect_log "fish -c $fish_probe" "fish -c fish_update_completions"
: >"$log"
touch "$h/fisher-on"
mkdir -p "$h/fishconf/fundle" "$h/.local/share/omf/pkg/omf/functions" \
	"$h/fishdata/plug/kidonng/fish-plug/functions" "$h/fishdata/plugins/plug.fish/functions"
touch "$h/fishconf/fish_plugins" "$h/.local/share/omf/pkg/omf/functions/omf.fish" \
	"$h/fishdata/plug/kidonng/fish-plug/functions/plug.fish" \
	"$h/fishdata/plugins/plug.fish/functions/plugin_update.fish"
run --only shell
expect_status 0
expect_log "fish -c $fish_probe" "fish -c fisher update" "fish -c omf update" "fish -c plug update" \
	"fish -c plugin_update" "fish -c fundle self-update && fundle update" "fish -c fish_update_completions"

# One manager failing does not stop the next; the step fails naming it.
# (The shells are asked first, while the step finds what is there.)
reset
tool antibody 'exit 1'
tool fish
run --only shell
expect_status 1
expect_log "fish -c $fish_probe" "antibody update" "fish -c fish_update_completions"
assert_contains "$out" 'Shell plugins: FAILED (antibody:'

# A dry run starts no shell (their startup files are the user's code): it
# shows what files say, and what it could not check.
reset
tool fish
tool zsh "$zsh_body"
touch "$h/.zshrc"
mkdir -p "$h/.zgenom"
run --only shell -n
expect_status 0
expect_log
assert_contains "$out" "would run: $fake/zsh -i -c 'zgenom selfupdate && zgenom update'"
assert_contains "$out" "would run: $fake/fish -c fish_update_completions"
assert_contains "$out" "dry run: zsh's startup files were not read, so ZDOTDIR from .zshenv and antidote were not checked"
assert_contains "$out" "dry run: fish's startup files were not read, so its folders and fisher were not checked"
# With nothing found by files, the skip still says what was not checked.
reset
tool zsh "$zsh_body"
touch "$h/.zshrc"
run --only shell -n --show-skipped
expect_status 0
assert_contains "$out" "Shell plugins: skipped: no shell plugin manager found (dry run: zsh's startup files were not read"
# Also when the guessed ZDOTDIR has no .zshrc (.zshenv might move it).
reset
tool zsh "$zsh_body"
run --only shell -n --show-skipped
expect_status 0
assert_contains "$out" "Shell plugins: skipped: no shell plugin manager found (dry run: zsh's startup files were not read"

# A shell that cannot run is that shell's failure; the others still update.
reset
tool zsh 'exit 126'
tool fish
run --only shell
expect_status 1
expect_log "zsh -c $zsh_startup" "fish -c $fish_probe" "fish -c fish_update_completions"
assert_contains "$out" "Shell plugins: FAILED (zsh: $fake/zsh -c '$zsh_startup' could not run (exit 126))"

printf 'PASS: lyona-upgrade-all shells\n'
