// lyona-upgrade-all: the step registry (#563, D-37).
//
// Clean-room: see executor.hpp.
#include "steps.hpp"

namespace upgrade_all {

StepResult StepContext::run_all(const std::vector<Command> &commands) const
{
	for (const auto &command : commands) {
		Exit exit = executor.run(command);
		if (!exit.ok()) {
			std::string what = display(command.argv) + " exited with " + std::to_string(exit.status);
			return StepResult::failed(what, exit.interrupted);
		}
	}
	return StepResult::ok();
}

const std::vector<Step> &implemented_steps()
{
	// The default order: Lyona first (D-37 decision 4), then the packages.
	// Custom commands are added after these by the runner.
	static const std::vector<Step> steps = {
		{"lyona", "Lyona", step_lyona},
		{"self_update", "lyona-upgrade-all", step_self_update},
		{"system", "System update", step_system},
		{"system", "Pi-hole", step_pihole},
	};
	return steps;
}

} // namespace upgrade_all
