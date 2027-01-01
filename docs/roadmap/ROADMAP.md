# Arch Linux-Only Desktop Environment Roadmap

## Mission

lyona is expanding from an opinionated dwm build into a cohesive
X11 desktop environment. The product is a complete Arch Linux desktop installed
from a lyona Arch installer image or onto an existing Arch Linux
installation.

The desktop keeps dwm as the small window-management core and Quickshell as the
managed shell and settings layer. New features must preserve existing keybinds,
runtime TOML configuration, X11 behavior, and the ability to use the session
when optional components fail.

## Delivery Model

- Arch Linux is the only supported distribution, implementation target, and
  release-qualification target.
- The archiso-based lyona install medium is the current canonical image
  base.
- One image serves every GPU: its installer detects an NVIDIA GPU and offers
  the proprietary driver, recommended when the card supports it (SPEC.md).
- No other distribution is part of the product, installer, test, or release
  contract.
- Wayland-native support remains out of scope.
- The Settings experience will be hybrid: common desktop controls belong in a
  cohesive Quickshell application, while high-risk administration is delegated
  to trusted Arch tools or narrowly scoped privileged helpers.

## Planning Rules

`SPEC.md` defines the durable product contract. This roadmap defines ordered
outcomes. `TASKS.md` contains detailed work only for the active numbered
product phase and may order that phase into multiple reviewable pull-request
slices.

A phase may advance only when its exit criteria are validated and remaining
limitations are recorded. Completed implementation belongs in `CHANGELOG.md`
and release history rather than in a permanent checked-off task list.

## Integrated Omarchy-Inspired X11 UI Delivery

Status: Integrated into the numbered roadmap; `P3-UI4` is complete in PR #163

The Omarchy-inspired overhaul is not a second roadmap. Its visual and
interaction work is folded into the existing Arch product phases while DWM,
X11, Arch providers, helpers, IPC, and session policy remain authoritative.
The `UI-1` through `UI-6` names identify the approved review boundaries from
the design plan; the `P3-UI4` form identifies where a slice belongs in the
product roadmap.

- UI-1, semantic theme tokens and shared controls: Phase 3 prerequisite,
  complete in PR #157.
- UI-2, DWM command menu and shared launcher model: Phase 3 prerequisite,
  complete in PR #158 and corrective PR #160.
- UI-3, panel and existing quick panels: Phase 3 prerequisite, complete in
  PR #159.
- P3-UI4, Settings, System Health, notifications, and launcher: complete in
  PR #163.
- UI-5, optional X11-native experiences: evaluated in Phase 5 personalization
  and accessibility. Only candidate identified — event-driven clipboard
  history — deferred as its own future review boundary rather than adopted;
  see `TASKS.md`'s `P5-UI5`. Split backend-heavy work when a candidate is
  later adopted.
- UI-6, whole-shell integration hardening: planned for Phase 7 image and
  release qualification, with no major features.

### Integrated Boundaries

- Reuse `themes.toml`, root-scoped state models, installed helpers, IPC names,
  window titles, X11 surface types, and the existing 30px panel contract.
- Do not ship Wayland, Hyprland, layer-shell, UWSM, `wl-*`, or Omarchy service
  and plugin backends.
- Keep `P3-UI4` visual and interaction focused. Phase 3 provider and action
  work was delivered in the later, separate PR #164 and PR #166 slices.
- Keep lock, polkit, idle, power, and background policy on the existing X11 and
  Arch implementations.
- Treat an event-driven clipboard-history backend as a separate review boundary
  if UI-5 adopts it.

### Integrated Delivery Order

UI-1 is the merged foundation. UI-2 and UI-3 were parallel children and are
now unified on `main`. `P3-UI4` established the shared large-surface language
used by the completed Phase 3 provider work and the later power, defaults,
personalization, accessibility, and system-management phases. Phases 1 to 6
are complete and Phase 7 is active. UI-5 candidates were evaluated in Phase 5,
with approved experiences delivered as separate review boundaries; UI-6 closes
the desktop during Phase 7 release qualification.

