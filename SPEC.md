# lyona Project Specification

## 1. Product Definition

lyona is an Arch Linux-only desktop environment for X11. It combines a small,
maintained fork of suckless dwm with runtime-configurable hotkeys, themes, and
window rules, a managed Quickshell shell and Settings layer, and supporting
desktop services and helpers.

The product is a cohesive Arch Linux desktop installed from a lyona Arch
installer image or onto an existing Arch Linux installation. Other
distributions are outside the supported product and validation contract.

## 2. Goals

- Install a complete, daily-usable Arch Linux desktop from a minimal network
  installer base.
- Provide one cohesive Settings experience for common display, input,
  connectivity, audio, power, appearance, default-application, update, and
  system-information workflows.
- Build and run the complete lyona desktop on supported Arch releases.
- Provide safe, idempotent dependency installation and system integration.
- Preserve the speed, simplicity, and direct configuration model of dwm.
- Provide consistent defaults and complete Settings behavior on Arch Linux.
- Support display-manager login and `startx`.
- Support Arch x86_64, and Arch Linux ARM on the aarch64 targets that have
  completed the release validation contract (section 4).
- Keep user configuration under standard XDG paths and preserve it on upgrade.

## 3. Non-Goals

- A Wayland compositor or Wayland-native session.
- Pixel-identical behavior across every theme, driver, display manager, or
  third-party desktop utility.
- Installation of proprietary GPU drivers without a per-install choice: the
  installer's prompt, which recommends the NVIDIA driver on a supported NVIDIA
  GPU, or `LYONA_NVIDIA_DRIVER=1` for the standalone postinstall.
- Automatic firewall or kernel changes, or automatic changes to which entry
  the bootloader boots, outside a dedicated image flow that documents and
  validates them. Boot *appearance* -- the Plymouth splash and the GRUB menu
  theme -- is in scope as a documented, reported, reversible default; see
  Section 5.5.
- Turning the Settings frontend into a general-purpose root shell, service
  editor, firewall editor, or partition manager.
- Bundling every optional desktop application.
- Supporting Arch releases after they reach end of life.

## 4. Arch Support Contract

The primary release target is the Arch Linux desktop image:

| Target | Current contract |
| --- | --- |
| Base media | lyona Arch installer image (archiso-based; see `docs/RELEASING.md`) |
| Session | Xorg with dwm and the managed Quickshell shell |
| Variants | One image for every GPU; the installer recommends the proprietary NVIDIA driver on a supported NVIDIA GPU, with nouveau as the alternative |
| Release architectures | x86_64; aarch64 (Arch Linux ARM) for the targets below. The aarch64 images are released beside the x86_64 image from 2026.11.0-beta.1 (ARM5-01) |

Arch Linux ARM (`ID=archarm`, aarch64) is the second supported identity (ARM64
project, `docs/sprints/ARM64.md`). Each aarch64 target has its own status:

- **supported**: validated on the hardware named, or for the generic image on
  the virtual machines named, by a real install recorded under
  `docs/evidence/`, with what was not tested said there;
- **experimental**: built and expected to work, but validated only on virtual
  machines, or not at all;
- **not supported**: no image or install path is offered.

