// lyona-upgrade-all: shells, plugins, dotfiles and CLI extensions (#567).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [git] max_concurrency, repos,
//   pull_predefined, arguments, fetch_only, fallback_to_fetch_default;
//   [chezmoi] exclude_encrypted; [sheldon] quiet, verbose (names and
//   meanings). `topgrade -n --show-skipped` 18.0.0 (black-box, with fake
//   tools): which program each step looks for, the commands it runs, the
//   folders git_repos pulls by default (~/.config/{i3,fish,openbox,bspwm,
//   sway}), the files that mark antigen, zgenom, zplug, zinit, zi, Oh My
//   Bash, Bash-it, Oh My Fish, fish-plug and fundle, and that fish's
//   completions are regenerated with fish_update_completions.
// - Each tool's own documentation:
//   Atuin (crates/atuin/src/command/client/update.rs; dist-workspace.toml:
//   the standalone atuin-update is no longer shipped): `atuin update`, which
//   refuses "... only available when atuin was installed via the standalone
//   installer"; chezmoi (docs/reference/commands/update.md, source-path.md;
//   snippets/common-flags/exclude.md): `chezmoi update`,
//   `--exclude=encrypted`; Cinnamon (files/usr/bin/cinnamon-spice-updater):
//   `--update-all`; DankMaterialShell (core/cmd/dms/commands_common.go):
//   `dms plugins update --all`; Fossil (fossil-scm.org/home/help/all):
//   `fossil all sync`; Google Cloud CLI (`gcloud components update`,
//   `--quiet` for no prompts); getnf (README): `-U` updates every installed
//   Nerd Font; GitHub CLI (`gh extension upgrade --help`, `gh skill update
//   --help`): `gh extension upgrade --all`, `gh skill update --all` (a
//   preview command, so it may be missing); GNOME Shell
//   (data/dbus-interfaces/org.gnome.Shell.Extensions.xml): CheckForUpdates
//   "update all extensions for which updates are available"; Helm
//   (pkg/cmd/repo_update.go): `helm repo update`, refusing with "no
//   repositories found" when none are added; Hyprland wiki
//   (hyprland-plugins/using-plugins.md): `hyprpm update`; krew
//   (cmd/krew/cmd/upgrade.go): `kubectl krew upgrade` renews the index and
//   upgrades every plugin; maza (README): `sudo maza update`; myrepos (mr's
//   manual): `mr --directory DIR update`, which checks out missing
//   repositories first; Pearl (src/pearllib/parser.py, pearl.py,
//   system.py): `pearl update` with no names updates every installed
//   package, `--no-confirm` skips its questions; PowerShellGet
//   (Update-Module.md): with no names it updates every module installed
//   with Install-Module, asking first; `-Confirm:$false`, `-AcceptLicense`;
//   rcm (rcup(1)): `rcup` installs and updates the dotfiles, `-v` says what it
//   does; sheldon (README, src/cli/raw.rs): `sheldon lock --update`, the
//   global `--quiet` and `--verbose`, the config file at
//   $SHELDON_CONFIG_FILE or $SHELDON_CONFIG_DIR/plugins.toml (default
//   $XDG_CONFIG_HOME/sheldon); Spicetify (spicetify.go): `spicetify upgrade`
//   replaces the program and reapplies; tealdeer (src/cli.rs) and tlrc
//   (src/args.rs): `tldr --update`; tpm (docs/managing_plugins_via_cmd_line.md,
//   docs/changing_plugins_install_dir.md, scripts/helpers/plugin_functions.sh):
//   `bin/update_plugins all`, in TMUX_PLUGIN_MANAGER_PATH from tmux's global
//   environment (`tmux start-server; show-environment -g`; a leading ~ or
//   $HOME expanded), else under
//   $XDG_CONFIG_HOME/tmux/plugins when tmux.conf is there, else
//   ~/.tmux/plugins; tpack (cmd/tpack/update.go): `tpack update all`; yadm
//   (yadm(1)): `yadm pull`, the repository at $YADM_DATA/repo.git (default
//   ~/.local/share/yadm; ~/.config/yadm before yadm 3); Yazi (docs/cli.md): `ya pkg upgrade`; git
//   (git-pull(1): --ff-only, --rebase, --no-rebase and --squash are the ways
//   to reconcile, and --ff/--no-ff ask for a merge; with --rebase, --ff-only
//   still refuses a diverged branch, tried with git 2.56; git-fetch(1),
//   git-symbolic-ref(1); gitcli(7): long options may be abbreviated to a
//   unique prefix). zsh (zshall(1), STARTUP/SHUTDOWN FILES: .zshenv
//   is read first and may set ZDOTDIR, where .zshrc is then read).
// - Shell plugin managers: packer.nu (install.nu: the module at
//   $XDG_DATA_HOME/nushell/packer/start/packer.nu/api_layer/packer.nu,
//   `packer update`); zr (`zr +update`); antidote (antidote-update(1));
//   Antigen (wiki: `antigen selfupdate`, `antigen update`); zgenom
//   (`selfupdate`, `update`); zplug (`zplug update`); zinit (`self-update`,
//   `update --all`); zi (lib/_zi: the same); zimfw (README: ZIM_HOME,
//   default ${ZDOTDIR:-$HOME}/.zim; `zimfw upgrade`, `zimfw update`); Oh My
//   Zsh (README: scripts call $ZSH/tools/upgrade.sh, not `omz update`);
//   antibody (`antibody update`); Oh My Bash (tools/upgrade.sh reads $OSH);
//   Bash-it (docs/commands/update.rst: `bash-it update stable`, `--silent`
//   unattended); fisher (`fisher update`, from
//   $__fish_config_dir/fish_plugins); Oh My Fish (`omf update`); plug.fish
//   (v2 `plug update`; v3 README: $__fish_user_data_dir/plugins/plug.fish,
//   `plugin_update`); fundle (`fundle self-update`, `fundle update`).
#include "common.hpp"