### UI Overhaul Exit Criteria

- Every converted surface preserves its backend, lifecycle, IPC, X11 focus,
  click-away, stacking, and monitor-selection behavior.
- Managed QML contains no Wayland or Hyprland runtime dependency.
- Focused source checks, Quickshell lint, nested-X11 interaction tests, the full
  managed repository suite, and real-session manual checks pass.
- Closed surfaces leave no resident list models, scans, duplicate subscriptions,
  or overlapping helper commands, and the mean idle CPU delta remains within
  0.5 percentage points of one CPU.
- The final approved revision is synchronized through
  `scripts/dev-sync-install.sh`, with installed parity and any required
  logout/login activation gate recorded.

## Phase 1: Settings Platform Foundation

Status: Complete (2026-07-21)

### Objective

Establish the architecture and safety boundaries for one discoverable Settings
application without changing existing desktop behavior.

### Outcomes

- A settings capability model that distinguishes readable state, user-session
  changes, privileged system changes, and unsupported operations.
- A single Quickshell Settings window with stable navigation and an entry point
  from the existing Control Center.
- Event-driven state providers and small, testable helper interfaces.
- A strict privilege boundary: QML remains unprivileged, privileged operations
  are allowlisted, and every system change requires explicit user intent.
- Arch packaging and dependency requirements with clean unavailable states
  for missing hardware or services.

### Exit Criteria

- The Settings shell opens and navigates without adding idle polling.
- Read-only capability discovery works on Arch Linux and degrades cleanly when an
  Arch service or hardware capability is absent.
- Privilege, rollback, error, and unsupported-state behavior are documented and
  covered by focused tests.
- Existing Control Center, launcher, hotkeys, and runtime configuration remain
  compatible.

### Completion Evidence

- The managed Quickshell shell provides one searchable Settings window with
  Control Center and IPC entry points and no polling timer.
- `dwm-settings-provider` reports versioned read-only capability records and
  clean unavailable, restricted, and unsupported states.
- Fedora 44 X11 discovery, nested-X11 keyboard/mouse navigation, provider
  cleanup, and a closed-window CPU sample passed. The full repository check and
  existing nested-X11 runtime tests also passed.
- Authorization, helper ownership, confirmation, cancellation, error, preview,
  rollback, packaging, and validation contracts are recorded in
  `docs/SETTINGS-PLATFORM.md`.

## Phase 2: Displays and Input

Status: Complete (2026-08-15)

### Objective

Make common monitor and input changes available from the Settings application.

### Outcomes

- Display discovery, resolution, refresh rate, position, rotation, primary
  output, and profile management built on the existing display helpers.
- Preview and timed rollback for display changes that could make the session
  unusable.
- Keyboard layout, repeat rate, modifier behavior, pointer speed, acceleration,
  natural scrolling, tap-to-click, and device-specific input controls where the
  X11 driver exposes them.
- Clear reporting when a driver or device does not support a requested setting.
- Default to TearFree or Full Composition Pipeline where the driver supports
  it, selecting the compatible option and falling back to existing dwm
  behavior.

### Exit Criteria

- Single- and multi-monitor changes survive session restart when saved.
- Rejected or unconfirmed display previews return to the previous layout.
- Input changes affect only the selected device and preserve a recovery path.
- Nested-X11 tests cover safe behavior; hardware limitations are recorded.

### Implementation and Qualification Evidence

- Fedora Linux 44 x86_64 X11 discovered two active outputs. A complete no-op
  two-monitor preview applied and returned to the byte-equivalent captured
  layout after the two-second watchdog timeout.
- A Logitech G502 pointer-speed preview and a Glorious GMMK3 keyboard-layout
  preview both changed only the selected stable device and automatically
  restored the prior value. No touchpad was connected, so touchpad behavior is
  fixture- and nested-X11-tested but not hardware-qualified.
