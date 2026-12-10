// lyona-upgrade-all: CLI11, the command-line parser, compiled once (#580).
//
// CLI11 is header-only, and its definitions cost about four seconds in the
// file that includes them. With CLI11_COMPILE, this header gives only the
// declarations; cli11.cpp compiles the definitions beside main.cpp, so a
// parallel build runs the two at once instead of one long file.
#pragma once

#define CLI11_COMPILE
#include <CLI/CLI.hpp>
