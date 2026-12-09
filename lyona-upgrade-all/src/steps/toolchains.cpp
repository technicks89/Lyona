// lyona-upgrade-all: other language toolchains (#564).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [composer] self_update; [go]
//   gup_exclude; [julia] startup_file; [zigup] target_versions (default
//   ["master"]), cleanup;
//   [cargo] git (default true), quiet, locked; [rustup] channels; [mise]
//   bump, jobs, interactive, quiet, silent, verbose; [linux] enable_tlmgr
//   (names and meanings).
// - Each tool's own documentation or --help:
//   aqua (aquaproj.github.io): `aqua update-aqua` (`aqua update` edits
//   aqua.yaml, so it is not run); asdf (asdf-vm.com): `asdf plugin update
//   --all`; bob (github.com/MordechaiHadad/bob): `bob update --all`;
//   cargo-update (github.com/nabijaczleweli/cargo-update): `cargo
//   install-update -a`, `-g`, `-q`, `--locked`; choosenim
//   (github.com/nim-lang/choosenim): `choosenim update self`, `update
//   stable`; Composer (getcomposer.org/doc/03-cli.md): `composer global
//   update`, `self-update`, `--no-interaction`; dotnet
//   (learn.microsoft.com, dotnet tool update): `dotnet tool update --global
//   --all`; elan (its CLI definition, src/elan-cli/elan_mode.rs): `elan self
//   update` (it has no top-level update); Flutter
//   (docs.flutter.dev/release/upgrade): `flutter upgrade` (no --force is
//   documented, so Topgrade's [flutter] force is not read); RubyGems
//   (guides.rubygems.org command reference, and update_command.rb: no names
//   updates every gem): `gem update`, `gem update --system`; GHCup
//   (haskell.org/ghcup/guide): `ghcup upgrade`; gup (github.com/nao1215/gup):
//   `gup update --exclude=A,B`; go-global-update; haxelib
//   (lib.haxe.org/documentation/using-haxelib): `haxelib [--always] update`;
//   Julia Pkg: `julia [--startup-file=no] -e 'using Pkg; Pkg.update()'`;
//   juliaup (github.com/JuliaLang/juliaup): `juliaup self update`, `juliaup
//   update`; MiKTeX (docs.miktex.org/manual/miktex-packages): `miktex
//   packages update`; mise (mise.jdx.dev/cli/upgrade, /cli/self-update):
//   `mise self-update [-y]`, `mise upgrade [--bump] [--jobs N]
//   [--interactive] [--quiet] [--silent] [--verbose]`, `mise plugins update`
//   (/cli/plugins/update); `mise doctor --json` (/cli/doctor; it exits 1 when
//   it finds a problem) has self_update_available, false when a package
//   manager installed mise (src/cli/doctor/mod.rs, src/cli/self_update.rs); opam
//   (opam.ocaml.org/doc/Usage): `opam update`, `opam upgrade [-y]`;
//   PlatformIO (docs.platformio.org, cmd_upgrade): `pio upgrade`; raco
//   (docs.racket-lang.org/pkg/cmdline): `raco pkg update --all`, `--auto`
//   (dependencies without asking); rustup
//   (rust-lang.github.io/rustup): `rustup update [CHANNEL...]`; SDKMAN
//   (sdkman.io/usage): `sdk selfupdate`, `sdk update`, `sdk upgrade`, from
//   $SDKMAN_DIR/bin/sdkman-init.sh; `sdk upgrade` asks "Use prescribed
//   default version(s)? (Y/n)" and reads the answer from stdin
//   (src/main/bash/sdkman-upgrade.sh); Stack (docs.haskellstack.org): `stack
//   upgrade`; tlmgr(1) (TeX Live's POD, via manpages.debian.org): `tlmgr update --self
//   --all`; Typst
//   (github.com/typst/typst): `typst update`; vcpkg (learn.microsoft.com,
//   vcpkg upgrade): `vcpkg upgrade --no-dry-run`; zigup
//   (github.com/marler8997/zigup): `zigup fetch V`, `keep V`, `clean` (it has
//   no --install-dir or --path-link, so Topgrade's keys for them are not
//   read); zvm
//   (github.com/tristanisham/zvm): `zvm upgrade`.
#include "common.hpp"

#include <cstdlib>
#include <filesystem>

