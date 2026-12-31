---
title: "Configuration"
description: "The files in ~/.config/lyona: live-reloading hotkeys, window rules, layouts, autostart, display profiles and the terminal."
navLabel: "Configuration"
eyebrow: "Make it yours"
---

# Configuration

lyona keeps user configuration under
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/`. **Customise lyona with these files.**
They are read at runtime and **live-reload on save**. No recompile is needed. They
belong to you: an update changes only a line that is still exactly as an earlier
release shipped it, or adds a missing default, and keeps a backup beside the file.
A [rollback](updating.md#rolling-back) undoes that for the key bindings.

| File | Purpose |
|------|---------|
| `hotkeys.toml` | All keybindings, including the tag keys |
| `themes.toml` | Colors, themes, border size, title bars on floating windows |
| `window-rules.toml` | Per-app window rules: tag, floating, terminal swallowing, always on top, monitor |
| `layout.toml` | Per-monitor, per-tag master size, master count and gap between tiled windows; Settings > Appearance > Layout writes it |
| `power.conf` | Control Center screen blanking and auto-lock choices |

dwm tells you about a file it could not load as written with a "dwm: bad config"
notification, which names the first problem:
- **Part of the file is wrong** (an unknown key name, a missing comma or `}`, a
  binding with nothing to run): dwm loads the rest, and the notification counts
  what it skipped, for example "1 problem, the rest loaded - unknown key 'Retrun'".
- **The file cannot be used** (it is empty, nothing in it can be bound, or it is
  cut off inside an array, as a half-saved edit is): at login dwm falls back to the
  shipped default for that file; when you save it while dwm is running, it keeps
  the configuration it already had until the file is fixed. The notification says
  why, for example "invalid config (line 14: an array is never closed) - kept the
  previous config".

The shipped defaults are read-only, in `/usr/local/share/lyona/config/` (in
`PREFIX/share/lyona/config/` for another install location). They are replaced on every update, so
change your own copy in `~/.config/lyona/`, never these.

## Window rules

`window-rules.toml` holds one rule per line, and every matching rule applies, in
order. Find a window's class, instance and title with
`xprop | grep -E "WM_CLASS|WM_NAME"`.

```toml
rules = [
  { class="Gimp",    isfloating=1 },
  { class="librewolf", tags=2 },
  { class="kitty",   isterminal=1 },
]
```

Fields: `class`, `instance`, `title` (omit to match anything), `tags` (1-9; 0 or
omitted follows the current tag), `isfloating`, `isterminal`, `alwaysontop`,
`noswallow` (`1`/`true` or `0`/`false`), and `monitor` (-1 for any). A rule needs at
least one of `class`, `instance` or `title`; one with none would match every window,
so dwm skips it and says so in its log.

### Fullscreen and size hints

Three keys help with games, whose launcher and game window often share a class:

| Key | `1` means |
| --- | --- |
| `fullscreen` | The window opens in real fullscreen, as if it had asked for it. |
| `fakefullscreen` | Borderless windowed fullscreen: the window covers the monitor, but is not told it is fullscreen (`_NET_WM_STATE_FULLSCREEN` stays off), and dwm keeps that size when the window asks for its old one. This is not the `Super+Shift+Y` fake fullscreen, where the window believes it is fullscreen and stays in its tile. |
| `ignoresizehints` | dwm ignores the window's size hints (minimum, maximum, increments, aspect), so it fills its tile or the monitor exactly. |

```toml
{ class="steam_app_24200", tags=4, monitor=0 },
{ class="steam_app_24200", title="DC Universe Online [DCUOT.", fakefullscreen=1, ignoresizehints=1 },
```

A title is often published only after the window opens. When it arrives, the
rules are matched again: `fullscreen` or `fakefullscreen` applies then, once per
window, so it never undoes your own fullscreen toggle later. For
`ignoresizehints`, the last matching rule wins, a class-only one included. A
transient window (a dialog) follows its parent and ignores the fullscreen keys.
`Super+Shift+Y` takes a window out of `fakefullscreen`, back to its tile.

### Overlays above fullscreen games

Some game helpers draw overlays as unmanaged (override-redirect) windows, which
dwm does not place, tag or focus. For those, `alwaysontop=1` is the one key that
applies, and it raises the overlay above real fullscreen windows too, without
moving it or giving it focus. The shipped rules include WFHelper's Relic Rewards
toolbar for Warframe:

```toml
{ class="wfhelper", title="WFHelper Relic Rewards", alwaysontop=1 },
```

To find an overlay's details, run `xwininfo` and click it (`Override Redirect
State: yes` means unmanaged), then `xprop -id 0xWINDOW_ID WM_CLASS WM_NAME
_NET_WM_NAME`. Prefer a rule with both class and title, so the application's
other windows are not raised. The last matching rule wins, and a matching rule
without `alwaysontop` sets it back to 0. These rules apply on save, to overlays
already open too.

For a managed window, `alwaysontop=1` still floats it above normal windows and
below real fullscreen ones, as before.

An existing `window-rules.toml` is not changed by an update: add the WFHelper
rule to yours if you want it. The new keys need the new dwm, so log out and back
in once after updating; a configuration reload cannot replace the running
program.

---

### Rules for the shell's own windows

The shell's windows (the launcher, clipboard history, Settings, the network
prompts and the rest) float because of rules for their titles, `title="dwm ..."`.
An update adds the rule for a shell window that is new since your file was made,
after a backup (`window-rules.toml.bak.DATE`), when no rule of yours names that
title; a rule you have for it is never changed. The list is
`scripts/window-rules-additions`.

## Title bars on floating windows

For Wine programs, older games or other floating windows you want to move and
close with the mouse, turn on title bars in Settings > Appearance > Layout, or
in the `[appearance]` section of `themes.toml`:

```toml
[appearance]
titlebars = 1
titlebar_tags = 511
```

- `titlebars`: `1` on, `0` off (the default, and what a file without the key
  means). Saving the file applies it.
- `titlebar_tags`: the tags they show on, as a bit mask: 1 is tag 1, 2 is tag 2,
  4 is tag 3 and so on, added together; 511 is all nine, 0 none.

A floating window, or any window in the floating layout, on an allowed tag gets
a strip above it in the theme's colors with its title: drag the title to move the
window, click **x** to close it as the close key does. Tiled, fullscreen and
borderless-fullscreen windows have none, nor do windows a rule makes
`alwaysontop=1`, which the shell's own windows are; the strip stays below the
panel.
dwm draws the strip itself; the window is not reparented, and no program or
library is added. An invalid value keeps the last valid one, and dwm says so.

## config.h (compile-time options)

A few options are compiled into dwm and have no TOML equivalent yet: the bar font,
the tag names, the layouts, the default master size and count, the refresh rate, the
window icon size, the floating-toggle shrink and whether the bar is shown. These live
in `config.h`, your copy of `config.def.h` in the checkout, which `make` creates if it
does not exist. `layout.toml` sets the master size and count of one tag on one
monitor without a rebuild.

```bash
$EDITOR config.h
./scripts/dev-sync-install.sh
```

`dev-sync-install.sh` rebuilds dwm, updates the installed commands, shared code,
shipped defaults and managed Quickshell configuration when needed, verifies parity,
and reports whether the dwm session must be restarted. When a session restart is already required, it activates
Quickshell there so the tray host starts before tray clients. Use
`./scripts/dev-sync-install.sh --check` for a non-mutating audit.

**How updates treat `config.h`.** `lyona-update` (and the Settings update pane)
builds each release with your own
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/config.h`. Without one, it makes the
release's `config.h` from its own `config.def.h` with the answers in
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/build.conf`: the refresh rate, font size
and other `scripts/configure-build.sh` values, one `DWM_NAME=value` a line.
Without either, it falls back to a checkout's `config.h` when you run
`./scripts/lyona-update` from one, and otherwise builds from `config.def.h`.

`make install-user` (run by `install.sh`) keeps a checkout `config.h` that only
holds `configure-build.sh` answers as those answers, in `build.conf`, so it never
goes stale as `config.def.h` changes. One you edited in any other way is copied
to `lyona/config.h` once, and one already there is never overwritten. An earlier
copy that holds nothing but answers is turned into `build.conf`, and kept as
`config.h.bak.<time>` (#464): before #464, every fresh install made one.

When a release adds a compile-time option, merge it into your copy from the
release's `config.def.h`; if the build fails, `lyona-update` names the `config.h` it
used and leaves the live install untouched. dwm is installed once for the whole
machine, so the person who runs the update decides these options for everyone. Keep
personal choices in the TOML files above, which are per user and always survive an
update.

| Setting | Description |
|---------|-------------|
| `fonts[]` | Font of the title bars dwm draws on floating windows; the panel's font is in **Settings > Appearance** |
| `tags[]` | Tag names |
| `layouts[]` | Available layouts (switch with the keys, or the Control Center's layout row) |
| `mfact`, `nmaster` | Default master area size and count |
| `refresh_rate` | Match your monitor (default 60; set 120 for high-refresh) |
| `FLOATSHRINKPCT` | How far a window shrinks when toggled to floating (default 85%) |
| `MODKEY` | The modifier the tag keys in `hotkeys.toml` use: `Mod4Mask` = Super, `Mod1Mask` = Alt |

---

## hotkeys.toml — Live Keybinds

Add or change bindings without recompiling. Save the file and they apply instantly.

```toml
[vars]
terminal = "dwm-terminal"
webapp   = "webapp-launch"

