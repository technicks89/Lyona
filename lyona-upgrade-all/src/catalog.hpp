// lyona-upgrade-all: every step name Topgrade 18.0.0 lists, and where it stands
// here (#563, D-37 decision 10).
//
// Clean-room: the names are pinned from `topgrade --help` (18.0.0); nothing
// else of Topgrade's is used.
#pragma once

#include <optional>
#include <string>
#include <vector>

namespace upgrade_all {

enum class Coverage {
	Implemented, // a step of this program
	Planned,     // assigned to a phase issue, not written yet
	LeftOut,     // cannot run on Arch (D-37 decision 1)
};

struct CatalogEntry {
	std::string name;
	Coverage coverage;
	std::string where; // the issue for Planned, why for LeftOut
};

// Topgrade 18.0.0's 188 step names, plus the steps only Lyona has.
const std::vector<CatalogEntry> &catalog();
std::optional<CatalogEntry> catalog_entry(const std::string &name);

} // namespace upgrade_all
