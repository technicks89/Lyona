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
//   its own README: vim-plug `PlugUpgrade`, `PlugUpdate[!]`; Vundle
//   `PluginUpdate`; NeoBundle `NeoBundleUpdate`; dein.vim `dein#update()`;
//   minpac `minpac#update()`; lazy.nvim (lazy.folke.io/usage) `nvim
//   --headless "+Lazy! sync" +qa`; packer.nvim `autocmd User PackerComplete
//   quitall` + `PackerSync`; Neovim's vim.pack (neovim.io/doc/user/pack)
//   `vim.pack.update(nil, {force = true})`, `:packdel ++all`. The Ultimate
//   vimrc (github.com/amix/vimrc): `git pull --rebase`, `python3
//   update_plugins.py` in ~/.vim_runtime. voom (github.com/airblade/voom):
//   `voom update`.
// - Kakoune (doc/kak.1: -ui dummy, -e) and plug.kak (its README:
//   `plug-update`, installed in ~/.config/kak/plugins/plug.kak).
// - micro (runtime/help/commands.md, plugins.md): `micro -plugin update`.
// - apm (github.com/atom/apm, src/upgrade.coffee): `apm upgrade`,
//   `--confirm` (default true). Atom was archived in December 2022.
// - pacdiff(8): -o lists .pacnew/.pacsave files; -s/--sudo uses sudo and
//   sudoedit for the merges; DIFFPROG, default `vim -d` (`nvim -d` when
//   EDITOR=nvim).
#include "common.hpp"

#include <cstdlib>
#include <filesystem>

#include <unistd.h>

namespace fs = std::filesystem;

namespace upgrade_all {

namespace {

std::string config_home()
{
	const char *value = std::getenv("XDG_CONFIG_HOME");
	return value && *value ? std::string(value) : home() + "/.config";
}

bool is_file(const std::string &path)
{
	std::error_code error;
	return fs::is_regular_file(path, error);
}

bool is_dir(const std::string &path)
{
	std::error_code error;
	return fs::is_directory(path, error);
}

// The first of NAMES on PATH.
std::optional<std::string> first_of(std::initializer_list<const char *> names)
{
	for (const char *name : names) {
		if (auto found = which(name))
			return found;
	}
	return std::nullopt;
}

// A VS Code-like editor: its extensions, when its --help has the option.
StepResult vscode_like(const StepContext &context, std::initializer_list<const char *> names, const char *title)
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
	return context.run_all({update});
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

StepResult step_vscode(const StepContext &context) { return vscode_like(context, {"code"}, "Visual Studio Code"); }
StepResult step_vscode_insiders(const StepContext &context)
{
	return vscode_like(context, {"code-insiders"}, "Visual Studio Code Insiders");
}
StepResult step_vscodium(const StepContext &context) { return vscode_like(context, {"codium"}, "VSCodium"); }
StepResult step_vscodium_insiders(const StepContext &context)
{
	return vscode_like(context, {"codium-insiders"}, "VSCodium Insiders");
}
StepResult step_cursor(const StepContext &context) { return vscode_like(context, {"cursor"}, "Cursor"); }
StepResult step_windsurf(const StepContext &context)
{
	return vscode_like(context, {"windsurf", "devin-desktop"}, "Windsurf");
}
StepResult step_antigravity(const StepContext &context) { return vscode_like(context, {"antigravity"}, "Antigravity"); }
StepResult step_antigravity_ide(const StepContext &context)
{
	return vscode_like(context, {"antigravity-ide"}, "Antigravity IDE");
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
			return context.run_all({{{doom, "upgrade"}}});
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
	return std::string("if exists(':PlugUpgrade') | execute 'PlugUpgrade' | endif | ") +
		"if exists(':PlugUpdate') | execute '" + (force_plug ? "PlugUpdate!" : "PlugUpdate") + "' | endif | " +
		"if exists(':PluginUpdate') | execute 'PluginUpdate' | endif | " +
		"if exists(':NeoBundleUpdate') | execute 'NeoBundleUpdate' | endif | " +
		"if exists('*dein#update') | call dein#update() | endif | " +
		"if exists('*minpac#update') | call minpac#update() | endif";
}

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

StepResult step_kakoune(const StepContext &context)
{
	auto kak = which("kak");
	if (!kak)
		return not_installed("kak");
	if (!is_dir(config_home() + "/kak/plugins/plug.kak"))
		return StepResult::skipped("plug.kak is not installed (~/.config/kak/plugins/plug.kak)");
	context.heading("Kakoune plugins (plug.kak)");
	return context.run_all({{{*kak, "-ui", "dummy", "-e", "plug-update; quit"}}});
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
	// pacdiff's diff program: DIFFPROG, else vim -d (nvim -d with EDITOR=nvim).
	const char *diffprog = std::getenv("DIFFPROG");
	const char *editor = std::getenv("EDITOR");
	bool use_nvim = editor && std::string(editor) == "nvim";
	if (!(diffprog && *diffprog) && !which(use_nvim ? "nvim" : "vim"))
		return StepResult::skipped(std::string("pacdiff merges with ") + (use_nvim ? "nvim -d" : "vim -d") +
			", which is not installed; set DIFFPROG to another diff program");
	context.heading("Configuration files (pacdiff)");
	return context.run_all({{{*pacdiff, "--sudo"}}});
}

} // namespace upgrade_all
