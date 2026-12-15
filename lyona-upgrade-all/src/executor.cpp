// lyona-upgrade-all: running commands (#563, D-37).
//
// Clean-room: see executor.hpp.
#include "executor.hpp"

#include <cerrno>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <sstream>

#include <fcntl.h>
#include <poll.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

namespace upgrade_all {

namespace {

volatile std::sig_atomic_t interrupted_flag = 0;

void note_interrupt(int) { interrupted_flag = 1; }

// While a child runs, Ctrl-C belongs to it: the terminal sends it SIGINT, and
// this process only notes that it came, so the runner can ask what to do.
class InterruptGuard {
public:
	InterruptGuard()
	{
		interrupted_flag = 0;
		struct sigaction action {};
		action.sa_handler = note_interrupt;
		sigemptyset(&action.sa_mask);
		sigaction(SIGINT, &action, &old_int_);
		struct sigaction ignore {};
		ignore.sa_handler = SIG_IGN;
		sigemptyset(&ignore.sa_mask);
		sigaction(SIGQUIT, &ignore, &old_quit_);
	}
	~InterruptGuard()
	{
		sigaction(SIGINT, &old_int_, nullptr);
		sigaction(SIGQUIT, &old_quit_, nullptr);
	}
	InterruptGuard(const InterruptGuard &) = delete;
	InterruptGuard &operator=(const InterruptGuard &) = delete;

private:
	struct sigaction old_int_ {};
	struct sigaction old_quit_ {};
};

std::vector<char *> c_argv(const std::vector<std::string> &argv)
{
	std::vector<char *> result;
	result.reserve(argv.size() + 1);
	for (const auto &word : argv)
		result.push_back(const_cast<char *>(word.c_str()));
	result.push_back(nullptr);
	return result;
}

// In the child: default signal handling back, then exec.
[[noreturn]] void exec_child(const std::vector<std::string> &argv)
{
	signal(SIGINT, SIG_DFL);
	signal(SIGQUIT, SIG_DFL);
	auto args = c_argv(argv);
	execvp(args[0], args.data());
	std::fprintf(stderr, "lyona-upgrade-all: cannot run %s: %s\n", argv[0].c_str(), std::strerror(errno));
	_exit(127);
}

Exit wait_child(pid_t pid)
{
	int status = 0;
	while (waitpid(pid, &status, 0) < 0) {
		if (errno != EINTR)
			return {127, false};
	}
	Exit result;
	if (WIFEXITED(status))
		result.status = WEXITSTATUS(status);
	else if (WIFSIGNALED(status))
		result.status = 128 + WTERMSIG(status);
	// Ctrl-C reaches this process too (the terminal signals the whole
	// foreground group), so the flag says it came; a child that ended by
	// SIGINT is the other sign. An exit status of 130 alone is not.
	result.interrupted = interrupted_flag != 0 || (WIFSIGNALED(status) && WTERMSIG(status) == SIGINT);
	return result;
}

// Runs ARGV with no terminal (/dev/null in and out) and waits: for sudo's
// own checks, which must never prompt or print. In a process group of its
// own, so a Ctrl-C at the terminal cannot stop it; this process only notes
// one meanwhile, and so lives to finish what it started (sudo -k).
Exit run_quietly(const std::vector<std::string> &argv)
{
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0)
		return {1, false};
	if (pid == 0) {
		setpgid(0, 0);
		int null_fd = open("/dev/null", O_RDWR);
		if (null_fd >= 0) {
			dup2(null_fd, STDIN_FILENO);
			dup2(null_fd, STDOUT_FILENO);
			dup2(null_fd, STDERR_FILENO);
		}
		exec_child(argv);
	}
	return wait_child(pid);
}

} // namespace

Executor::Executor(RunType run_type, std::string sudo_command, int verbosity)
	: run_type_(run_type), sudo_command_(std::move(sudo_command)), verbose_(verbosity), root_(geteuid() == 0)
{
}

Executor::~Executor()
{
	stop_sudo_loop();
	forget_sudo();
}

