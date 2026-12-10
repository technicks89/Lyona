# #551 / D-37: Replace Topgrade with lyona-upgrade-all

Issue `#551`. **Status: decided, 2026-12-07, asked of the maintainer directly.** It
**replaces** D-28 and D-32, and the `topgrade-bin` install source from #245,
once `lyona-upgrade-all` covers everything Topgrade does (see 8). It
**changes** SPEC.md: the core PR adds a section describing
`lyona-upgrade-all`. The switch (8.3) rewrites install step 10 in section 3
and the Topgrade paragraph in section 5.10 (Sync Sprint 16 R16-52).

## Why

Today, recommended and full installs add Topgrade as the AUR's `topgrade-bin`
(upstream's release binary), from a PKGBUILD pinned to a reviewed commit
(`docs/AUR-PACKAGES.md`). SPEC 5.10 keeps it outside the Settings update
contract: the user runs it from a terminal when they choose.

The maintainer wants an updater that:

- does everything Topgrade does, not just the steps one machine happens to use;
- builds from source in this repository, so it is reviewed like the rest of
  Lyona, not as a pinned binary someone else built;
- supports only Arch Linux and Arch Linux ARM, as Lyona does (README; SPEC
  section 4);
- is MIT/X, like the rest of Lyona.

## What Topgrade is (measured 2026-12-07)

- **Code:** upstream `topgrade-rs/topgrade` is about 566 KB of Rust, roughly
  16-17k lines. These are file sizes from GitHub's file listing; no source was
  read (see 3).
- **Steps:** Topgrade 18.0.0 lists 188 (`topgrade --help`, `--disable`).
  About 16 of them can never run on Arch (see 1).
- **License:** GPL-3.0. Lyona is MIT/X.

## Decisions

### 1. Scope: every step that can run on Arch

Every Topgrade 18.0.0 step that can run on Arch Linux or Arch Linux ARM, which
is about 172. Topgrade also runs other distros' package managers inside
containers; the `distrobox` and `toolbx` steps still do that.

**Left out**, because they run only on Windows, macOS, the BSDs or other
distros: `chocolatey`, `scoop`, `winget`, `microsoft_store`,
`microsoft_office`, `wsl`, `wsl_update`, `mas`, `macports`, `xcodes`,
`sparkle`, `brew_cask`, `pkg`, `pkgin`, `deb_get`, `pacstall`. Before one is
dropped, the tool's own documentation must confirm it cannot run on Arch.

**Added:** a `lyona` step (see 4).

**Rejected:** start with the steps a default Lyona install can reach, then
add the rest.

### 2. Language and build

C++20, in a top-level `lyona-upgrade-all/` directory. Until the switch (8.3)
it stays out of the default install: it is **not** in `INSTALL_COMMANDS`, so
`make install`, `make uninstall`, the install manifest and `install.sh` leave
it alone. It gets its own Makefile targets instead: `make lyona-upgrade-all`
builds it, and `make install-upgrade-all` / `make uninstall-upgrade-all` add
or remove it under the same `PREFIX`, for testers who choose to. The switch
moves it into `INSTALL_COMMANDS` and the default `install`, `uninstall` and
install-manifest rules, and drops the separate targets.

**At the switch (#569):** it went into `INSTALL_COMMAND_NAMES` rather than
`INSTALL_COMMANDS`, which lists the scripts installed from source and is
read that way by other tools. That is also the name an update's root helper
backs up. `all` and `all-root` build it as one object per source, in
parallel: as one compiler call it took about 50 s. Its headers became their
own package group, `build-upgrade-all`, not `build`: an installed
`lyona-update` from before the switch requires `build` of the release it
installs, so an update would have stopped. Without them the build leaves
only this tool out, with a warning (decided 2026-12-09).

- **Libraries:** `tomlplusplus` (MIT) and `cli11` (BSD-3-Clause), both from
  Arch's `extra`. Both are header-only, so the installed program depends on
  neither. Check that both are in Arch Linux ARM; if one is not, vendor that
  header and pin it.
- **Compiler:** `g++` from `base-devel`, which the install already needs for
  `makepkg`.

**Rejected:** C, like dwm. One language, but about 25-30k lines and a TOML
parser to write or vendor. The in-tree `tomlparser.c` (529 lines) cannot read
Topgrade-style config. **Rejected:** vendoring both headers from the start.

### 3. License: a clean-room rewrite, MIT/X

The maintainer accepted that this is more work, so that the whole project
keeps one license. Translating Topgrade's GPL-3.0 code would make a derivative
work that must itself be GPL-3.0.

**The rule:** nobody working on the tool reads Topgrade's source code. That
covers people and AI assistants, every file in `topgrade-rs/topgrade`
including its tests, and any copy, fork or excerpt of it. Allowed sources:

- **Topgrade from the outside:** its README and other published documentation,
  `topgrade --help`, `topgrade --config-reference`, and the commands
  `topgrade -n` (dry run) and `topgrade -r damp` print when run with the tools
  installed. Facts only: no text copied from Topgrade (help strings, config
  comments) goes into Lyona.
- **Each tool's own documentation and `--help`:** how to update `rustup`,
  `pipx`, `flatpak` and so on comes from the tool itself, not from Topgrade.
  This is the main source.

Each step's file names its sources in a comment, and its PR says it follows
the rule. Anyone who has read a part of Topgrade's code does not write that
part. `CONTRIBUTING.md` ("lyona-upgrade-all: the clean-room rule") sets out
the rule, and every PR touching `lyona-upgrade-all/` must include its
statement.

**Rejected:** a translation of Topgrade's code, licensed GPL-3.0 in its own
directory.

### 4. Arch packages and Lyona itself

**The `system` step** detects every AUR helper that runs on Arch (paru, yay,
pikaur, aura, trizen, pamac and others) in one fixed, documented order, and
uses the first one found. With none installed, it uses `sudo pacman -Syu`. A
config key picks a different installed helper. Only one helper or pacman runs
per run, never two at once.

This deliberately differs from Settings > System, which uses `yay`, else
`sudo pacman` (D-26). The new tool's section in SPEC says so.
`lyona-update-terminal` cannot be reused: it opens a new terminal window.

**The `lyona` step** updates Lyona itself (a signed release, backed up first,
with rollback). It runs `lyona-update check --json` first, and runs
`lyona-update apply` only when the check's `state` is `behind`. Every other
state skips apply and the summary shows the check's message: `current`
(nothing to do), `ahead` (a development checkout, which apply would
overwrite), `downgrade-offered` (an older release than the installed one),
`offline` and `unknown`. When apply runs, `-y` passes `--yes` and `-n` passes
`--dry-run`; `-n` still runs the check. It runs before `system`, and can be
turned off with `--disable lyona`.

**Rejected:** the D-26 rule (yay, else pacman) for `system`, with or without
a config override.

### 5. Outside the Settings update contract

Like Topgrade now (R16-52): a command the user runs from a terminal. Settings
does not run it, and the panel indicator does not count what it would update.
Putting it inside the contract can be a later decision once it works.

**Rejected:** inside from the start (a progress protocol, a Settings button,
indicator counts).

### 6. Flags and config

- **Flags:** Topgrade's names: `--only`, `--disable`, `-y`, `-n`,
  `--run-type`, `--sudoloop`, `--sudoloop-interval`, `--no-ask-retry`,
  `--auto-retry`, `-c`, `-k`, `-t`/`--no-tmux`, `--notify-end`,
  `--custom-commands`, `--env`, `--show-skipped`, `--config`. Users already
  type them.
- **Config:** `${XDG_CONFIG_HOME:-$HOME/.config}/lyona/upgrade-all.toml`,
  using Topgrade's table and key names. The first run offers to import
  `~/.config/topgrade.toml`, and never changes or deletes it.
- **Left out:** `--gen-manpage` (a hand-written man page replaces it),
  `--log-filter` (a `-v`/`-vv` verbosity flag replaces it), and Windows-only
  keys.

**Rejected:** reading `~/.config/topgrade.toml` directly; a flag and config
design of its own.

### 7. Tests stay in the repository

Tests are part of the repository and CI only, like every other test in
`tests/`. `make install` does not install them, and nothing in the installed
system depends on them.

Each step gets two tests using fake tools on `PATH`: "tool missing → skipped,
with the reason" and "tool present → the expected command lines, in order,
with the expected sudo use". The core (retry, summary, dry-run, config,
Ctrl-C) gets its own tests. Tests that start child processes run under the
existing `scripts/run-tests` limits.

### 8. Moving over from Topgrade: side by side, then switch

1. `lyona-upgrade-all` ships next to `topgrade-bin`, and nothing installs it
   by default.
2. A coverage list (step name, sources used under the rule in 3, Lyona file,
   test) shows which steps are done.
3. Once every step is done and checked on x86_64 and on the aarch64 machines
   SPEC section 4 supports, the install uses `lyona-upgrade-all`.
   `scripts/install-topgrade`, the `topgrade-bin` pin and `--skip-topgrade`
   are removed, and the CHANGELOG and release notes say so. The same change
   updates both image workflows that use them today:
   - the live installer, `archiso/airootfs/root/lyona-postinstall.sh`: drop
     `install_topgrade` (`install-topgrade --build-only`, the
     `/var/tmp/lyona-topgrade` build) and `--skip-topgrade` from its
     `install.sh` call, and its "run install-topgrade" warning;
   - the Raspberry Pi image builder, `scripts/build-lyona-rpi-image.sh`: drop
     `build_aur_package install-topgrade topgrade`, `--skip-topgrade` from its
     `install.sh` call, and `/var/tmp/lyona-topgrade` from its cleanup.

   Both then get `lyona-upgrade-all` the way they get every other command,
   from `install.sh`'s default install, which builds it with the rest of
   Lyona. Their tests (`tests/test-iso-install-warnings.sh`,
   `tests/test-arch-iso-builder.sh`, `tests/test-rpi-image-builder.sh`)
   change with them.

**Rejected:** an opt-in install flag before every step is done; replacing
`topgrade-bin` as soon as the core ships.

**Gate revised (2026-12-09, decided with the maintainer):** the switch (#569)
lands after the x86_64 checks. The aarch64 checks in step 3 moved to after it,
before the release: they need the Pi 4 and the GB10, and are done with the
Lyona-ARM sync. `docs/plans/551/coverage.md` records both, and #569 stays open
until they pass.

### 9. Name: `lyona-upgrade-all`

Not easy to confuse with `lyona-update`, which updates Lyona itself.

### 10. Keeping up with upstream

With each Topgrade release, compare its step list with the coverage list
(8.2). The step list is taken from `topgrade --help`, which the rule in 3
allows. A test fails if the pinned step list names a step that is neither
implemented nor on the left-out list (1). Updating the pin is what starts that
review. A new step is written from its tool's documentation and from
Topgrade's dry-run output, never from Topgrade's code.

## Size (estimated 2026-12-07)

| Part | C++20 lines |
| --- | --- |
| Core: running steps, summary, retry/skip, dry-run, sudo loop, notifications, flags | 3-4k |
| Config: TOML, per-step options, pre/post and custom commands, `--only`/`--disable`, import | 2-3k |
| tmux, remote hosts over SSH, git repos, the `lyona` step | 2-3k |
| About 172 steps | 7-10k |
| **Total** | **about 15-20k** |
| Tests (repository only, see 7) | about 10k or more |

## Plan

Tracked in one GitHub issue. Each phase gets its own issue and PR when it
starts.

1. This record; the D-37 row in `docs/sprints/UPSTREAM-SYNC.md`; the
   clean-room section in `CONTRIBUTING.md`.
2. Core and config, the `system` and `lyona` steps, and the SPEC section.
3. Steps in batches: language toolchains, editors and IDEs, containers and
   VMs, shells and plugin managers, the rest.
4. Coverage reaches every step; the switch in 8.3.
