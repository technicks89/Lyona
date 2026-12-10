// lyona-upgrade-all: what the steps share (#564).
//
// Clean-room: see executor.hpp.
#include "common.hpp"

#include <algorithm>
#include <cctype>
#include <climits>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <sstream>

#include <fcntl.h>
#include <unistd.h>

namespace upgrade_all {

StepResult not_installed(const std::string &name) { return StepResult::skipped(name + " is not installed"); }

bool folder_writable(const std::string &program)
{
	char resolved[PATH_MAX];
	if (!realpath(program.c_str(), resolved))
		return false;
	std::string dir = std::filesystem::path(resolved).parent_path().string();
	return access(dir.c_str(), W_OK) == 0;
}

Owner owner_of(const StepContext &context, const std::string &program)
{
	char resolved[PATH_MAX];
	if (!realpath(program.c_str(), resolved) || !folder_writable(resolved))
		return Owner::System;
	// pacman(8): -Qo names the package that owns a file (exit 0), and exits 1
	// with "error: No package owns PATH" when none does. Exit 1 also covers
	// its other errors (a config it cannot read), so only that message, in
	// the C locale, makes the file the user's; anything else leaves it to
	// the system step.
	auto pacman = which("pacman");
	if (!pacman)
		return Owner::User;
	Captured owner = context.executor.capture({*pacman, "-Qqo", resolved}, true, {{"LC_ALL", "C"}});
	if (owner.exit.interrupted)
		return Owner::Stopped;
	bool unowned = owner.exit.status == 1 && owner.output.find("No package owns") != std::string::npos;
	return unowned ? Owner::User : Owner::System;
}

StepResult ownership_stopped() { return StepResult::failed("pacman -Qqo was stopped by Ctrl-C", true); }

StepResult installed_by_system(const std::string &name, const std::string &program)
{
	return StepResult::skipped(name + " is installed in a system folder (" + program +
		"): the system step updates it");
}

std::string first_line(const std::string &output)
{
	auto end = output.find('\n');
	return end == std::string::npos ? output : output.substr(0, end);
}

namespace {

// TEXT cut to at most 200 bytes, "..." included, and never inside a UTF-8
// character.
std::string shortened(std::string text)
{
	if (text.size() <= 200)
		return text;
	std::size_t cut = 197;
	while (cut > 0 && (static_cast<unsigned char>(text[cut]) & 0xC0) == 0x80)
		--cut;
	return text.substr(0, cut) + "...";
}

} // namespace

std::string error_line(const std::string &error)
{
	std::string first, flagged, last;
	std::istringstream lines(error);
	for (std::string line; std::getline(lines, line);) {
		auto start = line.find_first_not_of(" \t\r");
		if (start == std::string::npos)
			continue;
		auto end = line.find_last_not_of(" \t\r");
		std::string text = line.substr(start, end - start + 1);
		last = text;
		if (first.empty())
			first = text;
		std::string lower = text;
		std::transform(lower.begin(), lower.end(), lower.begin(), [](unsigned char c) { return std::tolower(c); });
		if (flagged.empty() && (lower.find("error") != std::string::npos || lower.find("fatal") != std::string::npos))
			flagged = text;
	}
	std::string chosen = flagged.empty() ? first : flagged;
	if (last.empty() || last == chosen)
		return shortened(chosen);
	return shortened(chosen) + "; last: " + shortened(last);
}

std::string exited_with(const std::vector<std::string> &argv, const Captured &captured)
{
	std::string text = display(argv) + " exited with " + std::to_string(captured.exit.status);
	std::string why = error_line(captured.error);
	return why.empty() ? text : text + ": " + why;
}

std::optional<std::string> read_output(const StepContext &context, const std::vector<std::string> &argv,
	StepResult &result)
{
	// Standard error apart: not output, but what the tool says when it fails.
	Captured captured = context.executor.capture_apart(argv);
	if (captured.exit.interrupted) {
		result = StepResult::failed(display(argv) + " was stopped by Ctrl-C", true);
		return std::nullopt;
	}
	if (!captured.ok()) {
		result = StepResult::failed(exited_with(argv, captured));
		return std::nullopt;
	}
	return captured.output;
}

std::optional<std::string> probe(const StepContext &context, const std::vector<std::string> &argv,
	StepResult &result)
{
	Captured captured = context.executor.capture(argv, true);
	if (captured.exit.interrupted) {
		result = StepResult::failed(display(argv) + " was stopped by Ctrl-C", true);
		return std::nullopt;
	}
	int status = captured.exit.status;
	if (status == 126 || status == 127 || status > 128) {
		result = StepResult::failed(display(argv) + " could not run (exit " + std::to_string(status) + ")");
		return std::nullopt;
	}
	return captured.output;
}

bool run_refusable(const StepContext &context, const std::vector<std::string> &argv, const std::string &refusal,
	const std::string &note_text, std::string &note, StepResult &result)
{
	if (context.executor.dry()) {
		context.executor.run({argv});
		return true;
	}
	if (context.executor.shows_commands())
		std::cout << "running: " << display(argv) << '\n';
	Captured captured = context.executor.capture(argv, true);
	std::cout << captured.output << std::flush;
	if (captured.exit.interrupted) {
		result = StepResult::failed(display(argv) + " was stopped by Ctrl-C", true);
		return false;
	}
	if (captured.ok())
		return true;
	if (captured.output.find(refusal) != std::string::npos) {
		note = note_text;
		return true;
	}
	result = StepResult::failed(display(argv) + " exited with " + std::to_string(captured.exit.status));
	return false;
}

std::string system_path(const std::string &path)
{
	const char *root = std::getenv("LYONA_UPGRADE_ALL_TEST_ROOT");
	return root && *root ? std::string(root) + path : path;
}

std::string home()
{
	const char *value = std::getenv("HOME");
	return value ? value : "";
}

namespace {
std::string started_in;
}

std::string start_folder()
{
	if (!started_in.empty())
		return started_in;
	std::error_code error;
	return std::filesystem::current_path(error).string();
}

InHome::InHome()
{
	// O_PATH: a folder that can be entered but not read is kept too.
	previous_ = open(".", O_PATH | O_DIRECTORY | O_CLOEXEC);
	if (previous_ < 0)
		return;
	std::error_code error;
	started_in = std::filesystem::current_path(error).string();
	if (error)
		started_in.clear();
	if (const char *path = std::getenv("PATH")) {
		// A relative or empty entry means the starting folder. It can be
		// written as an absolute one only when that folder is known and its
		// name has no colon (PATH cannot hold one); else it is left out for
		// the step, so it is never looked up in the home folder instead.
		bool anchorable = !started_in.empty() && started_in.find(':') == std::string::npos;
		had_path_ = true;
		path_ = path;
		std::string rewritten;
		std::size_t start = 0;
		for (;;) {
			auto end = path_.find(':', start);
			std::string entry = path_.substr(start, end == std::string::npos ? std::string::npos : end - start);
			if (entry.empty() || entry.front() != '/')
				entry = !anchorable ? "" : entry.empty() ? started_in : started_in + "/" + entry;
			if (!entry.empty())
				rewritten += (rewritten.empty() ? "" : ":") + entry;
			if (end == std::string::npos)
				break;
			start = end + 1;
		}
		// None left: an empty PATH would mean the working folder, so name
		// one that holds nothing.
		if (rewritten.empty())
			rewritten = "/dev/null";
		setenv("PATH", rewritten.c_str(), 1);
	}
	std::string target = home();
	if (target.empty() || chdir(target.c_str()) != 0)
		(void)!chdir("/");
}

InHome::~InHome()
{
	if (previous_ < 0)
		return;
	(void)!fchdir(previous_);
	close(previous_);
	if (had_path_)
		setenv("PATH", path_.c_str(), 1);
	started_in.clear();
}

std::string config_home()
{
	const char *value = std::getenv("XDG_CONFIG_HOME");
	return value && *value == '/' ? std::string(value) : home() + "/.config";
}

std::string data_home()
{
	const char *value = std::getenv("XDG_DATA_HOME");
	return value && *value == '/' ? std::string(value) : home() + "/.local/share";
}

bool is_file(const std::string &path)
{
	std::error_code error;
	return std::filesystem::is_regular_file(path, error);
}

bool is_dir(const std::string &path)
{
	std::error_code error;
	return std::filesystem::is_directory(path, error);
}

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

StepResult run_each(const StepContext &context, const std::vector<Part> &parts)
{
	std::string failures;
	for (const auto &part : parts) {
		context.heading(part.name);
		StepResult result = context.run_all(part.commands);
		if (result.interrupted)
			return result;
		if (result.outcome == Outcome::Failed)
			failures += (failures.empty() ? "" : "; ") + part.name + ": " + result.detail;
	}
	if (failures.empty())
		return StepResult::ok();
	return StepResult::failed(failures);
}

} // namespace upgrade_all