std::vector<std::string> Executor::sudo_words() const
{
	auto words = split_words(sudo_command_);
	if (words.empty())
		words.push_back("sudo");
	// The program that runs everything as root, never one from the
	// caller's PATH (#580). One not in root_path() is left as named, and
	// nothing runs it (sudo_found).
	if (words.front().find('/') == std::string::npos)
		if (auto found = which_root(words.front()))
			words.front() = *found;
	return words;
}

bool Executor::sudo_is_sudo() const
{
	const std::string program = sudo_words().front();
	return program.substr(program.find_last_of('/') + 1) == "sudo";
}

bool Executor::sudo_found() const
{
	return root_ || sudo_words().front().find('/') != std::string::npos;
}

std::string Executor::not_in_root_path(const std::string &program) const
{
	std::string name = sudo_found() ? program : sudo_words().front();
	name = name.substr(name.rfind('/') + 1);
	return name + " is not in " + root_path() + ", where commands run as root are looked up";
}

std::vector<std::string> Executor::sudo_prefix() const
{
	if (root_)
		return {};
	return sudo_words();
}

std::optional<std::vector<std::string>> Executor::as_root(const std::vector<std::string> &argv) const
{
	if (argv.empty() || !sudo_found())
		return std::nullopt;
	auto program = which_root(argv.front());
	if (!program)
		return std::nullopt;
	std::vector<std::string> result = sudo_prefix();
	result.push_back(*program);
	result.insert(result.end(), argv.begin() + 1, argv.end());
	return result;
}

void Executor::note_sudo_state()
{
	if (root_ || run_type_ == RunType::Dry || !sudo_is_sudo())
		return;
	// sudo -N -n -v checks the cached password itself (a rule letting one
	// command run without a password would pass sudo -n true), without
	// renewing it (-N, sudo 1.9.15 and later). The program alone: sudo
	// refuses command options such as -E with -v. Its exit status alone: the
	// interrupt flag says nothing about this check.
	if (!sudo_found())
		return;
	sudo_noted_ = true;
	sudo_cached_before_ = run_quietly({sudo_words().front(), "-N", "-n", "-v"}).status == 0;
}

void Executor::forget_sudo() const
{
	if (!sudo_noted_ || sudo_cached_before_)
		return;
	if (run_quietly({sudo_words().front(), "-k"}).status != 0) {
		// Kept noted, so the destructor tries once more.
		std::cerr << "lyona-upgrade-all: sudo -k failed; run it yourself so sudo forgets the password\n";
		return;
	}
	sudo_noted_ = false;
}

Exit Executor::run(const Command &command, std::string *error) const
{
	std::vector<std::string> argv;
	if (command.sudo && !sudo_found()) {
		std::cerr << "lyona-upgrade-all: " << not_in_root_path("") << "; not run\n";
		return {127, false};
	} else if (command.sudo && command.fixed_program) {
		argv = sudo_prefix();
		argv.insert(argv.end(), command.argv.begin(), command.argv.end());
	} else if (command.sudo && !command.argv.empty()) {
		auto rooted = as_root(command.argv);
		if (!rooted) {
			std::cerr << "lyona-upgrade-all: " << not_in_root_path(command.argv.front()) << "; not run\n";
			return {127, false};
		}
		argv = std::move(*rooted);
	} else {
		argv = command.argv;
	}
	if (argv.empty())
		return {};

	std::string env_text;
	for (const auto &[name, value] : command.env)
		env_text += name + "=" + display({value}) + " ";
	if (run_type_ == RunType::Dry && !command.read_only) {
		std::cout << "would run: " << env_text << display(argv) << '\n';
		return {};
	}
	if (shows_commands())
		std::cout << "running: " << env_text << display(argv) << '\n';
	std::cout.flush();

	InterruptGuard guard;
	// ERROR: standard error through a pipe, copied to this one as it comes,
	// its end kept for the step (#596).
	int error_fds[2] = {-1, -1};
	if (error && pipe2(error_fds, O_CLOEXEC) != 0) {
		error_fds[0] = error_fds[1] = -1;
	}
	pid_t pid = fork();
	if (pid < 0) {
		std::cerr << "lyona-upgrade-all: cannot start " << argv[0] << ": " << std::strerror(errno) << '\n';
		for (int fd : error_fds)
			if (fd >= 0)
				close(fd);
		return {127, false};
	}
	if (pid == 0) {
		if (error_fds[1] >= 0)
			dup2(error_fds[1], STDERR_FILENO);
		for (const auto &[name, value] : command.env)
			setenv(name.c_str(), value.c_str(), 1);
		exec_child(argv);
	}
	std::string kept;
	if (error_fds[0] >= 0) {
		close(error_fds[1]);
		constexpr size_t kKeep = 8192;
		char buffer[4096];
		for (;;) {
			ssize_t n = read(error_fds[0], buffer, sizeof buffer);
			if (n < 0 && errno == EINTR)
				continue;
			if (n <= 0)
				break;
			std::cerr.write(buffer, n);
			std::cerr.flush();
			kept.append(buffer, static_cast<size_t>(n));
			if (kept.size() > kKeep)
				kept.erase(0, kept.size() - kKeep);
		}
		close(error_fds[0]);
	}
	if (error)
		*error = std::move(kept);
	return wait_child(pid);
}

