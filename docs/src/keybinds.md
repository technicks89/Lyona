---
title: "Keybindings"
description: "Every default key: launchers, windows, layouts, tags, monitors, screenshots, media and the session, and how to change them."
navLabel: "Keybindings"
eyebrow: "Reference"
---

# Keybindings

> Press <kbd>Super</kbd> + <kbd>/</kbd> inside dwm to open a live Quickshell
> keybind viewer.

**MODKEY** = <kbd>Super</kbd> (Windows key) in the shipped `config.h`.

Bindings are defined in `~/.config/lyona/hotkeys.toml` and reload instantly on save — no recompile needed.

---

## Launchers

| Keys | Action |
|------|--------|
| `Super` + `R` | App launcher (Quickshell) |
| `Super` + `V` | Clipboard history: off until you turn capture on in it ([privacy](https://github.com/technicks89/Lyona/blob/main/docs/CLIPBOARD-PRIVACY.md)) |
| `Super` + `O` | Window overview: every window on every tag ([Getting Started](./getting-started.md#the-window-overview)) |
| `Super` + `X` | Terminal (Ghostty, kitty or xfce4-terminal, by the GPU) |
| `Super` + `E` | File manager |
| `Super` + `B` | Browser |
| `Super` + `/` | Keybind viewer |
| `Super` + `F1` | Control Center |
| `Super` + `Alt` + `F1` | Control Center (the same, for keyboards where `Super` + `F1` is taken) |
| `Ctrl` + `Alt` + `Tab` | The keyboard onto the panel ([below](#the-panel-from-the-keyboard)) |
| `Super` + `Shift` + `W` | A random wallpaper from `~/Pictures/backgrounds` |
| `Super` + `Shift` + `R` | Restart Quickshell |

## Screenshots

| Keys | Action |
|------|--------|
| `Super` + `P` | Screenshot active monitor (cursor omitted) |
| `Super` + `Shift` + `P` | Screenshot selection → file |
| `Super` + `Ctrl` + `P` | Screenshot selection → clipboard |

All `dwm-screenshot` capture modes omit the mouse cursor.
`maim` region captures start selection immediately without a monitor chooser.
The active-monitor shortcut uses the monitor under the pointer. Clipboard
captures are PNG selections owned by `xclip`, while captures saved to disk use
JPEG in the `Screenshots` folder of your Pictures folder, normally
`~/Pictures/Screenshots`. The lightweight capture flow intentionally has no annotation toolbar.

## Applications and Web Apps

| Keys | Action |
|------|--------|
| `Super` + `A` | ChatGPT |
| `Super` + `Shift` + `A` | Gemini |
| `Super` + `Shift` + `X` | X/Twitter — new post |
| `Super` + `W` | Looking Glass client, full screen, for a virtual machine with a passed-through GPU. No lyona profile installs `looking-glass-client`; without it, the key says so in a notification |
| `Super` + `Ctrl` + `R` | Restart Proton and Steam |

`Super` + `A` opens an installed ChatGPT desktop application when one is
available and falls back to the ChatGPT web app otherwise. The application
launcher hides the ChatGPT web entry while a native desktop entry is installed.

The web apps open in a window of their own when the default browser is a
Chromium-family one, or when Helium or Chromium is installed. With any other
browser, such as LibreWolf or Firefox, they open as an ordinary page.

## Window Management

| Keys | Action |
|------|--------|
| `Super` + `J` | Focus next window |
| `Super` + `K` | Focus previous window |
| `Super` + `Shift` + `J` | Move window down in stack |
| `Super` + `Shift` + `K` | Move window up in stack |
| `Super` + `Return` | Move window to the main area |
| `Super` + `Q` | Close window |
| `Super` + `I` | One more window in the main area |
| `Super` + `D` | One fewer window in the main area |
| `Super` + `H` | Narrower main area |
| `Super` + `L` | Wider main area |
| `Super` + `Shift` + `H` | Taller window in the stack |
| `Super` + `Shift` + `L` | Shorter window in the stack |
| `Super` + `Shift` + `O` | Even out the stack heights |

## Layouts

| Keys | Action |
|------|--------|
| `Super` + `T` | Tiling layout |
| `Super` + `F` | Floating layout |
| `Super` + `M` | Fullscreen the focused window (not a layout) |
| `Super` + `Space` | Toggle floating for window |
| `Super` + `Shift` + `M` | Toggle floating for window |
| `Super` + `Shift` + `Y` | Fullscreen inside the window (the window keeps its size) |
| `Super` + `Shift` + `B` | Toggle bar visibility |

The monocle layout (one window at a time, the bar visible) has no default key:
choose it in the Control Center's **Window layout** row.

Floating a tiled window with `Super` + `Space` (or `Super` + `Shift` + `M`)
pops it out of its tile at 85 percent of the tile's
size, centered on it and kept inside the work area, so the change is visible.
A window whose minimum size is larger than the work area keeps that size,
starting at the work area's top-left corner and extending past it. Toggle
again to return it to the tile. `Super` + `F` applies the same shrink to
each visible tiled window when it switches to the floating layout, including
from monocle, and `Super` + `T` retiles them. Choosing the floating layout
again leaves the sizes alone, and windows already floated individually keep
their size and position. Fixed-size windows are never resized. Mouse dragging
and resizing keep the geometry they start from.

## Tags (Workspaces)

| Keys | Action |
|------|--------|
| `Super` + `1`–`9` | Switch to tag |
| `Super` + `Ctrl` + `1`–`9` | Also show tag alongside current |
| `Super` + `Shift` + `1`–`9` | Move window to tag |
| `Super` + `Ctrl` + `Shift` + `1`–`9` | Also show window on that tag |
| `Super` + `0` | Show windows from all nine tags; `0` is not a tag |
| `Super` + `Tab` | Previous tag |

## Multi-Monitor

| Keys | Action |
|------|--------|
| `Super` + `,` | Focus left monitor |
| `Super` + `.` | Focus right monitor |
| `Super` + `Shift` + `,` | Send window to left monitor |
| `Super` + `Shift` + `.` | Send window to right monitor |

## Media Keys

| Keys | Action |
|------|--------|
| `XF86AudioRaiseVolume` | Volume up |
| `XF86AudioLowerVolume` | Volume down |
| `XF86AudioMute` | Mute toggle |
| `XF86MonBrightnessUp` | Brightness up |
| `XF86MonBrightnessDown` | Brightness down |

## Session & Power

| Keys | Action |
|------|--------|
| `Super` + `Ctrl` + `L` | Lock the screen |
| `Super` + `Ctrl` + `Q` | Power menu |
| `Super` + `Shift` + `Q` | Log out: opens the power menu at its confirmation |
| `Super` + `Ctrl` + `Shift` + `Q` | Quit dwm at once, without asking; for when the shell is not running |
| `Super` + `Ctrl` + `Shift` + `R` | Reboot: opens the power menu at its confirmation |
| `Super` + `Ctrl` + `Shift` + `S` | Suspend. A notification says so when the computer cannot, as a Raspberry Pi 4 |

An update adds the lock key to an existing `hotkeys.toml` only when nothing else
uses `Super` + `Ctrl` + `L` and the Suspend line is still as Lyona shipped it.
Otherwise add it yourself, inside `keys = [ ... ]`. If something else uses that
key, change or remove its line first, or pick another key here: two lines with the
same key both run.

```toml
  { mod="SUPER CTRL", key="l", desc="Lock the screen", func="spawn", exec=["dwm-quickshell-controlcenter", "session-action", "lock", "--notify"] },
```

## Mouse

| Action | Function |
|--------|----------|
| `Super` + Left drag | Move window |
| `Super` + Right drag | Resize window |
| Click a tag in the panel | Switch to that tag |

## The Panel from the Keyboard

`Ctrl` + `Alt` + `Tab` moves the keyboard onto the panel of the focused
monitor, starting at the Lyona logo; pressed again, it moves it back.

| Keys | Action |
|------|--------|
| `Tab` or `Right` | Next item: the logo, each tag, the clock, the running apps, the tray icons, then the pills on the right |
| `Shift` + `Tab` or `Left` | Previous item |
| `Home` | Back to the logo |
| `Enter` or `Space` | What a click does: shows the tag, focuses the app, opens the pill's popup |
| `Up` / `Down` on the volume pill | Volume up / down |
| `Menu` or `Shift` + `F10` on a tray icon | Its menu, as a right-click; in it, `Up` / `Down` move, `Enter` or `Right` opens an entry or submenu, `Left` goes back |
| `Escape` | The keyboard back to the window you were in |

A popup opened this way gives the keyboard back to the panel, on the same
item, when it closes with `Escape`. A click on a window or the desktop ends it
all and focuses what you clicked, as it always does. While a fullscreen window
covers the monitor, the panel is hidden under it and the key does nothing.

---

## Customizing Keybinds

Edit `~/.config/lyona/hotkeys.toml` — changes take effect on save, no recompile required. The repository's `config/hotkeys.toml` is only the default a new account starts from.

```toml
[vars]
terminal = "dwm-terminal"

keys = [
  { mod="SUPER SHIFT", key="f", desc="LibreWolf", func="spawn", exec=["librewolf"] },
]
```

See the comments in `hotkeys.toml` for a full list of `func` values and modifier syntax.

The browser binding uses `dwm-default-apps open`. Configure it with
Settings -> Defaults or with `dwm-default-apps browsers` and
`dwm-default-apps set-browser <desktop-id>`.

The terminal variable defaults to `dwm-terminal`, which opens Ghostty, kitty or
xfce4-terminal, whichever the GPU can run best. Settings -> Defaults can select a
validated installed terminal without changing the `Super`+`X` key record. To
open the optional tmux workspace in every terminal, set `DWM_TMUX=1` in the
session environment.

An update adds the `Super`+`V` clipboard history binding only when `Super`+`V`
is free and your `Super`+`R` launcher line is still one of the shipped
defaults, and says so when it could not. Clipboard History is also in the
command menu either way. To give it a key, add this line to the `keys` list:

```toml
{ mod="SUPER", key="v", desc="Clipboard history", func="spawn", exec=["lyona-shell", "clipboard", "toggle"], hold_keys="dwm clipboard" },
```