namespace fs = std::filesystem;

namespace upgrade_all {

namespace {

// The common shape: the tool updates itself, and only when the user can
// replace it.
StepResult self_updating(const StepContext &context, const char *program, const char *title,
	std::vector<std::string> arguments)
{
	auto tool = which(program);
	if (!tool)
		return not_installed(program);
	Owner owner = owner_of(context, *tool);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system(program, *tool);
	Command command{{*tool}};
	command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
	context.heading(title);
	return context.run_all({command});
}

// The other common shape: one command that updates what the tool manages.
StepResult one_command(const StepContext &context, const char *program, const char *title,
	std::vector<std::string> arguments)
{
	auto tool = which(program);
	if (!tool)
		return not_installed(program);
	Command command{{*tool}};
	command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
	context.heading(title);
	return context.run_all({command});
}

} // namespace

// `aqua` is also JetBrains Aqua's launcher (the jetbrains_aqua step); the
// version manager's --help lists update-aqua.
StepResult step_aqua(const StepContext &context)
{
	auto aqua = which("aqua");
	if (!aqua)
		return not_installed("aqua");
	StepResult failed;
	auto help = probe(context, {*aqua, "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("update-aqua") == std::string::npos)
		return StepResult::skipped("aqua is not the aqua version manager (JetBrains Aqua? the jetbrains_aqua step)");
	return self_updating(context, "aqua", "aqua", {"update-aqua"});
}

StepResult step_asdf(const StepContext &context)
{
	return one_command(context, "asdf", "asdf plugins", {"plugin", "update", "--all"});
}

StepResult step_bob(const StepContext &context)
{
	return one_command(context, "bob", "bob (Neovim versions)", {"update", "--all"});
}

StepResult step_cargo(const StepContext &context)
{
	auto cargo = which("cargo");
	if (!cargo)
		return not_installed("cargo");
	auto plugin = which("cargo-install-update");
	if (!plugin) {
		const char *cargo_home = std::getenv("CARGO_HOME");
		std::string candidate = (cargo_home && *cargo_home ? std::string(cargo_home) : home() + "/.cargo") +
			"/bin/cargo-install-update";
		plugin = which(candidate);
	}
	if (!plugin)
		return StepResult::skipped("cargo-update is not installed (cargo install cargo-update)");
	Command update{{*cargo, "install-update", "-a"}};
	if (config_bool(context.config, "cargo", "git", true))
		update.argv.push_back("-g");
	if (config_bool(context.config, "cargo", "quiet", false))
		update.argv.push_back("-q");
	if (config_bool(context.config, "cargo", "locked", false))
		update.argv.push_back("--locked");
	context.heading("cargo install-update");
	return context.run_all({update});
}

StepResult step_choosenim(const StepContext &context)
{
	auto choosenim = which("choosenim");
	if (!choosenim)
		return not_installed("choosenim");
	context.heading("choosenim (Nim)");
	std::vector<Command> commands;
	Owner owner = owner_of(context, *choosenim);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User)
		commands.push_back({{*choosenim, "update", "self"}});
	commands.push_back({{*choosenim, "update", "stable"}});
	return context.run_all(commands);
}

StepResult step_composer(const StepContext &context)
{
	auto composer = which("composer");
	if (!composer)
		return not_installed("composer");
	context.heading("Composer");
	std::vector<Command> commands;
	Owner owner = config_bool(context.config, "composer", "self_update", true) ? owner_of(context, *composer)
										  : Owner::System;
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User)
		commands.push_back({{*composer, "self-update"}});
	Command update{{*composer, "global", "update"}};
	if (context.yes)
		update.argv.push_back("--no-interaction");
	commands.push_back(update);
	return context.run_all(commands);
}

StepResult step_dotnet(const StepContext &context)
{
	return one_command(context, "dotnet", ".NET global tools", {"tool", "update", "--global", "--all"});
}

StepResult step_elan(const StepContext &context)
{
	return self_updating(context, "elan", "elan (Lean)", {"self", "update"});
}

StepResult step_flutter(const StepContext &context)
{
	return self_updating(context, "flutter", "Flutter", {"upgrade"});
}

StepResult step_gem(const StepContext &context) { return one_command(context, "gem", "Ruby gems", {"update"}); }

StepResult step_ghcup(const StepContext &context) { return self_updating(context, "ghcup", "GHCup", {"upgrade"}); }

StepResult step_go(const StepContext &context)
{
	if (auto gup = which("gup")) {
		Command update{{*gup, "update"}};
		auto exclude = config_strings(context.config, "go", "gup_exclude", {});
		if (!exclude.empty()) {
			std::string joined;
			for (const auto &name : exclude)
				joined += (joined.empty() ? "" : ",") + name;
			update.argv.push_back("--exclude=" + joined);
		}
		context.heading("Go binaries (gup)");
		return context.run_all({update});
	}
	if (auto updater = which("go-global-update")) {
		context.heading("Go binaries (go-global-update)");
		return context.run_all({{{*updater}}});
	}
	if (!which("go"))
		return not_installed("go");
	return StepResult::skipped("neither gup nor go-global-update is installed");
}

StepResult step_haxelib(const StepContext &context)
{
	auto haxelib = which("haxelib");
	if (!haxelib)
		return not_installed("haxelib");
	Command update{{*haxelib}};
	if (context.yes)
		update.argv.push_back("--always");
	update.argv.push_back("update");
	context.heading("haxelib");
	return context.run_all({update});
}

StepResult step_julia(const StepContext &context)
{
	auto julia = which("julia");
	if (!julia)
		return not_installed("julia");
	Command update{{*julia}};
	if (!config_bool(context.config, "julia", "startup_file", true))
		update.argv.push_back("--startup-file=no");
	update.argv.insert(update.argv.end(), {"-e", "using Pkg; Pkg.update()"});
	context.heading("Julia packages");
	return context.run_all({update});
}

StepResult step_juliaup(const StepContext &context)
{
	auto juliaup = which("juliaup");
	if (!juliaup)
		return not_installed("juliaup");
	context.heading("juliaup");
	std::vector<Command> commands;
	Owner owner = owner_of(context, *juliaup);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User)
		commands.push_back({{*juliaup, "self", "update"}});
	commands.push_back({{*juliaup, "update"}});
	return context.run_all(commands);
}

