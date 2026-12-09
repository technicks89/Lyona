// lyona-upgrade-all: Python toolchains (#564).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [python] enable_pip_review,
//   enable_pip_review_local, enable_pipupgrade, pipupgrade_arguments (and its
//   example value), poetry_force_self_update; [conda] env_names, env_paths;
//   [pixi] include_release_notes; [uv] cache_force (names and meanings).
// - pip (pip.pypa.io): `python3 -m pip install --upgrade [--user] pip`;
//   PEP 668: a Python with EXTERNALLY-MANAGED in its stdlib folder (Arch's)
//   refuses pip installs outside a virtual environment, which is one where
//   sys.prefix differs from sys.base_prefix, or one from virtualenv 16 and
//   older, which sets sys.real_prefix (activated or not).
// - pip-review (github.com/jgonggrijp/pip-review): `--auto`; other options
//   (`--local`) are passed to pip.
// - pipupgrade (github.com/achillesrasquinha/pipupgrade): `-y`, `-u`
//   (--user), `--pip-path`.
// - pipx (pipx.pypa.io): `pipx upgrade-all`; pipxu (github.com/bulletmark/pipxu):
//   `pipxu upgrade --all`.
// - Poetry (python-poetry.org/docs/cli): `poetry self update`; its own
//   installer (install-poetry.py, data_dir()) puts it under $POETRY_HOME,
//   else $XDG_DATA_HOME/pypoetry, else ~/.local/share/pypoetry.
// - pyenv (github.com/pyenv/pyenv): a git checkout under $PYENV_ROOT or
//   ~/.pyenv; the pyenv-update plugin adds `pyenv update`.
// - uv (docs.astral.sh/uv getting-started/installation): `uv self update`
//   works for the standalone installer only; other installs refuse with
//   "Self-update is only available for uv binaries installed via the
//   standalone installation scripts" (crates/uv/src/commands/self_update.rs).
//   `uv tool upgrade --all`, `uv cache prune [--force]`.
// - Rye (rye.astral.sh): `rye self update` (no longer developed; uv replaces it).
// - conda (docs.conda.io, conda update): `conda update -n NAME --all`,
//   `-p PATH`, `-y`; mamba takes the same.
// - pixi (pixi.sh reference/cli: pixi/self-update, pixi/global/update;
//   misc/packaging: builds have self-update off unless built with the
//   self_update feature): `pixi self-update [--no-release-note]`, only when
//   `pixi --help` lists it; `pixi global update`.
#include "common.hpp"

#include <cstdlib>
#include <filesystem>
#include <sstream>

namespace fs = std::filesystem;

