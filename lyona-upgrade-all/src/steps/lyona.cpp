// lyona-upgrade-all: the lyona step, Lyona itself (#563, D-37 decision 4).
//
// Sources: Lyona's own scripts/lyona-update (`check --json`, its states and
// versions; `apply --version --yes`) and SPEC. Nothing of Topgrade's: this step
// is Lyona's own.
#include "common.hpp"

#include <iostream>
#include <regex>

namespace upgrade_all {

namespace {

// `check --json` prints one compact object; jq keeps the key order, so
// "state" and "message" are read without a JSON library.
std::string json_string(const std::string &json, const std::string &key)
{
	std::regex pattern("\"" + key + "\":\"((?:[^\"\\\\]|\\\\.)*)\"");
	std::smatch match;
	if (!std::regex_search(json, match, pattern))
		return {};
	std::string raw = match[1], out;
	for (size_t i = 0; i < raw.size(); ++i) {
		if (raw[i] == '\\' && i + 1 < raw.size()) {
			char next = raw[++i];
			out += next == 'n' ? ' ' : next == 't' ? ' ' : next;
		} else {
			out += raw[i];
		}
	}
	return out;
}

// The "version" of the "installed" or "available" object, which has it first;
// empty unless it looks like one.
std::string json_version(const std::string &json, const std::string &object)
{
	std::regex pattern("\"" + object + "\":\\{\"version\":\"([0-9][0-9A-Za-z.-]*)\"");
	std::smatch match;
	return std::regex_search(json, match, pattern) ? match[1].str() : std::string();
}

} // namespace

StepResult step_lyona(const StepContext &context)
{
	auto helper = which("lyona-update");
	if (!helper)
		return StepResult::skipped("lyona-update is not installed");

	Captured check = context.executor.capture_apart({*helper, "check", "--json"});
	if (check.exit.interrupted)
		return StepResult::failed("lyona-update check was stopped by Ctrl-C", true);
	if (!check.ok()) {
		std::string why = error_line(check.error);
		return StepResult::failed("lyona-update check failed" + (why.empty() ? std::string() : ": " + why));
	}
	std::string state = json_string(check.output, "state");
	std::string message = json_string(check.output, "message");
	if (state.empty())
		return StepResult::failed("lyona-update check gave no state");

	if (state != "behind") {
		std::string reason;
		if (state == "current")
			reason = "Lyona is up to date";
		else if (state == "ahead")
			reason = "a development checkout, newer than the release; not overwritten";
		else if (state == "downgrade-offered")
			reason = "the release is older than the installed Lyona; not downgraded";
		else if (state == "offline")
			reason = "the release server could not be reached";
		else
			reason = "the installed Lyona could not be identified";
		if (!message.empty())
			reason += " (" + message + ")";
		if (state == "current" || state == "ahead" || state == "downgrade-offered") {
			StepResult result = StepResult::ok();
			result.detail = reason;
			return result;
		}
		return StepResult::skipped(reason);
	}

	context.heading("Lyona");
	std::string available = json_version(check.output, "available");
	std::string installed = json_version(check.output, "installed");
	std::string what = "Lyona" + (available.empty() ? std::string(" has an update") : " " + available + " is available")
		+ (installed.empty() ? std::string() : " (installed: " + installed + ")");
	std::cout << what << '\n' << std::flush;

	// Asked before anything is downloaded (#641): apply asks only once it has
	// downloaded and built the release, and a no there is a failure.
	bool dry = context.executor.run_type() == RunType::Dry;
	if (!context.yes && !dry) {
		if (!context.interactive)
			return StepResult::skipped_told(what + "; no terminal to ask in. Install it with: lyona-update apply");
		if (context.ask("[u]pdate Lyona now, or [s]kip it? [s]", "us", 's') != 'u')
			return StepResult::skipped_told("you chose not to update; " + what);
	}
	// In a dry run this is only printed: `lyona-update apply --dry-run`
	// downloads and builds the release and touches the update status that
	// Settings reads, which a dry run must not do.
	Command apply{{*helper, "apply"}};
	// The version that was agreed to: apply stops if the channel has another by
	// then.
	if (!context.yes && !available.empty())
		apply.argv.insert(apply.argv.end(), {"--version", available});
	// --yes answers that one question of apply's. The password prompts stay.
	apply.argv.push_back("--yes");
	return context.run_all({apply});
}

StepResult step_self_update(const StepContext &)
{
	// Part of Lyona since #569: a Lyona update builds and installs it.
	return StepResult::skipped("lyona-upgrade-all is part of Lyona: the lyona step's update installs it");
}

} // namespace upgrade_all
