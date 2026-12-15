// lyona-upgrade-all: the rest: remote hosts, system services, firmware,
// security databases, AI tools and others (#568).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [misc] remote_topgrades,
//   remote_topgrade_path, ssh_arguments; [firmware] upgrade; [lensfun]
//   use_sudo; [mandb] enable; [skills] package_manager (names and
//   meanings). `topgrade --help` 18.0.0: --remote-host-limit. `topgrade -n`
//   18.0.0 (black-box, with fake tools): which program each step looks for
//   and the commands it runs; that audit and tailscale do nothing on Linux;
//   that cursor-agent and lucid are run as `cursor-agent update` and `sudo
//   lucid update` (no documentation of their own was found for these two).
// - Each tool's own documentation or source:
//   adless (README: `adless update`, which rewrites /etc/hosts; its
//   configuration at $ADLESS_CONFIG_PATH, $ADLESS_CONFIG_HOME/config.yml or
//   $XDG_CONFIG_HOME/adless/config.yml, chosen with --config-file);
//   Antigravity CLI (`agy update`); auto-cpufreq (README: the installer's
//   copy lives in /opt/auto-cpufreq, `sudo auto-cpufreq --update`); Certbot
//   (`certbot renew`); ClamAV (freshclam(1): started by root it drops to
//   the clamav user, which owns the database folder); Claude Code (`claude
//   update --help`, `claude plugin --help`: `plugin marketplace update`
//   updates every marketplace, `plugin list --json` (IDs are
//   plugin@marketplace), `plugin marketplace list --json`, `plugin update
//   <id> --scope user`, whose -y would accept a changed install command, so
//   it is never passed); Codex (codex-rs/cli/src/main.rs: `codex update`);
//   CrowdSec (cmd/crowdsec-cli/clihub/hub.go: `cscli hub update` downloads
//   the index, `cscli hub upgrade` upgrades the installed items); Cursor's
//   install script (cursor.com/install: links ~/.local/bin/cursor-agent);
//   fwupd (fwupdmgr(1): `refresh`, `get-updates`, `update`; exit status 2
//   means there was nothing to do); Hermes Agent (README: `hermes update`);
//   jetpack (ankane/jetpack README: `jetpack global update`); Lensfun
//   (lensfun-update-data: as root it updates the system database, else the
//   user's; exit status 1 and "No newer database was found" when nothing is
//   newer, while an uncaught error also exits 1); Lerd
//   (docs/reference/commands.md: `lerd update`, which asks first and defers
//   a package's copy to the package manager); man-db (mandb(8): `mandb`,
//   `--user-db`); needrestart (its usage text: `-r l` lists only); Ollama
//   (`ollama list`, `ollama pull` fetches only what changed; `ollama serve`
//   starts the server, OLLAMA_HOST says where it listens and where the
//   client looks, 127.0.0.1:11434 by default, docs/faq.md; with no server,
//   the client says "could not connect to ollama server, run 'ollama serve'
//   to start it". Topgrade 18.0.0, black box (#597): a dry run skips the
//   step when no server answers, a real run starts a temporary `ollama
//   serve` and stops it afterwards); OpenCode
//   (packages/cli: `opencode upgrade` detects how it was installed); Pi
//   (earendil-works/pi docs/cli.md: `pi update --all` updates Pi and its
//   packages, `--extensions` only the packages, which still works when a
//   package manager provides Pi); pre-commit (`pre-commit gc`); ProtonPlus
//   (docs/usage.md: `protonplus update all`, or through `flatpak run
//   com.vysp3r.ProtonPlus`; `--help` lists the commands); protonup
//   (protonup/cli.py: `protonup`, `--yes`); rtcl (README: `rupdate`); skills
//   (vercel-labs/skills docs/commands.md: `skills update -g`;
//   src/lock/global.ts: the global lock at
//   $XDG_STATE_HOME/skills/.skill-lock.json, else ~/.agents/.skill-lock.json);
//   ssh(1) (options before the host; the rest is the remote command).
#include "common.hpp"