keys = [
  { mod="SUPER",       key="x",  desc="Terminal",    func="spawn", exec=["$terminal"] },
  { mod="SUPER SHIFT", key="f",  desc="LibreWolf",   func="spawn", exec=["librewolf"] },
]
```

The default binding launches `dwm-terminal`, which opens the best terminal the
GPU can run: Ghostty with OpenGL 4.3 or later, kitty with OpenGL 3.3,
xfce4-terminal otherwise (it draws on the CPU, so it suits the Raspberry Pi 4,
old GPUs and virtual machines). It reads the OpenGL version once with
`glxinfo -B` and keeps it in `~/.cache/lyona/terminal-gl`; a GPU, driver,
kernel or Mesa change makes it read it again. Arch Linux ARM has no Ghostty,
so there the choice starts at kitty.

To choose yourself, name a terminal instead of `dwm-terminal` in `[vars]`
(Settings -> Defaults does this), or set `DWM_TERMINAL` in the session
environment. `DWM_TERMINAL_GL=3.3` tries a tier without changing anything
else. `dwm-terminal -e command` runs a command in whichever terminal it opens.

Thunar's seeded **Open Terminal Here** action opens `dwm-terminal` in the
selected directory. Existing Thunar custom actions are preserved during
installation and upgrades.

Set `DWM_TMUX=1` in the session environment to open every plain terminal in
tmux. It uses `~/.config/tmux/tmux.conf` or `~/.tmux.conf` when you have one,
and Lyona's own (mouse on, splits with `|` and `-`) otherwise. Commands such as
`dwm-terminal -e htop` never open in tmux.

Default applications use freedesktop settings. Run `dwm-default-apps browsers`
to list the installed browsers' desktop files, then
`dwm-default-apps set-browser <desktop-id>` with one of them (for example
`librewolf.desktop`, or `firefox.desktop` on aarch64) to set the default browser, or `dwm-default-apps set-mime <mime> <desktop-id>`
for other file types.

Display profiles are optional files under
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/display-profiles`. Use
`dwm-display-profile template` to print the format, `dwm-display-profile list`
to show profiles, and `dwm-display-profile apply <name>` to run the profile
through `xrandr`.

