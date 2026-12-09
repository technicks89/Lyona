// lyona-upgrade-all: JavaScript toolchains (#564).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [npm] use_sudo, [yarn] use_sudo,
//   [deno] version and no_delta, [viteplus] use_sudo (names and meanings);
//   `topgrade -n --only node`: it skips npm when npm's global folder belongs
//   to another user and use_sudo is not set.
// - npm-update(1) (docs.npmjs.com): `npm update -g`; npm-root(1): `npm root -g`;
//   npm-prefix(1): `npm prefix -g`; config(7): `prefix`, "the location to
//   install global items", set on the command line as --prefix.
// - pnpm's own source (crates/cli/src/cli_args/self_update.rs): under
//   Corepack, self-update fails with ERR_PNPM_CANT_SELF_UPDATE_IN_COREPACK;
//   pnpm.io/cli/self-update: in a project that pins pnpm it updates the pin.
// - pnpm (pnpm.io/cli/update, /cli/self-update): `pnpm update -g`,
//   `pnpm self-update`.
// - Yarn 1 (classic.yarnpkg.com/en/docs/cli/global): `yarn global upgrade`;
//   Yarn 2 and later have no global packages.
// - Bun (bun.sh/docs/installation, /docs/cli/update): `bun upgrade`,
//   `bun update -g`.
// - Deno (docs.deno.com/runtime/reference/cli/upgrade): `deno upgrade`
//   [stable|rc|canary], `--version`, `--no-delta`.
// - Volta (docs.volta.sh/reference/list, /reference/install; the plain
//   format from its own source, src/command/list/plain.rs):
//   `volta list --format plain`, `volta install NAME@latest`.
// - Vite+ (viteplus.dev/guide/upgrade, /guide/package-management/global-packages):
//   `vp upgrade`, `vp update -g`.
#include "common.hpp"

#include <sstream>

#include <sys/stat.h>
#include <unistd.h>

namespace upgrade_all {

StepResult step_node(const StepContext &context)
{
	auto npm = which("npm");
	if (!npm)
		return not_installed("npm");
	StepResult failed;
	auto root = read_output(context, {*npm, "root", "-g"}, failed);
	if (!root)
		return failed;
	std::string folder = first_line(*root);
	struct stat info {};
	bool sudo = config_bool(context.config, "npm", "use_sudo", false);
	if (stat(folder.c_str(), &info) != 0)
		return StepResult::skipped("npm's global folder (" + folder + ") does not exist: no global packages");
	if (info.st_uid != geteuid() && !sudo)
		return StepResult::skipped("npm's global folder (" + folder +
			") belongs to another user; set npm.use_sudo = true to update it with sudo");
	Command update{{*npm, "update", "-g"}};
	if (info.st_uid != geteuid()) {
		// sudo resets the environment, so root's npm could pick another
		// prefix (one in the user's ~/.npmrc, say): name the one found.
		auto prefix = read_output(context, {*npm, "prefix", "-g"}, failed);
		if (!prefix)
			return failed;
		update.argv.insert(update.argv.end(), {"--prefix", first_line(*prefix)});
		update.sudo = true;
	}
	context.heading("npm global packages");
	return context.run_all({update});
}

StepResult step_pnpm(const StepContext &context)
{
	auto pnpm = which("pnpm");
	if (!pnpm)
		return not_installed("pnpm");
	context.heading("pnpm");
	std::string note;
	Owner owner = owner_of(context, *pnpm);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User) {
		StepResult failed;
		if (!run_refusable(context, {*pnpm, "self-update"}, "CANT_SELF_UPDATE_IN_COREPACK",
			    "pnpm runs through Corepack, so it was not updated here", note, failed))
			return failed;
	}
	StepResult result = context.run_all({{{*pnpm, "update", "-g"}}});
	if (result.outcome == Outcome::Ok && !note.empty())
		result.detail = note;
	return result;
}

StepResult step_yarn(const StepContext &context)
{
	auto yarn = which("yarn");
	if (!yarn)
		return not_installed("yarn");
	StepResult failed;
	auto version = read_output(context, {*yarn, "--version"}, failed);
	if (!version)
		return failed;
	std::string text = first_line(*version);
	if (text.rfind("1.", 0) != 0)
		return StepResult::skipped("Yarn " + text + " has no global packages (only Yarn 1 does)");
	context.heading("Yarn global packages");
	Command upgrade{{*yarn, "global", "upgrade"}};
	upgrade.sudo = config_bool(context.config, "yarn", "use_sudo", false);
	return context.run_all({upgrade});
}

StepResult step_bun(const StepContext &context)
{
	auto bun = which("bun");
	if (!bun)
		return not_installed("bun");
	Owner owner = owner_of(context, *bun);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("bun", *bun);
	context.heading("Bun");
	return context.run_all({{{*bun, "upgrade"}}});
}

StepResult step_bun_packages(const StepContext &context)
{
	auto bun = which("bun");
	if (!bun)
		return not_installed("bun");
	context.heading("Bun global packages");
	return context.run_all({{{*bun, "update", "-g"}}});
}

StepResult step_deno(const StepContext &context)
{
	auto deno = which("deno");
	if (!deno)
		return not_installed("deno");
	Owner owner = owner_of(context, *deno);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("deno", *deno);
	Command upgrade{{*deno, "upgrade"}};
	std::string version = config_string(context.config, "deno", "version", "");
	if (version == "stable" || version == "rc" || version == "canary")
		upgrade.argv.push_back(version);
	else if (!version.empty())
		upgrade.argv.insert(upgrade.argv.end(), {"--version", version});
	if (config_bool(context.config, "deno", "no_delta", false))
		upgrade.argv.push_back("--no-delta");
	context.heading("Deno");
	return context.run_all({upgrade});
}

StepResult step_volta_packages(const StepContext &context)
{
	auto volta = which("volta");
	if (!volta)
		return not_installed("volta");
	StepResult failed;
	auto listed = read_output(context, {*volta, "list", "--format", "plain"}, failed);
	if (!listed)
		return failed;
	// Plain lines for the user's own (default) packages:
	// "package NAME@VERSION / BINARIES / node@V npm@built-in (default)".
	// A project's packages ("(current @ PATH)") and fetched ones
	// ("(fetched)") are not global, so they are left alone. A scoped name
	// starts with @, so the version is after the last @.
	std::vector<Command> commands;
	std::istringstream lines(*listed);
	std::string line;
	while (std::getline(lines, line)) {
		std::istringstream words(line);
		std::string kind, package;
		if (!(words >> kind >> package) || kind != "package" || !line.ends_with(" (default)"))
			continue;
		auto at = package.rfind('@');
		std::string name = at == 0 || at == std::string::npos ? package : package.substr(0, at);
		commands.push_back({{*volta, "install", name + "@latest"}});
	}
	if (commands.empty()) {
		StepResult result = StepResult::ok();
		result.detail = "no global packages";
		return result;
	}
	context.heading("Volta packages");
	return context.run_all(commands);
}

StepResult step_vite_plus(const StepContext &context)
{
	auto vp = which("vp");
	if (!vp)
		return not_installed("Vite+ (vp)");
	context.heading("Vite+");
	std::vector<Command> commands;
	Owner owner = owner_of(context, *vp);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User)
		commands.push_back({{*vp, "upgrade"}});
	Command update{{*vp, "update", "-g"}};
	update.sudo = config_bool(context.config, "viteplus", "use_sudo", false);
	commands.push_back(update);
	return context.run_all(commands);
}

} // namespace upgrade_all
