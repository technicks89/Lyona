#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all phase 3b (#565): the editor and IDE steps and
# config_update, against fake tools on PATH. Each step has the two tests D-37
# decision 7 asks for: tool missing -> skipped with the reason; tool present
# -> the expected command lines, in order.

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

# expect_log_has N TEXT: line N of the log contains TEXT.
expect_log_has() {
	local line
	line=$(sed -n "$1p" "$log")
	[[ $line == *"$2"* ]] && return 0
	printf '%s: log line %s lacks %s\n  log:\n%s\n' "$test_name" "$1" "$2" "$(sed 's/^/    /' "$log")" >&2
	lyona_show_file "$out"
	exit 1
}

expect_log_lines() {
	assert_equals "$1" "$(wc -l <"$log")" 'commands run'
}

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
android_studio|Android Studio plugins|android-studio is not installed
antigravity|Antigravity extensions|antigravity is not installed
antigravity_ide|Antigravity IDE extensions|antigravity-ide is not installed
atom|Atom packages|apm is not installed
config_update|Configuration files|pacdiff is not installed (pacman-contrib)
cursor|Cursor extensions|cursor is not installed
emacs|Emacs|emacs is not installed
helix|Helix grammars|the Helix editor is not installed (neither hx nor helix is it)
helix_db|HelixDB CLI|helix is not installed
jetbrains_aqua|Aqua plugins|aqua is not installed
jetbrains_clion|CLion plugins|clion is not installed
jetbrains_datagrip|DataGrip plugins|datagrip is not installed
jetbrains_dataspell|DataSpell plugins|dataspell is not installed
jetbrains_gateway|Gateway plugins|gateway is not installed
jetbrains_goland|GoLand plugins|goland is not installed
jetbrains_idea|IntelliJ IDEA plugins|idea is not installed
jetbrains_mps|MPS plugins|mps is not installed
jetbrains_phpstorm|PhpStorm plugins|phpstorm is not installed
jetbrains_pycharm|PyCharm plugins|pycharm is not installed
jetbrains_rider|Rider plugins|rider is not installed
jetbrains_rubymine|RubyMine plugins|rubymine is not installed
jetbrains_rustrover|RustRover plugins|rustrover is not installed
jetbrains_webstorm|WebStorm plugins|webstorm is not installed
kakoune|Kakoune plugins|kak is not installed
micro|micro plugins|micro is not installed
vim|Vim plugins|no Vim or Neovim configuration with plugins
vscode|VS Code extensions|code is not installed
vscode_insiders|VS Code Insiders extensions|code-insiders is not installed
vscodium|VSCodium extensions|codium is not installed
vscodium_insiders|VSCodium Insiders extensions|codium-insiders is not installed
windsurf|Windsurf extensions|windsurf is not installed
EOF

# --list-steps: 31 implemented, Toolbox and Zed left out with a reason.
reset
run --list-steps
expect_status 0
listed=$(listed_available 'phase 3b, #565')
assert_equals 31 "$listed" 'editor steps listed as implemented'
assert_contains "$out" $'jetbrains_toolbox\tleft-out\tis the Toolbox App, which updates itself'
assert_contains "$out" $'zed\tleft-out\tupdates itself, or through the package manager'

# ── VS Code and its forks: extensions, when --help has the option ────────

has_option='case $1 in --help) echo "  --update-extensions   Update installed extensions" ;; esac'
# step|program
while IFS='|' read -r step program; do
	[[ -n $step ]] || continue
	reset
	tool "$program" "$has_option"
	run --only "$step"
	expect_status 0
	expect_log "$program --help" "$program --update-extensions"
