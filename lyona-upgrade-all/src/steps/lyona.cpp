// lyona-upgrade-all: the lyona step, Lyona itself (#563, D-37 decision 4).
//
// Sources: Lyona's own scripts/lyona-update (`check --json` and its states;
// `apply --yes`) and SPEC. Nothing of Topgrade's: this step is
// Lyona's own.
#include "common.hpp"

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
	// In a dry run this is only printed: `lyona-update apply --dry-run`
	// downloads and builds the release and touches the update status that
	// Settings reads, which a dry run must not do.
	Command apply{{*helper, "apply"}};
	if (context.yes)
		apply.argv.push_back("--yes");
	return context.run_all({apply});
}

StepResult step_self_update(const StepContext &)
{
	// Part of Lyona since #569: a Lyona update builds and installs it.
	return StepResult::skipped("lyona-upgrade-all is part of Lyona: the lyona step's update installs it");
}

} // namespace upgrade_all
