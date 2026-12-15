// lyona-upgrade-all: the system step, Arch packages (#563, D-37 decision 4).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0, [linux]: the key names
//   arch_package_manager (and its allowed values), show_arch_news and the
//   *_arguments keys.
// - pacman(8): -Syu upgrades, -Sc removes old package files, --noconfirm.
// - paru(8) and yay(8): -Syu upgrades repository and AUR packages and asks for
//   sudo itself; -Pw / --news prints unread Arch news; --noconfirm.
// - pikaur(1), trizen(1): -Syu, --noconfirm; both ask for sudo themselves.
// - aura(8): -Syu (repository, as root) and -Au (AUR packages); --noconfirm.
//   Its package cache is pacman's, so -c cleans it with pacman -Sc.
// - pamac(8): `pamac upgrade`, --no-confirm; asks for authorization itself.
// - garuda-update (Garuda Linux's own wrapper): runs as the user, elevates
//   itself; --noconfirm.
// - Shelly: see upgrade_commands (#594).
// - pacdiff(8), pacman-contrib: -o lists .pacnew/.pacsave files.
// - Pi-hole's documentation: `pihole -up` updates Pi-hole, as root.
//
// Only one helper (or pacman) runs per run, chosen in the fixed order below.
// Settings > System uses yay, else pacman (D-26); this step deliberately
// differs (SPEC, lyona-upgrade-all section).
#include "../steps.hpp"

#include <array>
#include <iostream>
#include <sstream>

