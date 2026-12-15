// lyona-upgrade-all: editors and IDEs, and config_update (#565).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [vim] force_plug_update,
//   vim_pack_prune; [vscode] profile (names and meanings). `topgrade -n
//   --show-skipped` 18.0.0 (black-box, with fake tools): the program names
//   each step looks for, that config_update is pacdiff and needs a diff
//   program, and that JetBrains Aqua and the aqua version manager share the
//   name `aqua`.
// - VS Code (code.visualstudio.com/docs/configure/command-line):
//   `--update-extensions` ("Update installed extensions and exit"),
//   `--profile`. VSCodium, Cursor, Windsurf (now also `devin-desktop`,
//   docs.devin.ai/desktop/getting-started) and Antigravity share VS Code's
//   command line; each is asked (its --help) whether it has the option.
// - IntelliJ Platform's own source (github.com/JetBrains/intellij-community,
//   intellij.platform.ide.updateChecker.xml: appStarter id="update",
//   UpdatePluginsApp; WellKnownCommand: "update" is headless): `<ide> update`
//   updates the IDE's installed plugins (not the IDE). Android Studio is on
//   the same platform.
// - Helix (docs.helix-editor.com): `hx --grammar fetch`, `hx --grammar
//   build`; helix-term/src/main.rs prints "helix VERSION" for --version.
//   Arch installs it as `helix`. HelixDB (github.com/HelixDB/helix-db,
//   crates/cli/src/main.rs): its CLI is named "Helix CLI"; `helix update`
//   updates it.
// - Emacs manual (doc/emacs/custom.texi "Find Init", package.texi) and
//   package.el: init file locations; `package-upgrade-all` asks only when
//   QUERY is non-nil. Doom Emacs (docs/getting_started.org): `doom upgrade`,
//   in ~/.config/emacs/bin or ~/.emacs.d/bin.
// - Vim (`:help -s-ex`: silent Ex mode skips initializations unless -u is
//   given; `:help vimrc`: ~/.vimrc, ~/.vim/vimrc). Plugin managers, each from
//   its own README or source: vim-plug `PlugUpgrade`, `PlugUpdate[!]`
//   (plug.vim: synchronous only with --sync or while Vim starts); Vundle
//   `PluginUpdate`; NeoBundle `NeoBundleUpdate`; dein.vim `dein#update()`
//   (doc/dein.txt: asynchronous unless g:dein#install_max_processes <= 1;
//   autoload/dein/install.vim: then it returns whether a plugin failed);
//   minpac `minpac#update()` (asynchronous; its 'do' finish-update hook runs
//   when all are done, and gets only counts, not errors; autoload/minpac/
//   impl.vim: started from a timer, no hook for an empty plugin list, and
//   "Previous update has not been finished." when one is running, written
//   to :messages only with progress_open 'none' and verbose >= 1);
//   `minpac#getpluglist()`; Vim's test_timers.vim (timers fire while
//   `:sleep` waits); lazy.nvim (lazy.folke.io/usage) `nvim
//   --headless "+Lazy! sync" +qa`; packer.nvim `autocmd User PackerComplete
//   quitall` + `PackerSync`; Neovim's vim.pack (neovim.io/doc/user/pack)
//   `vim.pack.update(nil, {force = true})`, `:packdel ++all`. The Ultimate
//   vimrc (github.com/amix/vimrc): `git pull --rebase`, `python3
//   update_plugins.py` in ~/.vim_runtime. voom (github.com/airblade/voom):
//   `voom update`.
// - Kakoune (doc/kak.1: -ui dummy, -e, -p) and plug.kak (its README:
//   `plug-update`, installed in ~/.config/kak/plugins/plug.kak; rc/plug.sh:
//   the pulls and post-update hooks run in background jobs, waited for only
//   with plug_block_ui; hooks and statuses are sent back to the session
//   with `kak -p`; results go to the *plug* buffer, never to an exit status;
//   plug_fifo_update edits a line only when it is there; `plug-list
//   noupdate`). Kakoune's `kill [<exit status>]` and `echo -to-file`
//   (doc/pages/commands.asciidoc). Tested with real Kakoune 2026.05.21 and
//   plug.kak aa31e3b (#573).
// - micro (runtime/help/commands.md, plugins.md): `micro -plugin update`.
// - apm (github.com/atom/apm, src/upgrade.coffee): `apm upgrade`,
//   `--confirm` (default true). Atom was archived in December 2022.
// - pacdiff(8): -o lists .pacnew/.pacsave files; -s/--sudo uses sudo and
//   sudoedit for the merges; DIFFPROG, default `vim -d` (`nvim -d` when
//   EDITOR=nvim). pacdiff.sh.in: it needs the first word of that command
//   (`${diffprog%% *}`) on PATH.
// - Doom Emacs bin/doom-upgrade, bin/doom: `doom upgrade` asks before it
//   upgrades; only the global -!/--force skips that, and it also discards
//   local changes in Doom's checkout (git reset --hard), so it is never
//   passed. Its own `--aot` (bin/doom-upgrade: "Natively compile packages
//   ahead-of-time (if available)") with [doom] aot (#594).
#include "common.hpp"

