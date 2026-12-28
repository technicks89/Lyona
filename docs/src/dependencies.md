---
title: "Dependencies"
description: "The packages behind each part of the lyona desktop, what each install profile adds, and what the install images add."
navLabel: "Dependencies"
eyebrow: "Start here"
---

# Dependencies

lyona combines **dwm, Quickshell and Xorg** with services for audio,
networking, power, authentication and application integration. Arch Linux is
the supported distribution on x86_64, and Arch Linux ARM on aarch64.

This page describes the packages the installer chooses, not an inventory of
your machine or of every library they pull in: pacman and Flatpak resolve the
rest, including Quickshell's Qt runtime. Every package lyona installs comes
from one map, [`scripts/dwm-packages.sh`](https://github.com/technicks89/Lyona/blob/main/scripts/dwm-packages.sh),
so the installer, the install images, CI and this page cannot disagree about a
name: `tests/test-arch-packages.sh` fails when a package the map can install is
missing here. List any group yourself:

```bash
source scripts/dwm-packages.sh
dwm_packages arch recommended
```

## Installation Profiles

`install.sh --profile` (or `DWM_INSTALL_PROFILE`) takes three values, described
in [Installation](./install.md#2-run-the-installer):

| Choice | What it installs |
| --- | --- |
| `core` | Build tools and libraries, X11, the runtime utilities and the terminals. It does not install the Quickshell desktop. |
| `recommended` | Core plus Quickshell and the desktop services, the file manager, NetworkManager, a browser, media players, system-management prerequisites, themes, fonts and the shell add-ons. |
| `full` (the default) | Recommended plus `rsync`, `autorandr`, the printer tool and, on x86_64, gaming. Installs LightDM when no display manager is found. |
| Install images | The x86_64 and aarch64 images run `install.sh --profile full`, then add what the machine needs: a GPU driver, virtual-machine tools, the boot splash, Snapdragon firmware. The Raspberry Pi image runs it while the image is built, in a chroot; its first boot creates your account and finishes the install for it. |

In the tables below, **Core** means every profile, **Desktop** means
recommended and full, and **Full** means full only. "If available" marks a
package the installer leaves out with a warning when the enabled repositories
don't have it; the rest stop the install. These describe what the installer
chooses, not what dwm needs to keep running: Picom comes with the desktop, but
dwm starts without it, a wallpaper, a file manager or a preferred terminal.

Preview the installation plan before making changes:

```sh
./install.sh --dry-run --non-interactive --profile recommended
```

## Window Manager and Desktop Shell

| Piece | Dependencies | Role and selection |
| --- | --- | --- |
| System foundation | Arch Linux or Arch Linux ARM, pacman, systemd | Package management, system services and user sessions. |
| Display server | `xorg-server`, `xorg-xinit` | Core. X11 and `startx`. This is not a Wayland session. A new x86_64 install uses XLibre, a fork of the Xorg server, instead (Xorg with a proprietary NVIDIA driver, or when chosen): `xlibre-xserver` from XLibre's own repository, with `xlibre-input-libinput` and `xlibre-video-amdgpu` in place of the Xorg packages below. The CI groups' `xorg-server-xvfb` becomes `xlibre-xserver-xvfb` the same way. aarch64 uses Xorg. See "X server: XLibre or Xorg" in the install guide. |
| Window manager | `dwm`, built from this repository | Core. Tiling, floating windows, tags, focus, window rules and monitors. |
| Desktop shell | `quickshell` and lyona's QML | Desktop. The panel, launcher, tray, notifications, Control Center and Settings. |
| Compositor | `picom` | Desktop. Shadows, opacity and the overview's window previews; without it the overview shows icon-and-title cards. |
| Wallpaper | `feh` | Desktop. Draws the wallpaper. |
| Session communication | `dbus` | Core. The D-Bus session the shell and Settings talk over. |
| Application autostart | `dex` | Desktop. Starts XDG autostart entries. |
| Login screen | `lightdm`, `lightdm-slick-greeter` | Full, when no display manager is found. A display manager you already have is kept. |
| Terminal | `ghostty`, `kitty`, `xfce4-terminal`, `mesa-utils` | Core, if available. `dwm-terminal` picks Ghostty when the GPU has OpenGL 4.3, kitty with OpenGL 3.3, and xfce4-terminal otherwise, which draws on the CPU (the Raspberry Pi 4 and old GPUs). `glxinfo` from `mesa-utils` reads the OpenGL version. Ghostty is not packaged for Arch Linux ARM, so aarch64 starts at kitty. When none installs, the installer tries kitty, then xfce4-terminal, one at a time. Alacritty, the terminal before 2026.12, is no longer installed (#552). |
| Terminal workspace | `tmux` | Core, if available. Opens in every terminal with `DWM_TMUX=1`. |
| Screen locking | `light-locker` | Desktop. Locks the screen at the time your power settings give. |
| Last-resort message | `xorg-xmessage` | Desktop. Shows the one message the shell cannot: that a shell key found the shell down and could not start it again (#338). |

Quickshell's configuration lives in `~/.config/quickshell/`. dwm stays separate
from the shell: Settings is the interface, and small helpers do the work that
needs privileges.

## Hardware and System Services

| Piece | Dependencies | Role and selection |
| --- | --- | --- |
| Audio engine | `pipewire`, `wireplumber`, `pipewire-pulse` | Desktop. Audio, device policy and PulseAudio compatibility. |
| Audio tools | `alsa-utils`, `libpulse`, `pavucontrol` | Desktop. Mixer commands and a standalone volume control. |
| Network connections | `networkmanager`, `wireless-regdb`, `iw` | Desktop. What the panel's network status and Wi-Fi read. The installer enables NetworkManager only when no other network manager (systemd-networkd, iwd, ConnMan, dhcpcd, netctl) is in use, and it starts at the next boot. Arch Linux ARM enables systemd-networkd, so there the installer offers to switch (`--switch-to-networkmanager` when unattended). Without it the panel says "NetworkManager not installed" or "NetworkManager not running". `wireless-regdb` is the Wi-Fi regulatory database: without it Wi-Fi stays on the world domain, where 5 GHz connects slowly or not at all. `iw reg get` shows the Wi-Fi country. |
| Bluetooth | `bluez`, `bluez-utils`, `blueman` | Desktop. What the panel and Settings read. The installer enables `bluetooth.service` when it is installed and not masked. |
| Battery and power profiles | `upower`, `power-profiles-daemon` | Desktop. Battery state and the power profiles. |
| Brightness | `brightnessctl` | Desktop. The backlight, where the hardware has one. |
| Display controls | `xorg-xrandr`, `xorg-xset`, `xorg-xsetroot`, `xorg-xrdb` | Core. Monitor layouts and modes, screen power and DPI. Full adds `autorandr`. |
| Input controls | `xorg-xinput`, `xorg-setxkbmap`, `xf86-input-libinput` | Core, except the libinput driver, which is Desktop. Pointer settings and keyboard layouts. |
| Hardware detection | `pciutils` | Desktop. `lspci`, to find the GPU. |
| Authorization dialogs | `mate-polkit` | Desktop. The password prompt for administrator actions. Those actions run through narrow installed helpers; the shell never runs as root. |
| Credential storage | `gnome-keyring` | Desktop. Stores secrets for browsers, NetworkManager and other applications. Arch's LightDM PAM stack already loads its `pam_gnome_keyring.so`, so a password login unlocks it; under `startx` it unlocks on first use. `dwm-diagnostics` and System Health flag it when it is missing. |
| Fingerprint | `fprintd` | Desktop, with `--with-fingerprint`. For Settings > Fingerprint. |

## Applications and Desktop Integration

| Piece | Dependencies | Role and selection |
| --- | --- | --- |
| File manager | `thunar`, `gvfs`, `gvfs-smb`, `tumbler`, `thunar-archive-plugin`, `file-roller`, `xdg-user-dirs` | Desktop. What Super+E opens, with SMB shares, thumbnails, archives and the standard folders (Pictures, Downloads). |
| Browser | `librewolf` (`firefox` on aarch64) | Desktop, if available. Super+B and links. LibreWolf, the privacy-focused Firefox fork from Arch's `extra` repository; Arch Linux ARM has no `librewolf`, so aarch64 keeps Firefox. On a fresh account it becomes the default for web links and HTML only; PDFs, images, audio and video stay with their own handlers. Skipped when your default `https` handler is another installed browser, Firefox included: an install from before 2026.12 keeps Firefox as its browser, and LibreWolf is not added beside it. |
| Default apps | `xdg-utils` | Core. Opens files and links in their default applications. |
| Desktop entries | `desktop-file-utils` | Desktop, if available. Keeps the desktop database current. |
| Media playback | `celluloid`, `mpv` | Desktop, if available. The video player and its engine; the defaults for audio and video on a fresh account. |
| Image viewing | `sxiv` | Desktop, if available. The default image viewer; Feh draws only the wallpaper. |
| Media controls | `playerctl` | Desktop. The media keys and the panel's player. |
| Screenshots | `maim` | Desktop, if available. Without it the screenshot keys do nothing, and the installer says why. |
| Clipboard | `xclip` | Core. X11 clipboard access, screenshots to the clipboard included. |
| Window inspection | `xdotool`, `xorg-xprop` | Core. How the shell reads dwm's state and the windows. |
| Notifications | Quickshell, `libnotify` | Desktop. Quickshell shows notifications; libnotify sends them from scripts. |
| Sandboxed applications | `flatpak`, `xdg-desktop-portal-gtk` | Desktop. Flatpak applications and their file dialogs. |
| AppImages | `fuse2`, `squashfs-tools` | Desktop. `fuse2` runs classic AppImages, which need `libfuse.so.2`; `lyona-appimage` reads an AppImage's launcher entry and icon with `unsquashfs`, without running it. |
| Software management | `packagekit`, `python-gobject`, `python` | Desktop, if available. What Settings > System reads. |
| Update indicator | `pacman-contrib` | Desktop. `checkupdates`, which the panel's update icon counts with. It never takes pacman's lock. |
| lyona's own updates | `cosign` | Desktop. Checks the Sigstore signature of each lyona release before `lyona-update` installs it; without it an update to a signed release is refused. |
| User accounts | `accountsservice` | Desktop, if available. Settings > Users. |
| Printing | `cups`, `nss-mdns`, `system-config-printer` | `cups` and `nss-mdns` are Desktop, if available; Full adds the printer tool. `cups` brings `avahi`, which finds network printers; `nss-mdns` resolves their `.local` names. The installer enables `cups.socket`, `cups.path` and `avahi-daemon.service` when they are installed and not masked. |
| Shell add-ons | `z`, `fzf`, `fastfetch`, `git`, `highlight`, `tree`, `trash-cli`, `bash-completion` | Desktop, if available. What the `mybash` configuration uses; its prompt is git's own `git-prompt.sh`. Starship, zoxide and bat are no longer installed (#552). |

Installing a package does not mean every service runs or every hardware feature
works. Settings says when something is unsupported.

## Appearance and Helper Infrastructure

| Piece | Dependencies | Role and selection |
| --- | --- | --- |
| GTK settings | `xsettingsd` | Core. Broadcasts theme, cursor and DPI to running applications. |
| Toolkit preferences | `dconf` | Desktop, if available. Keeps GTK's preferences. |
| Qt appearance | `qt6ct` | Desktop, if available. A theme points it at the palette lyona generates, so Qt applications follow. A `qt5ct` you installed yourself is pointed there too. |
| Icons | `adwaita-icon-theme`, `papirus-icon-theme` | Desktop, if available. |
| GTK themes | `adw-gtk-theme`, `deepin-gtk-theme` | Desktop, if available; `deepin-gtk-theme` on x86_64 only. lyona also generates a GTK theme from each of its palettes. |
| Fonts | `noto-fonts`, `noto-fonts-emoji`, `ttf-meslo-nerd` | Desktop, if available. Text, emoji, and MesloLGS Nerd Font for the terminal, panel and shell. |
| Helper runtime | `python` | Desktop. lyona's helpers. |
| Structured data and events | `jq`, `inotify-tools` | Desktop. JSON and the file watches that make configuration reload live. |
| Wizard screens | `gum` | Desktop. Draws the text screens of lyona's wizards. |
| Download and source tools | `curl`, `git`, `unzip` | Core. Downloads, source updates and archives. |
| Process and session tools | `procps-ng`, `psmisc`, `util-linux` | Core. Finding and stopping processes. |
| File synchronization | `rsync` | Full. |

## Gaming and Image-Specific Components

| Selection | Dependencies | Purpose |
| --- | --- | --- |
| Full gaming integration, x86_64 | `steam`, `gamescope`, `gamemode`, `lib32-gamemode`, `mangohud`, `lib32-mangohud`, `goverlay` | Steam, nested game sessions, performance tuning and an overlay, with the 32-bit builds. Needs the `multilib` repository, which the installer enables only after separate approval (`--enable-arch-gaming-repos`). |
| AMD GPU, install image | `xf86-video-amdgpu` | The Xorg driver (`xlibre-video-amdgpu` with XLibre). |
| Intel GPU, install image | `mesa`, `vulkan-intel`, `libva-intel-driver` | OpenGL, Vulkan and video decoding; `libva-intel-driver` on x86_64 only. |
| NVIDIA GPU, install image | `nvidia-open` or `nvidia-open-dkms`, `nvidia-utils` | Only when chosen in the installer; otherwise the open-source nouveau driver stays. Older cards use `nvidia-580xx-dkms` or `nvidia-470xx-dkms` from the CachyOS repository, or from a pinned AUR PKGBUILD. x86_64 only. |
| Network, install image | `networkmanager`, `wireless-regdb`, `iw` | Installed on the new system when missing. |
| Virtual machines, install image | `virtiofsd`, `qemu-guest-agent`, `spice-vdagent`, `qemu-hw-display-virtio-vga` | Under QEMU/KVM only: shared folders, the guest agent, clipboard and display resizing. |
| Boot splash, install images | `plymouth` | The lyona splash, which also asks for an encrypted disk's passphrase. |
| Snapdragon X laptops | `linux-firmware-qcom`, `linux-firmware-atheros` | GPU, audio, battery and Wi-Fi firmware, on a laptop whose device tree lyona knows. aarch64 only. |
| Raspberry Pi image | `linux-rpi`, `raspberrypi-bootloader`, `firmware-raspberrypi`, `archlinuxarm-keyring`, `sudo`, `gum`, `zram-generator` | The Pi 4 and Pi 5 base system the image is built on, before `install.sh` adds the desktop. aarch64 only. |
| XScreenSaver, optional | `xscreensaver` | Only when you run `scripts/xscreensaver-setup.sh`. |

The install medium itself runs on archiso's `releng` profile plus a short list.
The desktop is not on it; the new system downloads every package it installs.

- `plymouth` draws the boot splash;
- `gum` draws the wizard, and `jq` writes its credentials file;
- `curl` checks the network, looks up the time zone and sets up the CachyOS repositories;
- `openssl` hashes the password, and `pciutils` (`lspci`) finds the GPU;
- `reflector` ranks the mirrors in your country (x86_64 only).

## Build and Validation Dependencies

`install.sh` compiles dwm and its helpers, so even `core` installs these:

| Dependencies | Purpose |
| --- | --- |
| `gcc`, `make`, `pkgconf`, `base-devel` | C compiler, build system and library discovery. |
| `libx11`, `libxcb`, `xcb-util` | X11 and XCB interfaces. |
| `libxinerama` | Multi-monitor interfaces. |
| `libxrender`, `libxft` | Rendering and text drawing. |
| `freetype2`, `fontconfig` | Font rendering and discovery. |
| `imlib2` | Image handling. |
| `tomlplusplus`, `cli11` | The C++ headers `lyona-upgrade-all` is built with. An update from 2026.12.0-beta.2 or later installs them when they are missing, on a prompt of their own, and builds it. Updates before that only warn and build everything else; once they are installed, the next update builds it too. |

Development and release tools are separate from the everyday desktop:

- **QML development and validation:** `qt6-declarative` (`qmllint`,
  `qmltestrunner`), plus `quickshell` to validate against.
- **Continuous integration:** the `ci-smoke`, `ci-tools` and `ci-full` groups,
  for the project's own test jobs. No profile installs them.
- **Release images:** the `release-host-iso` and `release-host-rpi` groups,
  what the release workflow's build machines need to build the images.

## Repositories and the AUR

Every package above is in the official Arch repositories, unless its row says
otherwise. lyona limits the AUR to where no official package can do the job
(`docs/AUR-PACKAGES.md`, enforced by `make check-aur-policy`). Today that is
three places:

- the `yay` helper `install.sh` installs for you;
- on the install image, an older NVIDIA card's legacy driver, built from a
  pinned AUR PKGBUILD when the CachyOS repository cannot supply it;
- Settings > System > **Update packages**, which runs your own `yay -Syu` when
  `yay` is installed.

For installation steps, return to [Installation](./install.md). For the
underlying contracts, see the
[project specification](https://github.com/technicks89/Lyona/blob/main/SPEC.md).