- Nested X11 at 1280x800 discovered one output and two virtual input devices,
  exercised Displays and Input section lifecycle, closed cleanly, and measured
  0.00 percent Quickshell CPU while closed.
- Fedora 44 container validation resolved the XInput packages, built the
  project, validated staged install/uninstall symmetry, and passed the
  root-helper trust and authorization-denial tests.
- Named profile persistence, generated managed-fragment install/backup/rollback,
  and idempotent input startup apply are automated. In a Fedora 44 UEFI VM,
  root-owned mode-0644 generated fragments preserved both a non-default
  single-output mode and a two-output 1024x768 plus 800x600 layout across real
  LightDM/Xorg restarts. Xorg logs confirmed that the managed OutputClass and
  both monitor sections were applied.
- The restart qualification exposed and fixed a driver-matching defect: the
  generated OutputClass now maps the virtio PCI bus driver to Xorg's
  `virtio_gpu` DRM driver name.
- On representative NVIDIA hardware, both active outputs reported
  ForceFullCompositionPipeline availability and the active NVIDIA MetaMode
  confirmed it enabled. Generated persistence enables the NVIDIA option by
  default, leaves unsupported drivers unchanged, and rejects an explicit
  forced-on request on incompatible drivers.
- No physical touchpad was available. This limitation does not affect the
  Arch Phase 2 exit criteria.

## Phase 3: Connectivity and Audio

Status: Complete (2026-08-21)

### Objective

Provide desktop-grade network, Bluetooth, and sound management.

### Outcomes

- NetworkManager-backed Ethernet, Wi-Fi, saved connection, and VPN status and
  actions, with secrets handled by trusted platform facilities.
- Bluetooth discovery, pairing, connection, trust, and removal workflows.
- Output and input device selection, volume, mute, per-application streams, and
  microphone visibility through PipeWire/WirePlumber-compatible interfaces.
- Event-driven updates with bounded command execution and no overlapping polls.
- Omarchy-inspired large-surface styling for Settings, System Health,
  notifications, and the application launcher, using the merged design system
  without changing their providers or X11 contracts.

### Exit Criteria

- Common connection and audio workflows no longer require a terminal.
- Authentication cancellation and service unavailability fail safely.
- Existing panel quick controls remain synchronized with Settings.
- The converted large surfaces preserve their existing IPC, focus, lifecycle,
  privilege, and backend behavior in real and nested X11 sessions.

### Completion Evidence

- PR #163 completed the large-surface visual integration while preserving the
  existing Settings, System Health, notification, launcher, IPC, focus, and X11
  contracts in real and nested sessions.
- PR #164 added shared versioned NetworkManager and BlueZ providers, fixed
  bounded actions, secret-safe Wi-Fi handling, real Ethernet, adapter, and
  discovery qualification, and explicit delegation for advanced workflows.
- PR #166 added the native-first shared PipeWire model, bounded versioned audio
  inventory, output/input/stream workflows, generation-checked fallback, and
  real Fedora output, microphone, and application-stream qualification.
- The managed clean build and full repository suite passed. The active X11
  session retained exactly one NetworkManager and one media subscription, no
  native-overlapping audio fallback, and a 0.000 percentage-point Quickshell
  CPU delta after every Settings section was opened and closed.
- The host had no Wi-Fi adapter, so real Wi-Fi association and authentication
  remain fixture-qualified. Bluetooth adapter and discovery were qualified,
  but pairing recovery remains fixture-qualified because no sacrificial device
  was available. These limitations are recorded in the Phase 3 evidence files.

## Phase 4: Power, Session, and Defaults

Status: Complete (2026-08-22)

### Objective

Unify normal session behavior and application defaults.

### Outcomes

- Power profiles, battery status, idle policy, DPMS, suspend, lid behavior, and
  lock timing with explicit capability checks.
- Default browser, terminal, file manager, and MIME handler management through
  standard XDG interfaces.
- User-visible XDG autostart controls that preserve vendor files and existing
  user overrides.
- Consistent logout, reboot, shutdown, lock, and recovery behavior.