For persistent Xorg configuration, run `dwm-display-setup`. The interactive
wizard detects connected outputs and their exact advertised timings, then asks
for resolution, refresh rate, rotation, absolute position, and the primary
display. It checks whether the active Xorg driver exposes compatible TearFree
support or the NVIDIA Full Composition Pipeline and enables only the compatible
default. The proposed layout is applied as a live preview and automatically
restored unless it is confirmed. Advanced calls may pass
`--force-full-composition-pipeline off` to disable the NVIDIA default; forcing
it on with an incompatible kernel or Xorg driver is rejected.

Accepted layouts are installed as the isolated managed fragment
`/etc/X11/xorg.conf.d/90-lyona-display.conf`; existing Xorg files are not
replaced. Each change creates a versioned backup. Use
`dwm-display-setup rollback` to restore the newest backup, or
`dwm-display-setup status` to inspect the managed file and current layout.
Advanced users can pass an existing display-profile file to
`dwm-display-setup generate`, `preview`, or `install`.
For noninteractive session changes, `dwm-display-setup capture` prints the
current complete RandR profile, `dwm-display-setup validate <profile>` checks a
profile with `xrandr --dryrun`, and `dwm-display-setup apply <profile>` changes
the current X11 layout after validation.

The Settings Displays page uses the same profile grammar and validation through
`dwm-settings-display`. Named profiles remain user-owned under the XDG path.
Installing one persistently requires explicit confirmation and authorization;
only the root-owned helper under `${PREFIX}/libexec/lyona/` may update the
managed Xorg fragment. Legacy profiles that omit complete position or rotation
state remain usable with `dwm-display-profile`, but Settings will not preview or
install them until they are resaved as a complete layout.

