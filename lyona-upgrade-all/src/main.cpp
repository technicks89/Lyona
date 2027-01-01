// lyona-upgrade-all: updates everything installed, step by step (#551, #563, D-37).
//
// SPDX-License-Identifier: MIT
//
// Clean-room (CONTRIBUTING.md, "lyona-upgrade-all: the clean-room rule"): the
// flag names and their meanings are from `topgrade --help` (18.0.0) and the
// config keys from `topgrade --config-reference`; each step names the tool
// documentation it was written from. No Topgrade source was read.
#include "catalog.hpp"
#include "completion.hpp"
#include "config.hpp"
#include "executor.hpp"
#include "steps.hpp"

#include "cli.hpp"

#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <regex>
#include <set>
#include <sstream>

#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <poll.h>
#include <termios.h>
#include <unistd.h>

#ifndef LYONA_UPGRADE_ALL_VERSION
#define LYONA_UPGRADE_ALL_VERSION "dev"
#endif

namespace fs = std::filesystem;
using namespace upgrade_all;

namespace {

enum Status { kOk = 0, kFailed = 1, kUsage = 2, kQuit = 130 };

struct Options {
	std::vector<std::string> only, disable, yes_steps, custom_commands, env;
	bool yes_given = false;
	bool dry = false;
	std::string run_type;
	bool sudoloop = false;
	int sudoloop_interval = 0;
	bool no_ask_retry = false;
	int auto_retry = -1;
	bool cleanup = false, keep = false, tmux = false, no_tmux = false;
	std::string notify_end;
	bool show_skipped = false;
	std::optional<std::string> config;
	int verbosity = 0;
	bool edit_config = false, config_reference = false, list_steps = false;
	std::string remote_host_limit;
	// #594
	bool allow_root = false, skip_predefined_git_repos = false, gen_manpage = false;
	std::string gen_completion;
	std::string log_filter;
};

// The man page, as --gen-manpage prints it (#594): the Makefile writes it
// into the build as a raw string literal (manpage.inc).
const char *const kManPage =
#include "manpage.inc"
	;

struct Ran {
	std::string title;
	StepResult result;
	bool ignored = false; // in ignore_failures
};

bool interactive() { return isatty(STDIN_FILENO) && isatty(STDOUT_FILENO); }

std::string now_text()
{
	std::time_t t = std::time(nullptr);
	std::tm local{};
	localtime_r(&t, &local);
	std::ostringstream out;
	out << std::put_time(&local, "%H:%M:%S");
	return out.str();
}

void set_title(const Config &config, const std::string &text)
{
	if (config.set_title && isatty(STDOUT_FILENO))
		std::cout << "\033]0;" << text << '\007' << std::flush;
}

// Ctrl-C at a question. Thrown rather than left to end the program there, so
// that the run ends as it does for quit: with sudo's password forgotten (#642).
struct Interrupted {};

volatile std::sig_atomic_t question_interrupted = 0;
void note_question_interrupt(int) { question_interrupted = 1; }

// Reads the line typed at a question into ANSWER; false at the end of the input,
// and from then on. Throws Interrupted for Ctrl-C, also after part of a line:
// SIGINT is let in only while this waits for input, and the read never waits, so
// no Ctrl-C is missed or ends the program itself.
bool read_answer(std::string &answer)
{
	static bool ended = false;
	static std::string typed; // what came after the line before
	answer.clear();
	if (ended || !std::cin)
		return false;

	struct sigaction action {}, old_action {};
	action.sa_handler = note_question_interrupt;
	sigemptyset(&action.sa_mask);
	sigset_t block, old_mask;
	sigemptyset(&block);
	sigaddset(&block, SIGINT);
	question_interrupted = 0;
	sigprocmask(SIG_BLOCK, &block, &old_mask);
	sigaction(SIGINT, &action, &old_action);
	// Started with Ctrl-C ignored (nohup): it stays ignored.
	if (old_action.sa_handler == SIG_IGN)
		sigaction(SIGINT, &old_action, nullptr);

	size_t end;
	while ((end = typed.find('\n')) == std::string::npos && !ended && !question_interrupted) {
		pollfd input{STDIN_FILENO, POLLIN, 0};
		if (ppoll(&input, 1, nullptr, &old_mask) < 0) {
			ended = errno != EINTR;
			continue;
		}
		char buffer[256];
		// Ctrl-C since ppoll returned has dropped the input: a read that waits
		// would hang here. Only for the read, as others share the terminal.
		int flags = fcntl(STDIN_FILENO, F_GETFL);
		if (flags >= 0)
			fcntl(STDIN_FILENO, F_SETFL, flags | O_NONBLOCK);
		ssize_t count = read(STDIN_FILENO, buffer, sizeof buffer);
		int error = errno;
		if (flags >= 0)
			fcntl(STDIN_FILENO, F_SETFL, flags);
		if (count > 0)
			typed.append(buffer, static_cast<size_t>(count));
		else
			ended = count == 0 || (error != EINTR && error != EAGAIN);
	}

	sigaction(SIGINT, &old_action, nullptr);
	sigprocmask(SIG_SETMASK, &old_mask, nullptr);
	if (question_interrupted) {
		typed.clear();
		std::cout << '\n' << std::flush;
		throw Interrupted{};
	}
	answer = typed.substr(0, end);
	typed.erase(0, end == std::string::npos ? end : end + 1);
	return end != std::string::npos || !answer.empty();
}

char ask(const std::string &question, const std::string &choices, char fallback)
{
	if (!interactive())
		return fallback;
	for (;;) {
		std::cout << question << ' ' << std::flush;
		std::string answer;
		if (!read_answer(answer) || answer.empty())
			return fallback;
		char c = static_cast<char>(std::tolower(static_cast<unsigned char>(answer[0])));
		if (choices.find(c) != std::string::npos)
			return c;
	}
}

void notify(const std::string &summary, const std::string &body)
{
	if (!which("notify-send"))
		return;
	Executor quiet(RunType::Wet, "sudo", 0);
	quiet.capture({"notify-send", "--app-name=lyona-upgrade-all", summary, body});
}

// Re-runs this program inside tmux (-t, run_in_tmux), so it survives a closed
// terminal; inside tmux already, it runs in a new window or session.
int run_in_tmux(const Config &config, int argc, char **argv)
{
	if (!which("tmux")) {
		std::cerr << "lyona-upgrade-all: tmux is not installed; running here\n";
		return -1;
	}
	std::vector<std::string> self = {fs::read_symlink("/proc/self/exe").string()};
	for (int i = 1; i < argc; ++i)
		self.push_back(argv[i]);
	self.push_back("--no-tmux");

	std::vector<std::string> tmux = {"tmux"};
	tmux.insert(tmux.end(), config.tmux_arguments.begin(), config.tmux_arguments.end());
	Executor executor(RunType::Wet, config.sudo_command, 0);

	std::string name = "lyona-upgrade-all";
	for (int n = 2; n < 100; ++n) {
		auto probe = tmux;
		probe.insert(probe.end(), {"has-session", "-t", "=" + name});
		if (!executor.capture(probe).ok())
			break;
		name = "lyona-upgrade-all-" + std::to_string(n);
	}

	bool inside = std::getenv("TMUX") != nullptr;
	std::vector<std::string> command = tmux;
	if (inside && config.tmux_session_mode == "attach_if_not_in_session") {
		command.insert(command.end(), {"new-window", "-n", "upgrade-all", "--"});
		command.insert(command.end(), self.begin(), self.end());
		return executor.run({command}).ok() ? kOk : kFailed;
	}
	if (inside) {
		command.insert(command.end(), {"new-session", "-d", "-s", name, "--"});
		command.insert(command.end(), self.begin(), self.end());
		if (!executor.run({command}).ok())
			return kFailed;
		auto attach = tmux;
		attach.insert(attach.end(), {"switch-client", "-t", "=" + name});
		return executor.run({attach}).ok() ? kOk : kFailed;
	}
	command.insert(command.end(), {"new-session", "-s", name, "--"});
	command.insert(command.end(), self.begin(), self.end());
	return executor.run({command}).ok() ? kOk : kFailed;
}

int edit_config(const std::string &path)
{
	std::error_code error;
	if (!fs::exists(path, error)) {
		if (error && error != std::errc::no_such_file_or_directory) {
			std::cerr << "lyona-upgrade-all: cannot read " << path << ": " << error.message() << '\n';
			return kFailed;
		}
		// A bare file name (--config local.toml) has no folder to create.
		if (!fs::path(path).parent_path().empty())
			fs::create_directories(fs::path(path).parent_path(), error);
		if (error) {
			std::cerr << "lyona-upgrade-all: cannot create " << fs::path(path).parent_path().string() << ": "
				  << error.message() << '\n';
			return kFailed;
		}
		std::ofstream out(path);
		out << default_config_text();
		if (!out.flush()) {
			std::cerr << "lyona-upgrade-all: cannot write " << path << '\n';
			return kFailed;
		}
	}
	const char *editor = std::getenv("VISUAL");
	if (!editor || !*editor)
		editor = std::getenv("EDITOR");
	std::vector<std::string> argv = split_words(editor && *editor ? editor : "nano");
	argv.push_back(path);
	Executor executor(RunType::Wet, "sudo", 0);
	return executor.run({argv}).ok() ? kOk : kFailed;
}

// NAME, available/planned/left-out, then what it updates (its titles: one
// name can cover several steps, as system does the system update and
// Pi-hole) or why it is left out. The phase and issue a step was written in
// stay in the catalog, for the code and tests (#582).
int list_steps()
{
	std::map<std::string, std::string> titles;
	for (const auto &step : implemented_steps()) {
		std::string &text = titles[step.name];
		text += (text.empty() ? "" : ", ") + std::string(step.title);
	}
	for (const auto &entry : catalog()) {
		const char *state = entry.coverage == Coverage::Implemented ? "available"
			: entry.coverage == Coverage::Planned                ? "planned"
									     : "left-out";
		std::string text = entry.where;
		if (entry.coverage == Coverage::Implemented) {
			auto found = titles.find(entry.name);
			// custom_commands' steps come from the configuration.
			text = found != titles.end()       ? found->second
				: entry.name == "custom_commands" ? "Your own commands ([commands])"
								  : entry.name;
		} else if (entry.coverage == Coverage::Planned) {
			text = "not written yet";
		}
		std::cout << entry.name << '\t' << state << '\t' << text << '\n';
	}
	return kOk;
}

// Checks --only/--disable/-y names: unknown is an error; planned or left out
// is said once.
bool check_names(const std::vector<std::string> &names, const char *flag)
{
	bool good = true;
	for (const auto &name : names) {
		auto entry = catalog_entry(name);
		if (!entry) {
			std::cerr << "lyona-upgrade-all: " << flag << ": no step called " << name
				  << " (lyona-upgrade-all --list-steps lists them)\n";
			good = false;
		} else if (entry->coverage == Coverage::Planned) {
			std::cerr << "lyona-upgrade-all: " << flag << ": " << name << " is not written yet (" << entry->where
				  << ")\n";
		} else if (entry->coverage == Coverage::LeftOut) {
			std::cerr << "lyona-upgrade-all: " << flag << ": " << name << " is left out: it " << entry->where << '\n';
		}
	}
	return good;
}

// PATH without its empty and relative entries (a leading, trailing or doubled
// ':', or "bin"), which would mean the working folder (#580): which() never
// searches them, and the tools the steps run do not either. With none left,
// a folder that holds nothing, since an empty PATH means the working folder.
void drop_relative_path_entries()
{
	const char *path = std::getenv("PATH");
	if (!path)
		return;
	std::string kept;
	std::istringstream entries(path);
	for (std::string entry; std::getline(entries, entry, ':');)
		if (!entry.empty() && entry.front() == '/')
			kept += (kept.empty() ? "" : ":") + entry;
	// An empty PATH (--env PATH=) is replaced too.
	if (kept.empty())
		kept = "/dev/null";
	if (kept != path)
		setenv("PATH", kept.c_str(), 1);
}

bool contains(const std::vector<std::string> &list, const std::string &name)
{
	return std::find(list.begin(), list.end(), name) != list.end();
}

// The verbosity Topgrade's tracing directives ask for (#594): misc.log_filters
// and --log-filter's comma-separated ones, each "LEVEL" or "TARGET=LEVEL".
// Only the level counts here: debug is -v, trace is -vv (`topgrade --help`:
// -v is "an alias for --log-filter debug").
int verbosity_from_filters(const std::vector<std::string> &config_filters, const std::string &flag)
{
	std::vector<std::string> directives = config_filters;
	std::istringstream flagged(flag);
	for (std::string directive; std::getline(flagged, directive, ',');)
		directives.push_back(directive);
	int verbosity = 0;
	for (auto directive : directives) {
		if (auto equals = directive.rfind('='); equals != std::string::npos)
			directive.erase(0, equals + 1);
		std::transform(directive.begin(), directive.end(), directive.begin(),
			[](unsigned char c) { return static_cast<char>(std::tolower(c)); });
		if (directive == "trace")
			verbosity = std::max(verbosity, 2);
		else if (directive == "debug")
			verbosity = std::max(verbosity, 1);
	}
	return verbosity;
}

// One key from the terminal, without Enter or echo; Ctrl-C and Ctrl-D read
// as 'q', so the terminal is always put back. A key that sends an escape
// sequence (F3 is ESC O R, an arrow ESC [ A) is read whole and comes back as
// 0, which no menu takes: its last letter must not count as R or P.
char read_key()
{
	termios old{};
	if (tcgetattr(STDIN_FILENO, &old) != 0) {
		std::string line;
		return std::getline(std::cin, line) && !line.empty() ? line[0] : 'q';
	}
	termios raw = old;
	raw.c_lflag &= ~static_cast<tcflag_t>(ICANON | ECHO | ISIG);
	raw.c_cc[VMIN] = 1;
	raw.c_cc[VTIME] = 0;
	tcsetattr(STDIN_FILENO, TCSANOW, &raw);
	char c = 0;
	ssize_t n;
	do
		n = read(STDIN_FILENO, &c, 1);
	while (n < 0 && errno == EINTR);
	if (n == 1 && c == 27) {
		// The rest of the sequence arrives with it: whatever comes within
		// 100 ms (VTIME is in tenths) of the escape belongs to it.
		raw.c_cc[VMIN] = 0;
		raw.c_cc[VTIME] = 1;
		tcsetattr(STDIN_FILENO, TCSANOW, &raw);
		char rest[32];
		while (read(STDIN_FILENO, rest, sizeof rest) > 0) {
		}
		tcsetattr(STDIN_FILENO, TCSANOW, &old);
		return 0;
	}
	tcsetattr(STDIN_FILENO, TCSANOW, &old);
	if (n != 1 || c == 3 || c == 4)
		return 'q';
	return static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
}

// -k (#594): the menu Topgrade 18.0.0 shows at the end (black box): reboot,
// power off, a shell (then the menu again) or quit; other keys are ignored.
void end_menu(const Executor &executor)
{
	for (;;) {
		std::cout << "\n(R)eboot\n(P)oweroff\n(S)hell\n(Q)uit\n" << std::flush;
		for (;;) {
			char c = read_key();
			if (c == 'q')
				return;
			if (c == 'r' || c == 'p') {
				// systemd-logind lets the session's own user do it (polkit).
				std::vector<std::string> argv = {"systemctl", c == 'r' ? "reboot" : "poweroff"};
				if (!executor.run({argv}).ok())
					std::cerr << "lyona-upgrade-all: " << display(argv) << " failed\n";
				return;
			}
			if (c == 's') {
				const char *shell = std::getenv("SHELL");
				std::cout << "Type exit to come back.\n" << std::flush;
				executor.run({{shell && *shell ? shell : "/bin/sh"}});
				break;
			}
		}
	}
}

} // namespace

