# Shell State Protocol

How dwm and the managed Quickshell shell share state, beyond standard EWMH:
dwm's own root-window properties, and the DPI state file Settings writes.
Changing any of these is a change to both sides; keep this document, `dwm.c`,
`scripts/dwm-quickshell-state` and the QML that reads them in step (Sync
Sprint 16 R16-51).

## X root-window properties

dwm sets these on the root window. `dwm-quickshell-state watch` follows them,
and each client's title, class and tag, through one `dwm-xwatch` process
(`PREFIX/lib/lyona/dwm-xwatch`, which prints `root PROPERTY` or `window 0xID`
for each change), re-reads only what changed, and prints the shell's state
lines; QML never reads X itself. Only when `dwm-xwatch` is missing, or cannot
watch the display (it never prints `ready`), does it fall back to one
`xprop -spy` per window. A burst of changes is one rebuild, and rebuilds are at
least 200 ms apart. When its watcher ends (`dwm-xwatch`, or the fallback's root
`xprop -spy`), `watch` exits, and the shell's `WatchedProcess` starts it again.
The standard EWMH properties (`_NET_CURRENT_DESKTOP`, `_NET_CLIENT_LIST`,
`_NET_ACTIVE_WINDOW`, `_NET_WM_DESKTOP` and the others) are read the same way
and are not repeated here. `_NET_CLIENT_LIST` lists each monitor's bar and tray
(docks) with the clients; `dwm-quickshell-state` leaves windows whose first
`_NET_WM_WINDOW_TYPE` is `_NET_WM_WINDOW_TYPE_DOCK` out of `windows=`, `apps=`
and `occupied=`, and reads such a window again when its type changes.

"Logical monitor index" is the monitor's position in dwm's monitor order, the
order the shell's panels use. A tag index is 0 to 8.

