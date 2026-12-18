# Lyona Kernel, Base and Apps

Status: plan (requested 2026-12-17). Nothing here is scheduled yet. It builds
on `LYONA-REPOSITORY.md`, which covers the signed `[lyona]` repository all
three parts depend on.

Goals:

1. `linux-lyona`, from the `technicks89/linux` fork.
2. A Lyona base on top of Arch: no age verification, strictly technical.
3. Lyona's own apps (package manager, terminal) with fewer
   dependencies.

Everything Lyona writes is C or C++. No Rust.

## Decisions (2026-12-17)

- **Rust:** none in Lyona's own code. Upstream Arch packages that use Rust stay
  for now; the inventory below lists them.
- **systemd:** patch the `birthDate` age field out now, in Lyona's own systemd
  build. Don't wait for something to enforce it.
- **Kernel base:** Arch's `linux` config plus Lyona's patches, not CachyOS's
  patch set.
- **Browser (2026-12-18):** LibreWolf stays the default browser for now
  (Firefox on aarch64, where Arch Linux ARM has no `librewolf`), though it
  contains Rust. Every Gecko and Chromium browser does, so the no-Rust rule
  for Lyona's own code doesn't reach it.

## Facts the plan rests on

- **The kernel has no age verification code.** The 2026 work is in userspace:
  systemd merged an optional `birthDate` field for JSON user records on
  2026-03-18 (PR #40954). It enforces nothing itself; xdg-desktop-portal and
  similar projects are expected to build checks on it. California's AB 1043
  takes effect on 2027-01-01. Colorado (SB26-051) and Brazil (Lei 15.211/2025)
  have similar laws.
- **The kernel drops Rust with one option:** `CONFIG_RUST=n`. That loses only
  Rust-only drivers: Nova (newer NVIDIA), Asahi's Apple GPU driver, Tyr
  (Arm Mali), the Rust Android binder and the QR-code panic screen. No current
  Lyona target needs them.
- **Shelly-ALPM is written in Zig** (an earlier version was C#). Its engine,
  RLPM, rewrites libalpm. libalpm itself is C, so a Lyona package manager can
  use it directly.

## Rules for all three parts

- **"Strictly technical" becomes a written rule in `SPEC.md`.** It isn't
  there yet; adding it is the first step of this plan. The rule:
  - no identity, age or location collection;
  - no telemetry;
  - no non-technical text in Lyona's UI and docs.

  Licence and copyright notices are outside this rule: GPLv2 and the other
  licences require them. A setting the user types in for a feature they turn
  on is not collection either: the weather widget's location
  (`docs/src/control-center.md`) is off by default, stays on the machine and
  is sent only to Open-Meteo, for the forecast. The rule's text in `SPEC.md`
  must say so.
- **Security baseline for all C and C++:**
  - Compiler and linker hardening: `-D_FORTIFY_SOURCE=3`,
    `-fstack-protector-strong`, `-fstack-clash-protection`, PIE, full RELRO,
    `-ftrivial-auto-var-init=zero`, and `-D_GLIBCXX_ASSERTIONS` for C++.
  - Control-flow protection by architecture: `-fcf-protection` (CET) on
    x86_64, and `-mbranch-protection=standard` (PAC and BTI) on aarch64,
    where `-fcf-protection` is rejected.
  - ASan and UBSan builds in CI.
  - A fuzzer (libFuzzer or AFL++) on every parser, starting with `lyona-toml`.
  - Static analysis: clang-tidy, cppcheck and CodeQL.
  - seccomp and Landlock sandboxes for anything that reads from the network.
- **A Rust guard in CI:** fail when a Lyona source tree gains `Cargo.toml`,
  `*.rs` or a Rust build dependency.
- **x86_64 stays lean:** every change compares main and branch install size
  and time.

## Phase 0: the repository

As `LYONA-REPOSITORY.md` phase 1:

- the signing key and a `lyona-keyring` package, plus a decision on who holds
  the key;
- a pipeline that builds in a clean chroot, signs and runs `repo-add`;
- a `[lyona]` section in `pacman.conf`;
- XLibre for x86_64 and aarch64 as the first packages.

The systemd decision puts `[lyona]` above `[core]`. From then on every Lyona
system depends on that repository being current.

## Phase 1: `linux-lyona`

1. **Package:** a PKGBUILD that builds `technicks89/linux` with Arch's
   `linux` config. Ship it as `linux-lyona` beside Arch's `linux`, which stays
   as a fallback boot entry.
2. **Config changes:**
   - `CONFIG_RUST=n`.
   - Hardening: `lockdown=integrity` available, `init_on_alloc`,
     `slab_nomerge`, `RANDOMIZE_KSTACK_OFFSET`, and `STATIC_USERMODEHELPER`
     considered.
   - Each change is recorded with its reason in the PKGBUILD repository.
3. **Patches:** kept as a small, numbered series on top of each stable
   release. Removing documentation is optional and kept as its own patch, so
   a rebase conflict there never blocks a security release.
4. **Upkeep:** stable releases come about weekly. A scheduled job rebases the
   patches, builds (with `ccache`), boot-tests in a VM, then signs and
   publishes. Security releases ship the same day.
5. **Rollout:** x86_64 first, then aarch64 board by board (Pi 4, then the XPS
   13 9345 with Snapdragon X).

## Phase 2: the Lyona base

1. **`lyona-release` and `lyona-base`:** `os-release`, logo, defaults and a
   meta-package. No forks.
2. **systemd without `birthDate`:**
   - Rebuild Arch's systemd PKGBUILD with a patch that removes `birthDate`
     from user records: parsing, `homectl`, `userdbctl` and the varlink
     interfaces.
   - Every split package (`systemd`, `systemd-libs`, `systemd-sysvcompat`,
     `systemd-resolvconf`, `systemd-ukify` and `systemd-tests`) keeps Arch's
     name and `pkgver`, and extends Arch's `pkgrel` (decision, 2026-12-18). A `pkgrel` takes at most
     one dot, and Arch's can already have one (`1.1` for a minor rebuild), so
     Lyona's is `X.(1000·(Y + 1) + n)`: `X.Y` is Arch's (`Y` is 0 when it has
     no dot) and `n` counts Lyona's builds of that release from 1. Arch's
     262.2-1 today gives 262.2-1.1001, then 262.2-1.1002 for a Lyona rebuild;
     Arch's 1.1 gives 1.2001; Arch's 2 gives 2.1001. Each sorts after Arch's
     release and after every earlier Lyona build, and Arch's own minor
     rebuilds (1.1, 1.2) never reach 1001, so no Lyona version can equal one
     of Arch's.
   - `lib32-systemd` from `[multilib]` (pulled in by Steam) is a separate
     Arch package with its own releases (its `systemd-libs` dependency has no
     version). Lyona builds it with the same patch and versions it by the
     same rule against Arch's `lib32-systemd`, not against `systemd`; the
     pipeline watches both.
   - Arch Linux ARM needs its own build.
   - **Why the suffix:** with Arch's exact version, pacman wouldn't replace
     Arch's installed build, since it is no older, and a copy of it left in
     the package cache has the same file name, so pacman would find a file
     that fails `[lyona]`'s checksum and stop. With the suffix the file name
     differs and the version is newer, so `pacman -Syu` moves every installed
     split package over in one transaction. `systemd-tests` must be built
     too: it pins `systemd` and `systemd-libs` to the full version, so an
     installed Arch copy would block the upgrade.
   - Most dependencies between the split packages pin only the `pkgver`
     (`systemd=262.2`), which Arch's build and Lyona's both satisfy, so pacman
     won't notice a mix of the two. A check run by `lyona-update` and the
     pipeline's VM test reports any split package still coming from `core`
     or `multilib`.
   - When Arch raises its own `pkgrel` (262.2-2), Lyona's 262.2-1.1001 becomes
     the older one, and Lyona must rebuild as 262.2-2.1001. A minor Arch
     rebuild (262.2-1.1) stays older than Lyona's 262.2-1.1001, and Lyona
     rebuilds it as 262.2-1.2001.
   - Lyona's build must ship within hours of every Arch `systemd` or
     `lib32-systemd` update.
     Otherwise `pacman -Syu` hits dependency conflicts, or users are left on
     an old systemd with unfixed CVEs. The pipeline watches Arch's systemd
     package and rebuilds automatically; a person steps in only when the patch
     stops applying.
3. **Guard the rest of the stack:**
   - Lyona's installer and Settings never collect a birth date.
   - A CI test fails if Lyona code writes an age field or turns on an age API
     in xdg-desktop-portal, AccountsService or Flatpak.
   - Watch those projects upstream, and add patches to this phase when any of
     them starts enforcing age checks.
4. **Legal check:** have a lawyer confirm before 2027-01-01 whether AB 1043 or
   similar laws apply to Lyona as a distributor. Some distributions have
   chosen to exclude those states instead.

## Phase 3: Lyona's apps

| App | Approach | Main dependencies |
|---|---|---|
| Package manager (first) | A new C program and GUI on libalpm, as pacman is built. The Shelly fork is a feature reference only; its Zig isn't ported. `lyona-upgrade-all` then calls it. | libalpm, libarchive, curl; Qt for the GUI (already used through Quickshell) |
| Terminal | Start from st (suckless, C), which matches dwm. Add Lyona's features as patches: TOML config through `lyona-toml`, scrollback, ligatures if wanted. Replaces the kitty (C, Python, Go) and Ghostty (Zig) forks. | Xlib, fontconfig, freetype, harfbuzz |

**Left out for now (2026-12-17): a GrayJay-like media app.** If it comes back:

- It must be a clean-room app with its own name. GrayJay's core uses FUTO's
  Source First License 1.1, which isn't open source, and FUTO owns the name.
- FUTO's plugins are AGPL. A Lyona app should download them as user content
  rather than bundle them.
- Bugs and feature requests for GrayJay itself go to FUTO's GitHub trackers:
  `futo-org/grayjay-android`, `futo-org/Grayjay.Desktop`, and
  `futo-org/grayjay-plugin-*` for each site.

## Order and rough effort

| Phase | Effort |
|---|---|
| 0 Repository | about 1 week |
| 1 Kernel, x86_64 | 2–3 weeks, then weekly upkeep |
| 2 Base, with systemd patched | 2–3 weeks, then upkeep at Arch's systemd pace |
| 3a Package manager | 1–2 months |
| 3b Terminal | 2–4 weeks |

Each step gets its own issue and branch.

## Rust in packages Lyona installs today

Method (2026-12-17): every package that `scripts/dwm-packages.sh` can install
on x86_64 (CI and build-only profiles left out), plus all of their
dependencies, which comes to 855 packages. The 762 installed on the
maintainer's machine were scanned: every ELF file was searched for Rust's
standard-library markers (`RUST_BACKTRACE`, `rust_panic`, `/rustc/<hash>`).
The machine runs CachyOS, so `librsvg`, `glycin`, `rav1e`, `libdovi`,
`virtiofsd` and `pacman` were CachyOS's builds rather than Arch's; the rest
came from Arch's `core` and `extra`. The conclusions hold for Arch: those
packages' Rust is upstream's, not CachyOS's. Repeat the scan on stock Arch
before it decides anything.

| Package | What is Rust | Pulled in by (Lyona packages) | Can it go? |
|---|---|---|---|
| `inotify-tools` 4.26 | `inotifywait`, `inotifywatch`, `libinotifytools` | Lyona itself: 7 scripts and 3 Quickshell models call `inotifywait` directly | Yes. A small C watcher, like `dwm-xwatch`, can replace it. This is the only one Lyona calls directly. |
| `linux` (kernel) | `CONFIG_RUST=y`, the DRM panic QR code | every install | Yes, in `linux-lyona` (phase 1) |
| `librsvg` | the SVG renderer | every GTK app, icon themes, Thunar, LibreWolf, mpv, Steam | No, not without losing SVG icons. Every GTK desktop uses it. |
| `glycin` | GTK's image loaders (through `gdk-pixbuf2`) | the same list as `librsvg` | No, not while GTK apps ship |
| `librewolf` (`firefox` on aarch64) | much of `libxul.so` | the browser profile | No: it stays the default browser for now (decision, 2026-12-18). Only a change of browser would remove it, and every Gecko and Chromium browser contains Rust. |
| `gstreamer` | `gst-ptp-helper` only | Celluloid, File Roller, Flatpak, Ghostty, pavucontrol, Steam | No; it's a small helper |
| `rav1e` | the AV1 encoder (through `ffmpeg`) | mpv, Celluloid, LibreWolf, gamescope, MangoHud | Only with a rebuilt `ffmpeg` |
| `libdovi` | Dolby Vision metadata (through `ffmpeg`/`libplacebo`) | mpv, Celluloid, LibreWolf | Only with a rebuilt `ffmpeg` |
| `libimagequant` | PNG quantisation | Flatpak, MangoHud, GOverlay | Only with rebuilt dependents |
| `virtiofsd` | the whole program | the `vm-guest` profile | Yes, it's optional |
| `pacman` (`repo-add`, `repo-remove`, `repo-elephant`) | the repository tools only; `pacman` itself is C | the phase 0 build pipeline, not users | No, it's Arch's own tool |

Not scanned, because they aren't installed on this machine: Arch's `linux`
package, the NVIDIA drivers, `kitty` (C, Python and Go, no Rust), `tmux`,
`xfce4-terminal`, `xscreensaver`, `plymouth`, `spice-vdagent`,
`qemu-guest-agent`, the Intel media and Vulkan drivers, and aarch64. Mesa's
Rust parts (NVK in `vulkan-nouveau`, rusticl in `opencl-mesa`) are separate
packages that Lyona doesn't install. Ghostty is Zig, not Rust.

**Suggested follow-up:** replace `inotifywait` in Lyona's scripts with a C
helper. Lyona then calls no Rust program itself, and everything else in the
table above stays an upstream decision.
