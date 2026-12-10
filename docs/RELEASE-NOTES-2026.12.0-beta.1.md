# lyona 2026.12.0-beta.1

Eleventh beta of the Arch Linux line, and the third release for aarch64. This
is a **pre-release**: the ISO workflow publishes every release with
`--prerelease`, and a beta is never promoted to Latest.

It also carries 2026.11.0-beta.3, which was prepared but never published: its
changes are listed here and in this version's `CHANGELOG.md` section.

New in this release:
- **`lyona-upgrade-all`** updates lyona, Arch packages, Flatpak, toolchains,
  editors, containers and shells in one run, and replaces Topgrade (#551,
  #563-#569);
- **a terminal chosen for the GPU:** Ghostty, kitty or xfce4-terminal. Alacritty,
  Starship, zoxide, bat and arch-audit are no longer installed, and tmux
  replaces Herdr as the optional workspace (#552);
- **workspaces shared fairly between monitors**, the leftover ones going to the
  main monitor first, with dwm telling the panel which tags each monitor has
  (#550, #583);
- **closing a laptop lid** with a monitor connected turns the built-in display
  off and moves its windows to the monitor, with a **Laptop lid** switch in
  Settings (#549);
- **a Host name card** in Settings > System (#544);
- **the panel from the keyboard:** **Ctrl+Alt+Tab** moves the keyboard onto the
  panel, and every panel item has an accessible name (#534);
- a **Title bars on floating windows** switch and **Reset to Default** in
  Settings > Appearance > Layout (#530, #534);
- **Skip xclip** in clipboard history, on by default, so `pass -c` and
  `gopass` copies are not kept (#535, #581). Also an administrator prompt to
  enroll a finger while any fingerprint use is on (#535);
- **the documentation site** rebuilt on Astro, in the dwm-titus site's layout
  (#558).

Fixed:
- fullscreen in dwm: a window could lose its tile, the monitor it was sent to,
  or its own mode when swallowed (#533);
- Settings > System: **Install updates** with the CachyOS repositories (#541),
  and printers, refreshes and the locale line (#545, #546, #548);
- a rollback lost the panel's widget choices (#520), or a command the
  rolled-back update removed;
- saving one layout value in Settings reset every unsaved Super+H/L and
  Super+I/D change (#515);
- `lyona-upgrade-all` says why a check failed, under the right step, and the
  update terminal floats with Alacritty again (#582);
- the terminals are listed in one place, so a change can no longer miss one
  script, as the Alacritty update terminal was missed (#583);
- `lyona-upgrade-all` runs root commands only from `/usr/local/sbin`,
  `/usr/local/bin` and `/usr/bin`, never from your `PATH`, ignores empty and
  relative `PATH` entries, builds in about a quarter less time, and an install
  without its headers removes an earlier copy instead of keeping it (#580);
- on a laptop, plugging in a monitor changes the layout once, not twice (Lyona
  owns it, and autorandr's service leaves it to Lyona); the lid watcher runs
  only with a built-in display and stops at logout; and new windows keep
  opening after a host name change in Settings (#579).

`CHANGELOG.md` has the complete list.

## Artifacts

| Artifact | Name |
| --- | --- |
| Source archive | `lyona-2026.12.0-beta.1.tar.gz` |
| Installer image, x86_64 | `lyona-2026.12.0-beta.1-x86_64.iso` |
| Installer image, aarch64 (UEFI) | `lyona-2026.12.0-beta.1-aarch64.iso` |
| Raspberry Pi image | `lyona-2026.12.0-beta.1-rpi-aarch64.img.xz` |
| Checksums | `lyona-2026.12.0-beta.1-SHA256SUMS` |
| Signature | `lyona-2026.12.0-beta.1.sigstore.json` |
| Architecture markers | `lyona-2026.12.0-beta.1-architecture-x86_64`, `lyona-2026.12.0-beta.1-architecture-aarch64` |

- **The signature** covers the source archive and all three images. Check an
  image with `cosign` (`docs/src/install.md`).
- **The architecture markers** hold only their architecture's name.
  `lyona-update` reads them to know which architectures a release serves.
- **The installer images** carry `iso_label=LYONA_2026_12_0_BETA1`.
- **All three images are built from the same commit, by one workflow run.**

The aarch64 targets and their status are unchanged from 2026.11.0-beta.2
(`SPEC.md` section 4).

## Upgrading from 2026.11.0-beta.2

- **The update:** use `lyona-update` (or Settings), or from a checkout run
  `git pull` and `./install.sh`. **Log out and back in afterwards**: the
  fullscreen fixes, the panel keyboard focus and the workspace split are in
  the new `dwm`, and the laptop lid watcher starts at login.
- **The first update runs beta.2's code, once.** beta.2's helper installs this
  release, and beta.2's `lyona-update` checks it.
- **Install the new packages yourself, before or after the update:**
  `sudo pacman -S --needed ghostty kitty xfce4-terminal mesa-utils tmux tomlplusplus cli11`
  (leave out `ghostty` on aarch64). This first update runs beta.2's
  `lyona-update`, which does not check for them, so Settings will not name
  them; later updates do.
  - Until the terminals are installed, Super+X opens a terminal you already
    have, Alacritty included.
  - Without `tomlplusplus` and `cli11`, the update installs everything else
    but leaves `lyona-upgrade-all` out; the next update after you install
    them builds it.
- **Packages are never removed for you.** Alacritty, Starship, zoxide, bat,
  arch-audit and `topgrade-bin` stay until you remove them (`CHANGELOG.md`,
  "Upgrading to 2026.12", has the commands and the order).
- **Your files:**
  - `terminal = "alacritty"` in `hotkeys.toml` becomes `dwm-terminal` while it
    is still the shipped default, keeping a `.bak.DATE` copy;
  - the **Ctrl+Alt+Tab** binding is added when no key of yours uses that chord
    and your Super+Alt+F1 line is still the shipped default, and the update
    says so when it cannot be added (#582);
  - updates made by this release on keep `panel-widgets.conf` with their
    backup (#520); the backup taken by this first update, made by beta.2's
    code, does not hold it;
  - `~/.config/topgrade.toml` is never changed: the first `lyona-upgrade-all`
    run offers to import it;
  - clipboard history's **Skip xclip** is on, also with capture already on;
    turn it off in the clipboard window to keep copies made through `xclip`
    (#581).
- **The new shell prompt** comes with the new mybash, which `lyona-update` does
  not install: run `install-mybash`, then open a new shell.
- **Before a rollback to beta.2:** the fingerprint enroll rule stays in
  `/etc/polkit-1/rules.d/` (remove the file to undo it); beta.2's `dwm` ignores
  Ctrl+Alt+Tab; `install-topgrade` does not come back; and the autorandr hook
  `/etc/xdg/autorandr/block.d/40-lyona-lid-sync` stays, doing nothing, as
  beta.2 has no lid watcher for it to find (remove the file to undo it).

## Known issues

- **Dell XPS 13 9345:** no sound, and a black screen for about 6 s before the
  live installer starts. External displays, suspend and resume, and battery
  life are not covered.
- **Raspberry Pi 4:** Picom stays off at login, because the GPU gives it no GL
  context. The overview shows icon-and-title cards instead of previews.
- **The panel from the keyboard:** if the pointer rests over a different
  window when a popup closes, dwm's focus-follows-mouse can give that window
  the keyboard instead of the panel.
- **#386 (closed):** the AMD Xorg crash on a layout change is attributed to
  xorg-server 21.1.25-1, fixed in 21.1.25-2. Reopen it if the crash returns.

## Qualification status

**Done:**
- **The full suite,** on GitHub's x86_64 and aarch64 runners.
- **Updates on aarch64 (#490):** check, apply, rollback and apply again from
  2026.11.0-beta.1 to beta.2 passed on a Dell XPS 13 9345 and a Raspberry Pi 4
  (`docs/evidence/arm5-02-updates-on-aarch64.md`).
- **Fullscreen (#533)** on real hardware, x86_64 with two monitors: all seven
  checks passed.
- **`lyona-upgrade-all` (#551)** on the Dell XPS 13 9345.

**Not tested yet:**
- **This release's own images:** none has been installed yet.
- **The Raspberry Pi 4 check** of this release: accepted for after the
  release.
- **The laptop lid (#549, #579)** on a real laptop with an external monitor:
  the lid rules, and one layout change, not two, for each plug, unplug, lid
  close and lid open.
- **A host name change in a full session (#579):** tested against a private
  X server with the host name changed in a namespace, not through LightDM.
- **#534 in a real session:** screen readers, two monitors, and the hotkeys
  migration on an existing `hotkeys.toml`.
- **x86_64 hardware:** NVIDIA and the legacy NVIDIA drivers, Wi-Fi installs,
  and the RX 9070 with xf86-video-amdgpu (#386).
- **Fingerprint:** readers other than the Goodix 27c6:6594, and the enroll
  rule on real hardware.
- **aarch64:** everything marked experimental in `SPEC.md`.