#include <cstdlib>
#include <glob.h>
#include <set>
#include <sstream>
#include <unistd.h>

namespace upgrade_all {

namespace {

// The rest of the line of OUTPUT that starts with PREFIX: the marker lines a
// shell probe prints, whatever else its startup files print.
std::optional<std::string> marked(const std::string &output, const std::string &prefix)
{
	std::istringstream lines(output);
	std::string line;
	while (std::getline(lines, line))
		if (line.rfind(prefix, 0) == 0)
			return line.substr(prefix.size());
	return std::nullopt;
}

std::string env_or(const char *name, const std::string &fallback)
{
	const char *value = std::getenv(name);
	return value && *value ? std::string(value) : fallback;
}

std::string joined(const std::vector<std::string> &parts)
{
	std::string text;
	for (const auto &part : parts)
		text += (text.empty() ? "" : "; ") + part;
	return text;
}

bool blank(const std::string &text) { return text.find_first_not_of(" \t\r\n") == std::string::npos; }

// One part of a step that updates several things on its own: one failing does
// not stop the others.
struct Part {
	std::string name;
	std::vector<Command> commands;
};

// Runs each part under its own heading. Fails naming each part that failed;
// Ctrl-C stops at once.
StepResult run_each(const StepContext &context, const std::vector<Part> &parts)
{
	std::vector<std::string> failures;
	for (const auto &part : parts) {
		context.heading(part.name);
		StepResult result = context.run_all(part.commands);
		if (result.interrupted)
			return result;
		if (result.outcome == Outcome::Failed)
			failures.push_back(part.name + ": " + result.detail);
	}
	if (failures.empty())
		return StepResult::ok();
	return StepResult::failed(joined(failures));
}

// One command whose refusal (REFUSAL in its output) is a note, not a failure.
StepResult refusable(const StepContext &context, const std::string &title, const std::vector<std::string> &argv,
	const std::string &refusal, const std::string &note_text)
{
	context.heading(title);
	std::string note;
	StepResult failed;
	if (!run_refusable(context, argv, refusal, note_text, note, failed))
		return failed;
	StepResult result = StepResult::ok();
	result.detail = note;
	return result;
}

// Whether ARGV exits 0 (also in a dry run); Ctrl-C sets RESULT.
bool succeeds(const StepContext &context, const std::vector<std::string> &argv, StepResult &result, bool &stopped)
{
	Captured captured = context.executor.capture(argv, true);
	stopped = captured.exit.interrupted;
	if (stopped)
		result = StepResult::failed(display(argv) + " was stopped by Ctrl-C", true);
	return captured.ok();
}

const std::vector<std::pair<std::string, std::string>> kCLocale = {{"LC_ALL", "C"}};

// Whether ARGUMENT is OPTION or one of its abbreviations, at least MINIMUM
// characters long (gitcli(7): a long option may be shortened to a unique
// prefix), with or without "=value".
bool names(const std::string &argument, const std::string &option, std::size_t minimum)
{
	std::string name = argument.substr(0, argument.find('='));
	return name.size() >= minimum && option.rfind(name, 0) == 0;
}

// Whether git.arguments choose how git pull reconciles (git-pull(1)): the
// default --ff-only would still refuse a diverged branch, so it is left out.
// The shortest prefixes are unique among git pull's options; a later
// --no-squash takes back an earlier --squash.
bool reconciles(const std::vector<std::string> &arguments)
{
	bool chosen = false, squash = false;
	for (const auto &argument : arguments) {
		if (argument == "-r" || names(argument, "--rebase", 5) || names(argument, "--no-rebase", 8) ||
			names(argument, "--ff-only", 5) || argument == "--ff" || argument == "--no-ff")
			chosen = true;
		else if (names(argument, "--squash", 4))
			squash = true;
		else if (names(argument, "--no-squash", 7))
			squash = false;
	}
	return chosen || squash;
}

// The repositories git_repos looks at: the predefined folders, then each
// pattern of [git] repos, in order.
std::vector<std::string> git_candidates(const StepContext &context)
{
	std::vector<std::string> folders;
	if (config_bool(context.config, "git", "pull_predefined", true))
		for (const char *name : {"i3", "fish", "openbox", "bspwm", "sway"})
			folders.push_back(config_home() + "/" + name);
	for (auto pattern : config_strings(context.config, "git", "repos", {})) {
		pattern = expand_user_path(pattern);
		if (pattern.empty())
			continue;
		if (pattern[0] != '/' && !start_folder().empty())
			pattern = start_folder() + "/" + pattern;
		glob_t matches{};
		if (glob(pattern.c_str(), GLOB_BRACE, nullptr, &matches) == 0)
			for (std::size_t i = 0; i < matches.gl_pathc; ++i)
				folders.emplace_back(matches.gl_pathv[i]);
		globfree(&matches);
	}
	return folders;
}

constexpr const char *kZshProbe = "whence antidote >/dev/null && print -r -- lyona-has:antidote; "
				  "print -r -- \"lyona-zim:$ZIM_HOME\"; print -r -- \"lyona-zsh:$ZSH\"";
constexpr const char *kZshStartup = "print -r -- \"lyona-zdotdir:${ZDOTDIR:-$HOME}\"";
constexpr const char *kFishProbe = "echo \"lyona-config:$__fish_config_dir\"; "
				   "echo \"lyona-data:$__fish_user_data_dir\"; type -q fisher; and echo lyona-has:fisher";

} // namespace

StepResult step_atuin(const StepContext &context)
{
	// atuin-update: the standalone updater earlier installers put beside atuin.
	auto updater = which("atuin-update");
	auto atuin = updater ? updater : which("atuin");
	if (!atuin)
		return StepResult::skipped("neither atuin-update nor atuin is installed");
	Owner owner = owner_of(context, *atuin);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system(updater ? "atuin-update" : "atuin", *atuin);
	if (updater) {
		context.heading("Atuin");
		return context.run_all({{{*updater}}});
	}
	return refusable(context, "Atuin", {*atuin, "update"},
		"only available when atuin was installed via the standalone installer",
		"atuin was not installed by its standalone installer, so it was not updated");
}

StepResult step_chezmoi(const StepContext &context)
{
	auto chezmoi = which("chezmoi");
	if (!chezmoi)
		return not_installed("chezmoi");
	StepResult failed;
	auto source = read_output(context, {*chezmoi, "source-path"}, failed);
	if (!source)
		return failed;
	std::string folder = first_line(*source);
	if (folder.empty() || !is_dir(folder))
		return StepResult::skipped("chezmoi has no source folder (" + folder + ")");
	Command update{{*chezmoi, "update"}};
	if (config_bool(context.config, "chezmoi", "exclude_encrypted", false))
		update.argv.push_back("--exclude=encrypted");
	context.heading("chezmoi");
	return context.run_all({update});
}

StepResult step_cinnamon_spices(const StepContext &context)
{
	return one_command(context, "cinnamon-spice-updater", "Cinnamon spices", {"--update-all"});
}

StepResult step_dms_plugins(const StepContext &context)
{
	auto dms = which("dms");
	if (!dms)
		return not_installed("dms");
	StepResult failed;
	auto help = probe(context, {*dms, "plugins", "update", "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("--all") == std::string::npos)
		return StepResult::skipped("this dms cannot update all its plugins (no plugins update --all)");
	context.heading("DankMaterialShell plugins");
	return context.run_all({{{*dms, "plugins", "update", "--all"}}});
}

StepResult step_fossil(const StepContext &context)
{
	return one_command(context, "fossil", "Fossil", {"all", "sync"});
}

// A package's gcloud has its component manager turned off: the system step's.
StepResult step_gcloud(const StepContext &context)
{
	std::vector<std::string> arguments = {"components", "update"};
	if (context.yes)
		arguments.push_back("--quiet");
	return self_updating(context, "gcloud", "Google Cloud CLI", arguments);
}

StepResult step_getnf(const StepContext &context) { return one_command(context, "getnf", "getnf", {"-U"}); }

StepResult step_git_repos(const StepContext &context)
{
	auto git = which("git");
	if (!git)
		return not_installed("git");
	bool fetch_only = config_bool(context.config, "git", "fetch_only", false);
	bool fallback = config_bool(context.config, "git", "fallback_to_fetch_default", false);
	auto arguments = config_arguments(context.config, "git", "arguments", {});
	std::vector<Part> parts;
	std::vector<std::string> notes, failures;
	std::set<std::string> seen;
	auto failure = [&](const std::string &where, const std::vector<std::string> &argv, const Captured &captured) {
		std::string said = first_line(captured.error.empty() ? captured.output : captured.error);
		failures.push_back(where + ": " + display(argv) + " exited with " + std::to_string(captured.exit.status) +
			(said.empty() ? "" : " (" + said + ")"));
	};
	for (const auto &folder : git_candidates(context)) {
		if (!is_dir(folder))
			continue;
		// Its error output read apart, in the C locale (git translates its
		// messages): a folder that is no repository, or a bare one with no work
		// tree to pull into, says nothing; any other refusal (a repository git
		// will not trust) is a failure. The root comes from standard output
		// only, so a warning (or GIT_TRACE) cannot stand in for it.
		std::vector<std::string> toplevel = {*git, "-C", folder, "rev-parse", "--show-toplevel"};
		Captured top = context.executor.capture_apart(toplevel, kCLocale);
		if (top.exit.interrupted)
			return StepResult::failed("git rev-parse was stopped by Ctrl-C", true);
		if (!top.ok()) {
			if (top.error.find("not a git repository") == std::string::npos &&
				top.error.find("must be run in a work tree") == std::string::npos)
				failure(folder, toplevel, top);
			continue;
		}
		std::string root = first_line(top.output);
		if (root.empty() || !seen.insert(root).second)
			continue;
		std::vector<std::string> list = {*git, "-C", root, "remote"};
		Captured remotes = context.executor.capture_apart(list, kCLocale);
		if (remotes.exit.interrupted)
			return StepResult::failed("git remote was stopped by Ctrl-C", true);
		if (!remotes.ok()) {
			failure(root, list, remotes);
			continue;
		}
		if (blank(remotes.output)) {
			notes.push_back(root + " has no remote");
			continue;
		}
		Part part{root, {}};
		if (fetch_only) {
			part.commands.push_back({{*git, "-C", root, "fetch", "--recurse-submodules"}});
		} else {
			// Off the default branch, fetch the default branch into its local
			// ref (refused unless it fast-forwards) instead of pulling. Full
			// refs, so a tag of the same name cannot stand in for a branch.
			if (fallback) {
				std::istringstream words(remotes.output);
				std::string remote, name;
				while (words >> name)
					if (remote.empty() || name == "origin")
						remote = name;
				Captured branch = context.executor.capture({*git, "-C", root, "symbolic-ref", "--quiet", "HEAD"});
				Captured head = context.executor.capture(
					{*git, "-C", root, "symbolic-ref", "--quiet", "refs/remotes/" + remote + "/HEAD"});
				if (branch.exit.interrupted || head.exit.interrupted)
					return StepResult::failed("git symbolic-ref was stopped by Ctrl-C", true);
				std::string current = branch.ok() ? first_line(branch.output) : std::string();
				std::string remote_head = head.ok() ? first_line(head.output) : std::string();
				std::string prefix = "refs/remotes/" + remote + "/";
				std::string default_branch =
					remote_head.rfind(prefix, 0) == 0 ? remote_head.substr(prefix.size()) : std::string();
				if (default_branch.empty()) {
					notes.push_back(root + ": " + remote + "'s default branch is not known here (git remote set-head " +
						remote + " --auto), so its current branch is pulled");
				} else if (current != "refs/heads/" + default_branch) {
					std::string ref = "refs/heads/" + default_branch;
					// Not git.arguments: they are pull options (--rebase), which
					// git fetch refuses.
					part.commands.push_back({{*git, "-C", root, "fetch", remote, ref + ":" + ref}});
					parts.push_back(part);
					continue;
				}
			}
			Command pull{{*git, "-C", root, "pull"}};
			if (!reconciles(arguments))
				pull.argv.push_back("--ff-only");
			pull.argv.push_back("--recurse-submodules");
			part.commands.push_back(pull);
		}
		auto &argv = part.commands.back().argv;
		argv.insert(argv.end(), arguments.begin(), arguments.end());
		parts.push_back(part);
	}
	if (parts.empty() && failures.empty())
		return StepResult::skipped(
			"no git repositories with a remote to update" + (notes.empty() ? "" : " (" + joined(notes) + ")"));
	StepResult result = run_each(context, parts);
	if (result.interrupted)
		return result;
	if (result.outcome == Outcome::Failed)
		failures.push_back(result.detail);
	if (!failures.empty())
		return StepResult::failed(joined(failures) + (notes.empty() ? "" : " (" + joined(notes) + ")"));
	result.detail = joined(notes);
	return result;
}

StepResult step_github_cli_extensions(const StepContext &context)
{
	auto gh = which("gh");
	if (!gh)
		return not_installed("gh");
	StepResult failed;
	auto listed = read_output(context, {*gh, "extension", "list"}, failed);
	if (!listed)
		return failed;
	if (blank(*listed))
		return StepResult::skipped("no gh extensions are installed");
	context.heading("GitHub CLI extensions");
	return context.run_all({{{*gh, "extension", "upgrade", "--all"}}});
}

StepResult step_github_cli_skills(const StepContext &context)
{
	auto gh = which("gh");
	if (!gh)
		return not_installed("gh");
	StepResult failed;
	bool stopped = false;
	if (!succeeds(context, {*gh, "skill", "update", "--help"}, failed, stopped))
		return stopped ? failed : StepResult::skipped("this gh has no skill command");
	context.heading("GitHub CLI skills");
	return context.run_all({{{*gh, "skill", "update", "--all"}}});
}

StepResult step_gnome_shell_extensions(const StepContext &context)
{
	auto gdbus = which("gdbus");
	if (!gdbus)
		return not_installed("gdbus");
	bool gnome = false;
	std::istringstream desktops(env_or("XDG_CURRENT_DESKTOP", ""));
	std::string desktop;
	while (std::getline(desktops, desktop, ':'))
		gnome = gnome || desktop == "GNOME";
	if (!gnome)
		return StepResult::skipped("the desktop is not GNOME (XDG_CURRENT_DESKTOP)");
	StepResult failed;
	auto names = read_output(context,
		{*gdbus, "call", "--session", "--dest", "org.freedesktop.DBus", "--object-path", "/org/freedesktop/DBus",
			"--method", "org.freedesktop.DBus.ListActivatableNames"},
		failed);
	if (!names)
		return failed;
	if (names->find("'org.gnome.Shell.Extensions'") == std::string::npos)
		return StepResult::skipped("GNOME Shell's extensions service is not on the session bus");
	context.heading("GNOME Shell extensions");
	return context.run_all({{{*gdbus, "call", "--session", "--dest", "org.gnome.Shell.Extensions", "--object-path",
		"/org/gnome/Shell/Extensions", "--method", "org.gnome.Shell.Extensions.CheckForUpdates"}}});
}

StepResult step_helm(const StepContext &context)
{
	auto helm = which("helm");
	if (!helm)
		return not_installed("helm");
	return refusable(context, "Helm", {*helm, "repo", "update"}, "no repositories found",
		"Helm has no repositories to update");
}

StepResult step_hyprpm(const StepContext &context) { return one_command(context, "hyprpm", "hyprpm", {"update"}); }

StepResult step_krew(const StepContext &context)
{
	return one_command(context, "kubectl-krew", "krew", {"upgrade"});
}

// maza rewrites /etc/hosts.
StepResult step_maza(const StepContext &context)
{
	auto maza = which("maza");
	if (!maza)
		return not_installed("maza");
	context.heading("maza");
	return context.run_all({{{*maza, "update"}, true}});
}

StepResult step_myrepos(const StepContext &context)
{
	auto mr = which("mr");
	if (!mr)
		return not_installed("mr");
	if (!is_file(home() + "/.mrconfig"))
		return StepResult::skipped("mr has no ~/.mrconfig");
	context.heading("myrepos");
	return context.run_all({{{*mr, "--directory", home(), "update"}}});
}

StepResult step_pearl(const StepContext &context)
{
	if (context.yes)
		return one_command(context, "pearl", "Pearl", {"--no-confirm", "update"});
	return one_command(context, "pearl", "Pearl", {"update"});
}

StepResult step_powershell(const StepContext &context)
{
	// -Force would reinstall every module, so -y answers the questions instead.
	std::string update = context.yes ? "Update-Module -Confirm:$false -AcceptLicense" : "Update-Module";
	return one_command(context, "pwsh", "PowerShell modules", {"-NoProfile", "-Command", update});
}

StepResult step_rcm(const StepContext &context) { return one_command(context, "rcup", "rcm", {"-v"}); }

StepResult step_sheldon(const StepContext &context)
{
	auto sheldon = which("sheldon");
	if (!sheldon)
		return not_installed("sheldon");
	std::string file =
		env_or("SHELDON_CONFIG_FILE", env_or("SHELDON_CONFIG_DIR", config_home() + "/sheldon") + "/plugins.toml");
	// Without it, sheldon would offer to make one.
	if (!is_file(file))
		return StepResult::skipped("sheldon has no plugins.toml (" + file + ")");
	Command lock{{*sheldon}};
	if (config_bool(context.config, "sheldon", "quiet", false))
		lock.argv.push_back("--quiet");
	if (config_bool(context.config, "sheldon", "verbose", false))
		lock.argv.push_back("--verbose");
	lock.argv.insert(lock.argv.end(), {"lock", "--update"});
	context.heading("sheldon");
	return context.run_all({lock});
}

StepResult step_shell(const StepContext &context)
{
	std::vector<Part> parts;
	std::vector<std::string> notes, failures;
	auto add = [&](const std::string &name, Command command) { parts.push_back({name, {std::move(command)}}); };
	// A dry run starts no shell: its startup files are the user's code. What
	// only a shell can say is then left unchecked, and said so.
	bool dry = context.executor.dry();
	// What a shell says to SCRIPT, or nothing: a shell that cannot run is that
	// shell's failure, and the others still update. Ctrl-C sets STOPPED.
	std::optional<StepResult> stopped;
	auto ask = [&](const char *shell, const std::vector<std::string> &argv) -> std::optional<std::string> {
		StepResult failed;
		auto answer = probe(context, argv, failed);
		if (!answer) {
			if (failed.interrupted)
				stopped = failed;
			else
				failures.push_back(std::string(shell) + ": " + failed.detail);
		}
		return answer;
	};

	if (auto nu = which("nu")) {
		std::string packer = data_home() + "/nushell/packer/start/packer.nu/api_layer/packer.nu";
		// A single-quoted Nushell string has no escapes.
		if (is_file(packer) && packer.find('\'') == std::string::npos)
			add("packer.nu", {{*nu, "-c", "use '" + packer + "'; packer update"}});
	}

	if (auto zsh = which("zsh")) {
		// .zshenv may set ZDOTDIR, which a non-interactive zsh reads alone.
		std::optional<std::string> startup;
		if (dry)
			notes.push_back("dry run: zsh's startup files were not read, so ZDOTDIR from .zshenv and antidote "
					"were not checked");
		else
			startup = ask("zsh", {*zsh, "-c", kZshStartup});
		if (stopped)
			return *stopped;
		std::string zdotdir = startup ? marked(*startup, "lyona-zdotdir:").value_or("") : std::string();
		if (zdotdir.empty())
			zdotdir = env_or("ZDOTDIR", home());
		if ((dry || startup) && is_file(zdotdir + "/.zshrc")) {
			// One interactive zsh reads .zshrc for what only it knows: whether
			// antidote is loaded, and where zim and Oh My Zsh were put.
			std::optional<std::string> answer;
			if (!dry)
				answer = ask("zsh", {*zsh, "-i", "-c", kZshProbe});
			if (stopped)
				return *stopped;
			if (dry || answer) {
				std::string said = answer.value_or("");
				auto in_zsh = [&](const std::string &script) { return Command{{*zsh, "-i", "-c", script}}; };
				if (which("zr"))
					add("zr", in_zsh("zr +update"));
				if (marked(said, "lyona-has:antidote"))
					add("antidote", in_zsh("antidote update"));
				if (is_file(home() + "/antigen.zsh"))
					add("Antigen", in_zsh("antigen selfupdate && antigen update"));
				if (is_dir(zdotdir + "/.zgenom"))
					add("zgenom", in_zsh("zgenom selfupdate && zgenom update"));
				if (is_dir(env_or("ZPLUG_HOME", home() + "/.zplug")))
					add("zplug", in_zsh("zplug update"));
				if (is_dir(data_home() + "/zinit"))
					add("zinit", in_zsh("zinit self-update && zinit update --all"));
				if (is_dir(home() + "/.zi"))
					add("zi", in_zsh("zi self-update && zi update --all"));
				std::string zim = marked(said, "lyona-zim:").value_or("");
				if (zim.empty())
					zim = env_or("ZIM_HOME", zdotdir + "/.zim");
				if (is_file(zim + "/zimfw.zsh"))
					add("zim", in_zsh("zimfw upgrade && zimfw update"));
				std::string omz = marked(said, "lyona-zsh:").value_or("");
				if (omz.empty())
					omz = env_or("ZSH", home() + "/.oh-my-zsh");
				if (is_file(omz + "/tools/upgrade.sh")) {
					Command upgrade{{*zsh, omz + "/tools/upgrade.sh"}};
					upgrade.env = {{"ZSH", omz}};
					add("Oh My Zsh", upgrade);
				}
			}
		}
	}
	if (auto antibody = which("antibody"))
		add("antibody", {{*antibody, "update"}});

	if (auto bash = which("bash")) {
		std::string osh = env_or("OSH", home() + "/.oh-my-bash");
		if (is_file(osh + "/tools/upgrade.sh")) {
			Command upgrade{{*bash, osh + "/tools/upgrade.sh"}};
			upgrade.env = {{"OSH", osh}};
			add("Oh My Bash", upgrade);
		}
		if (is_file(env_or("BASH_IT", home() + "/.bash_it") + "/bash_it.sh"))
			add("Bash-it", {{*bash, "-i", "-c", context.yes ? "bash-it update stable --silent" : "bash-it update stable"}});
	}

	if (auto fish = which("fish")) {
		std::optional<std::string> answer;
		if (dry)
			notes.push_back("dry run: fish's startup files were not read, so its folders and fisher were not checked");
		else
			answer = ask("fish", {*fish, "-c", kFishProbe});
		if (stopped)
			return *stopped;
		if (dry || answer) {
			std::string said = answer.value_or("");
			std::string config = marked(said, "lyona-config:").value_or("");
			std::string data = marked(said, "lyona-data:").value_or("");
			if (config.empty())
				config = config_home() + "/fish";
			if (data.empty())
				data = data_home() + "/fish";
			auto in_fish = [&](const std::string &script) { return Command{{*fish, "-c", script}}; };
			if (marked(said, "lyona-has:fisher") && is_file(config + "/fish_plugins"))
				add("fisher", in_fish("fisher update"));
			if (is_file(env_or("OMF_PATH", data_home() + "/omf") + "/pkg/omf/functions/omf.fish"))
				add("Oh My Fish", in_fish("omf update"));
			if (is_file(data + "/plug/kidonng/fish-plug/functions/plug.fish"))
				add("fish-plug", in_fish("plug update"));
			if (is_file(data + "/plugins/plug.fish/functions/plugin_update.fish"))
				add("plug.fish", in_fish("plugin_update"));
			if (is_dir(config + "/fundle"))
				add("fundle", in_fish("fundle self-update && fundle update"));
			add("fish completions", in_fish("fish_update_completions"));
		}
	}

	std::string noted = notes.empty() ? "" : " (" + joined(notes) + ")";
	if (parts.empty() && failures.empty())
		return StepResult::skipped("no shell plugin manager found" + noted);
	StepResult result = run_each(context, parts);
	if (result.interrupted)
		return result;
	if (result.outcome == Outcome::Failed)
		failures.push_back(result.detail);
	if (!failures.empty())
		return StepResult::failed(joined(failures) + noted);
	result.detail = joined(notes);
	return result;
}

StepResult step_spicetify(const StepContext &context)
{
	auto spicetify = which("spicetify");
	if (!spicetify)
		spicetify = which("spicetify-cli");
	if (!spicetify)
		return not_installed("spicetify");
	Owner owner = owner_of(context, *spicetify);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("spicetify", *spicetify);
	context.heading("Spicetify");
	return context.run_all({{{*spicetify, "upgrade"}}});
}

StepResult step_tldr(const StepContext &context) { return one_command(context, "tldr", "tldr", {"--update"}); }

StepResult step_tmux(const StepContext &context)
{
	// tpm's own folder setting lives in tmux's global environment, set by
	// tmux.conf; tpm reads it the same way. Not in a dry run, which runs no
	// startup file.
	std::string plugins, unasked;
	auto tmux = which("tmux");
	if (tmux && context.executor.dry())
		unasked = " (dry run: tmux was not asked for TMUX_PLUGIN_MANAGER_PATH, so only the default folder was checked)";
	if (tmux && !context.executor.dry()) {
		StepResult failed;
		auto said = probe(context, {*tmux, "start-server", ";", "show-environment", "-g", "TMUX_PLUGIN_MANAGER_PATH"},
			failed);
		if (!said && failed.interrupted)
			return failed;
		if (said)
			plugins = marked(*said, "TMUX_PLUGIN_MANAGER_PATH=").value_or("");
		// As tpm expands it: a leading ~ or $HOME.
		if (plugins.rfind("$HOME", 0) == 0)
			plugins = home() + plugins.substr(5);
		plugins = expand_user_path(plugins);
		while (plugins.size() > 1 && plugins.back() == '/')
			plugins.pop_back();
	}
	if (plugins.empty()) {
		std::string xdg = config_home() + "/tmux";
		plugins = is_file(xdg + "/tmux.conf") ? xdg + "/plugins" : home() + "/.tmux/plugins";
	}
	std::string update = plugins + "/tpm/bin/update_plugins";
	if (!is_file(update) || access(update.c_str(), X_OK) != 0)
		return StepResult::skipped("tpm is not installed (no " + update + ")" + unasked);
	context.heading("tmux plugins");
	return context.run_all({{{update, "all"}}});
}

StepResult step_tpack(const StepContext &context) { return one_command(context, "tpack", "tpack", {"update", "all"}); }

StepResult step_yadm(const StepContext &context)
{
	auto yadm = which("yadm");
	if (!yadm)
		return not_installed("yadm");
	// yadm 3 keeps it in its data folder; yadm 2 kept it in its config folder.
	std::string repository = data_home() + "/yadm/repo.git";
	if (!is_dir(repository) && !is_dir(config_home() + "/yadm/repo.git"))
		return StepResult::skipped("yadm has no repository (" + repository + ")");
	context.heading("yadm");
	return context.run_all({{{*yadm, "pull"}}});
}

StepResult step_yazi(const StepContext &context) { return one_command(context, "ya", "Yazi", {"pkg", "upgrade"}); }

} // namespace upgrade_all
