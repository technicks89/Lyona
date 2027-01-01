# lyona 2027.01.0

The second stable release, on top of 2026.12.0. It has everything in
2027.01.0-beta.1, with the faults found while testing that beta fixed.

It is published as a **pre-release**, as the ISO workflow publishes every
release, and promoted to a normal release, and to Latest, once its images have
been qualified (`docs/RELEASING.md`). Until then the `stable` update channel does
not offer it.

**It has a security fix for the update helper. Everyone should update.**

## New since 2027.01.0-beta.1

- **Settings and System Health no longer hide everything else** (#643). They
  still open in front and fill the screen, but a window you then open, click or
  switch to comes in front of them, such as the terminal an update runs in. Open
  them again, or switch to them, to bring them back.
- **`lyona-upgrade-all` asks before it updates Lyona** (#641): it shows the new
  and the installed version, and asks whether to update or skip, before it
  downloads anything. Enter alone skips.

Fixed:
- **The image installer** no longer offers the USB stick it was started from as
  the disk to erase (#640). The aarch64 image did, on a machine with enough memory
  to copy the image into RAM.
- **Panel menus and popups** opened right after another one closed no longer
  close by themselves on a busy machine.
- **Ctrl-C at a question of `lyona-upgrade-all`** ends the run with its summary,
  and makes `sudo` forget the password.
- **Installing and updating** no longer leaves unused copies of Lyona's system
  units in `~/.config/systemd`.

## New since 2026.12.0

- **The keyboard reaches more of the shell:** Up, Down and Enter work in the
  panel's menus, the power menu, the Control Center and System Health, and a
  confirmation starts on **Cancel** (#629).
- **`Super` + `Ctrl` + `L` locks the screen** (#629).
- **The notification history** is in the Control Center, and the keybindings
  window can be searched (#629).
- **Network printers are found** (#620), and System Health can turn printer
  discovery on for an existing install (#623).
- **An update refreshes the login screen, the boot splash and the Raspberry Pi
  boot files,** where they are installed. A file you changed is kept (#627).

Fixed:
- **dwm** no longer crashes in four cases, among them `Super` + `Shift` + `J`
  or `K` on an empty workspace, and a color in `themes.toml` that is not one
  (#625).
- **Installing:** the first boot of a Raspberry Pi and the install wizard
  refuse a user name the system uses itself, and an interrupted first boot
  recovers (#625).
- **Updating and rolling back:** an interrupted or cancelled update no longer
  leaves files of two releases mixed or a backup that cannot be restored, two
  updates cannot run at once, and a failed rollback says whether the system
  files are as they were (#627).
- **`lyona-update` over SSH** no longer ends a good update with an error (#609).
- **The update-complete popup** no longer returns at every login (#611).
- **Wi-Fi and Bluetooth:** a saved network connects with its saved password, a
  refused one is asked for again, a failure says why, and closing a window no
  longer stops a connection or pairing (#629).
- **Settings and login** do less work (#629).

Removed:
- **Options that did nothing since 2026.12:** `install.sh` refuses
  `--install-herdr`, `--skip-herdr` and `--skip-topgrade`, and `DWM_HERDR=1` no
  longer opens tmux. Set `DWM_TMUX=1` instead.

`CHANGELOG.md` has the complete list.

## Artifacts

| Artifact | Name |
| --- | --- |
| Source archive | `lyona-2027.01.0.tar.gz` |
| Installer image, x86_64 | `lyona-2027.01.0-x86_64.iso` |
| Installer image, aarch64 (UEFI) | `lyona-2027.01.0-aarch64.iso` |
| Raspberry Pi image | `lyona-2027.01.0-rpi-aarch64.img.xz` |
| Checksums | `lyona-2027.01.0-SHA256SUMS` |
| Signature | `lyona-2027.01.0.sigstore.json` |
| Architecture markers | `lyona-2027.01.0-architecture-x86_64`, `lyona-2027.01.0-architecture-aarch64` |

- **The signature** covers the source archive and all three images. Check an
  image with `cosign` (`docs/src/install.md`).
- **The architecture markers** hold only their architecture's name.
  `lyona-update` reads them to know which architectures a release serves.
- **The installer images** carry `iso_label=LYONA_2027_01_0`.
- **All three images are built from the same commit, by one workflow run.**

The aarch64 targets and their status are unchanged from 2026.12.0 (`SPEC.md`
section 4).

## Upgrading from 2026.12.0

- **The update:** use `lyona-update` (or Settings), or from a checkout run
  `git pull` and `./install.sh`. Log out and back in afterwards: the window
  manager is replaced, and Settings steps behind other windows only from then on.
  Your `window-rules.toml` needs no change.
- **This update runs 2026.12.0's updater, once.** The fixes to `lyona-update`
  itself count from the update after this one, so do not press Ctrl-C or close
  the terminal while this one runs. Over SSH, that updater can still
  end a good update with "Quickshell tray IPC did not become ready" (#609).
- **Network printers:** an update does not turn on printer discovery. Open
  **System Health** in the Control Center and choose **Turn on printer
  discovery**. If it asks for `nss-mdns`:
  `sudo pacman -S --needed nss-mdns`.
- **Keys:** in a `hotkeys.toml` whose Suspend line is still the default, that
  key now says why it failed, and the lock key is added after it unless
  `Super` + `Ctrl` + `L` is already used. The previous file is kept beside it
  as `hotkeys.toml.bak.DATE`.
- **After a rollback to 2026.12.0,** the new login screen, boot splash and
  Raspberry Pi boot files stay: 2026.12.0's updater does not back them up. The key
  bindings go back to that release's, and lines you wrote stay.
- **From an earlier release:** follow the "Upgrading" sections of the 2026.12.0
  notes, and of the releases between, first.

## Upgrading from 2027.01.0-beta.1

- **The update:** as above. A beta install is on the `preview` channel, which
  offers this release now.
- **To follow only stable releases** from here on, run
  `lyona-update set-channel stable` once this release has been promoted.

## Known issues

- **Dell XPS 13 9345:** no sound, and a black screen for about 6 s before the
  live installer starts. External displays, suspend and resume, and battery
  life are not covered.
- **Raspberry Pi 4:** Picom stays off at login, because the GPU gives it no GL
  context. The overview shows icon-and-title cards instead of previews.
- **The panel from the keyboard:** if the pointer rests over a different
  window when a popup closes, dwm's focus-follows-mouse can give that window
  the keyboard instead of the panel.

## Qualification status

This release is promoted only after the items under "Before promotion" pass.

**Done:**
- **The full suite** on this release's files, on GitHub's x86_64 (Xorg and
  XLibre) and aarch64 runners. The workflow refuses to build a release without it.
- **On 2027.01.0-beta.1:** fresh installs from its x86_64 and aarch64 images in
  virtual machines, and an update from 2026.12.0 with a rollback, in a virtual
  machine and on two real machines, an x86_64 desktop and an ARM laptop
  (`docs/RELEASING.md`).

**Before promotion:**
- **This release's own images:** a fresh x86_64 install in a VM, and an update
  from 2026.12.0 with a rollback.
- **Settings on a real machine:** an update started from it, with its terminal
  in front.

**Not tested yet:**
- **Settings with two monitors** (#643).
- **The Raspberry Pi 4:** a first boot from a 2027.01 image. Its first-boot steps
  were rewritten (#625).
- **By hand, on real hardware:** Bluetooth pairing with a code, Wi-Fi with a
  saved and with a wrong password, and System Health's **Turn on printer
  discovery** with a network printer.
- **XLibre with an NVIDIA GPU,** and the laptop lid (#549, #579) with an
  external monitor.
- **aarch64:** everything marked experimental in `SPEC.md`.
