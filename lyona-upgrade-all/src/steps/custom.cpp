// lyona-upgrade-all: custom commands (#563).
//
// Sources: `topgrade --config-reference` 18.0.0: the [commands],
// [pre_commands] and [post_commands] tables, and that a command beginning
// with "-i " runs in an interactive shell.
#include "../steps.hpp"

#include <cstdlib>

namespace upgrade_all {

Command shell_command(const std::string &text)
{
	if (text.rfind("-i ", 0) == 0) {
		const char *shell = std::getenv("SHELL");
		return {{shell && *shell ? shell : "/bin/sh", "-i", "-c", text.substr(3)}};
	}
	return {{"/bin/sh", "-c", text}};
}

} // namespace upgrade_all
