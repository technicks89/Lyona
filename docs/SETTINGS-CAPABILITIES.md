# Settings Capability Inventory

<!-- markdownlint-disable MD013 -->

This document is the Settings capability inventory. It records the platform,
display, input, connectivity, audio, and power providers built on the unified
Settings surface. It is an implementation map of current and delegated
interfaces, not a promise that every listed operation is ready to expose in
Settings.

`SPEC.md` and `ROADMAP.md` remain authoritative. The completed application,
helper, authorization, packaging, and validation contracts are recorded in
`docs/SETTINGS-PLATFORM.md` and apply before new settings mutations are
implemented.

## Capability Classes

Every Settings operation uses exactly one primary class:

| Class | Meaning |
| --- | --- |
| Read-only | State is readable without changing user or system state. |
| User-session | The invoking user owns the mutation and no elevation is required. |
| Privileged | A system mutation requires confirmation and a narrow, installed, root-owned helper. |
| Delegated | A trusted service or platform tool owns the operation and its authorization. |
| Unsupported | No suitable provider contract exists yet. The UI must explain or hide it. |

An operation does not become safe for Settings merely because an existing
script can run it. QML may pass documented arguments to a fixed helper action,
but it must not construct shell commands or request elevation for repository,
XDG, or other user-writable helper copies.

## Planned Section Ownership

This table maps every planned Settings section to the current owner and the
provider work still required.

