# Settings Platform Contract

<!-- markdownlint-disable MD013 -->

This document defines the architecture, safety, packaging, and validation
contracts for the unified Settings application, including the Phase 2 display
and input providers. `SPEC.md` remains the product contract, and
`docs/SETTINGS-CAPABILITIES.md` records the provider inventory.

## Application Contract

The Settings application is one Quickshell `FloatingWindow` titled
`dwm settings`. It is part of the managed Quickshell process and is opened from
Control Center -> Settings, through the `settings` IPC target, or
with `dwm-settings`. It fills the selected monitor like System Health. Appearance
scrolls vertically without overscroll bounce. Cursor choices are published through
XSETTINGS and replace named cursors held by existing X11 clients immediately;
applications drawing their own custom pointer images retain those images.

The managed panel hides Blueman's redundant tray item while keeping the Bluetooth
widget and other tray applications available. Installation preserves user-owned
dwm configuration files and replaces the managed Quickshell directory.

Control Center -> Quick Actions -> Self-Heal runs the workstation's self-heal
script in a terminal, where its progress, results, and any authorization prompts
remain visible. Install an executable `dwm-self-heal` on PATH, or put the absolute
path of the existing script in
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/self-heal.path` (one path, no shell
arguments). `DWM_SELF_HEAL_SCRIPT` can override that path for the shell session.
The action reports an unavailable script without changing the system; it does
not download a script or elevate the Quickshell process.

### Navigation and Search

- The left navigation contains Displays, Input, Network, Bluetooth, Audio,
  Power, Fingerprint (only while a reader is available, #483), Defaults,
  Appearance, and System in stable roadmap order.
- Typing in the search field filters section names and descriptions. When the
  first match changes, Settings transitions the section-owned read/watch
  providers; search never mutates desktop state.
- Up and Down move between visible sections, Enter selects the highlighted
  section, Escape closes Settings, and clicking a section selects it.
- Opening Settings resets navigation to Displays and starts one bounded
  discovery snapshot. Refresh starts a new snapshot only when no snapshot is
  already active.
- Closing Settings stops the discovery process, clears transient search state,
  and leaves persistent panel providers untouched.

Phase 1 is intentionally read-only. Capability cards report the operation
class, provider, state, and recovery detail. Unsupported and restricted cards
stay visible when their explanation helps the user; a missing provider never
prevents another section from opening.

Autostart overrides keep `OnlyShowIn` and `NotShowIn` mutually exclusive.
When a vendor entry has `OnlyShowIn`, installation removes only the `X-DWM`
and `dwm` tokens instead of adding `NotShowIn`; other desktop choices remain
intact. Existing user overrides are preserved and require an explicit repair
if an older installation produced conflicting keys.

## Helper Protocol

The Phase 1 capability snapshot invokes only `dwm-settings-provider discover`
through the fixed `Commands.settingsProviderCommand()` wrapper, with the names
of the sections and capabilities the open page shows: the provider reports and
probes for those alone, and for all of them when none is named (#629). It covers
persistent display profiles, accessibility and system administration; every other
page reads its own helper. Phase 2 uses
equally fixed display actions (`discover`, `watch`, `save`, `preview`,
`preview-profile`, `keep`, `revert`, `discard`, `install-profile`,
`rollback-system`, `dpi-set`, and `dpi-reset`) plus the `preview-status`
recovery query, which reports a preview and removes one whose X server is gone
without applying anything, and the startup-only `dpi-apply-saved` action,
and equally fixed input actions (`discover`, `watch`, `watch-apply`, `preview`,
`keep`, `revert`, `preview-status`, `reset`, and `apply-saved`). QML cannot
supply command strings, executables, arbitrary
paths, or elevation flags; every argument is validated by the owning helper.

The version 1 output is UTF-8, tab-separated, and line-oriented:

```text
settings-protocol<TAB>1
platform<TAB>id<TAB>family<TAB>display-name
capability<TAB>section<TAB>id<TAB>label<TAB>status<TAB>class<TAB>provider<TAB>detail
```

Fields are single-line values with tabs and line breaks replaced by spaces.
Unknown record types may be ignored. A missing or unsupported protocol record
is a provider failure, not an empty capability set.

Capability statuses are:

| Status | Meaning |
| --- | --- |
| `available` | The provider needed for the reported read path is present. |
| `partial` | Some state is readable, but the complete section contract is not available. |
| `unavailable` | A normally supported provider is missing or not usable. |
| `restricted` | Readable state remains available, but an authorization path is absent. |
| `unsupported` | This phase or Arch capability has no supported provider contract. |

Capability classes are `read-only`, `user-session`, `privileged`, and
`delegated`. The broader inventory also treats an operation with no provider as
unsupported; protocol records express that through the `unsupported` status.

The protocol is append-only within version 1. Changing field order, meaning,
or escaping requires a new protocol version and a compatibility test.

## UI and Operation States

All future section implementations use these states. Phase 1 exercises
`loading`, `unavailable`, `failure`, and unsupported state through discovery
and tests. Existing health tests cover restricted authorization while existing
display tests cover preview rollback. Mutation-specific Settings states become
active when the owning roadmap phase adds mutations.

| State | Required behavior |
| --- | --- |
| `loading` | Keep navigation usable, show progress, and prevent overlapping provider launches. |
| `unavailable` | Identify the missing provider or service and give the next action. |
| `permission-denied` | Preserve readable state, clear pending authorization, and allow retry. |
| `failure` | Attribute the error to one provider and leave other sections usable. |
| `dirty` | Show unapplied user changes and require Apply, Reset, or explicit navigation handling. |
| `saved` | Confirm the durable target and the successfully persisted value. |
| `preview` | Show the deadline, previous state, and explicit Keep/Revert actions. |
| `rollback` | Restore captured state automatically on timeout, rejection, close, or provider failure. |

Closing a section must stop watches and child processes that exist only for
that section. Shared event sources required by the persistent panel, such as
the existing NetworkManager and MPRIS streams, remain owned by their shared
models and must not be duplicated by Settings.

## Authorization and Safety Contract

Phase 1 Settings exposes no mutation or elevated operation. Future providers
must follow this boundary:

| Operation class | Allowed execution path |
| --- | --- |
| Read-only | Unprivileged service API or fixed helper snapshot. |
| User-session | Fixed helper action with validated argv that changes only invoking-user state. |
| Privileged | Explicit confirmation followed by an installed, root-owned, non-writable helper with an operation allowlist. |
| Delegated | Fixed launch or service request to a trusted platform tool that owns policy and authorization. |

### Privileged Allowlist Boundary

- No Phase 1 Settings operation is on the privileged allowlist.
- Existing health actions remain limited to failed-service actions,
  NetworkManager, Bluetooth, time synchronization, and removing a stale
  pacman lock as specified in `SPEC.md`; they are not automatically Settings
  actions.
- Phase 2 display persistence allows only validated generated-fragment install
  and rollback operations. It does not accept arbitrary paths, Xorg text,
  commands, or environment-selected executables.
- Fingerprint (#483) allows only `enable`, `disable` and `remove-external` on
  the `lightdm`, `polkit` and `sudo` PAM files, through
  `dwm-settings-fingerprint-root` and the root-owned `lyona-fingerprint-pam`
  (`docs/FINGERPRINT.md`). It never takes a path or PAM text.
- Repository, XDG, home-directory, symlinked, group-writable, and
  other-user-writable helper copies must never be elevated.
- A trusted helper must resolve outside user-writable paths, be owned by root,
  and have no group or other write bits before polkit or sudo executes it.
- Broad passwordless sudo, a generic command runner, arbitrary service names,
  and arbitrary file writes are forbidden.

### Confirmation, Cancellation, Audit, and Rollback

- The UI must describe the exact target, new value, impact, authorization need,
  and recovery path before a privileged or destructive request.
- Closing the confirmation surface, pressing Escape, rejecting polkit, or
  timing out cancels the request and preserves readable state.
- Previewable display changes default to a 15-second rollback deadline. A
  provider must capture the prior state before applying the preview.
- Helpers return a typed operation ID, result, and bounded diagnostic. They
  must not log secrets, passwords, environment dumps, or unbounded command
  output.
- Success is reported only after the provider confirms the mutation. A failed
  persist step after a live preview triggers rollback and reports both results.

The Control Center's legacy terminal `sudo systemctl restart NetworkManager`
action and `dwm-display-setup` terminal sudo flow remain compatibility paths;
neither is a Settings provider contract.

## Arch-Only Packaging Plan

Package ownership stays centralized in `scripts/dwm-packages.sh`. Phase 1 adds
no runtime dependency beyond capabilities already present in the existing
desktop and image profiles.

| Capability | Arch source | Current image/map status | Missing behavior |
| --- | --- | --- | --- |
| Settings window | Quickshell 0.3 or newer | Included by `arch:desktop` and the lyona image | Settings is unavailable without Quickshell. |
| Capability helper | POSIX shell and base utilities | Installed as a project command; no new package | Individual missing tools produce unavailable records. |
| Display/default state | RandR and XDG utilities | Included by the required profiles and the lyona image | Missing tools disable only their controls. |
| Network/Bluetooth/audio/power state | NetworkManager, BlueZ, PipeWire/WirePlumber, X11 tools, light-locker | Included by Arch package set | Missing optional providers produce unavailable or partial cards. |
| Authorization discovery | Polkit agent and trusted installed helper | Arch package set includes an agent; helper installation remains project-owned | Missing authorization leaves read-only state available. |
| QML development | Qt declarative development tools | `arch:qml-development` maps `qt6-declarative`; excluded from runtime images | Developer tooling is opt-in. |

The `qml-development` profile is opt-in developer tooling and is not part of
`required`, `recommended`, `optional`, `full`, or the lyona image. This avoids
expanding the installed desktop for users who do not develop QML while keeping
the Arch package name in one map.

## Validation Plan

| Phase 1 exit criterion | Automated evidence | Manual or runtime evidence |
| --- | --- | --- |
| Settings opens and navigates without idle polling | `make check-settings check-quickshell-settings-xvfb check-quickshell-qml` | Open from Control Center, search, use keyboard/mouse navigation, close, and record the closed CPU/process sample. |
| Arch discovery and clean fallback | `make check-settings` exercises Arch plus unavailable service fixtures | Run `dwm-settings-provider discover` on the Arch qualification host and record platform/provider rows. |
| Privilege, rollback, errors, unsupported state | `make check-settings check-system-health check-display-setup` plus source assertions for the no-elevation boundary | Cancel or deny any future authorization prompt; verify readable state remains. Phase 1 has no privileged Settings action to authorize. |
| Existing desktop compatibility | Existing launcher, Control Center, controls, network, health, runtime, install, and preservation checks in `make check` | Verify existing Control Center and hotkeys in the qualification session. |
| Packaging and ownership | `make check-install check-install-manifest check-archiso` | Verify installed helper ownership when a privileged Settings helper is introduced. None is introduced in Phase 1. |

The nested-X11 test must record window geometry, IPC navigation, keyboard and
mouse selection, Escape close, provider cleanup, and a two-second CPU sample
with Settings closed. A passing sample requires less than 10 percent of one CPU
for the managed Quickshell process and no remaining Settings provider process.

Real Arch evidence must record release, architecture, session type, Settings
entry path, discovered provider states, CPU/process sample, and limitations.
Nested X11 does not prove real hardware providers.

## Phase 1 Qualification Evidence

Historical: recorded on Fedora, before lyona became Arch-only. It stays as the
record of what was checked then; it is not Arch qualification, which Phase 7
owns (`docs/roadmap/ROADMAP.md`).

Evidence recorded on 2026-07-21:

- Fedora Linux 44, x86_64, X11 reported the `arch` provider family. RandR,
  NetworkManager, BlueZ, PipeWire Pulse, DPMS, light-locker, XDG defaults,
  themes, system health, and the trusted authorization path were discovered as
  available. Phase 2 display/input mutations and later accessibility/system
  administration remained explicitly unsupported.
- Nested X11 at 1280x800 opened the 980x620 Settings window, exercised IPC,
  keyboard, mouse, search, Escape close, and provider cleanup. The two-second
  closed-window sample measured 0.00 percent of one CPU for Quickshell.
- Fedora 44 fixtures validated available and unavailable provider records.
- The live Fedora check was read-only. No settings mutation, authorization
  prompt, hardware change, session restart, or managed-shell replacement was
  performed.

## Phase 2 Provider and Qualification Evidence

`dwm-settings-display` and `dwm-settings-input` use append-only, version 1,
tab-separated protocols. Display records describe outputs, modes, current and
preferred rates, rotation, primary state, TearFree and NVIDIA Full Composition
Pipeline capability, profiles, persistence, and one `dpi` record carrying the
active Xft DPI, its source (`saved`, `session`, or `default`), the saved value,
and the primary output's measured DPI. Input records describe stable
devices, supported settings, and device-scoped unsupported settings. Tabs and
line breaks in external names are sanitized. QML passes complete structured
argv to fixed helper actions and does not implement RandR, Xorg, XInput, or
libinput policy.

Both sections own event-driven udev discovery watches only while active. A
separate session input watcher debounces add/change events and reapplies saved
values when stable devices return. Display and input previews capture prior
state, expose Keep and Revert, and run an external
watchdog so timeout recovery does not depend on the QML process. Closing
Settings requests immediate rollback; the watchdog remains the final recovery
path if the action process is busy or the shell exits. Display finalization is
atomically claimed so Keep cannot race the watchdog. A failed automatic
rollback retains the captured profile, reports the failure in Settings, and
keeps Revert available for retry.

Display preview recovery (#369): every step that changes a display preview
(start, Keep, Revert, `discard`, the watchdog's rollback, and a status that
clears a preview) holds a mutation lock (`flock`) that the kernel releases when
its holder exits, so a Keep or Revert killed mid-way never locks the others
out; a finalize claim found under the lock is a leftover and is removed. Each
preview records its X display and server (by socket, `dwm-xsession.sh`, shared
with the wallpaper preview) and its watchdog's PID and start time. A preview
whose X server is gone or was restarted, or one from before these records that
is older than any timeout, is foreign: Keep, Revert, `preview-status` and the
watchdog report `result stale` and remove it without applying its captured
layout to the new server. A preview on the running server whose watchdog has
exited, or never started (it died while applying, and is older than any
timeout), is not dropped: `preview-status` records a rollback failure ("The
automatic rollback is no longer running"), and Keep, Revert and Discard work
as for any failed rollback. Revert and the watchdog validate the captured layout
with `dwm-display-setup validate` first; a layout naming an output that is no
longer connected is recorded as a rollback failure without touching the
display, and Settings then offers Keep current or Discard but not Revert.
`discard TOKEN` removes a preview in any state without applying anything and
reports `result discarded`. Input previews have the same recovery (#371): the
same lock and leftover-claim removal, session and watchdog records, foreign
previews reported `result stale` and removed without applying their captured
value, and an orphaned preview reported as a rollback failure; Keep and Revert
then decide, and a failed Revert can be retried.

Display scaling is a direct user-session change rather than a timed preview,
because a wrong Xft DPI leaves the session readable and is reversible from the
same pane. `dpi-set` validates an integer between 72 and 384, writes
`dpi.Xresources` through a temporary file and rename, and merges the value into
the running resource database; `dpi-reset` removes the saved value and reloads
the database without `Xft.dpi`, preserving every other resource. Neither action
follows a symlinked resource file. Autostart calls `dpi-apply-saved` before any
application starts so the whole session shares one scale.

Input persistence requires a udev serial, physical path, or stable physical
sysfs identity. A device without one remains configurable for the current
session, but Settings reports persistence as unsupported and does not save an
event-node-based identity.

The Displays page numbers every connected monitor card and shows enabled
monitors in a proportional layout preview. Select a reference monitor in a
card, then choose **Left of**, **Right of**, **Above**, or **Below**.
Horizontal placements align top edges; vertical placements align left edges.
Each action moves that monitor and normalizes the active layout origin.
Other monitors retain their relative positions. Resolution and rotation
determine tile size; after changing either, use a placement button again to
align the edges. Discovery appends `mode-size` records (output, mode name,
rate, pixel width, pixel height) so custom RandR names such as `native`
remain positionable. Older discovery responses fall back to conventional
mode names or the active output geometry where available.
Disabled monitors keep their numbered cards but do not appear in the preview
or reference selector. The highlighted button reflects the current geometry.
Apply changes starts the existing 15-second confirmation; the diagram itself
does not change the live layout. Existing saved coordinate profiles still
load.
The separate **Automatic layouts** cards manage autorandr's `mobile` (Undocked)
and `docked` profiles. They show saved monitor geometry and modes, detected
hardware matches, currently applied matches, and the default fallback. A
custom live layout may match the hardware without matching the saved settings.
**Edit saved** copies a profile into the pending editor, without applying it;
**Create draft** seeds built-in-only Undocked or the current Docked draft.
**Save draft as ...** requires confirmation and does not apply the draft.
Use **Apply changes** and **Keep changes** to test it first. Saved enabled
monitors must be connected to edit, and all selected modes must be available
on the currently connected hardware before saving.

The optional `autorandr` package (`pacman -S autorandr`) supplies login and
DRM hotplug hooks. Without it, automatic-profile controls explain that
dependency while normal display controls remain usable. Saving Undocked sets
`default -> mobile` and stores only the built-in monitor identity; Docked
stores the connected monitor identity set. Unrecognized hardware uses the
default fallback. Existing XDG autostart disablement is respected; Settings
does not enable system services. A hook lyona installs in
`/etc/xdg/autorandr/` stops a running Picom around each layout autorandr applies
and starts it afterwards (or 30 seconds later when the layout fails to apply),
because a layout change under Picom can crash Xorg on AMD graphics (#386).
Profile replacements preserve hooks and
create backups under `~/.config/lyona/display-profile-backups/` (respecting
`XDG_CONFIG_HOME`). An existing `~/.autorandr` directory takes precedence,
matching autorandr; its backups are stored in `~/lyona/display-profile-backups/`.
Confirmed saves merge `set,crtc` into autorandr's `skip-options`, preserving
other settings and backing up the original settings file. This prevents
session-specific assignments and properties from invalidating layout matches.
Saved configs omit CRTC numbers and output properties because those are not
portable between X sessions. Unsupported existing profile options are reported
instead of silently removed. The one Docked slot matches one connected monitor
set; advanced multi-dock and transformed profiles remain managed in autorandr.
Named Lyona layouts and privileged **Use at next login** remain separate
from these automatic, per-user layouts. These automatic profile controls do
not update the named Lyona layouts above, or vice versa.

The **Automatic layouts** section is shown only when the system reports a
laptop/system battery (upstream issue `#310`, open upstream; no upstream
code exists for it, so this is Lyona's own implementation). Detection reads
`/sys/class/power_supply/*/type` and `scope`: a supply with `type=Battery`
and `scope` other than `Device` counts as a system battery; peripheral HID
batteries (a wireless mouse or keyboard) report `scope=Device` and are
excluded, and drivers old enough to omit the `scope` file at all default to
counting. A desktop with no battery, or with only peripheral batteries, never
sees the Docked/Undocked controls; other display settings are unaffected
either way. The helper reports `battery` in its `status` response and the
pane's visibility binds to that field directly, not to whether `autorandr`
itself is installed.