done <<'EOF'
vscode|code
vscode_insiders|code-insiders
vscodium|codium
vscodium_insiders|codium-insiders
cursor|cursor
windsurf|windsurf
windsurf|devin-desktop
antigravity|antigravity
antigravity_ide|antigravity-ide
EOF
reset
tool code "$has_option"
printf '[vscode]\nprofile = "Work"\n' | config
run --only vscode
expect_status 0
expect_log "code --help" "code --update-extensions --profile Work"
reset
tool code 'case $1 in --help) echo "  --install-extension" ;; esac'
run --only vscode --show-skipped
expect_status 0
assert_contains "$out" 'VS Code extensions: skipped: Visual Studio Code has no --update-extensions (too old)'
expect_log "code --help"
# vscode.cleanup_obsolete_extensions (#594): after the update, the folders
# .obsolete marks (only those, only folder names), per editor; .obsolete is
# left for the editor. Devin Desktop (Windsurf's successor) writes ~/.devin;
# its ~/.windsurf copy is read-only legacy.
for case in code:.vscode codium:.vscode-oss cursor:.cursor windsurf:.windsurf devin-desktop:.devin; do
	program=${case%%:*}
	ext=$work/home/${case#*:}/extensions
	step=vscode
	case $program in codium) step=vscodium ;; cursor) step=cursor ;; windsurf | devin-desktop) step=windsurf ;; esac
	reset
	tool "$program" "$has_option"
	mkdir -p "$ext/a.b-1.0.0" "$ext/a.b-2.0.0" "$ext/c.d-1.0.0" "$ext/kept-1.0.0" "$work/home/outside"
	printf '{"a.b-1.0.0":true,"c.d-1.0.0":true,"kept-1.0.0":false,"..":true,"../../outside":true}' >"$ext/.obsolete"
	printf '[vscode]\ncleanup_obsolete_extensions = true\n' | config
	run --only "$step"
	expect_status 0
	assert_no_file "$ext/a.b-1.0.0"
	assert_no_file "$ext/c.d-1.0.0"
	[[ -d $ext/a.b-2.0.0 && -d $ext/kept-1.0.0 && -d $work/home/outside && -f $ext/.obsolete ]] ||
		fail "$program: cleanup_obsolete_extensions removed too much: $(ls -a "$ext")"
	assert_contains "$out" "Removed obsolete extension folder $ext/a.b-1.0.0"
done
# Off by default; a dry run only says what it would remove; a failed update
# removes nothing.
reset
tool code "$has_option"
ext=$work/home/.vscode/extensions
mkdir -p "$ext/a.b-1.0.0"
printf '{"a.b-1.0.0":true}' >"$ext/.obsolete"
run --only vscode
expect_status 0
[[ -d $ext/a.b-1.0.0 ]] || fail 'cleanup_obsolete_extensions ran while off'
printf '[vscode]\ncleanup_obsolete_extensions = true\n' | config
run --only vscode -n
expect_status 0
assert_contains "$out" "would remove: $ext/a.b-1.0.0"
[[ -d $ext/a.b-1.0.0 ]] || fail 'a dry run removed an extension folder'
tool code 'case $1 in --help) echo "  --update-extensions" ;; --update-extensions) exit 1 ;; esac'
run --only vscode
expect_status 1
[[ -d $ext/a.b-1.0.0 ]] || fail 'a failed update still removed an extension folder'
# A dry run still asks --help, and only shows the update.
reset
tool code "$has_option"
run --only vscode -n
expect_status 0
assert_contains "$out" 'would run: '
expect_log "code --help"

# ── JetBrains IDEs and Android Studio: `update` updates plugins ──────────

# step|each program it looks for
while IFS='|' read -r step programs; do
	[[ -n $step ]] || continue
	for program in $programs; do
		reset
		tool "$program"
		run --only "$step"
		expect_status 0
		expect_log "$program update"
	done
done <<'EOF'
android_studio|android-studio android-studio-beta android-studio-canary
jetbrains_clion|clion clion-eap
jetbrains_datagrip|datagrip datagrip-eap
jetbrains_dataspell|dataspell dataspell-eap
jetbrains_gateway|gateway jetbrains-gateway jetbrains-gateway-eap
jetbrains_goland|goland goland-eap
jetbrains_idea|idea intellij-idea-ultimate-edition intellij-idea-ultimate intellij-idea-community-edition intellij-idea-community
jetbrains_mps|mps jetbrains-mps
jetbrains_phpstorm|phpstorm
jetbrains_pycharm|pycharm pycharm-professional pycharm-eap
jetbrains_rider|rider rider-eap
jetbrains_rubymine|rubymine jetbrains-rubymine rubymine-eap
jetbrains_rustrover|rustrover rustrover-eap
jetbrains_webstorm|webstorm webstorm-eap
EOF

# `aqua` is JetBrains Aqua or the aqua version manager; each step takes only
# its own.
reset
tool aqua 'case $1 in --help) echo "JetBrains Aqua launcher" ;; esac'
run --only jetbrains_aqua aqua --show-skipped
expect_status 0
assert_contains "$out" 'aqua: skipped: aqua is not the aqua version manager'
expect_log "aqua --help" "aqua --help" "aqua update"
reset
tool aqua 'case $1 in --help) echo "   update-aqua  Update aqua" ;; esac'
run --only jetbrains_aqua --show-skipped
expect_status 0
assert_contains "$out" 'Aqua plugins: skipped: aqua is the aqua version manager, not JetBrains Aqua'
expect_log "aqua --help"

