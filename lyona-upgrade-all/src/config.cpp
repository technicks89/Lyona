// lyona-upgrade-all: configuration (#563, D-37 decision 6).
//
// Clean-room: the key names and their meanings are from
// `topgrade --config-reference` (18.0.0); no Topgrade source was read.
#include "config.hpp"
#include "executor.hpp"

#include <toml++/toml.hpp>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <sstream>
#include <stdexcept>

#include <fcntl.h>
#include <unistd.h>

namespace fs = std::filesystem;

namespace upgrade_all {

struct Document {
	toml::table table;
};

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

enum class Kind { Missing, File, Directory, Other };

// What is at PATH. Absent is not an error; anything else that stops it being
// read is, so a run never goes ahead without the user's settings.
Kind probe(const std::string &path)
{
	std::error_code error;
	fs::file_status status = fs::status(path, error);
	if (error && error != std::errc::no_such_file_or_directory && error != std::errc::not_a_directory)
		throw std::runtime_error("cannot read " + path + ": " + error.message());
	switch (status.type()) {
	case fs::file_type::not_found:
	case fs::file_type::none:
		return Kind::Missing;
	case fs::file_type::regular:
		return Kind::File;
	case fs::file_type::directory:
		return Kind::Directory;
	default:
		return Kind::Other;
	}
}

void apply_document(const toml::table &document, Config &config);

// At most this many files are read in one load, includes and repeats
// included, so an include loop or fan-out cannot run away.
constexpr int kFileBudget = 64;

// Reads FILE with its [include] paths before it, into RESULT.
void read_with_includes(const std::string &file, toml::table &result, std::vector<std::string> &sources, int depth,
	int &budget)
{
	if (depth > 8)
		throw std::runtime_error(file + ": [include] goes more than 8 files deep");
	if (--budget < 0)
		throw std::runtime_error(file + ": [include] reads more than " + std::to_string(kFileBudget) + " files in all");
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
				if (probe(path) == Kind::Missing) {
					std::cerr << "lyona-upgrade-all: " << file << ": included file not found: " << path << '\n';
					continue;
				}
				read_with_includes(path, result, sources, depth + 1, budget);
			}
		}
		table.erase("include");
	}
	// Each file is checked on its own first, so a wrong value is reported
	// against the file it is in.
	try {
		Config scratch;
		apply_document(table, scratch);
	} catch (const std::runtime_error &problem) {
		throw std::runtime_error(file + ": " + problem.what());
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

namespace {

const toml::node *step_key(const Config &config, const char *section, const char *key)
{
	if (!config.document)
		return nullptr;
	const auto *table = config.document->table.get(section);
	if (!table || !table->is_table())
		return nullptr;
	return table->as_table()->get(key);
}

} // namespace

bool config_bool(const Config &config, const char *section, const char *key, bool fallback)
{
	const auto *node = step_key(config, section, key);
	return node ? node->value<bool>().value_or(fallback) : fallback;
}

int config_int(const Config &config, const char *section, const char *key, int fallback)
{
	const auto *node = step_key(config, section, key);
	return node ? static_cast<int>(node->value<int64_t>().value_or(fallback)) : fallback;
}

std::string config_string(const Config &config, const char *section, const char *key, const std::string &fallback)
{
	const auto *node = step_key(config, section, key);
	return node ? node->value<std::string>().value_or(fallback) : fallback;
}

std::vector<std::string> config_strings(const Config &config, const char *section, const char *key,
	const std::vector<std::string> &fallback)
{
	const auto *node = step_key(config, section, key);
	if (!node || !node->is_array())
		return fallback;
	std::vector<std::string> out;
	for (const auto &entry : *node->as_array())
		out.push_back(entry.value<std::string>().value_or(""));
	return out;
}

std::vector<std::string> config_arguments(const Config &config, const char *section, const char *key,
	const std::vector<std::string> &fallback)
{
	const auto *node = step_key(config, section, key);
	if (!node)
		return fallback;
	if (node->is_string())
		return split_words(*node->value<std::string>());
	return config_strings(config, section, key, fallback);
}

std::string expand_user_path(const std::string &path) { return expand_home(path); }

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
	int budget = kFileBudget;

	std::string dir = config_dir_path(path);
	Kind dir_kind = probe(dir);
	if (dir_kind == Kind::Directory) {
		std::vector<std::string> files;
		std::error_code error;
		fs::directory_iterator entries(dir, error);
		if (error)
			throw std::runtime_error("cannot read " + dir + ": " + error.message());
		for (; entries != fs::directory_iterator(); entries.increment(error)) {
			if (error)
				throw std::runtime_error("cannot read " + dir + ": " + error.message());
			const auto &entry = *entries;
			if (entry.path().extension() == ".toml" && probe(entry.path().string()) == Kind::File)
				files.push_back(entry.path().string());
		}
		if (error)
			throw std::runtime_error("cannot read " + dir + ": " + error.message());
		std::sort(files.begin(), files.end());
		for (const auto &file : files)
			read_with_includes(file, document, config.sources, 0, budget);
	} else if (dir_kind != Kind::Missing) {
		throw std::runtime_error(dir + " is not a directory");
	}
	Kind file_kind = probe(path);
	if (file_kind == Kind::File)
		read_with_includes(path, document, config.sources, 0, budget);
	else if (file_kind != Kind::Missing)
		throw std::runtime_error(path + " is not a file");

	// Every file was checked on its own; this reads the merged result.
	apply_document(document, config);
	config.document = std::make_shared<const Document>(Document{std::move(document)});
	return config;
}