| aarch64 target | Image | Status | Evidence, and what it does not cover |
| --- | --- | --- | --- |
| Virtual machines: QEMU/KVM `virt` and libvirt on an aarch64 host, UEFI | Generic aarch64 ISO | Supported | `docs/evidence/arm2-05-generic-image.md` (2026-10-25). UTM, Parallels and VMware Fusion not tested |
| Dell XPS 13 9345 (Snapdragon X Elite) | Generic aarch64 ISO | Supported | `docs/evidence/arm6-06-xps13-9345.md` (2026-11-11). No sound (device tree); external displays, EL2, battery life and suspend and resume not covered |
| Other Snapdragon X laptops with a mainline device tree | Generic aarch64 ISO | Experimental | The medium should boot them, and the install loads the device tree the medium booted with (`scripts/lyona-snapdragon.sh`, #92); not tested on any of them |
| Other aarch64 UEFI machines (Ampere and other servers and workstations) | Generic aarch64 ISO | Experimental | Not tested |
| Raspberry Pi 4 Model B (SD card) | Raspberry Pi image | Supported | `docs/evidence/arm3-06-raspberry-pi.md` (2026-11-04). Picom stays off at login on V3D 4 (#32); two displays not tested |
| Raspberry Pi 5 | Raspberry Pi image | Experimental | Booted once, not recorded; NVMe boot not tested |
| An existing Arch Linux ARM system | `install.sh` | Experimental | `docs/evidence/arm1-06-install-sh.md`, in a KVM virtual machine (2026-10-19); boards vary |
| NVIDIA GB10 (DGX Spark and OEM boxes) | none | Not supported | Removed from the plan 2026-11-12, to return later (`docs/sprints/ARM-SPRINT-4-NVIDIA-GB10.md`) |
| NVIDIA N1X laptops | none | Not supported | Removed from the plan 2026-11-12, to return later (decision A-8) |
| 32-bit ARM (`armv7h`) | none | Not supported | Out of scope |

Updates from one release carrying the aarch64 images to the next were
validated on 2026-11-15, from 2026.11.0-beta.1 to beta.2 (update, rollback and
update again), on the Dell XPS 13 9345 (generic image) and a Raspberry Pi 4
(ARM5-02, `docs/evidence/arm5-02-updates-on-aarch64.md`); not in a virtual
machine.
Architecture-aware package filtering in shared helpers is not a support claim
for any target not marked supported here. An aarch64 target becomes supported
only once its ARM sprint has met the release validation contract (section 9.4)
on that target.

The existing-system installer supports Arch Linux and uses `pacman`. It must
report the detected distribution and architecture, and accept only `ID=arch`,
or `ID=archarm` on `aarch64` (Arch Linux ARM; decision A-1 of the ARM64
project), before package installation or system changes. Every other
operating-system identity must be rejected, including `ID=archarm` on any other
architecture (32-bit `armv7h` is out of scope). Arch Linux, with Arch Linux ARM
as its aarch64 port, is the sole supported distribution; derivative
distributions are not included by implication, whatever their `ID_LIKE`.

## 5. Functional Requirements

### 5.1 Window Manager

The installed session must provide:

- Standard dwm tiling, floating, monocle, tagging, focus, and monitor behavior.
- Per-tag layout state and sizing.
- EWMH desktop and active-window integration for external bars and tools.
  dwm's own root properties for the managed shell, and the DPI state file, are
  specified in `docs/SHELL-STATE-PROTOCOL.md`.
- The active keyboard layout (XKB group) published on the root window and
  switchable by request (#470), through libX11's XKB alone; without XKB, dwm
  runs as before and publishes nothing.
- Xinerama multi-monitor support.
- Window swallowing.
- Optional title bars on floating windows (#496), off by default and turned on
  in `themes.toml`: drawn by dwm without reparenting, a drag moving the window
  and a close control closing it as the close key does; none on tiled,
  fullscreen or always-on-top windows (the shell's own), and nothing created
  while off.
- Per-client size factors and stack reordering.
- Real and fake fullscreen behavior.
- Window icons from `_NET_WM_ICON`.
- Configured border suppression and cursor-warp behavior.
- Stable handling of applications that omit optional X properties.

### 5.2 Runtime Configuration

The product must load user configuration from:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/lyona/
```

The supported runtime files are:

- `hotkeys.toml`
- `themes.toml`
- `window-rules.toml`
- `layout.toml`: the per-monitor, per-tag master size, master count and tile
  gap, written by Settings > Appearance > Layout (#479) and editable by hand.
  The shipped default has no entries, so tiling is unchanged until the user
  sets a value.

Changes to these files must reload without restarting dwm when the existing
inotify-based hot reload path is available. Invalid configuration must produce
an actionable error and retain safe defaults or the last valid state.

Compile-time defaults remain in `config.def.h`. An existing `config.h` is user
owned and must not be overwritten during installation or upgrade.

Quickshell configuration is a managed shell-layer artifact owned by lyona.
During installation, `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/` must be
replaced from the tracked `config/quickshell/` directory so the running shell
does not fall behind repository behavior. User-owned dwm TOML files remain
preserved, but users should not place unrelated personal configuration under
the lyona-managed Quickshell directory. Quickshell integrations must use
event-driven updates whenever a state source provides a signal, subscription,
watch mode, IPC stream, or service API. Polling timers are acceptable only for
inherently sampled values, such as a clock or CPU load, or as documented
fallbacks when no event source exists. The managed Quickshell shell must remain
low overhead while idle: hidden launcher UI must not continuously filter or
render application models, timer-triggered helper processes must not overlap,
and only one shell provider should run in the lyona session. On X11, the
managed shell must create one `PanelWindow` for every active screen so each
monitor has a bar. The panel declares itself the bar by reserving space, as a
dock with a top or bottom strut (Quickshell's `exclusiveZone`); dwm takes only
such a dock as a monitor's bar, never a window by its class or width (#322,
`docs/SHELL-STATE-PROTOCOL.md`). The per-screen Quickshell `Variants` design must share its
state providers and be explicitly profiled to show that it remains near idle.

The managed shell requires Quickshell 0.3.0 or newer, matching the version
published in Arch's official `extra` repository. It provides the
`PopupWindow.grabFocus` API used by the shell; an unpatched upstream 0.2.1 is
not sufficient. Anchored control popups
must close on Escape and on a click outside their visible card under X11.
Visible shell surfaces must be opaque and follow the active theme selected in
the user `themes.toml` file.

### 5.3 Session Startup

The project must support:

- A display-manager session installed as `dwm.desktop`.
- A `startx` flow whose `.xinitrc` launches dwm in a D-Bus session.
- Startup without a wallpaper or a polkit agent, and without Picom: Picom is
  required with the lyona desktop (5.10.1), but a session without it still
  starts, with icon-and-title overview cards and one notification.
- Detection of common polkit agent locations across `/usr/lib`,
  `/usr/lib64`, and `/usr/libexec` layouts.
- Startup helpers that do not create duplicate long-running processes when the
  session is restarted.

Missing optional components must be logged or skipped without terminating dwm.

The default screenshot-to-clipboard binding must capture through the managed
`dwm-screenshot` helper. On X11, the helper must use `maim` to capture without
the mouse cursor and transfer region captures as raw PNG data to an
`xclip`-owned clipboard selection. It must not depend on a resident screenshot
daemon or a GUI-toolkit clipboard owner. Saved captures use JPEG, and a full
monitor capture targets the monitor under the pointer. The recommended desktop
profile must install `maim` when it is available and keep the core install
usable when it is not. `xclip` remains a required runtime package because
other shell features also use the X11 clipboard.

### 5.4 Quickshell Launcher

The Quickshell shell layer must provide the normal X11-compatible application
launching workflow.

The launcher must:

1. Open, close, and toggle through Quickshell IPC so dwm keybindings can
   control it without depending on Wayland global shortcuts.
2. Index desktop applications from the XDG `.desktop` application directories.
3. Ignore hidden, `NoDisplay=true`, and non-application desktop entries.
4. Provide a search-first UI with keyboard focus on open.
5. Filter by application name, generic name, and comment.
6. Support keyboard navigation, mouse activation, Escape-to-close, and
   close-on-launch behavior.
7. Launch applications through a helper that prefers standard desktop-entry
   launchers when available and preserves a terminal fallback for
   `Terminal=true` entries.
8. Avoid Wayland-only shell, compositor, layer-shell, or global-shortcut APIs.
9. Release application-list resources while closed so the launcher does no
   repeated filtering or rendering work when hidden.

The launcher may follow a modular QML structure with small helper scripts,
IPC-facing open/close/toggle functions, and reusable list/delegate patterns,
but X11/EWMH behavior remains the compatibility boundary for this project.

Clipboard history (#469, Super+V) keeps text the user copies only after the
user turns capture on, and saves it to disk only after a second opt-in. Its
source is `dwm-clipboard-observer`, which admits a copy only after checking its
owner's process and markers (`docs/CLIPBOARD-PRIVACY.md`); the shell never
falls back to an unfiltered clipboard listener, runs no source while capture is
off, and keeps saved history in a private file that turning saving off removes.

Fingerprint authentication (#483, `docs/FINGERPRINT.md`) is offered only with a
reader fprintd supports and only once fprintd is installed by request. Each use
(the LightDM login and lock screen, polkit, sudo) is off until the user turns it
on in Settings, through the allowlisted root helper. It adds one
`sufficient` line, so the password keeps working at every step, and turning it
off restores the PAM file byte for byte. A finger never unlocks the login
keyring, and Settings says so.

### 5.5 Installer

The supported installation flow must:

1. Read `/etc/os-release`, require Arch Linux, and reject unsupported systems
   before making changes.
2. Resolve Arch package names from one maintained dependency map.
3. Show required and optional packages before installing them.
4. Install only missing required packages unless the user requests a broader
   desktop setup. Every repository package of the chosen profile is installed
   in one `pacman -Syu --needed` transaction, which also upgrades the system
   (#247). A missing optional package is left out with a warning and the
   transaction retried once without it; a missing required one (the `build`,
   `x11`, `runtime-required` and `desktop` profiles) stops the install before
   anything of lyona's is installed.
5. Create a missing `config.h` from detected and documented defaults, or, with
   `--configure-build`, from guided compile-time questions asked before the
   summary, each answer checked and asked again until valid. Preserve an
   existing `config.h`.
6. Build dwm with the system compiler and detected X11 flags.
7. Install the binary, man page, X session file, scripts, and default
   configuration.
8. Seed missing user configuration while preserving existing files. lyona's
   theme is written into the GTK settings files (`gtk-3.0` and `gtk-4.0`
   `settings.ini`, `~/.gtkrc-2.0`); on the first install for an account, one
   that already sets a GTK theme, cursor or dark preference is kept as
   `FILE.bak.<time>` first, and the summary names it.
9. In the recommended and full profiles, install Celluloid, mpv, and sxiv and
   seed fresh-account audio/video and image MIME defaults using Celluloid and
   sxiv respectively, with Thunar for folders when installed. Seeding runs
   before the AppImage handler and Gear Lever, which write their own AppImage
   MIME preference, and
   preserves any existing preference file: `mimeapps.list`, a desktop-specific
   `*-mimeapps.list`, or a legacy `defaults.list`. It validates every handler
   before writing, publishes atomically, and never replaces a preference
   written while it runs.
10. In every profile, build and install `lyona-upgrade-all` (section 5.12,
    decision D-37, #569) with the rest of Lyona, in step 5's build. It
    replaced Topgrade (D-28): nothing installs Topgrade or `topgrade-bin`
    any more.
    - **Its headers:** `tomlplusplus` and `cli11`, the `build-upgrade-all`
      package group, are required packages. The install stops if the tool was
      not built.
    - **An existing install:** a `topgrade-bin` Lyona installed earlier stays,
      as the user's own package, and so does `~/.config/topgrade.toml`;
      `lyona-upgrade-all`'s first run offers to import it.
11. Set ownership to the invoking user for files in that user's home.
12. Support repeated execution without destructive side effects.
13. Print a summary, skipped optional features, and actionable next steps.
14. Offer interactive Xorg display setup when installation runs inside an
    active X11 session. The setup must support resolution, refresh rate,
    position, rotation, primary-output selection, and compatible TearFree
    drivers; preview changes with rollback; and preserve existing system Xorg
    configuration through an isolated managed fragment and backups. When no
    X11 session is available, print the deferred setup command instead.

The existing-system installer may enable the official `multilib` repository
only for the explicitly requested gaming profile. Interactive runs require a
direct confirmation; non-interactive runs require the explicit
`--enable-arch-gaming-repos` approval flag. In the recommended and full
profiles, `lyona-appimage` is the default AppImage handler unless another is
already set (#260). Opening an AppImage it has not added before asks first:
Add and run, Add only, or Cancel, in a notification with those buttons (or in
the terminal when run from one). Closing the question cancels, and nothing
changes; with no way to ask, the AppImage is added but never run. A downloaded
program never runs from one click without that question. Adding moves it to
`~/Applications`, makes it executable, and adds a launcher entry and icon read
from inside it with `unsquashfs` (never by running it); Add and run then starts
it, and opening it again later just starts it. `lyona-appimage remove NAME`
takes it out again, the file to the trash. It needs `fuse2` and `squashfs-tools`, in the shared
dependency map; no Flatpak runtime. Gear Lever (`it.mijorus.gearlever`) is
opt-in: with `--with-gearlever`, the installer adds the official Flathub
remote for the target user and installs it, and it takes AppImages over from
`lyona-appimage` but not from a handler the user chose. Without the flag, a
first-login Gear Lever marker left by an earlier install is cleared, and an
installed Gear Lever is never removed.

Kernel headers are an explicit opt-in (`--with-headers`, or an existing DKMS
installation), since nothing in the project needs them except out-of-tree
module builds.

The existing-system installer may additionally add the CachyOS repositories
through `scripts/lyona-cachyos`, which is x86_64 Arch only and always opt-in:
interactive runs require a direct confirmation, non-interactive runs require
`--enable-cachyos-repos` or `--cachyos-kernel`. It selects the repository set
matching the detected ISA level (`znver4`, `x86-64-v4`, `x86-64-v3`, or the
baseline repository), installs the CachyOS keyring and mirrorlists so every
later package is signature-checked, backs up `pacman.conf` before editing it,
and restores that backup if any step fails. Apart from XLibre's (below), it
must not enable any other third-party repository.

On x86_64 Arch, a new install's X server is XLibre (#599), and Xorg with a
proprietary NVIDIA driver; `lyona-x-server default` names it. The image's
summary, the installer's `--x-server xorg|xlibre` and `scripts/lyona-x-server`
choose either explicitly. When the installer's XLibre is only the default
and its repository or key cannot be set up, the install must fall back to
Xorg and say so, unless part of XLibre was installed, which it must keep and
say how to finish or undo; `--x-server xlibre` that fails stops the install.
The image falls back to Xorg whether XLibre was its default or chosen, since
its disk is already installed by then, and lists that on its closing screen.
Using XLibre adds
XLibre's `[xlibre-stable]` repository at the end of `pacman.conf`, after
backing it up. The signing key must be checked against its pinned full
fingerprint, in gpg's machine-readable listing, before it is locally signed.
A switch, in either direction, must replace every installed package of the
server's family in one `pacman -Syu` transaction: the server, its common
files, Xvfb, Xephyr, Xnest, the headers, and each `xf86-input-*` or
`xf86-video-*` driver with its `xlibre-input-*` or `xlibre-video-*`
counterpart. A package keeps its dependency status after the switch. A
driver with no counterpart must stop the switch before any package changes.
A transaction that fails before pacman removes anything must leave the
previous server. A switch that is refused or fails that way must remove the
repository section and the keys it added. The switch, `xlibre-meta`'s removal
included, must be recorded before it starts, written whole or not at all, so
that one cut off part-way can be finished or undone whole, dependency status
included (for packages the cut-off transaction installed too), by running the
switch again in either direction, which `status` points to. The record is
deleted only once that succeeds, and the repository and key stay for it. One
switch runs at a time. With a proprietary
NVIDIA driver installed, the switch to XLibre must be refused unless forced.
Switching back to Xorg must remove the repository section lyona wrote, and
only that one. It keeps the key, which stays trusted until the user deletes
it, and says how. Without an explicit choice, the installer and updates keep
the installed server, XLibre being installed when its server package is, and
the package map names that server's packages; only a system with no X server
gets the default. aarch64 stays on Xorg, since XLibre publishes no aarch64
packages.

The `linux-cachyos` kernel is a separate opt-in on top of that approval. When
it is installed, the installer must make it bootable through the bootloader
already in use -- regenerating the GRUB configuration or cloning the existing
systemd-boot entry -- and must report an unrecognized bootloader rather than
guessing at its configuration.

The installer must install the vendored GRUB menu themes under
`/usr/share/grub/themes/` and, on a machine that boots with GRUB, select the
default theme (`CyberRe`) unless the user opts out with `--skip-grub-theme`
or `DWM_INSTALL_GRUB_THEME=false`. Installing the theme files must not change
any boot behavior on its own.

Selecting a theme is a bootloader change and must therefore back up
`/etc/default/grub` before its first edit, report every key it rewrites,
comment out replaced assignments instead of deleting them, and regenerate the
GRUB configuration. It must set `GRUB_THEME`, clear a `GRUB_TERMINAL_OUTPUT`
that would disable the graphical terminal, and supply a `GRUB_GFXMODE` only
when the user has not chosen one. It must never change which entry boots, the
kernel command line, or the timeout. It also hides the top-level
`(EFI BootNext)` firmware entries GRUB 2.16 generates, with
`GRUB_DISABLE_BOOTNEXT=true` in a lyona drop-in under `/etc/default/grub.d/`.
It doesn't do this when the user has set that key, and
`lyona-grub-theme remove` deletes the drop-in (#239). It names the boot
entries "Lyona Linux" with `GRUB_DISTRIBUTOR="Lyona"` in a second drop-in,
`90-lyona-distributor.cfg` (#600), unless the user chose a
`GRUB_DISTRIBUTOR` other than Arch's default "Arch" in the defaults file or a
drop-in of their own, or any value in a drop-in read after lyona's; `remove`
deletes it too. A failed or part-way run leaves the regeneration pending, and
the next `apply` or `remove` regenerates. It never runs `grub-install`:
the image's installs register the removable path, which has no firmware boot
entry name.

Installs from the lyona image boot with GRUB (#235), so they get the theme. A
machine that does not boot with GRUB must be reported and left untouched, and a
failed theme step must not fail an otherwise successful install. The
selection must be reversible from the installed system through
`lyona-grub-theme remove`.

The archiso installer image separately enables `multilib` in its own
`pacman.conf`, which archinstall copies onto the installed system, and
requests the same repository through the generated archinstall configuration.
Its inclusion is validated as part of the reviewed archiso profile rather than
inferred from existing-system installer approval.

The archiso installer additionally configures the CachyOS repositories on the
live medium before `archinstall` runs: only the baseline (`x86-64`) repository,
which needs no CachyOS `pacman`, so the live medium is never partially upgraded
(#328). `pacstrap` fetches the base system as CachyOS baseline builds, and the
postinstall then moves the new system to its CPU's level with
`lyona-cachyos raise-level`, a full upgrade that downloads the base packages a
second time (about 340 MiB, under a minute on the VM); a baseline-level CPU
skips it, and a system left at baseline is raised later with
`sudo lyona-cachyos raise-level`. The installer has `archinstall` install
`linux-cachyos` as the only kernel (#246), without prompting. CPU microcode is `archinstall`'s own (on real hardware, with the base
system), no fallback initramfs is built, and `grub-mkconfig` runs once, after
every kernel, microcode and driver change. The
installed system must receive the CachyOS mirrorlists and keyring, because a
`pacman.conf` that includes a missing file does not parse at all. Both steps are non-fatal: an
unreachable CachyOS mirror leaves the install on the stock Arch repositories
rather than failing it: the stock Arch kernel is installed instead, and the
postinstall adds `linux-cachyos` as the default boot entry, with the stock
kernel kept as the fallback, only if the repositories work by then. Recovery
from an image install is from the install medium (`arch-chroot`), not a fallback
initramfs, and not a second kernel except in that case, where the retained stock
kernel is also a recovery option. On an existing system, an installed CachyOS kernel
never becomes the default boot entry. When
more than one kernel is installed, the NVIDIA driver must be the DKMS driver
with headers for every installed kernel.

A source-checkout update of an existing live installation must use the complete
supported install path. Updating only the `dwm` executable is not a supported
upgrade because it can leave installed helpers, session scripts, shipped
defaults and the managed Quickshell tree at a different repository revision.
When development is performed on a machine running lyona, the
repository-owned `scripts/dev-sync-install.sh` command must synchronize the
checkout to that machine's local live installation before the work is handed
off or considered complete. The command is idempotent and must enforce this
contract for every developer deployment. Every live update must:

1. Build the checked-out revision successfully before replacing installed
   files.
2. Install the system files (commands in `PREFIX/bin`, shared shell code and
   session scripts in `PREFIX/lib/lyona`, shipped defaults in
   `PREFIX/share/lyona`) and refresh the managed
   `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/` tree from that same
   revision while preserving the user-owned dwm TOML files. The system copy
   is the only runtime source (decision D-16); no per-user copy of the
   scripts or defaults is kept, and one left by an older install is removed.
3. Verify the installed binary, commands, libraries, session scripts, shipped
   defaults and managed Quickshell tree against the checkout instead of
   inferring freshness from a clean Git worktree.
4. Restart Quickshell through the managed control path and verify its process,
   IPC endpoints, and tray host when no full session restart is pending. If the
   running dwm executable was replaced, defer Quickshell activation to the
   required session restart so the tray host starts before tray clients, and
   distinguish installed state from active runtime state.
5. After a required session restart, verify that the new dwm executable is
   active and that the graphical-session and XDG autostart lifecycle starts
   tray clients for the new X11 session.

A release update (`lyona-update apply`) additionally builds the one program
that includes the user's `config.h` as an unprivileged identity, never as root
(#327); refuses a release older than the installed one on the routine
authorization and installs it only through a separate action whose prompt says
so, with the release's signature verified, after naming both versions in its
progress (#327, #334); and, when its system install stops part-way, reports
that as distinct from a refusal, names the backup it took first and points at
`lyona-update rollback`, with the failure's own reason as the recorded outcome
(#333).

### 5.6 Build System

The build must:

- Use a C99-capable compiler and `make`.
- Honor standard environment overrides including `CC`, `CFLAGS`, `CPPFLAGS`,
  `LDFLAGS`, `PREFIX`, and `DESTDIR`.
- Discover compiler and linker flags with `pkg-config` where available.
- Avoid mandatory `/usr/X11R6`, `/usr/lib`, or `/usr/lib64` assumptions.
- Produce a working `dwm` binary from a clean checkout.
- Support staged, unprivileged installation through `DESTDIR`.

Required native interfaces and libraries currently include:

- Xlib
- Xft and Fontconfig
- Xinerama
- Xrender
- Imlib2
- Xlib-XCB
- XCB and XCB RES
- freetype headers
- standard Linux/POSIX process and filesystem interfaces

### 5.7 Quickshell QML Development Tooling

Quickshell QML files are part of the maintained source tree. Systems used to
edit this project should provide both the stock Qt QML tools and a
Quickshell-aware language server:

- `qmllint` is the baseline syntax/static check for individual QML files.
- `qmlls` is the stock Qt QML language server and remains useful for generic
  Qt/QML projects.
- `qml-language-server` from `cushycush/qml-language-server` is the preferred
  editor language server for this repository because it understands Quickshell
  imports, singletons, types, snippets, and workspace QML components.

Arch provides the Qt tools through `qt6-declarative`. Helper binaries
may live outside the default `PATH`, such as `/usr/lib/qt6/bin`, and
`qmllint` may be named `qmllint-qt6`.

`qmllint` must be run with explicit Qt and Quickshell QML import roots. Without
those roots it can report false import failures for modules such as
`Quickshell`, even when the shell runs correctly. Typical roots are:

| Arch QML import roots |
| --- |
| `/usr/lib64/qt6/qml`, `/usr/lib/qt6/qml` |

Language-server environments should expose the same roots:

```sh
export QMLLS_BUILD_DIRS="/usr/lib64/qt6/qml:/usr/lib/qt6/qml"
export QML_IMPORT_PATH="$PWD/config/quickshell"
```

The repository wrapper resolves `qmllint-qt6`, `qmllint`, and the Arch Qt
binary paths, discovers the explicit Qt import roots, and creates the temporary
`qmldir` module map needed for local `qs.*` imports:

```sh
scripts/quickshell-qmllint --root config/quickshell
```

For Arch x86_64, install the pinned `qml-language-server` v1.7.0 Linux AMD64
asset only after verifying the repository-pinned SHA-256 checksum:

```sh
set -eu
asset=qml-language-server-v1.7.0-linux-amd64.zip
curl -fL --output "$asset" \
  "https://github.com/cushycush/qml-language-server/releases/download/v1.7.0/$asset"
printf '%s  %s\n' \
  ad6e88b0fffbe5ee03fc9f6502c0103aa047c02c4942c547715283443bf4e946 \
  "$asset" | sha256sum --check --strict
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unzip -q "$asset" -d "$tmp"
printf '%s  %s\n' \
  928bd00ddb14f00a66f18473c0a492ae7109ee45c02db8bf3f55966229bb863a \
  "$tmp/qml-language-server-v1.7.0-linux-amd64" | sha256sum --check --strict
install -Dm0755 "$tmp/qml-language-server-v1.7.0-linux-amd64" \
  "${HOME}/.local/bin/qml-language-server"
```

Do not substitute a newer release or a different platform asset without
updating and independently verifying the checksum committed here.

Editor configuration must prefer `qml-language-server` for this repository's
QML files. Zed users should install the QML extension for language registration,
create `.zed/settings.json` with
`{"lsp": {"qml": {"binary": {"path": "/home/USER/.local/bin/qml-language-server"}}}}`,
with your user name for `USER`: its path is the absolute local path of
`qml-language-server`; Zed requires an absolute `lsp.qml.binary.path`. The
active `.zed/settings.json` file is intentionally local-only because that path
differs by machine. Other LSP-capable editors should run `qml-language-server`
for `*.qml` files and use the repository root, `shell.qml`, or `.git` as the
workspace root marker.

Plain `qmllint` is not considered a complete Quickshell validation pass because
it does not understand every Quickshell-specific module shape. Runtime
validation still requires loading the managed shell with `quickshell --path`
and exercising the relevant IPC targets.

### 5.8 Dependency Mapping

The maintained Arch dependency map covers these capabilities:

| Capability | Arch package examples |
| --- | --- |
| Compiler and make | `gcc`, `make`, `pkgconf`, `base-devel` |
| Xlib development | `libx11` |
| Xft and fonts | `libxft`, `fontconfig`, `freetype2` |
| Xinerama | `libxinerama` |
| Xrender | `libxrender` |
| Imlib2 | `imlib2` |
| XCB | `libxcb`, `xcb-util` |

These are capability mappings, not immutable package lists. Availability must
be validated against the supported Arch release.

The AUR is limited to where it is needed (decision D-27). A package comes from
the official repositories, or the CachyOS repository where the image adds it,
whenever one of them can do the job. Each AUR use is listed in
`docs/AUR-PACKAGES.md`, pinned or otherwise bounded, reviewed, and allowed by
`make check-aur-policy`, which fails on any other. A new use needs a decision.

Runtime dependencies are classified as:

- Core: an X11 server/session, D-Bus session support, one usable terminal
  emulator, and the tools required by configured core keybindings. Every
  profile installs Ghostty (x86_64 only: Arch Linux ARM does not package it),
  kitty and xfce4-terminal, with `mesa-utils` for `glxinfo`, and
  `dwm-terminal` opens the best of them the GPU can run (#552); the
  supported-terminal fallback chain is kept for when none installed.
- Recommended desktop: Quickshell, Picom, Feh, Dex, a polkit agent,
  notification tools, audio controls, screenshot tooling, Nerd/emoji fonts,
  Flatpak with its GTK portal, `lyona-appimage` with `fuse2` and
  `squashfs-tools` for AppImages (Gear Lever from a user-scoped Flathub remote
  only with `--with-gearlever`), LibreWolf as the default
  browser (#595; Firefox on aarch64, where Arch Linux ARM has no
  `librewolf`, and on an x86_64 install whose default is still Firefox,
  which counts as another browser and is kept), GNOME Keyring (`gnome-keyring`) for secret storage, the Thunar
  file manager that Super+E opens, NetworkManager, enabled only when no
  other network manager is in use (on Arch Linux ARM, it replaces the root
  filesystem's stock systemd-networkd setup only with the user's approval: the
  installer's question, or `--switch-to-networkmanager`), BlueZ, with `bluetooth.service`
  enabled when the unit is installed and not masked, and CUPS, with
  `cups.socket`, `cups.path` and `avahi-daemon.service` enabled by the same
  rule and `mdns4_minimal`, after `files`, on the `hosts:` line of `/etc/nsswitch.conf`, so
  network printers are found (#620). While Avahi runs, a path unit restarts it
  when `/etc/hostname` changes, so it announces the current name (#623).
  `pam_gnome_keyring.so` ships in `gnome-keyring`, and a display manager whose PAM
  stack loads it (as Arch's `lightdm` does) unlocks the login keyring at a
  password login. A `startx` session has no such stack; its keyring stays locked
  until first use. Diagnostics and System Health report a missing keyring as a
  degraded desktop, and `lyona-update` warns about it without refusing.
  `cosign` checks the Sigstore signature of lyona's own releases: from
  `2026.10.0-beta.2` on, `lyona-update` refuses a release whose signature is
  missing or does not verify, and refuses to update without `cosign`
  (decision D-31).
- Optional: the tmux terminal workspace (installed with the terminals, opened
  only with `DWM_TMUX=1`), theme
  utilities, display-manager greeter customization, wallpapers, and
  hardware-specific helpers.

### 5.9 System Health Dashboard

The Control Center must open System Health as a separate Quickshell window
filling the selected X11 monitor below the panel, which stays visible (#231). The dashboard must remain
on-demand: opening or explicitly refreshing it starts a bounded snapshot, and
closing it stops active diagnostics. It must not add idle polling.

The snapshot must provide an overall state and categorized details for:

- Current-boot journal and kernel errors, with `journalctl` preferred and
  privileged `dmesg` used as a fallback.
- Failed system and user services, time synchronization, networking, printer
  discovery (#623), audio,
  and the lyona desktop session.
- Memory, pressure, load, swap, local filesystem capacity, inode use,
  read-only mounts, and available battery, thermal, and drive-health data.
- Required and optional lyona commands, libraries, configuration, the
  distribution package database, and a pacman lock (`/var/lib/pacman/db.lck`)
  left behind: one older than the current boot is stale and blocks every
  package operation; a newer one means a package manager is running (#467).

The dashboard must begin user-readable checks immediately and request a
privileged read-only scan, through the running polkit agent and the trusted
installed helper. It must never use a cached or `NOPASSWD` `sudo` session, which
would run privileged work without the user's authorization. Denied, cancelled, or unavailable authorization must produce a
clearly incomplete report rather than prevent the dashboard from opening.
Journal evidence must be bounded while retaining the total matching count.

Boot-journal and kernel-error rows with matching entries must provide Copy and
Export actions. Copy uses the X11 clipboard through `xclip`. Export writes the
displayed bounded evidence to a private, non-overwriting timestamped file in
the invoking user's home directory, using `boot$DATE.txt` or
`kernel-errors$DATE.txt` naming.

Repairs require an explicit confirmation. User repairs are limited to known
desktop and audio components plus launching the interactive dependency flow.
Failed user and system services are displayed as individual rows with Start,
Stop, Restart, Disable, and Enable actions. A service action is allowed only
while that exact `.service` unit is in the corresponding failed-unit set;
system actions require polkit authorization. Other privileged repairs are
limited to NetworkManager, Bluetooth, the detected systemd
time-synchronization provider, turning on printer discovery, and removing a
stale pacman lock. Turning on printer discovery (#623) takes no argument: it
enables `cups.socket`, `cups.path` and `avahi-daemon.service`, adds the mDNS
entry to `/etc/nsswitch.conf` as the installer does, only with `nss-mdns`
installed and a `hosts:` line the installer would edit, and does nothing when
CUPS or Avahi is masked. Removing the lock takes no argument, and the root side checks again that the lock is a regular
file at the fixed path, older than the current boot and held open by no
process before it removes that one file. Its detail also gives the manual
`sudo rm` and the `sudo pacman -Syu` to run afterwards. Filesystem repair,
cleanup, reboot, and unattended package changes are not allowed.
Only a root-owned, non-writable system installation of the health helper may
itself be executed, through `pkexec`; repository and XDG copies must never be
elevated. Without an installed helper, the privileged scan and the privileged
repairs are unavailable, and the report says so.

### 5.10 Desktop Settings Platform

The managed Quickshell layer must grow into one discoverable Settings
application. Settings fills the selected monitor below the panel, which stays
visible, matching System Health (#231; fullscreen until then, which put the
panel below it). Both open in front of the other windows, and step behind one
that is then opened, clicked or focused with a key, until they are chosen again
(#643); the pointer moving alone changes nothing, and the shell's own prompts
open over them. Appearance scrolling stays within vertical content bounds;
cursor changes update existing named X11 cursors and toolkit settings without
requiring a reboot. The application must use a hybrid integration model:

- Common desktop state and controls are presented through consistent
  Quickshell sections.
- Small project helpers may expose stable, machine-readable state and narrowly
  scoped user-session changes.
- Privileged or high-risk administration is performed only through allowlisted,
  installed helpers or delegated to trusted Arch tools.
- Providers and delegated administration tools target Arch Linux. Missing Arch
  capabilities must expose a clean unavailable or unsupported state rather
  than failing the entire application.

The Settings platform must distinguish:

1. Read-only state available without authorization.
2. User-session changes that affect only the invoking user.
3. Privileged system changes requiring explicit confirmation and narrow
   authorization.
4. Delegated operations opened in a trusted platform tool.
5. Unsupported capabilities with an actionable explanation.

QML must not construct arbitrary privileged commands. Elevated helpers must be
root-owned, non-writable by unprivileged users, validate every argument, expose
only documented operations, and remain safe when authorization is denied or
cancelled. Repository and XDG copies must never be elevated. What an elevated
helper runs as root is held to the same rules: the tool, and every library it
sources, root-owned and checked before it runs; root's own `HOME`; and nothing
read from the invoking user's files except through a copy made with the user's
own permissions. Code the user wrote (`config.h`) is compiled by a dedicated
system user of lyona's own (`lyona-build`, decision D-36), never by root and
never by a shared account such as `nobody`, which another process could already
be running as; the tools the helper runs as root (`make`, `cosign`, `setpriv`)
are fixed, checked paths; and a change that undoes a release (a downgrade) has
its own polkit action, worded as such, apart from the routine one (#327, #336).


Settings providers must prefer event-driven updates and stop unnecessary
watches and processes when their section closes. A failure in one provider
must not prevent other sections from opening. Risky changes must provide
preview, confirmation, rollback, or recovery behavior appropriate to their
impact.

The planned Settings surface covers:

- Displays, monitor profiles, and Xft display scaling. Placement uses
  numbered monitor cards and a proportional preview, with Left of, Right of,
  Above, and Below actions relative to another enabled monitor. Placement
  accounts for resolution and rotation, aligns the top or left edges, and
  retains the timed preview/rollback and coordinate-based profile formats.
  Choosing a placement edits the pending layout only.
- Automatic display layouts expose separate Docked and Undocked profiles,
  their saved geometry and modes, detected hardware, current applied matches,
  and default fallback. Optional autorandr integration remains unprivileged;
  edits do not apply live, saves require confirmation and backups, and the
  Undocked layout enables only the built-in screen. Profiles must not pin
  session-specific CRTC assignments. Existing system-wide Xorg persistence
  remains a separate advanced operation. Automatic layout controls are shown
  only when a system (laptop) battery is present; peripheral batteries such
  as a wireless mouse or keyboard don't count, and other display settings are
  unaffected either way.
- Keyboard, pointer, touchpad, and other supported input devices.
- NetworkManager connections, VPN entry points, and Bluetooth devices.
- PipeWire/WirePlumber-compatible audio devices and application streams.
- Power profiles, battery, idle, DPMS, suspend, lid, and lock behavior.
  Peripheral batteries (mice, keyboards, headsets and other devices UPower
  reports, never the system battery) are listed in Settings > Power and the
  Control Center only when present, read from UPower's device list on its
  signals, never by polling. A device that reports only a coarse level shows
  the word, not a percentage. A peripheral that falls below 15% (or to a Low
  or Critical level) while not charging raises one notification, not repeated
  until it has charged above it.
- Default applications, MIME handlers, and user-visible autostart entries.
- Themes, wallpaper, fonts, cursors, toolkit integration, notifications, and
  practical X11 accessibility controls. A notification with actions shows them
  as buttons (at most three, never the default action) and stays until one is
  pressed or it is closed; the history keeps only its text.
- Updates, software-source entry points, regional and time settings, user and
  printer entry points, system information, storage overview, diagnostics, and
  recovery guidance.

The panel shows an updates-available indicator: the pending system package
count (from `checkupdates`, which never takes pacman's lock), the pending
Flatpak updates for the system and user installations, and the lyona
release. It is hidden when there is nothing to install unless the user asks for
it. It checks a few minutes after login, at a user-set interval of 1 to 24 hours
(remote repositories have no change signal), when NetworkManager reports a
connection, and by hand from Settings only; one check runs at a time. A click
opens Settings > System, which remains the one place updates are run.

Settings > System can also run an update in the user's terminal, beside the
PackageKit preview: `yay -Syu` when `yay` is installed (so AUR packages update
too), otherwise `sudo pacman -Syu`, and `flatpak update` for each installation.
The tool's own plan and confirmation are shown, and nothing is confirmed for
the user. The reported result comes from the command's exit status; a terminal
closed early is reported as interrupted, never as success. The terminal tiles
unless the user chooses to float it, which uses a window class the shipped
`window-rules.toml` floats. An update never changes a rule in an existing user
rules file; it only adds, after a backup, the rules for the shell's own windows
and the terminal swallowing rules listed in `scripts/window-rules-additions` that
no rule of the user's names.
`lyona-update-float` is not among them.

`lyona-upgrade-all` (section 5.12, decision D-37), which replaced Topgrade
(D-28) in #569, is outside this contract, as Topgrade was (Sync Sprint 16
R16-52): a tool the user runs from a terminal, of their own accord, which
updates whatever it finds in each tool's own way. Settings neither runs it nor
counts what it would update, and the panel's indicator does not include it.

Advanced partitioning, unrestricted service control, firewall policy editing,
and similarly high-risk administration remain delegated unless a later
specification defines a narrow safe interface.

#### 5.10.1 Picom Appearance

Appearance provides a stable Compositor section backed by Picom configuration,
independent of process polling. Active and inactive window opacity are global
0-100 percent settings, saved on slider release (keyboard edits debounce for
250 ms). Theme application reapplies current values without storing them in
individual themes or overwriting them during theme rollback. Custom window
rules retain precedence over managed defaults.

The unprivileged `dwm-settings-picom` JSON protocol version 1 supplies `status`,
`watch`, `set-opacity ACTIVE INACTIVE REVISION`, `set-backend BACKEND REVISION`,
and `copy-config REVISION`. Mutations require the displayed source revision,
validate before publication, preserve unrelated libconfig source and include
files, back up changed files, and roll back failed activation. Missing
configuration shows 100 percent defaults and is created only on edit. Read-only
system configurations require an explicit user copy, including referenced
configuration files.

Picom is part of the lyona desktop (#244): the recommended and full profiles
install it, autostart starts it through `dwm-settings-picom`, and the dependency
checks report it missing as a required failure when Quickshell is installed
(optional in the core profile). When it is missing or cannot start, the session
continues, the overview keeps icon-and-title cards, and one notification says
so; it is never retried in a loop. The one exception is a Raspberry Pi 4 (V3D 4,
ARM64 project): there Picom makes the desktop unusable with either
backend it can run (#32). So under the Automatic policy, autostart's
`session-start` leaves it off at login, with no notification, and `status` says
why. A backend chosen in Settings, `PICOM_BACKEND`, a user configuration
outside the editor's subset, and `start` from Settings or the Control Center
still start it. Stopping it (`stop`, `toggle`, the Control
Center's `toggle-compositor`) remains a troubleshooting action that turns
window previews off until it starts again.

lyona ships a lean default configuration, `PREFIX/share/lyona/xdg/picom/picom.conf`
(no shadows, fading, blur or animations; every window opaque; no backend, so the
Automatic policy below applies). `dwm-settings-picom` puts its directory first in
`XDG_CONFIG_DIRS` for itself and every Picom it starts, unless it is already
listed, so it precedes the package's `/etc/xdg/picom.conf` while a user's own
configuration still wins. It is never edited in place: like any system
configuration, editing it requires a user copy.

`start`, `restart`, `reload`, `stop`, and `toggle` share user-and-display-scoped
session handling. Valid syntax outside the editor's supported subset remains
usable for session actions, with configuration parsing and backend policy
delegated to Picom while explicit session overrides remain respected.
Explicit `DWM_PICOM_CONFIG` and existing session `--config`
paths precede standard Picom XDG discovery, which searches the user's
configuration, then lyona's default, then the system's. `PICOM_BACKEND` overrides an
explicit config backend; absent both, Automatic uses active-renderer diagnostics
(GLX for accelerated Intel/AMD, XRender for NVIDIA, software, or unknown), with
one XRender retry if automatic GLX startup fails. EGL is an explicit experimental
choice. PCI passthrough devices do not determine the active renderer. NVIDIA
synchronization defaults respect explicit configuration. Stopped Picom stays
stopped during opacity edits or theme application. File watches end when
Settings closes; no recurring compositor-state poll is required.

A launch that Picom refuses because another compositor selection owner exists is
retried, up to three times, only when that owner releases the selection within
two seconds. The status probe (`picom --diagnostics`) claims the selection
briefly, so a Settings refresh can otherwise make a valid start fail; a real
second compositor keeps the selection and still fails immediately.

### 5.11 Arch Image Contract

Released Arch images are built from an archiso profile (`archiso/`) layered
onto the system `releng` profile, via `scripts/build-lyona-arch-iso.sh`.
The live medium embeds this repository, boots on UEFI and legacy BIOS (the
aarch64 medium, `--arch aarch64`, on UEFI only), and
auto-logs into a
root shell that automatically launches `lyona-install`
(`archiso/airootfs/root/lyona-install.sh`) — no command to type. It is a
short wizard drawn with `gum` (menus and prompts, the lyona banner redrawn
between steps): keyboard (applied to the console at once, so the passwords are
typed with it), Wi-Fi when there is no wired network, disk, btrfs or ext4 with
optional LUKS encryption, user, hostname, timezone (looked up online only after the user agrees, then confirmed),
package mirrors, and an NVIDIA driver choice when applicable, then a summary to
confirm, where any one answer can be changed, with no desktop-environment or
package picker. A failed `archinstall` offers Retry with the same answers. It generates an
`archinstall` JSON config and runs it fully unattended (`--silent`) — the
base install (disk partitioning, filesystem, GRUB, user account) is not
interactively menu-driven. GRUB boots both firmware types (#235): on UEFI it
is installed in the removable fallback path of an EFI system partition mounted
at `/boot`, which firmware that ignores boot entries still boots; on legacy BIOS
`archinstall` partitions the disk as MBR, with an ext4 `/boot`. `/boot` is
never encrypted, as GRUB reads the kernels from it. A `/root/.lyona-install-done` sentinel,
written once the base install succeeds, prevents a later tty1 relogin from
relaunching the wizard and re-wiping the disk. Once `archinstall` completes
to the target root, `lyona-install` automatically runs
`archiso/airootfs/root/lyona-postinstall.sh` to finish the lyona
install. Among its steps, it gives the new system the medium's Plymouth boot
splash, which on an encrypted disk asks for the passphrase: `plymouth`, its
initramfs hook before `encrypt`, and `splash` on the kernel command line through
a GRUB drop-in (`/etc/default/grub.d/90-lyona-splash.cfg`), never an edit of
`/etc/default/grub`. A failure there puts the hooks back and is reported, and
the system boots without the splash. The existing-system installer does not
add it. The postinstall script also remains runnable standalone against an
already-completed base install (e.g. a manually-run `archinstall`, for custom
partitioning). This differs from Anaconda/Kickstart in degree,
not automation: Arch has no first-party unattended installer service, so
this project generates and drives `archinstall`'s own non-interactive config
format itself rather than relying on an upstream automation contract.

There is one image for every GPU (decision D-17a). It must not include
NVIDIA-only packages or kernel arguments.

- **The NVIDIA choice:** on an NVIDIA GPU the current driver supports, the
  `lyona-install` wizard recommends the proprietary driver, with nouveau as the
  alternative. The standalone postinstall script installs it only with
  `LYONA_NVIDIA_DRIVER=1`.
- **What the driver brings:** it may install the documented NVIDIA driver
  packages, blacklist Nouveau, and configure NVIDIA DRM modesetting.
- **Older cards:** a Maxwell to Volta card gets the legacy 580xx driver, and a
  Kepler card the 470xx one (decision D-23). It comes from the CachyOS
  repository when the image added it, and is otherwise built from a pinned,
  reviewed AUR PKGBUILD as the new user (`docs/AUR-PACKAGES.md`, decision
  D-22). A card no packaged driver
  supports keeps nouveau, and the installer says so. The install must never end
  with no working driver.
- **Third-party repositories:** the image may enable the documented ones needed
  by the selected desktop package set. Choosing the lyona image is the user's
  consent to that policy.

Static archiso profile checks (package-map sync, script syntax) are necessary
but not sufficient. A released image must record its build host, archiso
version, architecture, firmware mode, GPU and driver path, package-resolution result,
completed base install and postinstall run, first boot, and hardware
limitations. As of this writing the archiso path is best-effort: the image has
been installed and booted in a QEMU/KVM virtual machine with UEFI firmware
(first on 2026-10-03), and with legacy BIOS firmware (qualified 2026-10-19),
and it has not been tested on real hardware — see `docs/RELEASING.md`.

### 5.12 lyona-upgrade-all

`lyona-upgrade-all` (decision D-37, #551) updates everything installed, one
step per tool. It is Lyona's own program in C++20 (`lyona-upgrade-all/`),
written under the clean-room rule in `CONTRIBUTING.md`: nobody reads
Topgrade's source, and each step names the tool documentation it was written
from. Since #569 it replaces Topgrade in the install (section 5.5 step 10).

- **Build and install:** `make` (`all`, and `all-root` for an update's root
  helper) builds it, one object per source, with up to one compiler run per
  CPU and per 700 MB of available memory (`UPGRADE_ALL_JOBS` sets the number;
  under `make -j`, make's own count). `install-system` installs it in
  `PREFIX/bin` with its man page, and its bash, zsh and fish completions
  (#594: `--gen-completion` prints bash, zsh, fish, elvish and PowerShell
  scripts; the bash, zsh and fish ones are written by the built tool into
  `DATADIR/bash-completion/completions`, `DATADIR/zsh/site-functions` and
  `DATADIR/fish/vendor_completions.d`; the live-install check compares them,
  an update backs them up, and `lyona-update-root` restores or removes them
  by those exact paths only, a link there too; a backup from a helper
  before #594, which lists them neither as kept nor as added, removes them,
  since no earlier release installed them); `uninstall` removes them all. The man page is
  compiled in as well, for `--gen-manpage`. It is in
  `INSTALL_COMMAND_NAMES`, so an update backs it up and a rollback restores it,
  but not in `INSTALL_COMMANDS`, the scripts installed from source.
- **Its headers:** `tomlplusplus` and `cli11` (header-only), the
  `build-upgrade-all` package group, not `build`: an installed `lyona-update`
  from before #569 requires `build` of the release it installs, and would
  stop. Without them `all` and `all-root` build and install everything else,
  and leave this tool out with a warning saying how to install them. An
  update installs them itself: once the update is confirmed, `lyona-update`
  asks `lyona-update-root install-build-packages` (its own polkit action,
  `com.lyona.update.packages`) to run `pacman -S --needed --noconfirm` for
  them, a list the helper names itself and never takes from the caller or
  the release, with no database refresh; then it builds the staged tree
  again, so it has the tool the root helper's build installs. This is the
  one package installation an update makes (an exception to S12-11, decided
  2026-12-10). Refused, or failing, the update goes on without the tool and
  names the packages in its outcome. The release that adds this installs
  them only from its own next update: an update runs the installed
  `lyona-update`, so the update to it still only warns. `make
  lyona-upgrade-all` needs them. `WITH_UPGRADE_ALL=no` leaves it out without
  a warning, for tests that build a release many times.

- **Steps:** `lyona`, then `system`, then `[commands]`, by default;
  `misc.first` and `misc.last` move steps. A step whose tool is not installed
  is skipped, with the reason under `--show-skipped`. `--list-steps` lists
  every Topgrade 18.0.0 step name with its state: available (with what it
  updates), planned or left out (it runs only on Windows, macOS,
  BSD or Debian; Topgrade 18 does not run it on Linux: `audit`, `tailscale`;
  the tool updates itself and has no command line for it: JetBrains
  Toolbox, Zed; the tool could not be identified: `sera`; or Topgrade 18
  deprecated it: `app_man`, `nix_helper`). An unknown name is an error.
- **`lyona`:** `lyona-update check --json`; `lyona-update apply` only when the
  state is `behind`. Before it downloads anything, the step prints the available
  and the installed version and asks (#641): `u` runs `apply --version VERSION
  --yes`, so the same update is not asked about twice; `s`, Enter alone or the end
  of the input skips it, which is no failure and which the summary always shows.
  `-y` runs `apply --yes` unasked. Without a terminal it is not applied, and the
  summary says that it is available. With `-n` the check runs and apply is
  only printed: `apply --dry-run` downloads and builds the release and touches
  the update status Settings reads, which a dry run must not do. `current`, `ahead` and
  `downgrade-offered` succeed without applying; `offline`, `unknown` and
  `unavailable` are skipped. The summary shows why.
- **`system`:** one tool per run: `linux.arch_package_manager`, else the
  first installed of `garuda-update`, `paru`, `yay`, `pikaur`, `pamac`,
  `trizen` and `aura`, else `sudo pacman -Syu`. A configured helper that is
  not installed fails the step. Settings > System uses `yay`, else `pacman`
  (D-26); this step deliberately differs, so that the user's own helper is
  used. Shelly (#594), autodetect's last choice (after `aura`, so an AUR
  helper wins; Topgrade 18 never autodetects it, but #594 asks for it):
  `shelly news` (only with `linux.show_arch_news`; not in a dry run, since
  whether it marks the news read is not documented),
  `shelly sync`, then `shelly upgrade all` with `linux.shelly_arguments`
  (`--no-confirm` with `-y`). paru's, yay's and Shelly's news check never
  stops the upgrade. Pi-hole is
  updated with `sudo pihole -up` when installed, and `pacdiff -o` lists files
  to merge.
- **`firmware` and `flatpak` (#598):** right after `system` (and
  `config_update`), before the toolchains, as Topgrade orders them: both may
  ask for a password through polkit, and run early they are not lost when
  the user quits at a later step's failure prompt.
- **Language toolchains (#564):** 50 steps (aqua to zvm, `--list-steps`),
  after `system`, by name. Each runs the tool's own update commands, read from
  its documentation, in the user's home folder (so a project folder the run
  starts in, with its `mise.toml` or `packageManager` pin, does not steer
  them), and is skipped when the tool is not installed.
  - A tool updates itself only when the user can write the folder it is in
    and no package owns the file (`pacman -Qqo`), so one from pacman or the
    AUR is left to `system` even when run as root or from a group-writable
    folder such as `/opt`, while what it manages is still updated. Steps with
    a check of their own (Poetry: its installer's folder; pyenv: a git
    checkout) use that instead, and `python.poetry_force_self_update = true`
    runs `poetry self update` without any check, by the user's choice. mise and pixi are also asked (`mise
    doctor --json`'s `self_update_available`; `pixi --help` listing
    `self-update`), and a refusal from uv (not its standalone install) or pnpm
    (run by Corepack) is a note, not a failure.
  - The one exception is `tlmgr`, off unless `linux.enable_tlmgr = true`: in a
    folder the user cannot write it runs `sudo tlmgr update --self --all`.
  - npm's global packages are updated only when its global folder is the
    user's, or with `npm.use_sudo` (then `sudo npm update -g --prefix` the
    folder found); pip only in a virtual environment or outside a
    system-managed Python (PEP 668); `pip_review`, `pip_review_local` and
    `pipupgrade` only when switched on.
  - flutter: `upgrade`, `--force` with `flutter.force` (it discards local
    changes in Flutter's checkout). zigup: `zigup.install_dir` and
    `zigup.path_link` (`~` expanded) as `--install-dir` and `--path-link`
    before `fetch` (#594).
  - Their Topgrade keys are type-checked when the configuration loads.
- **Editors and IDEs (#565):** 30 steps after the toolchains, by name, in the
  home folder, each skipped when its tool is not installed. VS Code, its
  Insiders build, VSCodium (and Insiders), Cursor, Windsurf and Antigravity:
  `--update-extensions` (with `vscode.profile` as `--profile`), only when the
  editor's `--help` lists it. With `vscode.cleanup_obsolete_extensions`
  (#594), after a successful update, the extension folders the editor's own
  `extensions/.obsolete` marks are removed (only plain names, and only
  folders or links; the file itself is left for the editor), in its data
  folder: ~/.vscode, ~/.vscode-insiders, ~/.vscode-oss, ~/.vscodium-insiders,
  ~/.cursor, ~/.windsurf, ~/.antigravity or ~/.antigravity-ide. JetBrains IDEs and Android Studio: `<ide>
  update`, which updates their plugins, not the IDE. Helix: `--grammar fetch`
  and `build`, on `hx` or `helix`, whichever prints `helix VERSION`; HelixDB:
  `helix update` when `helix --version` is its "Helix CLI" and it is not a
  system file. `aqua` is told apart from JetBrains Aqua by its `--help`
  (`update-aqua`). Emacs: Doom's `doom upgrade` (which asks first; `--aot` with `doom.aot`; its
  `--force` would discard local changes, so it is never passed), else `package-upgrade-all`
  in batch with the user's init file. Vim (`~/.vimrc`) and Neovim
  (`init.lua`/`init.vim`): whichever of vim-plug (`vim.force_plug_update` for
  `PlugUpdate!`), Vundle, NeoBundle, dein, minpac, lazy.nvim, packer and
  vim.pack (`vim.vim_pack_prune` removes inactive packages first) the
  configuration loads; also The Ultimate vimrc and voom. Kakoune with
  plug.kak (#573: `plug-update` in a headless session that ends only when
  every plugin in plug.kak's `*plug*` buffer has a final status; an `Error`
  there fails the step, with the lines in its reason), micro's plugins, and
  Atom's apm (archived, 2022). JetBrains Toolbox and Zed are left out.
- **`config_update` (#565):** after `system`, `pacdiff --sudo` merges
  `.pacnew` and `.pacsave` files, only when `pacdiff -o` lists some, in a
  terminal, and with pacdiff's diff program (`DIFFPROG`, else `vim -d`, or
  `nvim -d` with `EDITOR=nvim`).
- **Containers, VMs and other package managers (#566):** 27 steps after the
  editors, by name, in the home folder, each skipped when its tool is not
  installed.
  - Package managers: each runs its own update commands (Flatpak, which
    runs after `system`: `--user` then `--system`, with sudo only with
    `flatpak.use_sudo`, else polkit; `sudo snap refresh` when snapd runs; Homebrew formulae with
    `brew.autoremove` and `brew.fetch_head`; AM or AppMan; Guix, LURE, soar,
    stew, zerobrew and others; Guix upgrades with the guix `guix pull` just
    installed). cpak and soar update themselves only from a
    folder of the user's (as the toolchains). pkgfile is off unless
    `pkgfile.enable`; pacdef (archived) runs `pacdef package sync`, 1.0 and
    later.
  - Nix: `nix profile upgrade --all` for a `nix profile` profile, else
    `nix-channel --update` and `nix-env --upgrade` (`linux.nix_env_arguments`).
    Nix itself, as `nix upgrade-nix` allows: only when the profile nix-env
    is found in is nix-env's (`manifest.nix`, not `nix profile`'s
    `manifest.json`), with sudo and `--profile` for the multi-user install in
    `/nix/var/nix/profiles/default`; pacman's /usr/bin/nix is `system`'s. Home Manager:
    `nh home switch` when nh is installed (`misc.nix_handler`), else
    `home-manager switch` with `linux.home_manager_arguments`; those are
    home-manager's, so with `autodetect` they pick it over nh.
  - Containers and VMs: every tagged Docker (or `containers.runtime`) image is
    pulled again for its own platform (with Docker's variant, not when
    `docker` is Podman), each name and platform once, except
    `containers.ignored_containers`. An image no registry has (built or
    loaded here; Docker's containerd store gives those a digest too, so it
    is told by the pull's own "pull access denied", "repository does not
    exist", "manifest unknown" or "access to the resource is denied") is left
    as it is with a note (#596); an outright login error ("unauthorized",
    "authentication required") never is, on Docker Hub either. The image's
    own name is taken out of the error before these words are looked for. Those denials read the same for a missing
    or lapsed login, so they count only for a Docker Hub name (no registry
    host, or docker.io; a first part with a dot or colon, or localhost, is a
    host); from a named registry only "manifest unknown" without a denial is
    a note, and a refused pull fails, with `<runtime> login HOST`. Any other
    failed pull fails the step after every image has been tried, and then
    nothing is pruned;
    `containers.system_prune` and `containers.use_sudo`. distrobox: `distrobox
    upgrade --all` (or `distrobox.containers`, `--root` with
    `distrobox.use_root`). Toolbx: in each container, the host's
    lyona-upgrade-all (through /run/host) with `--only system`, which only
    supports Arch containers. Vagrant: in each `vagrant.directories` project,
    each created machine runs lyona-upgrade-all over `vagrant ssh` when it
    has it (started first and halted after, also after a failed `vagrant up`,
    or suspended when it was saved or with `vagrant.always_suspend`, unless
    `vagrant.power_on = false`); then outdated boxes are updated and old ones
    pruned (`vagrant box prune` asks before removing a version
    in use; `--force` is never passed). `sudo waydroid upgrade` once Waydroid is set up;
    `colima update` (a stopped VM is a note).
  - `LYONA_UPGRADE_ALL_TEST_ROOT`, for the tests only, puts the fixed system
    paths these check (/run/snapd.socket, /var/lib/waydroid, /nix) under a
    test folder.
- **Shells, plugins, dotfiles and CLI extensions (#567):** 27 steps after
  the containers, by name, in the home folder, each skipped when its tool is
  not installed or has nothing to update.
  - Git: `git_repos` pulls (`git pull --ff-only --recurse-submodules`, then
    `git.arguments`; without `--ff-only` when they choose another way to
    reconcile, such as `--rebase`; later options win and abbreviations
    count) each repository with a remote in
    `${XDG_CONFIG_HOME:-~/.config}/{i3,fish,openbox,bspwm,sway}` (only an
    absolute `XDG_CONFIG_HOME` counts; unless `git.pull_predefined =
    false` or `--disable-predefined-git-repos`) and in `git.repos` (globs, `~`), each once, one after another
    (`git.max_concurrency` is accepted, not used).
    One failing does not stop the rest, nor does a repository git will not
    trust or whose remotes cannot be listed; each fails the step, named.
    Folders that are no repository, and bare ones, are passed by (git's
    messages are read in the C locale).
    `git.fetch_only` fetches instead (with `git.arguments`); with
    `git.fallback_to_fetch_default`, a repository off its default branch
    fetches that branch into its local ref (full refs, fast-forward only,
    without `git.arguments`, which are pull options) instead of pulling; when
    the remote's default branch is not known locally it is pulled, with a
    note to run `git remote set-head`.
  - Shell plugins (`shell`): when there is a .zshrc (in `ZDOTDIR`, also as
    .zshenv sets it), one interactive zsh says
    whether antidote is loaded and where zim and Oh My Zsh are; then zr,
    antidote, Antigen, zgenom, zplug, zinit, zi and zim update in an
    interactive zsh, and Oh My Zsh with `$ZSH/tools/upgrade.sh`. Also
    packer.nu, antibody, Oh My Bash (`tools/upgrade.sh`), Bash-it (`bash-it update
    BRANCH` in an interactive bash, `misc.bashit_branch`, default `stable`,
    passed as an argument, never as code; `--silent` with `-y`), and in fish: fisher, Oh My Fish,
    fish-plug and plug.fish, fundle, and `fish_update_completions` whenever
    fish is installed. Each manager is a part of its own: one failing, or a
    shell that cannot run, does not stop the rest. A dry run starts no shell
    (their startup files are the user's code): it goes by files only and
    says what it could not check (ZDOTDIR from .zshenv, antidote, fish's
    folders, fisher).
  - Dotfiles: `chezmoi update` with a source folder
    (`chezmoi.exclude_encrypted` adds `--exclude=encrypted`), `yadm pull`
    with a repository, `rcup -v`, `mr --directory ~ update` with
    ~/.mrconfig, `pearl update` (`--no-confirm` with `-y`).
  - Plugins and extensions: sheldon (`lock --update` with a plugins.toml,
    `sheldon.quiet`, `sheldon.verbose`), tpm (`update_plugins all`, in tmux's
    `TMUX_PLUGIN_MANAGER_PATH` when tmux.conf sets it, not asked in a dry
    run; else under $XDG_CONFIG_HOME/tmux when tmux.conf is there, else
    ~/.tmux), tpack, `ya pkg upgrade`,
    `gh extension upgrade --all` when some are installed, `gh skill update
    --all` when gh has it, `kubectl-krew upgrade`, `helm repo update` (no
    repositories is a note), `hyprpm update`, `dms plugins update --all`
    when dms has `--all`, `cinnamon-spice-updater --update-all`, and GNOME
    Shell's CheckForUpdates over D-Bus in a GNOME session whose bus has the
    extensions service. PowerShell: `Update-Module`, with `-Confirm:$false
    -AcceptLicense` for `-y` (never `-Force`, which reinstalls).
  - Others: `fossil all sync`, `getnf -U`, `tldr --update`, `sudo maza
    update`. Atuin (`atuin update`, or the older `atuin-update`; a
    package's atuin is a note), gcloud (`components update`, `--quiet` with
    `-y`) and Spicetify (`upgrade`) update only from a folder of the user's.
- **The rest (#568):** 27 steps after those, by name, in the home folder,
  each skipped when its tool is not installed or has nothing to update.
  - Remote hosts (`remotes`): for each host in `misc.remote_topgrades`
    (only those matching `--remote-host-limit`, a regular expression), `ssh
    [misc.ssh_arguments] -t -- HOST '$SHELL -lc '<program>''`, the program
    being `misc.remote_topgrade_path` (default `lyona-upgrade-all`), a
    command line run in the host's login shell, flags and all: `-y` is not
    passed on (write `"lyona-upgrade-all -y"` for that). A lyona-upgrade-all
    there gets `--disable remotes`, so hosts that list each other cannot
    loop. One host failing does not stop the rest; a dry run only shows the
    ssh lines.
  - As root, the tool's own update: `certbot renew`, `freshclam` (it drops
    to the clamav user), `cscli hub update` then `hub upgrade`, `adless
    update` (it rewrites /etc/hosts; `--config-file` names the user's
    configuration when there is one), `auto-cpufreq --update` (only the
    installer's copy, in /opt/auto-cpufreq), `lucid update`, and `needrestart
    -r l`, which lists what needs a restart and restarts nothing (a restart
    could end the desktop session).
  - Firmware: `fwupdmgr refresh`, then `get-updates`, or with
    `firmware.upgrade` `update` (`-y` with `-y`); exit status 2 (nothing to
    do) is not a failure. Lensfun: `lensfun-update-data` (exit 1 saying no
    newer database is a note, any other failure fails; `lensfun.use_sudo`
    updates the system's). With `mandb.enable`: `sudo mandb`, then `mandb
    --user-db`. With cleanup (`-c`): `pre-commit gc`.
  - AI tools: Claude Code (`update`), Codex (`update`), Antigravity
    (`agy update`), Hermes Agent (`update`), OpenCode (`upgrade`) and Lerd
    (`update`, which asks) update only from a folder of the user's; Cursor
    Agent (`update`) only from ~/.local/bin, where its installer links it;
    Pi (only when `pi update --help` has `--extensions`): `pi update --all`,
    or `--extensions` for a package's Pi. Claude Code plugins: `plugin
    marketplace update`, then `plugin update <id> --scope user` for each of
    the user's plugins from a configured marketplace (`plugin marketplace
    list`), one failing not stopping the rest
    (never `--yes`, which would accept a changed install command). Ollama:
    `ollama pull` for each model `ollama list` shows. When no server answers
    (#597) and `OLLAMA_HOST` is unset or local (`localhost`, or an address
    `inet_pton` reads as loopback or wildcard: 127.0.0.0/8, `::1`,
    `0.0.0.0`, `::`, also IPv4-mapped; a name is another machine), a real
    run starts `ollama
    serve` for the step (its own process group, stopped with SIGTERM, then
    SIGKILL, when the step ends) and waits up to 30 s in all for `ollama
    list` (each call gets only the time left; one still running then is
    killed); a
    dry run, a server on another host, or one that does not start, skips. Skills: with a global
    lock ($XDG_STATE_HOME/skills/.skill-lock.json, else
    ~/.agents/.skill-lock.json), `skills update -g`, through `npx --yes`,
    `pnpx`, `bunx` or `yarn dlx` (`skills.package_manager`) when skills is not
    installed, which fetch a pinned skills release (`skills.version`, a
    version number; never the latest, #581).
  - Others: ProtonPlus (`update all`, native or its Flatpak, only when
    `--help` lists it), `protonup` (`--yes` with `-y`), `jetpack global
    update`, rtcl's `rupdate`.
- **`self_update`:** always skipped: `lyona-upgrade-all` is part of Lyona
  (#569), so the `lyona` step's update builds and installs it.
- **Configuration:** `${XDG_CONFIG_HOME:-~/.config}/lyona/upgrade-all.toml`,
  after `upgrade-all.d/*.toml` and `[include]` paths, with Topgrade's table
  and key names; keys it does not read are ignored, and a wrong type or a
  syntax error names the file and stops the run (exit 2). On the first run in
  a terminal, without that file but with Topgrade's
  `${XDG_CONFIG_HOME:-~/.config}/topgrade.toml`, it asks once whether to
  import it, writes the file (mode 0600, and only if none appeared meanwhile)
  whatever the answer, and never changes Topgrade's file; relative
  `[include]` paths are made absolute. A file or folder that cannot be read
  stops the run (exit 2) rather than running without the user's settings.
- **Running:** commands run with the terminal as theirs; `sudo` (or
  `misc.sudo_command`) only where a tool needs root, never when already root.
  Run as root it warns and asks first unless `misc.allow_root` or
  `--allow-root`. After a
  failure it asks to retry, open a shell, continue or quit (not with
  `--no-ask-retry`, or with no terminal); `--auto-retry` retries first.
  Ctrl-C stops the command, then it asks whether to retry, continue or stop;
  with no terminal it stops. `-k` (#594) ends with Topgrade's choice of
  (R)eboot, (P)oweroff (`systemctl`), (S)hell (`$SHELL`, then the choice
  again) or (Q)uit, one key in raw mode, other keys ignored; it acts even
  after `-n`. `--log-filter` and `misc.log_filters` are read only for their
  level (debug is `-v`, trace `-vv`). Exit status: 0, 1 when a step failed (not one in
  `misc.ignore_failures`), 2 for a bad flag or configuration, 130 when stopped.
- **Tests:** `tests/test-lyona-upgrade-all.sh` and one file per phase
  (`tests/test-lyona-upgrade-all-toolchains.sh`,
  `tests/test-lyona-upgrade-all-editors.sh`,
  `tests/test-lyona-upgrade-all-packages.sh`), all under
  `make check-lyona-upgrade-all`, run it against fake tools on `PATH`; the step names are pinned in
  `tests/fixtures/topgrade-18.0.0-steps.txt`, and when `topgrade` is installed
  every step it lists must be in `--list-steps`. Tests are not installed.

## 6. Filesystem and Installation Contract

Default system installation locations (`PREFIX` is `/usr/local` by default):

```text
${PREFIX}/bin/dwm and the commands
${PREFIX}/libexec/lyona/          privileged helpers
${PREFIX}/lib/lyona/              shared code, session scripts, helper programs
${PREFIX}/share/lyona/config/     the shipped default TOML files
${MANPREFIX}/man1/dwm.1           MANPREFIX: ${PREFIX}/share/man
${DATADIR}/icons, themes, ...     DATADIR: /usr/share for PREFIX /usr and
                                  /usr/local, else ${PREFIX}/share
${XSESSIONSDIR}/dwm.desktop       XSESSIONSDIR: /usr/share/xsessions
/etc/lyona-release                the system install record
```

`make install-system` writes `/etc/lyona-release` last, as a record of the
install: `LYONA_VERSION`, `LYONA_COMMIT`, `LYONA_SOURCE`, `LYONA_INSTALL_DATE`
and the layout, `LYONA_PREFIX`, `LYONA_MANPREFIX`, `LYONA_DATADIR` and
`LYONA_XSESSIONSDIR`. It is read as data, never sourced. `lyona-update` and its
privileged helper `lyona-update-root` both take the layout from it, so an update
installs, backs up, verifies and restores where the system was installed; a
record without the layout fields (before `2026.10.0-beta.6`) falls back to the
defaults above.

**The release-tree contract.** An update is installed by the helper already on
the system, which reads the new release's tree through its Makefile. These names
are therefore frozen: a release may add to them, never rename or drop them
(#337). Targets: `all-root` (every program and object that never includes
`config.h`, built as root), `dwm` (the one that does, built as `lyona-build`),
`clean` and `install-system`. Variables, read with `make --eval`:
`INSTALL_COMMAND_NAMES`, `THUMB`, `PRIVILEGED_HELPERS`, `CAPITAINE_DARK_THEME`,
`CAPITAINE_LIGHT_THEME`, `POLKIT_ACTIONS`, `GTK_THEME_IDS` (the palettes of
`config/themes.toml`, one GTK theme each) and `RETIRED_COMMAND_NAMES` (the
commands `install-system` removes, which the helper backs up when installed so
a rollback restores them; it may be empty, #569) and `SYSTEM_FILES` (the single
files and folders `install-system` puts outside its lists and outside `PREFIX`'s
own lyona folders; `uninstall` removes them). From `SYSTEM_FILES` and the paths of `config/shipped-files`
the helper takes only names of lyona's own in the folders it knows
(`managed_system_file`, `shipped_system_file`); a new kind of place has to be
added there one release before it is used. Only `dwm.c` includes `config.h`.
The record's layout fields above are part of the same contract.

The installed `lyona-update` and its library, `lyona-install-verify.sh`, read
the new tree too, as the user (#627), and what they read is frozen the same way.
Targets: `all` (with `WITH_UPGRADE_ALL=no`), `clean` and `install-user`.
Variables: `INSTALL_COMMANDS`, `INSTALL_LIBS`, `INSTALL_PYTHON`,
`INSTALL_SESSION_SCRIPTS`, `INSTALL_DEFAULTS`, `PRIVILEGED_HELPERS` and
`SYSTEM_FILES`: one of these that is missing after an update is reported, so each
is always installed, but for those of `lyona-upgrade-all`, which is not always
built. Files:
`config.mk` (`VERSION`), `config.def.h`, `dwm.1`, `dwm.desktop`,
`config/themes.toml`, `config/quickshell/`, `assets/cursors/`,
`scripts/dwm-packages.sh` and its groups, `scripts/configure-build.sh`,
`scripts/lyona-gtk-theme`, `lyona-upgrade-all/lyona-upgrade-all.1`, and the built
`dwm`, `lyona-toml` and `dwm-xwatch`. A file that `install-system` installs
from one of the paths in `prepare_expected_extras` keeps going to the same
place while it is at that path: to install it elsewhere, move the source too.

`tests/test-update-root-contract.sh` runs the previous release's reads against
the current tree. `tests/test-installed-files-covered.sh` and
`tests/test-lyona-update-root-backups.sh` fail when a file that
`install-system` installs is not checked after an update, or not rolled back.

An update also refreshes the LightDM greeter, boot splash and Raspberry Pi boot
files that are installed (#627). `config/shipped-files` lists the checksum of
every version lyona has shipped; only a file that matches is replaced, or put
back by a rollback, so one the user changed is kept. A change to one of these
files adds its new line there and never removes an old one.

Default user locations:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/lyona/
${XDG_DATA_HOME:-$HOME/.local/share}/lyona/
```

System paths must be overridable for packaging and staged installs. User data
must not be written during a package build using `DESTDIR`.

User-scoped installation runs as the target user. Any default XDG parent
directory created by the Arch image or installer must be owned by that user
and their primary group. Existing XDG parent permissions must be preserved,
and installation must not recursively change ownership outside project-managed
directories.

Uninstall must remove only files owned by this project. It must preserve user
configuration and unrelated application configuration by default.

## 7. User Experience Requirements

- The default session must remain usable when optional visual components fail.
- Common desktop settings must be discoverable from one Settings application;
  unsupported sections must not make the rest of Settings unusable.
- System changes must show pending state, success, failure, and recovery
  guidance rather than relying on silent background commands.
- Error messages must identify the missing command, library, package
  capability, or file and provide the next action.
- The default terminal binding must launch `dwm-terminal`, which opens the
  terminal the user chose (`DWM_TERMINAL`, or the hotkeys.toml `terminal`
  variable when it names one) or else the best one the GPU can run: Ghostty
  with OpenGL 4.3, kitty with OpenGL 3.3, xfce4-terminal otherwise (#552).
  The OpenGL version comes from `glxinfo -B`, with a software renderer counted
  as none, and is cached per GPU, driver, kernel and GL library, so a GPU or
  driver change clears it; `DWM_TERMINAL_GL=MAJOR.MINOR` overrides it.
- `dwm-terminal -e command` must run the command with each terminal's own
  option (kitty takes it directly, xfce4-terminal with `-x`), so delegated
  commands keep their execution contract.
- A plain `dwm-terminal` launch must open the terminal directly unless the user
  enables tmux with `DWM_TMUX=1`; explicit commands never open in tmux.
- Font aliases must accommodate common Meslo Nerd Font naming differences.
- Multi-monitor setup must expose EWMH tags correctly to Quickshell and EWMH
  inspection tools.
- Each Quickshell panel must show only the tags owned by its monitor, using the
  `_DWM_MONITOR_DESKTOPS` root property to match screen geometry with dwm's
  logical monitor order and current tag, and mark the tags that have windows
  (#474). Which tags a monitor owns comes from dwm's `_DWM_MONITOR_TAGMASKS`
  (#583); the shell works it out with dwm's rule only for a dwm that does not
  publish it.
- With two or more keyboard layouts, the panel shows the active one and a click
  switches to the next (#470); its panel widget switch hides it. The clock
  shows seconds only when the user turns that on (#472), and only then updates
  every second.
- Defaults should work at 1080p and remain usable at lower and higher
  resolutions.
- Installation output must be readable in both interactive terminals and logs.

## 8. Security and Safety Requirements

- Do not execute remote scripts through a shell as part of the required
  installation path.
- Do not download or execute unverified binaries.
- Third-party executable installers must run as the target user in an isolated
  staging directory. Both the reviewed installer and resulting binary must
  match repository-pinned checksums before the binary is installed.
- Do not run user configuration or desktop helpers as root.
- Quote paths and arguments that may contain whitespace.
- Prevent command injection through distribution metadata, configuration
  values, filenames, and environment variables.
- Avoid broad recursive ownership or permission changes outside project-owned
  directories.
- Preserve existing user files or create explicit backups before replacement.
- Keep the Quickshell Settings frontend unprivileged.
- Require explicit confirmation for privileged or destructive settings.
- Use polkit or an equivalently narrow authorization mechanism rather than
  broad passwordless sudo access for desktop settings.
- Continue showing readable state when authorization is denied, cancelled, or
  unavailable.

## 9. Validation and Acceptance Criteria

A release is Arch-ready only when all of the following pass. A Arch Linux desktop
image additionally requires the image checks below.

Automated validation must run through `scripts/run-tests`, which creates a
unique workspace under `${DWM_TEST_TMP_ROOT:-$HOME/tmp}` and removes that exact
workspace on success, failure, or interruption.

### 9.1 Static Validation

- Clean C build with warnings enabled.
- Shell syntax checks for every changed shell script.
- ShellCheck and shfmt checks, with documented justified exceptions.
- No generated build artifacts unintentionally included in the change.

### 9.2 Arch Validation

On the supported Arch release:

- Distribution detection accepts Arch Linux and rejects non-Arch systems before
  mutation.
- Required package mapping resolves to installable packages.
- A clean checkout builds successfully.
- `make install DESTDIR=<staging-dir>` installs the expected system files
  without writing to the test user's home.
- The real installer preserves pre-existing user configuration.
- Dependency checks report both missing and satisfied capabilities correctly.

### 9.3 Runtime Validation

In a real or nested X11 session:

- dwm starts and can launch a terminal.
- The default terminal binding opens the terminal `dwm-terminal` chooses for
  the GPU (Ghostty, kitty or xfce4-terminal). With `DWM_TMUX=1`, a plain
  `dwm-terminal` command opens tmux inside it; explicit `dwm-terminal -e`
  commands still bypass tmux.
- Tiling, floating, tags, focus, and close-window actions work.
- Runtime TOML configuration loads and reloads.
- A display-manager session and `startx` path both launch.
- Missing optional desktop processes do not terminate the session.
- EWMH integration works with Quickshell or an equivalent inspection tool.
- Each active monitor has one managed Quickshell panel.
- With the launcher closed, the managed Quickshell process remains near idle
  in a short CPU sample, and no second Quickshell-based shell provider is
  running in the same session.
- A source-checkout update of a live installation leaves the installed binary,
  commands and managed Quickshell tree at the same revision.
  After any required dwm session restart, the new executable is active and XDG
  autostart tray clients register with the managed Quickshell tray host.
- Multi-monitor behavior is tested where suitable hardware or nested displays
  are available.
- The default screenshot-to-clipboard binding invokes the managed helper, and
  its completed capture is advertised as `image/png` by an `xclip` clipboard
  owner. Active-monitor and saved-region captures produce non-empty JPEG files
  through `maim`.
- Recommended and full installs open an AppImage with `lyona-appimage`: the
  first open asks (Add and run, Add only, Cancel), Cancel leaves the file where
  it was, and an added one appears in the application launcher with its own
  name and icon and starts, without Gear Lever or a Flatpak runtime. With `--with-gearlever`, Gear Lever
  is in the launcher and opens a visible window in the supported X11 session.
- Every install has `lyona-upgrade-all` and its man page, and
  `lyona-upgrade-all --version` runs. Nothing installs `topgrade-bin`. An
  update of an install without `tomlplusplus` and `cli11` installs them after
  its confirmation, on their own prompt, and installs `lyona-upgrade-all`;
  refused, it completes without it, and says how to install them.

### 9.4 Arch Image Validation

- `archiso/packages.x86_64` stays in sync with the `arch:iso` package map
  (and the aarch64 medium's `archiso-aarch64/packages.aarch64`
  with the same map on `aarch64`),
  what the live medium itself runs on top of `releng`; the desktop packages are
  not on the image, as the new system downloads every package it installs. The
  postinstall script and ISO builder pass their structural checks
  (`make check-archiso`).
- The ISO builder embeds the checkout and postinstall script without dropping
  the upstream `releng` boot behavior.
- The build host's `archiso` package version and the resulting image checksum
  are recorded.
- The image completes a base Arch install and the postinstall script in a VM,
  reboots, reaches LightDM and a usable dwm session, and starts the managed
  Quickshell shell.
- The NVIDIA driver path is not described as hardware-verified unless tested on
  representative NVIDIA hardware.
- The validation record states firmware mode, architecture, GPU and driver
  path, Arch release, and any untested paths.

## 10. Current Gap

The existing desktop provides dwm, a managed Quickshell panel and launcher,
notifications, quick controls, power actions, network and Bluetooth surfaces,
display helpers, a system-health dashboard, and the unified Settings platform.
Settings includes the completed Phase 2 display and input mutation surface,
Phase 3 NetworkManager, BlueZ, PipeWire, and media workflows, Phase 4 power,
session-action, default-application, MIME, and XDG autostart workflows, Phase 5
personalization and accessibility, and Phase 6 system management. Phase 7, Arch
image and release qualification, is active: sequenced in
`docs/roadmap/ROADMAP.md` and defined in `docs/roadmap/TASKS.md`.

The installer contains an Arch Linux-only package map and rejects other
systems. The build uses `pkg-config`, supports staged installation with
`DESTDIR`, and avoids writing user configuration during package builds. The
archiso-based image (see `docs/RELEASING.md`) is the current documented image
base, while real image and hardware validation must continue to be recorded
per release.

Arch Linux is the only supported and tested distribution.

## 11. Definition of Done

A roadmap feature is complete when:

- Its behavior meets the active roadmap phase and task acceptance criteria.
- Arch Linux behavior is implemented and runtime validated, or the change is
  explicitly scoped as preparatory work.
- Installation attempts without `ID=arch`, or `ID=archarm` on aarch64, fail
  clearly before making changes.
- Relevant automated and manual validation is recorded.
- On a development machine running lyona, the checkout has been
  synchronized to the local live installation with
  `scripts/dev-sync-install.sh`, including the post-relogin check when one is
  required.
- User-facing installation and troubleshooting documentation is updated.
- No existing user configuration is overwritten.
- Known limitations and untested platforms are stated precisely.
