# lyona 2026.12.0

The first production release of the Arch Linux line, after twelve betas. It
is published as a **pre-release**: the ISO workflow publishes every release
with `--prerelease`. Unlike a beta, it is promoted to a normal release, and to
Latest, once its images have been qualified (`docs/RELEASING.md`). Until then
the `stable` update channel does not offer it.

Everything in 2026.12.0-beta.1 and beta.2 is included and still applies:
their notes list what changed in December.

New in this release:
- **XLibre, as an opt-in X server** on x86_64 (#599). `sudo lyona-x-server use
  xlibre` adds XLibre's signed `[xlibre-stable]` repository, checks its key
  against a pinned fingerprint, and replaces the server, its Xvfb and the
  drivers in one `pacman -Syu` transaction. `sudo lyona-x-server use xorg`
  switches back, from a text console too when X will not start, and removes
  the repository. `./install.sh --x-server xlibre` makes the same choice at
  install time. Xorg stays the default, updates keep whichever server is
  installed, and aarch64 stays on Xorg. With a proprietary NVIDIA driver, the
  switch needs `--force`, since Lyona has not tested it.
- **LibreWolf is the browser** on x86_64 (#595), from Arch's `extra`
  repository: new installs get it, Super+B opens it, and a fresh account uses
  it for web links and HTML. On aarch64 the browser stays Firefox, because
  Arch Linux ARM has no `librewolf` package.
- **The boot menu reads "Lyona Linux"** instead of "Arch Linux" (#600).
- **`lyona-upgrade-all` gains Topgrade's remaining flags** (#594): `-k` ends
  with a choice to reboot, power off, open a shell or quit;
  `--gen-completion` (Lyona installs the bash, zsh and fish completions),
  `--gen-manpage`, `-V`, `--allow-root`, `--disable-predefined-git-repos` and
  `--log-filter`; and Shelly as the Arch package manager.

Fixed:
- `lyona-upgrade-all` runs `firmware` and `flatpak` right after the system
  update, so a later failure, or quitting at its prompt, no longer leaves them
  out (#598);
- its containers step no longer fails on an image no registry has, such as
  one built on this machine (#596);
- its ollama step no longer fails when no Ollama server is running (#597).

`CHANGELOG.md` has the complete list.

## Artifacts

| Artifact | Name |
| --- | --- |
| Source archive | `lyona-2026.12.0.tar.gz` |
| Installer image, x86_64 | `lyona-2026.12.0-x86_64.iso` |
| Installer image, aarch64 (UEFI) | `lyona-2026.12.0-aarch64.iso` |
| Raspberry Pi image | `lyona-2026.12.0-rpi-aarch64.img.xz` |
| Checksums | `lyona-2026.12.0-SHA256SUMS` |
| Signature | `lyona-2026.12.0.sigstore.json` |
| Architecture markers | `lyona-2026.12.0-architecture-x86_64`, `lyona-2026.12.0-architecture-aarch64` |

- **The signature** covers the source archive and all three images. Check an
  image with `cosign` (`docs/src/install.md`).
- **The architecture markers** hold only their architecture's name.
  `lyona-update` reads them to know which architectures a release serves.
- **The installer images** carry `iso_label=LYONA_2026_12_0`.
- **All three images are built from the same commit, by one workflow run.**

The aarch64 targets and their status are unchanged from 2026.11.0-beta.2
(`SPEC.md` section 4).

## Upgrading from 2026.12.0-beta.2

- **The update:** use `lyona-update` (or Settings), or from a checkout run
  `git pull` and `./install.sh`. A beta install is on the `preview` channel,
  which offers this release now. To follow only production releases from
  here on, run `lyona-update set-channel stable` once this release has been
  promoted; until then `stable` has nothing to offer.
- **A fresh install of this release** starts on the `stable` channel, so until
  this release is promoted, `lyona-update check` reports `unknown` ("Nothing
  has been published on the stable channel yet"). That is expected; run
  `lyona-update set-channel preview` to see pre-releases meanwhile.
- **The browser:** an install whose default browser is still Firefox keeps
  Firefox, and LibreWolf is not installed beside it. To switch:
  `sudo pacman -S librewolf`, then
  `dwm-default-apps set-browser librewolf.desktop`. LibreWolf keeps its own
  profile in `~/.librewolf`, so import bookmarks and logins from Firefox in
  LibreWolf's settings.
- **The boot menu name** changes on new installs and with `./install.sh`;
  `lyona-update` does not change it. To rename an existing system's entries:
  `sudo lyona-grub-theme apply`, naming your theme if it is not CyberRe
  (`lyona-grub-theme status` shows it). A `GRUB_DISTRIBUTOR` you chose
  yourself is kept. If you re-run `grub-install` by hand, pass the `--bootloader-id` your
  firmware already lists (`GRUB` on a stock Arch install), or it registers a
  second firmware entry named "Lyona".
- **The X server** stays Xorg unless you run `sudo lyona-x-server use xlibre`.
  Log out and back in (or reboot) after a switch.
- **Before a rollback to beta.2:** on XLibre, run `sudo lyona-x-server use
  xorg` first. beta.2 has no `lyona-x-server`, so after the rollback nothing
  would switch the server back or remove the `[xlibre-stable]` section.
- **From 2026.12.0-beta.1 or earlier:** follow the "Upgrading" sections of
  the 2026.12.0-beta.2 and 2026.12.0-beta.1 notes first; they apply
  unchanged.

## Known issues

- **XLibre's Xvfb 25.1.11** reports a RandR output of 1280x1024 whatever
  screen size it is started with. Lyona's tests resize it with `xrandr`; a
  real display is not affected. An upstream report is being prepared.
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

This release is promoted only after the items under "Before promotion" pass.

**Done:**
- **The full suite,** on GitHub's x86_64 and aarch64 runners, at `049c1d8`
  (#599 before its last two rounds of review fixes, with #594-#598, #595 and
  #600 merged).
- **The desktop smoke test on XLibre's Xvfb,** in CI on every push.
- **XLibre switches in an Arch container,** against XLibre's real repository
  and key: a switch and back, recovery of a switch cut off part-way, and a
  switch refused while another runs.

**Before promotion:**
- **The full suite on the release commit.**
- **This release's own images:** a fresh x86_64 install in a VM, with the boot
  menu reading "Lyona Linux" and LibreWolf as the browser, and an update from
  2026.12.0-beta.2 with a rollback.

**Not tested yet:**
- **XLibre on real hardware,** started by LightDM, and with the proprietary
  NVIDIA driver (`--force`).
- **The Raspberry Pi 4 check** of the 2026.12 releases.
- **The laptop lid (#549, #579)** on a real laptop with an external monitor.
- **x86_64 hardware:** NVIDIA and the legacy NVIDIA drivers, Wi-Fi installs,
  and the RX 9070 with xf86-video-amdgpu (#386).
- **Fingerprint:** readers other than the Goodix 27c6:6594.
- **aarch64:** everything marked experimental in `SPEC.md`.
