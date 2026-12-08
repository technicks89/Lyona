// lyona-upgrade-all: configuration (#563, D-37 decision 6).
//
// Clean-room: the key names and their meanings are from
// `topgrade --config-reference` (18.0.0); no Topgrade source was read.
#include "config.hpp"
#include "executor.hpp"

#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <sstream>
#include <stdexcept>

#include <unistd.h>

namespace fs = std::filesystem;

namespace upgrade_all {

namespace {

std::string home_dir()
{
	const char *home = std::getenv("HOME");
	if (!home || !*home)
		throw std::runtime_error("HOME is not set");
	return home;
}

std::string xdg_config_home()
{
	const char *xdg = std::getenv("XDG_CONFIG_HOME");
	if (xdg && *xdg == '/')
		return xdg;
	return home_dir() + "/.config";
}

std::string expand_home(const std::string &path)
{
	if (path == "~")
		return home_dir();
	if (path.rfind("~/", 0) == 0)
		return home_dir() + path.substr(1);
	return path;
}

// Tables merge key by key; any other value from OVER replaces BASE's.
void merge_into(toml::table &base, const toml::table &over)
{
	for (const auto &[key, node] : over) {
		auto *base_node = base.get(key);
		if (base_node && base_node->is_table() && node.is_table()) {
			merge_into(*base_node->as_table(), *node.as_table());
			continue;
		}
		base.insert_or_assign(key, node);
	}
}

toml::table parse_one(const std::string &path)
{
	try {
		return toml::parse_file(path);
	} catch (const toml::parse_error &error) {
		std::ostringstream message;
		message << path << ':' << error.source().begin.line << ':' << error.source().begin.column << ": "
			<< error.description();
		throw std::runtime_error(message.str());
	}
}

// Reads FILE with its [include] paths before it, into RESULT.
void read_with_includes(const std::string &file, toml::table &result, std::vector<std::string> &sources, int depth)
{
	if (depth > 8)
		throw std::runtime_error(file + ": [include] goes more than 8 files deep");
	toml::table table = parse_one(file);
	if (auto *include = table.get("include")) {
		const toml::table *include_table = include->as_table();
		if (!include_table)
			throw std::runtime_error(file + ": [include] must be a table");
		if (auto *paths = include_table->get("paths")) {
			const toml::array *array = paths->as_array();
			if (!array)
				throw std::runtime_error(file + ": include.paths must be an array of strings");
			for (const auto &entry : *array) {
				auto value = entry.value<std::string>();
				if (!value)
					throw std::runtime_error(file + ": include.paths must be an array of strings");
				std::string path = expand_home(*value);
				if (!path.empty() && path[0] != '/')
					path = (fs::path(file).parent_path() / path).string();
				if (!fs::exists(path)) {
					std::cerr << "lyona-upgrade-all: " << file << ": included file not found: " << path << '\n';
					continue;
				}
				read_with_includes(path, result, sources, depth + 1);
			}
		}
		table.erase("include");
	}
	merge_into(result, table);
	sources.push_back(file);
}

[[noreturn]] void wrong_type(const std::string &key, const char *expected)
{
	throw std::runtime_error(key + " must be " + expected);
}

const toml::table *table_at(const toml::table &document, const char *name)
{
	const auto *node = document.get(name);
	if (!node)
		return nullptr;
	if (!node->is_table())
		wrong_type(std::string("[") + name + "]", "a table");
	return node->as_table();
}

void read_bool(const toml::table *table, const char *section, const char *key, bool &out)
{
	if (!table)
		return;
	if (const auto *node = table->get(key)) {
		auto value = node->value<bool>();
		if (!value || !node->is_boolean())
			wrong_type(std::string(section) + '.' + key, "true or false");
		out = *value;
	}
}

void read_int(const toml::table *table, const char *section, const char *key, int &out, int minimum)
{
	if (!table)
		return;
	if (const auto *node = table->get(key)) {
		if (!node->is_integer())
			wrong_type(std::string(section) + '.' + key, "a whole number");
		auto value = node->value<int64_t>().value_or(0);
		if (value < minimum || value > 1000000)
			wrong_type(std::string(section) + '.' + key, ("a whole number from " + std::to_string(minimum)).c_str());
		out = static_cast<int>(value);
	}
}

void read_string(const toml::table *table, const char *section, const char *key, std::string &out)
{
	if (!table)
		return;
	if (const auto *node = table->get(key)) {
		if (!node->is_string())
			wrong_type(std::string(section) + '.' + key, "a string");
		out = *node->value<std::string>();
	}
}

void read_strings(const toml::table *table, const char *section, const char *key, std::vector<std::string> &out)
{
	if (!table)
		return;
	if (const auto *node = table->get(key)) {
		const toml::array *array = node->as_array();
		if (!array)
			wrong_type(std::string(section) + '.' + key, "an array of strings");
		out.clear();
		for (const auto &entry : *array) {
			if (!entry.is_string())
				wrong_type(std::string(section) + '.' + key, "an array of strings");
			out.push_back(*entry.value<std::string>());
		}
	}
}

// Arguments given as one string ("--nodevel --batchinstall") or as an array.
void read_arguments(const toml::table *table, const char *section, const char *key, std::vector<std::string> &out)
{
	if (!table)
		return;
	if (const auto *node = table->get(key)) {
		if (node->is_string()) {
			out = split_words(*node->value<std::string>());
			return;
		}
		read_strings(table, section, key, out);
	}
}

void read_commands(const toml::table *table, const char *section, std::vector<std::pair<std::string, std::string>> &out)
{
	if (!table)
		return;
	out.clear();
	for (const auto &[key, node] : *table) {
		if (!node.is_string())
			wrong_type(std::string("[") + section + "] " + std::string(key.str()), "a string");
		out.emplace_back(std::string(key.str()), *node.value<std::string>());
	}
}

} // namespace

std::string config_path(const std::optional<std::string> &override_path)
{
	if (override_path)
		return expand_home(*override_path);
	return xdg_config_home() + "/lyona/upgrade-all.toml";
}

std::string config_dir_path(const std::string &config_file)
{
	fs::path path(config_file);
	return (path.parent_path() / (path.stem().string() + ".d")).string();
}

std::string topgrade_config_path() { return xdg_config_home() + "/topgrade.toml"; }

Config load_config(const std::string &path)
{
	Config config;
	toml::table document;

	std::string dir = config_dir_path(path);
	std::error_code error;
	if (fs::is_directory(dir, error)) {
		std::vector<std::string> files;
		for (const auto &entry : fs::directory_iterator(dir, error)) {
			if (entry.path().extension() == ".toml" && entry.is_regular_file(error))
				files.push_back(entry.path().string());
		}
		std::sort(files.begin(), files.end());
		for (const auto &file : files)
			read_with_includes(file, document, config.sources, 0);
	}
	if (fs::exists(path, error))
		read_with_includes(path, document, config.sources, 0);

	try {
		const toml::table *misc = table_at(document, "misc");
		read_bool(misc, "misc", "allow_root", config.allow_root);
		read_bool(misc, "misc", "pre_sudo", config.pre_sudo);
		read_bool(misc, "misc", "sudo_loop", config.sudo_loop);
		read_int(misc, "misc", "sudo_loop_interval", config.sudo_loop_interval, 1);
		read_string(misc, "misc", "sudo_command", config.sudo_command);
		read_strings(misc, "misc", "disable", config.disable);
		read_strings(misc, "misc", "only", config.only);
		read_strings(misc, "misc", "first", config.first);
		read_strings(misc, "misc", "last", config.last);
		read_strings(misc, "misc", "ignore_failures", config.ignore_failures);
		read_bool(misc, "misc", "set_title", config.set_title);
		read_bool(misc, "misc", "display_time", config.display_time);
		if (misc && misc->get("assume_yes")) {
			bool yes = false;
			read_bool(misc, "misc", "assume_yes", yes);
			config.assume_yes = yes;
		}
		read_bool(misc, "misc", "ask_retry", config.ask_retry);
		read_int(misc, "misc", "auto_retry", config.auto_retry, 0);
		read_bool(misc, "misc", "show_skipped", config.show_skipped);
		read_bool(misc, "misc", "run_in_tmux", config.run_in_tmux);
		read_string(misc, "misc", "tmux_session_mode", config.tmux_session_mode);
		if (config.tmux_session_mode != "attach_if_not_in_session" && config.tmux_session_mode != "attach_always")
			wrong_type("misc.tmux_session_mode", "\"attach_if_not_in_session\" or \"attach_always\"");
		read_arguments(misc, "misc", "tmux_arguments", config.tmux_arguments);
		read_bool(misc, "misc", "cleanup", config.cleanup);
		read_bool(misc, "misc", "notify_each_step", config.notify_each_step);
		std::string notify_end = "always";
		read_string(misc, "misc", "notify_end", notify_end);
		if (notify_end == "always")
			config.notify_end = NotifyEnd::Always;
		else if (notify_end == "never")
			config.notify_end = NotifyEnd::Never;
		else if (notify_end == "on_failure")
			config.notify_end = NotifyEnd::OnFailure;
		else
			wrong_type("misc.notify_end", "\"always\", \"never\" or \"on_failure\"");
		read_bool(misc, "misc", "show_distribution_summary", config.show_distribution_summary);

		const toml::table *linux_table = table_at(document, "linux");
		read_string(linux_table, "linux", "arch_package_manager", config.arch_package_manager);
		for (const char *key : {"yay_arguments", "trizen_arguments", "pikaur_arguments", "pamac_arguments",
			     "aura_aur_arguments", "aura_pacman_arguments", "garuda_update_arguments", "shelly_arguments"}) {
			std::vector<std::string> arguments;
			read_arguments(linux_table, "linux", key, arguments);
			if (!arguments.empty())
				config.helper_arguments[key] = arguments;
		}
		read_bool(linux_table, "linux", "show_arch_news", config.show_arch_news);

		read_commands(table_at(document, "pre_commands"), "pre_commands", config.pre_commands);
		read_commands(table_at(document, "post_commands"), "post_commands", config.post_commands);
		read_commands(table_at(document, "commands"), "commands", config.commands);
	} catch (const std::runtime_error &problem) {
		std::string where = config.sources.empty() ? path : config.sources.back();
		throw std::runtime_error(where + ": " + problem.what());
	}

	config.document = std::move(document);
	return config;
}

std::string default_config_text()
{
	return R"(# lyona-upgrade-all configuration. Keys use Topgrade's names; see
# `lyona-upgrade-all --config-reference` for every key this version reads.

[misc]
# disable = ["emacs"]
# assume_yes = false
# show_skipped = false
# sudo_loop = false

[linux]
# Which AUR helper the system step uses: autodetect (the first found of
# garuda-update, paru, yay, pikaur, pamac, trizen, aura), one of those names,
# or pacman.
# arch_package_manager = "autodetect"

[commands]
# "Name" = "command run with sh -c"
)";
}