# ── Helix and HelixDB ────────────────────────────────────────────────────

editor='case $1 in --version) echo "helix 25.07.1 (a1b2c3d4)" ;; esac'
database='case $1 in --version) echo "Helix CLI 2.1.0" ;; esac'
for program in hx helix; do
	reset
	tool "$program" "$editor"
	run --only helix
	expect_status 0
	expect_log "$program --version" "$program --grammar fetch" "$program --grammar build"
done
reset
tool helix "$database"
run --only helix --show-skipped
expect_status 0
assert_contains "$out" 'Helix grammars: skipped: the Helix editor is not installed'
expect_log "helix --version"
reset
tool helix "$database"
run --only helix_db
expect_status 0
expect_log "helix --version" "helix update"
reset
tool helix "$editor"
run --only helix_db --show-skipped
expect_status 0
assert_contains "$out" "HelixDB CLI: skipped: helix is not HelixDB's CLI"
expect_log "helix --version"
reset
system_tool helix "$database"
run --only helix_db --show-skipped
expect_status 0
assert_contains "$out" "skipped: helix is installed in a system folder ($sysbin/helix): the system step updates it"
expect_log "helix --version"

# ── Emacs ────────────────────────────────────────────────────────────────

reset
tool emacs
run --only emacs --show-skipped
expect_status 0
assert_contains "$out" 'Emacs: skipped: Emacs has no init file'
expect_log
reset
tool emacs
mkdir -p "$work/home/.emacs.d"
: >"$work/home/.emacs.d/init.el"
run --only emacs
expect_status 0
expect_log_lines 1
expect_log_has 1 "emacs --batch --eval (progn (require 'package) (package-initialize)) -l $work/home/.emacs.d/init.el"
expect_log_has 1 "(package-upgrade-all nil)"
# Doom Emacs: its own upgrade, from either place.
for doom_dir in "$work/xdg/emacs/bin" "$work/home/.emacs.d/bin"; do
	reset
	tool emacs
	mkdir -p "$doom_dir"
	tool_in "$doom_dir" doom
	run --only emacs
	expect_status 0
	expect_log "doom upgrade"
done
# doom.aot (#594): --aot.
reset
tool emacs
mkdir -p "$work/home/.emacs.d/bin"
tool_in "$work/home/.emacs.d/bin" doom
printf '[doom]\naot = true\n' | config
run --only emacs
expect_status 0
expect_log "doom upgrade --aot"

# ── Vim and Neovim ───────────────────────────────────────────────────────

for vimrc in .vimrc .vim/vimrc; do
	reset
	tool vim
	mkdir -p "$work/home/.vim"
	: >"$work/home/$vimrc"
	run --only vim
	expect_status 0
	expect_log_lines 2
	expect_log_has 1 "vim -N -u $work/home/$vimrc -i NONE -es -c if exists(':PlugUpgrade') | execute 'PlugUpgrade' | endif"
	# vim-plug and dein, synchronously; a dein failure exits non-zero.
	expect_log_has 1 "execute 'PlugUpdate --sync' | endif"
	expect_log_has 1 "let g:dein#install_max_processes = 1 | if dein#update() | cquit | endif | endif -c qa!"
	# minpac, alone, waiting for its finish-update hook.
	expect_log_has 2 "vim -N -u $work/home/$vimrc -i NONE -es -c if exists('*minpac#update') && exists('*minpac#getpluglist') && !empty(minpac#getpluglist())"
	# An update already running fails at once, not after the wait.
	expect_log_has 2 "let g:minpac#opt.progress_open = 'none' | let g:minpac#opt.verbose = max([1, g:minpac#opt.verbose])"
	expect_log_has 2 "messages clear | call minpac#update("
	expect_log_has 2 "if execute('messages') =~# 'Previous update has not been finished' | cquit | endif"
	expect_log_has 2 "call minpac#update('', {'do': 'let g:lyona_done = 1'})"
	expect_log_has 2 "while !g:lyona_done && g:lyona_wait < 6000 | sleep 100m"
	expect_log_has 2 "if !g:lyona_done | cquit | endif | endif -c qa!"
