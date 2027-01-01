---
title: "Arch Installation"
description: "Install lyona on Arch Linux or Arch Linux ARM, from the install image or onto an existing Arch system."
navLabel: "Installation"
eyebrow: "Start here"
---

# Arch Installation

> **lyona is Arch Linux-only.** Arch Linux with Xorg is required for
> every supported installation, package, test, and release path.

## Install from the image

For a new, dedicated machine, with UEFI or a legacy BIOS. It installs GRUB,
with the CyberRe boot menu theme, and the lyona boot splash.

1. **Download** the newest image, `lyona-VERSION-x86_64.iso`, and its
   `lyona-VERSION-SHA256SUMS` from the
   [Releases](https://github.com/technicks89/Lyona/releases) page. Every
   release is published as a pre-release first; a main release becomes a
   normal one once its images are qualified. Check the download, in the
   folder that holds both:

   ```bash
   sha256sum -c lyona-VERSION-SHA256SUMS --ignore-missing
   ```

   The file also lists the source archive; `--ignore-missing` skips it when
   you did not download it.

   Releases from `2026.10.0-beta.2` on are signed. With `cosign`, and the
   release's `lyona-VERSION.sigstore.json` beside the image, check that it was
   built by lyona's own release workflow. The image is larger than `cosign`
   reads by default, so the limit is raised for it:

   ```bash
   COSIGN_MAX_ATTACHMENT_SIZE=4GB cosign verify-blob-attestation --bundle lyona-VERSION.sigstore.json \
       --type https://slsa.dev/provenance/v1 \
       --certificate-oidc-issuer https://token.actions.githubusercontent.com \
       --certificate-identity https://github.com/technicks89/Lyona/.github/workflows/build-iso.yml@refs/heads/main \
       lyona-VERSION-x86_64.iso
   ```

   Logged in to the GitHub CLI, `gh attestation verify
   lyona-VERSION-x86_64.iso --repo technicks89/Lyona` checks the same.

   Or build one yourself (see [Releasing](https://github.com/technicks89/Lyona/blob/main/docs/RELEASING.md)).
2. **Write it to a USB stick**, which erases the stick. Replace `/dev/sdX` with
   the stick, as `lsblk` shows it:

   ```bash
   sudo dd if=lyona-VERSION-x86_64.iso of=/dev/sdX bs=4M status=progress oflag=sync
   ```

3. **Boot it**, with Secure Boot turned off in the firmware settings: the
   image's boot loader is not signed, so firmware with Secure Boot on refuses
   it (AAVMF, for one, says "Access Denied", then that it found no bootable
   device). Virtual machines count too: libvirt and virt-manager choose
   Secure Boot firmware by default where it is installed; turn it off in the
   machine's firmware settings, or create the machine with
   `virt-install --boot uefi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no`.
   The `lyona-install` wizard starts on its own. It asks for the keyboard
   layout first, from a list you can type in to search (for example "German" or
   `fr`). It applies at once, so the passwords you type next use it, as they
   will at the disk-encryption prompt and the login screen. Then it checks the
   network. With no wired connection and a Wi-Fi card, it offers to
   connect to Wi-Fi. It lists the networks it finds, with signal strength and
   security, plus **Other (hidden network)**, and asks for the passphrase.
   Open and WPA personal networks are supported, but enterprise (802.1X) and
   WEP networks aren't. The new system keeps the connection, so its first boot
   is online. If a Wi-Fi chip has no driver on the image (some Broadcom chips
   in older Macs need `broadcom-wl`), the wizard says so; install over a cable
   or USB tethering instead. Then it asks:
   - the disk to install to, which it erases;
   - the filesystem: btrfs (the default) or ext4, either optionally encrypted
     with LUKS, which then asks for the encryption password;
   - your user name and password, and the hostname. Your user administers the
     machine with `sudo`; root has no password and cannot log in. A system
     that will not boot is repaired from the live medium (`arch-chroot`), as
     systemd's emergency shell needs root's password;
   - the timezone: it asks first whether to detect it online (that sends your
     IP address to ipinfo.io or ipapi.co), then lets you confirm or change it;
   - the package mirrors: those in your timezone's country, or worldwide for a
     zone with no country such as `UTC`. Choose another country, or worldwide,
     when you are installing somewhere else. The fastest of them, measured from
     your machine, are ranked before anything is downloaded, and the new system
     keeps the list. When too few mirrors are in the country, worldwide ones are
     added; when they cannot be ranked (no network, or it takes more than 30
     seconds), the medium's own list is used. On the aarch64
     medium the mirrors are Arch Linux ARM's: those in your timezone's country
     when it has some, else the geo-balanced `mirror.archlinuxarm.org`, which
     is also kept after a country's as a fallback. **Choose another** lists
     the countries Arch Linux ARM has mirrors in. They are used in the order
     listed, not ranked by speed. The mirrors in Germany and the United States
     that offer HTTPS are used over it and come first in their country; the
     others serve HTTP only. pacman checks every package's signature;
   - before anything is downloaded, the installer waits for the medium's
     package keyring to be set up, and stops if it has no keys. It also checks
     that the first mirror's name resolves; if it does not, it names the
     mirror and your name servers and offers **Retry**, **Continue anyway**
     (for a network that downloads through a proxy) or **Cancel**;
   - the Wi-Fi country is not asked: it is the timezone's country, shown on
     the summary, and the new system's Wi-Fi uses that country's channels and
     power limits from the first boot. A zone with no country, such as `UTC`,
     sets none, and Wi-Fi follows the country the access point names;
   - on an NVIDIA GPU, the driver: the proprietary driver, recommended when it
     supports the card (a legacy branch for an older card), or the open-source
     nouveau.

   In the timezone and country lists, Esc goes back to the question before
   them (with no detected timezone, it asks whether to choose one or cancel). It shows a summary, mirrors included, where **Change an answer...**
   asks any one question again (a new keyboard layout asks for the passwords
   again too), and nothing is written until you choose **Wipe DISK and
   install**. Cancelling at any point changes nothing; run `lyona-install` to
   start again.
4. **It installs on its own:** Arch with `archinstall`, then lyona's full
   profile as your user, the CachyOS repositories and the `linux-cachyos`
   kernel (normally the only kernel; see "CachyOS repositories and kernel"
   below). A progress bar shows
   each step. If something did not go as chosen (a driver that could not be
   installed, for example), the last screen lists it and waits for Enter;
   otherwise it reboots after 15 seconds. Leave the USB stick in until then; if
   the installer starts again instead of lyona, remove it and restart.
   The full log is `/var/log/lyona-postinstall.log` on the new system. It
   gives each step's start and duration, and ends with a table of where the
   install's time went, archinstall included.

If a step fails, a menu offers to retry it, show the log, or drop to a shell,
and says what state the machine is in. If `archinstall` fails, **Retry** runs
it again with your answers; the disk may already be erased by then.

**Without the wizard** (partitioning of your own): run `archinstall`
yourself from the live medium, then `/root/lyona-postinstall.sh` to install
lyona onto it.

### Boot splash

An image install boots with the lyona splash, the one the install medium
boots with: the logo on the theme's background, drawn by Plymouth. On an
encrypted disk it is also where you type the encryption password, in a box
under the logo, with the keyboard layout you chose. With the splash, the desktop's login screen comes
up about a tenth of a second later (measured in a VM).

The install sets it up with:

- the `plymouth` package, and the generated theme in
  `/usr/share/plymouth/themes/lyona`, selected in
  `/etc/plymouth/plymouthd.conf`;
- the `plymouth` hook in `/etc/mkinitcpio.conf`, after `udev` and so before
  `encrypt`;
- `splash` on the kernel command line, added by
  `/etc/default/grub.d/90-lyona-splash.cfg` rather than an edit of
  `/etc/default/grub`.

If any of it fails, the install puts the hooks back, says so on its last
screen, and the system boots without the splash.

To turn it off, delete the drop-in and the hook, then rebuild the initramfs
and the GRUB menu:

```bash
sudo rm /etc/default/grub.d/90-lyona-splash.cfg
sudo sed -i -E '/^HOOKS=/ s/ plymouth([ )])/\1/' /etc/mkinitcpio.conf
sudo mkinitcpio -P
sudo grub-mkconfig -o /boot/grub/grub.cfg
sudo pacman -Rns plymouth   # optional: its services also run without the splash
```

`install.sh` on an existing system does not add the splash.

On the aarch64 medium, the install also adds
`/etc/default/grub.d/90-lyona-console.cfg`, with `console=tty0
plymouth.ignore-serial-consoles`. Without it, a machine whose firmware names
a serial console sends the kernel console there alone, and an encrypted disk
asks for its password on the serial port while the screen stays black. Keep
it when you turn the splash off.

## Install on ARM (aarch64)

lyona runs on 64-bit ARM machines on Arch Linux ARM. Some machines are
supported, validated by a real install, and some are experimental: built and
expected to work, but not validated there. The full table, with what each
validation did not cover, is in
[SPEC.md section 4](https://github.com/technicks89/Lyona/blob/main/SPEC.md#4-arch-support-contract).

| Your machine | What to use | Status |
| --- | --- | --- |
| A virtual machine on an aarch64 host (QEMU/KVM, libvirt) | [The generic aarch64 image](#the-generic-aarch64-image) | Supported |
| Dell XPS 13 9345 | [The generic aarch64 image](#snapdragon-x-laptops) | Supported |
| Another Snapdragon X laptop | [The generic aarch64 image](#snapdragon-x-laptops) | Experimental: not tested |
| Another aarch64 machine that boots UEFI | [The generic aarch64 image](#the-generic-aarch64-image) | Experimental |
| Raspberry Pi 4 | [The Raspberry Pi image](#the-raspberry-pi-image) | Supported |
| Raspberry Pi 5 | [The Raspberry Pi image](#the-raspberry-pi-image) | Experimental |
| Arch Linux ARM already installed | [`install.sh`](#install-on-an-existing-arch-system) | Experimental |

NVIDIA GB10 (DGX Spark) and N1X machines, and 32-bit ARM, are not supported.

The aarch64 images are published beside the x86_64 image from
2026.11.0-beta.1 on: `lyona-VERSION-aarch64.iso` and
`lyona-VERSION-rpi-aarch64.img.xz`. They are listed in the same
`lyona-VERSION-SHA256SUMS` and signed the same way, so check them as in step 1
of [Install from the image](#install-from-the-image), with the aarch64 file
name. To build them yourself, see
[Releasing](https://github.com/technicks89/Lyona/blob/main/docs/RELEASING.md).

### The generic aarch64 image

One image for virtual machines, Snapdragon X laptops and other aarch64
machines that boot UEFI. It does not boot a Raspberry Pi; use
[the Raspberry Pi image](#the-raspberry-pi-image) there.

1. **Download and check** `lyona-VERSION-aarch64.iso`, as above.
2. **Write it to a USB stick** with the same `dd` command as on x86_64, using
   the aarch64 file name. For a virtual machine, attach the ISO as a USB stick
   or a CD instead.
3. **Boot it** with Secure Boot off, as on x86_64: the boot loader is not
   signed. The medium boots UEFI only, and shows no boot menu. It needs at
   least 1.5 GiB of memory to boot; the virtual machines lyona was validated
   on had 8 GiB.
4. **The wizard** asks the same questions as on x86_64, with these
   differences: the mirrors are Arch Linux ARM's (see the mirrors question
   above), and there is no NVIDIA driver question. The install uses Arch
   Linux ARM's `linux-aarch64` kernel. There are no CachyOS repositories or
   kernel, and the [differences on ARM](#what-is-different-on-arm) apply.

In a virtual machine, use a virtio-gpu display: Mesa then renders in software,
and Picom chooses its XRender backend. QEMU/KVM by hand and libvirt
(`virt-install`, virt-manager) are validated. UTM, Parallels and VMware Fusion
on Apple Silicon are not tested.

### Snapdragon X laptops

The generic aarch64 image boots Snapdragon X laptops (X Elite and X Plus) from
a device tree, a description of the laptop's hardware that their firmware does
not give Linux. The image carries every Snapdragon X device tree the kernel
has, and picks the laptop's own at boot from its hardware IDs. A laptop is
covered only if mainline Linux has its device tree.

**The Dell XPS 13 9345 is supported.** To install on it:

1. Turn Secure Boot off in the firmware settings, and boot the USB stick from
   the firmware's one-time boot menu.
2. The medium copies itself into memory before the wizard starts, because the
   USB stick drops off the bus for a moment when the laptop's USB-C hardware
   comes up. From a USB 3 stick this takes about 50 seconds with the splash on
   screen, then the screen is black for a few seconds before the wizard
   appears.
3. The wizard erases the disk you choose. The internal drive holds Windows:
   install to a USB SSD instead if you want to keep it.
4. The install adds the laptop's support: its firmware, its kernel arguments,
   a GRUB step that loads its device tree at every boot, kernel updates
   included, and the `schedutil` CPU frequency governor, so the cores do not
   sit at full speed when idle.

Known gaps on the XPS 13 9345: there is no sound, because the kernel's device
tree has no sound card for it yet. External displays, suspend and resume, and
battery life have not been tested.

**Other Snapdragon X laptops are experimental.** The medium should boot them,
and the install gives the new system the same support as on the XPS: it loads
the device tree the medium booted with, from the new system's kernel. None of
this has been tested on another laptop. If one installs, or does not, please
[report it](#reporting-a-problem-on-arm) with the laptop's model.

### The Raspberry Pi image

One image for the Raspberry Pi 4 (supported) and the Raspberry Pi 5
(experimental). A Pi has no installer: the image is lyona already installed,
with no user yet, and its first boot asks the questions.

1. **Download and check** `lyona-VERSION-rpi-aarch64.img.xz`, as above.
2. **Write it to an SD card** of 8 GB or more, which erases the card. The image
   is about 5.7 GiB written out, and its first boot grows it to fill the card.
   With Raspberry Pi Imager, choose **Use custom** under the operating
   systems, pick the `.img.xz`, and say no to OS customisation: the first boot
   asks those questions itself. Or, with `/dev/sdX` the card as `lsblk` shows
   it:

   ```bash
   xzcat lyona-VERSION-rpi-aarch64.img.xz | sudo dd of=/dev/sdX bs=4M status=progress oflag=sync
   ```

3. **Boot the Pi** with a display, a keyboard and, if you can, a network
   cable. The first boot grows the root partition to the card and makes this
   machine's own package keyring and SSH host keys. Then a wizard on the
   screen asks for the keyboard layout, the network (it offers Wi-Fi when there
   is no cable), your user name and password, the hostname and the
   timezone. It needs a network connection to finish. It shows a summary to
   confirm, where **Change the answers** asks them again.
4. **It finishes on its own:** it creates your user and sets up your account,
   then the login screen appears. If the first boot is interrupted, for example
   by a power cut, it starts again cleanly at the next boot. If a step fails,
   it offers **Start again** or **Power off**. The log is
   `/var/log/lyona-firstboot.log`.

On a Pi 4, Picom is off at login, because it makes the desktop unusable with
the Pi 4's GPU (see [Troubleshooting](troubleshooting.md#picom-is-off-on-a-raspberry-pi-4)).
A Pi 4 cannot suspend, so Suspend is not offered there. Put your own boot settings in
`/boot/custom.txt`, not in `config.txt`
([how](troubleshooting.md#the-raspberry-pi-images-boot-settings-and-splash)).
Not tested: booting a Pi 5 from NVMe (the image turns its PCIe connector on),
and two displays on a Pi 4.

### What is different on ARM

- **Packages** come from Arch Linux ARM's repositories and mirrors. Most of
  its mirrors, the default one included, serve HTTP only; pacman checks every
  package's signature.
- **The kernel** is `linux-aarch64` from the generic image, or `linux-rpi` on a
  Raspberry Pi. The CachyOS repositories and kernel are x86_64 only.
- **No gaming profile:** Steam, Gamescope and GameMode need the 32-bit
  `multilib` repository, which Arch Linux ARM does not have.
- **No NVIDIA driver question**, as no supported ARM machine has an NVIDIA GPU.
- **A Raspberry Pi has a first-boot wizard** instead of the installer.
- **Updates:** `pacman -Syu` and Settings update the packages as on x86_64.
  `lyona-update` only installs a release that carries aarch64 support; if your
  channel has none, `check` says so and downloads nothing (see
  [Updating](updating.md)).

### Reporting a problem on ARM

[Open an issue](https://github.com/technicks89/Lyona/issues) and say, as the
bug report form asks:

- the architecture (`uname -m`) and the kernel (`uname -r`);
- the machine: on a Raspberry Pi, `cat /sys/firmware/devicetree/base/model`;
  on a laptop or other UEFI machine, `cat /sys/class/dmi/id/sys_vendor
  /sys/class/dmi/id/product_name`; for a virtual machine, the host and the
  hypervisor;
- what you installed from (the generic aarch64 image, the Raspberry Pi image
  or `install.sh`) and its version;
- the log of the install: `/var/log/lyona-postinstall.log` (readable by root)
  after the generic image, `/var/log/lyona-firstboot.log` on a Pi, and
  `journalctl -b -p err` for errors in the current boot.

## Install on an existing Arch system

On Arch Linux ARM (aarch64, experimental; see
[Install on ARM](#install-on-arm-aarch64)), do its own first steps before
the installer: initialise and populate the keyring (`pacman-key --init`,
`pacman-key --populate archlinuxarm`), upgrade (`pacman -Syu`), install
`sudo` and `git`, and use an account in `wheel` with `sudo` rights. Also set
a locale, because its root filesystem ships `LANG=C`, which Qt warns about at
every login. Uncomment yours (for example `en_US.UTF-8 UTF-8`) in
`/etc/locale.gen`, then run:

```bash
sudo locale-gen
sudo localectl set-locale LANG=en_US.UTF-8
```

### 1. Clone

Everything below runs from the checkout:

```bash
git clone https://github.com/technicks89/Lyona.git lyona
cd lyona
```

### 2. Run the installer

The installer installs the packages, builds dwm, installs it and sets up your
account, all from the checkout. See its plan first, then install:

```bash
./install.sh --dry-run
./install.sh
```

It installs the `full` profile unless you choose another with `--profile`:
`core` for the required build/X11/session packages and the terminals,
`recommended` for the complete desktop layer, or `full` for optional extras
such as wallpapers and display-manager setup. On x86_64 Arch, `full` can also
install Steam, Gamescope, GameMode, MangoHud, and GOverlay after repository
approval.
See [Dependencies](./dependencies.md) for exactly which
packages each profile installs.
The installer separately asks before enabling the `multilib` repository for
Steam, Gamescope, GameMode, and MangoHud. Declining skips the gaming subset
without affecting other full-profile extras.

The script requires `ID=arch`, or `ID=archarm` on aarch64 (Arch Linux ARM),
before handling dependency installation, font
copying, display-manager integration, or config placement. Every other
operating-system identity is rejected before changes are made.
Existing user configuration and `.xinitrc` files are preserved. Upgrades remove
the known legacy `dwm-graphical-session.service` and
`wm-graphical-session.service` early-start configuration so XDG applications
start only after the X11 display environment is available; customized user
units are disabled from early startup but otherwise preserved.

System files are installed with `sudo`, while configuration and data under the
user's XDG directories are installed as that user.

**Time synchronization** is on by default, in every profile. When no
other time service keeps the clock, the installer enables and starts
`systemd-timesyncd`, which comes with `systemd`, so nothing is downloaded for
it; the summary says so first. If `chronyd`, `ntpd` or `openntpd` is enabled or
running, it is kept and `systemd-timesyncd` is not enabled beside it, and a
masked `systemd-timesyncd` is left masked. Running the installer again changes
nothing. An image install has it from `archinstall` already. Once lyona has
seen it on, it records that in `/var/lib/lyona/time-sync`, so if you turn it
off later, in Settings or with `timedatectl set-ntp false`, running the
installer again leaves it off and says so. An existing install gets it
the next time the installer runs.

Every profile and Arch image installs three terminals, and `dwm-terminal`
(the `Super` + `X` binding) opens the best one the GPU can run: Ghostty with
OpenGL 4.3, kitty with OpenGL 3.3, and xfce4-terminal, which draws on the CPU,
otherwise. Arch Linux ARM does not package Ghostty, so there the choice starts
at kitty. The choice is made when a terminal opens, not at install, so it
follows a GPU or driver change; see
[Configuration](configuration.md#hotkeystoml--live-keybinds) to choose a terminal yourself.
tmux is installed too, as the optional terminal workspace: set `DWM_TMUX=1` to
open every plain terminal in it (not `dwm-terminal -e COMMAND`).

When matching vendor XDG entries exist for Picom, the polkit agent, or Light
Locker, the installer copies each entry to the user autostart directory and
adds only the dwm session exclusion. Original commands and vendor session
guards remain intact, no entry is created when the vendor entry is absent, and
existing user entries are preserved.

Installer package profiles are selected with `DWM_INSTALL_PROFILE`:

- `core`: required build packages, X11/session runtime, the terminals
  (Ghostty, kitty, xfce4-terminal) and tmux.
- `recommended`: `core` plus the recommended desktop layer such as Quickshell,
  Picom, Feh, Dex, fonts, theming, screenshot, audio, Bluetooth control and
  tray tools, brightness tools, Flatpak, the GTK desktop portal, GNOME
  Keyring, which a display-manager login unlocks, the Thunar file manager
  (Super+E), and NetworkManager with the Wi-Fi regulatory database
  (`wireless-regdb`). NetworkManager is enabled only when no other
  network manager (systemd-networkd, iwd, ConnMan, dhcpcd or netctl) is in use,
  and starts at the next boot. The exception is Arch Linux ARM's own setup,
  systemd-networkd with its two stock DHCP files: there an interactive install
  asks (yes by default) to switch to NetworkManager at the next boot, and an
  unattended one switches only with `--switch-to-networkmanager`. Any other
  systemd-networkd setup is left alone. To switch back:
  `sudo systemctl disable NetworkManager.service && sudo systemctl enable systemd-networkd.service`. Bluetooth (`bluetooth.service`, from `bluez`)
  is enabled and started when the unit is installed, unless it is masked.
  So are the printing services, `cups.socket`, `cups.path` and
  `avahi-daemon.service`, which finds network printers. For their `.local`
  names, `mdns4_minimal [NOTFOUND=return]` is added to the `hosts:` line of
  `/etc/nsswitch.conf`, after `files`; the original is kept as
  `nsswitch.conf.lyona.bak`. A line that already has an mDNS entry, or has
  neither `resolve` nor `dns`, is left alone.
  Avahi also announces this computer's name and addresses on the local network.
  To keep finding printers without that, set `disable-publishing=yes` under
  `[publish]` in `/etc/avahi/avahi-daemon.conf` and restart
  `avahi-daemon.service`. To turn Avahi off, stop and mask it:
  `sudo systemctl mask --now avahi-daemon.service avahi-daemon.socket`; the
  installer then leaves it and `nsswitch.conf` alone. While Avahi runs,
  `lyona-avahi-hostname.path` restarts it when the host name changes.
  The installer does not set your Wi-Fi country
  on an existing system; when none is set it says how to (see
  [Troubleshooting](troubleshooting.md#wi-fi-is-slow-to-connect-or-5-ghz-fails)). It also
  installs Celluloid, mpv, and sxiv, and gives a fresh account Celluloid for
  audio and video and sxiv for images through `scripts/seed-default-apps.sh`,
  which also makes Thunar the folder handler when Thunar is installed. An
  existing MIME preference file is never replaced; change these in Settings >
  Defaults when updating an existing account. It makes `lyona-appimage` the
  AppImage handler unless another is set (see below), and installs the
  available Arch GTK theme packages. A matching GTK
  theme is generated for every palette in `config/themes.toml`, so GTK
  applications follow the active theme without a downloaded theme pack.
  It also installs the [mybash](https://github.com/technicks89/mybash) shell
  configuration: git's own `git-prompt.sh` prompt, Fastfetch, `fzf`, `z` and
  `highlight`, cloned into `~/.local/share/mybash` and linked from `~/.bashrc`
  and `~/.config/fastfetch/config.jsonc`. (Before 2026.12 it also linked
  `~/.config/starship.toml` and `~/.local/bin/starship-theme`; `install.sh` or
  `install-mybash` removes those two links once the checkout is updated, and
  only when they point into it. `lyona-update` does not update mybash.) Any of those files that was there before is
  kept beside it, as for example `~/.bashrc.bak.20261003-142501`; re-running
  the installer leaves links that are already in place alone. Those links
  point into the checkout, so editing `~/.bashrc` edits the checkout: running
  the installer again updates a checkout without changes to the reviewed
  mybash version in place, and leaves one with your edits as it is.
  Offline, the existing checkout is kept.
  - **No Topgrade any more.** Earlier releases installed Topgrade here.
    `lyona-upgrade-all`, which every profile now builds and installs, replaced
    it (see Updating). A `topgrade-bin` an earlier install put on the system
    stays, as your own package: remove it with
    `sudo pacman -Rns topgrade-bin` if you no longer want it.
- `full`: `recommended` plus optional extras such as wallpapers, display-manager
  setup, `rsync` and `autorandr`. x86_64 Arch full installs also
  include Steam, Gamescope, 64-bit and 32-bit GameMode and MangoHud support,
  and GOverlay to configure MangoHud, after separate repository approval.
  The installer enables the `multilib` repository for Steam, Gamescope,
  GameMode, and MangoHud, and installs them, with this machine's Vulkan
  drivers, in the same transaction as everything else. It then adds the
  invoking user to the `gamemode` group; log out and back in before using its
  privileged tuning helpers.

The default is `full` to preserve the historical automated installer behavior.

The installer installs every package of the chosen profile in one `pacman -Syu
--needed` transaction, so **it also upgrades the system**, as installing on an
out-of-date Arch system should, never leaving a partial upgrade. Packages already
installed are left alone, so re-running it is safe. The gaming packages are in
the same transaction: `multilib` is enabled first, once you approve it, and the
transaction syncs it with the other repositories.

- **A package missing from the repositories:** an optional one (`maim`, a GTK
  theme, `qt6ct`, LibreWolf and so on) is left out with a warning, and the
  transaction is retried once without it. Without `maim`, for example, the
  screenshot hotkeys stay disabled.
- **A required one** (the build tools, X11, the session's runtime and the
  desktop itself) stops the install before anything of lyona's is installed.
- **Interactive runs** let `pacman` ask before it installs; `--non-interactive`
  runs it with `--noconfirm`.

For a minimal install:

```bash
DWM_INSTALL_PROFILE=core ./install.sh
```

The same profile can be selected with a flag:

```bash
./install.sh --profile core
```

Interactive runs print the resolved package plan before prompting. For CI,
packaging checks, or scripted validation, use the non-interactive flags:

```bash
./install.sh --dry-run --non-interactive --profile core
./install.sh --non-interactive --yes --profile recommended
./install.sh --non-interactive --yes --profile full --enable-arch-gaming-repos
./install.sh --non-interactive --yes --profile full --cachyos-kernel
```

A non-interactive run cannot type a password, so it installs yay only where
`sudo` needs none; otherwise it says so in its summary and its closing warnings,
and `install-yay` adds yay later from a terminal.

**dwm build settings.** A new `config.h` uses `config.def.h`'s defaults: the
monitor's refresh rate, font size 12, Super as the modifier, and the usual
layout. To choose them, add `--configure-build`. The installer then asks
before its summary, and asks again when an answer isn't valid. Your answers
become `config.h` only once you accept the summary. Unattended, set
`DWM_REFRESH_RATE`, `DWM_FONT_SIZE`, `DWM_MODKEY` and the other values in
`scripts/configure-build.sh --help`. An existing `config.h` is always kept.

Without `--enable-arch-gaming-repos`, unattended Arch full installs skip
Steam, Gamescope, GameMode, MangoHud, and GOverlay rather than changing
repository trust.
An already-enabled `multilib` counts as approval, since nothing in
`pacman.conf` has to change -- this is what installs from the lyona ISO get,
because the ISO ships `multilib` enabled.

### AppImages

Opening an AppImage file, for example from Thunar or your browser's downloads,
asks first: **Add and run**, **Add only** or **Cancel**, with where it was
downloaded from when the browser recorded it. Only run programs you trust.
Closing the question is Cancel, and the file stays where it was. Run from a
terminal, `lyona-appimage open FILE` asks there instead.

Adding moves it to `~/Applications`, makes it executable, and writes a launcher
entry with the name and icon from inside the AppImage. `lyona-appimage` reads
them with `unsquashfs` and never runs the file to do so. **Add and run** then
starts it; opening it again later just starts it, without asking. Take one out
again with `lyona-appimage remove NAME` (`lyona-appimage list` shows them): the
file goes to the trash, and its entry and icon are removed. `fuse2` lets
the classic AppImages run, and both it and `squashfs-tools` come with the
recommended desktop.

Gear Lever is no longer installed by default: it needs about 1.7 GB of Flatpak
runtimes. Add `--with-gearlever` (or set `DWM_INSTALL_GEARLEVER=true`)
to install it from Flathub; it then opens AppImages instead, with in-place
updates and its own window. An existing
Gear Lever is kept, and stays the AppImage handler. If an earlier image install
left Gear Lever pending for the first login, the next `install.sh` run cancels
that unless `--with-gearlever` is given.

### Flatpak prerequisites

The recommended and full profiles install the `flatpak` package. With
`--with-gearlever`, Gear Lever sets up the official Flathub remote for the
target user before it installs anything. The remote is verified, not just present: setup stops with an error
if a `flathub` remote points anywhere but `https://dl.flathub.org/repo`, has
signature verification disabled, or is disabled. If there is no `flathub`
remote it adds the official one and checks it again. Repeated setup keeps
existing apps and remotes, and an app that is already installed never needs the
remote, so it reports as installed even when the remote is not healthy.

After fixing a setup error, retry `scripts/install-gearlever` from the source
checkout. To prepare and verify only the user remote, run
`scripts/dwm-flatpak-setup --user`. If Flatpak is missing, rerun
`./install.sh --profile recommended` first.

### CachyOS repositories and kernel

Installs from the lyona ISO get this automatically and are not asked about
it. The baseline CachyOS repository is added to the live medium *before*
`archinstall` runs (only that one: it needs no CachyOS `pacman`, so the live
medium is never half upgraded), and `pacstrap` fetches the base system as
CachyOS baseline builds. The postinstall then moves the new system to your
CPU's level (`v3` or `v4`) with `lyona-cachyos raise-level`, a full upgrade
that downloads the base packages a second time: about 340 MiB, under a minute
on a fast connection. A CPU at the baseline level skips that step; if it was
skipped for another reason, `sudo lyona-cachyos raise-level` does it later. The
installed system inherits the live medium's `pacman.conf` along with the
CachyOS mirrorlists and keyring, and `archinstall` installs `linux-cachyos` as
the only kernel. If the CachyOS mirror cannot be reached,
the install continues on the stock Arch repositories, with the stock Arch
kernel, instead of failing. If the repositories can be reached again later in
the install, `linux-cachyos` is added then and made the default, and the stock
kernel stays beside it, in the boot menu.

To keep installs fast, there is one kernel, apart from that case, and
no fallback initramfs. CPU microcode comes with the base system on real
hardware, and the boot menu is generated once. Where the stock kernel was kept,
it is also a way back: choose it in the boot menu.

**PackageKit and the optimized packages.** pacman takes `Architecture = auto`
as this CPU's levels too (`x86_64 x86_64_v2 x86_64_v3`, and `x86_64_v4` on a
CPU with AVX-512, as `pacman-conf Architecture` shows), but PackageKit, which
installs updates from Settings -> System, takes it as `x86_64` alone and
refuses every package from a CachyOS level repository. lyona gives PackageKit
pacman's list: an `Architecture` line in `/etc/PackageKit/alpm.d/pacman.conf`,
after its `Include`, marked as lyona's. PackageKit also puts a written-out list
(`Architecture = x86_64 x86_64_v3`), or several `Architecture` lines, whole
into the repositories' addresses, so every download fails; with one of those,
in `pacman.conf` or in a file its `[options]` include, it reads
`/etc/PackageKit/alpm.d/lyona-pacman.conf` instead: a copy of `pacman.conf`,
with those included files written in, whose `Architecture` is the first one,
as pacman uses it. With `auto`, what lyona's setup writes, there is no copy.

PackageKit reads all this only when it starts, so a drop-in for its service
(`/etc/systemd/system/packagekit.service.d/lyona-architectures.conf`) runs
`lyona-cachyos sync-packagekit` first: a change to `pacman.conf`, by hand or
by a package, is picked up the next time PackageKit starts. `lyona-cachyos
add-repos` and `raise-level` run it too, and so does installing or updating
lyona. `sudo lyona-cachyos sync-packagekit` does it by hand. When it changes
something, it asks a running PackageKit to quit once its transaction is done,
so the next request starts it with the change; when nothing changed, it asks
nothing. If PackageKit still behaves as before, restart it yourself while
nothing is installing: `sudo systemctl restart packagekit`. `lyona-update
rollback` restores the drop-in as it was before the update it undoes, and
`make uninstall` puts PackageKit's file back. Because PackageKit's file is locally modified, a PackageKit upgrade that
changes it leaves a `.pacnew` beside it, which pacman reports.

**Qt part way through an update.** The CachyOS repositories come before Arch's,
and can publish some Qt modules of a new release before the rest. pacman would
install the mix, and Quickshell would not start. `install.sh` checks the
installed Qt modules after its package transaction: when they are from
different Qt releases, it installs them again from Arch's `extra` repository,
which publishes each release whole, and says so. A later `pacman -Syu` brings
back CachyOS's builds once theirs is newer. The check covers installs only. If
the panel disappears after a system update, a mixed Qt is the likely cause:
update again once CachyOS has finished, usually within a day, or run
`sudo pacman -S extra/qt6-base extra/qt6-declarative` with every other installed
`qt6-*` module of that release.

**If the new system does not boot,** recover it from the install medium. Boot
it, press Ctrl+C at the installer's first question, which cancels it and leaves
a root shell, and find the disk with `lsblk`. The installer made two partitions on it: the first is
`/boot` (the EFI system partition on UEFI, ext4 on legacy BIOS), the second is
the root filesystem. With the disk at `/dev/sda` (an NVMe disk's partitions are
`/dev/nvme0n1p1` and `/dev/nvme0n1p2`):

```sh
cryptsetup open /dev/sda2 root     # only for an encrypted install; then use /dev/mapper/root below
mount /dev/sda2 /mnt               # or: mount /dev/mapper/root /mnt
mount /dev/sda1 /mnt/boot
arch-chroot /mnt
```

**To keep a second kernel or the fallback image for recovery,** add them after
installing. The fallback image is set per kernel, in that kernel's preset under
`/etc/mkinitcpio.d/`: `linux-cachyos.preset`, or `linux.preset` on an install
without the CachyOS repositories. The second kernel here is the CachyOS LTS
one; on an install without CachyOS, use `linux-lts` instead.

```sh
sudo pacman -S linux-cachyos-lts linux-cachyos-lts-headers   # a second kernel (linux-lts linux-lts-headers without CachyOS)
sudo sed -i "s/^PRESETS=.*/PRESETS=('default' 'fallback')/" /etc/mkinitcpio.d/*.preset
sudo mkinitcpio -P                                            # build every kernel's images
sudo grub-mkconfig -o /boot/grub/grub.cfg                     # list them in the boot menu
```

Installs from earlier images keep their `linux-cachyos-lts`, stock kernel and
fallback images; nothing removes them.

On an existing system, the installer can do the same, but both steps are
opt-in and are never enabled by default:

```bash
./install.sh --profile full --enable-cachyos-repos
./install.sh --profile full --cachyos-kernel
```

`--cachyos-kernel` implies `--enable-cachyos-repos`. Interactive runs ask for
both separately; `DWM_INSTALL_CACHYOS_REPOS=true` and
`DWM_INSTALL_CACHYOS_KERNEL=true` are the environment equivalents.

Adding the repositories imports and locally signs the CachyOS signing key,
installs the CachyOS keyring and mirrorlists, replaces `pacman` with the
CachyOS build that understands the ISA-specific mirrorlists, adds the
repository set matching this CPU (`znver4`, `x86-64-v4`, `x86-64-v3`, or the
plain `cachyos` repository) above `[core]`, and upgrades the system to the
optimized packages. `pacman.conf` is backed up first and restored if any step
fails or is interrupted.

The kernel step installs `linux-cachyos` and makes it bootable: GRUB configurations are regenerated, and systemd-boot installs
get a copy of the existing loader entry pointing at the new kernel image. Any
other bootloader is reported so the entry can be added by hand. The existing
kernel is left installed and bootable.

Kernel headers are only needed to build out-of-tree modules, so they are not
installed by default. Pass `--with-headers` to `lyona-cachyos install-kernel`
to include them; they are also included automatically when DKMS is already
present, which is what the NVIDIA driver path relies on.

The same steps are available on their own afterwards:

```bash
lyona-cachyos status
lyona-cachyos add-repos              # --no-upgrade to skip the system upgrade
lyona-cachyos raise-level            # from the baseline repository to your CPU's level
lyona-cachyos install-kernel         # --with-headers to include kernel headers
```

### X server: XLibre or Xorg

A new install on x86_64 runs
[XLibre](https://github.com/X11Libre/xserver), a fork of the Xorg server that
is still in active development. Arch's Xorg server is the alternative, and you
can switch either way at any time. Only the server and its driver modules
differ: dwm, Picom, Quickshell, `startx`, LightDM and the `xorg-x*` tools are
the same on both.

- **The install image** uses XLibre. To install Xorg instead, choose
  **Change an answer... > X server** at the summary.
- **`./install.sh`** on a system with no X server installs XLibre; pass
  `--x-server xorg` for Xorg. A system that already has a server keeps it.
- **With the proprietary NVIDIA driver,** both install Xorg (see below).
- **aarch64** always uses Xorg: XLibre publishes no aarch64 packages.
- **Updates** never change the server. An install from before 2026.12.0
  stays on Xorg until you switch.

If XLibre's repository or key can't be set up during the install, the image
installs Xorg instead and says so on its last screen, and you can switch
later. `./install.sh` does the same when XLibre is its default; with an
explicit `--x-server xlibre`, it stops instead.

XLibre isn't in Arch's repositories. Using it adds XLibre's own repository,
`[xlibre-stable]` (`https://packages.xlibre.net/arch/stable/$arch`), to the end
of `/etc/pacman.conf`, after backing the file up. Its packages are signed by
the XLibre for Arch Linux maintainers' key, which lyona checks against the
full fingerprint `0C92 3130 01CF CA27 627B 9098 B97F 7C61 3F35 9424` before
it signs the key locally.

```bash
lyona-x-server status            # x-server: xorg|xlibre, and the repository
lyona-x-server plan xlibre       # what a switch would replace; changes nothing
sudo lyona-x-server use xlibre   # switch to XLibre
sudo lyona-x-server use xorg     # switch back to Xorg
```

At install time, `./install.sh` chooses explicitly with either of:

```bash
./install.sh --x-server xlibre
./install.sh --x-server xorg
```

A switch replaces every installed package of the server at once, in one
`pacman -Syu` transaction that also upgrades the system:

- the server (`xorg-server` and `xlibre-xserver`) and its common files;
- Xvfb, Xephyr and Xnest, when they are installed;
- each `xf86-input-*` and `xf86-video-*` driver, swapped for the matching
  `xlibre-input-*` or `xlibre-video-*` one.

XLibre's drivers are built for its own driver interface, so an installed
driver XLibre has no version of (one from the AUR, say) stops the switch
before any package changes. Remove it first, or stay on Xorg. pacman downloads
and checks every package before it removes one, so a switch that fails there
(a download, a signature, a conflict) leaves the server you had. In both
cases lyona takes back what it set up for the switch: the repository section,
and the signing key when this switch imported it.

Before the transaction, lyona records what it replaces in
`/var/lib/lyona/x-server-switch`, `xlibre-meta` included when the switch
removes it. A transaction cut off part-way (power lost, a full disk) can leave
packages of both servers, or neither. On the console, `lyona-x-server status`
then reports the unfinished switch. Run `sudo lyona-x-server use xlibre` to
finish it, or `sudo lyona-x-server use xorg` to go back. Either one installs
every recorded package missing on the side you choose and restores each one's
dependency status, also for packages the cut-off transaction did install. It
deletes the record once all of that succeeds; if only the dependency marking
fails, the record stays for another run. The repository and its signing key
stay configured until then, since both need them. Only one switch runs at a
time: a second one, started meanwhile, stops with a message.

Log out and back in, or reboot, after a switch: the running server is the old
one until it restarts.

**If XLibre doesn't start,** press Ctrl+Alt+F2, log in on the console and run
`sudo lyona-x-server use xorg`. It needs the network: the switch is a
`pacman -Syu`, which syncs the repositories first, so it fails offline even
when pacman's cache holds the Xorg packages. Switching back removes the `[xlibre-stable]`
section lyona wrote (a section you wrote yourself is left alone). The signing
key stays in pacman's keyring, still trusted: pacman would accept a package it
signed, from a file or another repository, until you delete the key with
`sudo pacman-key --delete 0C92313001CFCA27627B9098B97F7C613F359424`. A later
switch reuses it.

**The proprietary NVIDIA driver:** XLibre names support for the legacy 340,
390 and 470 branches only, and lyona hasn't tested any of them on XLibre. With
`nvidia-utils` or a legacy `nvidia-*xx-utils` installed, `use xlibre` refuses
unless you add `--force` (`--x-server-force` for the installer), and a new
install with that driver gets Xorg.

**Not on aarch64:** XLibre publishes no aarch64 packages, so ARM systems stay
on Xorg.

**Known issue:** XLibre's Xvfb (25.1.11) reports a 1280x1024 RandR output
whatever screen size it is started with. This affects headless test displays,
not a desktop on real monitors. Every test that starts its own Xvfb corrects
the output size once Xvfb is ready, with `tests/xvfb-match-screen`
(`lyona_xvfb_match_screen` in `tests/lib.sh`, `match_screen` in
`tests/lyona_xvfb.py`), so the full suite runs on XLibre too. It changes
nothing on Xorg's Xvfb. XLibre has fixed this upstream (X11Libre/xserver
65f586fd0), after its 25.1.12 and 25.2.4 releases.

Upgrades preserve an existing `hotkeys.toml`. A `terminal` variable that is
still `"alacritty"`, the default before 2026.12, becomes `"dwm-terminal"`
(see below); a terminal you chose yourself is kept.

### Updates reach existing accounts

`install.sh` and `lyona-update` (through `make install-user`) both run
`scripts/lyona-reconcile-user`, so an updated account gets the same per-user
changes as a fresh install of the same profile. Running it again changes
nothing.

- The install profile is recorded in
  `${XDG_STATE_HOME:-$HOME/.local/state}/lyona/install-profile`. An account
  installed before it was recorded counts as `recommended` when Quickshell is
  installed, `core` otherwise.
- `recommended` and `full`: the browser, media and image defaults for an
  account with none yet, and `lyona-appimage` as the AppImage handler unless
  another is set.
- Every profile: a key binding in `~/.config/lyona/hotkeys.toml` that is still
  exactly an earlier release's default is moved to this release's, for example
  the raw Quickshell IPC calls to `lyona-shell` and Super+Shift+Q to the
  logout that asks first. A line you changed is never touched, the previous
  file is kept as `hotkeys.toml.bak.DATE`, and a symlinked file is left alone.
  The old defaults are listed in `scripts/hotkeys-migrations`. The 2026.12
  record moves `terminal = "alacritty"` to `terminal = "dwm-terminal"`.
- Every profile: the rules for the shell's own windows, and since 2026.12 the
  Ghostty and xfce4-terminal swallowing rules, that `window-rules.toml` lacks
  are added (`scripts/window-rules-additions`); a rule you have for that title
  or class is never touched, and a class you name covers any class it is part
  of, as dwm matches it (`class="ghostty"` covers `com.mitchellh.ghostty`). A
  symlinked `window-rules.toml` is left alone, with a warning: add the rules it
  lacks from `scripts/window-rules-additions` by hand.
- Every profile: Thunar's **Open Terminal Here**, while it is still exactly the
  action seeded before 2026.12 (which ran Alacritty), is moved to
  `dwm-terminal`, with the previous file kept as `uca.xml.bak.DATE`.

An AUR helper (`yay`) is installed for you as a standing convenience tool, by
`scripts/install-yay`, the one script that builds it (the image installs it the
same way, before anything has passwordless sudo, and passes `--skip-yay` to
`install.sh`; a non-interactive run installs it only where `sudo` needs no
password, and `install-yay` from a terminal adds it later), independent of the package profiles above — none of the
required, recommended, or optional packages need it, since everything the
installer selects is available directly through official `pacman` repos
(`core`/`extra`/`multilib`). Lyona limits the AUR to where it is needed: today,
this `yay` helper, the live medium's driver
for an older NVIDIA card, and the `yay -Syu` that Settings -> System ->
**Update packages** runs for you (see `docs/AUR-PACKAGES.md`).

### GRUB boot menu theme

The installer ships the `CyberRe` GRUB theme and selects it by default on
machines that boot with GRUB, so the boot menu matches the rest of the
desktop instead of the stock text list.

Installing the theme files (`make install-system`) changes nothing about
booting — they are just data under `/usr/share/grub/themes/CyberRe`.
Selecting the theme is a separate step, because it edits the bootloader:

- `/etc/default/grub` is copied to
  `/etc/default/grub.lyona-backup-<timestamp>` before the first edit.
- `GRUB_THEME` is pointed at the installed theme.
- `GRUB_TERMINAL_OUTPUT` is commented out if present. GRUB draws themes only
  on `gfxterm`, so a `console` setting would leave the theme installed and
  invisible.
- `GRUB_GFXMODE` is set to `auto` if it is not already set, since the
  640x480 fallback letterboxes the theme's 1920x1080 background.
- `/etc/default/grub.d/90-lyona-menu.cfg` sets `GRUB_DISABLE_BOOTNEXT=true`.
  Since GRUB 2.16, every firmware boot entry (the firmware's boot manager, a
  DVD drive, network boot) otherwise gets its own top-level
  `... (EFI BootNext)` menu entry. This is a drop-in file, so
  `/etc/default/grub` isn't edited for it. If you set
  `GRUB_DISABLE_BOOTNEXT` in `/etc/default/grub`, your setting is kept. If
  you set it after the drop-in was written, the next `apply` removes the
  drop-in. A file at that path that isn't lyona's copy is never replaced.
- `/etc/default/grub.d/90-lyona-distributor.cfg` sets
  `GRUB_DISTRIBUTOR="Lyona"`, so the boot entries read "Lyona Linux" instead
  of "Arch Linux" (GRUB adds the " Linux" itself). If you named them yourself,
  with a `GRUB_DISTRIBUTOR` other than Arch's default in `/etc/default/grub`
  or a drop-in of your own (a CachyOS install's "CachyOS", for example), your
  name is kept, and the next `apply` removes lyona's drop-in if it was already
  written. A drop-in of yours that sorts after `90-lyona-distributor.cfg`
  always wins, even when it sets "Arch": `apply` warns and keeps that name. `grub-install` also reads `GRUB_DISTRIBUTOR` for the name of the
  firmware boot entry it registers: if you re-run it by hand, pass
  `--bootloader-id=` the name your firmware already lists (`--bootloader-id=GRUB`
  on a stock Arch install), or a second firmware entry is created.
- `grub-mkconfig` regenerates `/boot/grub/grub.cfg`. If it fails, running
  `apply` or `remove` again retries it, even when nothing else is left to
  change.

Every one of those is printed as it happens. Replaced lines are commented out
rather than deleted, so the previous values stay readable in the file next to
the backup.

Installs made from the x86_64 and aarch64 installer images boot with GRUB, so
they get the theme; the Raspberry Pi image does not use GRUB. Machines
that do not boot with GRUB are reported and left completely alone. A theme step
that fails does not fail the install.

Skip the bootloader edit with `--skip-grub-theme` (or
`DWM_INSTALL_GRUB_THEME=false`); the theme files are still installed, so it
can be selected later.

Manage it afterwards with:

```bash
lyona-grub-theme status    # detected bootloader and selected theme
lyona-grub-theme list      # installed themes
lyona-grub-theme apply     # select CyberRe (or apply <name>)
lyona-grub-theme remove    # undo CyberRe and lyona's entry settings; another theme is kept
```

The theme is vendored from
[ChrisTitusTech/bootloader-themes](https://github.com/ChrisTitusTech/bootloader-themes)
(MIT) so it is available during an offline install.

## Uninstall

First undo what changed files outside Lyona, while its commands are still
there:

```sh
lyona-grub-theme remove            # if this machine boots with GRUB; keeps a theme other than CyberRe
sudo lyona-x-server use xorg       # only if you want Xorg back
```

Turn off any use of a fingerprint in **Settings > Fingerprint** too.

If the installer set up LightDM, `/etc/lightdm/lightdm.conf` names the Lyona
session. Put your earlier file back, kept beside it as
`lightdm.conf.lyona.DATE.bak`, or set `user-session=` to another session.
LightDM keeps working without the greeter's Lyona theme, but offers a session
that is gone if you leave the line.

Then, from a checkout of the installed release:

```sh
sudo make uninstall
```

It removes dwm, Lyona's commands and system files, and the session from the
login screen, so have another session installed or be ready to use a text
console. These stay, for you to remove if you want them gone:

- **In your home folder:** your settings in `~/.config/lyona`, the desktop shell
  in `~/.config/quickshell`, the shell files, and the update backups in
  `~/.local/state/lyona`.
- **Backups of system files:** `/var/lib/lyona/backups`, which only root can read.
- **The login screen:** `/etc/lightdm/lightdm.conf` and `slick-greeter.conf`, and
  its pictures, `/usr/share/pixmaps/lyona*`.
- **The boot splash** of an install image: the `lyona` theme in
  `/usr/share/plymouth/themes`. Choose another with
  `sudo plymouth-set-default-theme -R THEME` before you delete it.
- **A saved monitor layout:** `/etc/X11/xorg.conf.d/90-lyona-display.conf`. Remove
  it if another desktop should choose the resolution itself.
- **Printer names:** `mdns4_minimal [NOTFOUND=return]` in the `hosts:` line of
  `/etc/nsswitch.conf`. Take it out if you remove `nss-mdns`; the file from before
  is `/etc/nsswitch.conf.lyona.bak`.
- **The rest:** the packages and repositories the installer added, the services
  it enabled, and the `lyona-build` account.

## Starting the session

**Display manager** (SDDM, GDM, LightDM): log out and select **lyona** from the session list (its file is `/usr/share/xsessions/dwm.desktop`).

When the interactive installer runs inside an active X11 session, it offers
the `dwm-display-setup` wizard after installation. The wizard previews the
chosen resolution and multi-monitor layout, then installs a backed-up Xorg
fragment. Installations run from a TTY or in non-interactive mode defer this
step; after the first X11 login, run:

```bash
dwm-display-setup
```

The installed Settings display provider is machine-oriented. Its actions are:

```text
dwm-settings-display discover
dwm-settings-display watch OWNER_PID OWNER_START
dwm-settings-display save NAME SPEC...
dwm-settings-display preview TOKEN SECONDS SPEC...
dwm-settings-display preview-profile TOKEN SECONDS NAME
dwm-settings-display keep TOKEN [NAME]
dwm-settings-display apply-kept
dwm-settings-display revert TOKEN
dwm-settings-display discard TOKEN
dwm-settings-display preview-status [TOKEN]
dwm-settings-display install-profile NAME
dwm-settings-display rollback-system
dwm-settings-display dpi-set VALUE
dwm-settings-display dpi-reset
dwm-settings-display dpi-apply-saved
dwm-settings-display lid-sync
dwm-settings-display lid-set on|off
dwm-settings-display xauth-hostname
```

`lid-sync` applies the laptop lid rules (#549) to the current lid and
monitors; `dwm-lid-watch`, started at login on a machine with a built-in
display (an `eDP`, `LVDS` or `DSI` connector), runs it when the lid opens or
closes and when a monitor is plugged in or out, and stops it at logout.
`lid-set off` turns the rules off (`follow_lid=false` in
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/display.conf`).

While `dwm-lid-watch` runs, `lid-sync` is the only program that changes the
layout on hotplug (#579): autorandr's udev rule also starts
`autorandr.service`, and the installed hook
`/etc/xdg/autorandr/block.d/40-lyona-lid-sync` blocks that service run's
profiles for a display whose watcher holds its lock, unless the lid rules are
off. `lid-sync` calls `autorandr --change` itself when a profile matches,
adding `--default default` when you have a `default` profile (a folder or a
link), as the service would; when that fails, it applies the lid rules
instead. An `autorandr` you run yourself is never blocked. One case is left:
autorandr's `--default default` fallback ignores block hooks, so with a
`default` profile and no other match the service applies it as well. Both
arrive at the same layout, but it can be applied twice.

`xauth-hostname` adds the X session's cookie under the current host name when
a host name change left it only under the old one (#579): the display manager
stores it under the host name, and X clients refuse to start without one for
the current name. Settings runs it when the host name changes.

Discovery and live previews require `xrandr`, and the hotplug watch requires
`udevadm`. Persistent install and rollback additionally require `pkexec` plus
the root-owned helper installed at `${PREFIX}/libexec/lyona/`. Profiles are
stored under
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/display-profiles/`. No move is
needed for profiles created by `dwm-display-profile`, which uses the same
directory. If `DWM_DISPLAY_PROFILE_DIR` previously pointed elsewhere, either
keep that environment override or move those `.conf` files into the default
directory before using Settings.

The input provider exposes the corresponding session actions:

```text
dwm-settings-input discover
dwm-settings-input watch OWNER_PID OWNER_START
dwm-settings-input watch-apply
dwm-settings-input apply-saved
dwm-settings-input preview TOKEN SECONDS DEVICE SETTING VALUE
dwm-settings-input keep TOKEN
dwm-settings-input revert TOKEN
dwm-settings-input preview-status [TOKEN]
dwm-settings-input reset DEVICE SETTING
```

All input actions require `xinput`; keyboard layout and modifier operations
also require `setxkbmap`; stable hardware identity and hotplug watching use
`udevadm`, and the session watcher uses `flock` from `util-linux` to prevent
duplicate replay workers. Kept values default to
`${XDG_CONFIG_HOME:-$HOME/.config}/lyona/input-settings.conf`. Set
`DWM_INPUT_SETTINGS_FILE` to use a different file. The normal session startup
invokes `apply-saved` idempotently and runs `watch-apply` to debounce input
hotplug events before replaying saved values for returning devices.

**startx:**
```bash
startx
```

The provided `.xinitrc` only runs dwm inside a D-Bus session
(`dbus-run-session`). Everything else, the panel, the wallpaper and the power
settings among it, is dwm's own session startup (`autostart.sh`), the same as
from a display manager.

## Minimal Session Profile

The minimal supported profile is useful for lean Arch systems, recovery
sessions, and minimal Arch qualification. It keeps only:

- an X11 server and either a display-manager session or `startx`
- D-Bus session support
- `dwm`
- Ghostty (x86_64), kitty and xfce4-terminal, with `dwm-terminal` opening the
  best one the GPU can run, and tmux
- required X11 helpers used by core startup and display commands, such as
  `xrandr`, `xset`, and `xsetroot`

Quickshell, Picom, Feh, Dex, a polkit agent, screenshot tools, wallpapers, tray
utilities, and audio or brightness helpers are optional in this profile.
Missing optional components should appear as degraded features in
`dwm-diagnostics`, not as session-fatal failures.

For `startx`, a minimal `.xinitrc` can be:

```sh
#!/bin/sh
xset s off
xset -dpms
xsetroot -cursor_name left_ptr
exec dbus-run-session dwm
```

If the login path already creates a user D-Bus session, use `exec dwm`
instead of wrapping it with `dbus-run-session`.

After installation, verify the profile with:

```bash
dwm-diagnostics
dwm-terminal --print-command
```

`dwm-diagnostics` must report zero required failures before treating the
minimal profile as ready. Optional degraded features can remain unresolved.
The default binding opens `dwm-terminal`, which prints its choice with
`--print-command`. A plain `dwm-terminal` opens the terminal directly unless
`DWM_TMUX=1` enables tmux. Commands such as `dwm-terminal -e sh -c 'command'`
always bypass tmux.
