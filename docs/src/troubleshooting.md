---
title: "Troubleshooting"
description: "Fix common problems: login, the panel, terminals, themes, keys, monitors, NVIDIA, suspend, the compositor and updates."
navLabel: "Troubleshooting"
eyebrow: "Get unstuck"
---

# Troubleshooting

Run the dependency checker first — it covers most common issues:

```bash
dwm-diagnostics
```

Or use the [Control Center](./control-center.md) → **System Health**.

---

## An AppImage does not open or start

Opening a new AppImage asks first (**Add and run**, **Add only**, **Cancel**).
If nothing seems to happen, look for that question in the top-right corner;
closing it cancels.

Opening an AppImage uses `lyona-appimage`. If it says the file is not an
AppImage it can read, the file is unsupported or unreadable: not a type-2
AppImage (very old type-1 ones are not supported), or damaged or truncated, for
example by an interrupted download. It must also be built for your machine's
processor (x86_64 or aarch64). Run it from a terminal to see why it
stopped:

```sh
lyona-appimage open ~/Downloads/Some.AppImage
lyona-appimage list
```

An AppImage that fails right after it starts is reported ("did not start"), and
one that is in the launcher but does not start usually needs `libfuse.so.2`:
install `fuse2` (`sudo pacman -S fuse2`; the recommended desktop includes it).
A file whose name has a control character or a backslash is refused: rename it
first. Remove one with `lyona-appimage remove NAME`. Prefer Gear
Lever? Run `install.sh` with `--with-gearlever`, or `install-gearlever`.

## Gear Lever does not open

Gear Lever requires Flatpak's document portal. If launching it prints a
`bwrap: Can't find source path /run/user/.../doc/by-app/...` error, the portal
process has outlived its FUSE mount. Repair the current user session with:

```sh
systemctl --user restart xdg-document-portal.service
flatpak run it.mijorus.gearlever
```

The recommended and full installers include Flatpak and the GTK portal; Gear
Lever, from Flathub for the user, only with `--with-gearlever`. To repair only the
application setup from an installed lyona checkout, run:

```sh
install-gearlever
```

It refuses a `flathub` remote that has signature verification disabled, is
disabled, or points at an unofficial URL, and says which. Fix or remove that
remote (`flatpak remote-modify`, `flatpak remote-delete --user flathub`) and run
it again; `dwm-flatpak-setup --user` checks the remote on its own.

---

## dwm Won't Start

**Black screen / returns immediately to login:**
- Run `dwm-diagnostics` and resolve any required X11/session failures.
- Preview required packages with `./install.sh --dry-run --profile core`.
- Check `~/.xinitrc` exists and ends by starting dwm, as the shipped one does:
  `dbus-run-session -- sh -c 'exec dwm'`
- Run `startx` from a TTY to see error output in the terminal

**`dwm: cannot open display`:**
- You must launch dwm from a TTY, not an existing X session
- With a display manager, choose the **lyona** session; its file is
  `/usr/share/xsessions/dwm.desktop`

---

## No Status Bar / Quickshell Missing

