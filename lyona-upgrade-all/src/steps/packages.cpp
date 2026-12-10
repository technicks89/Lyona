// lyona-upgrade-all: package managers beside pacman (#566).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [brew] autoremove, fetch_head;
//   [flatpak] use_sudo; [pkgfile] enable; [linux] nix_env_arguments,
//   home_manager_arguments; [misc] nix_handler (names and meanings).
//   `topgrade -n --show-skipped` 18.0.0 (black-box, with fake tools): the
//   program names each step looks for (am or appman, app-manager, zb,
//   install-release, dkp-pacman), and that Gear Lever is its Flatpak.
// - AM/AppMan (github.com/ivan-hc/AM, APP-MANAGER): `update`/`-u`;
//   `reinstall` reinstalls only the programs whose install script changed.
// - AppManager (github.com/kem-a/AppManager): `app-manager --update-all`.
// - bin (github.com/marcosnils/bin): `bin update`.
// - Homebrew (docs.brew.sh/Manpage): `brew update`, `brew upgrade --formula`,
//   `--fetch-HEAD`, `brew autoremove`.
// - cpak (github.com/Containerpak/cpak): `cpak update`, `cpak self-update`.
// - devkitPro pacman: a pacman (pacman(8): -Syu, --noconfirm).
// - falconf (github.com/GideonBear/falconf): `falconf sync` runs what other
//   machines recorded.
// - Flatpak (flatpak-update(1), flatpak/flatpak doc/flatpak-update.xml):
//   `flatpak update --user`, `--system`, `-y`; the system installation asks
//   polkit itself.
// - Gear Lever (github.com/mijorus/gearlever, src/Cli.py): `flatpak run
//   it.mijorus.gearlever --update --all`.
// - GNU Guix manual (doc/guix.texi, codeberg.org/guix/guix): `guix pull`,
//   `guix package --upgrade`, and that the pulled guix is
//   ~/.config/guix/current/bin/guix (guix/utils.scm config-directory:
//   $XDG_CONFIG_HOME, else ~/.config).
// - Home Manager manual: `home-manager switch`; nh (github.com/nix-community/
//   nh): `nh home switch`.
// - install-release (github.com/Rishang/install-release): `upgrade`.
// - LURE (github.com/Arsen6331/lure, upgrade.go): `lure upgrade`; it elevates
//   itself with sudo or doas.
// - Nix manual (nix-env.html, nix3-profile-upgrade, nix3-config-show, the
//   use-xdg-base-directories setting, src/nix/upgrade-nix.md) and
//   src/nix/upgrade-nix.cc (the profile is found from nix-env on PATH, and
//   must have manifest.nix, not manifest.json):
//   `nix-channel --update`, `nix-env --upgrade`; a profile with manifest.json
//   is `nix profile`'s, upgraded with `nix profile upgrade --all`; `nix
//   upgrade-nix` (as root for the multi-user install, `--profile`).
// - pacdef (github.com/steven-omaha/pacdef, archived): `pacdef version`,
//   `pacdef package sync [--noconfirm]` installs the managed packages.
// - pkgfile(1): `--update` (as root).
// - pkgit (codeberg.org/RealFCC/pkgit): `pkgit -u` (--update).
// - snapd (dirs/dirs.go: /run/snapd.socket): `snap refresh`, as root.
// - soar (github.com/pkgforge/soar, README, crates/soar-cli/src/cli.rs):
//   `soar sync`, `soar update`, `soar self update [-y]`.
// - stew (github.com/marwanhawari/stew): `stew upgrade --all`.
// - zerobrew (github.com/zerobrewhq/zerobrew): `zb update` refreshes the
//   formula index, `zb upgrade` upgrades; it does not update zerobrew.
#include "common.hpp"

#include <cstdlib>
#include <filesystem>
#include <sstream>

namespace fs = std::filesystem;

namespace upgrade_all {

namespace {

bool exists(const std::string &path)
{
	std::error_code error;
	return fs::exists(path, error);
}

// The first of NAMES on PATH, and which name it was.
std::optional<std::pair<std::string, std::string>> first_found(std::initializer_list<const char *> names)
{
	for (const char *name : names) {
		if (auto found = which(name))
			return std::make_pair(std::string(name), *found);
	}
	return std::nullopt;
}

// A tool that updates what it manages with fixed commands.
StepResult simple(const StepContext &context, const char *program, const char *title,
	std::vector<std::vector<std::string>> argument_lists)
{
	auto tool = which(program);
	if (!tool)
		return not_installed(program);
	std::vector<Command> commands;
	for (auto &arguments : argument_lists) {
		Command command{{*tool}};
		command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
		commands.push_back(command);
	}
	context.heading(title);
	return context.run_all(commands);
}

} // namespace

StepResult step_am(const StepContext &context)
{
	auto found = first_found({"am", "appman"});
	if (!found)
		return StepResult::skipped("neither am nor appman is installed");
	const std::string &am = found->second;
	context.heading(found->first == "am" ? "AM" : "AppMan");
	return context.run_all({{{am, "-u"}}, {{am, "reinstall"}}});
}

StepResult step_app_manager(const StepContext &context)
{
	return simple(context, "app-manager", "AppManager", {{"--update-all"}});
}

StepResult step_bin(const StepContext &context) { return simple(context, "bin", "bin", {{"update"}}); }

StepResult step_brew_formula(const StepContext &context)
{
	auto brew = which("brew");
	if (!brew)
		return not_installed("brew");
	Command upgrade{{*brew, "upgrade", "--formula"}};
	if (config_bool(context.config, "brew", "fetch_head", false))
		upgrade.argv.push_back("--fetch-HEAD");
	std::vector<Command> commands{{{*brew, "update"}}, upgrade};
	if (config_bool(context.config, "brew", "autoremove", false))
		commands.push_back({{*brew, "autoremove"}});
	context.heading("Homebrew formulae");
	return context.run_all(commands);
}

StepResult step_cpak(const StepContext &context)
{
	auto cpak = which("cpak");
	if (!cpak)
		return not_installed("cpak");
	std::vector<Command> commands;
	Owner owner = owner_of(context, *cpak);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User)
		commands.push_back({{*cpak, "self-update"}});
	commands.push_back({{*cpak, "update"}});
	context.heading("cpak");
	return context.run_all(commands);
}

