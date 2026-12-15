// lyona-upgrade-all: shell completion scripts (#594).
//
// Clean-room (CONTRIBUTING.md): `topgrade --help` 18.0.0 names the option
// (--gen-completion SHELL, "Print completion script for the given shell and
// exit"); the scripts are written from each shell's own documentation:
// bash(1) "Programmable Completion" (complete -F, compgen, COMP_WORDS,
// COMP_CWORD, COMPREPLY), zshcompsys(1) (#compdef, _arguments, _files) and
// fish's `complete` documentation (-c, -s, -l, -d, -a, -r, -f, -F).
#pragma once

#include "cli.hpp"

#include <optional>
#include <string>

namespace upgrade_all {

// The completion script for SHELL (bash, zsh or fish), from APP's own
// options and the step names; nothing for another shell.
std::optional<std::string> completion_script(const std::string &shell, const CLI::App &app);

} // namespace upgrade_all