std::optional<int> Executor::start_background(const std::vector<std::string> &argv) const
{
	if (argv.empty() || run_type_ == RunType::Dry)
		return std::nullopt;
	if (shows_commands())
		std::cout << "starting: " << display(argv) << '\n' << std::flush;
	pid_t parent = getpid();
	pid_t pid = fork();
	if (pid < 0)
		return std::nullopt;
	if (pid == 0) {
		setpgid(0, 0);
		// Ends with this program, however that ends; also when it ended
		// before the signal was set up.
		prctl(PR_SET_PDEATHSIG, SIGTERM);
		if (getppid() != parent)
			_exit(0);
		int null_fd = open("/dev/null", O_RDWR);
		if (null_fd >= 0) {
			dup2(null_fd, STDIN_FILENO);
			if (verbose_ < 1) {
				dup2(null_fd, STDOUT_FILENO);
				dup2(null_fd, STDERR_FILENO);
			}
		}
		exec_child(argv);
	}
	setpgid(pid, pid);
	return static_cast<int>(pid);
}

bool Executor::background_ended(int pid)
{
	int status = 0;
	pid_t done = waitpid(pid, &status, WNOHANG);
	return done == pid || (done < 0 && errno == ECHILD);
}

void Executor::stop_background(int pid, int grace_seconds)
{
	if (pid <= 0)
		return;
	if (background_ended(pid)) {
		// The leader is gone; anything it left in its group goes too.
		kill(-pid, SIGTERM);
		return;
	}
	kill(-pid, SIGTERM);
	for (int waited = 0; waited < grace_seconds * 10; ++waited) {
		if (background_ended(pid)) {
			kill(-pid, SIGKILL);
			return;
		}
		usleep(100000);
	}
	kill(-pid, SIGKILL);
	int status = 0;
	while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
	}
}

Captured Executor::capture(const std::vector<std::string> &argv, bool with_stderr,
	const std::vector<std::pair<std::string, std::string>> &env) const
{
	Captured result;
	result.exit.status = 127;
	if (argv.empty())
		return result;
	if (verbose_ >= 2)
		std::cout << "reading: " << display(argv) << '\n';
	int pipe_fds[2];
	if (pipe2(pipe_fds, O_CLOEXEC) < 0)
		return result;
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0) {
		close(pipe_fds[0]);
		close(pipe_fds[1]);
		return result;
	}
	if (pid == 0) {
		dup2(pipe_fds[1], STDOUT_FILENO);
		if (with_stderr) {
			dup2(pipe_fds[1], STDERR_FILENO);
		} else if (verbose_ < 2) {
			// A read that fails says so in its exit status: what it prints
			// about it (flatpak info's "not installed", python -m pip's "No
			// module named pip") is not for the terminal. -vv shows it.
			int null_fd = open("/dev/null", O_WRONLY);
			if (null_fd >= 0) {
				dup2(null_fd, STDERR_FILENO);
				close(null_fd);
			}
		}
		for (const auto &[name, value] : env)
			setenv(name.c_str(), value.c_str(), 1);
		int null_fd = open("/dev/null", O_RDONLY);
		if (null_fd >= 0)
			dup2(null_fd, STDIN_FILENO);
		exec_child(argv);
	}
	close(pipe_fds[1]);
	std::string output;
	char buffer[4096];
	for (;;) {
		ssize_t n = read(pipe_fds[0], buffer, sizeof buffer);
		if (n > 0)
			output.append(buffer, static_cast<size_t>(n));
		else if (n == 0 || errno != EINTR)
			break;
	}
	close(pipe_fds[0]);
	result.exit = wait_child(pid);
	result.output = std::move(output);
	return result;
}

