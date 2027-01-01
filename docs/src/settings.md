---
title: "Settings"
description: "Displays, input, network, Bluetooth, audio, power, appearance, accounts and the system, from one Settings application."
navLabel: "Settings"
eyebrow: "Desktop control"
---

# Settings

The unified Settings application is one place to see and change the desktop:
each section shows the current state, changes what it can, and says when a
feature is restricted or unavailable on this machine.

Open Control Center with `Super+F1`, then select **Settings** from the main
menu. You can also run:

```bash
dwm-settings open
```

The Displays section discovers connected outputs and their advertised modes,
lets you edit resolution, refresh rate, position, rotation, primary state, and
output enablement, and manages named layouts. Choose **Apply changes** to test
the complete layout for 15 seconds, then **Keep changes** to accept it or
**Revert** to restore the captured layout. Timeout or closing Settings also
restores the prior layout; if it cannot be restored, the preview stays, a
notification says so, and Settings > Displays offers Keep current or Discard
when reopened. Settings fills the screen below the panel and follows it when
the screen is rotated, so the preview's buttons stay on screen. A window you
open, click or switch to comes in front of Settings, which stays open behind it,
on the same page; to bring it back, open it again, switch to it with `Super+J` or
`Super+K`, or click where it shows. Moving the pointer alone does neither. If a
preview is interrupted, for example because
the X session crashed mid-change, Settings drops it the next time it checks,
without applying anything, and the layout then in use stays. When the prior
layout cannot be restored automatically (its watchdog stopped, or it names a
display that is no longer connected), the prompt says why and offers **Keep
current**, which also uses the layout at the next login, and **Discard**,
which leaves the screens as they are for this session only; **Revert** stays
available when retrying can work. Saved layouts can be reused later; **Use at next
login** installs the selected layout for future X11 sessions after a separate
confirmation and administrator authorization.
The machine-oriented `dwm-settings-display` helper exposes `discover` and
`watch`, complete-layout `save` and `preview`, named `preview-profile`, timed
`keep`, `revert`, `discard`, and `preview-status`, plus authorized `install-profile` and
`rollback-system` actions. Named layouts live under the lyona XDG config
directory. Legacy incomplete layouts remain available to
`dwm-display-profile`, but Settings requires them to be resaved as complete
layouts before preview or persistent installation.

On a laptop, closing the lid with a monitor connected turns the built-in
display off, without suspending, and moves its windows to the monitors.
Opening the lid, or unplugging the last monitor, turns it back on: where it
was, when the monitors are the same ones; otherwise in the last layout you
kept in Displays (**Keep changes**) when it fits the monitors now
connected, which may put it beside them; otherwise centred below the main
monitor. A matching autorandr profile takes over when there is one, and so
does an autorandr profile named `default` when none matches. A built-in
display you turned off yourself stays off while a monitor stays connected;
unplugging the last one turns it back on. It is on by default; the
**Laptop lid** switch in Displays turns it off (it writes `follow_lid=false` to
`display.conf` in the lyona XDG config directory).

On a laptop, Lyona alone changes the layout when a monitor is plugged in or
out: autorandr's own service, which udev also starts then, leaves the change
to Lyona, so the layout changes once, not twice. On a computer without a
built-in display, or with the **Laptop lid** switch off, autorandr's service
handles it as usual.

The Displays section also sets display scaling. Enter an Xft DPI between 72 and
384, or use the 100%, 125%, 150%, 175%, and 200% presets. Applying writes
`Xft.dpi` to `dpi.Xresources` in the lyona XDG config directory and merges
it into the running X resource database; autostart reapplies it at every login.
The pane reports whether the active scale is saved, session-only, or the X
server default, and shows the primary output's measured DPI as a suggestion.
Reset removes the saved value and clears `Xft.dpi` from the running database
without disturbing other X resources. Scaling is not a timed preview: only
applications started after the change pick up the new value, so restart dwm and
the shell to rescale them too. The helper actions are `dpi-set`, `dpi-reset`,
and the startup-only `dpi-apply-saved`.

The Input section shows each XInput device by a stable hardware identity and
offers only properties its driver exposes. Power, sleep and lid buttons, which
the kernel presents as keyboards, are not listed. A device whose interfaces
appear as several XInput devices of one kind (a mouse with two pointer
interfaces) is one card: a change applies to every part that has the setting or,
when one part fails, to none, and Revert gives each part its own value back,
also after the device is unplugged and plugged in again. Pointer acceleration, natural
scrolling, tap-to-click, keyboard layout, and modifier options are supported
when available. A keyboard also has **Switch layout with** (Alt+Shift,
Ctrl+Shift, Caps Lock, Shift+Caps Lock, both Shifts, Right Alt, Right Ctrl,
Menu or none) and **Layout LED** (Caps, Scroll or Num Lock, or off): each
previews the Modifier options with only its `grp:` or `grp_led:` option
changed, and says what the chosen key stops doing. The Space chords are not
offered, since dwm's own Super+Space would still run; any other `grp:` option
can be typed into Modifier options. Changes use a timed preview with Keep and Revert. Reset is a
separate direct action that restores and persists the driver's default. Kept
values are reapplied idempotently at session startup when the device exposes a
stable udev or physical sysfs identity. Devices without one remain
session-configurable and report that persistence is unavailable. Unsupported
per-device properties remain visible with an explanation.