std::optional<std::string> offer_topgrade_import(const std::string &path, bool interactive, bool dry)
{
	std::error_code error;
	if (fs::exists(path, error))
		return std::nullopt;
	std::string topgrade = topgrade_config_path();
	if (!fs::is_regular_file(topgrade, error))
		return std::nullopt;
	if (!interactive || dry)
		return "Topgrade's settings (" + topgrade + ") are not used; run lyona-upgrade-all in a terminal once to import them.";

	std::cout << "Import Topgrade's settings from " << topgrade << " into " << path
		  << "? Topgrade's file is not changed. [Y/n] " << std::flush;
	std::string answer;
	if (!std::getline(std::cin, answer))
		answer = "n";
	bool yes = answer.empty() || answer[0] == 'y' || answer[0] == 'Y';

	fs::create_directories(fs::path(path).parent_path(), error);
	if (error)
		throw std::runtime_error("cannot create " + fs::path(path).parent_path().string() + ": " + error.message());
	std::string temporary = path + ".new";
	{
		std::ofstream out(temporary, std::ios::trunc);
		if (!out)
			throw std::runtime_error("cannot write " + temporary + ": " + std::strerror(errno));
		if (yes) {
			std::ifstream in(topgrade);
			out << "# Imported from " << topgrade << " by lyona-upgrade-all. Topgrade's file was not changed.\n";
			out << in.rdbuf();
		} else {
			out << "# Topgrade's settings were not imported (asked once).\n" << default_config_text();
		}
		if (!out.flush())
			throw std::runtime_error("cannot write " + temporary);
	}
	fs::rename(temporary, path, error);
	if (error)
		throw std::runtime_error("cannot write " + path + ": " + error.message());
	if (yes)
		return "Imported Topgrade's settings into " + path + '.';
	return "Not imported; the settings are in " + path + '.';
}

