// lyona-upgrade-all: containers and VMs (#566).
//
// Sources, under the clean-room rule (CONTRIBUTING.md):
// - `topgrade --config-reference` 18.0.0: [containers] ignored_containers,
//   runtime, system_prune, use_sudo; [distrobox] use_root, containers;
//   [vagrant] directories, power_on, always_suspend (names and meanings).
//   `topgrade -n --show-skipped` 18.0.0 (black-box, with fake tools): that
//   the containers step pulls each tagged image for its own platform, that
//   toolbx runs the host's updater inside each container with `--only
//   system`, and that the vagrant step updates outdated boxes, prunes, and
//   runs the updater inside each configured project's machines.
// - Colima (github.com/abiosoft/colima, cmd/update.go, app/app.go): `colima
//   update` updates the container runtime, and refuses with "... is not
//   running" when the VM is stopped.
// - Docker CLI reference (docker/cli docs/reference/commandline): `image ls
//   --format`, `image inspect --format`, `pull --platform`, `system prune
//   --force`, and the image's Variant and RepoDigests (empty for an image
//   built locally with the classic store; the containerd image store gives
//   one a digest too, seen 2026-12-15, Docker 29). The daemon's error for an
//   image no registry has, as seen from `docker pull` and in black-box
//   Topgrade output (#596): "pull access denied for NAME, repository does
//   not exist or may require 'docker login'"; Topgrade 18.0.0 passes such
//   an image over ("Skipping unknown container") and goes on. Podman (podman-pull(1),
//   podman-system-prune(1), podman-image-inspect(1)): the same, without a
//   variant; Arch's podman-docker installs it as `docker`.
// - distrobox (docs/usage/distrobox-upgrade.md): `distrobox upgrade --all`
//   or named containers; `--root`.
// - Toolbx (containers/toolbox doc/toolbox-list.1.md, toolbox-run.1.md):
//   `toolbox list --containers`, `toolbox run --container NAME`; the host's
//   files are under /run/host in the container. Fedora's toolbox prints
//   "toolbox version ..." for --version.
// - Vagrant docs (docs/content/docs/cli/box.mdx, machine-readable.mdx;
//   templates/locales/en.yml "box_outdated"): `vagrant box outdated
//   --global`, `vagrant box update --box --provider`, `vagrant box prune`,
//   `vagrant status --machine-readable` (timestamp,target,state,ID), `up`,
//   `ssh -c`, `halt`, `suspend`; VAGRANT_CWD picks the project folder.
// - Waydroid (tools/__init__.py: "upgrade" needs root; tools/actions/
//   upgrader.py stops and restarts a running session itself).
#include "common.hpp"

#include <filesystem>
#include <fnmatch.h>
#include <iostream>
#include <set>
#include <sstream>
#include <unistd.h>

namespace fs = std::filesystem;

