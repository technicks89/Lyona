// lyona-upgrade-all: what the steps share (#564).
//
// Clean-room: see executor.hpp.
#pragma once

#include "../steps.hpp"

#include <optional>
#include <string>
#include <vector>

namespace upgrade_all {

// The tool's own skip: not on PATH.
StepResult not_installed(const std::string &name);

// Whose PROGRAM is. The user's when the folder of the file it resolves to is
// writable by them and no package owns that file (`pacman -Qqo` exits 1
// saying so, read in the C locale, when pacman is there). A tool updates itself only then; one from pacman or
// the AUR is the system step's, also when run as root or from a
// group-writable folder such as /opt. A query that cannot answer counts as
// the system's. Stopped: Ctrl-C during the query, so the step must stop
// (ownership_stopped()) before it runs anything else.
enum class Owner { User, System, Stopped };
Owner owner_of(const StepContext &context, const std::string &program);
StepResult ownership_stopped();

// Whether the user can write the folder of the file PROGRAM resolves to.
bool folder_writable(const std::string &program);
StepResult installed_by_system(const std::string &name, const std::string &program);

// The first line of OUTPUT, without its newline.
std::string first_line(const std::string &output);
// What a tool said on standard error when it failed (#582): its first line
// that mentions an error (or "fatal"), else its first non-blank line (tools
// put hints after the error), then "; last: " and its last non-blank line
// when that is another one. Each trimmed, at most 200 bytes.
std::string error_line(const std::string &error);
// "ARGV exited with N", and the line error_line picks from its standard error.
std::string exited_with(const std::vector<std::string> &argv, const Captured &captured);

// Runs ARGV to read it (also in a dry run): its output, or a failed step
// result for a Ctrl-C or a failure, in RESULT.
// What ARGV prints (stdout and stderr), to tell which tool a program is.
// Unlike read_output, a non-zero exit is still an answer; only Ctrl-C, a
// program that could not be run (126, 127) or one killed by a signal fails
// (RESULT is set).
std::optional<std::string> probe(const StepContext &context, const std::vector<std::string> &argv,
	StepResult &result);
std::optional<std::string> read_output(const StepContext &context, const std::vector<std::string> &argv,
	StepResult &result);

// Runs ARGV (printed only in a dry run) with its output read, then shown.
// When it fails and its output has REFUSAL, the tool's own message that it
// cannot do this here, that is not a failure: NOTE is set instead and the
// step goes on. Ctrl-C or any other failure fails the step, in RESULT.
bool run_refusable(const StepContext &context, const std::vector<std::string> &argv, const std::string &refusal,
	const std::string &note_text, std::string &note, StepResult &result);

// The user's home, or an empty string.
std::string home();

// PATH, a fixed system path (/run/snapd.socket, /nix/store/), under
// LYONA_UPGRADE_ALL_TEST_ROOT when that is set: for the tests only, which
// cannot create those paths. Normally it is PATH itself.
std::string system_path(const std::string &path);

// While it lives, the working folder is the user's home (or / without one),
// then the one before again. When the one before cannot be kept (open with
// O_PATH fails), it stays where it is. PATH entries that are empty or
// relative (they meant that folder) are made absolute for the step's lookups
// and commands, and PATH is put back after; when that folder is unknown or
// its name has a colon (which PATH cannot hold), those entries are left out
// for the step. Toolchain steps run in it, so a project folder
// the run started in cannot change what they do: its mise.toml, pnpm's
// packageManager pin, Volta's project packages, a ./pip.py for python -m.
class InHome {
public:
	InHome();
	~InHome();
	InHome(const InHome &) = delete;
	InHome &operator=(const InHome &) = delete;

private:
	int previous_ = -1;
	bool had_path_ = false;
	std::string path_;
};

// The folder the run was in before the step moved to the home folder, to
// resolve a relative path from the configuration as it was meant.
std::string start_folder();

// $XDG_CONFIG_HOME, or ~/.config; $XDG_DATA_HOME, or ~/.local/share. An
// empty or relative value is ignored, as the XDG Base Directory spec says.
std::string config_home();
std::string data_home();
bool is_file(const std::string &path);
bool is_dir(const std::string &path);

// The common shape: the tool updates itself, and only when the user can
// replace it.
StepResult self_updating(const StepContext &context, const char *program, const char *title,
	std::vector<std::string> arguments);
// The other common shape: one command that updates what the tool manages.
StepResult one_command(const StepContext &context, const char *program, const char *title,
	std::vector<std::string> arguments);

// One part of a step that updates several things on its own: one failing does
// not stop the others.
struct Part {
	std::string name;
	std::vector<Command> commands;
};

// Runs each part under its own heading. Fails naming each part that failed
// ("name: detail; ..."); Ctrl-C stops at once.
StepResult run_each(const StepContext &context, const std::vector<Part> &parts);

// A toolchain step, run in the home folder.
template <StepResult (*Step)(const StepContext &)> StepResult in_home(const StepContext &context)
{
	InHome here;
	return Step(context);
}

// Steps by group, in their files.
StepResult step_node(const StepContext &context);
StepResult step_pnpm(const StepContext &context);
StepResult step_yarn(const StepContext &context);
StepResult step_bun(const StepContext &context);
StepResult step_bun_packages(const StepContext &context);
StepResult step_deno(const StepContext &context);
StepResult step_volta_packages(const StepContext &context);
StepResult step_vite_plus(const StepContext &context);

StepResult step_pip3(const StepContext &context);
StepResult step_pip_review(const StepContext &context);
StepResult step_pip_review_local(const StepContext &context);
StepResult step_pipupgrade(const StepContext &context);
StepResult step_pipx(const StepContext &context);
StepResult step_pipxu(const StepContext &context);
StepResult step_poetry(const StepContext &context);
StepResult step_pyenv(const StepContext &context);
StepResult step_uv(const StepContext &context);
StepResult step_rye(const StepContext &context);
StepResult step_conda(const StepContext &context);
StepResult step_mamba(const StepContext &context);
StepResult step_pixi(const StepContext &context);

StepResult step_aqua(const StepContext &context);
StepResult step_asdf(const StepContext &context);
StepResult step_bob(const StepContext &context);
StepResult step_cargo(const StepContext &context);
StepResult step_choosenim(const StepContext &context);
StepResult step_composer(const StepContext &context);
StepResult step_dotnet(const StepContext &context);
StepResult step_elan(const StepContext &context);
StepResult step_flutter(const StepContext &context);
StepResult step_gem(const StepContext &context);
StepResult step_ghcup(const StepContext &context);
StepResult step_go(const StepContext &context);
StepResult step_haxelib(const StepContext &context);
StepResult step_julia(const StepContext &context);
StepResult step_juliaup(const StepContext &context);
StepResult step_miktex(const StepContext &context);
StepResult step_mise(const StepContext &context);
StepResult step_opam(const StepContext &context);
StepResult step_platformio_core(const StepContext &context);
StepResult step_raco(const StepContext &context);
StepResult step_ruby_gems(const StepContext &context);
StepResult step_rustup(const StepContext &context);
StepResult step_sdkman(const StepContext &context);
StepResult step_stack(const StepContext &context);
StepResult step_tlmgr(const StepContext &context);
StepResult step_typst(const StepContext &context);
StepResult step_vcpkg(const StepContext &context);
StepResult step_zigup(const StepContext &context);
StepResult step_zvm(const StepContext &context);

// Editors and IDEs, and config_update (#565).
StepResult step_android_studio(const StepContext &context);
StepResult step_antigravity(const StepContext &context);
StepResult step_antigravity_ide(const StepContext &context);
StepResult step_atom(const StepContext &context);
StepResult step_cursor(const StepContext &context);
StepResult step_emacs(const StepContext &context);
StepResult step_helix(const StepContext &context);
StepResult step_helix_db(const StepContext &context);
StepResult step_jetbrains_aqua(const StepContext &context);
StepResult step_jetbrains_clion(const StepContext &context);
StepResult step_jetbrains_datagrip(const StepContext &context);
StepResult step_jetbrains_dataspell(const StepContext &context);
StepResult step_jetbrains_gateway(const StepContext &context);
StepResult step_jetbrains_goland(const StepContext &context);
StepResult step_jetbrains_idea(const StepContext &context);
StepResult step_jetbrains_mps(const StepContext &context);
StepResult step_jetbrains_phpstorm(const StepContext &context);
StepResult step_jetbrains_pycharm(const StepContext &context);
StepResult step_jetbrains_rider(const StepContext &context);
StepResult step_jetbrains_rubymine(const StepContext &context);
StepResult step_jetbrains_rustrover(const StepContext &context);
StepResult step_jetbrains_webstorm(const StepContext &context);
StepResult step_kakoune(const StepContext &context);
StepResult step_micro(const StepContext &context);
StepResult step_vim(const StepContext &context);
StepResult step_vscode(const StepContext &context);
StepResult step_vscode_insiders(const StepContext &context);
StepResult step_vscodium(const StepContext &context);
StepResult step_vscodium_insiders(const StepContext &context);
StepResult step_windsurf(const StepContext &context);
StepResult step_config_update(const StepContext &context);

// Containers, VMs and other package managers (#566).
StepResult step_am(const StepContext &context);
StepResult step_app_manager(const StepContext &context);
StepResult step_bin(const StepContext &context);
StepResult step_brew_formula(const StepContext &context);
StepResult step_colima(const StepContext &context);
StepResult step_containers(const StepContext &context);
StepResult step_cpak(const StepContext &context);
StepResult step_distrobox(const StepContext &context);
StepResult step_dkp_pacman(const StepContext &context);
StepResult step_falconf(const StepContext &context);
StepResult step_flatpak(const StepContext &context);
StepResult step_gearlever(const StepContext &context);
StepResult step_guix(const StepContext &context);
StepResult step_home_manager(const StepContext &context);
StepResult step_install_release(const StepContext &context);
StepResult step_lure(const StepContext &context);
StepResult step_nix(const StepContext &context);
StepResult step_pacdef(const StepContext &context);
StepResult step_pkgfile(const StepContext &context);
StepResult step_pkgit(const StepContext &context);
StepResult step_snap(const StepContext &context);
StepResult step_soar(const StepContext &context);
StepResult step_stew(const StepContext &context);
StepResult step_toolbx(const StepContext &context);
StepResult step_vagrant(const StepContext &context);
StepResult step_waydroid(const StepContext &context);
StepResult step_zerobrew(const StepContext &context);

// Shells, plugins, dotfiles and CLI extensions (#567).
StepResult step_atuin(const StepContext &context);
StepResult step_chezmoi(const StepContext &context);
StepResult step_cinnamon_spices(const StepContext &context);
StepResult step_dms_plugins(const StepContext &context);
StepResult step_fossil(const StepContext &context);
StepResult step_gcloud(const StepContext &context);
StepResult step_getnf(const StepContext &context);
StepResult step_git_repos(const StepContext &context);
StepResult step_github_cli_extensions(const StepContext &context);
StepResult step_github_cli_skills(const StepContext &context);
StepResult step_gnome_shell_extensions(const StepContext &context);
StepResult step_helm(const StepContext &context);
StepResult step_hyprpm(const StepContext &context);
StepResult step_krew(const StepContext &context);
StepResult step_maza(const StepContext &context);
StepResult step_myrepos(const StepContext &context);
StepResult step_pearl(const StepContext &context);
StepResult step_powershell(const StepContext &context);
StepResult step_rcm(const StepContext &context);
StepResult step_sheldon(const StepContext &context);
StepResult step_shell(const StepContext &context);
StepResult step_spicetify(const StepContext &context);
StepResult step_tldr(const StepContext &context);
StepResult step_tmux(const StepContext &context);
StepResult step_tpack(const StepContext &context);
StepResult step_yadm(const StepContext &context);
StepResult step_yazi(const StepContext &context);

// The rest (#568).
StepResult step_adless(const StepContext &context);
StepResult step_antigravity_cli(const StepContext &context);
StepResult step_auto_cpufreq(const StepContext &context);
StepResult step_certbot(const StepContext &context);
StepResult step_clam_av_db(const StepContext &context);
StepResult step_claude_code(const StepContext &context);
StepResult step_claude_code_plugins(const StepContext &context);
StepResult step_codex(const StepContext &context);
StepResult step_crowdsec_hub(const StepContext &context);
StepResult step_cursor_agent(const StepContext &context);
StepResult step_firmware(const StepContext &context);
StepResult step_hermes_agent(const StepContext &context);
StepResult step_jetpack(const StepContext &context);
StepResult step_lensfun(const StepContext &context);
StepResult step_lerd(const StepContext &context);
StepResult step_lucid_link(const StepContext &context);
StepResult step_mandb(const StepContext &context);
StepResult step_ollama(const StepContext &context);
StepResult step_opencode(const StepContext &context);
StepResult step_pi(const StepContext &context);
StepResult step_pre_commit_gc(const StepContext &context);
StepResult step_protonplus(const StepContext &context);
StepResult step_protonup(const StepContext &context);
StepResult step_remotes(const StepContext &context);
StepResult step_restarts(const StepContext &context);
StepResult step_rtcl(const StepContext &context);
StepResult step_skills(const StepContext &context);

} // namespace upgrade_all