Type to search section names and descriptions. Use Up and Down to move through
the filtered sections, Enter to select one, or Escape to close Settings. A
search for "shortcut", "hotkey" or "keybind" shows **Keyboard shortcuts**, which
opens the keybind viewer (`Super`+`/`). In **Network** and **Bluetooth**, once
Tab has left the search field, Up and Down move through the rows of the lists. The
Refresh button runs a new bounded capability snapshot; Settings does not add an
idle polling timer.

Command-line IPC actions are also available:

```bash
dwm-settings open
dwm-settings refresh
dwm-settings status
dwm-settings close
```

An update never changes a rule in an existing `window-rules.toml`; it only adds
the rules for the shell's own windows (the hidden Wi-Fi prompt, the clipboard
window) and, since 2026.12, the swallowing rules for Ghostty and xfce4-terminal,
after a backup. The Settings rule is not among them: if your file
predates Settings, add this entry inside its `rules` array:

```toml
{ title="dwm settings", isfloating=1, alwaysontop=1 },
```

Saving the file applies the rule through dwm's normal hot reload. A customized
rule with the same title can be retained instead.

The same applies to the update terminal Settings -> System can open: to float
it in an older file, add `{ class="lyona-update-float", isfloating=1 },` (see
Updating and Rollback).

The **Use at next login** display action writes only the managed
`90-lyona-display.conf` fragment after a separate confirmation and polkit
authorization. The installed helper accepts validated display records only,
backs up the previous managed next-login fragment, and offers **Restore login
backup**. It does not capture the live XRandR layout. Later phases add
connectivity, audio, power, defaults, personalization, and system-management
operations.

## Appearance: Layout

Settings > Appearance > Layout shows the tag the selected monitor is on: its
layout (Tile, Floating or Monocle), the master area's size (5-95%), the number
of windows in it (0-20) and the gap around and between tiled windows (0-64
px). Each change applies at once. The master size, the count and the gap are
saved for that tag of that monitor in `~/.config/lyona/layout.toml`, which you
can also edit by hand (dwm reloads it on save); the layout is not saved, and
the tag is back to its default layout at the next login. The previous file is kept as `layout.toml.bak`. A tag with no
saved value uses the defaults, which tile as before: no gap. While the
monitor shows several tags at once there is nothing to save, and the sliders
are disabled. `Super+I` and `Super+D` still change the master count live,
without saving it, and saving another value keeps that live change; a monitor
plugged back in gets its saved values again,
while a resolution change keeps the live ones. The file holds at most 102
entries. **Reset to Default** removes the tag's saved values. The section
names the monitor by its output (`DP-1`), and reads dwm only while it is open.
After the update that adds it, log out and back in once.