### Exit Criteria

- Settings survive logout and reboot without duplicate services or autostarts.
- Destructive power actions keep confirmation and authorization boundaries.
- Defaults are visible through standard XDG inspection tools.

### Completion Evidence

- PR #168 delivered the shared Power and session-action models, transactional
  default-application management, XDG autostart controls, event-driven provider
  lifecycle, and Arch package/install integration.
- The clean build, full managed repository suite, Quickshell lint, focused shell
  checks, nested-X11 workflows, and exact-head hosted checks passed. Reversible
  live power, browser, file-manager, MIME, and autostart mutations converged and
  restored their recorded baselines.
- After installation, a fresh Fedora 44 LightDM X11 login ran the installed DWM
  byte-for-byte, launched one managed Quickshell instance with one panel per
  active monitor and tray clients, and passed user acceptance of the Phase 4
  Settings and confirmation surfaces. The observed upgrade login reached DWM
  and Quickshell without retries or duplicate processes; the active DWM now
  owns the bounded completion-aware logout path.
- Battery and lid transitions remain fixture-qualified because this workstation
  has neither device. Actual suspend, reboot, and shutdown were not executed;
  their confirmation, authorization-denial, fixed-command, and failure paths are
  automated. Real `startx` and repeated destructive login cycles also remain
  fixture-qualified.

## Phase 5: Personalization and Accessibility

Status: Complete (2026-09-07)

### Objective

Make the desktop appearance and interaction model configurable as one system.

### Outcomes

- Theme, wallpaper, font, cursor, icon, GTK, Qt, panel-widget, and notification
  controls backed by shared theme data.
- Text size, contrast, reduced-motion, notification, and other practical X11
  accessibility options supported by the selected components.
- Preview, reset, and rollback behavior for appearance changes.

### Exit Criteria

- Supported applications and shell surfaces follow the selected appearance.
- Invalid themes or missing assets cannot prevent login or shell startup.
- Accessibility choices persist and are usable at common display sizes.

### Completion Evidence

- `THEME-001`, `APPEARANCE-001`, `ACCESSIBILITY-001`, and `SECURITY-001` are
  complete — see `TASKS.md` for the item-by-item record. `SECURITY-001`'s
  findings are also recorded in `CHANGELOG.md`'s "Security" section.
- `P5-UI5` evaluated its only named candidate, event-driven clipboard history,
  and deferred it as its own future review boundary rather than adopting it —
  see `TASKS.md`'s `P5-UI5`. No feature work was dropped; none was owed here.
- `P5-VALIDATE`'s automatable checks all pass: the full focused test suite
  (`check-quickshell-appearance-model`, `check-quickshell-design-system`,
  `check-quickshell-large-surfaces(-xvfb)`, `check-quickshell-panel-menus`,
  `check-quickshell-panel-settings`, `check-accessibility`,
  `check-quickshell-notifications`, `check-settings`, `check-appearance`,
  `check-session-guards`), a clean `make clean all` build (PIE, `BIND_NOW`),
  `check-shell`, `check-format`, `check-quickshell-qml`, `check-install`, and
  `check-install-preservation`. The closed-CPU baseline read
  **0.00 percentage points** (`check-quickshell-large-surfaces-xvfb`), inside
  the 0.5-point budget.
