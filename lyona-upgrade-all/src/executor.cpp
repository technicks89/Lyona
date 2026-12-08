// lyona-upgrade-all: running commands (#563, D-37).
//
// Clean-room: see executor.hpp.
#include "executor.hpp"

#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <sstream>

#include <fcntl.h>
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
	result.interrupted = interrupted_flag != 0 ||
		(WIFSIGNALED(status) && WTERMSIG(status) == SIGINT) ||
		(WIFEXITED(status) && WEXITSTATUS(status) == 128 + SIGINT);
	return result;
}

} // namespace

Executor::Executor(RunType run_type, std::string sudo_command, int verbosity)
	: run_type_(run_type), sudo_command_(std::move(sudo_command)), verbose_(verbosity), root_(geteuid() == 0)
{
}

Executor::~Executor() { stop_sudo_loop(); }

std::vector<std::string> Executor::sudo_prefix() const
{
	if (root_)
		return {};
	auto words = split_words(sudo_command_);
	if (words.empty())
		words.push_back("sudo");
	return words;
}

Exit Executor::run(const Command &command) const
{
	std::vector<std::string> argv;
	if (command.sudo)
		argv = sudo_prefix();
	argv.insert(argv.end(), command.argv.begin(), command.argv.end());
	if (argv.empty())
		return {};

	if (run_type_ == RunType::Dry && !command.read_only) {
		std::cout << "would run: " << display(argv) << '\n';
		return {};
	}
	if (run_type_ == RunType::Damp || verbose_ >= 1)
		std::cout << "running: " << display(argv) << '\n';
	std::cout.flush();

	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0) {
		std::cerr << "lyona-upgrade-all: cannot start " << argv[0] << ": " << std::strerror(errno) << '\n';
		return {127, false};
	}
	if (pid == 0)
		exec_child(argv);
	return wait_child(pid);
}

std::optional<std::string> Executor::capture(const std::vector<std::string> &argv) const
{
	if (argv.empty())
		return std::nullopt;
	if (verbose_ >= 2)
		std::cout << "reading: " << display(argv) << '\n';
	int pipe_fds[2];
	if (pipe2(pipe_fds, O_CLOEXEC) < 0)
		return std::nullopt;
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0) {
		close(pipe_fds[0]);
		close(pipe_fds[1]);
		return std::nullopt;
	}
	if (pid == 0) {
		dup2(pipe_fds[1], STDOUT_FILENO);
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
	Exit exit = wait_child(pid);
	if (!exit.ok())
		return std::nullopt;
	return output;
}

bool Executor::refresh_sudo(bool noninteractive) const
{
	if (root_)
		return true;
	auto argv = sudo_prefix();
	if (noninteractive)
		argv.push_back("-n");
	argv.push_back("-v");
	if (run_type_ == RunType::Dry) {
		std::cout << "would run: " << display(argv) << '\n';
		return true;
	}
	InterruptGuard guard;
	pid_t pid = fork();
	if (pid < 0)
		return false;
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
	return wait_child(pid).ok();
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
		// Ends with this program, however it ends.
		prctl(PR_SET_PDEATHSIG, SIGTERM);
		if (getppid() != parent)
			_exit(0);
		signal(SIGINT, SIG_IGN);
		for (;;) {
			sleep(static_cast<unsigned>(interval_seconds));
			if (!refresh_sudo(true))
				continue;
		}
	}
	loop_pid_ = pid;
}

void Executor::stop_sudo_loop()
{
	if (loop_pid_ <= 0)
		return;
	kill(loop_pid_, SIGTERM);
	int status;
	while (waitpid(loop_pid_, &status, 0) < 0 && errno == EINTR) {
	}
	loop_pid_ = -1;
}

std::optional<std::string> which(const std::string &name)
{
	auto usable = [](const std::string &path) {
		struct stat info {};
		return stat(path.c_str(), &info) == 0 && S_ISREG(info.st_mode) && access(path.c_str(), X_OK) == 0;
	};
	if (name.find('/') != std::string::npos)
		return usable(name) ? std::optional<std::string>(name) : std::nullopt;
	const char *path = std::getenv("PATH");
	std::string paths = path ? path : "/usr/local/bin:/usr/bin:/bin";
	std::stringstream stream(paths);
	std::string dir;
	while (std::getline(stream, dir, ':')) {
		if (dir.empty())
			dir = ".";
		std::string candidate = dir + "/" + name;
		if (usable(candidate))
			return candidate;
	}
	return std::nullopt;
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