done
reset
tool vim
: >"$work/home/.vimrc"
printf '[vim]\nforce_plug_update = true\n' | config
run --only vim
expect_status 0
expect_log_has 1 "execute 'PlugUpdate! --sync' | endif"
# Vim without a vimrc has nothing to update.
reset
tool vim
run --only vim --show-skipped
expect_status 0
assert_contains "$out" 'Vim plugins: skipped: no Vim or Neovim configuration with plugins'
expect_log

reset
tool nvim
mkdir -p "$work/xdg/nvim"
: >"$work/xdg/nvim/init.lua"
run --only vim
expect_status 0
expect_log_lines 5
expect_log_has 1 "nvim --headless +if exists(':Lazy') | execute 'Lazy! sync' | endif +qa"
expect_log_has 2 "execute 'autocmd User PackerComplete quitall' | execute 'PackerSync' | else | qall | endif"
expect_log_has 3 "nvim --headless -c lua if vim.pack then vim.pack.update(nil, {force = true}) end -c qa"
expect_log_has 4 "nvim --headless -c if exists(':PlugUpgrade')"
expect_log_has 5 "nvim --headless -c if exists('*minpac#update')"
reset
tool nvim
mkdir -p "$work/xdg/nvim"
: >"$work/xdg/nvim/init.vim"
printf '[vim]\nvim_pack_prune = true\n' | config
run --only vim
expect_status 0
expect_log_has 3 "lua if vim.pack then vim.cmd('packdel ++all') vim.pack.update(nil, {force = true}) end"

# The Ultimate vimrc and voom.
reset
tool git
tool python3
mkdir -p "$work/home/.vim_runtime/.git"
run --only vim
expect_status 0
expect_log "git -C $work/home/.vim_runtime pull --rebase" "python3 update_plugins.py"
reset
tool voom
run --only vim
expect_status 0
expect_log "voom update"

# ── Kakoune, micro, Atom ─────────────────────────────────────────────────

reset
tool kak
run --only kakoune --show-skipped
expect_status 0
assert_contains "$out" 'Kakoune plugins: skipped: plug.kak is not installed'
expect_log
# plug.kak's Error lines come back through a private file (#573), which is
# removed after.
reset
mkdir -p "$work/xdg/kak/plugins/plug.kak" "$work/tmp"
tool kak '[ -f "$LYONA_PLUG_KAK_ERRORS" ] || exit 9; printf "%s\n" "local/p2: Update Error (1)" "local/p3: Error (2)" >>"$LYONA_PLUG_KAK_ERRORS"; exit 1'
extra_env=(TMPDIR="$work/tmp")
run --only kakoune
expect_status 1
assert_contains "$out" 'plug.kak: local/p2: Update Error (1); local/p3: Error (2)'
assert_contains "$log" 'kak -ui dummy -e plug-list noupdate; nop %sh{ ('
assert_contains "$log" "set-option global plug_block_ui true; plug-update"
[[ -z $(ls -A "$work/tmp") ]] || fail "the plug.kak error file was left in $work/tmp"
reset
tool kak
mkdir -p "$work/xdg/kak/plugins/plug.kak"
run --only kakoune
expect_status 0
assert_contains "$log" 'kak -ui dummy -e plug-list noupdate; nop %sh{ ('
# A dry run makes no file.
reset
tool kak
mkdir -p "$work/xdg/kak/plugins/plug.kak" "$work/tmp"
extra_env=(TMPDIR="$work/tmp")
run --only kakoune -n
expect_status 0
assert_contains "$out" "would run: LYONA_PLUG_KAK_ERRORS=$work/tmp/lyona-upgrade-all-plug.XXXXXX "
[[ -z $(ls -A "$work/tmp") ]] || fail "a dry run made a file in $work/tmp"