namespace upgrade_all {

StepResult step_pip3(const StepContext &context)
{
	auto python = which("python3");
	if (!python)
		return not_installed("python3");
	Captured pip = context.executor.capture({*python, "-m", "pip", "--version"});
	if (pip.exit.interrupted)
		return StepResult::failed("python3 -m pip --version was stopped by Ctrl-C", true);
	if (!pip.ok())
		return StepResult::skipped("pip is not installed for " + *python);
	// Three lines: in a virtual environment; managed by the system; prefix.
	StepResult failed;
	auto answer = read_output(context,
		{*python, "-c",
			"import os, sys, sysconfig; "
			"print(sys.prefix != sys.base_prefix or hasattr(sys, 'real_prefix')); "
			"print(os.path.exists(os.path.join(sysconfig.get_path('stdlib'), 'EXTERNALLY-MANAGED'))); "
			"print(sys.prefix)"},
		failed);
	if (!answer)
		return failed;
	std::istringstream lines(*answer);
	std::string in_venv, managed, prefix;
	std::getline(lines, in_venv);
	std::getline(lines, managed);
	std::getline(lines, prefix);
	if (in_venv == "True") {
		context.heading("pip (virtual environment " + prefix + ")");
		return context.run_all({{{*python, "-m", "pip", "install", "--upgrade", "pip"}}});
	}
	if (managed == "True")
		return StepResult::skipped("this Python is managed by the system (PEP 668): the system step updates pip");
	context.heading("pip");
	return context.run_all({{{*python, "-m", "pip", "install", "--upgrade", "--user", "pip"}}});
}

namespace {

StepResult pip_review(const StepContext &context, const char *key, bool local)
{
	if (!config_bool(context.config, "python", key, false))
		return StepResult::skipped(std::string("off unless python.") + key + " = true");
	auto tool = which("pip-review");
	if (!tool)
		return not_installed("pip-review");
	Command review{{*tool}};
	if (local)
		review.argv.push_back("--local");
	review.argv.push_back("--auto");
	context.heading(local ? "pip-review (--local)" : "pip-review");
	return context.run_all({review});
}

} // namespace

StepResult step_pip_review(const StepContext &context) { return pip_review(context, "enable_pip_review", false); }

StepResult step_pip_review_local(const StepContext &context)
{
	return pip_review(context, "enable_pip_review_local", true);
}

StepResult step_pipupgrade(const StepContext &context)
{
	if (!config_bool(context.config, "python", "enable_pipupgrade", false))
		return StepResult::skipped("off unless python.enable_pipupgrade = true");
	auto tool = which("pipupgrade");
	if (!tool)
		return not_installed("pipupgrade");
	Command upgrade{{*tool}};
	auto arguments = config_arguments(context.config, "python", "pipupgrade_arguments", {"-y", "-u", "--pip-path", "pip"});
	upgrade.argv.insert(upgrade.argv.end(), arguments.begin(), arguments.end());
	context.heading("pipupgrade");
	return context.run_all({upgrade});
}

StepResult step_pipx(const StepContext &context)
{
	auto pipx = which("pipx");
	if (!pipx)
		return not_installed("pipx");
	context.heading("pipx");
	return context.run_all({{{*pipx, "upgrade-all"}}});
}

StepResult step_pipxu(const StepContext &context)
{
	auto pipxu = which("pipxu");
	if (!pipxu)
		return not_installed("pipxu");
	context.heading("pipxu");
	return context.run_all({{{*pipxu, "upgrade", "--all"}}});
}

StepResult step_poetry(const StepContext &context)
{
	auto poetry = which("poetry");
	if (!poetry)
		return not_installed("poetry");
	std::error_code error;
	std::string resolved = fs::canonical(*poetry, error).string();
	const char *poetry_home = std::getenv("POETRY_HOME");
	const char *data_home = std::getenv("XDG_DATA_HOME");
	fs::path own_path = poetry_home && *poetry_home ? fs::path(expand_user_path(poetry_home))
		: data_home && *data_home                   ? fs::path(expand_user_path(data_home)) / "pypoetry"
							    : fs::path(home()) / ".local/share/pypoetry";
	// Both resolved the same way: a symlinked home or folder, or a trailing
	// slash in POETRY_HOME, still matches.
	std::string own = fs::weakly_canonical(own_path, error).string();
	while (own.size() > 1 && own.back() == '/')
		own.pop_back();
	bool official = !resolved.empty() && !own.empty() && resolved.rfind(own + "/", 0) == 0;
	if (!official && !config_bool(context.config, "python", "poetry_force_self_update", false))
		return StepResult::skipped("poetry was not installed with Poetry's own installer (" + resolved +
			"); set python.poetry_force_self_update = true to update it anyway");
	context.heading("Poetry");
	return context.run_all({{{*poetry, "self", "update"}}});
}

StepResult step_pyenv(const StepContext &context)
{
	auto pyenv = which("pyenv");
	if (!pyenv)
		return not_installed("pyenv");
	const char *root_env = std::getenv("PYENV_ROOT");
	std::string root = root_env && *root_env ? std::string(root_env) : home() + "/.pyenv";
	std::error_code error;
	if (fs::is_directory(root + "/plugins/pyenv-update", error)) {
		context.heading("pyenv");
		return context.run_all({{{*pyenv, "update"}}});
	}
	if (fs::exists(root + "/.git", error)) {
		auto git = which("git");
		if (!git)
			return StepResult::skipped("pyenv is a git checkout (" + root + "), but git is not installed");
		context.heading("pyenv");
		return context.run_all({{{*git, "-C", root, "pull", "--ff-only"}}});
	}
	return StepResult::skipped("pyenv is not a git checkout in " + root + ": the system step updates it");
}

StepResult step_uv(const StepContext &context)
{
	auto uv = which("uv");
	if (!uv)
		return not_installed("uv");
	context.heading("uv");
	std::string note;
	Owner owner = owner_of(context, *uv);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User) {
		StepResult failed;
		if (!run_refusable(context, {*uv, "self", "update"},
			    "Self-update is only available for uv binaries installed via the standalone installation scripts",
			    "uv was not installed by its own installer, so it was not updated here", note, failed))
			return failed;
	}
	std::vector<Command> commands;
	commands.push_back({{*uv, "tool", "upgrade", "--all"}});
	if (context.cleanup) {
		Command prune{{*uv, "cache", "prune"}};
		if (config_bool(context.config, "uv", "cache_force", false))
			prune.argv.push_back("--force");
		commands.push_back(prune);
	}
	StepResult result = context.run_all(commands);
	if (result.outcome == Outcome::Ok && !note.empty())
		result.detail = note;
	return result;
}