StepResult step_dkp_pacman(const StepContext &context)
{
	auto pacman = which("dkp-pacman");
	if (!pacman)
		return not_installed("dkp-pacman");
	Command command{{*pacman, "-Syu"}, true};
	if (context.yes)
		command.argv.push_back("--noconfirm");
	context.heading("devkitPro packages");
	return context.run_all({command});
}

StepResult step_falconf(const StepContext &context) { return simple(context, "falconf", "falconf", {{"sync"}}); }

StepResult step_flatpak(const StepContext &context)
{
	auto flatpak = which("flatpak");
	if (!flatpak)
		return not_installed("flatpak");
	Command user{{*flatpak, "update", "--user"}};
	// Without sudo, Flatpak asks polkit for the system installation itself.
	Command system{{*flatpak, "update", "--system"}, config_bool(context.config, "flatpak", "use_sudo", false)};
	if (context.yes) {
		user.argv.push_back("-y");
		system.argv.push_back("-y");
	}
	context.heading("Flatpak");
	return context.run_all({user, system});
}

StepResult step_gearlever(const StepContext &context)
{
	auto flatpak = which("flatpak");
	if (!flatpak)
		return not_installed("flatpak");
	Captured info = context.executor.capture({*flatpak, "info", "it.mijorus.gearlever"});
	if (info.exit.interrupted)
		return StepResult::failed("flatpak info was stopped by Ctrl-C", true);
	if (!info.ok())
		return StepResult::skipped("Gear Lever (Flatpak it.mijorus.gearlever) is not installed");
	context.heading("Gear Lever AppImages");
	return context.run_all({{{*flatpak, "run", "it.mijorus.gearlever", "--update", "--all"}}});
}

StepResult step_guix(const StepContext &context)
{
	auto guix = which("guix");
	if (!guix)
		return not_installed("guix");
	// `guix pull` puts the new guix in $XDG_CONFIG_HOME/guix/current/bin;
	// the upgrade must use it, not the one found before (the manual: `hash
	// guix`). It is there once the pull has run.
	const char *config = std::getenv("XDG_CONFIG_HOME");
	std::string current = (config && *config ? std::string(config) : home() + "/.config") + "/guix/current/bin/guix";
	context.heading("Guix");
	return context.run_all({{{*guix, "pull"}},
		{{"/bin/sh", "-c", "if [ -x \"$1\" ]; then exec \"$1\" package --upgrade; fi; exec \"$2\" package --upgrade",
			"sh", current, *guix}}});
}

StepResult step_home_manager(const StepContext &context)
{
	// misc.nix_handler: nh always (nh), home-manager always (vanilla), or nh
	// when it is installed (autodetect). linux.home_manager_arguments are
	// home-manager's (nh takes another form, and its flake from NH_FLAKE or
	// NH_HOME_FLAKE), so with autodetect they pick home-manager.
	std::string handler = config_string(context.config, "misc", "nix_handler", "autodetect");
	auto home_manager = which("home-manager");
	auto nh = which("nh");
	auto arguments = config_arguments(context.config, "linux", "home_manager_arguments", {});
	bool use_nh = handler == "nh" || (handler == "autodetect" && nh && (arguments.empty() || !home_manager));
	Command command;
	if (use_nh) {
		if (!nh)
			return not_installed("nh");
		command.argv = {*nh, "home", "switch"};
	} else {
		if (!home_manager)
			return not_installed("home-manager");
		command.argv = {*home_manager, "switch"};
		command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
	}
	context.heading("Home Manager");
	return context.run_all({command});
}

StepResult step_install_release(const StepContext &context)
{
	return simple(context, "install-release", "Install Release", {{"upgrade"}});
}

StepResult step_lure(const StepContext &context) { return simple(context, "lure", "LURE", {{"upgrade"}}); }