#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <regex>

#include <unistd.h>

namespace fs = std::filesystem;

namespace upgrade_all {

namespace {

// The first of NAMES on PATH.
std::optional<std::string> first_of(std::initializer_list<const char *> names)
{
	for (const char *name : names) {
		if (auto found = which(name))
			return found;
	}
	return std::nullopt;
}

// vscode.cleanup_obsolete_extensions (#594): after a successful update, the
// extension folders the editor's own `.obsolete` file marks (VS Code's
// extensionManagementService.ts: a JSON object whose keys are folder names,
// ExtensionKey "publisher.name-version[-platform]", each true; the editor
// deletes them itself at its next start). The file is left as it is, for the
// editor. EXTENSIONS is ~/DATA/extensions; Topgrade 18.0.0 (black box) cleans
// the same folder for each editor.
StepResult remove_obsolete_extensions(const StepContext &context, const std::string &extensions)
{
	std::ifstream in(extensions + "/.obsolete");
	if (!in)
		return StepResult::ok();
	std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
	static const std::regex marked(R"re("([^"\\]+)"\s*:\s*true)re");
	std::string failures;
	for (std::sregex_iterator it(text.begin(), text.end(), marked), end; it != end; ++it) {
		std::string name = (*it)[1];
		// A folder name, nothing else: never a path out of the folder.
		if (name.empty() || name == "." || name == ".." || name.find('/') != std::string::npos)
			continue;
		fs::path folder = fs::path(extensions) / name;
		std::error_code error;
		auto kind = fs::symlink_status(folder, error).type();
		if (error || (kind != fs::file_type::directory && kind != fs::file_type::symlink))
			continue;
		if (context.executor.dry()) {
			std::cout << "would remove: " << folder.string() << '\n';
			continue;
		}
		fs::remove_all(folder, error);
		if (error)
			failures += (failures.empty() ? "" : "; ") + folder.string() + ": " + error.message();
		else
			std::cout << "Removed obsolete extension folder " << folder.string() << '\n';
	}
	if (!failures.empty())
		return StepResult::failed("cannot remove " + failures);
	return StepResult::ok();
}

// A VS Code-like editor: its extensions, when its --help has the option.
// DATA is its folder in the home folder (~/.vscode), for
// cleanup_obsolete_extensions.
StepResult vscode_like(const StepContext &context, std::initializer_list<const char *> names, const char *title,
	const char *data)
{
	auto editor = first_of(names);
	if (!editor)
		return not_installed(*names.begin());
	StepResult failed;
	auto help = probe(context, {*editor, "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("--update-extensions") == std::string::npos)
		return StepResult::skipped(std::string(title) + " has no --update-extensions (too old)");
	Command update{{*editor, "--update-extensions"}};
	if (auto profile = config_string(context.config, "vscode", "profile", ""); !profile.empty())
		update.argv.insert(update.argv.end(), {"--profile", profile});
	context.heading(std::string(title) + " extensions");
	StepResult result = context.run_all({update});
	if (result.outcome != Outcome::Ok || !config_bool(context.config, "vscode", "cleanup_obsolete_extensions", false))
		return result;
	return remove_obsolete_extensions(context, home() + "/" + data + "/extensions");
}

// A JetBrains IDE: `update` updates its plugins.
StepResult jetbrains(const StepContext &context, std::initializer_list<const char *> names, const char *title)
{
	auto ide = first_of(names);
	if (!ide)
		return not_installed(*names.begin());
	context.heading(std::string(title) + " plugins");
	return context.run_all({{{*ide, "update"}}});
}

} // namespace

StepResult step_vscode(const StepContext &context) { return vscode_like(context, {"code"}, "Visual Studio Code", ".vscode"); }
StepResult step_vscode_insiders(const StepContext &context)
{
	return vscode_like(context, {"code-insiders"}, "Visual Studio Code Insiders", ".vscode-insiders");
}
StepResult step_vscodium(const StepContext &context) { return vscode_like(context, {"codium"}, "VSCodium", ".vscode-oss"); }
StepResult step_vscodium_insiders(const StepContext &context)
{
	return vscode_like(context, {"codium-insiders"}, "VSCodium Insiders", ".vscodium-insiders");
}
StepResult step_cursor(const StepContext &context) { return vscode_like(context, {"cursor"}, "Cursor", ".cursor"); }
StepResult step_windsurf(const StepContext &context)
{
	// Devin Desktop, Windsurf's successor, keeps its extensions in ~/.devin;
	// ~/.windsurf is its read-only legacy copy (docs.devin.ai/desktop/
	// devin-desktop-faq). The folder follows the program first_of picks.
	return vscode_like(context, {"windsurf", "devin-desktop"}, "Windsurf", which("windsurf") ? ".windsurf" : ".devin");
}
StepResult step_antigravity(const StepContext &context) { return vscode_like(context, {"antigravity"}, "Antigravity", ".antigravity"); }
StepResult step_antigravity_ide(const StepContext &context)
{
	return vscode_like(context, {"antigravity-ide"}, "Antigravity IDE", ".antigravity-ide");
}

StepResult step_android_studio(const StepContext &context)
{
	return jetbrains(context, {"android-studio", "android-studio-beta", "android-studio-canary"}, "Android Studio");
}
StepResult step_jetbrains_clion(const StepContext &context)
{
	return jetbrains(context, {"clion", "clion-eap"}, "CLion");
}
StepResult step_jetbrains_datagrip(const StepContext &context)
{
	return jetbrains(context, {"datagrip", "datagrip-eap"}, "DataGrip");
}
StepResult step_jetbrains_dataspell(const StepContext &context)
{
	return jetbrains(context, {"dataspell", "dataspell-eap"}, "DataSpell");
}
StepResult step_jetbrains_gateway(const StepContext &context)
{
	return jetbrains(context, {"gateway", "jetbrains-gateway", "jetbrains-gateway-eap"}, "Gateway");
}
StepResult step_jetbrains_goland(const StepContext &context)
{
	return jetbrains(context, {"goland", "goland-eap"}, "GoLand");
}
StepResult step_jetbrains_idea(const StepContext &context)
{
	return jetbrains(context,
		{"idea", "intellij-idea-ultimate-edition", "intellij-idea-ultimate", "intellij-idea-community-edition",
			"intellij-idea-community"},
		"IntelliJ IDEA");
}
StepResult step_jetbrains_mps(const StepContext &context)
{
	return jetbrains(context, {"mps", "jetbrains-mps"}, "MPS");
}
StepResult step_jetbrains_phpstorm(const StepContext &context)
{
	return jetbrains(context, {"phpstorm"}, "PhpStorm");
}
StepResult step_jetbrains_pycharm(const StepContext &context)
{
	return jetbrains(context, {"pycharm", "pycharm-professional", "pycharm-eap"}, "PyCharm");
}
StepResult step_jetbrains_rider(const StepContext &context)
{
	return jetbrains(context, {"rider", "rider-eap"}, "Rider");
}
StepResult step_jetbrains_rubymine(const StepContext &context)
{
	return jetbrains(context, {"rubymine", "jetbrains-rubymine", "rubymine-eap"}, "RubyMine");
}
StepResult step_jetbrains_rustrover(const StepContext &context)
{
	return jetbrains(context, {"rustrover", "rustrover-eap"}, "RustRover");
}
StepResult step_jetbrains_webstorm(const StepContext &context)
{
	return jetbrains(context, {"webstorm", "webstorm-eap"}, "WebStorm");
}

// `aqua` is also the aqua version manager (the aqua step), whose --help
// lists update-aqua; JetBrains Aqua's launcher does not.
StepResult step_jetbrains_aqua(const StepContext &context)
{
	auto aqua = which("aqua");
	if (!aqua)
		return not_installed("aqua");
	StepResult failed;
	auto help = probe(context, {*aqua, "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("update-aqua") != std::string::npos)
		return StepResult::skipped("aqua is the aqua version manager, not JetBrains Aqua (the aqua step updates it)");
	context.heading("Aqua plugins");
	return context.run_all({{{*aqua, "update"}}});
}

StepResult step_helix(const StepContext &context)
{
	// Upstream names it hx; Arch installs it as helix, the name HelixDB's
	// CLI also uses. The editor prints "helix VERSION".
	for (const char *name : {"hx", "helix"}) {
		auto editor = which(name);
		if (!editor)
			continue;
		StepResult failed;
		auto version = probe(context, {*editor, "--version"}, failed);
		if (!version)
			return failed;
		if (version->rfind("helix ", 0) != 0)
			continue;
		context.heading("Helix grammars");
		return context.run_all({{{*editor, "--grammar", "fetch"}}, {{*editor, "--grammar", "build"}}});
	}
	return StepResult::skipped("the Helix editor is not installed (neither hx nor helix is it)");
}

StepResult step_helix_db(const StepContext &context)
{
	auto helix = which("helix");
	if (!helix)
		return not_installed("helix");
	StepResult failed;
	auto version = probe(context, {*helix, "--version"}, failed);
	if (!version)
		return failed;
	if (version->rfind("Helix CLI", 0) != 0)
		return StepResult::skipped("helix is not HelixDB's CLI");
	Owner owner = owner_of(context, *helix);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("helix", *helix);
	context.heading("HelixDB CLI");
	return context.run_all({{{*helix, "update"}}});
}

StepResult step_emacs(const StepContext &context)
{
	auto emacs = which("emacs");
	if (!emacs)
		return not_installed("emacs");
	std::string xdg = config_home() + "/emacs";
	for (const auto &doom : {xdg + "/bin/doom", home() + "/.emacs.d/bin/doom"}) {
		if (is_file(doom) && access(doom.c_str(), X_OK) == 0) {
			context.heading("Doom Emacs");
			Command upgrade{{doom, "upgrade"}};
			if (config_bool(context.config, "doom", "aot", false))
				upgrade.argv.push_back("--aot");
			return context.run_all({upgrade});
		}
	}
	// The init files Emacs looks for, in its order.
	std::string init;
	for (const auto &candidate :
		{home() + "/.emacs", home() + "/.emacs.el", home() + "/.emacs.d/init.el", xdg + "/init.el"}) {
		if (is_file(candidate)) {
			init = candidate;
			break;
		}
	}
	if (init.empty())
		return StepResult::skipped("Emacs has no init file (~/.emacs, ~/.emacs.d/init.el or ~/.config/emacs/init.el)");
	context.heading("Emacs packages");
	return context.run_all({{{*emacs, "--batch", "--eval", "(progn (require 'package) (package-initialize))", "-l", init,
		"--eval",
		"(if (fboundp 'package-upgrade-all) (package-upgrade-all nil) "
		"(error \"package-upgrade-all needs Emacs 29 or later\"))"}}});
}

namespace {

// The classic Vim plugin managers, each only when it is loaded.
std::string classic_plugin_updates(bool force_plug)
{
	// A user command may take `|` as its argument, so each runs through
	// execute.
	// vim-plug and dein run in the background unless told not to; dein
	// then returns whether a plugin failed.
	return std::string("if exists(':PlugUpgrade') | execute 'PlugUpgrade' | endif | ") +
		"if exists(':PlugUpdate') | execute '" + (force_plug ? "PlugUpdate!" : "PlugUpdate") + " --sync' | endif | " +
		"if exists(':PluginUpdate') | execute 'PluginUpdate' | endif | " +
		"if exists(':NeoBundleUpdate') | execute 'NeoBundleUpdate' | endif | " +
		"if exists('*dein#update') | let g:dein#install_max_processes = 1 | if dein#update() | cquit | endif | endif";
}

// minpac, in a run of its own: it updates in the background, so this waits
// for its finish-update hook (at most ten minutes, then fails) before the
// run quits. With no plugins registered minpac never calls the hook, so it
// is not asked; when an update is already running (the init file started
// one), minpac says so and returns without the hook, so the run fails at
// once. minpac writes that to its progress window unless progress_open is
// 'none' (and only with verbose >= 1), so both are set for this run.
const char *const kMinpacUpdate =
	"if exists('*minpac#update') && exists('*minpac#getpluglist') && !empty(minpac#getpluglist()) | "
	"let g:minpac#opt.progress_open = 'none' | let g:minpac#opt.verbose = max([1, g:minpac#opt.verbose]) | "
	"let g:lyona_done = 0 | let g:lyona_wait = 0 | messages clear | "
	"call minpac#update('', {'do': 'let g:lyona_done = 1'}) | "
	"if execute('messages') =~# 'Previous update has not been finished' | cquit | endif | "
	"while !g:lyona_done && g:lyona_wait < 6000 | sleep 100m | let g:lyona_wait += 1 | endwhile | "
	"if !g:lyona_done | cquit | endif | endif";

} // namespace

StepResult step_vim(const StepContext &context)
{
	bool force_plug = config_bool(context.config, "vim", "force_plug_update", false);
	std::vector<Command> commands;
	std::vector<std::string> found;
	if (auto vim = which("vim")) {
		for (const auto &vimrc : {home() + "/.vimrc", home() + "/.vim/vimrc"}) {
			if (!is_file(vimrc))
				continue;
			commands.push_back(
				{{*vim, "-N", "-u", vimrc, "-i", "NONE", "-es", "-c", classic_plugin_updates(force_plug), "-c", "qa!"}});
			commands.push_back({{*vim, "-N", "-u", vimrc, "-i", "NONE", "-es", "-c", kMinpacUpdate, "-c", "qa!"}});
			found.push_back("Vim");
			break;
		}
	}
	if (auto nvim = which("nvim")) {
		std::string dir = config_home() + "/nvim";
		if (is_file(dir + "/init.lua") || is_file(dir + "/init.vim")) {
			// One run per kind of manager: lazy.nvim and packer finish on
			// their own terms.
			// (autocmd, too, takes the rest of the line.)
			commands.push_back({{*nvim, "--headless", "+if exists(':Lazy') | execute 'Lazy! sync' | endif", "+qa"}});
			commands.push_back({{*nvim, "--headless", "-c",
				"if exists(':PackerSync') | execute 'autocmd User PackerComplete quitall' | execute 'PackerSync' | "
				"else | qall | endif"}});
			std::string pack = "lua if vim.pack then ";
			if (config_bool(context.config, "vim", "vim_pack_prune", false))
				pack += "vim.cmd('packdel ++all') ";
			pack += "vim.pack.update(nil, {force = true}) end";
			commands.push_back({{*nvim, "--headless", "-c", pack, "-c", "qa"}});
			commands.push_back({{*nvim, "--headless", "-c", classic_plugin_updates(force_plug), "-c", "qa"}});
			commands.push_back({{*nvim, "--headless", "-c", kMinpacUpdate, "-c", "qa"}});
			found.push_back("Neovim");
		}
	}
	std::string runtime = home() + "/.vim_runtime";
	if (is_dir(runtime + "/.git")) {
		auto git = which("git");
		auto python = which("python3");
		if (git && python) {
			commands.push_back({{*git, "-C", runtime, "pull", "--rebase"}});
			commands.push_back({{"/bin/sh", "-c", "cd \"$1\" && exec \"$2\" update_plugins.py", "sh", runtime, *python}});
			found.push_back("the Ultimate vimrc");
		}
	}
	if (auto voom = which("voom")) {
		commands.push_back({{*voom, "update"}});
		found.push_back("voom");
	}
	if (commands.empty())
		return StepResult::skipped("no Vim or Neovim configuration with plugins (vim with ~/.vimrc, nvim with "
					   "~/.config/nvim/init.lua, ~/.vim_runtime, voom)");
	std::string title;
	for (const auto &name : found)
		title += (title.empty() ? "" : ", ") + name;
	context.heading("Vim plugins (" + title + ")");
	return context.run_all(commands);
}

// Run in the session, in the background, by step_kakoune (#573). plug.kak
// sends its statuses to the *plug* buffer through `kak -p`, and Kakoune does
// not handle those in the order sent: an edit that comes before the buffer
// has its lines is lost, and a `kill` can come before all of them. So the
// buffer is filled first (plug-list noupdate), plug-update starts once it
// has, and the session is killed only when no plugin is still Installed,
// Updating, Running post-update hooks or Waiting (each look at the buffer is
// a round trip, so it comes after what was sent before it; each is waited
// for, as plug-update holds the session while it waits for its jobs). Any
// Error line goes to the file $LYONA_PLUG_KAK_ERRORS and makes the exit
// status 1. Ten minutes at most: a session held by a hung pull or hook
// cannot take a kill, so then the session and every process under it get
// SIGTERM, and SIGKILL five seconds later, the session itself last. The look at the buffer runs no
// hooks (a user's write hooks would run on it). A session that ends some other way ends the script too.
// LYONA_PLUG_KAK_TIMEOUT (seconds) is for the tests only.
const char *const kPlugKakUpdate = R"kak((
	kak_pid=$PPID
	limit=${LYONA_PLUG_KAK_TIMEOUT:-600}
	start=$(date +%s)
	dir=
	report() { printf '%s\n' "$1" >>"$LYONA_PLUG_KAK_ERRORS"; }
	# A session gone some other way (a crash, a signal): leave quietly.
	still_there() {
		kill -0 "$kak_pid" 2>/dev/null && return
		[ -z "$dir" ] || rm -rf "$dir"
		exit
	}
	end_session() {
		[ -z "$dir" ] || rm -rf "$dir"
		printf 'kill %s\n' "$1" | kak -p "$kak_session"
		exit
	}
	# The processes under one, deepest first (a subshell: each call keeps
	# its own child).
	under() (
		for child in $(ps -o pid= --ppid "$1" 2>/dev/null); do
			under "$child"
			printf '%s\n' "$child"
		done
	)
	# SIGTERM, then SIGKILL for what is left after five seconds.
	stop() {
		kill -TERM "$@" 2>/dev/null
		n=0
		while [ $n -lt 50 ]; do
			alive=
			for pid in "$@"; do kill -0 "$pid" 2>/dev/null && alive="$alive $pid"; done
			[ -n "$alive" ] || return 0
			sleep 0.1
			n=$((n + 1))
		done
		kill -KILL $alive 2>/dev/null
	}
	timed_out() {
		still_there
		report "not finished after ${limit}s"
		[ -z "$dir" ] || rm -rf "$dir"
		# What runs under the session first, then the session.
		pids=$(under "$kak_pid")
		[ -z "$pids" ] || stop $pids
		stop "$kak_pid"
		exit
	}
	dir=$(mktemp -d "${TMPDIR:-/tmp}/lyona-plug.XXXXXX") || { dir=; report 'cannot make a temporary folder'; end_session 1; }
	snapshot() {
		rm -f "$dir/buffer" "$dir/done"
		printf '%s\n' "try %{ evaluate-commands -no-hooks -buffer *plug* %{ write -force %{$dir/buffer} } }; echo -to-file %{$dir/done} done" | kak -p "$kak_session"
		while [ ! -e "$dir/done" ]; do
			still_there
			[ $(($(date +%s) - start)) -lt "$limit" ] || timed_out
			sleep 0.1
		done
		current=$(cat "$dir/buffer" 2>/dev/null)
	}
	snapshot
	while [ -z "$current" ]; do
		still_there
		if [ $(($(date +%s) - start)) -ge 30 ]; then
			report 'its *plug* buffer did not fill'
			end_session 1
		fi
		sleep 0.1
		snapshot
	done
	printf '%s\n' 'set-option global plug_block_ui true; plug-update' | kak -p "$kak_session"
	snapshot
	while printf '%s\n' "$current" | grep -Eq ': (Installed|Updating|Running post-update hooks|Waiting for .plug.kak.lock)$'; do
		still_there
		[ $(($(date +%s) - start)) -lt "$limit" ] || timed_out
		sleep 0.1
		snapshot
	done
	if [ -z "$current" ]; then
		report 'its *plug* buffer is gone'
		end_session 1
	fi
	errors=$(printf '%s\n' "$current" | grep -E ': .*Error')
	[ -z "$errors" ] && end_session 0
	printf '%s\n' "$errors" >>"$LYONA_PLUG_KAK_ERRORS"
	end_session 1
) >/dev/null 2>&1 </dev/null &)kak";

StepResult step_kakoune(const StepContext &context)
{
	auto kak = which("kak");
	if (!kak)
		return not_installed("kak");
	if (!is_dir(config_home() + "/kak/plugins/plug.kak"))
		return StepResult::skipped("plug.kak is not installed (~/.config/kak/plugins/plug.kak)");
	// The script writes plug.kak's Error lines to a private file of ours.
	const char *tmpdir = std::getenv("TMPDIR");
	std::string errors = (tmpdir && *tmpdir ? std::string(tmpdir) : std::string("/tmp")) + "/lyona-upgrade-all-plug.XXXXXX";
	// (Not made in a dry run, which only prints the command.)
	if (!context.executor.dry()) {
		int fd = mkstemp(errors.data());
		if (fd < 0)
			return StepResult::failed("cannot make a temporary file in " + errors.substr(0, errors.rfind('/')));
		close(fd);
	}
	context.heading("Kakoune plugins (plug.kak)");
	StepResult result = context.run_all({{{*kak, "-ui", "dummy", "-e",
		std::string("plug-list noupdate; nop %sh{ ") + kPlugKakUpdate + " }"},
		false, false, false, {{"LYONA_PLUG_KAK_ERRORS", errors}}}});
	if (context.executor.dry())
		return result;
	std::ifstream file(errors);
	std::string line, lines;
	while (std::getline(file, line))
		if (!line.empty())
			lines += (lines.empty() ? "" : "; ") + line;
	file.close();
	std::remove(errors.c_str());
	if (!result.interrupted && !lines.empty())
		result = StepResult::failed("plug.kak: " + lines);
	return result;
}

StepResult step_micro(const StepContext &context)
{
	auto micro = which("micro");
	if (!micro)
		return not_installed("micro");
	context.heading("micro plugins");
	return context.run_all({{{*micro, "-plugin", "update"}}});
}

StepResult step_atom(const StepContext &context)
{
	auto apm = which("apm");
	if (!apm)
		return not_installed("apm");
	StepResult failed;
	auto help = probe(context, {*apm, "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("Atom Package Manager") == std::string::npos)
		return StepResult::skipped("apm is not the Atom Package Manager");
	context.heading("Atom packages");
	return context.run_all({{{*apm, "upgrade", "--confirm=false"}}});
}

StepResult step_config_update(const StepContext &context)
{
	auto pacdiff = which("pacdiff");
	if (!pacdiff)
		return StepResult::skipped("pacdiff is not installed (pacman-contrib)");
	StepResult failed;
	auto listed = read_output(context, {*pacdiff, "-o"}, failed);
	if (!listed)
		return failed;
	if (listed->find_first_not_of(" \t\n") == std::string::npos)
		return StepResult::skipped("no .pacnew or .pacsave files to merge");
	if (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO))
		return StepResult::skipped("merging .pacnew files needs a terminal (pacdiff -o lists them)");
	// pacdiff's diff program: DIFFPROG, else vim -d (nvim -d with
	// EDITOR=nvim). Like pacdiff, it needs the first word.
	const char *set = std::getenv("DIFFPROG");
	const char *editor = std::getenv("EDITOR");
	std::string diffprog = set && *set ? set : (editor && std::string(editor) == "nvim" ? "nvim -d" : "vim -d");
	std::string program = diffprog.substr(0, diffprog.find(' '));
	bool found = program.find('/') != std::string::npos ? access(program.c_str(), X_OK) == 0 : bool(which(program));
	if (program.empty() || !found)
		return StepResult::skipped("pacdiff merges with " + diffprog + ", and " +
			(program.empty() ? std::string("DIFFPROG names no program") : program + " is not installed") +
			"; set DIFFPROG to a diff program");
	context.heading("Configuration files (pacdiff)");
	return context.run_all({{{*pacdiff, "--sudo"}}});
}

} // namespace upgrade_all
