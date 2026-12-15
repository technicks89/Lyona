// lyona-upgrade-all: the step registry (#563, D-37).
//
// Clean-room: see executor.hpp.
#include "steps.hpp"
#include "steps/common.hpp"

#include <algorithm>

namespace upgrade_all {

StepResult StepContext::run_all(const std::vector<Command> &commands) const
{
	for (const auto &command : commands) {
		Exit exit = executor.run(command);
		// Ctrl-C fails the step even when the command then exited 0, so the
		// next command does not start without the user's say.
		if (exit.interrupted)
			return StepResult::failed(display(command.argv) + " was stopped by Ctrl-C", true);
		bool also_ok = std::find(command.also_ok.begin(), command.also_ok.end(), exit.status) != command.also_ok.end();
		if (!exit.ok() && !also_ok && !command.may_fail)
			return StepResult::failed(display(command.argv) + " exited with " + std::to_string(exit.status));
	}
	return StepResult::ok();
}

const std::vector<Step> &implemented_steps()
{
	// The default order: Lyona first (D-37 decision 4), then the packages,
	// firmware and Flatpak (#598).
	// Then the toolchains (#564); custom commands are added after these by the
	// runner.
	static const std::vector<Step> steps = {
		{"lyona", "Lyona", step_lyona},
		{"self_update", "lyona-upgrade-all", step_self_update},
		{"system", "System update", step_system},
		{"system", "Pi-hole", step_pihole},
		// The .pacnew merge, after the system update (#565).
		{"config_update", "Configuration files", step_config_update},
		// Firmware and Flatpak next, as Topgrade orders them (#598): they
		// ask for authorization (polkit), and a failure in a later step, or
		// quitting at its prompt, no longer leaves them out.
		{"firmware", "Firmware", in_home<step_firmware>},
		{"flatpak", "Flatpak", in_home<step_flatpak>},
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
		// Editors and IDEs (#565), by name, each run in the home folder.
		{"android_studio", "Android Studio plugins", in_home<step_android_studio>},
		{"antigravity", "Antigravity extensions", in_home<step_antigravity>},
		{"antigravity_ide", "Antigravity IDE extensions", in_home<step_antigravity_ide>},
		{"atom", "Atom packages", in_home<step_atom>},
		{"cursor", "Cursor extensions", in_home<step_cursor>},
		{"emacs", "Emacs", in_home<step_emacs>},
		{"helix", "Helix grammars", in_home<step_helix>},
		{"helix_db", "HelixDB CLI", in_home<step_helix_db>},
		{"jetbrains_aqua", "Aqua plugins", in_home<step_jetbrains_aqua>},
		{"jetbrains_clion", "CLion plugins", in_home<step_jetbrains_clion>},
		{"jetbrains_datagrip", "DataGrip plugins", in_home<step_jetbrains_datagrip>},
		{"jetbrains_dataspell", "DataSpell plugins", in_home<step_jetbrains_dataspell>},
		{"jetbrains_gateway", "Gateway plugins", in_home<step_jetbrains_gateway>},
		{"jetbrains_goland", "GoLand plugins", in_home<step_jetbrains_goland>},
		{"jetbrains_idea", "IntelliJ IDEA plugins", in_home<step_jetbrains_idea>},
		{"jetbrains_mps", "MPS plugins", in_home<step_jetbrains_mps>},
		{"jetbrains_phpstorm", "PhpStorm plugins", in_home<step_jetbrains_phpstorm>},
		{"jetbrains_pycharm", "PyCharm plugins", in_home<step_jetbrains_pycharm>},
		{"jetbrains_rider", "Rider plugins", in_home<step_jetbrains_rider>},
		{"jetbrains_rubymine", "RubyMine plugins", in_home<step_jetbrains_rubymine>},
		{"jetbrains_rustrover", "RustRover plugins", in_home<step_jetbrains_rustrover>},
		{"jetbrains_webstorm", "WebStorm plugins", in_home<step_jetbrains_webstorm>},
		{"kakoune", "Kakoune plugins", in_home<step_kakoune>},
		{"micro", "micro plugins", in_home<step_micro>},
		{"vim", "Vim plugins", in_home<step_vim>},
		{"vscode", "VS Code extensions", in_home<step_vscode>},
		{"vscode_insiders", "VS Code Insiders extensions", in_home<step_vscode_insiders>},
		{"vscodium", "VSCodium extensions", in_home<step_vscodium>},
		{"vscodium_insiders", "VSCodium Insiders extensions", in_home<step_vscodium_insiders>},
		{"windsurf", "Windsurf extensions", in_home<step_windsurf>},
		// Containers, VMs and other package managers (#566), by name.
		{"am", "AM", in_home<step_am>},
		{"app_manager", "AppManager", in_home<step_app_manager>},
		{"bin", "bin", in_home<step_bin>},
		{"brew_formula", "Homebrew formulae", in_home<step_brew_formula>},
		{"colima", "Colima", in_home<step_colima>},
		{"containers", "Container images", in_home<step_containers>},
		{"cpak", "cpak", in_home<step_cpak>},
		{"distrobox", "distrobox", in_home<step_distrobox>},
		{"dkp_pacman", "devkitPro pacman", in_home<step_dkp_pacman>},
		{"falconf", "falconf", in_home<step_falconf>},
		{"gearlever", "Gear Lever", in_home<step_gearlever>},
		{"guix", "Guix", in_home<step_guix>},
		{"home_manager", "Home Manager", in_home<step_home_manager>},
		{"install_release", "Install Release", in_home<step_install_release>},
		{"lure", "LURE", in_home<step_lure>},
		{"nix", "Nix", in_home<step_nix>},
		{"pacdef", "pacdef", in_home<step_pacdef>},
		{"pkgfile", "pkgfile", in_home<step_pkgfile>},
		{"pkgit", "pkgit", in_home<step_pkgit>},
		{"snap", "Snap", in_home<step_snap>},
		{"soar", "soar", in_home<step_soar>},
		{"stew", "stew", in_home<step_stew>},
		{"toolbx", "Toolbx", in_home<step_toolbx>},
		{"vagrant", "Vagrant", in_home<step_vagrant>},
		{"waydroid", "Waydroid", in_home<step_waydroid>},
		{"zerobrew", "zerobrew", in_home<step_zerobrew>},
		// Shells, plugins, dotfiles and CLI extensions (#567), by name.
		{"atuin", "Atuin", in_home<step_atuin>},
		{"chezmoi", "chezmoi", in_home<step_chezmoi>},
		{"cinnamon_spices", "Cinnamon spices", in_home<step_cinnamon_spices>},
		{"dms_plugins", "DankMaterialShell plugins", in_home<step_dms_plugins>},
		{"fossil", "Fossil", in_home<step_fossil>},
		{"gcloud", "Google Cloud CLI", in_home<step_gcloud>},
		{"getnf", "getnf", in_home<step_getnf>},
		{"git_repos", "Git repositories", in_home<step_git_repos>},
		{"github_cli_extensions", "GitHub CLI extensions", in_home<step_github_cli_extensions>},
		{"github_cli_skills", "GitHub CLI skills", in_home<step_github_cli_skills>},
		{"gnome_shell_extensions", "GNOME Shell extensions", in_home<step_gnome_shell_extensions>},
		{"helm", "Helm", in_home<step_helm>},
		{"hyprpm", "hyprpm", in_home<step_hyprpm>},
		{"krew", "krew", in_home<step_krew>},
		{"maza", "maza", in_home<step_maza>},
		{"myrepos", "myrepos", in_home<step_myrepos>},
		{"pearl", "Pearl", in_home<step_pearl>},
		{"powershell", "PowerShell", in_home<step_powershell>},
		{"rcm", "rcm", in_home<step_rcm>},
		{"sheldon", "sheldon", in_home<step_sheldon>},
		{"shell", "Shell plugins", in_home<step_shell>},
		{"spicetify", "Spicetify", in_home<step_spicetify>},
		{"tldr", "tldr", in_home<step_tldr>},
		{"tmux", "tmux plugins", in_home<step_tmux>},
		{"tpack", "tpack", in_home<step_tpack>},
		{"yadm", "yadm", in_home<step_yadm>},
		{"yazi", "Yazi", in_home<step_yazi>},
		// The rest: remote hosts, services, firmware, AI tools and others
		// (#568), by name.
		{"adless", "Adless", in_home<step_adless>},
		{"antigravity_cli", "Antigravity CLI", in_home<step_antigravity_cli>},
		{"auto_cpufreq", "auto-cpufreq", in_home<step_auto_cpufreq>},
		{"certbot", "Certbot", in_home<step_certbot>},
		{"clam_av_db", "ClamAV databases", in_home<step_clam_av_db>},
		{"claude_code", "Claude Code", in_home<step_claude_code>},
		{"claude_code_plugins", "Claude Code plugins", in_home<step_claude_code_plugins>},
		{"codex", "Codex", in_home<step_codex>},
		{"crowdsec_hub", "CrowdSec hub", in_home<step_crowdsec_hub>},
		{"cursor_agent", "Cursor Agent", in_home<step_cursor_agent>},
		{"hermes_agent", "Hermes Agent", in_home<step_hermes_agent>},
		{"jetpack", "jetpack", in_home<step_jetpack>},
		{"lensfun", "Lensfun", in_home<step_lensfun>},
		{"lerd", "Lerd", in_home<step_lerd>},
		{"lucid_link", "LucidLink", in_home<step_lucid_link>},
		{"mandb", "Manual pages", in_home<step_mandb>},
		{"ollama", "Ollama", in_home<step_ollama>},
		{"opencode", "OpenCode", in_home<step_opencode>},
		{"pi", "pi", in_home<step_pi>},
		{"pre_commit_gc", "pre-commit gc", in_home<step_pre_commit_gc>},
		{"protonplus", "ProtonPlus", in_home<step_protonplus>},
		{"protonup", "protonup", in_home<step_protonup>},
		{"remotes", "Remote hosts", in_home<step_remotes>},
		{"restarts", "Restarts", in_home<step_restarts>},
		{"rtcl", "rtcl", in_home<step_rtcl>},
		{"skills", "Skills", in_home<step_skills>},
	};
	return steps;
}

} // namespace upgrade_all