- **Limitations, carried forward rather than dropped:**
  - Live rescaling of *already-running* applications' text is not solved —
    `dwm-settings-display dpi-set` scales `Xft.dpi` for newly launched
    applications, but rescaling already-running ones needs an XSETTINGS
    daemon, which does not exist yet. Tracked for a future phase if a real
    need for it appears.
  - Real-hardware qualification — a fresh LightDM login, multi-monitor
    rendering, and "on Arch" (not fixture-qualified) reversibility exercises —
    remains outstanding. This sandbox has no display hardware, no LightDM
    session, and no multi-monitor setup to qualify against; every reversible
    workflow this involves is proven through automated and Xvfb-fixture
    coverage instead (see `TASKS.md`'s `P5-VALIDATE`). Qualify on real
    Arch/CachyOS hardware before relying on this as a substitute for that.
  - `check-quickshell-settings-xvfb` `SKIP`s in this sandbox because `xkbset`
    (AUR-only, no AUR helper here) is unavailable — an environment gap, not a
    Phase 5 defect; confirmed unchanged from `main` before this branch.
    *Resolved:* Lyona no longer uses `xkbset`; the in-tree `scripts/dwm-xkbset`
    replaces it, so this suite runs without an AUR package
    (`docs/AUR-PACKAGES.md`).

## Phase 6: System Management

Status: Complete (2026-09-19)

Lands in two parts, tracked in `TASKS.md`: lyona's own update path
(`UPDATE-001…003`, `lyona-update`) is **done** — it is a prerequisite for the
rest of this phase, not the whole of it. The outcomes below — Arch package
updates, regional/account/printer/software-source management — are the
upstream-ported system-management port
(`docs/sprints/UPSTREAM-SYNC.md#where-things-stand`, Sync Phases 1–9), now
underway. Phase 6 is not done until that port is.

### Objective

Cover the system tasks users reasonably expect from a desktop environment
without turning Quickshell into an unrestricted administration console.

### Outcomes

- User-initiated Arch update status and installation with transparent logs,
  failure reporting, and reboot guidance.
- Date, time, timezone, locale, user-account, printer, and software-source entry
  points through stable platform services or trusted Arch tools.
- System information, storage overview, privacy/security status, diagnostics,
  recovery actions, and reset guidance.
- Advanced storage changes, firewall policy, service administration, and other
  high-risk tasks remain delegated unless a later specification defines a safe
  narrow interface.

### Exit Criteria

- Every privileged action is allowlisted, confirmed, auditable, and cancelable.
- Read-only status remains available when authorization is denied.
- Interrupted updates and failed delegated tools produce actionable recovery
  guidance rather than ambiguous success.

### Completion Evidence

- The upstream-ported system-management work landed as its own tracked
  sequence: fork-era system-management Sync Phases 1–9 (upstream `#207`–`#265`,
  merged through `92ec6e2`/PR #33), Sync Sprint 1 (native discovery/origins,
  confirmed delegated administration, regional settings model, shared clock,
  NTP sampling and interruption recovery — merged `e947fa7`/#68), and Sync
  Sprint 2 (system information, storage, security status, mount monitoring,
  the Settings information card, and Health navigation — see
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`). Full history and per-item
  detail is in `docs/sprints/UPSTREAM-SYNC.md` and each sprint document; none of it
  is repeated here.
- **D-5** (decided 2026-09-16, recorded in
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md#s2-02-security-status-readers`):
  upstream's security-status port only ever asks about `firewalld.service`.
  A default Arch/CachyOS install runs none of the three real, distinct
  firewall managers a package might ship (`firewalld`, `ufw`, `nftables`), so
  this port generalized to `FirewallUnitRead`/`read_firewall_status(kind)`
  over all three, each reported independently rather than assuming firewalld
  is the only possibility. This is a permanent, intentional divergence from
  upstream's own shape, not a gap: every card, test, and protocol identifier
  downstream of it (Settings' security card, `tst_system_information_protocol.qml`,
  `InformationSnapshotTests`) carries all three.
- **D-5's limitation** (what the security card does *not* tell you): the
  firewall rows read the manager's **service state** only (`ActiveState` of
  `firewalld`, `ufw` or `nftables`) and say so in their detail text. "Enabled"
  means the service is running, not that any rules are loaded or that traffic
  is being filtered, and a firewall configured some other way (raw `iptables`,
  or `nft` rules loaded by hand or by another tool) is not assessed. SELinux
  reads `unsupported` on Arch, which does not ship it. On the CachyOS install
  this was checked against (2026-09-20), `ufw` and `firewalld` are not
  installed and `nftables` is installed but disabled, so the card shows two
  "not installed" rows and one "disabled", and none of that says the machine is
  unprotected or protected. Reading the loaded ruleset would need privileged
  access and is a separate feature, not a gap in this one.
- **D-8** (decided 2026-09-16, recorded in
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md#s4-06-desktop-update-experience`):
  `lyona-update` and its signed release tarballs remain the only update
  mechanism. Upstream's GUI updater tracks the unreleased `main` branch with a
  git revision, a managed-file hash manifest and a sandboxed build (`#318`–`#323`),
  which would have made Lyona follow unreleased code, so the mechanism is
  declined. Only its user-facing ideas were ported (Sprint 4 S4-06): a progress
  popup and panel indicator that survive the Quickshell restart an apply
  causes, a completion notification, and a bounded update-log viewer, backed by
  a new `update.log` that `lyona-update` now writes. Issue `#311`'s acceptance
  was re-verified against `tests/test-lyona-update.sh` rather than assumed.
- Every Settings → System card (updates, regional, delegated administration,
  information, storage, security, diagnostics/recovery) renders and updates
  live through the real Quickshell runtime under
  `tests/test-quickshell-system-management-xvfb.sh` and its two S2-06
  companions (`tests/test-quickshell-information-ui-xvfb.sh`,
  `tests/test-quickshell-health-navigation-xvfb.sh`) — not just unit-tested
  in isolation. Authorization denial and interrupted-operation recovery text
  (including an interrupted `timezone-set`) were qualified earlier in this
  same port, at the operation-journal layer shared by every mutating action
  (Sync Phase 6/7's recovery journal, exercised in `tests/test-system-management.py`'s
  operation/journal test classes and the xvfb suite's own regional
  preview→confirm→dispatch→interrupt scenarios) — read-only cards stay
  populated because degradation is scoped per-owner
  (`nativeInvalid`/`InformationSnapshotSources`), never all-or-nothing.
  Idle CPU with all seven live `watch-*` subscriptions open (updates, time,
  locale, accounts, printers, storage/`watch-mounts`, security/`watch-units`)
  measured **0.00–0.50 percentage points** over a 2-second sample
  (`tests/test-quickshell-system-management-xvfb.sh`'s own S2-07
  measurement stage, matching Phase 5's closed-shell CPU methodology),
  inside the same 0.5-point-class budget Phase 5 qualified against.
- The full focused suite passes: `check-quickshell-system-management`,
  `check-quickshell-system-management-xvfb`, `check-quickshell-information-ui-xvfb`,
  `check-quickshell-health-navigation-xvfb`, `check-quickshell-update-ui-xvfb`,
  `check-quickshell-system-discovery-cycle`, the full `tests/test-system-management.py`
  suite (684 tests; the only failures are this sandbox's own 16 pre-existing
  PackageKitGlib-unavailable cases, unrelated to this port and present
  before it), a clean `make clean all`, `check-format`, `check-shell`,
  `check-quickshell-qml`, `check-settings`, `check-install`, and
  `check-install-preservation`.
- **Limitations, carried forward rather than dropped:**
  - Real-hardware, real-Arch-package-transaction qualification (an actual
    PackageKit refresh/install, an actual polkit authorization denial from a
    live agent, actual multi-monitor Health-window screen routing) remains
    outstanding — this sandbox has no PackageKitGlib bindings available at
    all (a pre-existing, unrelated environment gap, unchanged since before
    this port) and no multi-monitor setup. Every workflow this involves is
    proven through the real Quickshell runtime under Xvfb, with a real
    subprocess/D-Bus/journal stack, instead — never a bare unit-test double.
    Qualify against a live PackageKit transaction and a live polkit denial
    on real Arch/CachyOS hardware before relying on this as a substitute.
  - `check-quickshell-settings-xvfb` still `SKIP`s in this sandbox because
    `xkbset` (AUR-only, no AUR helper here) is unavailable — carried forward
    from Phase 5, unchanged, not a Phase 6 defect. *Resolved:* the in-tree
    `scripts/dwm-xkbset` replaces `xkbset` (`docs/AUR-PACKAGES.md`).
  - Screenshots of the new information/storage/security/recovery views are
    not committed alongside this evidence (unlike upstream's own
    `docs/evidence/p6-*-view.png`); take Lyona's own before release if
    visual evidence is wanted.

## Phase 7: Arch Image and Release Qualification

Status: Active. Images are published: `2026.08.0-beta.1`, and from
`2026.10.0-beta.3` on, each built and signed by the release workflow (decision
D-31), and since `2026.11.0-beta.1` with the aarch64 images. `2026.12.0` was the
first stable release, and `2027.01.0` is the second. Done: an image built on the
maintainer's host installed in a UEFI KVM virtual machine and reached a working
desktop (2026-10-03, `docs/RELEASING.md`). In the same kind of VM on 2026-10-09, `2026.10.0-beta.6`
images installed fresh with btrfs and ext4, and an update from `beta.5` to
`beta.6` applied and rolled back. On 2026-10-10 the published `beta.6`
(`1bfafac`) installed fresh, updated to a `beta.7` build, rolled back, and took
a signed downgrade through its own prompt, with Settings opened and used
(`docs/evidence/324-328-install-update-rollback.md`). On 2026-10-19 the
release workflow's `beta.6` image reached the desktop through the wizard and
through the manual `archinstall` fallback
(`docs/evidence/arch001-wizard-fallback.md`), and an image built from
`main` reached it on legacy BIOS (`docs/evidence/arch004-legacy-bios.md`)
and, with btrfs in LUKS, on UEFI (`docs/evidence/arch002-luks-desktop.md`).
Still open for the exit criteria below: real hardware and the NVIDIA path.
Interleaved with the upstream sync sprints
(`docs/sprints/UPSTREAM-SYNC.md`).

### Objective

Deliver a repeatable Arch Linux-only desktop installation and upgrade experience.

### Outcomes

- The archiso-based lyona install medium remains the documented minimal base.
- The archiso profile (one image for every GPU), package manifests, repository
  policy, and first-boot behavior are qualified against the supported Arch
  release.
- Installation, upgrade, migration, rollback, and recovery paths preserve user
  data and managed configuration ownership.
- VM and hardware matrices cover UEFI, legacy BIOS where supported, common
  display configurations, audio, networking, suspend, and NVIDIA limitations.

### Exit Criteria

- A clean supported Arch image installs, reboots, and reaches a usable dwm
  session with the documented desktop features.
- Archiso profile syntax, package resolution, ISO construction, and first boot are
  recorded for each released image.
- Unsupported or untested Arch hardware paths are stated precisely in
  release notes.

## Future Evaluation

After the Arch phases are stable, evaluate additional accessibility work,
sharing and peripheral workflows, and whether a Wayland successor should be a
separate project. The distribution scope remains Arch Linux-only; expanding it is
outside this roadmap.

Lyona on ARM (requested 2026-10-11): a generic aarch64 UEFI image, one
Raspberry Pi 4 and 5 image, NVIDIA GB10 systems, and NVIDIA N1X laptops once a
Linux driver lists them, all on Arch Linux ARM. Planned as its own project in
`docs/sprints/ARM64.md` (five sprints, decisions A-1 to A-9). The scope for
now is the generic image, the Raspberry Pi and Snapdragon X laptops; GB10 and
N1X were removed from the plan on 2026-11-12 and come back much later, when the
hardware is affordable again. Not
scheduled against these phases. Each ARM target is supported only once its
sprint qualifies it; the status of each is `SPEC.md` section 4's table.

A Lyona package repository on top of Arch (requested 2026-12-15): XLibre for
x86_64 and aarch64, a modified kernel, modified Arch packages and possibly a
modified systemd, from a signed `[lyona]` repository. What it would take, and
a suggested order, are in `docs/roadmap/LYONA-REPOSITORY.md`. It shares its
repository, key and pipeline with shipping Lyona as a signed pacman package
(below). Not scheduled.

Lyona's kernel, base and apps (requested 2026-12-17): `linux-lyona` from the
`technicks89/linux` fork, systemd built without the `birthDate` field, and
Lyona's own C and C++ apps (a package manager on libalpm, then a terminal from
st), with no Rust in Lyona's code. The decisions, phases and an inventory of
the Rust in packages Lyona installs are in `docs/roadmap/KERNEL-BASE-APPS.md`.
It builds on the repository above. Not scheduled.

Searchable keybinds (#232, requested 2026-10-04): typing in the keybind viewer
(Super + /) narrows the bindings by key or by action, as the launcher and the
window overview do. A feature request, not scheduled yet.

Quick Actions' Self-Heal (Sync Sprint 3 S3-06, decision D-6, decided
2026-09-16) stays user-configured only, matching upstream parity: no default
`dwm-self-heal` script ships, and `dwm-system-health`'s own `repair-user`/
`repair-system` flow is not auto-wired to it. Evaluate whether to build a
default script or wire the two together only after the Arch phases are
stable.

Updates and rollbacks without an administrator password (requested
2026-09-27, when decision D-15 removed `lyona-update-root`'s checkout mode) are a
future sprint, tabled for the current work. Two decisions shape it: D-16 makes the
root-owned system copy the only runtime source, so an update always writes where
only root can; and D-14 declined release signing, which left the administrator's
approval as the only proof that a release is genuine. D-31 has since reversed D-14:
from `2026.10.0-beta.2` on, the release workflow signs every release, and
`lyona-update` refuses one whose signature is missing or does not verify. That is
the proof a password-free update needs; what remains is keeping that check in front
of the root-owned write without the prompt, which the design below does.

Recommended design (2026-09-27): ship Lyona as a signed pacman package.

- Publish a small signed pacman repository (the repo database and packages can live
  on GitHub Releases). `install.sh` and the ISO add the repo and its signing key
  once, the way `scripts/lyona-cachyos` already adds the CachyOS repo.
- Updates go through pacman, like the rest of the system: `pacman -Syu` or the
  existing System Updates pane, which already uses PackageKit. pacman verifies
  every package's signature, tracks every installed file, and installs prebuilt
  files, so root never runs `make` on a source tree.
- Rollback of the system half reinstalls a previous signed package from pacman's
  root-owned cache (`/var/cache/pacman/pkg`), checked again by pacman. No
  user-writable archive ever reaches root. Allow only a few versions back, and
  never below a minimum version recorded in signed release metadata, so a hostile
  program cannot push the system back to a release with a known hole.
- No password: ship a polkit rule that lets an active local administrator (`wheel`)
  run the Lyona package update and rollback without a prompt. That is safe because
  only signed packages from the known repo can be installed; the worst a hostile
  session program can do is trigger an install of a genuine release. Keep the rule
  that narrow.
- The per-user half (managed Quickshell config and seed data under D-16) never
  needs root: after an update the session sees that the system version is newer
  than the user's seed and refreshes it, and rollback reverses that step using the
  user-side backups `lyona-update` already takes.
- Most of `lyona-update-root` (tarball hashing, building as root, backup-archive
  validation) then goes away. Sprint 12's S12-01 to S12-03 fix the helper that
  exists today and should stay minimal for that reason.

Costs: a PKGBUILD and a repository-publishing step in `scripts/lyona-release`; a
signing key the maintainer keeps (simplest: off CI, signing each release locally);
and compile-time `config.h` customisation no longer reaches the system dwm, so
users customise through the runtime TOML files, which already cover keys, rules and
themes.

Alternative considered: a root-owned update service that downloads and
signature-checks release tarballs itself, builds them as an unprivileged throwaway
user, keeps backups in root-only `/var/lib/lyona/backups`, and accepts only "update
to latest" or "roll back one version". It works, but it reimplements what pacman
already does (signatures, file tracking, rollback from a cache) as more privileged
code, and adds a second update system alongside pacman.
