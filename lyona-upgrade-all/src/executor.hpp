// lyona-upgrade-all: running commands (#563, D-37).
//
// Clean-room (CONTRIBUTING.md, "lyona-upgrade-all: the clean-room rule"): written
// from Topgrade's published --help and --config-reference and from the tools'
// own documentation; no Topgrade source was read.
#pragma once

#include <optional>
#include <string>
#include <vector>

namespace upgrade_all {

// How commands run: wet runs them, damp prints and runs them, dry only prints.
enum class RunType { Wet, Damp, Dry };

struct Command {
	std::vector<std::string> argv;
	// Run as root: through the sudo command (nothing is added when already
	// root), with its program looked up in root_path() (#580).
	bool sudo = false;
	// A command that only reads (a check): runs in a dry run too.
	bool read_only = false;
	// Its failure does not fail the step (Arch news); Ctrl-C still does.
	bool may_fail = false;
	// Set in its environment only (CARGO_INSTALL_OPTS and the like).
	std::vector<std::pair<std::string, std::string>> env = {};
	// Exit statuses that also mean success: the tool's own "nothing to do"
	// (fwupdmgr's 2).
	std::vector<int> also_ok = {};
	// With sudo: argv[0] is a fixed system path the step names itself (the
	// Nix daemon's profile), never one found on PATH, and runs as it is.
	bool fixed_program = false;
};

// The outcome of one command.
struct Exit {
	int status = 0;          // exit status, or 128+signal
	bool interrupted = false; // ended by SIGINT (Ctrl-C)
	bool ok() const { return status == 0 && !interrupted; }
};

// What a command printed, and how it ended.
struct Captured {
	std::string output;
	std::string error; // standard error, from capture_apart only
	Exit exit;
	bool timed_out = false; // stopped at capture_apart's deadline
	bool ok() const { return exit.ok(); }
};

class Executor {
public:
	Executor(RunType run_type, std::string sudo_command, int verbosity);

	RunType run_type() const { return run_type_; }
	bool dry() const { return run_type_ == RunType::Dry; }
	// Whether run() prints "running: ..." first (damp, or -v).
	bool shows_commands() const { return run_type_ == RunType::Damp || verbose_ >= 1; }
	bool is_root() const { return root_; }

	// Runs COMMAND with the terminal as its own, and waits. With ERROR: its
	// standard error still reaches the terminal as it comes, and its last
	// part is also kept there, for a step that must tell one failure from
	// another (a registry that does not know an image, #596).
	Exit run(const Command &command, std::string *error = nullptr) const;
	// Runs COMMAND and returns its standard output (always runs: read-only).
	// WITH_STDERR: its error output too, in the same string; otherwise its
	// error output is discarded (shown with -vv). ENV: set in its environment
	// only.
	Captured capture(const std::vector<std::string> &argv, bool with_stderr = false,
		const std::vector<std::pair<std::string, std::string>> &env = {}) const;
	// The same, with standard error read apart into Captured::error, so what
	// a program says on it cannot be taken for its output. TIMEOUT_MS, when
	// not negative: a command still running then is killed (SIGKILL) and
	// reaped, and Captured::timed_out is set.
	Captured capture_apart(const std::vector<std::string> &argv,
		const std::vector<std::pair<std::string, std::string>> &env = {}, int timeout_ms = -1) const;

	// The sudo command as argv, or empty when running as root. Its program
	// is looked up in root_path() unless sudo_command gives a path.
	std::vector<std::string> sudo_prefix() const;
	// ARGV as a command line run as root: the sudo prefix, then ARGV with its
	// program looked up in root_path() by name, never on the caller's PATH
	// (#580), so nothing in a folder the user can write runs as root. Nothing
	// when it is not there, or when the sudo command's program is not.
	std::optional<std::vector<std::string>> as_root(const std::vector<std::string> &argv) const;
	// Why as_root found nothing for PROGRAM: "NAME is not in ROOT_PATH, ...",
	// naming the sudo command's program when that is the one missing.
	std::string not_in_root_path(const std::string &program) const;
	// Whether the sudo command's program can be run: given as a path, or
	// found in root_path() (#580); always when running as root.
	bool sudo_found() const;
	// Before the first step (not a dry run, not as root, and only when the
	// sudo command is sudo): notes whether sudo already has a password
	// cached (sudo -N -n -v), for forget_sudo.
	void note_sudo_state();
	// After the last step: sudo -k, unless sudo had a password cached before
	// the run (#581), so a password this run gave it, through a root step or
	// a tool that runs sudo itself (paru, yay, a custom command), is not left
	// for the next commands in this terminal. doas and others are left alone.
	// Safe to call twice; a failed sudo -k is said, and tried again by the
	// destructor.
	void forget_sudo() const;

	// Refreshes the sudo timestamp now (pre_sudo); quietly when NONINTERACTIVE.
	Exit refresh_sudo(bool noninteractive) const;
	// Starts or stops the background loop that keeps sudo's timestamp fresh.
	void start_sudo_loop(int interval_seconds);
	void stop_sudo_loop();

	// Starts ARGV in the background, in a process group of its own (a Ctrl-C
	// at the terminal does not reach it), with no terminal: its output goes to
	// /dev/null, or to this terminal with -v. A temporary server a step needs
	// (ollama serve, #597). The process id, or nothing when it could not be
	// started; never in a dry run. The step must stop it with stop_background.
	std::optional<int> start_background(const std::vector<std::string> &argv) const;
	// Whether the background process PID has ended (and reaps it if so).
	static bool background_ended(int pid);
	// Stops the background process group PID: SIGTERM, then SIGKILL after
	// GRACE_SECONDS, and waits for it.
	static void stop_background(int pid, int grace_seconds = 10);

	~Executor();

private:
	RunType run_type_;
	std::string sudo_command_;
	int verbose_;
	bool root_;
	int loop_pid_ = -1;
	// note_sudo_state's note: whether it checked, and whether sudo had a
	// password cached then.
	mutable bool sudo_noted_ = false;
	bool sudo_cached_before_ = false;
	// The sudo command's words, and whether its program is sudo itself.
	std::vector<std::string> sudo_words() const;
	bool sudo_is_sudo() const;
};

// The first NAME found on PATH, as an absolute path. Only absolute entries
// count: an empty or relative one (a leading, trailing or doubled ':', or
// "bin") would mean the folder the run started in, so it is skipped (#580).
std::optional<std::string> which(const std::string &name);
// Where commands run as root are looked up (#580): /usr/local/sbin,
// /usr/local/bin and /usr/bin, never the caller's PATH.
// LYONA_UPGRADE_ALL_TEST_ROOT_PATH replaces it in the tests, as
// LYONA_UPGRADE_ALL_TEST_ROOT does for system folders.
std::string root_path();
// NAME (or the last part of a path) found in root_path().
std::optional<std::string> which_root(const std::string &name);
// ARGV joined for display, with shell quoting where needed.
std::string display(const std::vector<std::string> &argv);
// Splits a configuration string of arguments on whitespace (no shell syntax).
std::vector<std::string> split_words(const std::string &text);

} // namespace upgrade_all