| Section | Current owner and state source | Current mutation path | Class coverage | Failure and fallback | Validation |
| --- | --- | --- | --- | --- | --- |
| Displays | `dwm-settings-display` over `dwm-display-setup` and RandR state from `xrandr` | Complete timed RandR preview, named profiles, and allowlisted managed-fragment install/rollback | Read-only, user-session, privileged | Malformed or missing RandR fails only Displays; unsupported drivers report anti-tearing unavailable; persistence is restricted without the installed helper and polkit | `make check-display-setup check-settings check-quickshell-settings-xvfb`; real multi-monitor preview/rollback and Xorg restart |
| Input | `dwm-settings-input` over XInput/libinput, `setxkbmap`, and udev hotplug events | Timed per-device preview, reset, XDG persistence, idempotent session-start apply, and debounced hotplug replay | Read-only, user-session | Unsupported properties are reported per stable device; disconnects are skipped without affecting other devices or sections | `make check-settings check-quickshell-settings-xvfb`; representative real keyboard/pointer checks |
| Network and VPN | `dwm-quickshell-network` over NetworkManager's `nmcli`; event stream from `nmcli monitor` | NetworkManager connection activation/deactivation; `nm-connection-editor` for advanced flows | Read-only, delegated | The snapshot's provider is `unavailable` when NetworkManager or `nmcli` is absent; hide the editor action when unavailable | `make check-quickshell-network`; NetworkManager runtime exercise |
| Bluetooth | `dwm-quickshell-controls` over `bluetoothctl` and the BlueZ daemon | BlueZ power, scan, pair/trust/connect, and disconnect operations | Read-only, delegated | The snapshot's provider is `unavailable` when BlueZ is absent, and its adapter support when there is no adapter | `make check-quickshell-controls`; real adapter/device check |
| Audio and media | Native `Quickshell.Services.Pipewire` signals with a versioned `pactl` inventory fallback; `playerctl --follow` for media | Output/input defaults, volume and mute, application streams, and MPRIS media actions | Read-only, user-session | Native signals remain authoritative; audio inventory, media, and Bluetooth fail independently | `make check-quickshell-controls check-quickshell-audio`; live PipeWire and MPRIS exercise |
| Power and session | Shared Power and session-action models over versioned helper records, UPower, Power Profiles D-Bus, logind, `xset`, `gsettings`, and light-locker | Delegated profile and session actions; user `power.conf`, DPMS, and lock policy; cleanup-aware DWM logout | Read-only, user-session, delegated | Capabilities fail independently; destructive actions share confirmation, origin attribution, overlap rejection, and exact accepted-result checks | `make check-quickshell-power check-quickshell-session-actions check-quickshell-controlcenter check-lock check-quickshell-settings-xvfb`; real X11 and available hardware/service checks |
| Defaults and autostart | Versioned `dwm-default-apps` and `dwm-xdg-autostart` providers over XDG tools and desktop entries | Browser, terminal, file-manager, MIME, and next-login autostart overrides with verified recovery | Read-only, user-session | Invalid entries fail per item; mutations reject unsafe paths, preserve unrelated state, verify convergence, and never edit vendor files | `make check-default-apps check-terminal check-xdg-autostart check-quickshell-defaults-model check-quickshell-settings-xvfb` |
| Appearance and accessibility | Versioned `dwm-settings-appearance` theme snapshot and bounded asset inventory; `dwm-settings-wallpaper`; `dwm-settings-font`; five `settings-protocol 1` accessibility capability records from bounded font, D-Bus notification-owner, and XInput probes; `Theme.qml`, `dwm-quickshell-controlcenter`, `theme-apply.sh`, `feh`, and delegated `nwg-look` | User theme, wallpaper, managed-shell font, and text-scale state; toolkit config; external GTK tool | Read-only, user-session, delegated, unsupported | Invalid theme records and unavailable assets are attributed per capability; theme, wallpaper, and managed-shell font controls provide bounded preview and recovery, cursor, icon, GTK, and Qt overrides have their own bounded-preview contract through `dwm-settings-toolkit`; text scaling reflects the same font provider, while contrast, reduced motion, notification, and input-accessibility discovery report current policy gaps until dedicated mutation lands | `make check-appearance check-settings check-quickshell-controlcenter check-quickshell-qml`; nested-X11 appearance lifecycle |
| Layout | `LayoutSettingsModel.qml`, owned by `SettingsModel` (#530): `_DWM_LAYOUT_SETTINGS` from dwm, watched by `dwm-layout-settings watch` while Appearance shows (#479); title bars from `dwm-settings-theme titlebars-status` (#534) | `dwm-layout-settings set` writes `~/.config/lyona/layout.toml` (master size, count and gap per monitor and tag), which dwm hot-reloads, applying only the values that changed (#515); the Tile/Floating/Monocle choice is a live `dwm-quickshell-state layout` request and is not saved; title bars through `dwm-settings-theme titlebars`, which changes only those two `themes.toml` keys under the theme mutation lock | Read-only, user-session | Out-of-range or malformed entries are ignored per value; a dwm that has not published the property says so; the previous file is kept as `layout.toml.bak` | `make check-layout-settings check-layout-settings-xvfb check-quickshell-layout-settings-model-xvfb` |
| Fingerprint | `dwm-settings-fingerprint status` over fprintd (D-Bus) and `lyona-fingerprint-pam status` (#483); listed with a reader, or while a use is on (#522) | Enroll and delete through fprintd's clients and polkit policy; uses through `pkexec` and the installed root helper `dwm-settings-fingerprint-root`, which runs `lyona-fingerprint-pam` against `/etc/pam.d/{lightdm,polkit-1,sudo}` | Read-only, delegated, privileged | Every PAM change keeps the password working (`-auth sufficient`); originals kept root-only in `/var/lib/lyona/fingerprint`; lines added outside Lyona are reported and left alone by enable and disable, including a `pam_fprintd` line in a stack the file pulls in (`include`, `substack` or `@include`, followed to any depth, at most 32 files, in `/etc/pam.d` then `/usr/lib/pam.d`; an included stack that cannot be read counts as one, a missing one is skipped), and `remove-external` removes them only when asked, after keeping a copy in `/var/lib/lyona/fingerprint`; status reports when `/etc/pam.d/polkit-1` differs from polkit's own file (#524); while any use is on or external, a polkit rule makes enrolling ask for the administrator password (#535), written before `enable` changes a PAM file, with every change and the rule's sync under one lock | `make check-fingerprint-pam check-settings-fingerprint check-quickshell-fingerprint-settings-xvfb` |
| System and diagnostics | `dwm-system-health` structured snapshots and the full-screen health window; `lyona-update`/`lyona-version` versioned protocols for the update surface; `dwm-system-management` (Arch package updates and regional/account/printer/source management, ported from upstream — see [`UPSTREAM-SYNC.md`](sprints/UPSTREAM-SYNC.md#where-things-stand)) | Allowlisted user repairs; installed-helper privileged repairs; selected trusted-tool entry points; `lyona-update check/apply/rollback/set-channel` with one confirmed privileged install step; `dwm-system-management`'s PackageKit-mediated update install and delegated regional/account/printer/source actions | Read-only, user-session, privileged, delegated | Authorization denial produces a restricted partial report; high-risk administration stays delegated; an unreachable update server reports offline rather than an error, and a declined or failed privileged install step leaves a staged, verified, uninstalled update; `dwm-system-management` provides through `SYNC-P1`'s protocol-minor staging table, never advertising a not-yet-implemented capability as `unsupported` (a status, not a class) | `make check-system-health check-quickshell-health-xvfb check-lyona-update check-quickshell-update-model check-system-management check-quickshell-system-management` |

## Existing Operation Inventory

### Control Center and Shell

| Operations | Owner and interface | Class | Settings disposition |
| --- | --- | --- | --- |
| Open/close pages, show/hide panel widgets | One root `PanelSettingsModel.qml` over versioned `dwm-panel-settings` state; Control Center delegates to it | User-session | Workspace, volume, Bluetooth, network, and power visibility is shared by every monitor and Settings. Absent or invalid state safely reads as all-on; atomic set/reset refuses unsafe or concurrent replacement. |
| System summary, theme list, keybind list, power status | `dwm-quickshell-controlcenter info`, `themes`, `keybinds`; `dwm-settings-power power-status`; tab-separated records | Read-only | Keep as internal interfaces until a future owning phase versions their output and error contracts. |
| Restart Picom or Quickshell, toggle compositor, reload wallpaper | `dwm-quickshell-controlcenter action` with fixed action names | User-session | Keep allowlisted; surface missing-tool and process failures instead of unconditional success. |
| Dependency check and installer | Fixed Control Center actions launched in a terminal | Delegated | Keep as explicit delegated workflows, not background Settings mutations. |
| Open wallpaper folder or GTK settings | `xdg-open` or `nwg-look` through fixed actions | Delegated | Expose only when the target tool is available. |
| Restart NetworkManager | Fixed action delegates to `dwm-system-health repair-privileged restart-networkmanager`, which polkit authorizes for the root-owned installed health helper | Privileged | The health helper's allowlisted repair, the same one System Health offers; nothing is elevated from a checkout or user copy. |
| Lock, logout, suspend, reboot, shutdown | One root `PowerMenuModel.qml` uses the fixed `session-action` helper protocol | User-session for lock/logout; delegated for suspend/reboot/shutdown | Panel and Settings share confirmation, progress, failures, and overlap rejection. Logout signals only the verified current DWM so normal autostop cleanup runs. |

`Commands.qml` currently limits QML to fixed helper names and argv actions.
The Settings application may reuse this pattern only for documented helper
contracts. It must not add a generic command runner or a generic elevated
action.

### Displays

| Operations | Owner and state/mutation path | Class | Failure and safety behavior |
| --- | --- | --- | --- |
| Profile directory/list/current/template | `dwm-display-profile`; XDG profile files and `xrandr --query` | Read-only | Missing profiles produce an empty list; missing RandR is an actionable error. |
| Detect outputs, modes, drivers, TearFree, and NVIDIA Full Composition Pipeline; show status | `dwm-display-setup detect`, `capabilities`, and `status` | Read-only | Driver-specific features are reported only when the kernel and Xorg drivers are compatible. |
| Generate an Xorg fragment | `dwm-display-setup generate PROFILE` | Read-only | Parses and validates an allowlisted profile grammar without installing it. |
| Apply a saved profile | `dwm-display-profile apply PROFILE` invokes `xrandr` with validated output names/options | User-session | Reject invalid profiles and disconnected outputs; failure leaves persistence unchanged. |
| Timed live preview | `dwm-display-setup preview PROFILE` captures the current RandR layout before apply | User-session | Reverts after timeout or rejection; reports rollback failure explicitly. |
| Settings discovery and profile preview | `dwm-settings-display` version 1 records and section-owned udev watch | Read-only and user-session | QML passes structured argv only; validation and RandR policy stay in `dwm-display-setup`. Apply failure and timeout restore the captured layout, unless it names an output that is no longer connected; Settings then offers Keep current or Discard. A preview whose X server is gone is dropped without applying anything. |
| Persistent install and rollback | `dwm-settings-display-root` writes only the managed Xorg fragment through `pkexec` | Privileged | Requires confirmation, an exact installed libexec path, root ownership, non-writable files, structured records, and a safe caller Xauthority. Denial leaves readable state available. |
| Laptop lid and hotplug layout | `dwm-settings-display lid-sync` and `lid-set`, run by `dwm-lid-watch` (logind `LidClosed`, udev drm changes) on a machine with a built-in display; `follow_lid` in `display.conf` | User-session | Busy (75) while a preview holds the display, and tried again; a matching autorandr profile, or a `default` one, is applied through `autorandr --change` instead of the rules, which apply when autorandr fails. While the watcher runs, with the rules on, it is the only owner of the layout on hotplug: the `block.d` hook `40-lyona-lid-sync` blocks autorandr.service's batch run, and fails open. The watcher stops its lid-sync at logout (#549, #579). |
| X cookie after a host name change | `dwm-settings-display xauth-hostname`, run by `SystemManagementModel` on a hostname change and at shell start | User-session | Adds, under the current host name, only the display's FamilyLocal cookie the X server accepts (each tried alone); nothing while the cookie works, or for a display that is not local (#579). |

### Input

| Operations | Owner and state/mutation path | Class | Failure and safety behavior |
| --- | --- | --- | --- |
| Device/property discovery | `dwm-settings-input discover`; XInput properties plus udev serial/path identity | Read-only | Whitespace and punctuation are tab-safe. Missing acceleration, scrolling, tapping, or per-device repeat is an explicit device-scoped unsupported record. |
| Hotplug watch | `udevadm monitor --subsystem-match=input` for Settings refresh and session replay | Read-only and user-session | Section-owned UI discovery stops on section change; the session watcher debounces add/change events, idempotently reapplies saved values, and exits with its owning dwm process. |
| Preview and persistence | Fixed `preview`, `keep`, `revert`, and `apply-saved` actions | User-session | Every action re-resolves the stable identity. Timeout restores the prior value; disconnected devices cannot redirect a change to another XInput ID. Devices without a stable udev or physical sysfs identity remain session-only. |
| Reset | Fixed `reset` action | User-session | Directly restores and persists the driver's default without creating a preview token. |

### Network and Bluetooth

| Operations | Owner and interface | Class | Failure and lifecycle behavior |
| --- | --- | --- | --- |
| Network status, devices, profiles, Wi-Fi scan | Versioned `dwm-quickshell-network snapshot` records from machine-oriented `nmcli` fields | Read-only | Missing NetworkManager tooling yields unavailable state without affecting other sections. |
| Network change notifications | `dwm-quickshell-network monitor` using `nmcli monitor` | Read-only | The existing shared monitor serves the always-visible panel. A Settings-only watch must stop when its section closes. |
| Connect saved profile, connect Wi-Fi, disconnect device | Fixed `nmcli connection` and `device` actions | Delegated | NetworkManager owns policy and secrets. QML clears passwords after passing them over helper stdin; the helper selects WPA, WPA3, or WEP settings from scan data, uses a mode-0600 temporary `passwd-file`, removes it after activation, and never puts the secret on argv. |
| Enterprise and advanced network editing | `nm-connection-editor` | Delegated | Hide the entry point when the tool is absent. |
| Bluetooth status and known device list | Versioned `bluetooth-snapshot` records from BlueZ ObjectManager D-Bus JSON | Read-only | Daemon, adapter, and operation support are reported separately. |
| Scan, adapter power, pair/trust/connect, disconnect, remove | Fixed `bluetoothctl` actions | Delegated | BlueZ owns device policy. Scan is bounded to eight seconds and explicitly stopped; failures retain the canonical requested address. |

### Audio and Media

| Operations | Owner and interface | Class | Failure and lifecycle behavior |
| --- | --- | --- | --- |
| Default sink/source volume and mute | Native Quickshell PipeWire objects; `pactl`/`wpctl` snapshot fallback | Read-only | Native signals are preferred; no audio polling or repeated subscription processes. |
| Output device list and current default | `dwm-quickshell-controls output-devices` and `output-status` | Read-only | Output is unavailable when neither supported session interface responds. |
| Volume up/down/set, sink mute, default output | Fixed PipeWire/Pulse helper actions | User-session | Arguments are bounded; current streams move only when the selected backend supports it. |
| Microphone status, volume, mute, and input-device selection | Native Quickshell PipeWire source with bounded helper fallback | User-session | Native signals are preferred; mutations are generation-checked and failures remain attributed to Audio. |
| Media state and event stream | `playerctl metadata` and `playerctl --follow` | Read-only | The existing shared stream serves panel controls; section-specific streams must be stopped on close. |
| Play/pause, previous, next | Fixed `playerctl` actions | User-session | Absent players or MPRIS support affect only media controls. |
| Per-application stream volume and mute | Native Quickshell PipeWire stream objects with bounded helper fallback | User-session | Active streams are signal-driven; missing stream support affects only the application-stream list. |

### Power, Defaults, and Appearance

| Operations | Owner and interface | Class | Failure and safety behavior |
| --- | --- | --- | --- |
| DPMS and lock status | Versioned `dwm-settings-power` snapshot over X11 and light-locker state | Read-only | Availability flags keep missing X11 or lock providers from breaking the section. |
| Enable/disable DPMS or auto-lock; set timeouts | Fixed power actions apply through bounded `xset`/`gsettings`, then atomically replace user `power.conf` | User-session | Values are restricted to 60 through 86400 seconds; apply or persistence failure restores prior state and is not reported as saved. |
| Battery and external power | Aggregate UPower display-device and manager properties | Read-only | No battery is an explicit hardware-absent record; it does not hide profile, DPMS, lock, suspend, or lid state. |
| Power profiles | Power Profiles D-Bus properties and fixed allowlisted `ActiveProfile` mutation | Read-only and delegated | Missing service disables profile selection only; the service and polkit retain authorization ownership. |
| Suspend and lid capability | systemd-logind `CanSuspend` and effective lid-policy properties plus UPower lid state | Read-only and delegated | Suspend is exposed through the shared confirmed session model only when available; persistent lid policy remains read-only. |
| Browser, terminal, file-manager, and MIME state/candidates | `dwm-default-apps snapshot` version 1.0 | Read-only | Missing tools and invalid desktop entries fail per role or MIME without inventing defaults. |
| Set or restore an application default | Fixed `set-role`, `set-mime`, `reset-role`, and `reset-mime` actions | User-session | Exact selected associations or the terminal variable change transactionally; recovery refuses to overwrite later external edits. |
| XDG autostart entries | `dwm-xdg-autostart` version 1.0 snapshot/watch and fixed set/reset actions | Read-only and user-session | Vendor files are immutable; user overrides are revision-checked, backed up, atomic, and next-login only. Session-critical changes require confirmation. |
| Theme list and active theme | `dwm-settings-appearance snapshot` version 1.0 over `themes.toml`; `Theme.qml` remains the live shell adapter | Read-only | Missing, duplicate, malformed, or incomplete themes produce typed errors and a deterministic valid recovery theme without modifying the user file. |
| Select theme and apply toolkit/terminal/cursor settings | `dwm-settings-theme` action protocol version 1.0 plus hot reload and `theme-apply.sh` | User-session | A read-only readiness probe hides mutation controls for unsafe or non-mutable sources. Preview rolls back automatically unless kept; apply and reset are atomic, serialized, and rollback-capable. Interrupted recovery and external changes are hash guarded. Partial integration state remains visible through the read-only appearance snapshot. |
| Cursor, icon, GTK, and Qt overrides | `dwm-settings-toolkit` action protocol version 1.0 over `personalization.conf`, consumed by `theme-apply.sh` | User-session | Each capability is overridden independently and released with a sentinel that hands it back to the active theme, so an override survives a theme change and releasing one leaves the others alone. Rolling back is a re-run of the applier rather than a restore of the files it derives. Preview is bounded and watchdog-backed; mutation is refused in both directions while a theme transaction or toolkit preview is armed; and an apply is confirmed against what the applier reports as live, since a missing GTK theme makes it fall back and still exit 0. |
| Wallpaper | `dwm-settings-wallpaper` persisted selection and fit mode, the Settings Appearance pane, plus the existing randomize action | User-session | Candidate selection, fit, preview, keep, revert, apply, and reset share one root model. Preview rollback is bounded; missing or undecodable saved images fall back to the random-fill session default; missing Feh, directory, or images remain isolated failures. |
| Managed shell font and text scale | `dwm-settings-font` action protocol version 1.0, Fontconfig exact-family validation with equivalent MesloLGS aliases, `Theme.qml`, and the root Appearance model | User-session | The dedicated mode-preserving `font.conf` owns only the managed shell family and one of six bounded scales. Preview rollback is watchdog-backed and hash-guarded; malformed state falls back to Meslo at 100 percent, while the icon font remains fixed so ordinary fonts cannot remove shell glyphs. GTK and Qt font policy remains outside this slice. |
| GTK configuration tool | `nwg-look` | Delegated | Optional entry point only. |
| Wallpaper, font, cursor, icon, GTK, Qt, and compositor asset state | `dwm-settings-appearance inventory` version 1.0 plus pane-scoped asset and Picom watchers | Read-only | Candidate output and watch coverage are bounded; missing tools or assets degrade only their capability. Font mutation has an independent managed-shell contract, and cursor, icon, GTK, and Qt mutation is owned by `dwm-settings-toolkit`. |
| Panel widget visibility | One root `PanelSettingsModel.qml` and fixed `dwm-panel-settings` status/set/reset protocols over `panel-widgets.conf` | User-session | Protocol 1.1 adds the keyboard layout widget (#470) and the `clock-seconds` option (#472, reported on `option` lines and set like a widget); a 1.0 file is read as before, a missing widget or option takes its default (keyboard on, seconds off), and the model skips records it does not know. The former implicit all-on session state migrates without a write. All monitors, Control Center, and Settings consume the same values. Malformed or unsupported state is preserved and presented as safe all-on defaults until an explicit set/reset atomically repairs it; unsafe files are never replaced. |
| Notification and accessibility capability discovery | Five `settings-protocol 1` records derived from bounded font, notification-owner, and XInput probes | Read-only | Text scaling reflects the managed font provider's complete versioned status record. High contrast and reduced motion report current policy gaps. Notification and input readiness degrade independently. Dedicated mutation controls remain future work (contrast/motion: Sync Phase 5/6; notification policy: Sync Phase 8). |

The Phase 5 appearance snapshot is append-only within protocol version 1. It
starts with `appearance-protocol<TAB>1<TAB>0` and emits provider, source,
active-theme, theme, semantic-color, integration, and capability-scoped error
records. It is read-only. The active record distinguishes the user's selected
theme from the resolved recovery theme, so later UI work can explain invalid
state without overwriting comments, custom themes, file mode, or unrelated
configuration. GTK, Qt, cursor, terminal, and compositor integration failures
remain independent records and do not suppress valid theme inventory. A
snapshot returns status 3 after emitting its records when no valid theme can be
resolved; partial snapshots and isolated integration failures return status 0.
Inventory enforces the DWM parser's 512-entry ceiling and the exact section
header grammar shared by the current QML and toolkit consumers. A trailing
comment on a section header is therefore a typed compatibility error until all
live consumers support it consistently. Arrays and inline tables are rejected
conservatively because they are outside the appearance snapshot grammar.

```text
appearance-protocol<TAB>major<TAB>minor
provider<TAB>id<TAB>status<TAB>class<TAB>detail
source<TAB>user|managed|none<TAB>path|unavailable
active<TAB>selected<TAB>resolved<TAB>selected|recovery|unresolved
theme<TAB>name<TAB>selection<TAB>validity<TAB>dark-mode<TAB>gtk-theme<TAB>detail
color<TAB>semantic-role<TAB>#RRGGBB<TAB>source-key
integration<TAB>id<TAB>status<TAB>value<TAB>detail
error<TAB>capability<TAB>code<TAB>detail
```

### System Health and Administration

| Operations | Owner and interface | Class | Failure and safety behavior |
| --- | --- | --- | --- |
| Session health snapshot | `dwm-system-health scan-user`; tab-separated typed records | Read-only | Runs on demand and stops when the health window closes. Individual probes report restricted, warning, or unavailable state. |
| Current-boot logs, failed system services, SMART state | `scan-privileged` runs the trusted installed helper through polkit, never a cached sudo session | Read-only with privileged authorization | Denial or cancellation leaves the user snapshot visible and labels coverage incomplete. |
| Copy/export bounded evidence | `share-evidence` to X11 clipboard or private non-overwriting user file | User-session | Only the two documented evidence IDs are accepted. |
| Restart desktop/audio components; manage failed user services | `repair-user` fixed allowlist | User-session | Every repair requires UI confirmation; service operations are accepted only for currently failed `.service` units. |
| Manage failed system services; restart NetworkManager/Bluetooth; repair time sync; remove a stale pacman lock | `repair-privileged` to root-owned installed helper, then fixed `repair-system` allowlist | Privileged | No repository/XDG helper may be elevated. Denial preserves readable health state. The lock repair takes no path and refuses a lock newer than this boot, a symlink, or one a process holds open (#467). |
| Arch package updates, timezone/NTP/locale, accounts, printers, software sources | `dwm-system-management` over PackageKit (`libpk_backend_alpm.so`) and systemd's `timedate1`/`locale1`/`Accounts`; delegated tools for account/printer/source mutation | Read-only, delegated | Ported from upstream (`docs/P6-SYSTEM-MANAGEMENT.md`, `docs/sprints/UPSTREAM-SYNC.md`'s system-management port), landing across `SYNC-P1`–`SYNC-P9`. A capability not yet implemented is *omitted* by selecting the highest fully implemented protocol minor — never reported `unsupported`, which is a status a *shipped* provider can report, not a stand-in for "not built yet." |
| Partitions, arbitrary services, firewall policy | Explicitly outside the current helper allowlist | Read-only | Reports an `unsupported` status; delegate to trusted administration tools unless a later specification defines a narrow contract. |

## Arch Provider Matrix

Package names remain owned by `scripts/dwm-packages.sh`. This document names
package profiles and runtime capabilities so future Settings code does not
duplicate Arch package lists.

| Provider capability | Arch path | Missing capability behavior |
| --- | --- | --- |
| Quickshell Settings frontend | `arch:desktop` | Missing Quickshell makes the Settings UI unavailable. |
| X11 display state | `arch:x11` | Missing RandR tools disable display controls. TearFree and NVIDIA composition remain driver-dependent. |
| NetworkManager | `arch:network`, part of `arch:desktop` | Missing service reports unavailable while other sections continue. |
| BlueZ and D-Bus JSON parsing | `bluez`, `systemd`, and `jq` from `arch:desktop` plus the image service/package set | Adapter absence is a runtime unsupported state. |
| PipeWire/WirePlumber and controls | `arch:desktop`; included by the image | Missing session services report unavailable. |
| UPower, Power Profiles, and D-Bus monitoring | `upower`, `power-profiles-daemon`, and `dbus-tools` in `arch:desktop`; included by the Arch package set | Existing installs retain any provider of `ppd-service`; missing battery hardware or profile service disables only the corresponding Power controls. |
| DPMS and auto-lock | X11 tools plus `arch:desktop` | Missing schemas or locker disable only lock controls. |
| Defaults and autostart | `xdg-utils` from `arch:runtime-required`; `inotify-tools` from `arch:desktop` | Missing XDG utilities disable only default-application controls; missing inotify keeps snapshots/actions usable but disables live refresh. |
| Themes and GTK integration | `arch:theme`, `arch:theme-gtk`, and optional profiles | Missing optional theme packages do not disable Settings. |
| Polkit authorization | Arch Linux desktop/image polkit agent and trusted helper | Missing authorization leaves read-only state available. |
| System health | Arch/systemd providers | Missing commands, services, hardware, or authorization emit partial or restricted records. |

## Settings Constraints Derived From the Inventory

- There is no reusable generic privilege interface. The health helper is the
  only current trusted-helper pattern and its allowlist must not be widened by
  accepting arbitrary commands.
- The display installer's terminal `sudo` flow is not a Settings provider
  contract. The Control Center's NetworkManager restart goes through the health
  helper's allowlisted repair.
- Existing event streams used by persistent panel widgets may stay shared.
  Watches created only for a Settings section must start on section activation
  and stop on close.
- Provider failures must be per section. Missing Quickshell, NetworkManager,
  BlueZ, PipeWire, X11, or an Arch Linux-only tool must not damage the core session.
- Settings discovery follows the versioned contract in
  `docs/SETTINGS-PLATFORM.md`. Connectivity, audio, and power use their own
  documented versioned protocols; other tab-separated interfaces remain
  inventory inputs, not automatically stable public APIs.
- No existing or planned operation requires passwordless broad `sudo`, and no
  QML component is assigned ownership of an elevated command.
