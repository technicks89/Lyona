// lyona-upgrade-all: the step registry (#563, D-37).
//
// Clean-room: see executor.hpp.
#include "steps.hpp"
#include "steps/common.hpp"

namespace upgrade_all {

StepResult StepContext::run_all(const std::vector<Command> &commands) const
{
	for (const auto &command : commands) {
		Exit exit = executor.run(command);
		// Ctrl-C fails the step even when the command then exited 0, so the
		// next command does not start without the user's say.
		if (exit.interrupted)
			return StepResult::failed(display(command.argv) + " was stopped by Ctrl-C", true);
		if (!exit.ok() && !command.may_fail)
			return StepResult::failed(display(command.argv) + " exited with " + std::to_string(exit.status));
	}
	return StepResult::ok();
}

const std::vector<Step> &implemented_steps()
{
	// The default order: Lyona first (D-37 decision 4), then the packages.
	// Then the toolchains (#564); custom commands are added after these by the
	// runner.
	static const std::vector<Step> steps = {
		{"lyona", "Lyona", step_lyona},
		{"self_update", "lyona-upgrade-all", step_self_update},
		{"system", "System update", step_system},
		{"system", "Pi-hole", step_pihole},
		// Language toolchains (#564), by name.
		{"aqua", "aqua", step_aqua},
		{"asdf", "asdf", step_asdf},
		{"bob", "bob", step_bob},
		{"bun", "Bun", step_bun},
		{"bun_packages", "Bun packages", step_bun_packages},
		{"cargo", "cargo", step_cargo},
		{"choosenim", "choosenim", step_choosenim},
		{"composer", "Composer", step_composer},
		{"conda", "conda", step_conda},
		{"deno", "Deno", step_deno},
		{"dotnet", ".NET tools", step_dotnet},
		{"elan", "elan", step_elan},
		{"flutter", "Flutter", step_flutter},
		{"gem", "Ruby gems", step_gem},
		{"ghcup", "GHCup", step_ghcup},
		{"go", "Go binaries", step_go},
		{"haxelib", "haxelib", step_haxelib},
		{"julia", "Julia packages", step_julia},
		{"juliaup", "juliaup", step_juliaup},
		{"mamba", "mamba", step_mamba},
		{"miktex", "MiKTeX", step_miktex},
		{"mise", "mise", step_mise},
		{"node", "npm", step_node},
		{"opam", "opam", step_opam},
		{"pip3", "pip", step_pip3},
		{"pip_review", "pip-review", step_pip_review},
		{"pip_review_local", "pip-review (local)", step_pip_review_local},
		{"pipupgrade", "pipupgrade", step_pipupgrade},
		{"pipx", "pipx", step_pipx},
		{"pipxu", "pipxu", step_pipxu},
		{"pixi", "pixi", step_pixi},
		{"platformio_core", "PlatformIO Core", step_platformio_core},
		{"pnpm", "pnpm", step_pnpm},
		{"poetry", "Poetry", step_poetry},
		{"pyenv", "pyenv", step_pyenv},
		{"raco", "Racket packages", step_raco},
		{"ruby_gems", "RubyGems", step_ruby_gems},
		{"rustup", "rustup", step_rustup},
		{"rye", "Rye", step_rye},
		{"sdkman", "SDKMAN!", step_sdkman},
		{"stack", "Stack", step_stack},
		{"tlmgr", "TeX Live", step_tlmgr},
		{"typst", "Typst", step_typst},
		{"uv", "uv", step_uv},
		{"vcpkg", "vcpkg", step_vcpkg},
		{"vite_plus", "Vite+", step_vite_plus},
		{"volta_packages", "Volta packages", step_volta_packages},
		{"yarn", "Yarn", step_yarn},
		{"zigup", "zigup", step_zigup},
		{"zvm", "zvm", step_zvm},
	};
	return steps;
}

} // namespace upgrade_all
