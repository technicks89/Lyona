// lyona-upgrade-all: the step interface and registry (#563, D-37).
//
// Clean-room: see executor.hpp.
#pragma once

#include "config.hpp"
#include "executor.hpp"

#include <functional>
#include <string>
#include <vector>

namespace upgrade_all {

enum class Outcome { Ok, Failed, Skipped };

struct StepResult {
	Outcome outcome = Outcome::Ok;
	std::string detail; // the reason for a skip, or what failed
	bool interrupted = false;
	bool told = false; // a skip the summary shows without --show-skipped too

	static StepResult ok() { return {}; }
	static StepResult skipped(std::string reason) { return {Outcome::Skipped, std::move(reason)}; }
	// A skip the user chose, or has to hear about.
	static StepResult skipped_told(std::string reason) { return {Outcome::Skipped, std::move(reason), false, true}; }
	static StepResult failed(std::string what, bool interrupted = false)
	{
		return {Outcome::Failed, std::move(what), interrupted};
	}
};

// What a step gets: the configuration, the executor, and whether to answer
// the tool's own prompts with yes.
struct StepContext {
	const Config &config;
	const Executor &executor;
	bool yes;
	bool cleanup;
	// Prints a section heading for a part of the step (a helper, Pi-hole).
	std::function<void(const std::string &)> heading;
	// Asks on the terminal: one of CHOICES, or FALLBACK for Enter alone. Without
	// a terminal (interactive is false) it is FALLBACK, unasked.
	bool interactive;
	std::function<char(const std::string &question, const std::string &choices, char fallback)> ask;
	// Runs commands in order; stops at the first failure.
	StepResult run_all(const std::vector<Command> &commands) const;
};

struct Step {
	std::string name;  // as --only and --disable name it
	std::string title; // as the output and summary show it
	std::function<StepResult(const StepContext &)> run;
};

// The implemented steps, in their default order.
const std::vector<Step> &implemented_steps();

// Each step's file.
StepResult step_lyona(const StepContext &context);
StepResult step_system(const StepContext &context);
StepResult step_pihole(const StepContext &context);
StepResult step_self_update(const StepContext &context);
// A [commands] / [pre_commands] / [post_commands] entry as a command.
Command shell_command(const std::string &text);

} // namespace upgrade_all