**Laptop lid** (#549). On a machine with a built-in display (an `eDP`, `LVDS`
or `DSI` output), `dwm-lid-watch` follows logind's `LidClosed` property on the
system bus and udev's `drm` change events, and runs `dwm-settings-display
lid-sync` at login and a second after each burst of events. `lid-sync` reads
the whole state each time and takes the display mutation lock; it waits (exit
75, tried again after 5 seconds) while a Settings preview is running.

- Lid closed with a monitor connected: the built-in display goes off, the
  monitors stay as they are (or come on side by side at their preferred modes
  when none was on, as at a login with the lid closed), and one of them
  becomes primary. A monitor plugged in while the lid is closed comes on at
  its preferred mode, right of the others; one turned off by hand stays off
  while the same monitors are connected (the set connected at the last sync is
  kept in `lid-seen` beside the record). dwm moves the windows. What the built-in display was is
  recorded in `$XDG_RUNTIME_DIR/dwm-settings-display/lid-off`, with the
  monitors connected at the time. The record is removed only once the layout
  that replaces it has been applied, so a failed apply is tried again.
- Lid opened: with the same monitors, the recorded layout comes back. With
  other monitors, the kept layout is used when it names exactly those
  monitors and turns the built-in display on; otherwise the built-in display
  comes on at its preferred mode, centred below the primary monitor.
- The last monitor unplugged while the built-in display is off (by the lid or
  by hand): it comes back on, alone and primary. With the lid closed, logind's
  own lid-closed action (suspend) then applies.
- Lid closed with no monitor: nothing changes; logind suspends as usual.
- A built-in display turned off by hand, with the lid open, stays off while
  those monitors are connected; nothing was recorded for it, so opening the
  lid does not turn it on.
- When autorandr is installed and a saved profile matches the connected
  hardware, `lid-sync` runs `autorandr --change` instead of its own layout.

Every change goes through the same Picom pause as other layout changes
(#386), turns off outputs that were unplugged but are still on, and applies
the saved DPI again. The rules are on by default; `follow_lid=false` in
`~/.config/lyona/display.conf` (respecting `XDG_CONFIG_HOME`) turns them off,
and the **Laptop lid** switch on the Displays page, shown only where there is
a built-in display, writes that key (`lid-set on|off`). Turned on while a
display preview is running, the rules apply when the preview ends (`lid-set`
reports `lid<TAB>true<TAB>deferred`). Settings refreshes the Displays page
after the switch only when it has no unapplied edits. Discovery reports
`lid<TAB>true|false<TAB>1|0`: whether the rules are on and whether a built-in
display is connected.

Persistent display installation requires a second UI confirmation and
`pkexec`. The helper must be exactly under an installed project libexec path,
root-owned, non-symlinked, and not writable by group or others. Its installed
`dwm-display-setup` dependency has the same ownership checks. It accepts a
validated X11 display, a caller-owned Xauthority file, and structured profile
records only, then writes only
`/etc/X11/xorg.conf.d/90-lyona-display.conf`. Root-container tests cover
repository copies, wrong ownership, writable files, symlinks, injected input,
and authorization denial.

Evidence recorded on 2026-08-15 (historical, on Fedora, as Phase 1's above):

- Fedora Linux 44 x86_64 X11 discovered HDMI-0 and DP-0. A complete current
  two-monitor layout preview timed out and restored the exact captured layout.
- A Logitech G502 pointer acceleration preview and a Glorious GMMK3 keyboard
  layout preview changed the selected stable device and restored its prior
  value after timeout. No touchpad was connected; touchpad discovery and
  supported-property behavior are fixture- and nested-X11-tested only.
- Nested X11 at 1280x800 discovered one display and two virtual input devices,
  verified both section states and lifecycle, and measured 0.00 percent of one
  CPU for Quickshell after Settings closed.
- Fedora 44 container validation resolved dependencies, built, validated
  staged install/uninstall, and passed privilege tests.
- Generated display persistence, backup, rollback, and input startup reapply
  are automated. A disposable Fedora 44 UEFI VM with LightDM verified a
  root-owned mode-0644 managed fragment through real Xorg restarts. A
  non-default single-output mode persisted, followed by a two-output
  1024x768 plus 800x600 layout. The Xorg log confirmed the managed OutputClass
  and both monitor sections were applied after restart.
- That restart test exposed and fixed a virtio driver-name mismatch: generated
  OutputClass rules use Xorg's `virtio_gpu` DRM name instead of the
  `virtio-pci` bus driver name.
- An NVIDIA GeForce RTX 4070 SUPER using driver 610.43.03 reported the NVIDIA
  fallback available on both active outputs. The active MetaMode confirmed
  ForceFullCompositionPipeline enabled, and generated persistence emits the
  documented NVIDIA option only for a compatible NVIDIA kernel and Xorg
  driver. Unsupported drivers remain unchanged; explicitly forcing the option
  on an incompatible driver fails before installation.
