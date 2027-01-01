# Contributing

Thanks for helping improve lyona. Changes should preserve the small X11
window-manager core, existing user workflows, and the Arch Linux-only desktop
target. Arch Linux is the sole supported distribution.

## Before You Start

- Read `.github/AGENTS.md` for repository conventions, `SPEC.md` for product scope,
  `docs/roadmap/ROADMAP.md` for phase outcomes, and `docs/roadmap/TASKS.md`
  for active work.
- Search existing issues and pull requests before starting overlapping work.
- Keep durable requirements in `SPEC.md`; do not copy future roadmap phases
  into `docs/roadmap/TASKS.md` before they become active.
- Do not commit `config.h`, build products, release artifacts, ISO images, or
  the documentation site's packages and build (`docs/node_modules`, `docs/dist`).

## Development Setup

On the supported Arch release, install the repository's Arch build
dependencies, then run:

```sh
make clean
make
scripts/run-tests
```

The tests are safe to run inside your lyona session: `make check-...`,
`scripts/run-tests` and a shell test run on its own (one that sources
`tests/lib.sh`) all drop the session's display and D-Bus, keep GSettings in
memory, use private runtime, configuration, data, state and cache directories
and never reach the installed root helpers, so a run does not change your
theme, reload your compositor, ask for a password or touch your kept display
layout and Picom log. They also drop every `DWM_*` and `LYONA_*` variable your
shell exported, `LYONA_DEV_SCRIPTS` included, so a test runs the helpers it
chose and not your checkout's. A few test knobs are kept:
`DWM_TEST_TMP_ROOT`, `DWM_SECURITY_CONTAINER`, `DWM_IDLE_WATCHERS_SECONDS`,
`DWM_TEST_MONITORS` and `DWM_TEST_PICOM_CAPTURE`. Any other value reaches a
test when you give it on make's command line, such as
`make check-foo DWM_FOO=1`. A Python test run on its own gets all of this only
under `make` or `scripts/run-tests`. Tests that need X start their own Xvfb.

Use `./install.sh --dry-run --non-interactive --profile core` to inspect the
dependency plan without changing the system.

After installing lyona from your checkout, keep the install at the checkout's
revision with:

```sh
./scripts/dev-sync-install.sh
```

It rebuilds dwm and installs the binary, the helpers, the shipped defaults and
the managed Quickshell configuration, so they all match. After a session
restart, `./scripts/dev-sync-install.sh --check` checks the installed files, and
also the running dwm and Quickshell when it can: it skips that part with
`DWM_DEV_SYNC_SKIP_RUNTIME=1`, and defers it when `DISPLAY` is unset.

### Running a session from the checkout

An installed session runs one copy of everything (`PREFIX` is `/usr/local` by
default, `config.mk`):
- the commands in `/usr/local/bin`;
- the session scripts (`autostart.sh`, `autostop.sh`) and shared shell code in
  `/usr/local/lib/lyona`;
- the shipped default config in `/usr/local/share/lyona/config`.

To try script changes without reinstalling, point the session at your checkout
before dwm starts, in `~/.xinitrc` or your display manager's session
environment:

```sh
export LYONA_DEV_SCRIPTS="$HOME/Repos/Lyona/scripts"
```

- **What it covers:** dwm then runs `autostart.sh`, `autostop.sh` and
  `theme-apply.sh` from that directory, and the shell runs its helpers from it.
  Anything the directory lacks comes from the install, and dwm logs a line saying
  so.
- **Root:** dwm ignores the override when it runs as root.
- **Seeing it:** while it is set, Settings -> System shows a "Development
  checkout" card, `dwm-diagnostics` names it, and `lyona-update check` reports it,
  so a forgotten override is noticed.
- **Undoing it:** no install sets it. Remove the line to go back to the installed
  copy.

## Validation

Run the smallest relevant checks while developing and the aggregate gate before
submitting a pull request.

