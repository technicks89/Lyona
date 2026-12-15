// lyona-upgrade-all: configuration (#563, D-37 decision 6).
//
// ${XDG_CONFIG_HOME:-~/.config}/lyona/upgrade-all.toml, with the table and key
// names of Topgrade's configuration (from `topgrade --config-reference`), so a
// Topgrade file can be imported as it is. Files in upgrade-all.d/ beside it
// are read first, then [include] paths, then the file itself; a later file's
// value wins, and tables are merged.
//
// Clean-room: see executor.hpp.
#pragma once

// toml++ stays in config.cpp (#580): it costs about a second in each file
// that includes it, and most include this one.
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace upgrade_all {

enum class NotifyEnd { Always, Never, OnFailure };

// The merged TOML document, defined in config.cpp.
struct Document;

struct Config {
	// [misc]
	bool allow_root = false;
	bool pre_sudo = false;
	bool sudo_loop = false;
	int sudo_loop_interval = 240;
	std::string sudo_command = "sudo";
	std::vector<std::string> disable;
	std::vector<std::string> only;
	std::vector<std::string> first;
	std::vector<std::string> last;
	std::vector<std::string> ignore_failures;
	bool set_title = true;
	bool display_time = true;
	std::optional<bool> assume_yes;
	bool ask_retry = true;
	int auto_retry = 0;
	bool show_skipped = false;
	bool run_in_tmux = false;
	std::string tmux_session_mode = "attach_if_not_in_session";
	std::vector<std::string> tmux_arguments;
	bool cleanup = false;
	bool notify_each_step = false;
	NotifyEnd notify_end = NotifyEnd::Always;
	bool show_distribution_summary = true;
	// --remote-host-limit: a regular expression the remotes step's hosts
	// must match (ECMAScript, searched anywhere in the name).
	std::string remote_host_limit;
	// misc.log_filters (#594): Topgrade's tracing directives; here only
	// their level counts (debug: as -v, trace: as -vv).
	std::vector<std::string> log_filters;
	// --disable-predefined-git-repos (#594): as git.pull_predefined = false.
	bool skip_predefined_git_repos = false;

	// [linux], the Arch keys
	std::string arch_package_manager = "autodetect";
	std::map<std::string, std::vector<std::string>> helper_arguments; // yay -> {...}
	bool show_arch_news = true;

	// [pre_commands], [post_commands], [commands]: name -> command, in name order
	std::vector<std::pair<std::string, std::string>> pre_commands;
	std::vector<std::pair<std::string, std::string>> post_commands;
	std::vector<std::pair<std::string, std::string>> commands;

	// The merged document, for the steps of later phases to read their own
	// tables from (through config_bool and the others below); empty for a
	// default Config.
	std::shared_ptr<const Document> document;
	// Where it was read from, for messages; empty when there was no file.
	std::vector<std::string> sources;
};

// The configuration file's path (--config, else the XDG default).
std::string config_path(const std::optional<std::string> &override_path);
// The directory of files read before it.
std::string config_dir_path(const std::string &config_file);

// Reads PATH (missing is fine: the defaults). Throws std::runtime_error with a
// message naming the file on a syntax error or a value of the wrong type.
Config load_config(const std::string &path);

// Topgrade's file, ~/.config/topgrade.toml (XDG_CONFIG_HOME respected).
std::string topgrade_config_path();

// The first run's one-time offer (D-37 decision 6): when PATH does not exist
// and Topgrade's file does, asks on a terminal whether to copy it, and records
// the answer so it is asked once. Topgrade's file is never changed. Returns a
// line to show, or nothing.
std::optional<std::string> offer_topgrade_import(const std::string &path, bool interactive, bool dry);

// A step's own key, read from the merged document. Every key a step reads is
// in the schema in config.cpp, which checks its type when the file loads, so
// these only fall back to FALLBACK when the key is absent.
bool config_bool(const Config &config, const char *section, const char *key, bool fallback);
int config_int(const Config &config, const char *section, const char *key, int fallback);
std::string config_string(const Config &config, const char *section, const char *key, const std::string &fallback);
std::vector<std::string> config_strings(const Config &config, const char *section, const char *key,
	const std::vector<std::string> &fallback);
// A string of arguments split on spaces, or an array of them.
std::vector<std::string> config_arguments(const Config &config, const char *section, const char *key,
	const std::vector<std::string> &fallback);
// "~" and "~/..." made absolute.
std::string expand_user_path(const std::string &path);

// A short starting file, for --edit-config when there is none.
std::string default_config_text();
// --config-reference: every key this program reads, with what it does.
std::string config_reference_text();

} // namespace upgrade_all