namespace {

// The keys the steps of later phases read (#564 onward), with their types:
// b true/false, i whole number from 0, s string, a array of strings, w
// arguments (a string or an array of strings). Names from `topgrade --config-reference`.
struct KeySpec {
	const char *section;
	const char *key;
	char type;
};
constexpr KeySpec kStepKeys[] = {
	{"python", "enable_pip_review", 'b'},
	{"python", "enable_pip_review_local", 'b'},
	{"python", "enable_pipupgrade", 'b'},
	{"python", "pipupgrade_arguments", 'w'},
	{"python", "poetry_force_self_update", 'b'},
	{"conda", "env_names", 'a'},
	{"conda", "env_paths", 'a'},
	{"composer", "self_update", 'b'},
	{"go", "gup_exclude", 'a'},
	{"npm", "use_sudo", 'b'},
	{"yarn", "use_sudo", 'b'},
	{"deno", "version", 's'},
	{"deno", "no_delta", 'b'},
	{"viteplus", "use_sudo", 'b'},
	{"julia", "startup_file", 'b'},
	{"zigup", "target_versions", 'a'},
	{"zigup", "cleanup", 'b'},
	{"pixi", "include_release_notes", 'b'},
	{"cargo", "git", 'b'},
	{"cargo", "quiet", 'b'},
	{"cargo", "locked", 'b'},
	{"rustup", "channels", 'a'},
	{"uv", "cache_force", 'b'},
	{"mise", "bump", 'b'},
	{"mise", "jobs", 'i'},
	{"mise", "interactive", 'b'},
	{"mise", "quiet", 'b'},
	{"mise", "silent", 'b'},
	{"mise", "verbose", 'b'},
	{"linux", "enable_tlmgr", 'b'},
	{"vim", "force_plug_update", 'b'},
	{"brew", "autoremove", 'b'},
	{"brew", "fetch_head", 'b'},
	{"flatpak", "use_sudo", 'b'},
	{"pkgfile", "enable", 'b'},
	{"linux", "nix_env_arguments", 'w'},
	{"linux", "home_manager_arguments", 'w'},
	{"misc", "nix_handler", 's'},
	{"containers", "ignored_containers", 'a'},
	{"containers", "runtime", 's'},
	{"containers", "system_prune", 'b'},
	{"containers", "use_sudo", 'b'},
	{"distrobox", "use_root", 'b'},
	{"distrobox", "containers", 'a'},
	{"vagrant", "directories", 'a'},
	{"vagrant", "power_on", 'b'},
	{"vagrant", "always_suspend", 'b'},
	{"vim", "vim_pack_prune", 'b'},
	{"vscode", "profile", 's'},
	{"git", "max_concurrency", 'i'},
	{"git", "repos", 'a'},
	{"git", "pull_predefined", 'b'},
	{"git", "arguments", 'w'},
	{"git", "fetch_only", 'b'},
	{"git", "fallback_to_fetch_default", 'b'},
	{"chezmoi", "exclude_encrypted", 'b'},
	{"sheldon", "quiet", 'b'},
	{"sheldon", "verbose", 'b'},
	{"misc", "remote_topgrades", 'a'},
	{"misc", "remote_topgrade_path", 's'},
	{"misc", "ssh_arguments", 'w'},
	{"firmware", "upgrade", 'b'},
	{"lensfun", "use_sudo", 'b'},
	{"mandb", "enable", 'b'},
	{"skills", "package_manager", 's'},
	{"skills", "version", 's'},
	// #594
	{"flutter", "force", 'b'},
	{"doom", "aot", 'b'},
	{"zigup", "install_dir", 's'},
	{"zigup", "path_link", 's'},
	{"vscode", "cleanup_obsolete_extensions", 'b'},
	{"vim", "show_output", 'b'},
	{"misc", "bashit_branch", 's'},
	{"linux", "nix_arguments", 'w'},
};

void check_step_keys(const toml::table &document)
{
	for (const auto &spec : kStepKeys) {
		const toml::table *section = table_at(document, spec.section);
		if (!section)
			continue;
		bool flag = false;
		int number = 0;
		std::string text;
		std::vector<std::string> list;
		switch (spec.type) {
		case 'b':
			read_bool(section, spec.section, spec.key, flag);
			break;
		case 'i':
			read_int(section, spec.section, spec.key, number, 0);
			break;
		case 's':
			read_string(section, spec.section, spec.key, text);
			break;
		case 'a':
			read_strings(section, spec.section, spec.key, list);
			break;
		default:
			read_arguments(section, spec.section, spec.key, list);
			break;
		}
	}
}

void apply_document(const toml::table &document, Config &config)
{
	check_step_keys(document);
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
	read_strings(misc, "misc", "log_filters", config.log_filters);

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
}

} // namespace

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
# Which AUR helper the system step uses: autodetect (the first installed of
# the programs garuda-update, paru, yay, pikaur, pamac, trizen, aura and
# shelly), or
# one of garuda_update, paru, yay, pikaur, pamac, trizen, aura, shelly and
# pacman.
# arch_package_manager = "autodetect"