int main(int argc, char **argv)
{
	Options options;
	CLI::App app{"lyona-upgrade-all: update everything installed, step by step.\n"
		     "Config: ${XDG_CONFIG_HOME:-~/.config}/lyona/upgrade-all.toml (see --config-reference)."};
	app.set_version_flag("-V,--version", std::string("lyona-upgrade-all ") + LYONA_UPGRADE_ALL_VERSION);
	app.get_formatter()->column_width(34);

	app.add_option("--only", options.only, "Run only these steps")->delimiter(',')->type_name("STEP");
	app.add_option("--disable", options.disable, "Do not run these steps")->delimiter(',')->type_name("STEP");
	auto *yes = app.add_option("-y,--yes", options.yes_steps,
		"Answer the tools' own prompts with yes (for every step, or the steps named)")
		->expected(0, CLI::detail::expected_max_vector_size)->delimiter(',')->type_name("STEP");
	app.add_flag("-n,--dry-run", options.dry, "Print what would run (as --run-type dry)");
	app.add_option("-r,--run-type", options.run_type,
		"dry: only print; wet: run (default); damp: print and run")
		->check(CLI::IsMember({"dry", "wet", "damp"}))->type_name("TYPE");
	app.add_flag("--sudoloop", options.sudoloop, "Keep sudo's timestamp fresh while running");
	app.add_option("--sudoloop-interval", options.sudoloop_interval, "Seconds between sudo refreshes (default 240)")
		->check(CLI::PositiveNumber)->type_name("SECONDS");
	app.add_flag("--no-ask-retry", options.no_ask_retry, "Do not ask what to do after a step fails");
	app.add_option("--auto-retry", options.auto_retry, "Retry a failed step up to COUNT times")
		->check(CLI::NonNegativeNumber)->type_name("COUNT");
	app.add_flag("-c,--cleanup", options.cleanup, "Remove old package files after updating");
	app.add_flag("-k,--keep", options.keep, "At the end, offer to reboot, power off, open a shell or quit");
	app.add_flag("-t,--tmux", options.tmux, "Run inside tmux");
	app.add_flag("--no-tmux", options.no_tmux, "Do not run inside tmux");
	app.add_option("--notify-end", options.notify_end, "When to notify at the end: always, never, on_failure")
		->check(CLI::IsMember({"always", "never", "on_failure"}))->type_name("WHEN");
	app.add_option("--custom-commands", options.custom_commands, "Run only these custom commands")
		->type_name("NAME");
	app.add_option("--env", options.env, "Set environment variables for every step")->type_name("NAME=VALUE");
	app.add_flag("--show-skipped", options.show_skipped, "List skipped steps and why");
	app.add_option("--remote-host-limit", options.remote_host_limit, "Run the remotes step only on hosts matching REGEX")
		->type_name("REGEX");
	app.add_option("--config", options.config, "Read this file instead of the default")->type_name("PATH");
	app.add_flag_function("-v,--verbose", [&](std::int64_t count) { options.verbosity = static_cast<int>(count); },
		"Show every command run (-vv: and every check)");
	app.add_flag("--edit-config", options.edit_config, "Open the configuration file in $VISUAL or $EDITOR");
	app.add_flag("--config-reference", options.config_reference, "Print every configuration key");
	app.add_flag("--list-steps", options.list_steps, "List every step: what it updates, or why it is left out");
	app.add_flag("--allow-root", options.allow_root, "Run as root without asking (as misc.allow_root)");
	app.add_flag("--disable-predefined-git-repos", options.skip_predefined_git_repos,
		"Do not pull the predefined git repositories (as git.pull_predefined = false)");
	app.add_option("--log-filter", options.log_filter,
		"Topgrade's tracing directives; here a debug level is -v and trace is -vv")
		->type_name("FILTER");
	app.add_option("--gen-completion", options.gen_completion, "Print the completion script for SHELL and exit")
		->check(CLI::IsMember({"bash", "zsh", "fish", "elvish", "powershell"}))->type_name("SHELL");
	app.add_flag("--gen-manpage", options.gen_manpage, "Print the man page (roff) and exit");

	try {
		app.parse(argc, argv);
	} catch (const CLI::ParseError &error) {
		return app.exit(error);
	}
	options.yes_given = yes->count() > 0;
	std::erase(options.yes_steps, std::string());

	if (options.config_reference) {
		std::cout << config_reference_text();
		return kOk;
	}
	if (options.gen_manpage) {
		std::cout << kManPage;
		return kOk;
	}
	if (!options.gen_completion.empty()) {
		std::cout << *completion_script(options.gen_completion, app);
		return kOk;
	}
	if (options.list_steps)
		return list_steps();

	for (const auto &assignment : options.env) {
		auto equals = assignment.find('=');
		if (equals == std::string::npos || equals == 0) {
			std::cerr << "lyona-upgrade-all: --env takes NAME=VALUE: " << assignment << '\n';
			return kUsage;
		}
		setenv(assignment.substr(0, equals).c_str(), assignment.substr(equals + 1).c_str(), 1);
	}
	drop_relative_path_entries();

	RunType run_type = RunType::Wet;
	if (options.dry || options.run_type == "dry")
		run_type = RunType::Dry;
	else if (options.run_type == "damp")
		run_type = RunType::Damp;

	std::string path;
	Config config;
	try {
		path = config_path(options.config);
		// Before --edit-config too, in a terminal: the file it would write
		// first would stop the import from ever being offered. Without one it
		// is not offered, nor deferred: the file it writes would stop that too.
		if (!options.config && (!options.edit_config || interactive())) {
			bool dry = run_type == RunType::Dry && !options.edit_config;
			if (auto line = offer_topgrade_import(path, interactive(), dry))
				std::cout << *line << '\n';
		}
		if (options.edit_config)
			return edit_config(path);
		config = load_config(path);
	} catch (const std::exception &error) {
		std::cerr << "lyona-upgrade-all: " << error.what() << '\n';
		return kUsage;
	}

	if (!options.remote_host_limit.empty()) {
		try {
			std::regex check(options.remote_host_limit);
		} catch (const std::regex_error &) {
			std::cerr << "lyona-upgrade-all: --remote-host-limit: not a regular expression: " << options.remote_host_limit
				  << '\n';
			return kUsage;
		}
		config.remote_host_limit = options.remote_host_limit;
	}

	// Flags win over the file. --custom-commands chooses what runs, so the
	// file's `only` does not apply to it; --only with it must include
	// custom_commands, or the two disagree.
	if (!options.custom_commands.empty()) {
		if (!options.only.empty() && !contains(options.only, "custom_commands")) {
			std::cerr << "lyona-upgrade-all: --custom-commands runs custom commands, but --only leaves out custom_commands\n";
			return kUsage;
		}
		if (options.only.empty())
			config.only.clear();
	}
	if (!options.only.empty())
		config.only = options.only;
	config.disable.insert(config.disable.end(), options.disable.begin(), options.disable.end());
	if (options.allow_root)
		config.allow_root = true;
	if (options.skip_predefined_git_repos)
		config.skip_predefined_git_repos = true;
	if (options.sudoloop)
		config.sudo_loop = true;
	if (options.sudoloop_interval > 0)
		config.sudo_loop_interval = options.sudoloop_interval;
	if (options.no_ask_retry)
		config.ask_retry = false;
	if (options.auto_retry >= 0)
		config.auto_retry = options.auto_retry;
	if (options.cleanup)
		config.cleanup = true;
	if (options.show_skipped)
		config.show_skipped = true;
	if (options.tmux)
		config.run_in_tmux = true;
	if (options.no_tmux)
		config.run_in_tmux = false;
	if (options.notify_end == "always")
		config.notify_end = NotifyEnd::Always;
	else if (options.notify_end == "never")
		config.notify_end = NotifyEnd::Never;
	else if (options.notify_end == "on_failure")
		config.notify_end = NotifyEnd::OnFailure;

	bool names_ok = check_names(config.only, "--only") && check_names(config.disable, "--disable") &&
		check_names(options.yes_steps, "--yes") && check_names(config.first, "misc.first") &&
		check_names(config.last, "misc.last");
	if (!names_ok)
		return kUsage;
	for (const auto &name : options.custom_commands) {
		bool known = std::any_of(config.commands.begin(), config.commands.end(),
			[&](const auto &entry) { return entry.first == name; });
		if (!known) {
			std::cerr << "lyona-upgrade-all: --custom-commands: no [commands] entry called " << name << '\n';
			return kUsage;
		}
	}

	if (config.run_in_tmux && run_type != RunType::Dry) {
		int status = run_in_tmux(config, argc, argv);
		if (status >= 0)
			return status;
	}

	int verbosity = std::max(options.verbosity, verbosity_from_filters(config.log_filters, options.log_filter));
	Executor executor(run_type, config.sudo_command, verbosity);
	if (executor.is_root() && !config.allow_root) {
		std::cerr << "lyona-upgrade-all: running as root. Run it as your own user: it uses "
			  << config.sudo_command << " where a step needs root.\n";
		try {
			if (ask("Run as root anyway? [y/N]", "yn", 'n') != 'y')
				return kFailed;
		} catch (const Interrupted &) {
			return kQuit;
		}
	}

	// The steps, in order: first, the default order, custom commands, last.
	std::vector<Step> steps = implemented_steps();
	for (const auto &[name, text] : config.commands) {
		if (!options.custom_commands.empty() && !contains(options.custom_commands, name))
			continue;
		Command command = shell_command(text);
		steps.push_back({"custom_commands", name, [command, title = name](const StepContext &context) {
			context.heading(title);
			return context.run_all({command});
		}});
	}
	std::stable_partition(steps.begin(), steps.end(), [&](const Step &step) { return contains(config.first, step.name); });
	std::stable_partition(steps.begin(), steps.end(), [&](const Step &step) { return !contains(config.last, step.name); });

	std::vector<Ran> ran;
	auto chosen = [&](const Step &step) {
		if (!config.only.empty() && !contains(config.only, step.name))
			return false;
		if (!options.custom_commands.empty() && config.only.empty() && step.name != "custom_commands")
			return false;
		return !contains(config.disable, step.name);
	};
	bool any = std::any_of(steps.begin(), steps.end(), chosen);
	if (!any) {
		std::cout << "Nothing to run: no written step is chosen.\n";
		return kOk;
	}

	// Whether sudo has a password cached before anything here gives it one
	// (#581): forget_sudo, after the last step, leaves such a password alone.
	executor.note_sudo_state();

	// The password up front (pre_sudo, and before the loop keeps it fresh).
	if (config.pre_sudo || config.sudo_loop) {
		Exit refreshed = executor.refresh_sudo(false);
		if (refreshed.interrupted) {
			std::cerr << "lyona-upgrade-all: stopped by Ctrl-C before the first step\n";
			return kQuit;
		}
		if (!refreshed.ok()) {
			std::cerr << "lyona-upgrade-all: " << config.sudo_command << " -v failed\n";
			return kFailed;
		}
		if (config.sudo_loop)
			executor.start_sudo_loop(config.sudo_loop_interval);
	}

	auto run_step_asking = [&](const Step &step, bool is_yes) -> Ran {
		bool shown = false;
		auto heading = [&](const std::string &part) {
			if (!shown) {
				shown = true;
				std::cout << "\n== " << step.title;
				if (config.display_time)
					std::cout << " (" << now_text() << ')';
				std::cout << " ==\n";
				set_title(config, "lyona-upgrade-all: " + step.title);
			}
			if (part != step.title)
				std::cout << "-> " << part << '\n';
			std::cout.flush();
		};
		StepContext context{config, executor, is_yes, config.cleanup, heading, interactive(), ask};
		int retries = config.auto_retry;
		for (;;) {
			StepResult result = step.run(context);
			if (result.outcome != Outcome::Failed)
				return {step.title, result};
			// Under the step's own heading, also when it failed before
			// printing one (a check), not the previous step's (#582).
			heading(step.title);
			std::cout.flush();
			std::cerr << "lyona-upgrade-all: " << step.title
				  << (run_type == RunType::Dry ? " check failed: " : " failed: ") << result.detail << '\n';
			if (result.interrupted) {
				char c = ask("Stopped by Ctrl-C. [r]etry, [c]ontinue with the next step, or [q]uit? [q]", "rcq", 'q');
				if (c == 'r')
					continue;
				if (c == 'q') {
					result.detail = "stopped by Ctrl-C";
					Ran quit{step.title, result};
					quit.ignored = false;
					throw quit;
				}
				return {step.title, result};
			}
			if (retries > 0) {
				--retries;
				std::cout << "Retrying " << step.title << " (" << retries << " automatic retries left)\n";
				continue;
			}
			if (!config.ask_retry || run_type == RunType::Dry)
				return {step.title, result};
			char c = ask("[r]etry, open a [s]hell, [c]ontinue, or [q]uit? [c]", "rscq", 'c');
			if (c == 'r')
				continue;
			if (c == 's') {
				const char *shell = std::getenv("SHELL");
				std::cout << "Type exit to come back.\n";
				executor.run({{shell && *shell ? shell : "/bin/sh"}});
				if (ask("Retry " + step.title + "? [Y/n]", "yn", 'y') == 'y')
					continue;
				return {step.title, result};
			}
			if (c == 'q')
				throw Ran{step.title, result};
			return {step.title, result};
		}
	};

	// Ctrl-C at any of a step's questions quits, as at the question Ctrl-C in
	// its command leads to.
	auto run_step = [&](const Step &step, bool is_yes) -> Ran {
		try {
			return run_step_asking(step, is_yes);
		} catch (const Interrupted &) {
			throw Ran{step.title, StepResult::failed("stopped by Ctrl-C", true)};
		}
	};

	bool quit = false;
	auto run_commands = [&](const std::vector<std::pair<std::string, std::string>> &commands) {
		for (const auto &[name, text] : commands) {
			if (quit)
				return;
			Step step{"commands", name, [command = shell_command(text), title = name](const StepContext &context) {
				context.heading(title);
				return context.run_all({command});
			}};
			try {
				ran.push_back(run_step(step, false));
			} catch (const Ran &stopped) {
				ran.push_back(stopped);
				quit = true;
			}
		}
	};

	run_commands(config.pre_commands);
	for (const auto &step : steps) {
		if (quit)
			break;
		if (!chosen(step))
			continue;
		bool is_yes = config.assume_yes.value_or(false);
		if (options.yes_given)
			is_yes = options.yes_steps.empty() || contains(options.yes_steps, step.name);
		try {
			Ran result = run_step(step, is_yes);
			result.ignored = contains(config.ignore_failures, step.name);
			ran.push_back(result);
			if (config.notify_each_step && result.result.outcome != Outcome::Skipped && run_type != RunType::Dry)
				notify(step.title, result.result.outcome == Outcome::Ok ? "Done" : "Failed");
		} catch (const Ran &stopped) {
			ran.push_back(stopped);
			quit = true;
		}
	}
	run_commands(config.post_commands);
	executor.stop_sudo_loop();
	executor.forget_sudo();
	set_title(config, "lyona-upgrade-all");

	// The summary.
	int failures = 0;
	std::cout << "\n== Summary ==\n";
	for (const auto &entry : ran) {
		const StepResult &result = entry.result;
		if (result.outcome == Outcome::Skipped) {
			if (config.show_skipped || result.told)
				std::cout << entry.title << ": skipped: " << result.detail << '\n';
			continue;
		}
		if (result.outcome == Outcome::Ok) {
			std::cout << entry.title << ": OK";
			if (!result.detail.empty())
				std::cout << " (" << result.detail << ')';
			std::cout << '\n';
			continue;
		}
		// A dry run runs only checks: a failure there is a check's (#582).
		std::cout << entry.title << (run_type == RunType::Dry ? ": CHECK FAILED (" : ": FAILED (") << result.detail << ')';
		if (entry.ignored)
			std::cout << ", ignored (misc.ignore_failures)";
		else
			++failures;
		std::cout << '\n';
	}
	if (quit)
		std::cout << "Stopped before the remaining steps.\n";

	if (run_type != RunType::Dry && (config.notify_end == NotifyEnd::Always ||
		    (config.notify_end == NotifyEnd::OnFailure && failures > 0))) {
		notify("lyona-upgrade-all", failures == 0 ? "Everything is up to date."
							  : std::to_string(failures) + " step(s) failed.");
	}
	// What is picked there runs, also after a dry run: it was asked for.
	if (options.keep && interactive())
		end_menu(Executor(RunType::Wet, config.sudo_command, verbosity));
	if (quit)
		return kQuit;
	return failures == 0 ? kOk : kFailed;
}