namespace upgrade_all {

namespace {

struct Helper {
	const char *key;     // arch_package_manager value
	const char *program; // what is looked up on PATH
	bool autodetected;   // whether autodetect picks it
};

// The documented autodetect order: the distribution's own wrapper first, then
// the AUR helpers, then Shelly (#594: last, so an installed AUR helper still
// wins; Topgrade 18.0.0's autodetect never picks Shelly, black box, but #594
// asks for it).
constexpr std::array<Helper, 8> helpers = {{
	{"garuda_update", "garuda-update", true},
	{"paru", "paru", true},
	{"yay", "yay", true},
	{"pikaur", "pikaur", true},
	{"pamac", "pamac", true},
	{"trizen", "trizen", true},
	{"aura", "aura", true},
	{"shelly", "shelly", true},
}};

std::vector<std::string> arguments_for(const Config &config, const char *key)
{
	auto found = config.helper_arguments.find(key);
	if (found == config.helper_arguments.end())
		return {};
	return found->second;
}

void append(std::vector<std::string> &to, const std::vector<std::string> &more)
{
	to.insert(to.end(), more.begin(), more.end());
}

std::vector<Command> upgrade_commands(const std::string &key, const std::string &program, const StepContext &context)
{
	const Config &config = context.config;
	std::vector<Command> commands;
	auto yes = [&](std::vector<std::string> &argv, const char *flag) {
		if (context.yes)
			argv.push_back(flag);
	};

	if (key == "pacman") {
		Command upgrade{{program, "-Syu"}, true};
		yes(upgrade.argv, "--noconfirm");
		commands.push_back(upgrade);
		if (context.cleanup) {
			Command clean{{program, "-Sc"}, true};
			yes(clean.argv, "--noconfirm");
			commands.push_back(clean);
		}
	} else if (key == "paru" || key == "yay") {
		if (config.show_arch_news) {
			// News only: whatever it exits with (no unread news may be a
			// non-zero exit), the upgrade still runs.
			Command news{{program, "-Pw"}};
			news.read_only = true;
			news.may_fail = true;
			commands.push_back(news);
		}
		Command upgrade{{program, "-Syu"}};
		append(upgrade.argv, arguments_for(config, "yay_arguments"));
		yes(upgrade.argv, "--noconfirm");
		commands.push_back(upgrade);
		if (context.cleanup) {
			Command clean{{program, "-Sc"}};
			yes(clean.argv, "--noconfirm");
			commands.push_back(clean);
		}
	} else if (key == "pikaur" || key == "trizen") {
		Command upgrade{{program, "-Syu"}};
		append(upgrade.argv, arguments_for(config, key == "pikaur" ? "pikaur_arguments" : "trizen_arguments"));
		yes(upgrade.argv, "--noconfirm");
		commands.push_back(upgrade);
		if (context.cleanup) {
			Command clean{{program, "-Sc"}};
			yes(clean.argv, "--noconfirm");
			commands.push_back(clean);
		}
	} else if (key == "pamac") {
		Command upgrade{{program, "upgrade"}};
		append(upgrade.argv, arguments_for(config, "pamac_arguments"));
		yes(upgrade.argv, "--no-confirm");
		commands.push_back(upgrade);
		if (context.cleanup) {
			Command clean{{program, "clean"}};
			yes(clean.argv, "--no-confirm");
			commands.push_back(clean);
		}
	} else if (key == "aura") {
		Command repo{{program, "-Syu"}, true};
		append(repo.argv, arguments_for(config, "aura_pacman_arguments"));
		yes(repo.argv, "--noconfirm");
		commands.push_back(repo);
		Command aur{{program, "-Au"}};
		append(aur.argv, arguments_for(config, "aura_aur_arguments"));
		yes(aur.argv, "--noconfirm");
		commands.push_back(aur);
		if (context.cleanup) {
			// aura's repository side is pacman's: its package cache.
			auto pacman = which("pacman");
			Command clean{{pacman ? *pacman : "pacman", "-Sc"}, true};
			yes(clean.argv, "--noconfirm");
			commands.push_back(clean);
		}
	} else if (key == "shelly") {
		// Shelly (Seafoam-Labs/Shelly-ALPM, README and Shelly.Cli.Zig
		// src/cli/parser.zig): `shelly news`, `shelly sync`, then `shelly
		// upgrade all`, which also upgrades Flatpaks and AppImages unless
		// its DisableFlatpakUpdateCheck/DisableAppImageUpdateCheck settings
		// say not; --no-confirm (-n) answers its prompts. It asks for root
		// itself. Black box: Topgrade 18.0.0 runs the same three, with
		// shelly_arguments after `upgrade all`. Its cache cleaning is its own
		// (DisableCacheClean), so -c adds nothing. Whether its news marks
		// the news read is not documented, so unlike paru's -Pw a dry run
		// does not run it.
		if (config.show_arch_news) {
			Command news{{program, "news"}};
			news.may_fail = true;
			commands.push_back(news);
		}
		commands.push_back({{program, "sync"}});
		Command upgrade{{program, "upgrade", "all"}};
		append(upgrade.argv, arguments_for(config, "shelly_arguments"));
		yes(upgrade.argv, "--no-confirm");
		commands.push_back(upgrade);
	} else if (key == "garuda_update") {
		Command upgrade{{program}};
		// garuda-update's own option, before a "--" that hands the rest to
		// pacman in the configured arguments.
		yes(upgrade.argv, "--noconfirm");
		append(upgrade.argv, arguments_for(config, "garuda_update_arguments"));
		commands.push_back(upgrade);
	}
	return commands;
}

} // namespace

StepResult step_system(const StepContext &context)
{
	auto pacman = which("pacman");
	if (!pacman)
		return StepResult::skipped("pacman is not installed: not an Arch system");

	const std::string &choice = context.config.arch_package_manager;
	std::string key;
	std::string program;
	if (choice == "autodetect") {
		for (const auto &helper : helpers) {
			if (!helper.autodetected)
				continue;
			if (auto found = which(helper.program)) {
				key = helper.key;
				program = *found;
				break;
			}
		}
		if (key.empty()) {
			key = "pacman";
			program = *pacman;
		}
	} else if (choice == "pacman") {
		key = "pacman";
		program = *pacman;
	} else {
		const Helper *chosen = nullptr;
		for (const auto &helper : helpers) {
			if (choice == helper.key)
				chosen = &helper;
		}
		if (!chosen)
			return StepResult::failed("linux.arch_package_manager = \"" + choice +
				"\" is not one this version runs (autodetect, pacman, garuda_update, paru, yay, pikaur, pamac, trizen, aura, "
				"shelly)");
		auto found = which(chosen->program);
		if (!found)
			return StepResult::failed("linux.arch_package_manager picks " + choice + ", but " + chosen->program +
				" is not installed");
		key = chosen->key;
		program = *found;
	}

	context.heading("Arch packages (" + key + ")");
	StepResult result = context.run_all(upgrade_commands(key, program, context));
	if (result.outcome != Outcome::Ok)
		return result;

	if (context.config.show_distribution_summary) {
		if (which("pacdiff")) {
			Captured listed = context.executor.capture({"pacdiff", "-o"});
			if (listed.exit.interrupted)
				return StepResult::failed("pacdiff -o was stopped by Ctrl-C", true);
			if (listed.ok() && !listed.output.empty()) {
				std::cout << "Configuration files to merge (pacdiff):\n" << listed.output;
				if (listed.output.back() != '\n')
					std::cout << '\n';
			}
		}
	}
	return result;
}

StepResult step_pihole(const StepContext &context)
{
	if (!which("pihole"))
		return StepResult::skipped("pihole is not installed");
	context.heading("Pi-hole");
	return context.run_all({{{"pihole", "-up"}, true}});
}

} // namespace upgrade_all
