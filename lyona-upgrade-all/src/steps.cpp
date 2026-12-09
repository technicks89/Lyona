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
		// Language toolchains (#564), by name, each run in the home folder.
		{"aqua", "aqua", in_home<step_aqua>},
		{"asdf", "asdf", in_home<step_asdf>},
		{"bob", "bob", in_home<step_bob>},
		{"bun", "Bun", in_home<step_bun>},
		{"bun_packages", "Bun packages", in_home<step_bun_packages>},
		{"cargo", "cargo", in_home<step_cargo>},
		{"choosenim", "choosenim", in_home<step_choosenim>},
		{"composer", "Composer", in_home<step_composer>},
		{"conda", "conda", in_home<step_conda>},
		{"deno", "Deno", in_home<step_deno>},
		{"dotnet", ".NET tools", in_home<step_dotnet>},
		{"elan", "elan", in_home<step_elan>},
		{"flutter", "Flutter", in_home<step_flutter>},
		{"gem", "Ruby gems", in_home<step_gem>},
		{"ghcup", "GHCup", in_home<step_ghcup>},
		{"go", "Go binaries", in_home<step_go>},
		{"haxelib", "haxelib", in_home<step_haxelib>},
		{"julia", "Julia packages", in_home<step_julia>},
		{"juliaup", "juliaup", in_home<step_juliaup>},
		{"mamba", "mamba", in_home<step_mamba>},
		{"miktex", "MiKTeX", in_home<step_miktex>},
		{"mise", "mise", in_home<step_mise>},
		{"node", "npm", in_home<step_node>},
		{"opam", "opam", in_home<step_opam>},
		{"pip3", "pip", in_home<step_pip3>},
		{"pip_review", "pip-review", in_home<step_pip_review>},
		{"pip_review_local", "pip-review (local)", in_home<step_pip_review_local>},
		{"pipupgrade", "pipupgrade", in_home<step_pipupgrade>},
		{"pipx", "pipx", in_home<step_pipx>},
		{"pipxu", "pipxu", in_home<step_pipxu>},
		{"pixi", "pixi", in_home<step_pixi>},
		{"platformio_core", "PlatformIO Core", in_home<step_platformio_core>},
		{"pnpm", "pnpm", in_home<step_pnpm>},
		{"poetry", "Poetry", in_home<step_poetry>},
		{"pyenv", "pyenv", in_home<step_pyenv>},
		{"raco", "Racket packages", in_home<step_raco>},
		{"ruby_gems", "RubyGems", in_home<step_ruby_gems>},
		{"rustup", "rustup", in_home<step_rustup>},
		{"rye", "Rye", in_home<step_rye>},
		{"sdkman", "SDKMAN!", in_home<step_sdkman>},
		{"stack", "Stack", in_home<step_stack>},
		{"tlmgr", "TeX Live", in_home<step_tlmgr>},
		{"typst", "Typst", in_home<step_typst>},
		{"uv", "uv", in_home<step_uv>},
		{"vcpkg", "vcpkg", in_home<step_vcpkg>},
		{"vite_plus", "Vite+", in_home<step_vite_plus>},
		{"volta_packages", "Volta packages", in_home<step_volta_packages>},
		{"yarn", "Yarn", in_home<step_yarn>},
		{"zigup", "zigup", in_home<step_zigup>},
		{"zvm", "zvm", in_home<step_zvm>},
	};
	return steps;
}

} // namespace upgrade_all