[commands]
# "Name" = "command run with sh -c"
)";
}

namespace {

// Writes TEXT to the private file FD (from mkstemp) through stdio, flushed
// and synced, and closes it. FD is always closed, also on failure.
void write_private_file(int fd, const std::string &text, const std::string &name)
{
	FILE *file = fdopen(fd, "w");
	if (!file) {
		int problem = errno;
		close(fd);
		throw std::runtime_error("cannot write " + name + ": " + std::strerror(problem));
	}
	bool ok = std::fwrite(text.data(), 1, text.size(), file) == text.size() && std::fflush(file) == 0 &&
		fsync(fileno(file)) == 0;
	int problem = errno;
	if (std::fclose(file) != 0 && ok) {
		ok = false;
		problem = errno;
	}
	if (!ok)
		throw std::runtime_error("cannot write " + name + ": " + std::strerror(problem));
}

// Topgrade's file as it will read from its new place: relative [include]
// paths are made absolute against Topgrade's folder (the TOML is then written
// out again, without its comments, which the header says). Anything that does
// not parse is copied as it is, and loading it reports the problem.
std::string imported_text(const std::string &topgrade, const std::string &text, std::string &header)
{
	header = "# Imported from " + topgrade + " by lyona-upgrade-all. Topgrade's file was not changed.\n";
	toml::table table;
	try {
		table = toml::parse(text, topgrade);
	} catch (const toml::parse_error &) {
		return text;
	}
	auto *paths = table["include"]["paths"].as_array();
	if (!paths)
		return text;
	bool changed = false;
	fs::path base = fs::path(topgrade).parent_path();
	for (auto &entry : *paths) {
		auto *value = entry.as_string();
		// Absolute, or home-relative the way expand_home reads it ("~" and
		// "~/..."); everything else, "~name" included, is relative.
		if (!value)
			continue;
		const std::string &text = value->get();
		if (text.empty() || text[0] == '/' || text == "~" || text.rfind("~/", 0) == 0)
			continue;
		value->get() = (base / value->get()).string();
		changed = true;
	}
	if (!changed)
		return text;
	header += "# Its relative [include] paths were made absolute, so its comments were not kept.\n";
	std::ostringstream out;
	out << table << '\n';
	return out.str();
}

} // namespace