# With real Kakoune, and a stand-in for plug.kak that does as it does: fills
# *plug* from a fifo in the background, and edits each plugin's line through
# `kak -p` (rc/plug.sh plug_list, plug_fifo_update), holding the session
# with plug_block_ui. p2 shows Running post-update hooks for a second first.
if command -v kak >/dev/null 2>&1; then
	kak_dir=$(dirname -- "$(command -v kak)")
	stand_in() {
		reset
		mkdir -p "$work/xdg/kak/plugins/plug.kak/rc" "$work/tmp"
		cat >"$work/xdg/kak/plugins/plug.kak/rc/plug.kak" <<'KAK'
declare-option bool plug_block_ui false
define-command plug-list -params ..1 %{ evaluate-commands %sh{
	tmp=$(mktemp -d "$TMPDIR/stand-in.XXXXXX")
	mkfifo "$tmp/fifo"
	printf 'edit! -fifo %s *plug*\n' "$tmp/fifo"
	(printf '%s\n' 'local/p1: Installed' 'local/p2: Installed' >"$tmp/fifo") >/dev/null 2>&1 </dev/null &
} }
define-command plug-update %{ nop %sh{
	status() {
		printf '%s\n' "evaluate-commands -draft -buffer *plug* -save-regs %{/\"} %{ try %{
			set-register / %{$1: }
			set-register dquote %{$2}
			execute-keys -draft /<ret>lGlR
		} }" | kak -p "$kak_session"
	}
	(
		status local/p1 "$(cat "$kak_config/p1" 2>/dev/null || echo Done)"
		status local/p2 'Running post-update hooks'
		# A hook that ignores SIGTERM; its PID is kept for the test.
		(trap '' TERM; exec sleep "$(cat "$kak_config/p2-sleep" 2>/dev/null || echo 1)") &
		printf '%s\n' $! >"$kak_config/p2-pid"
		wait $!
		[ -e "$kak_config/close" ] && printf '%s\n' 'delete-buffer *plug*' | kak -p "$kak_session"
		status local/p2 "$(cat "$kak_config/p2" 2>/dev/null || echo Done)"
	) >/dev/null 2>&1 </dev/null &
	[ "$kak_opt_plug_block_ui" = true ] && wait
} }
KAK
		# A user's write hook, which the look at *plug* must not run.
		printf 'source %%{%s}\nhook global BufWritePost .* %%{ nop %%sh{ : >"%s/hooked" } }\n' \
			"$work/xdg/kak/plugins/plug.kak/rc/plug.kak" "$work" >"$work/xdg/kak/kakrc"
		rm -f "$work/hooked"
		extra_env=(PATH="$fake:$sysbin:$kak_dir:/usr/bin" TMPDIR="$work/tmp")
	}
	stand_in
	run --only kakoune
	expect_status 0
	assert_contains "$out" 'Kakoune plugins'
	[[ ! -e $work/hooked ]] || fail "looking at *plug* ran the user's write hook"
	# *plug* closed before the end: a failure, not a success.
	stand_in
	: >"$work/xdg/kak/close"
	run --only kakoune
	expect_status 1
	assert_contains "$out" 'plug.kak: its *plug* buffer is gone'
	rm -f "$work/xdg/kak/close"
	stand_in
	printf '%s\n' 'Update Error (1)' >"$work/xdg/kak/p1"
	printf '%s\n' 'Error (2)' >"$work/xdg/kak/p2"
	run --only kakoune
	expect_status 1
	assert_contains "$out" 'plug.kak: local/p1: Update Error (1); local/p2: Error (2)'
	# Kakoune's session folder and the stand-in's fifos stay; ours do not.
	[[ -z $(find "$work/tmp" -maxdepth 1 -name 'lyona-*') ]] || fail "files were left in $work/tmp"
	# A hook that hangs (and ignores SIGTERM) holds the session, which cannot
	# take a kill: past the limit it and the processes under it are stopped,
	# with SIGKILL after the grace period.
	stand_in
	printf '%s\n' 31.5 >"$work/xdg/kak/p2-sleep"
	extra_env+=(LYONA_PLUG_KAK_TIMEOUT=3)
	started=$SECONDS
	run --only kakoune
	expect_status 1
	assert_contains "$out" 'plug.kak: not finished after 3s'
	((SECONDS - started < 20)) || fail "the timeout took $((SECONDS - started))s"
	hook=$(cat "$work/xdg/kak/p2-pid")
	! kill -0 "$hook" 2>/dev/null || fail "the hung hook was left running"
	# A session killed some other way ends the script too, which then leaves
	# nothing behind and signals nothing.
	stand_in
	printf '%s\n' 31.5 >"$work/xdg/kak/p2-sleep"
	run --only kakoune &
	runner=$!
	# This run's own session: kak under lyona-upgrade-all under the runner.
	session=
	for _ in $(seq 50); do
		program=$(pgrep -P "$runner" | head -n 1) &&
			session=$(pgrep -x -P "$program" kak | head -n 1) && [[ -n $session ]] && break
		sleep 0.1
	done
	[[ -n $session ]] || fail "the Kakoune session did not start"
	sleep 1
	kill -KILL "$session"
	wait "$runner" || true
	kill -KILL "$(cat "$work/xdg/kak/p2-pid")" 2>/dev/null || true
	sleep 1
	# The script's environment names this run's error file.
	! grep -las -F "LYONA_PLUG_KAK_ERRORS=$work/tmp/" /proc/[0-9]*/environ >/dev/null ||
		fail "the script outlived its session"
	[[ -z $(find "$work/tmp" -maxdepth 1 -name 'lyona-*') ]] || fail "files were left in $work/tmp"