std::string config_reference_text()
{
	return R"(# Every key lyona-upgrade-all reads, with its default. The names are
# Topgrade's, so a Topgrade file works as it is; keys this version does not
# read are kept and ignored. Files in upgrade-all.d/ beside the file are
# read first (in name order), then [include] paths, then the file.

[include]
# paths = ["/etc/lyona/upgrade-all.toml"]   # read before this file

[misc]
# allow_root = false            # run as root without asking
# pre_sudo = false              # ask for the sudo password at the start
# sudo_loop = false             # keep sudo's timestamp fresh while running
# sudo_loop_interval = 240      # seconds between refreshes
# sudo_command = "sudo"         # the command that runs commands as root
# disable = []                  # steps not to run (as --disable)
# only = []                     # run only these steps (as --only)
# first = []                    # run these steps before the others
# last = []                     # run these steps after the others
# ignore_failures = []          # a failure of these steps does not fail the run
# set_title = true              # show the current step in the terminal title
# display_time = true           # show the time in step headings
# assume_yes = false            # answer the tools' own prompts with yes (as -y)
# ask_retry = true              # after a failure, ask whether to retry
# auto_retry = 0                # retry a failed step this many times first
# show_skipped = false          # list skipped steps and why (as --show-skipped)
# run_in_tmux = false           # run inside tmux (as -t)
# tmux_session_mode = "attach_if_not_in_session"  # or "attach_always"
# tmux_arguments = ""           # arguments for every tmux command
# cleanup = false               # remove old package files after updating (as -c)
# notify_each_step = false      # a desktop notification after each step
# notify_end = "always"         # "always", "never" or "on_failure"
# show_distribution_summary = true  # list .pacnew/.pacsave files at the end

[pre_commands]                  # run before every step, in name order
# "Name" = "command"

[post_commands]                 # run after every step, in name order
# "Name" = "command"

[commands]                      # the custom_commands step, in name order
# "Name" = "command"            # run with sh -c; "-i command" uses $SHELL -i

[linux]
# arch_package_manager = "autodetect"  # autodetect, garuda_update, paru, yay,
#                               # pikaur, pamac, trizen, aura or pacman
# show_arch_news = true         # paru and yay: show unread Arch news first
# yay_arguments = ""            # extra arguments for yay or paru
# pikaur_arguments = ""
# pamac_arguments = ""
# trizen_arguments = ""
# aura_pacman_arguments = ""    # aura's repository upgrade (-Syu)
# aura_aur_arguments = ""       # aura's AUR upgrade (-Au)
# garuda_update_arguments = ""
)";
}

} // namespace upgrade_all