std::optional<std::string> offer_topgrade_import(const std::string &path, bool interactive, bool dry)
{
	if (probe(path) != Kind::Missing)
		return std::nullopt;
	std::string topgrade = topgrade_config_path();
	if (probe(topgrade) != Kind::File)
		return std::nullopt;
	if (!interactive || dry)
		return "Topgrade's settings (" + topgrade + ") are not used; run lyona-upgrade-all in a terminal once to import them.";

	std::cout << "Import Topgrade's settings from " << topgrade << " into " << path
		  << "? Topgrade's file is not changed. [Y/n] " << std::flush;
	std::string answer;
	if (!std::getline(std::cin, answer))
		answer = "n";
	bool yes = answer.empty() || answer[0] == 'y' || answer[0] == 'Y';

	std::string content;
	if (yes) {
		std::ifstream in(topgrade, std::ios::binary);
		if (!in)
			throw std::runtime_error("cannot read " + topgrade + ": " + std::strerror(errno));
		std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
		if (in.bad())
			throw std::runtime_error("cannot read " + topgrade);
		std::string header;
		std::string body = imported_text(topgrade, text, header);
		content = header + body;
	} else {
		content = "# Topgrade's settings were not imported (asked once).\n" + default_config_text();
	}

	std::error_code error;
	fs::create_directories(fs::path(path).parent_path(), error);
	if (error)
		throw std::runtime_error("cannot create " + fs::path(path).parent_path().string() + ": " + error.message());

	// A private file of its own (mkstemp: 0600, created exclusively), linked
	// into place only if no file is there: one written while the question
	// waited is kept, not replaced.
	std::string staging = path + ".XXXXXX";
	int fd = mkstemp(staging.data());
	if (fd < 0)
		throw std::runtime_error("cannot write in " + fs::path(path).parent_path().string() + ": " + std::strerror(errno));
	try {
		write_private_file(fd, content, staging);
	} catch (...) {
		unlink(staging.c_str());
		throw;
	}
	if (link(staging.c_str(), path.c_str()) != 0) {
		int problem = errno;
		unlink(staging.c_str());
		if (problem == EEXIST)
			return path + " was created meanwhile; it is used as it is.";
		throw std::runtime_error("cannot write " + path + ": " + std::strerror(problem));
	}
	unlink(staging.c_str());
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
# nix_handler = "autodetect"    # home_manager: autodetect (nh if installed), nh
#                               # or vanilla (home-manager)
# remote_topgrades = []         # hosts the remotes step updates over ssh
# remote_topgrade_path = "lyona-upgrade-all"  # the command line run there, in
#                               # the login shell, flags and all (for example
#                               # "lyona-upgrade-all -y" or "topgrade"); a
#                               # lyona-upgrade-all there gets --disable remotes
# ssh_arguments = ""            # ssh options, before the host
# bashit_branch = "stable"      # the Bash-it branch the shell step updates to
# log_filters = []              # Topgrade's tracing directives (as --log-filter):
#                               # a debug level shows every command (as -v),
#                               # trace every check too (as -vv)

[pre_commands]                  # run once, before the first step, in name order
# "Name" = "command"

[post_commands]                 # run once, after the last step, in name order
# "Name" = "command"

[commands]                      # the custom_commands step, in name order
# "Name" = "command"            # run with sh -c; "-i command" uses $SHELL -i

[linux]
# arch_package_manager = "autodetect"  # autodetect, garuda_update, paru, yay,
#                               # pikaur, pamac, trizen, aura, shelly or
#                               # pacman (autodetect tries shelly last)
# show_arch_news = true         # paru and yay: show unread Arch news first
# yay_arguments = ""            # extra arguments for yay or paru
# pikaur_arguments = ""
# pamac_arguments = ""
# trizen_arguments = ""
# aura_pacman_arguments = ""    # aura's repository upgrade (-Syu)
# aura_aur_arguments = ""       # aura's AUR upgrade (-Au)
# garuda_update_arguments = ""
# shelly_arguments = ""         # after shelly upgrade all
# enable_tlmgr = false          # the tlmgr step (TeX Live), with sudo if needed
# nix_env_arguments = ""        # extra arguments for nix-env --upgrade
# home_manager_arguments = []   # extra arguments for home-manager switch (with
#                               # nix_handler = "autodetect", they pick it over nh)
# nix_arguments = ""            # accepted, not used: Topgrade passes it only to
#                               # NixOS's own rebuild, which Arch does not have

# The language toolchain steps (lyona-upgrade-all --list-steps):

[python]
# enable_pip_review = false     # the pip_review step: pip-review --auto
# enable_pip_review_local = false  # the pip_review_local step: --local --auto
# enable_pipupgrade = false     # the pipupgrade step
# pipupgrade_arguments = "-y -u --pip-path pip"
# poetry_force_self_update = false  # update a Poetry not from its own installer

[conda]
# env_names = []                # more environments to update, by name
# env_paths = []                # and by path

[composer]
# self_update = true            # composer self-update, when the user can

[go]
# gup_exclude = []              # binaries gup update leaves alone

[npm]
# use_sudo = false              # update a global folder that is not yours

[yarn]
# use_sudo = false              # yarn global upgrade with sudo

[deno]
# version = ""                  # stable, rc, canary or a version number
# no_delta = false              # download the whole binary

[viteplus]
# use_sudo = false              # vp update -g with sudo

[julia]
# startup_file = true           # false: julia --startup-file=no

[zigup]
# target_versions = ["master"]  # each fetched
# cleanup = false               # keep those versions, clean the rest
# install_dir = ""              # zigup --install-dir (~ is home)
# path_link = ""                # zigup --path-link: the zig symlink (~ is home)

[flutter]
# force = false                 # flutter upgrade --force (discards local changes
#                               # in Flutter's checkout)

[pixi]
# include_release_notes = false

[cargo]
# git = true                    # cargo install-update -g
# quiet = false                 # -q
# locked = false                # --locked

[rustup]
# channels = []                 # rustup update CHANNEL...; empty: all

[uv]
# cache_force = false           # uv cache prune --force (with -c)

[vim]
# force_plug_update = false     # vim-plug: PlugUpdate! instead of PlugUpdate
# vim_pack_prune = false        # Neovim vim.pack: remove inactive packages first
# show_output = false           # accepted: the plugin updates' output is always
#                               # shown here

[vscode]
# profile = ""                  # the profile whose extensions are updated
# cleanup_obsolete_extensions = false  # after updating, remove the extension
#                               # folders the editor's .obsolete file marks

[doom]
# aot = false                   # doom upgrade --aot (native compilation)

[mise]
# bump = false
# jobs = 0                      # 0: mise's own default
# interactive = false
# quiet = false
# silent = false
# verbose = false

# Containers, VMs and other package managers:

[brew]
# autoremove = false            # brew autoremove after upgrading formulae
# fetch_head = false            # brew upgrade --fetch-HEAD

[flatpak]
# use_sudo = false              # sudo for the system installation (else polkit)

[pkgfile]
# enable = false                # the pkgfile step (sudo pkgfile --update)

[containers]
# runtime = "docker"            # or "podman"
# ignored_containers = []       # images not to pull (wildcards allowed)
# system_prune = false          # system prune --force after pulling
# use_sudo = false              # for a runtime that is not rootless

[distrobox]
# containers = []               # only these (default: all)
# use_root = false              # distrobox upgrade --root

[vagrant]
# directories = []              # projects whose machines run lyona-upgrade-all
# power_on = true               # start stopped machines for that, then stop them
# always_suspend = false        # suspend them instead of halting

[git]
# repos = []                    # more repositories to pull (globs; ~ is home)
# pull_predefined = true        # also ${XDG_CONFIG_HOME:-~/.config}/{i3,fish,
#                               # openbox,bspwm,sway}; a relative
#                               # XDG_CONFIG_HOME is ignored
# arguments = ""                # added to each git pull, or to the fetch with
#                               # fetch_only (not the fallback's fetch)
# fetch_only = false            # git fetch instead of git pull
# fallback_to_fetch_default = false # off the default branch: fetch that branch
# max_concurrency = 5           # accepted; repositories are pulled one by one

[chezmoi]
# exclude_encrypted = false     # chezmoi update --exclude=encrypted

[sheldon]
# quiet = false                 # sheldon --quiet
# verbose = false               # sheldon --verbose

# The rest:

[firmware]
# upgrade = false               # fwupdmgr update; false only lists updates

[lensfun]
# use_sudo = false              # update the system's database, not yours

[mandb]
# enable = false                # the mandb step (man-db.timer usually does it)

[skills]
# package_manager = "npm"       # runs skills when it is not installed: npm
#                               # (npx), pnpm (pnpx), bun (bunx) or yarn
#                               # (yarn dlx)
# version = "1.10.1"            # the skills release those fetch: a release
#                               # number only (1.11.0, 1.11.0-rc.1), never
#                               # "latest" or a range
)";
}

} // namespace upgrade_all