| Property | Type | Written by dwm when | Value |
| --- | --- | --- | --- |
| `_DWM_MONITOR_DESKTOPS` | `INTEGER`, 5 per monitor | the selected tag changes on any monitor, or monitors change | for each monitor, by logical index: x, y, width, height, and its first selected tag |
| `_DWM_MONITOR_TAGMASKS` | `CARDINAL`, 1 per monitor | monitors change; only when a mask changes (#583) | for each monitor, by logical index: the tags it owns, bit N for tag N (2 monitors: `31, 480`, tags 1-5 and 6-9). The bridge prints `monitor_tagmasks=31,480`, and the panel and the overview show these tags. Unset by a dwm from before 2026.12.0-beta.1, still running until logout after an update: the panel then works the split out itself (`DwmStateWindows.js`, the #550 rule) |
| `_DWM_SELECTED_MONITOR` | `CARDINAL`, 1 | the selected monitor changes | the selected monitor's logical index |
| `_DWM_MONITOR_WINDOWS` | `WINDOW`, 1 per monitor | any monitor's selected window changes, or monitors change | for each monitor, by logical index: its selected window, or 0 (None) when it has none. Each panel names its own monitor's window from it (`dwm-quickshell-state`'s `monitor_windows=`) |
| `_DWM_LAYOUT` | `CARDINAL`, 1 | the selected monitor's layout changes | an index into dwm's `layouts[]` |
| `_DWM_FULLSCREEN_MONITORS` | `CARDINAL`, 0 or more | a window enters or leaves fullscreen | the logical indexes of the monitors showing a fullscreen window; empty when none |
| `_DWM_KEYBOARD_GROUP` | `CARDINAL`, 2 | the active XKB group or the number of groups changes; only when a value changes (#470) | the active group from 0, and the number of groups (1-4). dwm follows XKB state events for the group only, and re-reads the count on a keymap change (`setxkbmap`). Unset when the server has no XKB. The bridge prints `keyboard_group=GROUP\|COUNT` |
| `_DWM_KEYBOARD_SYMBOLS` | `UTF8_STRING` | the keymap's symbols name changes (#470) | the keymap's symbols name, such as `pc+us+de:2+inet(evdev)`. The bridge names the groups from it (`keyboard_layouts=US\|DE`): the first part after `pc` is group 1, a part ending `:N` is group N, `us(intl)` is `US`; a group it cannot name gets its number |
| `DWM_TAG_UPDATE` | `CARDINAL`, 1 | any window's tags change | a sequence number, increased each time; its value means nothing, a change means "read `_NET_WM_DESKTOP` again" |

A write does not always mean a change: dwm writes `_DWM_LAYOUT`,
`_DWM_MONITOR_WINDOWS`, `_DWM_FULLSCREEN_MONITORS` and the two keyboard properties only when they change, but may write the others again
with the same value, so a reader compares before acting.

### Read by Settings, not the state bridge

The state bridge does not watch this property: Settings > Appearance > Layout
reads it through `dwm-layout-settings watch` only while that section is open
(#479). Changes go the other way through the user's `layout.toml`, which dwm
reloads; there is no request property.

| Property | Type | Written by dwm when | Value |
| --- | --- | --- | --- |
| `_DWM_LAYOUT_SETTINGS` | `CARDINAL`, 5 | the selected monitor, its tag, or that tag's master size, master count or gap changes; only when a value changes | the logical monitor index (as `_DWM_SELECTED_MONITOR`), the tag 1-9 (0 while several tags are shown), the master size in percent (5-95), the master count and the tile gap in pixels |

### On dwm's own windows

Set on windows dwm creates, not on the root window, for tests and tools that
look for them; the shell does not read it.

| Property | Type | Written by dwm when | Value |
| --- | --- | --- | --- |
| `_DWM_TITLEBAR_FOR` | `WINDOW`, 1 | a floating window's title strip is created (#496: `titlebars = 1` in `themes.toml`) | the client window the strip belongs to. The strip is an override-redirect window of class `DwmTitlebar`, not a client: it is in no client list, and it goes when its window does or title bars are turned off |

### Requests from the shell

| Property | Type | Set by | Effect |
| --- | --- | --- | --- |
| `_DWM_SET_LAYOUT` | `CARDINAL`, 1 | `dwm-quickshell-state layout INDEX` (the panel's layout switcher) | dwm reads it, deletes it, and applies `layouts[INDEX]` to the selected monitor, as the layout key would. An index out of range, or a value of another type or length, is ignored. |
| `_DWM_SET_KEYBOARD_GROUP` | `CARDINAL`, 1 | `dwm-quickshell-state keyboard next\|prev\|GROUP` (a click on the panel's keyboard layout pill) | dwm reads it, deletes it, reads the server's current group and locks the next group (256, wrapping), the previous one (257, wrapping), or group 0-3 (one past the last is the last). The group already active is not set again. Another value, type or length, or a server without XKB, is ignored. The helper waits until dwm has deleted it (at most 2 seconds, else it fails), so the panel sends one request at a time and drops the clicks still waiting when one fails. |

**Which way a change goes into dwm (#529).** A change to live state, one dwm
keeps only for this session, is a request property like the two above: the
shell sets it, dwm applies it and deletes it, and nothing is written to disk.
A saved default, one that must survive a login, is a value in a user TOML file
(`layout.toml`, `themes.toml`, `hotkeys.toml`, `window-rules.toml`), written
by an unprivileged helper or by hand and hot-reloaded by dwm. For `layout.toml`
dwm applies only the values whose saved setting changed, so a live tweak to
another value survives a save (#515). One Settings section can use both: in Appearance > Layout,
the Tile/Floating/Monocle choice is a request and is not saved, while master
size, count and gap are saved in `layout.toml`. A new control picks its path
by this rule.

The panel declares itself the bar with the standard strut: a dock
(`_NET_WM_WINDOW_TYPE_DOCK`) that reserves space at the top or bottom of its
screen (`_NET_WM_STRUT_PARTIAL`, or `_NET_WM_STRUT`), which Quickshell sets for a
`PanelWindow`'s `exclusiveZone`. dwm takes that dock, and only that, as the
monitor's bar, and keeps windows clear of it; a dock that reserves nothing (a
notice, a banner) is shown but neither the bar nor a managed window (#322).

The shell also uses the standard `_NET_ACTIVE_WINDOW` client message, with two
lyona-specific effects:

| Sent by | Source indication | Effect in dwm |
| --- | --- | --- |
| A pager: the overview, the panel's running apps (`dwm-quickshell-state focus`, `xdotool windowactivate`) | 2 | Shows the window's tag on its monitor and focuses it (`activateclient()`). From an application (source 1 or 0) it only marks the window urgent, so no window steals the focus. |
| A viewable override-redirect window: a Quickshell popup (launcher, keybind viewer, Control Center) asking for the keyboard (`requestActivate()`) | any | dwm gives that window the input focus and leaves it there while it is mapped; the selected client gets the focus back when the window unmaps or is destroyed (`focusoverridewindow()`, `untrackoverridewindow()`), also when the popup took the keyboard itself or closed before dwm read its request and the focus reverted to nothing (`refocusreverted()`, #395). |

Any X client can set a root property or send these messages; that is the same
trust as the EWMH client messages dwm already accepts.

## DPI state file

`dwm-settings-display` publishes the session's DPI whenever it applies one
(start-up, a change in Settings, a reset), and the shell scales to it
(`shell.qml`, `Theme.applyDisplayDpi`). The shell watches the file; it never
calls the helper for this.

- **Path:** `$XDG_RUNTIME_DIR/dwm-settings-display/dpi.current`. The directory
  is the user's, mode 0700; the file is mode 0600, replaced whole (written
  beside it, then renamed), so a reader never sees half of it.
- **Format:** tab-separated lines:

  ```text
  dpi-state-protocol	1
  dpi	DPI
  ```

  `DPI` is an integer from 72 to 384; a value outside that range means 96.
  With no file the shell uses 96, and a file without the version 1 header is
  ignored, leaving the scale as it was.

## Other shell protocols

The shell's other helpers have their own versioned contracts:

- [Audio provider protocol](AUDIO-PROTOCOL.md): `dwm-quickshell-controls
  audio-snapshot` (`audio-protocol 1`), read by `ControlsModel.qml`.
- [Connectivity provider protocol](CONNECTIVITY-PROTOCOL.md):
  `dwm-quickshell-network snapshot` and `dwm-quickshell-controls
  bluetooth-snapshot` (`connectivity-protocol 1`), read by the Network and
  Bluetooth models.
- [Session action contract](SESSION-ACTIONS.md): lock, logout, suspend,
  reboot and shutdown through `PowerMenuModel.qml`.