else
	printf 'SKIP: the real Kakoune case (kak is not installed)\n'
fi

reset
tool micro
run --only micro
expect_status 0
expect_log "micro -plugin update"

reset
tool apm 'case $1 in --help) echo "apm - Atom Package Manager powered by https://atom.io" ;; esac'
run --only atom
expect_status 0
expect_log "apm --help" "apm upgrade --confirm=false"
reset
tool apm 'case $1 in --help) echo "Usage: apm [command]" ;; esac'
run --only atom --show-skipped
expect_status 0
assert_contains "$out" 'Atom packages: skipped: apm is not the Atom Package Manager'
expect_log "apm --help"

# ── A probe that cannot run fails the step; one that answers on stderr, or
# with a non-zero exit, still counts ─────────────────────────────────────

# step|program|probe
while IFS='|' read -r step program probe; do
	[[ -n $step ]] || continue
	reset
	tool "$program" 'exit 127'
	run --only "$step"
	expect_status 1
	assert_contains "$out" "$program $probe could not run (exit 127)"
	expect_log "$program $probe"
done <<'EOF'
vscode|code|--help
jetbrains_aqua|aqua|--help
helix|hx|--version
helix_db|helix|--version
atom|apm|--help
EOF
reset
tool apm 'case $1 in --help) echo "apm - Atom Package Manager" >&2; exit 1 ;; esac'
run --only atom
expect_status 0
expect_log "apm --help" "apm upgrade --confirm=false"

# ── config_update: pacdiff, only with files to merge and a terminal ──────

reset
tool pacdiff
run --only config_update --show-skipped
expect_status 0
assert_contains "$out" 'Configuration files: skipped: no .pacnew or .pacsave files to merge'
expect_log "pacdiff -o"
reset
tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
run --only config_update --show-skipped
expect_status 0
assert_contains "$out" 'Configuration files: skipped: merging .pacnew files needs a terminal'
expect_log "pacdiff -o"

# With a terminal (script(1) gives one), pacdiff merges; without its diff
# program, it is skipped.
if command -v script >/dev/null 2>&1; then
	# run_in_terminal [NAME=VALUE...]: the program in a terminal; $bin goes
	# through the environment, so a path with spaces stays one word.
	run_in_terminal() {
		status=0
		# script(1) starts $SHELL, else the login shell: nologin for CI's nobody.
		/usr/bin/env -i LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake:$sysbin" TERM=dumb \
			SHELL=/bin/sh UPGRADE_ALL_BIN="$bin" "$@" "$(command -v script)" -qec \
			'"$UPGRADE_ALL_BIN" --no-ask-retry --notify-end never --only config_update --show-skipped' \
			/dev/null </dev/null >"$out" 2>&1 || status=$?
	}
	reset
	tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
	tool vim
	run_in_terminal
	expect_status 0
	expect_log "pacdiff -o" "pacdiff --sudo"
	reset
	tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
	run_in_terminal
	expect_status 0
	assert_contains "$out" 'pacdiff merges with vim -d, and vim is not installed'
	expect_log "pacdiff -o"
	# DIFFPROG: its first word must be installed; its arguments are not
	# part of the name.
	reset
	tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
	tool meld
	run_in_terminal DIFFPROG='meld --newtab'
	expect_status 0
	expect_log "pacdiff -o" "pacdiff --sudo"
	reset
	tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
	tool vim
	run_in_terminal DIFFPROG='meld --newtab'
	expect_status 0
	assert_contains "$out" 'pacdiff merges with meld --newtab, and meld is not installed'
	expect_log "pacdiff -o"
	reset
	tool pacdiff 'case $1 in -o) echo /etc/pacman.conf.pacnew ;; esac'
	tool nvim
	run_in_terminal EDITOR=nvim
	expect_status 0
	expect_log "pacdiff -o" "pacdiff --sudo"
fi

printf 'PASS: lyona-upgrade-all editors\n'