Captured Executor::capture_apart(const std::vector<std::string> &argv,
	const std::vector<std::pair<std::string, std::string>> &env, int timeout_ms) const
{
	auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(timeout_ms);
	Captured result;
	result.exit.status = 127;
	if (argv.empty())
		return result;
	if (verbose_ >= 2)
		std::cout << "reading: " << display(argv) << '\n';
	int out_fds[2], err_fds[2];
	if (pipe2(out_fds, O_CLOEXEC) < 0)
		return result;
	if (pipe2(err_fds, O_CLOEXEC) < 0) {
		close(out_fds[0]);
		close(out_fds[1]);
		return result;
	}
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0) {
		for (int fd : {out_fds[0], out_fds[1], err_fds[0], err_fds[1]})
			close(fd);
		return result;
	}
	if (pid == 0) {
		dup2(out_fds[1], STDOUT_FILENO);
		dup2(err_fds[1], STDERR_FILENO);
		for (const auto &[name, value] : env)
			setenv(name.c_str(), value.c_str(), 1);
		int null_fd = open("/dev/null", O_RDONLY);
		if (null_fd >= 0)
			dup2(null_fd, STDIN_FILENO);
		exec_child(argv);
	}
	close(out_fds[1]);
	close(err_fds[1]);
	// Both at once, so neither pipe fills while the other is read.
	struct pollfd fds[2] = {{out_fds[0], POLLIN, 0}, {err_fds[0], POLLIN, 0}};
	std::string *into[2] = {&result.output, &result.error};
	int open_fds = 2;
	char buffer[4096];
	while (open_fds > 0) {
		int wait_ms = -1;
		if (timeout_ms >= 0) {
			auto left = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - std::chrono::steady_clock::now());
			if (left.count() <= 0) {
				// Past the deadline: stopped, then reaped below.
				kill(pid, SIGKILL);
				result.timed_out = true;
				break;
			}
			wait_ms = static_cast<int>(left.count());
		}
		int ready = poll(fds, 2, wait_ms);
		if (ready < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (ready == 0)
			continue;
		for (int k = 0; k < 2; ++k) {
			if (fds[k].fd < 0 || !(fds[k].revents & (POLLIN | POLLHUP | POLLERR)))
				continue;
			ssize_t n = read(fds[k].fd, buffer, sizeof buffer);
			if (n > 0)
				into[k]->append(buffer, static_cast<size_t>(n));
			else if (n == 0 || errno != EINTR) {
				close(fds[k].fd);
				fds[k].fd = -1;
				--open_fds;
			}
		}
	}
	for (const auto &fd : fds)
		if (fd.fd >= 0)
			close(fd.fd);
	result.exit = wait_child(pid);
	// -vv shows what every check said on standard error, as capture() does;
	// a failure's summary is the step's to give.
	if (verbose_ >= 2 && !result.error.empty())
		std::cerr << result.error << std::flush;
	return result;
}

Exit Executor::refresh_sudo(bool noninteractive) const
{
	if (root_)
		return {};
	if (!sudo_found()) {
		std::cerr << "lyona-upgrade-all: " << not_in_root_path("") << '\n';
		return {127, false};
	}
	auto argv = sudo_prefix();
	if (noninteractive)
		argv.push_back("-n");
	argv.push_back("-v");
	if (run_type_ == RunType::Dry) {
		std::cout << "would run: " << display(argv) << '\n';
		return {};
	}
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0)
		return {1, false};
	if (pid == 0) {
		if (noninteractive) {
			int null_fd = open("/dev/null", O_RDWR);
			if (null_fd >= 0) {
				dup2(null_fd, STDIN_FILENO);
				dup2(null_fd, STDOUT_FILENO);
				dup2(null_fd, STDERR_FILENO);
			}
		}
		exec_child(argv);
	}
	return wait_child(pid);
}

