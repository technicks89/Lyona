---
title: "Updating and Rollback"
description: "Keep lyona and everything installed current with lyona-update and lyona-upgrade-all, and roll an update back."
navLabel: "Updates"
eyebrow: "Stay current"
---

# Updating and Rollback

lyona updates itself in place from release tarballs, either through
Settings -> System or from a terminal with `lyona-update`. Both paths use the
same helper, so anything you can do from Settings you can also do from a
terminal — including the one thing Settings cannot help with: recovering a
machine whose desktop will not start.

## Checking for updates

```sh
lyona-update check
```

Reports the installed version, the version available on your configured
channel, and one of `current`, `behind`, `ahead`, `downgrade-offered`,
`unknown`, or `offline`. `offline` is a normal outcome, not an error: if the
update server cannot be reached, `check` still reports the installed version
and exits successfully. `unknown` with "Nothing has been published on the
CHANNEL channel yet" means the server answered but has no release there; see
[Channels](#channels). `check` installs nothing; it keeps the answer for five
minutes in `~/.cache/lyona/`, so repeated checks do not ask the server again.

`check_on_login=true` (the default) runs one check shortly after Quickshell
starts, jittered so a machine with several users logging in around the same
time does not all hit the update server at once. It never runs more than once
per session, and a `behind` result only shows on the panel's update icon and in
the Control Center — it never applies anything on its own.

## The panel's update icon

When updates are available, the panel shows an update icon with a count, left
of the Bluetooth icon. The count is the system packages and Flatpak apps waiting
to be updated, plus one when a new lyona release is out. Hover it for the details; click it to
open Settings -> System, where updates are run. The panel itself installs
nothing.

- **Packages are counted with `checkupdates`** (from `pacman-contrib`). It syncs
  a private copy of the package databases and never takes pacman's lock, so
  counting cannot interfere with a running `pacman`. Packages from the AUR are
  not counted.
- **Flatpak apps are counted with `flatpak remote-ls --updates`**, for the
  system and the user installation each. If one cannot be checked, Settings
  says which.
- **When it checks:**
  - a few minutes after you log in;
  - every 6 hours (choose 1, 3, 6, 12 or 24 in Settings -> System);
  - when NetworkManager reports that you are connected again;
  - when you press **Check for updates** in Settings -> System.

  One check runs at a time. After a successful check, a reconnect within 10
  minutes does not check again. The lyona release is re-checked this way only
  while `check_on_login` is `true`.
- **When it shows:** only while something can be updated, and not while an
  update is running (the progress icon shows then). Turn on "Show the panel
  icon when everything is up to date" in Settings -> System to keep it.
- **Its settings** are in `~/.config/lyona/update-indicator.conf`, private to
  you, written by `lyona-update-indicator`. Run `lyona-update-indicator check`
  to see what the panel would count.

## Updating in a terminal

Settings -> System -> **System packages and Flatpak** runs an update in your
own terminal, where you see the full plan and output and answer the tool's own
confirmation. Nothing is confirmed for you. This sits beside the PackageKit
preview further down the page (**System updates**); use whichever you prefer.
While a PackageKit update runs, **Update packages** is unavailable, so the two
never contend for the package database. lyona's own releases have their own
section, **lyona**, above.

If **Install updates** in **System updates** says PackageKit rejected a
package built for an architecture it does not accept, use **Update packages**,
which pacman handles itself. With the CachyOS repositories, the likely cause
is that PackageKit was not given the levels pacman uses: run `sudo
lyona-cachyos sync-packagekit` (see "CachyOS repositories and kernel" in
[Installing](./install.md)).

- **Update packages** runs `yay -Syu` when `yay` is installed, so packages built
  from the AUR (such as the legacy NVIDIA drivers) update too, and
  `sudo pacman -Syu` otherwise.
- **Update Flatpak apps** runs `flatpak update --system`, then
  `flatpak update --user`. If one fails, the other still runs, and the result
  says which did not update. The system installation asks for authorization
  through Flatpak's own prompt.
- **The result** comes from the command, not from the window. Settings shows
  "Updated", "Not updated" with the exit status (declining the plan counts), or
  that the terminal closed before the update finished. The window stays open
  after the update until you press Enter. The panel count is read again when it
  closes.
- **Where it opens:** in front of Settings, which stays open behind it
  (since 2027.01).
- **Floating:** the terminal tiles. Turn on **Float the update terminal** to
  float it. That uses the window class `lyona-update-float`, which a new
  install's `window-rules.toml` floats. An update adds only the rules for the
  shell's own windows (the hidden Wi-Fi prompt, the clipboard window) and the
  swallowing rules for the terminals installed since 2026.12 (Ghostty and
  xfce4-terminal) to an existing file, after a backup, and never changes
  yours; this one is not among them, so if your file predates it, Settings
  shows the line to add inside its `rules` array:

  ```toml
  { class="lyona-update-float", isfloating=1 },
  ```

  Saving the file applies it through dwm's hot reload. Only Ghostty, kitty,
  xfce4-terminal, Alacritty (if you installed it), st and xterm can be given
  the class; any other terminal always tiles.

## Updating everything: lyona-upgrade-all

A new install has `lyona-upgrade-all`, which replaced Topgrade in 2026.12.0.
Run it in a terminal to update everything it finds, in one go.

**Updated from an earlier release and the command is missing?** It is built
from source and needs two header packages, `tomlplusplus` and `cli11`. An
update from 2026.12.0-beta.2 or later installs them for you: after you
confirm, it asks for your password once more, for the packages alone, and
then builds `lyona-upgrade-all`. The updates to 2026.12.0-beta.1 and
2026.12.0-beta.2 run the older updater, which only warns and leaves it out.
To have it now, install them, and the next update builds it:

```sh
sudo pacman -S --needed tomlplusplus cli11
```

If you decline that extra password prompt, the update installs everything
else and leaves `lyona-upgrade-all` out, as before.

What it runs, in order:

1. **lyona itself:** `lyona-update check`, then `lyona-update apply` only when
   your install is `behind` (see [Checking for updates](#checking-for-updates)).
   It shows the new version and the installed one, and asks before it downloads
   anything: `u` updates lyona, `s` or Enter alone skips it this time and goes on
   with the rest. `-y` updates without asking; without a terminal to ask in, it
   only says that an update is available.
   Nothing older is ever installed from here.
2. **Arch packages:** with the first AUR helper it finds (paru, yay and
   others, or Shelly when no AUR helper is installed), or else `sudo pacman
   -Syu`.
3. **Firmware and Flatpak apps,** right after the packages: both may ask for
   your password, so they come while you are still at the terminal.
4. **Everything else installed:** language toolchains, editors
   and their plugins, containers, shell plugin managers, firmware and many
   more, one step each. A step whose tool is not installed is skipped.
5. **Your own commands,** from the `[commands]` section of its configuration.

At the end it prints a summary, with a line per step.

```sh
lyona-upgrade-all                  # update everything
lyona-upgrade-all -n               # only print what it would run
lyona-upgrade-all -y               # answer the tools' own questions with yes
lyona-upgrade-all --only flatpak   # run only some steps
lyona-upgrade-all --disable lyona  # skip some steps
lyona-upgrade-all --list-steps     # every step, and the ones left out
lyona-upgrade-all -k               # at the end: reboot, power off, shell or quit
```

Its options and step names complete with Tab in bash, zsh and fish.

`man lyona-upgrade-all` describes every step and option.

It is a separate path from Settings -> System:
- **Settings** previews package updates through PackageKit, or runs them in a
  terminal, and keeps the panel's update count current.
- **lyona-upgrade-all** goes further than packages, with each tool's own
  prompts. Settings does not run it, and the panel's count does not include
  what it would update.

**Its configuration** is `${XDG_CONFIG_HOME:-~/.config}/lyona/upgrade-all.toml` (`lyona-upgrade-all
--edit-config` opens it; `--config-reference` lists every key). It uses
Topgrade's table and key names.

### Coming from Topgrade

- **Your Topgrade settings:** on its first run in a terminal, when you have a
  `${XDG_CONFIG_HOME:-~/.config}/topgrade.toml`, `lyona-upgrade-all` asks once whether to import
  it. Topgrade's file is never changed or removed.
- **A "lyona" command:** if your Topgrade configuration had a `[commands]`
  entry that runs `lyona-update`, as this guide used to suggest, delete it from
  `${XDG_CONFIG_HOME:-~/.config}/lyona/upgrade-all.toml` after the import. The `lyona` step does
  the same, so lyona would be checked twice.
- **Topgrade itself:** an earlier lyona installed the AUR's `topgrade-bin`.
  It stays installed, as your own package, and `yay` keeps it up to date. If
  you no longer want it:

  ```sh
  sudo pacman -Rns topgrade-bin
  ```

- **Flags you know:** `-y`, `-n`, `--only`, `--disable`, `-c`, `--show-skipped`
  and the others keep Topgrade's names.

## Applying an update

```sh
lyona-update apply
```

This installs the newest release on your channel. `--version V` only confirms
which one you expect: it stops if the channel offers another. To go back to
what you had before an update, use [`rollback`](#rolling-back).

To install a different release, download its source archive, its
`lyona-VERSION-SHA256SUMS` and, for a signed release (from `2026.10.0-beta.2`
on), its `lyona-VERSION.sigstore.json`. Give both paths in full, and as `HASH`
the archive's value from the SHA256SUMS file:

```sh
lyona-update apply --version VERSION --file ~/Downloads/lyona-VERSION.tar.gz \
    --sha256 HASH --bundle ~/Downloads/lyona-VERSION.sigstore.json
```

Add `--allow-downgrade` when that release is older than the installed one.

Nine steps, in this exact order, so an interruption at any point is always
recoverable:

1. Download the release tarball to `$XDG_STATE_HOME/lyona/updates/`.
2. Verify its SHA-256 against the published release digest, and, for a release
   from `2026.10.0-beta.2` on, its signature with `cosign`, **before** unpacking
   it. An earlier release has no signature: it is installed on its digest alone,
   through the "NOT verified" prompt (below).
3. Unpack it, and copy your `config.h` into the build: `~/.config/lyona/config.h`;
   or make one from the release's `config.def.h` with your build answers in
   `~/.config/lyona/build.conf`; or a checkout's `config.h` when run from one
   (see Configuration).
4. Build it, unprivileged, so a compile failure costs you nothing but time.
5. Back up the live install.
6. Install the system files through one confirmed privileged step
   (`lyona-update-root`, authenticated through polkit), then install the
   user-level files. The privileged step does not trust the unprivileged build:
   it makes its own root-owned copy of the tarball (read with your permissions),
   checks the digest and the signature again on that copy, against lyona's
   release workflow (fixed in the helper, not taken from the caller), then
   unpacks and rebuilds only that copy before backing up the system files and
   installing. The one program that includes your `config.h`, `dwm`, is built
   there as lyona's own system user, `lyona-build` (through `setpriv`), never
   as root and not as the shared `nobody`: a `config.h` can include only files
   everyone can read, and the password prompt says a `config.h` is compiled in.
   The step needs `setpriv` (util-linux) and the `lyona-build` account, which
   the install creates (`systemd-sysusers`, from
   `/usr/lib/sysusers.d/lyona-update.conf`); nothing else runs as it, and the
   build refuses to start while anything does.

**What the checks prove.** The SHA-256 digest comes from the release page (or a
short-lived cache in `~/.cache/lyona/`), so a match proves the download is
intact. The signature proves it is genuine: from `2026.10.0-beta.2` on, each
release is signed by lyona's own release workflow on GitHub,
and `lyona-update` refuses one whose signature is missing or does not verify.
It needs `cosign`, which the install provides, and the network, for Sigstore's
trust root. The privileged step checks the signature again itself, so its
usual prompt ("Authentication is required to install a lyona system update")
only ever installs a signed release that is not older than the one installed. A
release from before signing, or an
offline file you vouch for with `--sha256`, is installed on its digest alone,
says so, and asks through a different prompt: "...install a lyona update whose
signature was NOT verified". Approve either only for an update you started, and
that one only for a file you checked yourself.
7. Verify every installed file matches what was staged, and that the installed
   `lyona-upgrade-all` is this release's: only the privileged step compiles it.
8. Rewrite the provenance record (`/etc/lyona-release`,
   `$XDG_STATE_HOME/lyona/install.state`) — last, and only after step 7
   succeeds, so an interrupted update never claims success.
9. Restart Quickshell when it is safe to; report if dwm itself also needs a
   session restart.

Declining the privileged-step confirmation, or a build failure, leaves the
live install completely untouched, removes the backup it had made, and exits
non-zero. Only one update or rollback runs at a time; a second one stops and
says so. Should the system install
itself stop part-way (a full disk, say), the update says so, names the backup
it took first, and tells you to run `lyona-update rollback`, which restores the
release installed before. Whatever the failure, its reason is what the progress
popup, the notification and Settings -> System show, and the log has the rest.

Before it builds, an apply checks the packages the new release needs, from the
release's own package list. If one it requires is missing, it stops, changes
nothing, and prints the command to install it, for example
`sudo pacman -S --needed xdotool`. Run that, then update again; Settings shows the
same message. A missing desktop package (Picom, light-locker, ...) is only a
warning: the update goes ahead and the features that use it stay unavailable.
It prints the command to install it too, and so do the notification and
Settings -> System once the update is in. Apart from `tomlplusplus` and `cli11`,
offered on their own prompt, an update never installs packages, so a release that adds one (as `wireless-regdb`, `iw` and `xorg-xmessage` were
added after `2026.10.0-beta.6`) leaves it to that command on a system installed
before it:

```sh
sudo pacman -S --needed wireless-regdb iw xorg-xmessage
```

### The login screen, boot splash and Raspberry Pi boot files

An update also brings these to the new release, where they are installed:

- the login screen: `/etc/lightdm/lightdm.conf`,
  `/etc/lightdm/slick-greeter.conf` and lyona's pictures in
  `/usr/share/pixmaps`
- the boot splash: `/usr/share/plymouth/themes/lyona/` and
  `/etc/plymouth/plymouthd.conf`. A new one shows after the next kernel update,
  or after `sudo mkinitcpio -P`.
- on a Raspberry Pi: `/boot/lyona.txt`. Your own settings belong in
  `/boot/custom.txt`, which lyona never changes.

A file you have changed is kept, and the update's log names it ("Keeping ...").
A rollback puts the old files back, but also keeps one you changed since the
update. The first update that refreshes them is the exception: the older release
still runs it and does not back these files up, so rolling back that one update
leaves the new ones in place.

### Watching an update

An apply takes a few minutes and restarts Quickshell part way through, so the
progress is shown outside Settings and survives that restart:

- A **progress popup** appears under the panel while an update runs, showing
  the current step (downloading, verifying, building, installing, restarting).
  **Hide** tucks it away without stopping anything.
- A **panel indicator** appears next to the battery while an update runs and
  stays after it ends until you dismiss it; a successful update dismisses
  itself after 20 seconds, a failed one never does. Click it to bring the popup
  back. When the shell restarts mid-update, both reappear on their own, still
  in progress or showing how it ended. A shell that starts up more than ten
  minutes after an update ended does not show it. An update left "in progress"
  by a crash or a power loss counts as unfinished after an hour: Settings ->
  System says so, and you can update or roll back again.
- A **notification** reports how an update or rollback ended. A failure is
  critical and names the log; declining the confirmation prompt is not
  treated as a failure and sends nothing.
- **Cancelling the password prompt** cancels the update (or rollback): nothing
  is changed, and the popup and Settings -> System say "Update cancelled",
  with no notification. Dismissing the dialog cancels from a terminal too.
  Started from a terminal, `lyona-update` asks for your password with `sudo`
  only when polkit could not authorize at all: no agent to ask, or not allowed.
  That prompt names what you approve, and for a release that is older or not
  verified it always asks for the password.
- **Over SSH**, `lyona-update` asks with `sudo` from the start, since polkit
  does not authorize an SSH login (#609). Its runtime check is deferred: it
  does not restart the desktop's Quickshell, and it says
  `SESSION RESTART REQUIRED`. Log out of the desktop and back in, or reboot,
  to start the new release.
- **Settings -> System** shows how the last update or rollback ended, its
  reason when it failed or was cancelled, for a day after it.
- A successful update removes what it downloaded and built under
  `~/.local/state/lyona/updates`; a failed one leaves it there, to look into,
  until the next update of another version removes it.
  Rollback uses the backups, not these files.
- **View log** in the popup, or **View update log** under Settings -> System,
  shows the last 64 KiB of `$XDG_STATE_HOME/lyona/update.log`. Each apply or
  rollback starts a fresh log holding its full output (build output included),
  readable only by you; a dry run leaves the previous log alone.

The whole apply asks you to authenticate once: the installation of system files
is a single privileged step, and a step that ran and failed is never retried
through a second prompt.

Useful flags:

- `--allow-downgrade` — required to install a version older than what is
  installed. An older release is installed only with its signature checked
  (never with `--sha256` alone), and through its own prompt, "Authentication is
  required to install an OLDER lyona release", not the usual one; the progress
  names both versions before it. To return to what was installed before an
  update, use `lyona-update rollback` instead: it needs no download and keeps
  your settings, but for what [Rolling back](#rolling-back) lists. Settings offers the same as **Go back to**
  when the channel's release is older than the installed one.
- `--dry-run` — builds and reports exactly what would be written, without
  installing anything.
- `--file PATH` — install an already-downloaded tarball; still requires
  `--version`, and still verifies the checksum and the signature, which it
  downloads. Give the signature you downloaded with the tarball with
  `--bundle FILE` (the release's `lyona-<version>.sigstore.json`); it is
  needed for a version that is not the newest on your channel. Checking a
  signature still needs the network, for Sigstore's trust root.

  `--sha256 HASH` gives the checksum yourself: `HASH` is the 64-character
  hexadecimal value on the tarball's line in the release's
  `lyona-<version>-SHA256SUMS` (the first field). With `--bundle` too, both
  are checked. Given alone, for a machine with no network, the signature is
  not checked: you vouch for the file, and the install asks through the
  "NOT verified" prompt. A release older than the installed one is never
  installed this way: it needs its signature.


  ```sh
  lyona-update apply --file ~/lyona-2026.10.0.tar.gz --version 2026.10.0 \
      --sha256 HASH
  ```
- `--from-checkout DIR` — **removed.** The privileged step installs only
  releases it has verified itself. To install a local development checkout, run
  `sudo make install-system && make install-user` in it, or
  `scripts/dev-sync-install.sh`, where you type the command that runs as root.
- `--yes` — skip the interactive confirmation prompt (Settings always passes
  this, since it shows its own confirmation first).

## Architectures

lyona updates from its own GitHub releases on every architecture. A release
lists the architectures it serves with a
`lyona-VERSION-architecture-ARCH` asset for each (`x86_64`, `aarch64`), and an
update only considers releases that list the machine's. A release with no such
asset predates Arch Linux ARM and is x86_64 only, so x86_64 is unchanged and an
aarch64 machine is never offered one. When nothing has been published for it,
`check` says so (`unknown`, "No aarch64 release has been published on the
CHANNEL channel yet") and nothing is downloaded. `apply` on aarch64 also
refuses a downloaded tree that has no Arch Linux ARM support.

## Channels

```sh
lyona-update set-channel stable   # or: preview
```

`stable` tracks GitHub's Latest release. `preview` tracks the newest
published release including pre-releases, which are not release-qualified —
see [Releasing](https://github.com/technicks89/Lyona/blob/main/docs/RELEASING.md)
for what that means in practice. The channel is stored in
`~/.config/lyona/update.conf`, seeded on first use and never overwritten
except by `set-channel` itself. Settings -> System sets it too, under
**Channel**.

Every release is published as a pre-release first. A beta stays one; a main
release, such as `2026.12.0`, becomes a normal release once its images are
qualified, and only then does the `stable` channel offer it. A pre-release
install (a version such as `2026.10.0-beta.1`) is seeded on `preview` for that
reason. An install of a main release is seeded on `stable`, so until that
release is promoted, `stable` offers it only the newest promoted release: an
older one, reported as `downgrade-offered` (nothing is installed unless you
ask for it), or, while no release has been promoted at all, nothing. In that
last case `check` on any `stable` install gets `unknown` and "Nothing has
been published on the stable channel yet", with the command to switch:

```sh
lyona-update set-channel preview
```

`offline`, by contrast, means the release server could not be reached at all.

## Rolling back

```sh
lyona-update rollback --list
lyona-update rollback                          # the newest backup
lyona-update rollback --backup 20260828T153709Z-1472673
```

Every `apply` backs up the live install first, before writing anything, so
`rollback` always has something to restore to. A backup has two halves under the
same id: your own files (the managed Quickshell config, and in backups taken
before an earlier release moved it, the Lyona data directory) in
`~/.local/state/lyona/live-update-backups/<id>/`, and the system
files, which the privileged helper copies as root, just before installing, into
`/var/lib/lyona/backups/<id>/`, readable only by root. A rollback restores the
system files from that root-only copy and never from anything in your home
directory, so nothing another program running as you could have changed is ever
installed as root. Both halves are kept for the newest 5 backups, or as many as
`keep_backups` in `~/.config/lyona/update.conf` says (`0` keeps them all). The
system half holds the commands, the privileged helpers, `PREFIX/lib/lyona` and
`PREFIX/share/lyona` whole, the polkit actions, the cursor and GTK themes, the
man page, the session file, the GRUB theme, the autorandr hooks, the systemd
units and `/etc/lyona-release`; a rollback puts them all
back, and restores your install record
(`~/.local/state/lyona/install.state`) with them, so a regression in the shared
code is undone too (#324). The backup also lists the managed files the update
is about to add, such as a command new in that release, and a rollback
removes them, so an older release is not left with a newer release's helpers
(#456). Your own files
are restored whole: the backed-up Quickshell config, and the data directory when
the backup holds one, replace the current ones, so nothing a newer version added
is left behind. An older backup's data directory still holds that version's
session scripts and defaults, which the restored version needs; the next update
removes them again.

In `~/.config/lyona`, a rollback changes two files. The panel's widget choices
(`panel-widgets.conf`) go back to those in the backup, when it holds them. In
`hotkeys.toml`, the key bindings the update had moved or added go back to the
restored release's. Lines you wrote stay, and the previous file is kept beside it
as `hotkeys.toml.bak.DATE`.

A rollback that fails part way, on a full disk for example, puts the system
files back as they were before it, or says that it could not. Put right what the
message reports, such as a full disk, then run the rollback again.

When the message names a copy it kept of the system files,
`/var/lib/lyona/backups/.undo.XXXXXX/current.tar`, readable only by root, look
first at any login screen or boot file you have changed yourself. The rollback
does not replace those, so take yours from that copy if it is damaged:

```sh
sudo tar -tf /var/lib/lyona/backups/.undo.XXXXXX/current.tar | grep -E 'lightdm|boot'
sudo tar -C / -xpf /var/lib/lyona/backups/.undo.XXXXXX/current.tar etc/lightdm/slick-greeter.conf
```

Ctrl-C before the system files change cancels an update or a rollback, and says
that nothing was changed. From then on, it finishes.

It refuses to restore a backup whose checksums do not match, or one taken against
a different install environment (prefix, config, or data directory) than the one
it would be restored into — it will not guess. A backup taken before system
backups moved to `/var/lib/lyona/backups` has no system half, and `rollback`
refuses it rather than restore only your own files.

## Rolling back from a TTY when the desktop will not start

**This is the case that matters most, and it is why `rollback` is built the
way it is.** If an update leaves you without a working session, you are at a
text console, not a desktop — so `rollback` does not depend on Quickshell,
D-Bus, or a running polkit agent. It authenticates with `sudo` directly when
no graphical polkit agent is reachable.

1. Log in at the TTY (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F2</kbd> through
   <kbd>F6</kbd> if X is stuck on the active console).
2. List what is available to restore:

   ```sh
   lyona-update rollback --list
   ```

3. Restore the newest backup (or name one from the list):

   ```sh
   lyona-update rollback
   ```

4. When it finishes, start the session again:

   ```sh
   startx
   ```

   or log in normally if you use a display manager.

If `rollback` itself reports a checksum or environment mismatch, do not
force past it — that check exists specifically to stop a restore from making
things worse. Open an issue with the exact message instead.