namespace upgrade_all {

StepResult step_colima(const StepContext &context)
{
	auto colima = which("colima");
	if (!colima)
		return not_installed("colima");
	context.heading("Colima runtime");
	std::string note;
	StepResult failed;
	if (!run_refusable(context, {*colima, "update"}, "is not running",
		    "Colima is not running, so its runtime was not updated", note, failed))
		return failed;
	StepResult result = StepResult::ok();
	result.detail = note;
	return result;
}

namespace {

bool says_any(const std::string &error, std::initializer_list<const char *> signs)
{
	for (const char *sign : signs)
		if (error.find(sign) != std::string::npos)
			return true;
	return false;
}

// The registry host an image reference names, or "" for Docker Hub (no host,
// or docker.io and its aliases): the first part before a slash is a host when
// it has a dot or a colon, or is localhost (Docker's own rule).
std::string registry_host(const std::string &image)
{
	auto slash = image.find('/');
	if (slash == std::string::npos)
		return "";
	std::string first = image.substr(0, slash);
	if (first.find_first_of(".:") == std::string::npos && first != "localhost")
		return "";
	if (first == "docker.io" || first == "index.docker.io" || first == "registry-1.docker.io")
		return "";
	return first;
}

// Whether a failed pull says the registry does not have the image (#596).
// Docker's `pull access denied ... repository does not exist or may require
// 'docker login'` and Podman's `requested access to the resource is denied`
// read the same for a missing image and a missing or lapsed login, so a
// denial counts only for a Docker Hub name, where an image built or loaded
// here is named; from a named registry (ghcr.io, ECR, a private host) it is
// more likely a login, and fails. `manifest unknown` (the tag is gone) counts
// for any registry, unless the output also says access was denied. An
// outright login error ("unauthorized", "authentication required") is never
// a missing image, on Docker Hub either.
// ERROR without IMAGE's own name, with or without its tag, so a word in the
// name (local/unauthorized) is never read as the daemon's diagnosis.
std::string without_name(std::string error, const std::string &image)
{
	std::string repository = image;
	auto colon = repository.rfind(':');
	if (colon != std::string::npos && repository.find('/', colon) == std::string::npos)
		repository.erase(colon);
	for (const std::string &name : {image, repository}) {
		if (name.empty())
			continue;
		for (auto at = error.find(name); at != std::string::npos; at = error.find(name, at))
			error.erase(at, name.size());
	}
	return error;
}

bool not_in_registry(const std::string &image, const std::string &raw_error)
{
	const std::string error = without_name(raw_error, image);
	if (says_any(error, {"unauthorized", "authentication required"}))
		return false;
	bool denied = says_any(error, {"pull access denied", "requested access to the resource is denied", "docker login"});
	if (!registry_host(image).empty())
		return !denied && says_any(error, {"manifest unknown"});
	return denied || says_any(error, {"repository does not exist", "manifest unknown"});
}

} // namespace

StepResult step_containers(const StepContext &context)
{
	std::string runtime = config_string(context.config, "containers", "runtime", "docker");
	auto tool = which(runtime);
	if (!tool)
		return not_installed(runtime);
	bool sudo = config_bool(context.config, "containers", "use_sudo", false);
	// As root, the runtime is the one in root_path() (#580), for every
	// command here, the version check too.
	if (sudo) {
		if (!context.executor.as_root({runtime}))
			return StepResult::failed(context.executor.not_in_root_path(runtime) + " (containers.use_sudo)");
		tool = which_root(runtime);
	}
	auto prefixed = [&](std::vector<std::string> argv) {
		return sudo ? *context.executor.as_root(argv) : argv;
	};
	StepResult failed;
	// Docker's inspect has a platform variant (linux/arm/v6); Podman, also
	// when it stands in as `docker` (podman-docker), documents none.
	bool variant = false;
	if (runtime == "docker") {
		auto version = probe(context, {*tool, "--version"}, failed);
		if (!version)
			return failed;
		variant = version->find("podman") == std::string::npos && version->find("Podman") == std::string::npos;
	}
	auto listed = read_output(context, prefixed({*tool, "image", "ls", "--format", "{{.Repository}}:{{.Tag}} {{.ID}}"}),
		failed);
	if (!listed)
		return failed;
	auto ignored = config_strings(context.config, "containers", "ignored_containers", {});
	std::vector<Command> commands;
	// One pull per name and platform: two local IDs can carry the same
	// repo:tag (an old one, still listed), and pulling it twice does nothing
	// more (#596).
	std::set<std::string> queued;
	std::istringstream lines(*listed);
	std::string line;
	while (std::getline(lines, line)) {
		std::istringstream words(line);
		std::string image, id;
		if (!(words >> image >> id) || image.find("<none>") != std::string::npos)
			continue;
		bool skip = false;
		for (const auto &pattern : ignored)
			skip = skip || fnmatch(pattern.c_str(), image.c_str(), 0) == 0;
		if (skip)
			continue;
		// Pull the image for the platform it was pulled for. One with no
		// registry digest was never pulled (built here), so it is left alone.
		std::string format = std::string("{{len .RepoDigests}} ") +
			(variant ? "{{.Os}}/{{.Architecture}}{{if .Variant}}/{{.Variant}}{{end}}" : "{{.Os}}/{{.Architecture}}");
		auto inspected = read_output(context, prefixed({*tool, "image", "inspect", id, "--format", format}), failed);
		if (!inspected)
			return failed;
		std::istringstream fields(first_line(*inspected));
		std::string digests, platform;
		fields >> digests >> platform;
		if (digests == "0")
			continue;
		if (!queued.insert(image + ' ' + platform).second)
			continue;
		commands.push_back({{*tool, "pull", image, "--platform", platform}, sudo});
	}
	bool prune = config_bool(context.config, "containers", "system_prune", false);
	if (commands.empty() && !prune)
		return StepResult::skipped("no tagged " + runtime + " images to update");
	context.heading("Container images (" + runtime + ")");
	// Every image is tried (#596). One no registry has (built or loaded
	// here: the containerd image store gives such an image a digest too, so
	// the digest check above cannot tell) is passed over with a note, as
	// not_in_registry tells it from a refused login; any other failure fails
	// the step, after the rest are pulled.
	std::vector<std::string> unknown, failures;
	for (const auto &pull : commands) {
		std::string error;
		Exit exit = context.executor.run(pull, &error);
		if (exit.interrupted)
			return StepResult::failed(display(pull.argv) + " was stopped by Ctrl-C", true);
		if (exit.ok())
			continue;
		const std::string &image = pull.argv[2];
		if (not_in_registry(image, error)) {
			std::cout << "No registry has " << image << " (built or loaded here?); left as it is.\n";
			unknown.push_back(image);
		} else if (std::string host = registry_host(image);
			   !host.empty() &&
			   says_any(without_name(error, image), {"denied", "unauthorized", "authentication required", "docker login"})) {
			failures.push_back(host + " refused " + image + " (log in again with: " + runtime + " login " + host +
					   ", or list it in containers.ignored_containers)");
		} else {
			failures.push_back(display(pull.argv) + " exited with " + std::to_string(exit.status));
		}
	}
	if (prune && failures.empty()) {
		StepResult pruned = context.run_all({{{*tool, "system", "prune", "--force"}, sudo}});
		if (pruned.outcome != Outcome::Ok)
			return pruned;
	}
	if (!failures.empty()) {
		std::string detail;
		for (const auto &failure : failures)
			detail += (detail.empty() ? "" : "; ") + failure;
		return StepResult::failed(detail);
	}
	StepResult result = StepResult::ok();
	if (!unknown.empty()) {
		result.detail = "left alone, no registry has them: ";
		for (size_t i = 0; i < unknown.size(); ++i)
			result.detail += (i ? ", " : "") + unknown[i];
	}
	return result;
}

StepResult step_distrobox(const StepContext &context)
{
	auto distrobox = which("distrobox");
	if (!distrobox)
		return not_installed("distrobox");
	Command upgrade{{*distrobox, "upgrade"}};
	auto names = config_strings(context.config, "distrobox", "containers", {});
	if (names.empty())
		upgrade.argv.push_back("--all");
	else
		upgrade.argv.insert(upgrade.argv.end(), names.begin(), names.end());
	if (config_bool(context.config, "distrobox", "use_root", false))
		upgrade.argv.push_back("--root");
	context.heading("distrobox containers");
	return context.run_all({upgrade});
}

namespace {

// This program's own path, as the containers see it under /run/host.
std::string self_in_host()
{
	std::error_code error;
	auto self = fs::read_symlink("/proc/self/exe", error);
	return error ? std::string() : "/run/host" + self.string();
}

} // namespace

StepResult step_toolbx(const StepContext &context)
{
	auto toolbox = which("toolbox");
	if (!toolbox)
		return not_installed("toolbox");
	StepResult failed;
	auto version = probe(context, {*toolbox, "--version"}, failed);
	if (!version)
		return failed;
	if (version->rfind("toolbox version", 0) != 0)
		return StepResult::skipped("toolbox is not Toolbx (another program of that name)");
	auto listed = read_output(context, {*toolbox, "list", "--containers"}, failed);
	if (!listed)
		return failed;
	// A header line ("CONTAINER ID  CONTAINER NAME ..."), then one line each.
	std::vector<std::string> names;
	std::istringstream lines(*listed);
	std::string line;
	bool in_table = false;
	while (std::getline(lines, line)) {
		if (line.rfind("CONTAINER ID", 0) == 0) {
			in_table = true;
			continue;
		}
		std::istringstream words(line);
		std::string id, name;
		if (in_table && (words >> id >> name))
			names.push_back(name);
	}
	if (names.empty())
		return StepResult::skipped("no Toolbx containers");
	std::string self = self_in_host();
	if (self.empty())
		return StepResult::failed("cannot find this program's own path (/proc/self/exe)");
	std::vector<Command> commands;
	for (const auto &name : names) {
		Command run{{*toolbox, "run", "--container", name, self, "--only", "system", "--no-ask-retry",
			"--notify-end", "never"}};
		if (context.yes)
			run.argv.push_back("--yes");
		commands.push_back(run);
	}
	context.heading("Toolbx containers (the system step, inside each)");
	return context.run_all(commands);
}

namespace {

struct Machine {
	std::string name;
	std::string state;
};

std::vector<Machine> vagrant_machines(const std::string &output)
{
	// timestamp,target,type,data
	std::vector<Machine> machines;
	std::istringstream lines(output);
	std::string line;
	while (std::getline(lines, line)) {
		std::vector<std::string> fields;
		std::istringstream parts(line);
		std::string field;
		while (std::getline(parts, field, ','))
			fields.push_back(field);
		if (fields.size() >= 4 && fields[2] == "state" && !fields[1].empty())
			machines.push_back({fields[1], fields[3]});
	}
	return machines;
}

// The machines of one project: the updater inside each, when it is there.
StepResult vagrant_project(const StepContext &context, const std::string &vagrant, const std::string &folder,
	std::vector<std::string> &notes)
{
	std::vector<std::pair<std::string, std::string>> env{{"VAGRANT_CWD", folder}};
	Captured status = context.executor.capture({vagrant, "status", "--machine-readable"}, false, env);
	if (status.exit.interrupted)
		return StepResult::failed("vagrant status was stopped by Ctrl-C", true);
	if (!status.ok())
		return StepResult::failed("vagrant status in " + folder + " exited with " +
			std::to_string(status.exit.status));
	bool power_on = config_bool(context.config, "vagrant", "power_on", true);
	bool suspend = config_bool(context.config, "vagrant", "always_suspend", false);
	for (const auto &machine : vagrant_machines(status.output)) {
		bool running = machine.state == "running";
		Command put_back{{vagrant, suspend || machine.state == "saved" ? "suspend" : "halt", machine.name}, false, false,
			false, env};
		// Never built: `vagrant up` would create and provision it.
		if (machine.state == "not_created") {
			notes.push_back(machine.name + " in " + folder + " is not created");
			continue;
		}
		if (!running && !power_on) {
			notes.push_back(machine.name + " in " + folder + " is " + machine.state + " (vagrant.power_on is off)");
			continue;
		}
		if (!running) {
			StepResult up = context.run_all({{{vagrant, "up", machine.name}, false, false, false, env}});
			if (up.outcome != Outcome::Ok) {
				// It may have come partly up: put it back, unless stopped by
				// Ctrl-C, and report the up failure.
				if (!up.interrupted && context.run_all({put_back}).interrupted)
					up.interrupted = true;
				return up;
			}
		}
		std::string command = "lyona-upgrade-all";
		if (context.yes)
			command += " --yes";
		Command run_inside{{vagrant, "ssh", machine.name, "-c", command}, false, false, false, env};
		StepResult inside = StepResult::ok();
		if (context.executor.dry() && !running) {
			// The dry run only printed `vagrant up`: show what would run in it.
			inside = context.run_all({run_inside});
		} else {
			// `command -v` exits 1 when it is not there; anything else that
			// is not 0 (255: ssh could not connect) is a failure.
			Captured found = context.executor.capture(
				{vagrant, "ssh", machine.name, "-c", "command -v lyona-upgrade-all"}, false, env);
			if (found.exit.interrupted)
				inside = StepResult::failed("vagrant ssh was stopped by Ctrl-C", true);
			else if (found.exit.status == 1)
				notes.push_back(machine.name + " in " + folder + " has no lyona-upgrade-all");
			else if (!found.ok())
				inside = StepResult::failed("vagrant ssh " + machine.name + " in " + folder + " exited with " +
					std::to_string(found.exit.status));
			else
				inside = context.run_all({run_inside});
		}
		// Put a machine this step started back as it was (a saved one is
		// suspended again), also after a failure; a Ctrl-C then still counts.
		if (!running) {
			StepResult down = context.run_all({put_back});
			if (down.outcome != Outcome::Ok) {
				if (inside.outcome == Outcome::Ok)
					inside = down;
				else if (down.interrupted)
					inside.interrupted = true;
			}
		}
		if (inside.outcome != Outcome::Ok)
			return inside;
	}
	return StepResult::ok();
}

} // namespace

StepResult step_vagrant(const StepContext &context)
{
	auto vagrant = which("vagrant");
	if (!vagrant)
		return not_installed("vagrant");
	context.heading("Vagrant");
	std::vector<std::string> notes;
	for (auto folder : config_strings(context.config, "vagrant", "directories", {})) {
		folder = expand_user_path(folder);
		if (!folder.empty() && folder[0] != '/' && !start_folder().empty())
			folder = start_folder() + "/" + folder;
		StepResult result = vagrant_project(context, *vagrant, folder, notes);
		if (result.outcome != Outcome::Ok)
			return result;
	}
	// Boxes: "* 'NAME' for 'PROVIDER' is outdated! ..."
	StepResult failed;
	auto outdated = read_output(context, {*vagrant, "box", "outdated", "--global"}, failed);
	if (!outdated)
		return failed;
	std::vector<Command> commands;
	std::istringstream lines(*outdated);
	std::string line;
	while (std::getline(lines, line)) {
		if (line.find("is outdated!") == std::string::npos)
			continue;
		auto quoted = [&](std::size_t from, std::size_t &end) {
			std::size_t open = line.find('\'', from);
			std::size_t close = open == std::string::npos ? open : line.find('\'', open + 1);
			end = close;
			return close == std::string::npos ? std::string() : line.substr(open + 1, close - open - 1);
		};
		std::size_t end = 0;
		std::string box = quoted(0, end);
		std::string provider = end == std::string::npos ? std::string() : quoted(end + 1, end);
		if (!box.empty() && !provider.empty())
			commands.push_back({{*vagrant, "box", "update", "--box", box, "--provider", provider}});
	}
	// prune asks before removing a version still in use; never --force, which
	// would remove it anyway.
	commands.push_back({{*vagrant, "box", "prune"}});
	StepResult result = context.run_all(commands);
	if (result.outcome == Outcome::Ok && !notes.empty()) {
		std::string detail;
		for (const auto &note : notes)
			detail += (detail.empty() ? "" : "; ") + note;
		result.detail = detail;
	}
	return result;
}

StepResult step_waydroid(const StepContext &context)
{
	auto waydroid = which("waydroid");
	if (!waydroid)
		return not_installed("waydroid");
	std::error_code error;
	if (!fs::is_directory(system_path("/var/lib/waydroid"), error))
		return StepResult::skipped("Waydroid is not set up (no /var/lib/waydroid; run sudo waydroid init)");
	context.heading("Waydroid images");
	return context.run_all({{{*waydroid, "upgrade"}, true}});
}

} // namespace upgrade_all
