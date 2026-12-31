---
title: "How lyona Works"
description: "A plain guide to the window manager, the Quickshell panel, live configuration, the helper commands and multi-monitor behaviour."
navLabel: "How It Works"
eyebrow: "Under the hood"
---

# How lyona Works

lyona uses a maintained fork of
[dwm](https://dwm.suckless.org/), a compact window manager for X11. A window
manager controls where application windows appear, how they are arranged, and
which window receives input. Unlike a full desktop environment, upstream dwm
focuses on this core job and is configured primarily in source code.

The dwm community traditionally distributes optional features as source-code
"patches." lyona already integrates and maintains a curated set of those
ideas alongside its own runtime configuration, Quickshell desktop layer,
Settings experience, and system helpers. Users do not need to find or apply
patches themselves.

This page documents the major technical additions to the window-manager core
and how they support the complete desktop experience.

---

## Window Management Patches

### Pertag
Each tag independently remembers its layout, master count, and master/stack sizing. Switching tags restores the previous layout for that tag.

### Cfact
Assign per-window size weights within the stack area. Windows are no longer forced to equal height.

| Keys | Action |
|------|--------|
| `Super` + `Shift` + `H` | Grow this window's slot |
| `Super` + `Shift` + `L` | Shrink this window's slot |
| `Super` + `Shift` + `O` | Reset to equal sizing |

### Movestack
Reorder windows within the stack without using the mouse.

| Keys | Action |
|------|--------|
| `Super` + `Shift` + `J` | Move window down |
| `Super` + `Shift` + `K` | Move window up |

### Window Swallowing
When a GUI application is launched from a terminal, it replaces the terminal in the layout. Closing the app brings the terminal back.

Controlled by the rules in `~/.config/lyona/window-rules.toml`, which apply when you save the file:
```toml
{ class="kitty", isterminal=1 },
```

### Fullscreen (3-State)
Three fullscreen modes available:

| Mode | Keys | Description |
|------|------|-------------|
| True fullscreen | `Super` + `M` | The focused window only: hides the bar, takes the full screen |
| Fake fullscreen | `Super` + `Shift` + `Y` | Looks fullscreen, bar still usable |
| Monocle layout | none (the Control Center's Window layout row) | A layout, for the tag: one window at a time, bar visible |

---

## Bar & EWMH

### Quickshell Integration
The managed Quickshell layer reads dwm workspace and active-window state through
EWMH-compatible helpers so the panel stays synchronized with X11 state.
The Control Center includes a Power page for screen DPMS and automatic locking
settings backed by `${XDG_CONFIG_HOME:-$HOME/.config}/lyona/power.conf`.

### EWMH Compliance
Implements `_NET_WM_STATE`, `_NET_CURRENT_DESKTOP`, `_NET_NUMBER_OF_DESKTOPS`, and related atoms so external tools and taskbars work correctly.

### System Tray
The Quickshell panel shows the tray icons; dwm has no tray of its own.

---

## Visual

### Noborder
When only one window is visible on a tag, its border is automatically removed for a cleaner look. Borders return when a second window appears.

### Cursor Warp
When focus moves to a different window or monitor (via keyboard), the mouse cursor warps to the center of the newly focused window.

---

## Live Configuration

### TOML Hotkeys (`hotkeys.toml`)
Keybindings are parsed from `~/.config/lyona/hotkeys.toml` at runtime. Edit and save — bindings update without recompiling or restarting dwm.

### TOML Themes (`themes.toml`)
Colors for dwm, terminal, GTK, and Qt are sourced from `~/.config/lyona/themes.toml`.
Save the file to apply a new theme instantly across supported apps.

---

## Scripts & Utilities

| Script | Description |
|--------|-------------|
| `dwm-controlcenter` | Quickshell control center (`Super`+`F1`) |
| `lyona-shell` | Opens a part of the shell: `launcher toggle`, `overview toggle`, `controlcenter open\|toggle\|openKeybinds`, `clipboard toggle`, `panel keyboard`, `settings open\|close\|toggle\|refresh\|status`, `power toggle`, `power confirm logout\|reboot`. The default keybinds call it; use it in your own `hotkeys.toml` rather than Quickshell's IPC, which can change between releases |
| `dwm-keybinds` | Opens the keybind viewer (`Super`+`/`) |
| `dwm-quickshell-launcher` | Indexes desktop entries and launches ChatGPT with a native-first web fallback |
| `dwm-screenshot` | Cursor-free `maim` wrapper (screen, full, gui, clip modes) |
| `dwm-settings-theme` | Previews, applies, resets, and recovers theme selection transactionally |
| `theme-apply.sh` | Converges the active theme from user or managed `themes.toml` across supported apps |
| `webapp-create` | Creates a web app shortcut |
| `webapp-launch` | Opens a URL in a web app window, or a web page in the default browser when no Chromium-family browser is installed |
| `autostart.sh` | Runs programs on dwm start |
| `check-deps.sh` | Checks all required dependencies |
| `disable-powersaving` | Disables DPMS and screen blanking |

---

## Multi-Monitor

The nine tags are shared out between the monitors: with two, the first has 1-5
and the second 6-9
([Tags with more than one monitor](getting-started.md#tags-with-more-than-one-monitor)). Windows can be moved
between monitors with `Super` + `Shift` + `,`/`.`.
