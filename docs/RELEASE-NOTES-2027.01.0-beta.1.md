# lyona 2027.01.0-beta.1

The first beta of 2027.01, on top of 2026.12.0. This is a **pre-release**: the
ISO workflow publishes every release with `--prerelease`, and a beta is never
promoted to Latest. The `stable` channel does not offer it.

Most of it fixes what reviews of the whole repository found in December
(#625, #627, #629, #631).

**It has a security fix for the update helper. Everyone should update.**

New:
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
- **Updating and rolling back:** a cancelled update no longer leaves a backup
  that cannot be restored, two updates cannot run at once, and a rollback that
  fails part way puts the system files back (#627). Ctrl-C or a closed terminal
  no longer leaves the files of two releases mixed, and a failed rollback says
  whether the system files are as they were.
- **`lyona-update` over SSH** no longer ends a good update with an error (#609).
- **The update-complete popup** no longer returns at every login (#611).
- **Wi-Fi and Bluetooth:** a saved network connects with its saved password,
  and a failure says why (#629). A refused password is asked for again and saved
  in the same profile, and closing a window no longer stops the connection or
  pairing started there.
- **Settings and login** do less work (#629).

Removed:
- **Options that did nothing since 2026.12:** `install.sh` refuses
  `--install-herdr`, `--skip-herdr` and `--skip-topgrade`, and `DWM_HERDR=1` no
  longer opens tmux. Set `DWM_TMUX=1` instead.

`CHANGELOG.md` has the complete list.

## Artifacts

| Artifact | Name |
| --- | --- |
| Source archive | `lyona-2027.01.0-beta.1.tar.gz` |
| Installer image, x86_64 | `lyona-2027.01.0-beta.1-x86_64.iso` |
| Installer image, aarch64 (UEFI) | `lyona-2027.01.0-beta.1-aarch64.iso` |
| Raspberry Pi image | `lyona-2027.01.0-beta.1-rpi-aarch64.img.xz` |
| Checksums | `lyona-2027.01.0-beta.1-SHA256SUMS` |
| Signature | `lyona-2027.01.0-beta.1.sigstore.json` |
| Architecture markers | `lyona-2027.01.0-beta.1-architecture-x86_64`, `lyona-2027.01.0-beta.1-architecture-aarch64` |

- **The signature** covers the source archive and all three images. Check an
  image with `cosign` (`docs/src/install.md`).
- **The architecture markers** hold only their architecture's name.
  `lyona-update` reads them to know which architectures a release serves.
- **The installer images** carry `iso_label=LYONA_2027_01_0_BETA1`.
- **All three images are built from the same commit, by one workflow run.**

The aarch64 targets and their status are unchanged from 2026.12.0 (`SPEC.md`
section 4).

## Upgrading from 2026.12.0

- **The channel:** a system on `stable` is not offered a beta. To take it, run
  `lyona-update set-channel preview` first. `lyona-update set-channel stable`
  goes back to production releases only.
- **The update:** use `lyona-update` (or Settings), or from a checkout run
  `git pull` and `./install.sh`. Log out and back in afterwards.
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

**Done:**
- **The full suite** on this release's files, on GitHub's x86_64 (Xorg and
  XLibre) and aarch64 runners. The workflow refuses to build a release without it.

**Not tested yet:**
- **This release's own images:** a fresh x86_64 install in a VM, and an update
  from 2026.12.0 with a rollback.
- **The Raspberry Pi 4:** a first boot from this release's image. Its first-boot
  steps were rewritten (#625).
- **By hand, on real hardware:** Bluetooth pairing with a code, Wi-Fi with a
  saved and with a wrong password, corrected on a saved network, and System Health's **Turn on printer
  discovery** with a network printer.
- **XLibre with an NVIDIA GPU,** and the laptop lid (#549, #579) with an
  external monitor.
- **aarch64:** everything marked experimental in `SPEC.md`.