StepResult step_miktex(const StepContext &context)
{
	return one_command(context, "miktex", "MiKTeX packages", {"packages", "update"});
}

StepResult step_mise(const StepContext &context)
{
	auto mise = which("mise");
	if (!mise)
		return not_installed("mise");
	context.heading("mise");
	std::vector<Command> commands;
	// mise says whether it can update itself: doctor's JSON, read whatever
	// its exit status, as doctor exits 1 for unrelated problems.
	Captured doctor = context.executor.capture({*mise, "doctor", "--json"});
	if (doctor.exit.interrupted)
		return StepResult::failed("mise doctor --json was stopped by Ctrl-C", true);
	std::string json = doctor.output;
	std::erase_if(json, [](char c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r'; });
	bool can_self_update = json.find("\"self_update_available\":true") != std::string::npos;
	Owner owner = can_self_update ? owner_of(context, *mise) : Owner::System;
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User) {
		Command self{{*mise, "self-update"}};
		if (context.yes)
			self.argv.push_back("-y");
		commands.push_back(self);
	}
	commands.push_back({{*mise, "plugins", "update"}});
	Command upgrade{{*mise, "upgrade"}};
	const Config &config = context.config;
	if (config_bool(config, "mise", "bump", false))
		upgrade.argv.push_back("--bump");
	if (int jobs = config_int(config, "mise", "jobs", 0); jobs > 0)
		upgrade.argv.insert(upgrade.argv.end(), {"--jobs", std::to_string(jobs)});
	for (const char *flag : {"interactive", "quiet", "silent", "verbose"}) {
		if (config_bool(config, "mise", flag, false))
			upgrade.argv.push_back(std::string("--") + flag);
	}
	commands.push_back(upgrade);
	return context.run_all(commands);
}

StepResult step_opam(const StepContext &context)
{
	auto opam = which("opam");
	if (!opam)
		return not_installed("opam");
	Command upgrade{{*opam, "upgrade"}};
	if (context.yes)
		upgrade.argv.push_back("-y");
	context.heading("opam");
	return context.run_all({{{*opam, "update"}}, upgrade});
}

StepResult step_platformio_core(const StepContext &context)
{
	auto pio = which("pio");
	if (!pio)
		pio = which("platformio");
	if (!pio)
		return not_installed("PlatformIO Core (pio)");
	Owner owner = owner_of(context, *pio);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("pio", *pio);
	context.heading("PlatformIO Core");
	return context.run_all({{{*pio, "upgrade"}}});
}

StepResult step_raco(const StepContext &context)
{
	std::vector<std::string> arguments = {"pkg", "update", "--all"};
	if (context.yes)
		arguments.push_back("--auto");
	return one_command(context, "raco", "Racket packages", arguments);
}

StepResult step_ruby_gems(const StepContext &context)
{
	auto gem = which("gem");
	if (!gem)
		return not_installed("gem");
	Owner owner = owner_of(context, *gem);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return StepResult::skipped("RubyGems comes with the system's Ruby (" + *gem + "): the system step updates it");
	context.heading("RubyGems");
	return context.run_all({{{*gem, "update", "--system"}}});
}

StepResult step_rustup(const StepContext &context)
{
	auto channels = config_strings(context.config, "rustup", "channels", {});
	std::vector<std::string> arguments = {"update"};
	arguments.insert(arguments.end(), channels.begin(), channels.end());
	return one_command(context, "rustup", "rustup toolchains", arguments);
}

StepResult step_sdkman(const StepContext &context)
{
	const char *dir_env = std::getenv("SDKMAN_DIR");
	std::string dir = dir_env && *dir_env ? std::string(dir_env) : home() + "/.sdkman";
	std::error_code error;
	if (!fs::is_regular_file(dir + "/bin/sdkman-init.sh", error))
		return StepResult::skipped("SDKMAN! is not installed (no " + dir + "/bin/sdkman-init.sh)");
	auto bash = which("bash");
	if (!bash)
		return not_installed("bash");
	// sdk is a shell function, defined by its init script.
	context.heading("SDKMAN!");
	// With -y, sdk upgrade's one question is answered on its stdin (bash's own
	// printf, so nothing else is needed), whatever SDKMAN's config file says.
	std::string upgrade = context.yes ? "printf 'y\\n' | sdk upgrade" : "sdk upgrade";
	return context.run_all({{{*bash, "-c",
		"source \"$1/bin/sdkman-init.sh\" && sdk selfupdate && sdk update && " + upgrade, "bash", dir}}});
}

StepResult step_stack(const StepContext &context) { return self_updating(context, "stack", "Stack", {"upgrade"}); }

StepResult step_tlmgr(const StepContext &context)
{
	if (!config_bool(context.config, "linux", "enable_tlmgr", false))
		return StepResult::skipped("off unless linux.enable_tlmgr = true");
	auto tlmgr = which("tlmgr");
	if (!tlmgr)
		return not_installed("tlmgr");
	Command update{{*tlmgr, "update", "--self", "--all"}};
	// Only whether its folder can be written decides sudo (tlmgr updates
	// itself; this step is opt-in), not whether a package owns it.
	update.sudo = !folder_writable(*tlmgr);
	context.heading("TeX Live (tlmgr)");
	return context.run_all({update});
}

StepResult step_typst(const StepContext &context) { return self_updating(context, "typst", "Typst", {"update"}); }

StepResult step_vcpkg(const StepContext &context)
{
	return one_command(context, "vcpkg", "vcpkg packages", {"upgrade", "--no-dry-run"});
}

StepResult step_zigup(const StepContext &context)
{
	auto zigup = which("zigup");
	if (!zigup)
		return not_installed("zigup");
	const Config &config = context.config;
	std::vector<std::string> base = {*zigup};
	auto versions = config_strings(config, "zigup", "target_versions", {"master"});
	bool cleanup = config_bool(config, "zigup", "cleanup", false);
	std::vector<Command> commands;
	auto with = [&](std::vector<std::string> more) {
		Command command{base};
		command.argv.insert(command.argv.end(), more.begin(), more.end());
		return command;
	};
	for (const auto &version : versions) {
		commands.push_back(with({"fetch", version}));
		if (cleanup)
			commands.push_back(with({"keep", version}));
	}
	if (cleanup)
		commands.push_back(with({"clean"}));
	context.heading("zigup (Zig)");
	return context.run_all(commands);
}

StepResult step_zvm(const StepContext &context) { return self_updating(context, "zvm", "zvm (Zig)", {"upgrade"}); }

} // namespace upgrade_all