StepResult step_nix(const StepContext &context)
{
	auto nix = which("nix");
	if (!nix)
		return not_installed("nix");
	std::vector<Command> commands;
	// Nix itself, as upgrade-nix allows it: it finds the profile from where
	// nix-env is (PROFILE/bin/nix-env), which must be nix-env's (manifest.nix)
	// and not `nix profile`'s (manifest.json). pacman's /usr/bin is the
	// system step's.
	auto nix_env = which("nix-env");
	std::string profile = nix_env ? fs::path(*nix_env).parent_path().parent_path().string() : std::string();
	if (!profile.empty() && exists(profile + "/manifest.nix") && !exists(profile + "/manifest.json")) {
		if (profile == system_path("/nix/var/nix/profiles/default")) {
			// As root, the daemon profile's own nix, never one found on the
			// user's PATH (#580).
			Command upgrade{{profile + "/bin/nix", "upgrade-nix", "--profile", profile}, true};
			upgrade.fixed_program = true;
			commands.push_back(upgrade);
		} else
			commands.push_back({{*nix, "upgrade-nix"}});
	}
	// The user's packages, in the active profile (~/.nix-profile, or the XDG
	// one with use-xdg-base-directories): `nix profile` keeps a manifest.json
	// there, nix-env a manifest.nix.
	Captured xdg = context.executor.capture(
		{*nix, "--extra-experimental-features", "nix-command", "config", "show", "use-xdg-base-directories"});
	if (xdg.exit.interrupted)
		return StepResult::failed("nix config show was stopped by Ctrl-C", true);
	std::string profile_dir = home() + "/.nix-profile";
	if (xdg.ok() && first_line(xdg.output) == "true") {
		const char *state = std::getenv("XDG_STATE_HOME");
		profile_dir = (state && *state ? std::string(state) : home() + "/.local/state") + "/nix/profile";
	}
	if (exists(profile_dir + "/manifest.json")) {
		commands.push_back(
			{{*nix, "--extra-experimental-features", "nix-command flakes", "profile", "upgrade", "--all"}});
	} else {
		if (auto channel = which("nix-channel"))
			commands.push_back({{*channel, "--update"}});
		if (auto env = which("nix-env")) {
			Command upgrade{{*env, "--upgrade"}};
			auto extra = config_arguments(context.config, "linux", "nix_env_arguments", {});
			upgrade.argv.insert(upgrade.argv.end(), extra.begin(), extra.end());
			commands.push_back(upgrade);
		}
	}
	if (commands.empty())
		return StepResult::skipped("nix is not from Nix's installer, and neither nix-channel nor nix-env is installed");
	context.heading("Nix");
	return context.run_all(commands);
}

StepResult step_pacdef(const StepContext &context)
{
	auto pacdef = which("pacdef");
	if (!pacdef)
		return not_installed("pacdef");
	StepResult failed;
	auto version = probe(context, {*pacdef, "version"}, failed);
	if (!version)
		return failed;
	// "pacdef 1.6.0": 1.0 and later have `package sync`.
	std::istringstream words(first_line(*version));
	std::string name, number;
	words >> name >> number;
	if (name != "pacdef" || number.empty() || number[0] < '1' || number[0] > '9')
		return StepResult::skipped("pacdef before 1.0 is not supported (`pacdef version` printed \"" +
			first_line(*version) + "\")");
	Command sync{{*pacdef, "package", "sync"}};
	if (context.yes)
		sync.argv.push_back("--noconfirm");
	context.heading("pacdef");
	return context.run_all({sync});
}

StepResult step_pkgfile(const StepContext &context)
{
	if (!config_bool(context.config, "pkgfile", "enable", false))
		return StepResult::skipped("off unless pkgfile.enable = true");
	auto pkgfile = which("pkgfile");
	if (!pkgfile)
		return not_installed("pkgfile");
	context.heading("pkgfile database");
	return context.run_all({{{*pkgfile, "--update"}, true}});
}

StepResult step_pkgit(const StepContext &context) { return simple(context, "pkgit", "pkgit", {{"-u"}}); }

StepResult step_snap(const StepContext &context)
{
	auto snap = which("snap");
	if (!snap)
		return not_installed("snap");
	if (!exists(system_path("/run/snapd.socket")))
		return StepResult::skipped("snapd is not running (no /run/snapd.socket)");
	context.heading("Snap");
	return context.run_all({{{*snap, "refresh"}, true}});
}

StepResult step_soar(const StepContext &context)
{
	auto soar = which("soar");
	if (!soar)
		return not_installed("soar");
	std::vector<Command> commands{{{*soar, "sync"}}, {{*soar, "update"}}};
	Owner owner = owner_of(context, *soar);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User) {
		Command self{{*soar, "self", "update"}};
		if (context.yes)
			self.argv.push_back("-y");
		commands.push_back(self);
	}
	context.heading("soar");
	return context.run_all(commands);
}

StepResult step_stew(const StepContext &context) { return simple(context, "stew", "stew", {{"upgrade", "--all"}}); }

StepResult step_zerobrew(const StepContext &context)
{
	return simple(context, "zb", "zerobrew", {{"update"}, {"upgrade"}});
}

} // namespace upgrade_all