void Executor::start_sudo_loop(int interval_seconds)
{
	if (root_ || loop_pid_ > 0 || run_type_ == RunType::Dry)
		return;
	if (interval_seconds < 1)
		interval_seconds = 240;
	pid_t parent = getpid();
	pid_t pid = fork();
	if (pid < 0)
		return;
	if (pid == 0) {
		// Its own process group, so stopping it stops a refresh it is waiting
		// on too, and never a foreground command; and it ends with this
		// program, however that ends.
		setpgid(0, 0);
		prctl(PR_SET_PDEATHSIG, SIGTERM);
		if (getppid() != parent)
			_exit(0);
		signal(SIGINT, SIG_IGN);
		for (;;) {
			sleep(static_cast<unsigned>(interval_seconds));
			refresh_sudo(true);
		}
	}
	setpgid(pid, pid);
	loop_pid_ = pid;
}

void Executor::stop_sudo_loop()
{
	if (loop_pid_ <= 0)
		return;
	kill(-loop_pid_, SIGTERM);
	int status;
	while (waitpid(loop_pid_, &status, 0) < 0 && errno == EINTR) {
	}
	loop_pid_ = -1;
}

namespace {

// NAME in the absolute entries of PATHS (#580: an empty or relative entry
// would be the folder the run started in).
std::optional<std::string> which_in(const std::string &name, const std::string &paths)
{
	auto usable = [](const std::string &path) {
		struct stat info {};
		return stat(path.c_str(), &info) == 0 && S_ISREG(info.st_mode) && access(path.c_str(), X_OK) == 0;
	};
	size_t start = 0;
	for (;;) {
		size_t end = paths.find(':', start);
		std::string dir = paths.substr(start, end == std::string::npos ? std::string::npos : end - start);
		if (!dir.empty() && dir.front() == '/') {
			std::string candidate = dir + "/" + name;
			if (usable(candidate))
				return candidate;
		}
		if (end == std::string::npos)
			break;
		start = end + 1;
	}
	return std::nullopt;
}

} // namespace

std::optional<std::string> which(const std::string &name)
{
	auto usable = [](const std::string &path) {
		struct stat info {};
		return stat(path.c_str(), &info) == 0 && S_ISREG(info.st_mode) && access(path.c_str(), X_OK) == 0;
	};
	if (name.find('/') != std::string::npos)
		return usable(name) ? std::optional<std::string>(name) : std::nullopt;
	const char *path = std::getenv("PATH");
	return which_in(name, path ? path : "/usr/local/bin:/usr/bin:/bin");
}

std::string root_path()
{
	const char *test = std::getenv("LYONA_UPGRADE_ALL_TEST_ROOT_PATH");
	return test && *test ? test : "/usr/local/sbin:/usr/local/bin:/usr/bin";
}

std::optional<std::string> which_root(const std::string &name)
{
	std::string base = name.substr(name.rfind('/') + 1);
	if (base.empty())
		return std::nullopt;
	return which_in(base, root_path());
}

std::string display(const std::vector<std::string> &argv)
{
	std::string out;
	for (const auto &word : argv) {
		if (!out.empty())
			out += ' ';
		bool plain = !word.empty() && word.find_first_not_of(
			"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789@%_+=:,./-") == std::string::npos;
		if (plain) {
			out += word;
			continue;
		}
		out += '\'';
		for (char c : word) {
			if (c == '\'')
				out += "'\\''";
			else
				out += c;
		}
		out += '\'';
	}
	return out;
}

std::vector<std::string> split_words(const std::string &text)
{
	std::vector<std::string> words;
	std::istringstream stream(text);
	std::string word;
	while (stream >> word)
		words.push_back(word);
	return words;
}

} // namespace upgrade_all