| Change | Required validation |
| --- | --- |
| C or build configuration | `scripts/run-tests make clean all`, then `scripts/run-tests` |
| Shell or installer | `scripts/run-tests make check-shell check-format` and focused tests |
| X11 behavior | `scripts/run-tests make check-xvfb-runtime check-monitor-tags` |
| Quickshell QML | `scripts/run-tests make check-quickshell-qml` plus real or nested X11 runtime validation |
| Documentation | `make check-docs`, then `npm --prefix docs ci && npm --prefix docs run build` |
| Installer or package mapping | `scripts/run-tests make check-arch-packages` on Arch |
| Arch archiso | `scripts/run-tests make check-archiso` plus all evidence required by [SPEC.md Section 9.4](SPEC.md#94-arch-image-validation) |
| Raspberry Pi image | `scripts/run-tests make check-rpi-image`, a build on an aarch64 Arch Linux ARM host, and its evidence |
| Release automation | `scripts/run-tests make release-check` and a dry run of the release helper |

Arch package, VM, and X11 checks require their documented host tools. If a
required environment is unavailable, state exactly what was not tested in the
pull request instead of claiming universal validation.

### Manual full-suite run

Hosted CI runs only the desktop smoke job on every push. To run the whole
suite on a clean Arch container, open **Actions → Full suite (manual) → Run
workflow**. Leave `target` as `check` for everything, or name one `make`
target (for example `check-system-management`) to rerun a single gate. The
suite runs on Xorg and on XLibre side by side (`x_server` picks one), each in
three jobs with a part of `make check` (`scripts/ci-part.sh`), so that it takes
under 15 minutes instead of 33. A part runs one target at a time, all of them also
when one fails. `tests/check-durations` has the times the parts are balanced by.
Each job's log is attached to the run as `full-suite-log-SERVER-PART`, such as
`full-suite-log-xorg-1`. A release needs a run with the default choices to be
green, and starts one itself when there is none (`docs/RELEASING.md`). A passing manual run does not
replace local `scripts/run-tests make check` before merge.

With `aarch64` ticked (the default), the run also has three aarch64 jobs, which a
release needs too (ARM1-05): GitHub's `ubuntu-24.04-arm` runner builds an Arch Linux ARM
image from Arch Linux ARM's own root filesystem
(`scripts/ci-archlinuxarm-image.sh`, which checks its signature by the Arch
Linux ARM Build System key and its published checksum) and runs the same
targets in it through `scripts/ci-local.sh --base-image`. Their logs are
`full-suite-log-aarch64-PART`. Checks of x86_64-only features are pinned to x86_64
and run there as on an x86_64 host; `check-shell` skips, as ShellCheck is not
packaged for aarch64. It stays manual until it has been green several times in a row.

A test that lacks something it needs prints `SKIP: REASON` and passes. CI fails
on a skip that `tests/allowed-skips` does not name for its architecture, so
install what the test needs (`arch:ci-tools` in `scripts/dwm-packages.sh`), or
add the reason there when CI cannot have it. `ci-local.sh --each` lists such
targets as `SKIP`.

### The same run in local Docker

`scripts/ci-local.sh` runs that manual job in a local Docker container, without
a push: the same `archlinux:base-devel` image, pinned by digest in
`scripts/ci-env.sh` and the workflows, the same package set, and the
same unprivileged `nobody` runner, on a copy of your working tree, so
uncommitted edits are included. `make check` stops at its first failure, so
`scripts/ci-local.sh --each` runs every target of the `check` recipe on its own
and lists all the failures at the end. `--each --jobs N` runs the targets on N
containers at once (about N times faster, but a weaker signal: a timing-sensitive
test can fail only under the extra load, so rerun a failure serially before you
believe it), and `--each --targets "A B"` reruns just those. Name a target to rerun one gate, add
`--keep` to leave the container up for debugging, `--clang` (or `--clang-only`)
for the workflow's clang build, which runs in its own clean container with just
the `build` packages and clang, and `--refresh` to rebuild the cached package
images (do that now and then: CI always starts with the newest packages). It runs
the tree's own scripts and tests, with the container's seccomp and AppArmor
profiles off as in the workflow, so use it on code you trust rather than on an
unreviewed branch. On an aarch64 machine with Docker, run
`scripts/ci-archlinuxarm-image.sh` and then `scripts/ci-local.sh --base-image
lyona-archlinuxarm:base-devel` for the aarch64 job. The first run installs the packages (several GB, cached as `lyona-ci:<hash>`), and a full
pass takes about half an hour. It needs Docker and about 6 GB of disk.

Before merging changes to parallel scheduling, run
`scripts/ci-validate-parallel.sh REPORT_DIRECTORY`. It performs one serial
`--each` run and five `--each --jobs 4` runs, retains every raw log, and writes
`comparison.tsv` with every target's outcome and timing from every run. The
comparison fails when a target is missing, fails, or has a different outcome;
timing differences are flagged in the report. Fix each outcome difference or
explicitly exclude and document that target from the parallel set before merge.

## Change Guidelines

- Preserve the C99 style and avoid new mandatory dependencies unless they are
  available on supported Arch releases. `lyona-upgrade-all/` is the one C++20
  exception (D-37, #551).
- Keep POSIX scripts under `#!/bin/sh`; use Bash only for scripts that need Bash
  features.
- Preserve existing `config.h`, XDG user configuration, and `.xinitrc` files.
- Keep Quickshell integrations event-driven when a signal, stream, watch, IPC,
  or service API exists. Run a resident watcher through `core/WatchedProcess.qml`
  rather than a `Process` of its own; `splitMarker: ""` gives raw chunks and
  `restartPolicy: "never"` leaves a restart to the caller.
- Use the shared shell code rather than a copy: `dwm-proc.sh` for a process's
  identity (never parse `/proc/PID/stat` in a script), and
  `dwm-preview-core.sh` for a Settings helper's lock, token, clock and atomic
  exchange. A helper outside the `dwm-settings-*` names that writes user state
  marks itself with a `# lyona-settings-writer:` comment, and is held to the
  same rule. `make check-shell-contracts` refuses copies. An xvfb test that runs
  the shell with a stub helper uses `tests/fixtures/shell-stub.py`, not a copy
  of it. In QML, read the XDG
  directories through `core/Xdg.qml` (`make check-quickshell-xdg`), and start
  processes from models, not windows or panes.
- Update user documentation, migration notes, and `CHANGELOG.md` when behavior,
  commands, dependencies, or defaults change.
- Add focused regression coverage for bug fixes.

## lyona-upgrade-all: the clean-room rule

`lyona-upgrade-all` (`lyona-upgrade-all/`, #551, decision D-37 in
`docs/plans/551/README.md`) does what Topgrade does. Topgrade is GPL-3.0 and
Lyona is MIT/X. A port of Topgrade's code would have to be GPL-3.0 too, so
`lyona-upgrade-all` is a clean-room rewrite. Everything in that directory
follows this rule:

- **Do not read Topgrade's source code.** That means any file in
  `topgrade-rs/topgrade`, including its tests and build files, and any copy,
  fork, excerpt, diff or summary of that code. It applies to people and to AI
  assistants alike. Do not paste it into an assistant, and do not ask an
  assistant what it says.
- **Allowed sources:**
  - Topgrade's README and other published documentation;
  - the output of `topgrade --help` and `topgrade --config-reference`;
  - the commands that `topgrade -n` (dry run) or `topgrade -r damp` print on
    a machine where the tool is installed;
  - the updated tool's own documentation, man page and `--help`. This is
    the main source.
- **Facts only.** Command lines, flag names, config key names and step names
  are facts. Do not copy Topgrade's wording (help text, config comments,
  messages) into Lyona.
- **Cite your sources.** Each step's source file starts with a comment
  listing what was used (for example `rustup --help`, a docs URL, a `topgrade
  -n` run with its Topgrade version). Its entry in the coverage list says the
  same.
- **If you have read part of Topgrade's code, don't write that part.** Say so
  in the pull request, and someone else takes it.

A pull request that touches `lyona-upgrade-all/` must include this line in
its description and mean it:

> I followed the clean-room rule in CONTRIBUTING.md: no Topgrade source was
> read for this change.

A pull request without it is not merged.

## Pull Requests

Use a focused branch and describe the problem, root cause, behavior change,
validation, Arch coverage, and remaining risk. Screenshots are useful for
visible UI changes, but do not replace runtime validation.