Per-device input values kept in Settings are stored in
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/input-settings.conf`. The
event-driven input provider uses a hardware serial or path when available,
re-resolves that identity before every change, and skips a disconnected device
rather than applying its settings to another XInput ID. Session startup runs
`dwm-settings-input apply-saved` and starts an event-driven, debounced hotplug
replay so returning devices regain saved values. Repeating the apply is safe.
The replay watcher is scoped to the owning dwm process and exits at logout,
including when dwm was launched through `startx`.

Power settings are managed from Control Center -> Power. Out of the box
the screen turns off after 10 minutes idle and the desktop
locks: lyona sets light-locker to lock 5 seconds after the screen blanks and on
suspend, and starts it. Changing anything there writes `power.conf`, which is
then authoritative and persists screen DPMS state, display-off timing, and
automatic idle and suspend locking. Startup reapplies it (or the defaults)
before background session services are launched. Manual locking remains
available when automatic locking is disabled. The screen locker runs only
while automatic locking is enabled or for the duration of an explicit manual
lock, so DPMS display-off events remain independent from locking. External
`loginctl lock-session` requests are forwarded to `dwm-lock` by an
event-driven session listener. Until `power.conf` exists, lyona never stops or
disables a locker it did not start.

### Modifier Syntax

Use space-separated modifiers: `"SUPER"`, `"SUPER SHIFT"`, `"SUPER CTRL"`, `"SUPER CTRL SHIFT"`.

### Available Functions

| `func` | Parameters | Description |
|--------|-----------|-------------|
| `spawn` | `exec=[...]` or `cmd="..."` | Run a program |
| `killclient` | — | Close focused window |
| `zoom` | — | Promote/demote master |
| `focusstack` | `i=1` or `i=-1` | Focus next/prev window |
| `movestack` | `i=1` or `i=-1` | Reorder in stack |
| `incnmaster` | `i=1` or `i=-1` | Change master count |
| `setmfact` | `f=0.05` or `f=-0.05` | Resize master area |
| `setcfact` | `f=0.25` / `f=-0.25` / `f=0.00` | Resize window slot |
| `setlayout` | `layout_idx=0/1/2` | 0=tile, 1=float, 2=monocle |
| `togglefloating` | — | Float/tile window |
| `fullscreen` | — | True fullscreen |
| `togglefakefullscreen` | — | Fullscreen with bar |
| `togglebar` | — | Show/hide bar |
| `focusmon` | `i=1` or `i=-1` | Focus monitor |
| `tagmon` | `i=1` or `i=-1` | Send window to monitor |
| `view` | `ui=-1` = all tags | Switch tag |
| `quit` | — | Exit dwm |

### Keys Typed Before a Window Opens

A binding that opens a window can hold the keys typed straight after it until
that window appears, so they do not go to the window you were in:

```toml
  { mod="SUPER", key="r", desc="App launcher", func="spawn",
    exec=["lyona-shell", "launcher", "toggle"], hold_keys="dwm launcher" },
```

`hold_keys` is text a window's title, class or instance contains. dwm grabs
the binding's key synchronously, so from the moment it goes down the X server
queues the keys typed after it, however busy the machine is; once a matching window maps and has the focus, dwm lets them go and
they reach it in the order typed, dwm's own hotkeys included (Super+R again
closes the launcher, Escape dismisses it). The hold lasts at most one second:
if no matching window appears by then, the keys go where they would have gone
without it, late. A window that is already open is not waited for (the
binding usually closes it), and when another program has the keyboard
grabbed, nothing is held. The default Super+R binding has it; the installer's
hotkeys migration adds it to a Super+R line still exactly as shipped.

### Tag Bindings

Tag bindings auto-generate all four variants (switch, toggle-view, move, toggle-tag):

```toml
tag_keys = [
  { key="1", tag=0 },
  { key="2", tag=1 },
]
```

---

## Notes on XDG Autostart

Recommend using Flatpak to install programs on startup:

```sh
flatpak install flathub io.github.flattool.Ignition
```

or you can create your own .desktop file in ~/.config/autostart/

`set-refresh.desktop` Example:

```ini
[Desktop Entry]
Type=Application
Exec=xrandr --output HDMI-0 --primary --mode 1920x1080 --pos 0x0 --rotate normal --rate 120 --output DP-0 --off --output DP-1 --off --output DP-2 --off --output DP-3 --off --output DP-4 --off --output DP-5 --off
Hidden=false
X-GNOME-Autostart-enabled=true
Name=Set Refresh
```