- Install the recommended desktop layer: `./install.sh --profile recommended`
- Verify the managed config exists: `ls ~/.config/quickshell/shell.qml`
- Restart it with <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>R</kbd>, or
  `dwm-quickshell-controlcenter action restart-quickshell`. Any shell key
  (<kbd>Super</kbd> + <kbd>R</kbd>, the power keys) starts the shell when it is
  not running, then does what it was pressed for; when it is running but still
  starting, as early in a login, the key waits for it instead (#394). If the
  shell cannot start or never answers, a message names the key to try again
  (<kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>R</kbd> by default); the message
  for a power key also names the key that quits the session. Started
  by hand instead, a second Quickshell does not get the hotkeys
- Check fonts: `fc-list | grep -i meslo`
- A bar of your own, instead of the lyona panel, must reserve space at the top
  or bottom of the screen: a dock window with a strut (`_NET_WM_STRUT_PARTIAL`;
  in Quickshell, a `PanelWindow` with a non-zero `exclusiveZone`). dwm takes
  only such a dock as the bar. One that reserves nothing is shown as a plain
  dock, and windows are not kept clear of it (#322).

---

## Terminal Won't Open (`Super`+`X`)

- Run `dwm-terminal` from an existing shell to see its error, and
  `dwm-terminal --print-command` to see which terminal it picks
- Check the terminal in `~/.config/lyona/hotkeys.toml`; `dwm-terminal` chooses
  by the GPU:
  ```toml
  [vars]
  terminal = "dwm-terminal"
  ```
- A terminal that opens and closes at once, or draws garbage, may need more
  OpenGL than the driver gives: `DWM_TERMINAL=xfce4-terminal dwm-terminal`
  opens xfce4-terminal, which draws on the CPU, whatever else is set. Name it in
  `[vars]` to keep it. After a driver fix, `rm ~/.cache/lyona/terminal-gl` makes
  `dwm-terminal` read the OpenGL version again (it also does after a GPU,
  driver, kernel or Mesa change).
- Install the terminals with `sudo pacman -S ghostty kitty xfce4-terminal mesa-utils`
  (no `ghostty` on Arch Linux ARM)

tmux is an optional terminal workspace, not a graphical terminal emulator. Set
`DWM_TMUX=1` to open it in every plain terminal.

## Browser Won't Open (`Super`+`B`)

- Run `dwm-default-apps status` to inspect the current default browser
- Run `dwm-default-apps browsers` to list installed browser desktop files
- Set one of those with `dwm-default-apps set-browser <desktop-id>`, for
  example `librewolf.desktop` (`firefox.desktop` on aarch64)
- Open Settings -> Defaults to inspect provider details, candidates, and the
  Restore Previous action
- Ensure `xdg-utils` is installed so `xdg-settings`, `xdg-mime`, and `xdg-open`
  are available

## Startup Application Change Failed

- Open Settings -> Defaults and inspect the entry origin, effective state, and
  detail. Malformed or conditional vendor entries are intentionally not
  rewritten.
- Changes apply at the next login; Settings does not start or stop the
  application in the current session.
- A stale-revision error means the entry changed after it was displayed. Use
  Refresh and retry.
- Reset to vendor removes only the managed user override. Existing vendor
  desktop files are never edited.

---

## Themes Not Applying

- Confirm `themes.toml` is at `~/.config/lyona/themes.toml`
- Check the `[active]` section has a valid theme name
- Manually trigger: `kill -USR1 $(pidof dwm)`
- Run `theme-apply.sh` directly to see any errors

---

## Keybinds Not Working

- Check `~/.config/lyona/hotkeys.toml` for mistakes. A "dwm: bad config"
  notification names the first problem. When only some bindings are wrong (an
  unknown key or function, a tag outside 0-8, a missing comma), dwm loads the rest
  and says how many it skipped. A file dwm cannot use at all (empty, or cut off
  inside its array): at login dwm falls back to the shipped defaults, and when you
  save it while running it keeps the keys you already had. dwm lists every entry it
  skips on its standard error: the terminal you ran `startx` from, or your display
  manager's session log (for LightDM, `~/.xsession-errors`).
- Verify the key name is correct (use `xev` to find X11 key names).
- If neither your file nor the shipped default can be loaded, only two keys work:
  Super+x opens a terminal and Super+Shift+q quits dwm.

---

## Multi-Monitor Issues

- Tags not syncing across monitors: run `dwm-diagnostics`
- Cursor doesn't follow focus: verify cursor warp is enabled in `config.h` (`cursorwarp = 1`)
- Persistent resolution or positioning: run `dwm-display-setup detect`, then
  `dwm-display-setup`. The wizard previews changes before writing Xorg config.
- Bad persistent layout: run `dwm-display-setup rollback`, then log out and
  back in. From a TTY, remove
  `/etc/X11/xorg.conf.d/90-lyona-display.conf` if Xorg cannot start.
- TearFree is enabled only when the active Xorg driver exposes a compatible
  option or RandR property. Unsupported drivers are left unchanged.
- NVIDIA Full Composition Pipeline is enabled in generated persistence only
  when the relevant output uses the NVIDIA kernel driver and an NVIDIA Xorg
  provider is available, including supported hybrid configurations. Run
  `dwm-display-setup capabilities` to inspect the detected fallback before
  saving a layout.
- Display layout profiles: run `dwm-display-profile dir` and
  `dwm-display-profile template` to create optional `xrandr` profiles
- Settings > Displays keeps asking "Keep these display settings?": choose
  **Discard** to forget the preview and keep the current layout for this
  session, or **Keep current** to keep it at the next login too. From a
  terminal, `dwm-settings-display preview-status` shows the preview's token,
  and `dwm-settings-display discard TOKEN` removes it without applying
  anything.
- A laptop's layout when a monitor is plugged in, or the lid closes, comes
  from Lyona's `dwm-lid-watch` alone; autorandr's own service leaves it to
  Lyona there (it shows `PROFILE (blocked)` in `journalctl -u autorandr`).
  To see what Lyona did: `journalctl -t lyona-display`. An autorandr profile
  you saved still wins when it matches, and so does one named `default`; run
  `dwm-settings-display lid-sync` to apply the rules now. On a computer
  without a built-in display, no lid watcher runs and autorandr works as
  usual.

---

## New windows will not open after a host name change

Terminals and applications started after the host name changed fail with
"Authorization required": the display manager stored the X session's key
under the old name. Lyona adds it under the new one when Settings sees the
change, and when the panel starts. To do it by hand, from a terminal that is
still open:

```sh
dwm-settings-display xauth-hostname
```

It prints `added` when it fixed it, and `current` when nothing was wrong.
Logging out and back in fixes it too.

## NVIDIA / Suspend Issues

- Black screen on wake: run `scripts/nvidia-suspend-test.sh` to diagnose
- DPMS/screensaver issues: use Control Center -> Power, or run
  `scripts/disable-powersaving` to disable blanking and DPMS for the current
  session

---

## Wi-Fi is slow to connect or 5 GHz fails

Check the kernel log first:

```bash
journalctl -b -k | grep -E 'regulatory|timed out'
```

- `failed to load regulatory.db`: the regulatory database is missing, so Wi-Fi
  stays on the world domain, where 5 GHz is passive only. Install it with
  `sudo pacman -S wireless-regdb` (lyona installs it since #365), then reboot.
- No Wi-Fi country: `iw reg get` shows `country 00`. The image installer sets
  the country from your timezone in `/etc/modprobe.d/lyona-regdom.conf`. To
  set or change it yourself, uncomment your country's line in
  `/etc/conf.d/wireless-regdom` (for example `WIRELESS_REGDOM="DE"`) and
  reboot; that setting wins over the installer's.
- Some chips stay unreliable on 5 GHz even with a country set, such as the
  Broadcom BCM43224 (`brcmsmac`) in older MacBooks. Keep such a connection on
  2.4 GHz: `nmcli con mod "<connection name>" 802-11-wireless.band bg`.
- On those Broadcom chips the log also shows `b43` failing to probe the card
  (`probe with driver b43 failed with error -524`). That is harmless:
  `brcmsmac` drives the card. lyona does not blacklist `b43`.

---

## A Bluetooth device's battery is not shown

Settings > Power and the Control Center list the batteries UPower reports. Most
wireless mice and keyboards on a USB receiver (for example Logitech's) report
theirs through the kernel. Some Bluetooth devices report a battery only when
BlueZ's experimental battery provider is on, which lyona does not change for
you. To turn it on, set `Experimental = true` under `[General]` in
`/etc/bluetooth/main.conf`, then `sudo systemctl restart bluetooth`. Check what
UPower sees with `upower --dump`.

## A network printer is not found

Most network printers from the last decade need no vendor driver: CUPS uses
them through IPP Everywhere, also sold as AirPrint, once Avahi finds them. An
install from before this was set up (#620) has the services off, and
`lyona-update` does not turn them on. Open the Control Center's **System
Health**: its **Printer discovery** check says what is missing, and **Turn on
printer discovery** sets it up (#623). If it asks for `nss-mdns`, install that
first and scan again. If it says the `hosts:` line is not one lyona knows, the
button does not change that line: edit it as shown below. If there is no
**Printer discovery** check, CUPS is not installed: follow the steps below. They
also do the same setup by hand:

```bash
sudo pacman -S --needed cups nss-mdns
sudo systemctl enable --now cups.socket cups.path avahi-daemon.service
```

Then, in `/etc/nsswitch.conf`, put `files mdns4_minimal [NOTFOUND=return]` on
the `hosts:` line, before `resolve` and `dns`. Arch's own line becomes:

```text
hosts: mymachines files mdns4_minimal [NOTFOUND=return] resolve [!UNAVAIL=return] files myhostname dns
```

Now add the printer in Settings > System > **Manage printers**. That button
needs `system-config-printer`, which only the `full` profile installs:
`sudo pacman -S --needed system-config-printer`.

If you installed from a git clone, updating it and running the installer again
with your profile does the setup above too:
`git pull && ./install.sh --profile recommended` (or `full`). Do not use the
copy an install image leaves in `~/.local/src/lyona`: it is as old as the image.

`ippfind` lists the printers CUPS can find. If yours is still missing, check
that a firewall, if you run one, allows mDNS (UDP port 5353). A printer
connected only by USB may need `ipp-usb`. For a printer on another subnet, add
it by its address:

```bash
lpadmin -p MyPrinter -E -v ipp://PRINTER-ADDRESS/ipp/print -m everywhere
```

If a list of drivers is offered, choose the driverless or IPP Everywhere entry.

## Picom / Compositor

Picom is part of the lyona desktop: the window overview's previews need it.
dwm and the panel work without it; the overview then shows icon-and-title cards.

### Picom does not start

At login, a notification says "Picom could not start" (with the path of its
log, and a pointer to the XRender backend in Settings > Appearance >
Compositor, which works on most GPUs) or "Picom is not installed". It is shown
once. To see why:

```bash
dwm-settings-picom status
dwm-settings-picom start
```

`start` prints the reason and the log path. Common causes: an old or broken GPU
driver, or a virtual machine without 3D acceleration. Choose **XRender** in
**Settings > Appearance > Compositor**: it needs no GPU acceleration. If it is not
installed: `sudo pacman -S picom`. Start Picom with `dwm-settings-picom start`, not
`picom` alone: lyona's default configuration leaves the backend for the helper to
choose, and Picom 13 does not start without one.

### Picom is off on a Raspberry Pi 4

On a Raspberry Pi 4, lyona does not start Picom at login: with the Pi 4's GPU
(V3D 4) it makes the desktop unusable. There is no notification;
`dwm-settings-picom status` and Settings > Appearance > Compositor say so. The
overview shows icon-and-title cards. To use Picom anyway, choose a backend in
**Settings > Appearance > Compositor** (it then starts at every login), or start
it for one session there. The Raspberry Pi 5 is not affected.

### The Raspberry Pi image's boot settings and splash

The image's `/boot/config.txt` is the kernel package's own file, which turns on
the KMS display driver (`dtoverlay=vc4-kms-v3d`) and which pacman keeps across
updates. Its last lines include `/boot/lyona.txt`, lyona's settings (audio on
the headphone jack, no firmware rainbow at power-on, and on a Pi 5 the PCIe
connector for an NVMe drive), then `/boot/custom.txt`, which is yours: a line
there wins over one in `lyona.txt`, and lyona never changes it. Put your own
`config.txt` settings in `custom.txt`, not in `config.txt` or `lyona.txt`.

The boot shows the lyona splash (Plymouth). To boot with the quiet text
console instead, remove `splash` from `/boot/cmdline.txt`; put it back to have
the splash again. A display plugged in after the boot is seen by the kernel's
driver; `hdmi_force_hotplug` belongs to the firmware's old video path and does
nothing here.

### Stopping Picom

**Control Center > Restart Picom** restarts it. To stop it while troubleshooting,
run `dwm-settings-picom stop`: window previews are off until it starts again, and
it starts again at the next login.

The shell's menus work without Picom too. Each one is then only as big as the
menu, and a click outside it still closes it. Unlike with Picom, that click also
reaches the window you clicked.

### Artifacts

Restart picom via the Control Center (**Quick Actions → Restart Picom**) or:
```bash
dwm-settings-picom restart
```

If artifacts persist, choose XRender or GLX in **Settings > Appearance >
Compositor**. EGL is experimental. Automatic selection uses the active renderer
and retries XRender if automatic GLX startup fails. Existing configuration choices
and `PICOM_BACKEND=glx` or `PICOM_BACKEND=egl` session overrides remain respected.

Run `dwm-settings-picom status` to see the configuration path and effective
backend. The controls remain available while Picom is stopped. Configuration
errors and concurrent edits are reported without silently replacing your choices;
activation errors identify a recovery backup and session log.

---

## ARM (aarch64)

What each ARM machine supports is in [Install on ARM](install.md#install-on-arm-aarch64).
The Raspberry Pi 4's Picom and the Pi image's boot settings are under
[Picom / Compositor](#picom-is-off-on-a-raspberry-pi-4) above.

### The generic aarch64 image does not boot

- **"Access Denied", then no bootable device:** Secure Boot is on. The image's
  boot loader is not signed; turn Secure Boot off in the firmware settings,
  or the virtual machine's (libvirt and virt-manager turn it on by default).
- **A black screen in a virtual machine with little memory:** the medium
  needs at least 1.5 GiB. With less, it can stop before the wizard, with the
  screen black and its message only on a serial console.
- **A Raspberry Pi:** the generic image does not boot one; use the Raspberry Pi
  image.

### The medium is slow to start on a Snapdragon laptop

On a Snapdragon X laptop the medium copies itself into memory before the
wizard, because the USB stick drops off the bus for a moment when the
laptop's USB-C hardware comes up. From a USB 3 stick that takes about 50
seconds, with the splash on screen. The screen is then black for a few
seconds before the wizard appears. Both are expected; wait for the wizard.

### A Snapdragon laptop other than the XPS 13 9345 does not boot after the install

Without its device tree a Snapdragon laptop does not start Linux. The install
loads the tree the medium booted with: it looks in the new system's kernel for
the tree whose board name is the running one's, and adds nothing when it finds
none, or more than one. The install log, `/var/log/lyona-postinstall.log`,
says "Snapdragon X: device tree ..." when it found one, and "Not a covered
Snapdragon X laptop" when it did not. Other laptops than the XPS 13 9345 are
experimental. Please report it, with the laptop's
`cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name` and, from
the live medium, `tr '\0' ' ' </sys/firmware/devicetree/base/compatible`.

### No sound on the XPS 13 9345

Expected: the kernel's device tree for the XPS 13 9345 has no sound card yet,
so `aplay -l` lists none. PipeWire runs, but there is nothing for it to play
on. It will come with a kernel whose device tree adds it.

### "this laptop boots without its device tree" after a kernel update

On a Snapdragon laptop, a pacman hook checks after every kernel update that
the new kernel still has the laptop's device tree, and warns with
`lyona: the kernel has no ... any more; this laptop boots without its device
tree.` when it does not. Do not reboot into that kernel: it will most likely
not start. Install the previous kernel package again from pacman's cache
(`sudo pacman -U /var/cache/pacman/pkg/linux-aarch64-PREVIOUS-VERSION-aarch64.pkg.tar.*`)
and report it.

### No network in the panel on Arch Linux ARM

Arch Linux ARM manages the network with systemd-networkd, which the panel and
Settings do not read. `install.sh` asks after its summary whether to switch to
NetworkManager at the next boot; if you said no, run it again and say yes, or
run it with `--switch-to-networkmanager`.

### Qt warns about the locale at every login on Arch Linux ARM

Arch Linux ARM's root filesystem ships `LANG=C`. Set a locale as
[the installation guide](install.md#install-on-an-existing-arch-system) shows.

### `lyona-update` says no aarch64 release has been published

`lyona-update` installs only a release that carries aarch64 support. Until
one has been published on your channel, `check` says so and nothing is
downloaded. Package updates (`pacman -Syu`, Settings) are not affected.

### Harmless messages on ARM

- mkinitcpio's `architecture 'aarch64' not supported` and
  `drm_privacy_screen_register` warnings during a kernel update.
- On the XPS 13 9345, kernel errors at boot from `pmic-glink`, `fastrpc` and
  `qrtr` (error -12), `qcom-apm` and `va_macro`: the last two belong to the
  missing sound.
- `gkr-pam: unable to locate daemon control file` at each login.

---

## The screen stays black after an idle blank or a monitor power cycle

light-locker can leave its blanking windows up while it reports itself
inactive, so the screen stays black with nothing locked (#416). Since
2026.11.0-beta.2, `dwm-blank-watch` (started at login) and the autorandr hook
restart it in that state. To see what the watcher did:

```sh
journalctl -t lyona-locker
```

The same recovery runs by hand, and never touches a locked or blanking screen.
From another console (Ctrl+Alt+F3) or over SSH, logged in as the same user,
name the session's display first (usually `:0`; `ls /tmp/.X11-unix` lists
them, `X0` being `:0`), since a console login has no `DISPLAY`:

```sh
DISPLAY=:0 dwm-settings-power recover-locker
```

## New features do nothing after an update

An update that replaces `dwm` needs one logout: the running dwm is the old one
until the next login. The terminal says `SESSION RESTART REQUIRED`, and
Settings says "Log out and back in to finish" (#521). Log out and back in.

## No panel after logging in during a system upgrade

Logging in while `pacman -Syu` (or `lyona-upgrade-all`) is replacing Qt can leave the
session without Quickshell: `~/.xsession-errors` then says `unable to
determine the Quickshell version`. Let the upgrade finish, then log out and
back in.

## An update fails to build with "Permission denied"

`lyona-update` builds `dwm`, the one program that includes your `config.h`, as
an unprivileged user (lyona's own `lyona-build`), never as root. A `config.h` that includes a
file only you or root can read fails there with `Permission denied`, and
nothing is installed; the reason is in the update log (Settings -> System,
**View update log**). Make the included file readable by everyone, or keep
what it holds in `config.h` itself. The runtime TOML files are the supported
way to customise (`docs/src/configuration.md`).

---

## Still Stuck?

- Open an issue: [github.com/technicks89/Lyona/issues](https://github.com/technicks89/Lyona/issues)
- Run the full check: `bash scripts/check-deps.sh`