#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <regex>
#include <sstream>

#include <arpa/inet.h>
#include <netinet/in.h>
#include <unistd.h>

namespace upgrade_all {

namespace {

// One command as root, the tool's own way of updating what it serves.
StepResult as_root(const StepContext &context, const char *program, const char *title,
	std::vector<std::string> arguments)
{
	auto tool = which(program);
	if (!tool)
		return not_installed(program);
	Command command{{*tool}, true};
	command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
	context.heading(title);
	return context.run_all({command});
}

std::string env_or(const char *name, const std::string &fallback)
{
	const char *value = std::getenv(name);
	return value && *value ? std::string(value) : fallback;
}

// TEXT in single quotes for a POSIX shell.
std::string quoted(const std::string &text)
{
	std::string out = "'";
	for (char c : text)
		out += c == '\'' ? std::string("'\\''") : std::string(1, c);
	return out + "'";
}

} // namespace

StepResult step_adless(const StepContext &context)
{
	auto adless = which("adless");
	if (!adless)
		return not_installed("adless");
	// It rewrites /etc/hosts, so it runs as root; its configuration is the
	// user's, which root's HOME would not find.
	std::string file = env_or("ADLESS_CONFIG_PATH", env_or("ADLESS_CONFIG_HOME", config_home() + "/adless") + "/config.yml");
	Command update{{*adless}, true};
	if (is_file(file))
		update.argv.insert(update.argv.end(), {"--config-file", file});
	update.argv.push_back("update");
	context.heading("Adless");
	return context.run_all({update});
}

StepResult step_antigravity_cli(const StepContext &context)
{
	return self_updating(context, "agy", "Antigravity CLI", {"update"});
}

StepResult step_auto_cpufreq(const StepContext &context)
{
	auto tool = which("auto-cpufreq");
	if (!tool)
		return not_installed("auto-cpufreq");
	std::string installed = system_path("/opt/auto-cpufreq");
	if (!is_dir(installed))
		return StepResult::skipped("auto-cpufreq was not installed by its installer (no " + installed +
			"): the system step updates it");
	context.heading("auto-cpufreq");
	return context.run_all({{{*tool, "--update"}, true}});
}

StepResult step_certbot(const StepContext &context) { return as_root(context, "certbot", "Certbot", {"renew"}); }

StepResult step_clam_av_db(const StepContext &context)
{
	return as_root(context, "freshclam", "ClamAV databases", {});
}

StepResult step_claude_code(const StepContext &context)
{
	return self_updating(context, "claude", "Claude Code", {"update"});
}

StepResult step_claude_code_plugins(const StepContext &context)
{
	auto claude = which("claude");
	if (!claude)
		return not_installed("claude");
	StepResult failed;
	auto listed = read_output(context, {*claude, "plugin", "list", "--json"}, failed);
	if (!listed)
		return failed;
	auto markets = read_output(context, {*claude, "plugin", "marketplace", "list", "--json"}, failed);
	if (!markets)
		return failed;
	static const std::regex name_pattern(R"re("name"\s*:\s*"([^"]+)")re");
	std::vector<std::string> marketplaces;
	for (std::sregex_iterator it(markets->begin(), markets->end(), name_pattern), end; it != end; ++it)
		marketplaces.push_back((*it)[1]);
	// The user's plugins from a configured marketplace (ID plugin@marketplace):
	// built-in and skills-folder ones have none, and project or managed ones
	// are not the user's to update here.
	std::vector<std::string> plugins;
	static const std::regex id_pattern(R"re("id"\s*:\s*"([^"]+)")re");
	static const std::regex scope_pattern(R"re("scope"\s*:\s*"([^"]+)")re");
	std::vector<std::smatch> ids(std::sregex_iterator(listed->begin(), listed->end(), id_pattern), std::sregex_iterator());
	for (std::size_t i = 0; i < ids.size(); ++i) {
		auto from = ids[i][0].second;
		auto to = i + 1 < ids.size() ? ids[i + 1][0].first : listed->cend();
		std::smatch scope;
		std::string id = ids[i][1];
		auto at = id.rfind('@');
		if (at == std::string::npos || !std::regex_search(from, to, scope, scope_pattern) || scope[1] != "user")
			continue;
		if (std::find(marketplaces.begin(), marketplaces.end(), id.substr(at + 1)) != marketplaces.end())
			plugins.push_back(id);
	}
	if (plugins.empty())
		return StepResult::skipped("no Claude Code plugins installed from a marketplace");
	std::vector<Part> parts = {{"marketplaces", {{{*claude, "plugin", "marketplace", "update"}}}}};
	for (const auto &plugin : plugins)
		parts.push_back({plugin, {{{*claude, "plugin", "update", plugin, "--scope", "user"}}}});
	return run_each(context, parts);
}

StepResult step_codex(const StepContext &context) { return self_updating(context, "codex", "Codex", {"update"}); }

StepResult step_crowdsec_hub(const StepContext &context)
{
	auto cscli = which("cscli");
	if (!cscli)
		return not_installed("cscli");
	context.heading("CrowdSec hub");
	return context.run_all({{{*cscli, "hub", "update"}, true}, {{*cscli, "hub", "upgrade"}, true}});
}

StepResult step_cursor_agent(const StepContext &context)
{
	auto agent = which("cursor-agent");
	if (!agent)
		return not_installed("cursor-agent");
	// Only the installer's copy: a package's is the system step's.
	std::string installed = home() + "/.local/bin/cursor-agent";
	if (*agent != installed)
		return StepResult::skipped("cursor-agent is not the one Cursor's installer puts in ~/.local/bin (" + *agent + ")");
	context.heading("Cursor Agent");
	return context.run_all({{{*agent, "update"}}});
}

StepResult step_firmware(const StepContext &context)
{
	auto fwupdmgr = which("fwupdmgr");
	if (!fwupdmgr)
		return not_installed("fwupdmgr");
	Command refresh{{*fwupdmgr, "refresh"}};
	refresh.also_ok = {2};
	Command updates{{*fwupdmgr, "get-updates"}};
	updates.also_ok = {2};
	if (config_bool(context.config, "firmware", "upgrade", false)) {
		updates.argv.back() = "update";
		if (context.yes)
			updates.argv.push_back("-y");
	}
	context.heading("Firmware");
	return context.run_all({refresh, updates});
}

StepResult step_hermes_agent(const StepContext &context)
{
	return self_updating(context, "hermes", "Hermes Agent", {"update"});
}

StepResult step_jetpack(const StepContext &context)
{
	return one_command(context, "jetpack", "jetpack", {"global", "update"});
}

StepResult step_lensfun(const StepContext &context)
{
	auto tool = which("lensfun-update-data");
	if (!tool)
		return not_installed("lensfun-update-data");
	// As root the system's database, else the user's. Its exit status 1 is
	// also an uncaught error, so only its own message makes it a note.
	std::vector<std::string> update = {*tool};
	if (config_bool(context.config, "lensfun", "use_sudo", false)) {
		// As root, the one in root_path() (#580).
		auto rooted = context.executor.as_root(update);
		if (!rooted)
			return StepResult::failed(context.executor.not_in_root_path(update.front()) + " (lensfun.use_sudo)");
		update = *rooted;
	}
	context.heading("Lensfun");
	std::string note;
	StepResult failed;
	if (!run_refusable(context, update, "No newer database was found", "Lensfun has no newer database", note, failed))
		return failed;
	StepResult result = StepResult::ok();
	result.detail = note;
	return result;
}

StepResult step_lerd(const StepContext &context) { return self_updating(context, "lerd", "Lerd", {"update"}); }

StepResult step_lucid_link(const StepContext &context) { return as_root(context, "lucid", "LucidLink", {"update"}); }

StepResult step_mandb(const StepContext &context)
{
	auto mandb = which("mandb");
	if (!mandb)
		return not_installed("mandb");
	if (!config_bool(context.config, "mandb", "enable", false))
		return StepResult::skipped("[mandb] enable is false (man-db.timer keeps it up to date)");
	return run_each(context, {{"system manuals", {{{*mandb}, true}}}, {"user manuals", {{{*mandb, "--user-db"}}}}});
}

namespace {

// What `ollama list` says when no server answers (#597).
bool no_ollama_server(const Captured &listed)
{
	return listed.exit.status == 1 && (listed.error.find("could not connect to ollama") != std::string::npos ||
		listed.output.find("could not connect to ollama") != std::string::npos);
}

// Whether OLLAMA_HOST, if set, is this machine (where a server can be
// started for it): unset or empty, localhost, or a loopback or wildcard
// address however it is written (127.0.0.0/8, ::1, 0.0.0.0, ::, and their
// IPv4-mapped forms), parsed as an address: a name such as 127.example.net
// is another machine.
bool ollama_host_is_local()
{
	const char *value = std::getenv("OLLAMA_HOST");
	if (!value || !*value)
		return true;
	std::string host = value;
	if (auto scheme = host.find("://"); scheme != std::string::npos)
		host.erase(0, scheme + 3);
	host = host.substr(0, host.find('/'));
	if (!host.empty() && host.front() == '[')
		host = host.substr(1, host.find(']') == std::string::npos ? std::string::npos : host.find(']') - 1);
	else if (host.find(':') != std::string::npos && host.find(':') == host.rfind(':'))
		host = host.substr(0, host.find(':'));
	if (host.empty() || host == "localhost")
		return true;
	in_addr v4{};
	if (inet_pton(AF_INET, host.c_str(), &v4) == 1) {
		uint32_t address = ntohl(v4.s_addr);
		return address == 0 || (address >> 24) == 127;
	}
	in6_addr v6{};
	if (inet_pton(AF_INET6, host.c_str(), &v6) == 1) {
		if (IN6_IS_ADDR_LOOPBACK(&v6) || IN6_IS_ADDR_UNSPECIFIED(&v6))
			return true;
		if (IN6_IS_ADDR_V4MAPPED(&v6)) {
			const uint8_t *bytes = v6.s6_addr;
			bool zero = bytes[12] == 0 && bytes[13] == 0 && bytes[14] == 0 && bytes[15] == 0;
			return zero || bytes[12] == 127;
		}
	}
	return false;
}

// A server started for one step, stopped when the step ends however it ends.
struct TemporaryServer {
	int pid = -1;
	TemporaryServer() = default;
	TemporaryServer(const TemporaryServer &) = delete;
	TemporaryServer &operator=(const TemporaryServer &) = delete;
	~TemporaryServer() { Executor::stop_background(pid); }
};

} // namespace

StepResult step_ollama(const StepContext &context)
{
	auto ollama = which("ollama");
	if (!ollama)
		return not_installed("ollama");
	Captured listed = context.executor.capture_apart({*ollama, "list"});
	if (listed.exit.interrupted)
		return StepResult::failed("ollama list was stopped by Ctrl-C", true);
	// No server answering (#597): a temporary one for the update, stopped
	// whatever happens next; a server already running is used and left be.
	TemporaryServer server;
	if (!listed.ok()) {
		if (!no_ollama_server(listed))
			return StepResult::failed(exited_with({*ollama, "list"}, listed));
		if (!ollama_host_is_local())
			return StepResult::skipped("the Ollama server OLLAMA_HOST names is not running");
		if (context.executor.dry())
			return StepResult::skipped("the Ollama server is not running (a real run starts one for the update)");
		auto started = context.executor.start_background({*ollama, "serve"});
		if (!started)
			return StepResult::skipped("the Ollama server is not running, and ollama serve could not be started");
		server.pid = *started;
		// Until it answers: a first start also makes its key, which can take
		// a moment; 30 seconds at most in all, each `ollama list` given only
		// what is left, so a server that accepts and never answers cannot
		// hold the step.
		const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(30);
		const char *not_answering = "the Ollama server is not running, and ollama serve did not start answering";
		for (;;) {
			auto left = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - std::chrono::steady_clock::now());
			if (left.count() <= 0)
				return StepResult::skipped(not_answering);
			listed = context.executor.capture_apart({*ollama, "list"}, {}, static_cast<int>(left.count()));
			if (listed.exit.interrupted)
				return StepResult::failed("ollama list was stopped by Ctrl-C", true);
			if (listed.ok())
				break;
			if (listed.timed_out || Executor::background_ended(server.pid))
				return StepResult::skipped(not_answering);
			usleep(250000);
		}
	}
	std::vector<Part> parts;
	std::istringstream lines(listed.output);
	std::string line;
	std::getline(lines, line); // the heading: NAME ID SIZE MODIFIED
	while (std::getline(lines, line)) {
		std::istringstream words(line);
		std::string name;
		if (words >> name)
			parts.push_back({name, {{{*ollama, "pull", name}}}});
	}
	if (parts.empty())
		return StepResult::skipped("Ollama has no models");
	return run_each(context, parts);
}

StepResult step_opencode(const StepContext &context)
{
	return self_updating(context, "opencode", "OpenCode", {"upgrade"});
}

StepResult step_pi(const StepContext &context)
{
	auto pi = which("pi");
	if (!pi)
		return not_installed("pi");
	StepResult failed;
	auto help = probe(context, {*pi, "update", "--help"}, failed);
	if (!help)
		return failed;
	if (help->find("--extensions") == std::string::npos)
		return StepResult::skipped("this pi is not the Pi coding agent (pi update --help has no --extensions)");
	Owner owner = owner_of(context, *pi);
	if (owner == Owner::Stopped)
		return ownership_stopped();
	context.heading("pi");
	// A package's Pi is the system step's; its packages are still the user's.
	return context.run_all({{{*pi, "update", owner == Owner::User ? "--all" : "--extensions"}}});
}

StepResult step_pre_commit_gc(const StepContext &context)
{
	auto pre_commit = which("pre-commit");
	if (!pre_commit)
		return not_installed("pre-commit");
	if (!context.cleanup)
		return StepResult::skipped("cleanup is off (-c, or misc.cleanup)");
	context.heading("pre-commit gc");
	return context.run_all({{{*pre_commit, "gc"}}});
}

StepResult step_protonplus(const StepContext &context)
{
	std::vector<std::string> protonplus;
	std::string title = "ProtonPlus";
	if (auto tool = which("protonplus")) {
		protonplus = {*tool};
	} else if (auto flatpak = which("flatpak")) {
		Captured info = context.executor.capture({*flatpak, "info", "com.vysp3r.ProtonPlus"});
		if (info.exit.interrupted)
			return StepResult::failed("flatpak info was stopped by Ctrl-C", true);
		if (info.ok()) {
			protonplus = {*flatpak, "run", "com.vysp3r.ProtonPlus"};
			title = "ProtonPlus (Flatpak)";
		}
	}
	if (protonplus.empty())
		return StepResult::skipped("neither protonplus nor its Flatpak (com.vysp3r.ProtonPlus) is installed");
	// A ProtonPlus from before its command line would open its window.
	std::vector<std::string> ask = protonplus;
	ask.push_back("--help");
	StepResult failed;
	auto help = probe(context, ask, failed);
	if (!help)
		return failed;
	if (help->find("update all") == std::string::npos)
		return StepResult::skipped("this ProtonPlus has no command line (--help lists no update all)");
	protonplus.insert(protonplus.end(), {"update", "all"});
	context.heading(title);
	return context.run_all({{protonplus}});
}

StepResult step_protonup(const StepContext &context)
{
	if (context.yes)
		return one_command(context, "protonup", "protonup", {"--yes"});
	return one_command(context, "protonup", "protonup", {});
}

StepResult step_remotes(const StepContext &context)
{
	auto hosts = config_strings(context.config, "misc", "remote_topgrades", {});
	if (hosts.empty())
		return StepResult::skipped("no remote hosts (misc.remote_topgrades)");
	auto ssh = which("ssh");
	if (!ssh)
		return not_installed("ssh");
	std::string program = config_string(context.config, "misc", "remote_topgrade_path", "lyona-upgrade-all");
	// A host's own remotes would run from there too, and two hosts listing
	// each other would loop: lyona-upgrade-all there leaves its remotes out.
	// Its flags (-y) are the user's, in the command line.
	std::string first = program.substr(0, program.find_first_of(" \t"));
	if (first.substr(first.rfind('/') + 1) == "lyona-upgrade-all")
		program += " --disable remotes";
	auto arguments = config_arguments(context.config, "misc", "ssh_arguments", {});
	std::optional<std::regex> limit;
	if (!context.config.remote_host_limit.empty())
		limit.emplace(context.config.remote_host_limit);
	std::vector<Part> parts;
	for (const auto &host : hosts) {
		if (limit && !std::regex_search(host, *limit))
			continue;
		// Options before the host; the rest runs in the user's login shell
		// there, so its PATH finds the program. The program is a command
		// line, as in Topgrade ("lyona-upgrade-all -y", "topgrade --yes").
		Command command{{*ssh}};
		command.argv.insert(command.argv.end(), arguments.begin(), arguments.end());
		command.argv.insert(command.argv.end(), {"-t", "--", host, "$SHELL -lc " + quoted(program)});
		parts.push_back({"Remote (" + host + ")", {command}});
	}
	if (parts.empty())
		return StepResult::skipped("no remote host matches --remote-host-limit");
	return run_each(context, parts);
}

StepResult step_restarts(const StepContext &context)
{
	// List only: a restart it chose could end the desktop session.
	return as_root(context, "needrestart", "Restarts", {"-r", "l"});
}

StepResult step_rtcl(const StepContext &context) { return one_command(context, "rupdate", "rtcl", {}); }

// The skills release the runners fetch when skills is not installed: a fixed
// one, never whatever the registry calls latest that day (#581). Raise it
// after checking the new release; [skills] version overrides it.
constexpr const char *kSkillsVersion = "1.10.1";

StepResult step_skills(const StepContext &context)
{
	const char *state = std::getenv("XDG_STATE_HOME");
	std::string lock = state && *state == '/' ? std::string(state) + "/skills/.skill-lock.json"
						    : home() + "/.agents/.skill-lock.json";
	if (!is_file(lock))
		return StepResult::skipped("no global skills (no " + lock + ")");
	std::vector<std::string> skills;
	if (auto tool = which("skills")) {
		skills = {*tool};
	} else {
		std::string manager = config_string(context.config, "skills", "package_manager", "npm");
		std::string version = config_string(context.config, "skills", "version", kSkillsVersion);
		// A release number (semver): MAJOR.MINOR.PATCH, and an optional
		// pre-release of dot-separated identifiers (1.11.0-rc.1, -rc-1),
		// none empty, a numeric one without leading zeros (-01 is not one).
		// Its syntax only: npm says whether it exists.
		static const std::regex version_pattern(
			R"re((0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*))re"
			R"re((-(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*)?)re");
		if (!std::regex_match(version, version_pattern))
			return StepResult::failed("[skills] version must be a release such as " + std::string(kSkillsVersion) +
						  ", not \"" + version + "\"");
		std::string package = "skills@" + version;
		std::vector<std::string> runner;
		if (manager == "npm")
			runner = {"npx", "--yes", package};
		else if (manager == "pnpm")
			runner = {"pnpx", package};
		else if (manager == "bun")
			runner = {"bunx", package};
		else if (manager == "yarn")
			runner = {"yarn", "dlx", package};
		else
			return StepResult::failed("[skills] package_manager must be npm, pnpm, bun or yarn, not \"" + manager + "\"");
		auto found = which(runner[0]);
		if (!found)
			return StepResult::skipped("neither skills nor " + runner[0] + " ([skills] package_manager) is installed");
		runner[0] = *found;
		skills = runner;
	}
	skills.insert(skills.end(), {"update", "-g"});
	context.heading("Skills");
	return context.run_all({{skills}});
}

} // namespace upgrade_all