StepResult step_rye(const StepContext &context)
{
	auto rye = which("rye");
	if (!rye)
		return not_installed("rye");
	Owner owner = owner_of(context, *rye);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::System)
		return installed_by_system("rye", *rye);
	context.heading("Rye");
	return context.run_all({{{*rye, "self", "update"}}});
}

namespace {

StepResult conda_like(const StepContext &context, const char *program, const char *title, bool environments)
{
	auto tool = which(program);
	if (!tool)
		return not_installed(program);
	auto update = [&](std::vector<std::string> where) {
		Command command{{*tool, "update", "--all"}};
		command.argv.insert(command.argv.end(), where.begin(), where.end());
		if (context.yes)
			command.argv.push_back("-y");
		return command;
	};
	std::vector<Command> commands = {update({"-n", "base"})};
	if (environments) {
		for (const auto &name : config_strings(context.config, "conda", "env_names", {}))
			commands.push_back(update({"-n", name}));
		for (const auto &path : config_strings(context.config, "conda", "env_paths", {})) {
			// One that starts with $ is passed as written: conda
			// expands it. Another relative path means the folder the
			// run started in, not the home folder the step runs in.
			if (path.starts_with('$')) {
				commands.push_back(update({"-p", path}));
				continue;
			}
			fs::path where = expand_user_path(path);
			if (where.is_relative())
				where = fs::path(start_folder()) / where;
			commands.push_back(update({"-p", where.lexically_normal().string()}));
		}
	}
	context.heading(title);
	return context.run_all(commands);
}

} // namespace

StepResult step_conda(const StepContext &context) { return conda_like(context, "conda", "conda", true); }

StepResult step_mamba(const StepContext &context) { return conda_like(context, "mamba", "mamba", false); }

StepResult step_pixi(const StepContext &context)
{
	auto pixi = which("pixi");
	if (!pixi)
		return not_installed("pixi");
	context.heading("pixi");
	std::vector<Command> commands;
	Captured help = context.executor.capture({*pixi, "--help"});
	if (help.exit.interrupted)
		return StepResult::failed("pixi --help was stopped by Ctrl-C", true);
	Owner owner = help.output.find("self-update") != std::string::npos ? owner_of(context, *pixi) : Owner::System;
	if (owner == Owner::Stopped)
		return ownership_stopped();
	if (owner == Owner::User) {
		Command self{{*pixi, "self-update"}};
		if (!config_bool(context.config, "pixi", "include_release_notes", false))
			self.argv.push_back("--no-release-note");
		commands.push_back(self);
	}
	commands.push_back({{*pixi, "global", "update"}});
	return context.run_all(commands);
}

} // namespace upgrade_all