The same section turns **title bars on floating windows** on or off, and picks
the tags they show on: it writes `titlebars` and `titlebar_tags` in
`themes.toml`'s `[appearance]` table, changing nothing else there, and is
refused while a theme or toolkit preview is pending. At least one tag stays
on. See [Configuration](./configuration.md#title-bars-on-floating-windows).

## Fingerprint

Settings > Fingerprint is listed when fprintd finds a supported reader
(install `fprintd`, or use `install.sh --with-fingerprint`), and while a use is
still on without one. It enrolls and deletes fingers, and turns fingerprint on
separately for the login and lock screen, administrator (polkit) prompts, and
`sudo`. Each use adds one line to its PAM file, so the password always works;
turning it on or off asks for the administrator password. A finger at the
login does not unlock the keyring. Before turning on `sudo`, read the
trade-offs in [FINGERPRINT.md](https://github.com/technicks89/Lyona/blob/main/docs/FINGERPRINT.md#security-trade-offs). If a
PAM file ever needs repair, or fingerprint lines are left after a rollback,
the same page has the [recovery steps](https://github.com/technicks89/Lyona/blob/main/docs/FINGERPRINT.md#recovery).

## Clipboard history

`Super`+`V` opens the clipboard history window. **Capture** is off until you
turn it on there; **Save** keeps the list across restarts in a private file,
and turning either off deletes that file, as does **Clear all**. Copies from
identifiable password managers, and copies an application marks as secret,
are not kept, but a password copied from a browser extension or a terminal can
be. Copies from `pass -c` or `gopass` are not kept while **Skip xclip** is on,
which it is by default: it refuses every copy made through `xclip` or `xsel`. [CLIPBOARD-PRIVACY.md](https://github.com/technicks89/Lyona/blob/main/docs/CLIPBOARD-PRIVACY.md) has the
full policy and its limits.

## System

The System section shows the installed lyona version, its commit and source
(release tarball, ISO, or developer checkout), and whether the system record,
user record, and running binary agree. If they disagree the card turns red and
names which of the three differs — that is the one signal a damaged install
gives you, so it is impossible to miss.

At the bottom, **Needs attention** lists only what is not working, such as a
missing helper ("Reinstall lyona to restore system updates"). Parts that work,
and administration lyona leaves to dedicated tools by design, are not listed.

**Check for updates** compares the installed version against the configured
channel (`stable` or `preview`) and reports one of:

- **current**: the installed release matches the channel;
- **behind**: a newer release is available;
- **ahead**: a development checkout newer than the published release;
- **downgrade offered**: the channel's release is older than the installed one.
  Nothing is installed unless you ask for that version: the button says **Go
  back to VERSION**, the confirmation says it is older than what is installed,
  and the password prompt is the separate "install an OLDER lyona release"
  one, which needs the release's signature (`lyona-update apply --version
  VERSION --allow-downgrade` from a terminal). To return to what was installed
  before an update, roll back to its backup (below) instead;
- **unknown**: there is no install record to compare, or the channel has no
  release;
- **unavailable**: the install record exists but cannot be trusted;
- **offline**: the update server could not be reached.

An unreachable server is never treated as an error, and the installed version
stays visible either way. When a newer release is
available, **Update now** asks you to confirm the exact target version, then
downloads and SHA-256-verifies the release tarball, builds it, backs up the
live install, and installs it through one confirmed privileged step. Progress
is shown phase by phase (downloading, verifying, building, installing,
verifying, restarting) rather than a bare spinner, because the whole
operation restarts Quickshell partway through and can take several minutes.
Declining the privileged step, or a build failure, costs nothing but time: the
live install is untouched. A system install that stops part-way says so, and
points at the backup to roll back to. Whatever failed, Settings -> System shows
the reason, not just the step it failed in.


Switch between the `stable` and `preview` channels at any time; `preview`
carries a visible warning that pre-release builds are not release-qualified.
Every backup taken before an update is listed with its version and date, each
with its own **Roll back** action.

See [Updating and Rollback](./updating.md) for the full walkthrough,
including how to roll back from a bare TTY if a session will not start —
Settings has no way to help with that case, since there is no UI to click
when the desktop itself will not come up.

### Timezone, locale, host name and network time

**Load choices** reads the reported timezone or locale catalog before you can
select anything — a value must come from that exact list, not free text.
Filter with the search box, select one, then **Review change...** reads a
fresh preview against the system's current state before showing a
confirmation card. **Apply change** cannot be undone once sent; **Cancel**
only dismisses the preview itself without changing anything. System locale
changes apply to new sessions — Settings never logs you out to apply one.

**Host name** shows the computer's static host name (or, when none is set,
the name it is using now; the information section shows it too). Type a new
one and **Review change...**: letters, digits and hyphens, in dot-separated
parts that don't start or end with a hyphen, at most 64 characters. A name
that doesn't fit is refused before anything is read. The same preview,
confirmation card and administrator prompt as a timezone change follow, and
Settings reads the name back to confirm it took. Programs that are already
running may show the old name until they restart. Avahi, which announces the
name on the local network, is restarted with the new one, also for a change
made with `hostnamectl`. New windows keep opening
after the change: the display manager stores your X session's key under the
host name, and Lyona adds it under the new one, also for a change made with
`hostnamectl` (when Settings notices it, or when the panel next starts).

**Automatic network time** shows whether NTP is enabled and whether the
clock was synchronized as of the last read, with **Review enable...**/
**Review disable...** buttons that go through the same preview-then-confirm
flow.

A live change to any of these — from this session or another — invalidates
a preview or confirmation prepared against the state it read, with a message
asking you to review a fresh one rather than silently applying stale data.

### Accounts, printers and software sources

Below the update controls, System also lists **Accounts**, **Password**,
**Printers**, and **Software sources**. Each launches a separate,
already-trusted administration tool — Settings shows a confirmation card
first ("Open *tool*?") because closing Settings afterward does not close the
tool or undo anything it does, and a successful launch is not proof the
tool's own work finished. Cancel discards the prepared launch without
starting anything.

**Printers** opens `system-config-printer`. Its card says when Avahi, which
finds network printers, is off; System Health can turn it on. If a network
printer is still not listed, see
[Troubleshooting](./troubleshooting.md#a-network-printer-is-not-found). **Password** opens `passwd` in
your configured terminal — Settings never reads or stores your password
itself. **Accounts** and **Software sources** are unavailable on Arch: no
account-management GUI or interactive repository editor is packaged for it.
Edit `/etc/pacman.conf` directly for repository changes; see
[Configuration](./configuration.md) for where lyona's own managed files
live. A disabled button always states why, rather than leaving it
unexplained.

Below the launch buttons, System also lists the accounts and software
sources the system currently reports, read-only.
