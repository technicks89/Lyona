// lyona-upgrade-all: what the steps share (#564).
//
// Clean-room: see executor.hpp.
#include "common.hpp"

#include <climits>
#include <cstdlib>
#include <filesystem>
#include <iostream>

#include <fcntl.h>
#include <unistd.h>

namespace upgrade_all {

StepResult not_installed(const std::string &name) { return StepResult::skipped(name + " is not installed"); }

bool user_can_replace(const std::string &program)
{
	char resolved[PATH_MAX];
	if (!realpath(program.c_str(), resolved))
		return false;
	std::string dir = std::filesystem::path(resolved).parent_path().string();
	return access(dir.c_str(), W_OK) == 0;
}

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

std::optional<std::string> read_output(const StepContext &context, const std::vector<std::string> &argv,
	StepResult &result)
{
	Captured captured = context.executor.capture(argv);
	if (captured.exit.interrupted) {
		result = StepResult::failed(display(argv) + " was stopped by Ctrl-C", true);
		return std::nullopt;
	}
	if (!captured.ok()) {
		result = StepResult::failed(display(argv) + " exited with " + std::to_string(captured.exit.status));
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
	started_in.clear();
}

} // namespace upgrade_all
