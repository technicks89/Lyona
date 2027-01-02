# Changelog

All notable project changes are documented here. This project follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and uses calendar
versions (`YYYY.MM`, or `YYYY.MM.PATCH` for a second release in the same
month) from `config.mk`. A pre-release appends `-alpha.N`, `-beta.N` or
`-rc.N`.

## [Unreleased]

### Changed

- The documentation site moves from `dwm.technicks89.com` to
  `lyona.technicks89.com`.

## [2027.01.0] - 2027-01-01

The second stable release: everything in 2027.01.0-beta.1, with what its
qualification found fixed. Settings no longer hides the other windows, and
`lyona-upgrade-all` asks before it updates Lyona. See
`docs/RELEASE-NOTES-2027.01.0.md`.

### Changed

- `lyona-upgrade-all` says when a Lyona update is available, with the new and the
  installed version, and asks whether to update or skip it before it downloads
  anything. Enter alone skips it, and a skip no longer counts as a failed step.
  With `-y` it updates without asking, as before; without a terminal it only says
  that there is an update (#641).
- The release workflow runs the full suite itself when there is no result for the
  release's files yet. It waits for a run in progress, and stops at a failed one.

### Fixed

- Settings and System health no longer stay on top of every other window. They
  open in front, and a window you then open, click or switch to comes in front of
  them, such as the terminal an update runs in. Open them again, or switch to
  them, to bring them back. Existing installs need no change to
  `window-rules.toml`, only a new login after the update (#643).
- Ctrl-C at one of `lyona-upgrade-all`'s own questions ends the run with its
  summary, and makes `sudo` forget the password the run gave it, as quitting does.
- The image installer no longer offers the USB stick it was started from as the
  disk to erase. The aarch64 image listed it, first, on a machine with enough
  memory to copy the image into RAM.
- Installing or updating no longer copies Lyona's system units into
  `~/.config/systemd`, where they did nothing and stayed after a rollback. Copies
  already there are harmless and can be deleted.
- A panel menu or popup opened right after another closed no longer closes by
  itself when the machine is busy: dwm took the keyboard from it for a moment.
- The `cosign` command in the documentation works for the images, which are
  larger than `cosign` reads by default.

## [2027.01.0-beta.1] - 2026-12-31

Fixes from a review of the whole repository: dwm crashes, the installers and
the Raspberry Pi's first boot, updates and rollback, and Settings, Wi-Fi and
Bluetooth. The menus work from the keyboard, `Super` + `Ctrl` + `L` locks the
screen, and network printers are found. See
`docs/RELEASE-NOTES-2027.01.0-beta.1.md`.

### Added

- An update refreshes the LightDM greeter, the boot splash and the Raspberry Pi
  boot files too, where they are installed, and a rollback puts them back. A
  file you have changed is kept. Rolling back the first update to this release
  leaves the new files in place, as the older release that runs it does not back
  them up (#627).
- `Super` + `Ctrl` + `L` locks the screen (#629). It is also added to an
  existing `hotkeys.toml` that does not use the key and whose Suspend line is as
  Lyona shipped it; the Keybindings page has the line to add otherwise.
- The panel's menus, with the network, Bluetooth and volume popups, the power
  menu, the Control Center, System Health and the lists in Settings > Network and
  Bluetooth work from the keyboard: Up and Down move, Enter chooses, and a
  confirmation starts on **Cancel**, with the arrows between it and the other
  button (#629).
- The Control Center lists the notification history, and the keybindings window
  can be searched (#629).

### Changed

- Generating the GTK themes, in every install and update, takes about a tenth of
  a second instead of two.
- A release is built only once the full test suite has passed for its files, on
  Xorg, XLibre and aarch64, and the suite fails when a test is skipped
  unexpectedly (#631). A job's newest result counts, and one that hung until its
  time limit counts as failed.
- The full test suite runs in three parts side by side for each X server and
  aarch64, and takes about 16 minutes instead of 33.
- The ISO images are built without `mksquashfs`'s duplicate check, as a bug in
  squashfs-tools 4.7.5 can stop the build there. They are about 0.4% larger.
- Settings > Default apps uses almost no processor time while it is open. Its two
  watchers looked at their processes up to 20 times a second.
- `make uninstall` removes the files outside `/usr/bin`, `/usr/lib/lyona` and
  `/usr/share/lyona` by the list the updater uses, and the check after an update
  reports one of them that is missing.
- The documentation again matches the software in 20 places, among them how to
  update to a given release, how the tags are shared between monitors, and the
  ARM images. The Installation Guide says how to uninstall (#631).
- Opening Settings and logging in do less (#629). Settings asks only for what the
  open page shows, a login reads the theme and font once instead of several
  times, the default applications are read in one pass, and System Health and
  the diagnostics start far fewer processes.
- The keybindings window names keys as they are printed on the keyboard, and
  lists the nine tag keys once (#629).
- An update compiles `lyona-upgrade-all` once, not twice (#627).
- The `sudo` prompt of an update names what it approves. For a release that is
  older or whose signature was not checked, it always asks for the password
  (#627).
- The installer, the install images and the Raspberry Pi's first boot share one
  copy of the account steps (`scripts/lyona-user-setup.sh`) and of the image's
  last settings (`scripts/lyona-image-finish.sh`), and `install.sh` enables
  Bluetooth and printing in an image itself (#625).
- Administrator prompts, `sudo` and the login wait 30 seconds for a finger
  before the password prompt, not 10, when turned on in Settings >
  Fingerprint. A use that is already on keeps 10 seconds until it is turned
  off and on again.
- The weather popup names a place in the US or Canada with its state or
  province's postal code: "Charlotte, NC, US", not "Charlotte, North
  Carolina, US", which was too long for the popup (#614). Open-Meteo gives
  only the full name, so `lyona-weather` shortens it, also for a place it
  resolved and cached before; other countries keep the full region name.
- The full test suite runs on XLibre (#599). XLibre's Xvfb 25.1.11 reports a
  1280x1024 RandR output whatever screen size it starts with, so a test whose
  screen was another size failed on the mismatch; only the desktop smoke test
  corrected it. Every test that starts its own Xvfb now corrects the output
  size once Xvfb is ready, with the new `tests/xvfb-match-screen`
  (`lyona_xvfb_match_screen` in `tests/lib.sh`, `match_screen` in
  `tests/lyona_xvfb.py`). Nothing changes on Xorg's Xvfb or on a real display.
  XLibre has fixed it upstream (X11Libre/xserver 65f586fd0), in a release
  still to come.
- The graphical tests run on Xorg's Xvfb 26.1.0, which reports a 1280x1024
  output as XLibre's does and dropped the corrected size between the test
  helper's `xrandr` calls. `tests/xvfb-match-screen` now keeps a client
  connected while it sets the size.

### Removed

- The options of the tools 2026.12 replaced, which did nothing there:
  `install.sh --install-herdr`, `--skip-herdr` and `--skip-topgrade` are now
  refused as unknown, and `DWM_INSTALL_HERDR` and `DWM_INSTALL_TOPGRADE` are not
  read. `DWM_HERDR=1` no longer opens tmux: set `DWM_TMUX=1` instead.
- Commands of the shell's helpers that nothing used: `status`, `devices`,
  `connections` and `wifi-scan` of `dwm-quickshell-network` (`snapshot` has them
  all), and `bluetooth-status` and `bluetooth-devices` of
  `dwm-quickshell-controls`.

### Fixed

- Ctrl-C, or closing the terminal, while an update or a rollback changes the
  system files no longer leaves the system files of one release with your
  account's of the other: what has begun is finished. Stopped before that point,
  it says that nothing was changed, and is not called a failure. An update no
  longer stops part-way when its terminal or log has gone away. For updates,
  this starts with the one after the update to this release, as an update runs
  the updater already installed: do not interrupt the update to this release. A
  rollback from this release has it already.
- A rollback that fails is no longer called a failed update, and says whether the
  system files are as they were.
- A rollback puts back the key bindings the update had moved to its own
  commands, such as Suspend, and takes away the ones it added. Lines you wrote
  stay, and the previous file is kept beside it.
- A rollback also covers a file that only the newer release knows of, from the
  next update on.
- The GTK, cursor and GRUB themes are readable by every account, and writable by
  root only, whatever the umask of the account that installs them.
- Going back to 2026.12.0-beta.1 or beta.2 no longer ends with a false
  "does not match" for the shell completions.
- `lyona-grub-theme remove` keeps a GRUB theme other than CyberRe, and takes away
  only lyona's own settings (#631).
- Wi-Fi (#629): a saved network connects with its saved password instead of
  asking for it again, **Connect** is no longer ignored while the list
  refreshes, the choice stays on the network you chose, and a failure says why
  in plain words. A saved profile whose password is refused asks for it too, and
  the one you type is saved there, not in a second profile.
- A Wi-Fi password with a backslash, or with a space at its start or end, is
  passed on as it was typed. It was changed on the way and then refused.
- The Wi-Fi password asked for in Settings goes into its field. The keyboard
  stayed in the search field, which showed what was typed there.
- Bluetooth (#629): the code to type on a keyboard is shown while it pairs, and
  a failed pairing or connection says why. A code in a device's name is not
  taken for it.
- Web apps open in the default browser when it cannot show an app window, and
  a failure is shown instead of nothing happening (#629). `webapp-create` makes
  entries that start; without a browser named, they called a program that does
  not exist. An update does not change those entries: make them again.
- Closing the network or Bluetooth popup, or Settings, no longer stops the
  connection or pairing started there: it finishes, and a notification says why
  if it fails, or shows the code to type. **Cancel** in the Bluetooth popup and
  in Settings stops a pairing.
- Closing the window of **Join Hidden Network...** while it joins lets it finish
  too, and a notification says why if it fails.
- Closing the network or Bluetooth popup, or Settings, while it reads the state no
  longer leaves the panel saying "Unavailable".
- A Wi-Fi password half typed in Settings stays when a panel menu opens, and one
  typed in the panel's prompt stays when Settings closes.
- The notification history shows the date of a notification from another day.
- `Super` + `Ctrl` + `Shift` + `S` (suspend) shows a notification when it fails
  (#629).
- The application launcher hides entries whose `TryExec` program is not
  installed, and says what to install when nothing can start an entry (#629).
- System Health keeps the result of a repair on screen and no longer asks for
  the password again to scan after it (#629).
- Changing the theme in the Control Center says whether it worked (#629).
- Live updates in Settings > Appearance are no longer started again and again
  by its own checks of the theme folders (#629).
- Settings no longer refuses every update and rollback after one was cut off by
  a crash or a power loss: it says that the update did not finish (#627).
- `check_on_login=false` is followed: Settings no longer asks for a new release
  at each login (#627).
- Updating (#627), from the update after the one to this release, as an update
  runs the updater already installed: a cancelled update no longer leaves a
  backup that the next rollback picks and cannot restore; a second update or rollback at the same
  time is refused; updates work with `XDG_STATE_HOME` set to another folder; a
  checksum that could not be read is looked up again on the next try; a file
  that cannot be copied stops the install; the check afterwards covers every
  installed file; and what failed updates left behind is removed by the next.
- Rolling back (#627): as many system backups are kept as `keep_backups` says,
  not always five; a rollback that fails part way puts the system files back;
  the autorandr hooks, the build user's declaration, the AppImage entry and the
  GRUB theme are rolled back too; and neither a managed file that was replaced
  with a link nor a damaged archive that is not used blocks a rollback.
- dwm no longer crashes or stops in four cases (#625): `Super` + `Shift` + `J`
  or `K` on a workspace with no window; a color in `themes.toml` that is not
  one, which now keeps the last valid color and is named in the notification,
  as other config mistakes are; a window property of an unexpected type; and
  closing a window that had swallowed its terminal, once the monitor both were
  on is gone. Unplugging a monitor with no windows on it now updates what dwm
  tells the panel.
- Setting up a Raspberry Pi cannot remove or take over a system account (#625).
  The first boot and the install wizard refuse a user name the system uses
  itself, such as `git` or `mail`, and an interrupted first boot removes only a
  user it made.
- The Raspberry Pi's first boot (#625) grows the filesystem also when it was
  interrupted after growing the partition; goes on, with a warning, when the
  card, the package keyring or the SSH host keys cannot be set up, instead of
  leaving no user to log in with; offers **Start again** for a failure before
  the questions too; and no longer builds programs the image already has.
- The install wizard and the first boot ask for the keyboard layout before the
  Wi-Fi passphrase, and the passphrase question names the layout (#625).
- On the aarch64 install medium, the Arch Linux ARM mirrors with a valid
  certificate are used over HTTPS and come first in their country (#625).
- Interrupting `lyona-cachyos add-repos` puts `pacman.conf` back, and a run
  that was killed is finished by the next one instead of being taken for a
  complete setup. A failed write no longer damages `pacman.conf` or passes for
  a finished setup (#625).
- Network printers are found (#620). CUPS and Avahi were installed with the
  desktop but never enabled, so the printer tool found no driverless (IPP
  Everywhere, AirPrint) printer. The installer, the x86_64 and aarch64
  install images and the Raspberry Pi image now enable
  `cups.socket`, `cups.path` and `avahi-daemon.service`, leaving a masked
  one alone, and `.local` printer names resolve: `nss-mdns` is installed and
  added to the `hosts:` line of `/etc/nsswitch.conf`, backed up first. An
  existing install needs this turned on once, in System Health; see "A network
  printer is not found" in Troubleshooting. Avahi also announces the computer's name and
  addresses on the local network; the install guide says how to stop that.
- An install that does not find network printers now says so (#623). System
  Health checks printer discovery and can turn it on, after a confirmation and
  the administrator prompt; Settings > System shows when Avahi is off; and
  `lyona-update` names missing system management packages, such as `nss-mdns`.
  Avahi or CUPS masked by you is not reported as a fault.
- Avahi announces the new host name after a change in Settings or with
  `hostnamectl` (#623), not the old one until the next restart.
- The install images leave a masked `bluetooth.service` alone (#623).
- The clock's calendar popup is no longer cut off on the right (#614). Its
  content, like the weather popup's, was padded twice, by `ShellSurface` and
  again by its own layout, which left the day grid narrower than it needs and
  pushed the grid and the Today button past the card's edge. Both popups now
  have the same padding as the others, and the weather card is as tall as
  what it shows, with no empty gap above its footer.
- `lyona-update` over SSH (#609) no longer ends a good update or rollback with
  "Quickshell tray IPC did not become ready". An SSH login is a session of its
  own, so the runtime check counted none of the desktop's Quickshell as its
  own and waited for a tray that never came. Over SSH the check is now
  deferred with `SESSION RESTART REQUIRED`, and the desktop takes the release
  at its next login. `pkexec` is no longer tried there either: polkit could
  only refuse ("Not authorized") before the `sudo` prompt, which now comes
  first. The test runners drop `SSH_CONNECTION`, `SSH_CLIENT` and `SSH_TTY`,
  so a suite started over SSH runs as one started on the desktop.
- The update-complete popup no longer reappears at every login after an
  update (#611). A fresh Quickshell showed any outcome under ten minutes old,
  and a success with a note ("Log out and back in to finish…") stays until it
  is dismissed, so each login in those ten minutes showed it again, asking
  for the logout just done. `autostart.sh` now records when the login began
  (`$XDG_RUNTIME_DIR/lyona-session-start`), and an outcome from before it is
  not shown at login. Settings still shows it for a day, and an update that
  restarts Quickshell during the session is still reported.

## [2026.12.0] - 2026-12-15

The first production release of the Arch Linux line. It is published as a
pre-release, and is promoted to a normal release once its images are
qualified. It makes XLibre the X server of new x86_64 installs, with Xorg a
choice away, makes LibreWolf the browser on x86_64, names the boot menu
entries "Lyona Linux", and brings
`lyona-upgrade-all` closer to Topgrade. See
`docs/RELEASE-NOTES-2026.12.0.md`.

### Added

- XLibre, a fork of the Xorg server, is the X server of a new x86_64 install
  (#599), from XLibre's signed `[xlibre-stable]` repository, with its key
  checked against a pinned fingerprint. Xorg stays a choice: **Change an
  answer... > X server** at the install image's summary, or
  `./install.sh --x-server xorg`. A new install with a proprietary NVIDIA
  driver gets Xorg, as does aarch64, which XLibre has no packages for. If the
  repository or key can't be set up during the install, the image installs
  Xorg and says so, as `./install.sh` does when XLibre is its default; an
  explicit `--x-server xlibre` stops the install instead. A system that already has an X server keeps it, and updates never
  change it: an existing install stays on Xorg until
  `sudo lyona-x-server use xlibre`, which replaces the server, Xvfb and
  drivers in one `pacman -Syu` transaction. `sudo lyona-x-server use xorg`
  switches back, from a console too when X won't start, and removes the
  repository; `lyona-x-server default` names the server a new install would
  get. With a proprietary NVIDIA driver, the switch to XLibre needs
  `--force`. XLibre adds about 0.8 MiB over Xorg (server, common files,
  libinput and amdgpu drivers). CI runs the desktop smoke test on XLibre's
  Xvfb as well.

- `lyona-upgrade-all` gains Topgrade's remaining flags and keys (#594): `-k`
  ends with a choice to (R)eboot, (P)oweroff, open a (S)hell or (Q)uit
  instead of waiting for Enter; `--gen-completion
  bash|zsh|fish|elvish|powershell` (Lyona installs the bash, zsh and fish
  ones, and an update backs them up and restores them),
  `--gen-manpage`, `-V`, `--allow-root`, `--disable-predefined-git-repos` and
  `--log-filter` (with `misc.log_filters`, read only for its level). Shelly
  can be the `arch_package_manager`, and autodetect tries it last (`shelly
  news`, `sync`, then `upgrade all` with `linux.shelly_arguments`); `misc.bashit_branch`, `flutter.force`,
  `doom.aot`, `zigup.install_dir`, `zigup.path_link` and
  `vscode.cleanup_obsolete_extensions` (for Devin Desktop, in ~/.devin) are
  read; `linux.nix_arguments` and
  `vim.show_output` are accepted and type-checked, with nothing to change on
  Arch.

### Changed

- The browser is LibreWolf, from Arch's `extra` repository, instead of Firefox
  (#595): new installs get it, Super+B opens it, and a fresh account gets it
  as the default for web links and HTML. An existing install whose default
  browser is still Firefox keeps Firefox, and LibreWolf is not added beside
  it; to switch, run `sudo pacman -S librewolf` and then
  `dwm-default-apps set-browser librewolf.desktop`. LibreWolf keeps its own
  profile in `~/.librewolf`, so bookmarks and logins are not carried over from
  Firefox: import them from Firefox in LibreWolf's settings. It installs 136
  MiB more than Firefox. On aarch64 the browser stays Firefox, because Arch
  Linux ARM has no `librewolf` package.
- The boot menu entries read "Lyona Linux" instead of "Arch Linux" (#600):
  `lyona-grub-theme apply`, which the installer runs, sets
  `GRUB_DISTRIBUTOR="Lyona"` in `/etc/default/grub.d/90-lyona-distributor.cfg`,
  and `remove` deletes it. A `GRUB_DISTRIBUTOR` you chose (anything but
  Arch's "Arch") is kept. If you re-run `grub-install` by hand, pass the
  `--bootloader-id` your firmware already lists (`GRUB` on a stock Arch
  install), or it registers a second firmware entry named "Lyona".
- `lyona-upgrade-all` runs `firmware` and `flatpak` right after the system
  update, as Topgrade does (#598): both may ask for a password, and a later
  failure, or quitting at its prompt, no longer leaves them out.

### Fixed

- `lyona-upgrade-all`'s containers step no longer fails on an image no
  registry has, such as one built or loaded on this machine (#596): it is
  left as it is with a note, each image is pulled once, and a real pull
  failure fails the step only after every image has been tried. A pull a
  named registry (ghcr.io, a private host) refuses still fails, saying how
  to log in again, since Docker's message for a lapsed login is the same.
- `lyona-upgrade-all`'s ollama step no longer fails when no Ollama server is
  running (#597): it starts `ollama serve` for the update and stops it
  afterwards; a dry run, or a server `OLLAMA_HOST` puts on another machine,
  is skipped with the reason.

## [2026.12.0-beta.2] - 2026-12-11

Hot-fix for 2026.12.0-beta.1. `lyona-update` now installs the two header
packages `lyona-upgrade-all` is built with, so a system updated from an
earlier release gets the command too, and **Restart Quickshell** brings the
shell back after an update or an earlier restart. See
`docs/RELEASE-NOTES-2026.12.0-beta.2.md`.

### Changed

- `lyona-update apply` installs `tomlplusplus` and `cli11`, the headers
  `lyona-upgrade-all` is built with, when they are missing: after you confirm
  the update, it asks for your password once more, for those two packages
  alone, then builds and installs `lyona-upgrade-all` with the rest. A system
  installed before `lyona-upgrade-all` no longer stays without it. Decline the
  prompt, or let pacman fail, and the update goes on without it and says how to
  install them, as before. The root helper's new `install-build-packages`
  subcommand (its own polkit action, `com.lyona.update.packages`) installs only
  those two, named by the helper itself, with `pacman -S --needed` and no
  database refresh. It is the one exception to S12-11's no privileged package
  installation (D-37 amended). An update runs the updater already installed,
  so this takes effect from the update *after* this release: to get
  `lyona-upgrade-all` on the update to this release, first run
  `sudo pacman -S --needed tomlplusplus cli11`.

### Fixed

- **Restart Quickshell** (Control Center, `Super`+`Shift`+`R`) stopped the
  shell and started none, when the shell had itself been started by a restart:
  lyona-update's after an update, or an earlier Restart Quickshell. The
  detached copy that does the restart passed its marker on to the new shell,
  so that shell's next restart took itself for the detached copy, stopped the
  shell in place, and was ended with it. The marker is no longer passed on.

## [2026.12.0-beta.1] - 2026-12-10

Eleventh beta of the Arch Linux line, and the third for aarch64. It also carries
2026.11.0-beta.3, which was prepared but never published. New since
2026.11.0-beta.2: `lyona-upgrade-all` replaces Topgrade (#551, #569); the
terminal is chosen for the GPU from Ghostty, kitty and xfce4-terminal, and the
Rust tools are gone (#552); the nine workspaces are shared fairly between
monitors (#550); closing a laptop lid hands its windows to the monitor (#549);
a host name card in Settings > System (#544); and the documentation site is
rebuilt on Astro (#558). From beta.3: the panel from the keyboard with
Ctrl+Alt+Tab (#534), a title bars switch in Settings > Appearance > Layout
(#530), Skip xclip in clipboard history and an administrator prompt to enroll a
finger (#535), and fullscreen fixes in dwm (#533). See
`docs/RELEASE-NOTES-2026.12.0-beta.1.md`.

### Added

- Settings > System shows the computer's host name, in the information
  section and in a new **Host name** card under "Timezone, system locale and
  host name". Type a new name and **Review change...**: the same preview,
  confirmation and administrator prompt as a timezone change, and Settings
  reads the name back. Only valid host names are accepted (letters, digits
  and hyphens in dot-separated parts, at most 64 characters), and a change
  made with `hostnamectl` while Settings is open shows up there (#544). New
  windows keep opening after a change: the X session's cookie is added under
  the new name, which the display manager had stored under the old one
  (#579).
- Laptops: closing the lid with a monitor connected turns the built-in display
  off (without suspending) and moves its windows to the monitors; opening the
  lid, or unplugging the last monitor, turns it back on, where it was when the
  monitors are the same, otherwise centred below the main monitor. A
  matching autorandr profile takes over when there is one (also a `default`
  profile when none matches), and a built-in display turned off by hand stays
  off. On by default: turn it off with the new **Laptop lid** switch in
  Settings > Displays, or `follow_lid=false` in `~/.config/lyona/display.conf`
  (#549). Lyona is then the only program that changes the layout on hotplug:
  an autorandr hook leaves the change from autorandr's own service to it,
  except with the switch off. A profile autorandr fails to apply falls back to
  the lid rules. The lid watcher runs only on a computer with a built-in
  display, and stops what it started at logout (#579).
- `lyona-upgrade-all`, Lyona's own replacement for Topgrade, which every
  install now has (#551, #563, #569): run it in a terminal to update
  everything installed in one go (`man lyona-upgrade-all`). It takes Topgrade's
  flags and configuration keys, and on the first run in a terminal it offers
  once to import `~/.config/topgrade.toml`, which it never changes. It
  updates Lyona first (`lyona-update`, only when a newer release is out),
  then the Arch packages with the first AUR helper it finds (paru, yay,
  pikaur and others) or `sudo pacman`, then your own `[commands]`.
  It also updates 50 language toolchains (#564): npm, pnpm, Yarn, Bun, Deno,
  Volta and Vite+ packages; pip, pipx, uv, Poetry, pyenv, conda, mamba and
  pixi; cargo, rustup, Go (gup), Ruby gems, Composer, .NET tools, Julia,
  opam, Racket, Stack, GHCup, mise, asdf, SDKMAN! and more, each only when
  installed, and run from the home folder. A tool installed by pacman or the AUR is
  never asked to update itself, also as root; TeX Live's tlmgr, off unless `linux.enable_tlmgr`
  is set, is updated with sudo when its folder is not yours.
  Editors and IDEs too (#565): extensions for VS Code, VSCodium, Cursor,
  Windsurf and Antigravity; plugins for the JetBrains IDEs and Android Studio,
  Vim and Neovim (vim-plug, lazy.nvim, packer, vim.pack and others), Emacs
  (or Doom Emacs), Kakoune (plug.kak) and micro; Helix grammars, HelixDB and
  Atom's apm. With files to merge and a terminal, `pacdiff` merges
  .pacnew files. JetBrains Toolbox and Zed update themselves, so they are
  left out.
  And the package managers beside pacman, containers and VMs (#566):
  Flatpak, Snap, Nix and Home Manager, Homebrew, Guix, AM/AppMan, Gear Lever,
  soar, stew and more; Docker or Podman images, distrobox and Toolbx
  containers, Vagrant boxes and machines, Waydroid and Colima.
  Shells, plugins and dotfiles too (#567): git repositories (`[git]`), zsh
  plugin managers (zinit, zim, antidote, Oh My Zsh and others), Oh My Bash
  and Bash-it, fisher and other fish managers, packer.nu; chezmoi, yadm,
  rcm, myrepos and Pearl; sheldon, tpm and tpack, Yazi, gh extensions and
  skills, krew, Helm, hyprpm, GNOME Shell extensions, Cinnamon spices,
  DankMaterialShell plugins, PowerShell modules, Atuin, gcloud, Spicetify,
  tldr, getnf, maza and Fossil.
  And the rest (#568): remote hosts over ssh (`misc.remote_topgrades`,
  `--remote-host-limit`), firmware (fwupd), Certbot, ClamAV and CrowdSec
  databases, Lensfun, man-db, needrestart (list only), auto-cpufreq, Adless,
  Claude Code and its plugins, Codex, Cursor Agent, Antigravity, Hermes
  Agent, OpenCode, Pi, Ollama models, skills, ProtonPlus and protonup, Lerd,
  LucidLink, pre-commit, jetpack and rtcl. `audit` and `tailscale` (not run
  by Topgrade on Linux) and `sera` (not identified) are left out.
  The Kakoune step now waits for every plug.kak result and fails on a
  failed pull or post-update hook, which it missed before (#573).
  `lyona-upgrade-all --list-steps` lists every step, and the ones left out.
  The skills step fetches a pinned skills release through `npx`, `pnpx`,
  `bunx` or `yarn dlx` (1.10.1, or `[skills] version`), never whatever is
  latest. After the last step it runs `sudo -k`, so a password given to sudo
  during the run, by a root step or a tool that runs sudo itself (paru, yay,
  a custom command), is not left cached; also after a failure or a Ctrl-C
  during a step. A password cached before the run, and `sudo_command`s other
  than sudo, are left alone (#581). Commands run as root, and sudo itself,
  are looked up only in `/usr/local/sbin`, `/usr/local/bin` and `/usr/bin`,
  never on the user's `PATH`; a tool found only elsewhere is not run as root,
  and the step says where it looked. Empty and relative `PATH` entries, which
  meant the folder the run started in, are ignored. It builds in about a
  quarter less time: toml++ is read only by `config.cpp`, and CLI11 is
  compiled once beside `main.cpp` (#580).

- Clipboard history: **Skip xclip**, on by default (#581), refuses copies owned
  by `xclip` or `xsel`, also when forked by another program, so passwords
  copied by `pass -c` or `gopass` are not kept (#535). Turn it off in the
  clipboard window to keep ordinary `xclip` copies. `dwm-clipboard-history set
  skip-xclip on|off`, and `dwm-clipboard-observer --skip-xclip`.
- Fingerprint (#535):
  - While any use is on, enrolling a finger asks for the administrator
    password: `lyona-fingerprint-pam` keeps a polkit rule raising fprintd's
    enroll action to `auth_admin`, removes it when no use is on, and the
    install brings it in line with the uses already set
    (`lyona-fingerprint-pam sync-enroll-rule`).
  - A finger enrolled outside Settings is shown in Settings > Fingerprint until
    acknowledged (**I Added It**) or deleted (`dwm-settings-fingerprint
    acknowledge`, and `finger-added` status lines).
- Settings > Appearance > Layout (#530, #534):
  - A **Title bars on floating windows** switch and the tags they show on,
    written to `themes.toml`'s `[appearance]` by the new
    `dwm-settings-theme titlebars` (and read by `titlebars-status`). Only
    those two keys change; it is refused during a theme or toolkit preview.
  - **Reset to Default** for the tag shown, and the monitor named by its
    output (`DP-1, tag 1`) instead of "Monitor 0".
- The hidden Wi-Fi prompt chooses the adapter when there are several,
  defaulting to the connected one (#534).
- Every panel pill has an accessible role and name, the clickable ones can be
  pressed by a screen reader, and the keyboard layout pill has a tooltip
  naming the layout a click switches to (#534).
- The panel from the keyboard (#534): `Ctrl+Alt+Tab` (`lyona-shell panel
  keyboard`) moves the keyboard onto the focused monitor's panel. `Tab`, the
  arrow keys and `Home` move between the logo, tags, clock, running apps, tray
  icons and pills, shown by a focus ring and their tooltip; `Enter` or `Space`
  does what a click does; `Escape` gives the keyboard back to the window. A
  popup opened from there gives the keyboard back to the panel when it closes.
  A tray icon's menu is driven by the arrow keys, `Enter` and `Escape`. dwm
  gives a bar the keyboard when it asks while it says it takes input and no
  fullscreen window covers its monitor. An
  existing `hotkeys.toml` gets the key on the next update when `Ctrl+Alt+Tab`
  is free, and the update says so when it cannot add it (#582).

### Changed

- The documentation site is built with Astro instead of mdBook, as the
  dwm-titus site is, and takes that site's layout and stylesheet (MIT, credited
  in the files) in lyona's own words and colours (#558): a near-black page in
  dark mode, serif headings, a numbered page list with search, a "Start here"
  line above each page, previous and next links, and a page with every page, to
  print. The pages are in that site's order too (Updates before Settings),
  with its short sidebar labels and a description and label at the top of each
  page, and a Development Progress page tells how lyona got here, laid out like
  that site's. The colours come from the Tokyo Night and Tokyo Night Day palettes in
  `themes.toml` (`make docs-palette` writes them; `make check-docs` fails when
  they are out of date or below WCAG AA contrast). Page addresses
  (`install.html`) are unchanged. Building the site needs Node.js:
  `npm --prefix docs ci && npm --prefix docs run build`. The pages now also cover
  how the nine tags are shared between monitors and the laptop lid behaviour.
- Multi-monitor: when the 9 workspaces don't split evenly, the leftover ones
  now go to the main monitor first, so it never has fewer than another
  monitor. 2 monitors are now 1-5 / 6-9 (was 1-4 / 5-9), and 4 monitors
  1-3 / 4-5 / 6-7 / 8-9; 1 and 3 monitors are unchanged. dwm, the bar and the
  overview agree (#550). dwm publishes each monitor's tags in
  `_DWM_MONITOR_TAGMASKS`, and the bar and the overview show those instead of
  working the split out again. Until you log out after updating, the old
  `dwm` still runs without it, so the shell keeps the rule as its fallback
  (#583).
- One list of terminals, `scripts/lyona-terminals.sh`: which ones lyona knows,
  in what order, and how each runs a command, names its window and sets its
  title. `dwm-terminal`, the update terminal, `check-deps.sh`,
  `dwm-diagnostics`, Settings > Defaults and `install.sh` read it, instead of
  each keeping its own copy, and a test fails when a script lists terminals of
  its own (#583). `check-deps.sh`, `dwm-diagnostics` and Settings > Defaults
  check them in that order, so xterm now comes before warp-terminal, as it
  already did in `dwm-terminal`.
- The terminal is now chosen for the GPU, and the Rust tools are gone (#552).
  `Super`+`X` opens `dwm-terminal`, which opens Ghostty when the GPU has
  OpenGL 4.3, kitty with OpenGL 3.3, and xfce4-terminal otherwise (it draws
  on the CPU: the Raspberry Pi 4, old GPUs, virtual machines). It reads the
  OpenGL version once with `glxinfo -B` and reads it again after a GPU,
  driver, kernel or Mesa change; a software renderer counts as none.
  `DWM_TERMINAL_GL=3.3` tries a tier, and naming a terminal in
  `hotkeys.toml` (or Settings > Defaults) or `DWM_TERMINAL` still wins. All
  three are installed, with `mesa-utils`; Arch Linux ARM has no Ghostty, so
  there the choice starts at kitty. The Appearance theme now colours Ghostty
  (`~/.config/ghostty/active-theme.ghostty`), kitty and xfce4-terminal.
  Settings' **Change my password** opens `passwd` in the same terminal
  `Super`+`X` opens (`dwm-terminal -e passwd`), not one it chose itself.
- tmux replaces Herdr as the optional terminal workspace: `DWM_TMUX=1` opens
  it in every plain terminal, with Lyona's tmux configuration unless you have
  your own. `DWM_HERDR=1` still works, with a warning, in the 2026.12 releases
  only; `install.sh --install-herdr`, `--skip-herdr` and `DWM_INSTALL_HERDR`
  are accepted and do nothing. Herdr's detection of coding agents has no tmux
  equivalent and is gone.
- The mybash shell configuration uses git's own `git-prompt.sh` for the
  prompt instead of Starship, `z` instead of zoxide (`z`, and `zi` or
  `Ctrl`+`F` to pick with fzf), and `highlight` instead of bat (`hl FILE`).
  The prompt shows the folder, the git branch and its state, and the last
  command's status when it failed.

- dwm keeps a client's fullscreen mode as one value with one table of moves
  (`fullscreen.h`, checked pair by pair by `make check-fullscreen-state`)
  instead of three flags, and what belongs to a window (its class, instance,
  rule state, fullscreen mode, icon) in one value that swallowing swaps as a
  whole (#533).
- Per-event costs (#532):
  - Saving clipboard history sizes each entry once and stringifies the
    history once, instead of again for every entry dropped, and waits a second
    after the last change, so a burst of copies is one write.
  - The panel's window title scrolls once for a new window, and at most every
    30 seconds for a title that keeps changing in the same one.
  - Opening Settings reads only the fingerprint PAM state once a reader has
    been found (`dwm-settings-fingerprint status --uses`), instead of starting
    fprintd and probing the reader every time.
- Shared code (#531):
  - `dwm-layout-settings`, `dwm-clipboard-history`, `dwm-panel-settings`,
    `dwm-accessibility-settings` and `dwm-blank-watch` take the shared
    `preview_lock` (owner and hard-link checks, a time limit) instead of a
    `flock` of their own, and `dwm-accessibility-settings` the shared atomic
    exchange probe, which now also checks that the two files really swapped;
    `make check-shell-contracts` holds every helper marked
    `# lyona-settings-writer:` to the shared primitives.
  - The clipboard source runs through `WatchedProcess` (raw chunks, never
    restarted), as the other resident watchers do.
  - The xvfb tests that run the shell with a stub helper share one fixture,
    `tests/fixtures/shell-stub.py`, in place of seven copies.
- A rollback says which fingerprint uses are still on, before it asks and in
  the Settings note: a release before 2026.11.0-beta.2 has no Settings >
  Fingerprint to turn them off (#523). `docs/FINGERPRINT.md` has an "After a
  rollback" section with the manual steps.
- With the polkit fingerprint use on, its detail says when
  `/etc/pam.d/polkit-1`, which shadows polkit's own `/usr/lib/pam.d/polkit-1`,
  differs from it apart from Lyona's lines (#524).
- The `sudo` fingerprint switch says that any program can ask sudo for a
  finger (#525).

- The Layout section's processes moved into `LayoutSettingsModel.qml`, owned
  by `SettingsModel`, as the models-only rule asks; the pane only binds
  (#530). It says "Reading the layout settings..." until dwm's first line,
  instead of briefly saying dwm had published nothing.
- The layout limits (master size 5-95, count 0-20, gap 0-64) are checked by
  `make check-layout-settings` to agree across `config.c`,
  `dwm-layout-settings` and the Settings sliders (#530).

### Removed

- Alacritty, Starship, zoxide, bat and arch-audit are no longer installed, and
  the installer no longer downloads Herdr (#552). arch-audit was installed
  and never used.
- Topgrade is no longer installed: `lyona-upgrade-all` replaced it (#569).
  The installer, the install image and the Raspberry Pi image no longer build
  `topgrade-bin`, and `install-topgrade` is gone. `--skip-topgrade` and
  `DWM_INSTALL_TOPGRADE` are accepted, and do nothing, until the next
  release.

### Fixed

- An install built without lyona-upgrade-all's headers (`tomlplusplus`,
  `cli11`) removes an earlier release's `lyona-upgrade-all` and its man page,
  and says how to get it back, instead of leaving a copy that no longer
  matches the install; the live-install check reports one left behind. An
  update backs it up first, so a rollback puts it back (#580).
- `lyona-upgrade-all` says why a step's check failed: the tool's error line
  from its standard error, which it threw away ("gh extension list exited
  with 4: To get started with GitHub CLI, please run: gh auth login"). The
  failure prints under the step's own heading, not the previous step's, and
  a dry run says "check failed", since it runs only checks. `--list-steps`
  says what each available step updates, instead of the phase it was written
  in: `NAME`, `available`, `planned` or `left-out`, then its title or why it
  is left out (#582).
- The update terminal Settings > System opens floats with Alacritty too, for
  anyone who installs it themselves; #552 had dropped its window class
  (#582).
- `lyona-update rollback` puts back a command the rolled-back update removed
  because its release retired it (such as `install-topgrade`). The backup
  before an update held only the commands the new release installs. This
  applies to updates from this release on (#569).
- `lyona-update` no longer fails its check after installing when the shell
  exports compiler settings (`CFLAGS`, `CXXFLAGS`, `CC`, `CXX`, ...). Its own
  build used them and the privileged build did not, so the two builds of dwm
  and the other programs differed; both now use the Makefile's own. This
  applies to updates made by this release on: the first update from
  2026.11.0-beta.2 is still checked by beta.2's code (#569).
- An update removes the `install-herdr` command an earlier release installed;
  it stayed behind after Herdr was dropped (#552).
- Settings > System: **Install updates** works with the CachyOS repositories.
  PackageKit read `Architecture = auto` as `x86_64` alone, so it refused every
  package from a CachyOS `-v3`/`-v4` repository and Settings said "package
  processing failed". lyona now gives PackageKit the architectures pacman uses
  (`x86_64_v4` included on a CPU with AVX-512), each time PackageKit starts,
  through a new `lyona-cachyos sync-packagekit` command. A written-out
  `Architecture` list in `pacman.conf`, or in a file its `[options]` include,
  which PackageKit also put whole into the repositories' addresses, works too.
  Where PackageKit still refuses a package's architecture, Settings says so
  and points at **Update packages** (#541).
- Settings > System: **Manage printers** becomes up to date. Reading the
  printer status made systemd load the idle CUPS units, which the printer
  monitor took for a change, so Settings kept rereading ("changed during the
  settling read") or gave up ("live printer monitoring is unavailable"). The
  printer and firewall reads no longer load units (#548).
- Settings > System: a status refresh no longer scrolls the pane back to the
  last button used. The view follows focus only until you scroll; Tab, a
  prompt taking focus, or a card you open follow again (#546).
- Settings > System: the locale's overrides line is labeled ("Overrides:
  none") in the status and in the change preview, instead of a bare "none"
  (#545).
- `make check-shell` passes again with shellcheck 0.12.0. The 95 `grep -q`
  checks at the end of a pipe now read all of their input, so the command
  before them can't be cut off and make a match look like a failure under
  `pipefail`; that race was real in the root helpers' trust checks and the
  NVIDIA suspend check, not only in tests. The clipboard observer launch is
  restructured so its "not installed" error is reachable (#554).

- Fullscreen in dwm (#533):
  - A window made really fullscreen by a rule while in fake fullscreen
    (Super+Shift+Y) dropped to fake fullscreen when it asked for fullscreen
    again, but kept the monitor's size and lost the tile it came from; a
    later fullscreen of that window then did not cover the monitor. The
    request now changes nothing.
  - The geometry a fullscreen window goes back to is kept when it enters
    fullscreen, so the window resizing itself while fullscreen, or a late
    rule switching it between real and windowed fullscreen, no longer leaves
    it at the monitor's size when it leaves.
  - A tiled window leaving fullscreen is arranged back into the tiling;
    windows tiled while it was fullscreen no longer overlap it.
  - A window sent to another monitor while fullscreen stays on that monitor
    when it leaves fullscreen, instead of going back to where it was on the
    first.
  - Super+J/K no longer moves focus out of real fullscreen entered from fake
    fullscreen; every fullscreen that covers the monitor blocks it, as real
    and windowed fullscreen already did.
  - A swallowed window has its own fullscreen mode: with the terminal in fake
    fullscreen, the window it swallows is no longer stuck in fake fullscreen
    when it asks for fullscreen, and when it closes the terminal gets its own
    mode back instead of losing it.
- Small fixes from the beta.2 review (#529):
  - Settings > Appearance > Layout: a slider step made while a save was
    running was dropped and the slider snapped back; it is now sent when the
    save ends.
  - With title bars on, a floating window as tall as the work area was moved
    below the strip without being shortened, so its bottom edge went off the
    screen; it is now shortened to fit.
  - The hidden Wi-Fi prompt's Cancel works while joining: it closes the
    prompt at once, and the helper removes the profile it was adding.
  - Settings > Fingerprint says "Not changed: the password prompt was
    cancelled" when the password dialog is dismissed, instead of a failure,
    and names what a change did ("sudo now accepts a finger").
  - The login no longer logs `jq: parse error` to `~/.xsession-errors` when no
    Quickshell is running yet.
  - Clipboard history: copying an entry back no longer saves the history
    twice; the hidden window no longer rebuilds its rows at every copy, and a
    row lays out at most 512 characters; loading saved history stops at 50
    entries; **Clear all** asks for a second click.
  - Clipboard History is in the command menu, and an update says when it could
    not give it `Super`+`V`.
  - Settings > Input hides the layout switch key and LED presets for a
    keyboard with one layout, and says to add a second.
  - The autorandr hooks do nothing when run as root.
  - `docs/SHELL-STATE-PROTOCOL.md` states when a change to dwm is a request
    property and when a value in a TOML file.

- Saving one value in Settings > Appearance > Layout reset every unsaved
  Super+H/L and Super+I/D change, on every tag of every monitor (#515). A
  `layout.toml` reload now applies only the values whose saved setting
  changed; an entry removed still goes back to the default, and a monitor
  that is new or changed its index still starts from the file.
- Clipboard history: after the source failed, the status said "Turn capture on
  to retry" while the Capture switch still showed on, so the click turned
  capture off and deleted the saved history (#516). The switch now shows off
  while the source has failed, and one click retries. The window also says
  that turning capture off deletes the saved file.
- Settings > Fingerprint left the list when no reader was found, even with a
  use still on, so there was no way to turn it off (#522). It now stays listed
  while any use is on or set up outside Lyona, and shows only the uses, with a
  note that no reader was found.
- After an update or a rollback that replaces dwm, Settings said only "Update
  complete" (or "Rollback complete") and closed after 20 seconds; the logout it
  needs was printed only in a terminal (#521). The status note now says "Log
  out and back in to finish", and a success with a note stays until dismissed.
- A rollback lost the panel's widget choices when the older release could not
  read the newer file: beta.1 rejects beta.2's `panel-widgets.conf` (protocol
  1.1), and its first panel change replaced it (#520). Updates made by this
  release on keep `~/.config/lyona/panel-widgets.conf` with their backup, and
  a rollback puts it back. Backups made before this, including the one the
  first update from beta.2 takes with beta.2's code, have no copy, so the beta.2 to beta.1 caveat
  stays, now described accurately in the beta.2 release notes.
- `make check-shell-contracts` stopped checking the documents
  `.github/AGENTS.md` cites when the file moved from the repository root, and
  passed anyway (#518). Its sources are now listed by their real paths, and a
  missing one fails the check. `CONTRIBUTING.md`, the repository map and a
  SPEC link point to the new place.

### Documentation

- Updates on aarch64 (ARM5-02, #490,
  `docs/evidence/arm5-02-updates-on-aarch64.md`): `lyona-update` check, apply,
  rollback and apply again, from `2026.11.0-beta.1` to `2026.11.0-beta.2`,
  passed on the generic image (on a Dell XPS 13 9345, not a VM) and on a
  Raspberry Pi 4, with Topgrade (`pacman -Syu` and the AUR) against Arch Linux
  ARM's repositories, and the Settings > System updates pane's check. Each rollback
  and apply needed a logout, not a reboot. Not tested: a VM, an install from
  the Settings pane, and the `panel-widgets.conf` 1.1 rollback caveat. SPEC
  section 4, the ARM sprint plan, `ARM64.md` and the ARM5-03 contract now say
  so, and the evidence notes that the Pi's rollback ran during a package
  upgrade (#519).
- The Tile/Floating/Monocle choice in Settings > Appearance > Layout applies
  live and is not saved; the pane, `docs/src/settings.md`, the beta.2 entry
  and its release notes said it was (#517).
- `docs/FINGERPRINT.md` names the security trade-offs: fingerprint for `sudo`
  (CVE-2024-37408, disputed), polkit covering Lyona's own administrator
  actions, no faillock lockout, and match-on-chip readers (#525).
- `docs/CLIPBOARD-PRIVACY.md`: copies made by `pass -c` and `gopass` through
  `xclip`/`xsel` are probably kept, and saved history is plain text that home
  backups pick up (#526).
- beta.2 documentation gaps (#527): the Super+V migration's second condition
  and the manual line; the autorandr hook does not log; an update adds the
  shell's own window rules (the clipboard window too) and changes none of
  yours; `dwm.1` lists `layout.toml` and title bars; Fingerprint and Clipboard
  history sections in the user guide, and an in-book link that went outside
  it; `install.sh --help` on `--with-fingerprint`'s profiles; release-note
  wording for fingerprint uses; Layout and Fingerprint rows in
  `docs/SETTINGS-CAPABILITIES.md`; troubleshooting for a black screen after an
  idle blank, features missing until a logout, and no panel after logging in
  during an upgrade.

### Upgrading to 2026.12

- `lyona-update` (and `install.sh`) moves `terminal = "alacritty"` in
  `~/.config/lyona/hotkeys.toml` to `terminal = "dwm-terminal"`, and Thunar's
  **Open Terminal Here** from Alacritty to `dwm-terminal`, each only while it
  is still the shipped default, keeping the previous file as `.bak.DATE`. A
  terminal you chose yourself stays: to keep Alacritty, set
  `terminal = "alacritty"` again after the update (Settings > Defaults no
  longer lists it). The update also adds the swallowing rules for Ghostty and
  xfce4-terminal to `~/.config/lyona/window-rules.toml`, unless it has a rule
  for their class already.
- Install the new packages yourself: no update installs them.
  `sudo pacman -S --needed ghostty kitty xfce4-terminal mesa-utils tmux tomlplusplus cli11`
  (leave out `ghostty` on aarch64). The first update from 2026.11.0-beta.2 is
  checked by beta.2's `lyona-update`, which does not look for them, so it does
  not name them; later updates do. Until the terminals are installed,
  `Super`+`X` opens another terminal that is, Alacritty included.
- Clipboard history's **Skip xclip** is on after the update, also with
  capture already on: the settings file from beta.2 has no `skip_xclip` line,
  and only `skip_xclip=off` turns it off. Turn it off in the clipboard window
  to keep copies made through `xclip` and `xsel` (#581).
- Packages are never removed for you. Alacritty, Starship, zoxide, bat and
  arch-audit stay installed until you remove them; if nothing else of yours
  uses them: `sudo pacman -Rns alacritty starship zoxide bat arch-audit`.
  `~/.config/alacritty` is left as it was.
- The new prompt comes with the new mybash, which `lyona-update` does not
  install: run `install-mybash` (or `install.sh`), then open a new shell. It
  installs `z` and `highlight`, and removes the `~/.config/starship.toml` and
  `~/.local/bin/starship-theme` links, only when they point into the mybash
  checkout and their files are gone (a checkout it leaves as it is, because
  you edited it, keeps them). Remove Starship, zoxide and bat after that, not
  before: the old `.bashrc` uses them. A `.bashrc` of your own that runs
  `starship init` or `zoxide init` needs those lines removed too.
- Herdr, if you installed it, is left in `~/.local/bin/herdr`; the installer
  says so. Replace `DWM_HERDR=1` with `DWM_TMUX=1` where you set it.
- A terminal that does not start, or draws badly, after the update: see
  Troubleshooting, "Terminal Won't Open".
- `lyona-upgrade-all` is built from source with the rest of Lyona, and needs
  two header packages: `sudo pacman -S --needed tomlplusplus cli11`. An update
  without them still installs everything else and leaves `lyona-upgrade-all`
  out (from this release on it also says they are missing); the next update
  after you install them builds it. It adds about 30 seconds to an update on a 12-core machine,
  more on a slower one: an update builds a release twice, once to check it and
  once as root to install it (#569).
- A `topgrade-bin` an earlier install put on the system stays, as your own
  package, and `yay` keeps updating it; remove it with
  `sudo pacman -Rns topgrade-bin` if you no longer want it. `install-topgrade`
  is removed; rolling back to an earlier 2026.11 release does not put it back,
  because that update's backup is taken by the earlier release's helper.
  `~/.config/topgrade.toml` is never changed: the first
  `lyona-upgrade-all` run in a terminal offers to import it. If it has a
  `[commands]` entry that runs `lyona-update`, delete it from
  `~/.config/lyona/upgrade-all.toml` after the import: the `lyona` step does
  the same.

## [2026.11.0-beta.2] - 2026-11-15

Tenth beta of the Arch Linux line, and the second for aarch64, so the first
that an aarch64 install can update to. It adds fingerprint authentication
(#483), clipboard history on Super+V (#469), title bars on floating windows
(#496), a Layout section in Settings > Appearance (#479), a keyboard layout
pill and switch key (#470, #473), hidden Wi-Fi networks (#471) and new window
rule keys (#477, #497). It fixes black screens after an idle blank or a
monitor power cycle (#416) and a wallpaper Settings could miss (#444). See
`docs/RELEASE-NOTES-2026.11.0-beta.2.md`.

### Added

- Fingerprint authentication (#483, `docs/FINGERPRINT.md`): Settings >
  Fingerprint, listed only when fprintd finds a reader.
  - Enroll and delete fingers.
  - Turn a finger on, one use at a time, for the login and lock screen,
    administrator prompts (polkit) or `sudo`.
  - Each use adds one `sufficient` line to its PAM file, so the password always
    works. Turning it off restores the file byte for byte.
  - A line added by hand is shown as set up outside Lyona, and removed only
    when asked.
  - The login switch warns that a finger does not unlock the keyring.
  - `install.sh --with-fingerprint` installs fprintd; it is never installed
    otherwise.

- Clipboard history (#469, upstream dwm-titus #389 and #411): **Super+V** opens
  a searchable list of what you copied. Enter copies an entry back, Ctrl+D
  deletes one, and **Clear all** deletes everything.
  - **Capture** is off until you turn it on in the window. **Save** to disk is
    a second opt-in. The window says before you turn capture on that a
    password copied by a browser extension or from a terminal can still be
    kept.
  - Copies are filtered by the new `dwm-clipboard-observer`, in
    `PREFIX/lib/lyona`, before any text is read. It finds the copying process
    through the X server, never a window property, and refuses identifiable
    password managers (also when run by an interpreter or as a parent) and
    copies marked secret. It reads at most 64 KiB of valid UTF-8, and polls
    nothing. It is built on xcb-xfixes and xcb-res, which dwm and the previews
    already need.
  - The new `dwm-clipboard-history` keeps the two settings and the saved
    history. The history is a mode 0600 file under `~/.local/state/lyona/`,
    written without ever being readable by others. Turning saving or capture
    off deletes it.
  - Nothing runs while capture is off. `docs/CLIPBOARD-PRIVACY.md` has the
    policy and its limits.
  - An update adds the Super+V binding to an existing `hotkeys.toml` only when
    Super+V is not bound there already and the Super+R launcher line is still
    a shipped default (#527).
- Title bars on floating windows (#496, upstream dwm-titus #423), off by
  default. `titlebars = 1` in `themes.toml`, with `titlebar_tags` for the tags,
  puts a strip with the title above each floating window: drag it to move the
  window, click **x** to close it. dwm draws the strip itself, without
  reparenting the window and without a new library or process.
  - Tiled, fullscreen and borderless-fullscreen windows have none, nor do
    always-on-top ones, which is what keeps them off the shell's own windows.
  - The strip stays below the panel, and follows its window across monitors.
  - Saving the file turns them on and off; an invalid value keeps the last
    valid one.
  - The shipped `themes.toml` has both keys, off. Log out and back in once
    after updating.
- Settings > Input picks the keyboard layout switch key and its LED (#473,
  upstream dwm-titus #385): **Switch layout with** (Alt+Shift, Ctrl+Shift, Caps
  Lock, Shift+Caps Lock, both Shifts, Right Alt, Right Ctrl, Menu or none) and
  **Layout LED** (Caps, Scroll or Num Lock, or off). Each choice previews the
  keyboard's Modifier options with only that part changed, and says what the
  key stops doing. The Space chords are left out, since dwm's own Super+Space
  would still run.
- An update adds the rule for a shell window that is new since your
  `window-rules.toml` was made, after a backup, when no rule of yours names its
  title (`scripts/window-rules-additions`). Previously a new shell window was
  tiled in an existing file.

- Join a hidden Wi-Fi network from the panel (#471, upstream dwm-titus #379):
  **Join Hidden Network...** in the network popover asks for the name, the
  security (WPA/WPA2, WPA3 or open) and the password. The new
  `dwm-quickshell-network wifi-connect-hidden` command checks the adapter, the
  name and the password, creates a hidden NetworkManager profile and
  activates it. The password reaches it only on stdin and a mode-0600 file, as
  for scanned networks. A profile that does not connect is deleted, and the
  prompt stays open with the name and the reason. The prompt opens only once
  the network state is known, and adapter changes while it is open update what
  it says. Previously hidden networks needed `nm-connection-editor`.
- One **Check Dependencies** action in the Control Center (#500, upstream
  dwm-titus #394) replaces **Dependency Check** and **Install Missing Deps**.
  It opens `check-deps.sh --interactive` in a terminal: the report, then, when
  packages from the shared dependency map are not installed, the list and
  "Install now? [y/N]". A yes runs `sudo pacman -S --needed` there, so pacman
  shows its summary and asks too. A no installs nothing. It never refreshes or
  upgrades the system (no `-y`, no `--noconfirm`). A package database too old
  for the mirrors ends with advice to run `sudo pacman -Syu` first. It installs
  the build, X11, required runtime, desktop and font packages, and the primary
  terminal when no supported terminal is installed. A failed `pacman -T` query
  installs nothing and says so. The full installer no longer runs from here,
  not even from a checkout. System Health's **Open dependency installer** repair
  opens the same check. A Quickshell that is installed but older than 0.3.0 no
  longer offers it, since installing cannot update it: the row says to update
  the system instead.
- System Health's category tabs show warning and error counts as two badges
  (#500), filled with the warning and danger colours, with text that reads at
  4.5:1 on every preset (now in the theme contrast check). A check that could
  not run counts as a warning. The single badge they replace used the danger
  colour as text on the dark surface, which fell to 1.15:1 on catppuccin-latte.

- The panel marks the tags that have windows (#474, upstream dwm-titus #395):
  a small square in the tag's corner, in the label's colour, on every
  monitor's panel. `WorkspaceButton.qml` received this state but never drew
  it.
- Optional seconds in the panel clock (#472, upstream dwm-titus #381):
  Settings > Appearance > Panel widgets, **Show seconds in the clock**. Off by
  default; only while it is on does the clock update every second, so the
  idle cost is unchanged otherwise. Stored in `panel-widgets.conf` as the
  `clock-seconds` option (`dwm-panel-settings set clock-seconds enabled`).
- A keyboard layout pill in the panel (#470, upstream dwm-titus #383 and
  #384): with two or more layouts it names the active one (US, DE) and a click
  switches to the next; quick clicks each step once. It is an eighth panel
  widget, on by default and hidden with one layout.
  - dwm publishes the active XKB group and the group count
    (`_DWM_KEYBOARD_GROUP`) and the keymap's symbols (`_DWM_KEYBOARD_SYMBOLS`),
    from XKB group events only, and switches on `_DWM_SET_KEYBOARD_GROUP`
    (next, previous, or a group). It uses libX11's XKB, so there is no new
    dependency, and without XKB it publishes nothing.
  - `dwm-quickshell-state keyboard next|prev|GROUP` makes the request and
    waits up to 2 seconds for dwm to take it; the panel drops the waiting
    clicks when one is not taken.
  - `panel-widgets.conf` moves to protocol 1.1. A 1.0 file is read as before,
    its choices kept. A version of lyona from before this reads a 1.1 file as
    an unsupported version: it keeps the file and shows the defaults.
  - Both are in the dwm binary: log out and back in once after updating.
- Window rules can open a window fullscreen, in borderless windowed
  fullscreen, or without its size hints (#477, upstream dwm-titus #376), with
  the new `window-rules.toml` keys:
  - `fullscreen=1`: real fullscreen.
  - `fakefullscreen=1`: the window covers the monitor without
    `_NET_WM_STATE_FULLSCREEN`, and dwm holds that size against the window's
    own resize and fullscreen requests. This is not the `Super+Shift+Y` fake
    fullscreen, which keeps the window in its tile; `Super+Shift+Y` takes a
    window out of the rule's mode.
  - `ignoresizehints=1`: dwm ignores the window's size hints.

  A title published after the window opens (a game behind its launcher's
  class) is matched when it arrives. The fullscreen keys then apply once per
  window, so they never undo the user's own toggle. Only the value 1 turns a
  key on, and windows without these keys behave as before. Nothing in an
  existing rules file needs to change.
- `alwaysontop` rules apply to unmanaged overlays (#497, upstream dwm-titus
  #369). An override-redirect window that a rule names is raised above real
  fullscreen windows, without being moved or focused. Its rules are matched
  again when its class or title changes and when the rules file is saved, and
  the last match wins. The shipped rules add WFHelper's Relic Rewards toolbar
  for Warframe (`{ class="wfhelper", title="WFHelper Relic Rewards",
  alwaysontop=1 }`). An existing user file is not changed: add the rule to
  yours if you want it. Managed always-on-top windows and shell popups stack as
  before. Both changes are in the dwm binary: log out and back in once after
  updating.
- Settings > Appearance > Layout (#479, upstream dwm-titus #424): the layout,
  master area size, master window count and a gap between tiled windows, for
  the tag the selected monitor shows. The size, count and gap are saved per
  monitor and per tag (the layout applies live and is not saved, #517) in a
  fourth runtime file, `~/.config/lyona/layout.toml`, which dwm
  hot-reloads like the other three. The unprivileged `dwm-layout-settings`
  helper writes it, keeping the previous file as `layout.toml.bak`.
  - dwm publishes the selected view's values as `_DWM_LAYOUT_SETTINGS`, which
    the section watches only while it is open.
  - The gap defaults to 0, and tiling at gap 0 is unchanged to the pixel.
    Monocle, floating and fullscreen windows are not affected.
  - Hotkeys still change the master size and count live, without saving.
    Saved values apply again when `layout.toml` changes or a monitor is
    plugged back in, not on every config reload or resolution change.
  - `layout.toml` holds at most 102 entries, as many as dwm reads when each
    sets all five keys; Settings refuses to add more.
  - The shipped `layout.toml` has no entries, and an existing one is never
    replaced.
- Long window titles scroll in the panel (#499, upstream dwm-titus #393). A
  title too long for its pill scrolls across once after it changes, pauses at
  the end, then rests at its start, elided as before. A title that fits does
  not move, nothing runs while it rests, and with reduced motion it never
  moves. The scroll is `core/ScrollingTitle.qml`, checked by
  `make check-quickshell-scrolling-title-xvfb`.
- The release workflow for ARM images is done (ARM5-01, #489): the release run
  in Lyona published `v2026.11.0-beta.1` on 2026-11-13 with the x86_64 ISO,
  the generic aarch64 ISO and the Raspberry Pi image, built from the same
  commit (db24732), each checksummed in `SHA256SUMS` and signed, with the
  `architecture-x86_64` and `architecture-aarch64` markers. The aarch64 jobs
  ran on GitHub's arm64 runner (the aarch64 ISO in 9 minutes, the Pi image in
  10). This replaces the 2026.11.0-beta.1 entry's statements that the aarch64
  jobs had not run and no release had been made.
  `docs/evidence/arm5-01-release-workflow.md` records the three runs, the
  published assets and their checks, a real `lyona-update apply` to the
  release on an x86_64 desktop and on the XPS 13 9345, and fresh installs from
  the release's x86_64 ISO (QEMU/KVM, UEFI, 48/48 desktop checks) and aarch64
  ISO (XPS 13 9345). Not tested: an install of the release's Raspberry Pi
  image or of its aarch64 ISO in a virtual machine, real x86_64 hardware, a
  `cosign` check of each image (only the source archive's signature, as
  `lyona-update` checks it), and any rollback (ARM5-02, #490).

### Fixed

- Black screens after an ordinary idle blank (#416): light-locker can leave its
  blanking window up after an idle blank too, with no display change. The new
  `dwm-blank-watch` follows light-locker's `ActiveChanged` signal and runs
  `recover-locker` when blanking ends. It logs each result to the journal
  (`lyona-locker`).

- Screens that stay black after the monitors are turned off and on (#416):
  light-locker could leave its full-screen blanking windows up while
  reporting itself inactive, with nothing locked. The new autorandr hook
  `60-lyona-locker` runs `dwm-settings-power recover-locker` a few seconds after
  each layout change. It restarts light-locker only when light-locker says it
  is inactive and its windows are still shown, so a blanked or locked screen is
  never touched. It can also be run by hand.

- Settings could miss a wallpaper applied outside it (#444). A wallpaper status
  read queued behind an asset inventory read waited for that read's own retry,
  which waits for the asset watch to finish restarting, so the old wallpaper
  could stay on screen indefinitely. Each queued read is now retried on its
  own. `check-quickshell-appearance-status-queue-xvfb` reproduces the stuck
  state and failed before the fix.

- The hidden Wi-Fi prompt (#471) had no window rule, so dwm tiled it instead
  of floating it above the network popover. It has one now, and an update adds
  it, and the clipboard window's rule, to an existing `window-rules.toml`.

- Settings > Input no longer lists power, sleep and lid buttons as keyboards,
  and shows a device whose interfaces appear as several XInput devices as one
  card (#473, upstream dwm-titus #385). Parts merge when they are the same
  kind on the same USB or HID device, by port, so two identical mice stay two.
  - A change applies to every part that has the setting. When one part fails,
    the parts already changed are put back. If one of those cannot be put
    back either, the preview keeps its state, so Revert can retry.
  - Revert and the automatic rollback give each part its own previous value,
    found by its stable key, so they work after a replug too.
  - A device that is not split keeps its key, and a setting saved for one part
    before still applies to that part; a value saved for the merged card
    replaces it.
- System Health no longer reports the UEFI variable store (`efivarfs`) as a
  storage error (#475, upstream dwm-titus #401). It is left out of the
  filesystem and inode scans, and shown as one information card, "Firmware
  variable store", read separately, so a failure of either scan does not hide
  the other.

- Settings > Default Apps lists Flatpak applications (#476, upstream
  dwm-titus #414). Flatpak exports its desktop entries as symlinks, which
  Default Apps skipped. A symlinked entry file is now read, read-only, if it
  points to a regular file within the reader's size limit. Its applications
  directory still must not contain a symlink, a dangling or cyclic link hides
  no other entry, and a real `Hidden=true` entry still masks one with the same
  ID. The shared desktop-entry reader checks the size of a link's target, not
  of the link. No root helper reads these entries.
- Running-app buttons show the application's icon when its window class is
  not an icon name (#498, upstream dwm-titus #426). For example, Zed's class
  `dev.zed.Zed` showed a letter where its desktop entry names the icon `zed`.
  The panel and the window overview now fall back to the matching desktop
  entry's `Icon=`, looked up by `dwm-quickshell-launcher icons-for`. It
  matches the desktop-file id, then `StartupWMClass`, then either one ignoring
  case, then a reverse-DNS class's last part. Unlike upstream, which keeps
  Quickshell's whole desktop-entry index in memory, the shell asks only for a
  class with no themed icon, in one batch, and keeps the answer for the
  session.
- The weather widget keeps its last report when a refresh fails (#480,
  upstream dwm-titus #422). A failed refresh after a good one now keeps the
  temperature, subdued in the panel, and the popup says when it was observed
  and why it was not updated. "Unavailable" shows only when there is no
  report. Changing the location or units, or turning the widget off, drops
  the report, so one place's weather is never shown for another. There is no
  extra request or retry. `make check-quickshell-weather-retain-xvfb` covers
  success then failure, failure only, a location change, and off and on.
- The desktop smoke test no longer starts the session (#502, upstream
  dwm-titus #429). It linked the whole `scripts/` directory as dwm's
  `LYONA_DEV_SCRIPTS`, so dwm ran the real `autostart.sh`, which started
  light-locker, `xfconfd` and the other session helpers inside the test's
  Xvfb, and `autostop.sh` as it stopped. The test now links each helper
  except those two hooks and uses its own empty `XDG_CONFIG_DIRS`. It fails
  before dwm starts if a hook is exposed, here or beside dwm's binary, and it
  checks that dwm skipped `autostart.sh` and that no stand-in for
  light-locker, `xss-lock` or `xfconfd` ran. The panel, the hotkeys and the
  launch still use the real helpers.
- The input hotplug test no longer fails on a busy machine (#501, upstream
  dwm-titus #396). Its settle window was 0.15 s against a 0.12 s gap between
  the fake `add` and `change` events, and an overrun applied the settings
  twice. The window is now 0.5 s. The helper is unchanged.
- A local ISO build run with `sudo` records its commit again (#478). As root
  on a checkout the user owns, git refused to read the repository ("dubious
  ownership"), and the image's `/etc/lyona-iso-release` and the installed
  system's `/etc/lyona-release` said `LYONA_COMMIT=unknown`, with no warning.
  `scripts/build-lyona-arch-iso.sh` now trusts that checkout for the one
  `git rev-parse` call, as the Raspberry Pi builder already did.
  `tests/test-arch-iso-builder.sh` checks it with git's
  `GIT_TEST_ASSUME_DIFFERENT_OWNER`. Release images were not affected: the
  workflow marks its checkout safe.
- The aarch64 release jobs no longer fail in seconds (#493):
  `scripts/ci-release-aarch64.sh` ran `git config` before installing git. The
  tools it installs in the Arch Linux ARM container are now the
  `arch:release-host-iso` and `arch:release-host-rpi` profiles of the shared
  dependency map, checked by `tests/test-ci-release-aarch64.sh`.
- A release no longer fails at its architecture markers (#494): GitHub refuses
  an empty upload (`HTTP 400: Bad Content-Length`), so each
  `lyona-VERSION-architecture-ARCH` asset now holds its architecture's name
  instead of being empty. `lyona-update` still reads only the names.

## [2026.11.0-beta.1] - 2026-11-13

Ninth beta of the Arch Linux line, and the first for aarch64 (the ARM64
project, merged in #488). The release carries a generic aarch64 install image
(UEFI; supported on QEMU/KVM and libvirt virtual machines and the Dell XPS 13
9345, experimental on other Snapdragon X laptops and aarch64 UEFI machines)
and a Raspberry Pi image (supported on the Pi 4, experimental on the Pi 5),
and `install.sh` accepts Arch Linux ARM; `SPEC.md` section 4 has each target's
status. The interface scale follows a high-density panel (#481), Wi-Fi
profiles are no longer pinned to one access point (#484), System Health clears
a stale pacman lock (#467), and updates and rollbacks keep the shell running
and record the release's commit (#456, #457, #460, #461). See
`docs/RELEASE-NOTES-2026.11.0-beta.1.md`.

### Added

- ARM user documentation (ARM5-04): `docs/src/install.md` gains "Install on
  ARM (aarch64)", with a section each for the generic aarch64 image, Snapdragon
  X laptops and the Raspberry Pi image (which image, how to write it, the first
  boot), what is different on ARM (no CachyOS, no gaming profile, Arch Linux
  ARM's mirrors, the Pi's first-boot wizard, updates), and how to report a
  problem with the architecture and machine. `docs/src/troubleshooting.md`
  gains an ARM section with the known problems the sprints found. The bug
  report form asks for the architecture, the machine or board, and what it
  was installed from, and the kernel beside the session.

- The support contract per aarch64 target (ARM5-03): `SPEC.md` section 4 lists
  each one as supported, experimental or not supported, with its evidence and
  what it does not cover. Supported: the generic aarch64 image on QEMU/KVM and
  libvirt virtual machines and on the Dell XPS 13 9345, and the Raspberry Pi
  image on the Raspberry Pi 4. Experimental: other Snapdragon X laptops, other
  aarch64 UEFI machines, the Raspberry Pi 5, and `install.sh` on an existing
  Arch Linux ARM system. Not supported: NVIDIA GB10 and N1X, and 32-bit ARM.
  `AGENTS.md` and the README say the same. No release has carried the aarch64
  images yet, and updates from one release to the next are not yet validated
  on aarch64 (ARM5-02).

- The release workflow builds the aarch64 images too (ARM5-01, the part before
  the merge into Lyona): `build-iso.yml` builds the x86_64 ISO, then the generic
  aarch64 ISO and the Raspberry Pi image on GitHub's arm64 runner (an Arch Linux
  ARM container, through `scripts/ci-release-aarch64.sh`), signs all of them
  with the source archive, and publishes `lyona-VERSION-aarch64.iso` and
  `lyona-VERSION-rpi-aarch64.img.xz` beside the x86_64 ISO. The release is made
  only when every image built, and carries the empty assets
  `lyona-VERSION-architecture-x86_64` and `-aarch64` that `lyona-update` reads
  (#53). `scripts/lyona-release` gains `--asset` and `--architecture`.
  Checked by `tests/test-release-workflows.sh` and `tests/test-release-helper.sh`
  with stubs; the aarch64 jobs have not run on a GitHub arm64 runner, and no
  release has been made.
- A Snapdragon X laptop's installed system uses the `schedutil` CPU governor
  (ARM6 follow-up): the kernel's default here is `performance`, which holds
  every core at full clock when idle. On the XPS 13 9345, on battery with the
  display at full brightness and an idle desktop, `schedutil` drew about 2.5 W
  against about 4.9 W. The installer's Snapdragon step writes
  `/etc/tmpfiles.d/90-lyona-cpufreq.conf` (delete it to go back to the kernel
  default). One run of each governor, one machine; battery life under real use
  and a reboot with the rule were not tested.
- The generic aarch64 image validated on the Dell XPS 13 9345 (ARM6-06): it
  boots with no manual step, installs to a USB SSD, reaches LightDM and the
  desktop, and survives a `linux-aarch64` upgrade; no failed units, Wi-Fi and
  Bluetooth working, idle at 0% CPU. Documentation only; other laptops,
  external displays, EL2, suspend and resume, battery life and sound were not
  tested.
- The desktop measured on the XPS 13 9345's Adreno X1-85 (ARM6-05): Picom costs
  1 to 2% of one core under a moving-windows and video load on either XRender
  or GLX (the Automatic policy still chooses XRender there), the idle desktop is
  0% CPU, and the battery, power-profile, brightness, suspend and display
  backends read correctly. Documentation only, no code change; the GL renderer
  name, a browser or high-resolution video load, the battery cost and the
  overview with many windows were not measured.
- The Qualcomm and Atheros firmware on an installed Snapdragon X laptop (ARM6-04,
  checked on the XPS 13 9345): the installer already added `linux-firmware-qcom`
  and `linux-firmware-atheros` from the dependency map on a covered laptop only;
  the installed system's kernel log shows no missing firmware and the DSPs, GPU,
  Wi-Fi and Bluetooth firmware loaded. Documentation only, no code change.
- A Snapdragon X laptop's installed system survives a kernel upgrade (ARM6-03,
  installed on the XPS 13 9345 and rebooted to LightDM before and after a
  `linux-aarch64` upgrade): the `devicetree` line the installer
  writes into `grub.cfg` is now guarded by a file test, so a kernel that no
  longer carries the device tree boots as any machine does and not into a GRUB
  error, and a pacman hook on `linux-aarch64` warns after an upgrade when the
  file is gone. Only on a covered laptop; any other machine is unchanged.
- The experimental aarch64 medium picks a Snapdragon X laptop's device tree
  itself (ARM6-02, written but not yet tried on hardware): the builder fuses
  every Snapdragon X device tree in Arch Linux ARM's kernel package (`x1e*`,
  `x1p*`, not the `-el2` ones) into the medium's kernel with systemd-stub, which
  matches the laptop's hardware IDs at boot; a machine with no match boots as
  before. archiso 91's own step needs `stubble` and a kernel layout Arch Linux
  ARM does not have, so `scripts/lyona-mkarchiso-dtb` makes a copy of `mkarchiso`
  with that step replaced, each edit checked against the exact text it changes.
  The aarch64 build host now needs `systemd-ukify` (`docs/RELEASING.md`), and
  `make check-archiso` runs `tests/test-arch-iso-dtb.sh`.
- Snapdragon X groundwork (ARM Sprint 6), not yet used by the installer: a
  `soc-snapdragon` firmware profile in the dependency map (aarch64 only), a
  device-tree lookup for the Dell XPS 13 9345 (`scripts/lyona-snapdragon.sh`),
  and `make check-snapdragon`. No Snapdragon machine has run it yet
  (`docs/evidence/arm6-00-static-survey.md`).
- An experimental aarch64 install medium for Arch Linux ARM (ARM2-02):
  `scripts/build-lyona-arch-iso.sh --arch aarch64` builds
  `lyona-VERSION-aarch64.iso` on an aarch64 host, from archiso 91's releng
  and `archiso-aarch64/`. It boots on UEFI only (systemd-boot), with
  `linux-aarch64`, and goes straight to the same wizard as the x86_64 medium.
  It is not released or supported on any machine yet: it booted to the
  wizard in a QEMU/KVM virtual machine on GB10, and installing from it is
  ARM2-03. Its live system leaves out `reflector`, which Arch Linux ARM does
  not have. `docs/RELEASING.md` says how to build it.
- The aarch64 medium installs lyona (ARM2-03), still experimental: the same
  wizard and archinstall step, with no CachyOS or NVIDIA question, no
  `[multilib]`, and `archlinuxarm-keyring` in the new system, without which
  its first download failed with "unknown trust". The postinstall keeps
  `/boot/vmlinuz-linux` a copy of `linux-aarch64`'s `/boot/Image`, which GRUB
  boots, adds a `lyona` firmware boot entry, and puts the kernel console on
  the display (`console=tty0 plymouth.ignore-serial-consoles`): the
  firmware's serial console had taken the passphrase prompt of an encrypted
  disk off the screen. ext4 and ext4 with LUKS installed and booted to the
  greeter in a QEMU/KVM virtual machine on GB10
  (`docs/evidence/arm2-03-installer.md`); x86_64 installs as before.
- The aarch64 medium downloads from Arch Linux ARM's mirrors (ARM2-04): the
  mirror question offers those in the timezone's country, or the
  geo-balanced `mirror.archlinuxarm.org` (kept after a country's as a
  fallback), and **Choose another** lists the countries Arch Linux ARM has
  mirrors in. reflector, which ranks Arch Linux's mirrors only, is no longer
  tried there. The postinstall checks the new system has Arch Linux ARM's
  keys before its first download, and adds them again when it does not
  (`docs/evidence/arm2-04-mirrors-keyring.md`).
- A builder for an experimental Raspberry Pi image (ARM3-01):
  `scripts/build-lyona-rpi-image.sh` makes `lyona-VERSION-rpi-aarch64.img.xz`
  and its SHA-256 on an aarch64 Arch Linux ARM host. It is one image for the
  Pi 4 and the Pi 5, on the Raspberry Pi kernel (`linux-rpi`), which the Pi
  firmware boots directly. The image has lyona installed (the full profile)
  but no user, machine-id, SSH host keys, pacman keyring or package cache,
  and `--check-root` checks that.
- The Raspberry Pi image's first boot (ARM3-02), still experimental: on tty1,
  before the login screen, it grows the root partition to the card, makes
  the machine's own pacman keyring and SSH host keys, and asks the install
  medium's questions (keyboard, Wi-Fi through NetworkManager when there is no
  network, user and password, hostname, timezone). It then creates the user
  as an administrator and installs lyona's per-user part for them: the
  prompt, the user folders, the wallpapers, the image's install profile
  (full) and `make install-user`. The login
  screen comes up when it is done. An interrupted first boot starts again at
  the next one, removing the user it had created. It reached lyona's desktop
  in a KVM virtual machine on GB10, which found and fixed six faults, and on
  a Pi 4 in a first smoke boot, which found the profile not recorded
  (`docs/evidence/arm3-02-pi-first-boot.md`); the Pi 4 run of ARM3-06 is
  still to do.
  `docs/RELEASING.md` says how to build the image
  (`docs/evidence/arm3-01-pi-image-builder.md`).
- The Raspberry Pi image's boot configuration and splash (ARM3-03), still
  experimental. `config.txt` stays the kernel package's, which turns on the
  KMS display driver (`vc4-kms-v3d`; the kernel sees a display plugged in or
  out itself) and which pacman keeps across updates; it ends by including
  `/boot/lyona.txt`, lyona's settings (the headphone jack's audio, no
  firmware rainbow at power-on, and the Pi 5's PCIe connector for an NVMe
  drive), then `/boot/custom.txt`, the user's own lines, which win over
  lyona's and which lyona never changes. The boot shows the lyona Plymouth
  splash, as an installed x86_64 system does: the theme, the hook, `splash`
  on the command line, and `vc4` in the initramfs, which the build host
  (not a Pi) would otherwise leave out. The first-boot wizard waits for the
  splash to quit. Not booted on a Pi yet: whether the splash shows on its
  KMS console is ARM3-06's check, and `docs/src/troubleshooting.md` says how
  to turn it off (`docs/evidence/arm3-03-pi-boot.md`).
- System Information names the board from the device tree ("Raspberry Pi 5
  Model B Rev 1.0") and shows the processor's temperature, from the kernel's
  `cpu-thermal` zone on a Pi or `x86_pkg_temp` on Intel (ARM3-05). A machine
  without one leaves that row out: a UEFI PC has no device tree, and its
  name stays under Hardware model; an AMD processor reports no thermal zone.
  Not run on a Pi yet: that is ARM3-06 (`docs/evidence/arm3-05-pi-settings.md`).

### Changed

- The default interface scale now follows the panel instead of a fixed 96 DPI,
  so the shell is no longer tiny next to the terminal and other apps on a
  high-density screen (#481). With no saved DPI, `dwm-settings-display` computes
  sqrt(96 x the panel's own density), rounded to the nearest 25 and held to
  200; a result of 100 or less stays at 96, so an ordinary monitor is unchanged
  (a 13-inch 2560x1600 laptop gets 150, a 13-inch 1920x1200 one 125, a 24-inch
  1080p or 27-inch 1440p monitor 96); a monitor that reports no usable size
  gets a tier by its shorter side (2160 or more 150, 1440 or more 125, less 96).
  The login applies it for that session only and never writes it down, so the
  next login follows a monitor change; `dpi-reset` returns to it. A DPI saved in
  Settings, or set in your own Xresources, is untouched. Migration: a session
  with no saved DPI on a dense panel (a laptop, a 4K monitor) that ran at 96 now
  starts at 125 or more; to keep the old size, set 96 once with
  `dwm-settings-display dpi-set 96` (or in Settings). The login screen's `xft-dpi=96` is unchanged.
- The image installer gives any Snapdragon X laptop the medium boots its
  device tree, not only the Dell XPS 13 9345 (#92). The medium already picked
  the laptop's tree at boot from its hardware IDs; the install now finds the
  tree with the same board name in the new system's kernel (a new helper,
  `scripts/lyona-dtb-compatible`, reads it from each `qcom/x1e*` and
  `qcom/x1p*` tree, never an `-el2` one) and sets the laptop up as on the
  XPS: firmware, kernel arguments and the GRUB device-tree hook. It adds
  nothing when no tree matches, or more than one. The XPS keeps its fixed
  entry. Checked with stubbed device trees (`tests/test-snapdragon.sh`), and
  the helper against a Raspberry Pi 4's 28 real kernel trees; not run on any
  Snapdragon laptop but the XPS, so other laptops stay experimental.

- System Information says "Not supported" in the caption colour, not
  "Unknown" in the warning colour, for what the machine does not have
  (ARM3-05). Secure Boot on a machine that did not start through UEFI, a
  Raspberry Pi or a BIOS boot, says so. "Unknown" stays for a read that failed.
- Before anything is downloaded, the image installer waits for the medium's
  package keyring (`pacman-init.service`) and stops, with what to run, when it
  has no keys, instead of archinstall failing every package with "unknown
  trust". It also checks that the first mirror's name resolves, on both
  architectures: when it does not, it names the mirror and the name servers
  and offers **Retry**, **Continue anyway** (for a network that downloads
  through a proxy) or **Cancel**, and the postinstall checks again before its
  first download (ARM2-04). The postinstall has one step more (13; 17 on
  aarch64).
- On a Raspberry Pi 4, Picom stays off at login (#32). With the GPU's V3D 4,
  Picom made the desktop unusable: it froze with Xorg's acceleration on, and
  everything fell back to software rendering with it off. Autostart now runs
  `dwm-settings-picom session-start`, which leaves Picom off there under the
  Automatic policy. Settings > Appearance > Compositor says why, and System
  Health reports it as information rather than a warning. The
  overview shows icon-and-title cards. Choosing a backend in Settings, or
  setting `PICOM_BACKEND`, still starts it at login, and Settings can start it
  for the session. Every other GPU, the Pi 5's V3D 7 among them, is unchanged.
  Not yet checked on a Pi 4: unit tests only.
- On Arch Linux ARM, the installer offers to switch to NetworkManager
  (ARM1-06). Arch Linux ARM's root filesystem enables systemd-networkd with
  two stock DHCP files, so NetworkManager was installed but left off, and the
  panel and Settings showed no network although the machine was online. When
  that exact setup is found, an interactive install asks after its summary
  (yes by default) and switches at the next boot: NetworkManager is enabled,
  then systemd-networkd is disabled with its sockets and wait-online. If the
  disable fails, the enable is taken back. An unattended install switches only
  with the new `--switch-to-networkmanager`. Any other network manager, or a
  systemd-networkd with changed or added files, is still left alone. The
  installer prints how to switch back. The docs list Arch Linux ARM's first
  steps before the installer, including setting a locale (it ships `LANG=C`).

- The Full suite workflow runs on aarch64 too (ARM1-05, decision A-9). The
  new manual job runs the suite in an Arch Linux ARM container on a GitHub ARM
  runner. The container is built from Arch Linux ARM's own root filesystem,
  checked against its pinned signing key and published checksum. It uses the
  same package profile (resolved for aarch64), `nobody` runner and
  `scripts/run-tests` as the x86_64 job, through `scripts/ci-local.sh
  --base-image`. For the whole suite every target runs and every failure is
  listed, with one log per target. Tests of x86_64-only features (legacy
  NVIDIA, the install medium, CachyOS, the AUR fixtures) are pinned to x86_64.
  The package checks resolve the map for aarch64 against Arch Linux ARM's
  repositories. The x86_64 job gives its runner a login shell. The whole
  suite passes on aarch64 (`docs/evidence/arm1-05-aarch64-ci.md`) (#5).

- Code that assumed x86_64, checked on aarch64 (ARM1-04). System Information
  names an ARM processor, which has no `model name` in `/proc/cpuinfo`: from
  its cores' implementer and part codes ("Arm Cortex-A72" on a Raspberry Pi
  4, "Arm Cortex-X925 + Arm Cortex-A725" on GB10), else the board's name
  (device tree or SMBIOS), else the codes. NVIDIA detection finds nothing on
  a Pi or an ARM VM, without an error; Picom's automatic backend chooses
  XRender for every ARM GPU until one is measured; the GRUB theme and
  suspend already follow what the machine has. dwm and its helpers build on
  aarch64 with GCC and Clang without a warning. The x86_64 paths are unchanged
  (#4).

- The AUR pins and downloaded tools on aarch64 (ARM1-03). `yay-bin` and
  `topgrade-bin` already build there at their pins, each with its own
  checksummed aarch64 download (matched to the release files); the legacy
  NVIDIA bases stay x86_64 only. `dwm-aur.sh` checks the `.SRCINFO` for the
  machine's architecture (bash's `$HOSTTYPE`, no `uname` process) and refuses
  a base whose `arch=()` does not name it. `lyona-appimage` reads the CPU an
  AppImage was built for from its ELF header and refuses one this machine
  cannot run, saying which CPU it is for: an x86_64 AppImage on aarch64, or an
  aarch64 one on x86_64. herdr and Gear Lever already publish aarch64 builds.
  The decisions are in `docs/AUR-PACKAGES.md` (#3).

- The dependency map resolves on aarch64 to packages Arch Linux ARM has
  (ARM1-02). A `pacman -Si` survey of every profile on Arch Linux ARM
  (`docs/evidence/arm1-02-aarch64-packages.md`) found 131 of 141 packages;
  the missing ones are now x86_64 only, through one gate,
  `dwm_x86_64_only`: `deepin-gtk-theme`, `libva-intel-driver`, `shellcheck`
  and `archiso`, with the NVIDIA profiles (NVIDIA on aarch64 is ARM Sprint 4's
  own profile) and the gaming profile, as before. The x86_64 resolution is
  unchanged, and `check-arch-packages` resolves every profile for both
  architectures (#2).

- The existing-system installer accepts Arch Linux ARM (`ID=archarm`) on
  aarch64, as an experimental identity of the ARM64 project (decision A-1 in
  `docs/sprints/ARM64.md`); no ARM machine is a supported target yet. One
  helper, `is_arch_family` in `scripts/dwm-utils.sh`, decides which
  identities are accepted, and `install.sh` and the xscreensaver setup use it.
  The Settings provider and the health check count Arch Linux ARM as the Arch
  family. Arch Linux ARM on any other architecture (32-bit `armv7h`), and any
  derivative whatever its `ID_LIKE`, is still rejected before any change, and
  the rejection now names the identity and the architecture found. CachyOS
  and the gaming profile stay x86_64 only (#1).
- System Health reports a pacman lock left behind, and can remove a stale one
  (#467). A pacman killed while it holds `/var/lib/pacman/db.lck` leaves the
  lock in place, and from then on pacman, AUR helpers, Topgrade and Settings'
  updates all fail with `unable to lock database`, even after a reboot. The
  new "Package manager lock" check warns when the lock is older than the
  current boot, which nothing can hold, and says a package manager is running
  when it is newer. "Remove the stale lock" asks polkit, then the root helper
  checks again that the lock is a regular file older than this boot that no
  process holds open, and removes only that file. The check's detail also gives
  the `sudo rm` command and the `sudo pacman -Syu` to run afterwards, since the
  interrupted update may have stopped mid-transaction.
- The gaming packages include GOverlay (#466), a window for configuring the
  MangoHud overlay they already install, instead of editing
  `~/.config/MangoHud/MangoHud.conf` by hand. It is in `extra`, and like the
  rest of the gaming set it is installed only on x86_64 once `multilib` is
  approved.

### Fixed

- Connecting to Wi-Fi from the panel no longer pins the saved profile to the
  access point that was clicked (#484). The profile used to be saved with that
  access point's BSSID (`802-11-wireless.bssid`), so NetworkManager could not
  roam to another access point or the other band of the same network, and
  when that one radio stopped answering it failed with `ssid-not-found` while
  the network was in range. On a network with a password, the clicked access
  point is still tried first, for that connection only; on an open network,
  NetworkManager picks the access point. Profiles saved before this keep
  their pin; remove it with
  `nmcli connection modify NAME 802-11-wireless.bssid ""`. They are not
  changed automatically, because a pin set by hand looks the same.
- `check-window-thumb-xvfb` no longer fails now and then on a loaded machine
  with "red does not rise left to right" (Lyona-ARM #50). dwm resizes the
  test's `feh` window right after it maps; under load `feh` sometimes missed
  the resize and never redrew, so the X server kept showing the window's
  background, the test image tiled, and `dwm-window-thumb` copied that
  faithfully. The test now waits until the screen shows the stretched image,
  pressing `feh`'s reload key when it has not come within 2 s (where the screen
  cannot be read, it keeps the old fixed wait). On a wrong preview it prints
  the preview's and the screen's colour profiles to the log; run directly with
  `DWM_TEST_EVIDENCE_DIR` set, it also keeps both images there. On one CPU
  shared with busy processes the old test failed 2 of 40 runs on x86_64 and 14
  of 40 on a Raspberry Pi 4, with the 2026-10-24 numbers exactly; the new one
  passed 100 of 100 and 80 of 80, the reload needed in 5 and 32 of them.

- Settings > Input could fail a keyboard-layout preview, keep or revert with
  status 141 (#485). Reading the layout or modifier options piped
  `setxkbmap -query` into an `awk` that exited at its match; when `setxkbmap`
  was still writing, it got SIGPIPE, and `pipefail` made that the helper's
  failure. `awk` now reads to the end and keeps the first match. Seen as an
  intermittent `check-settings` failure; `tests/test-settings-input.sh` now
  has a `setxkbmap` that writes in two parts, which failed every time before
  the fix.
- The runtime check after an update or rollback counts the managed Quickshell
  shells after the tray has answered, not before. A second shell that started
  while the first was probed, the duplicate the check exists to report, went
  unseen and the check passed; it also made `tests/test-install-verify-quickshell-restart.sh`
  fail now and then on a slow machine (the Full suite's aarch64 job, 2026-11-12;
  reproduced by loading one CPU). The test's restart stand-in now registers its
  shells at once, and a new case starts a second shell during the probe.
- `lyona-update` no longer installs a release without Arch Linux ARM support on
  an aarch64 machine (#53). It always updates from Lyona's releases, but now only
  from one that lists the machine's architecture: each release carries an empty
  `lyona-VERSION-architecture-ARCH` asset for every architecture it serves, and a
  release with none (every release up to 2026.10.0-beta.7) is x86_64 only. So
  x86_64 machines see no change, and an aarch64 machine reports "No aarch64
  release has been published on the stable channel yet" until one is published
  (the same version number no longer reads as `current` against a different
  tree). A stable channel whose latest release is for another architecture
  offers the newest one that is for this machine, and the update cache is kept
  per architecture. After unpacking, an aarch64 `apply` also refuses a tree
  without Arch Linux ARM support, whatever the listing or `--file` said. Not
  yet tested on an aarch64 machine against real releases, which need the release
  workflow (ARM5-01, #18) to publish the markers.

- The aarch64 medium on a Snapdragon X laptop (ARM6-02, tried on the Dell XPS
  13 9345): it stopped at systemd's "Initial Setup" keymap prompt before the
  installer, because `machine-id` is `uninitialized` on the live image and
  nothing masked `systemd-firstboot`; the aarch64 overlay now masks it and sets
  `KEYMAP=us`. Its boot entry is now `copytoram=auto` (archiso's default,
  which copies the image to RAM only when the machine has room for it: the
  image plus 2 GiB free), because the XPS's USB drops off the bus about 40 to
  70 s in, when the ADSP comes up and the USB-C port
  is reconfigured (`usb 3-1: USB disconnect`, back 0.7 s later as a new
  device), so reading the image in place returns SquashFS I/O errors on any
  stick, USB 2 or 3, on both USB-C ports. It also gets
  `plymouth.ignore-serial-consoles` (a machine that publishes a serial console,
  such as QEMU's `virt`, got Plymouth's text-only splash on it and no splash on
  the display) and `plymouth.force-scale=1`: on the 2560x1600 panel Plymouth's HiDPI scale of 2
  put the splash logo in the bottom right corner, cut off. Plymouth also waits
  1 s, not its default 8 s, for a DRM device (`DeviceTimeout=1`) before it
  falls back to the firmware framebuffer, since the Snapdragon's `msm` device
  appears only after about 68 s. x86_64 keeps `copytoram=n`, no scale override
  and the default wait. It also gets `systemd.tpm2_wait=0`: the XPS firmware
  reports a TPM that the kernel has no device for, and systemd waited its 90 s
  device timeout for `/dev/tpm0` before the installer started. With the
  Plymouth wait shortened Plymouth did start at 10.7 s, but on the
  firmware framebuffer, which the panel does not show: the screen stayed black
  for about 60 s until `msm` bound at about 60 s (68 s earlier). Carrying
  `pmic_glink`, `pmic_glink_altmode`, `qcom_pd_mapper`, `qrtr` and `qrtr-smd` in
  the initramfs did not bring `msm` up early (new6). `msm` binds right after
  the PS883x retimer driver (`ps883x`) loads, which `pmic_glink_altmode` waits
  for, so that module is now loaded from the initramfs too: `msm` then binds at
  5.2 s instead of about 36-60 s, before the copy of the root image starts.
  `ldconfig.service` (about 6 s on the XPS, on every boot of the medium as it is
  a first boot) is masked on aarch64: the root image already carries a library
  cache built when the image is made.
  The boot stick runs at USB 2.0 speed (about 30 MB/s) until the USB-C port is
  set up, whatever the stick, so the aarch64 root image now leaves out the
  Intel, NVIDIA, AMD, Radeon and TI firmware (about 280 MB) that releng's
  `linux-firmware` pulled in; the Qualcomm, Atheros, Broadcom, MediaTek and
  Realtek firmware stays. On the XPS the tty1 login came at 52 s, not 66.6 s.
- The Raspberry Pi image builder stopped at the boot splash with "the
  image's mkinitcpio HOOKS line does not start with base udev": mkinitcpio
  42, which Arch Linux ARM now ships, starts its default `HOOKS` with
  `base systemd`. The plymouth hook now goes after `udev` or `systemd`, as
  the x86_64 postinstall already does (ARM3-03).
- On a Raspberry Pi 4 from the Pi image, Picom started at login, which #32
  turned off there: Picom gets no GL context on the Pi 4's V3D 4.2
  (`EGL_BAD_MATCH`), so its diagnostics named no GPU. With no renderer
  named, the board's device tree (`brcm,bcm2711`) now identifies the Pi 4's
  V3D 4 (ARM3-06).
- The power menu offered Suspend before logind had said whether the system
  can suspend, so on a Pi 4, which cannot, confirming it straight after
  login gave an error. Suspend is now offered once logind has answered, and
  a confirmation checks again (ARM3-06).
- Where the system cannot suspend at all (logind's `CanSuspend` is `na`, as
  on a Raspberry Pi 4), the power menu and the Power pane's session buttons
  no longer show Suspend; it also stays out of them until logind has
  answered. Suspend blocked by authorization policy is still shown, with
  the reason (ARM3-06).
- The Raspberry Pi image recorded `LYONA_COMMIT=unknown`: the builder runs
  as root on a checkout a user owns, and git refuses to read that
  ("dubious ownership"). It now reads the commit with the checkout as a
  `safe.directory` (ARM3-06).
- On a Raspberry Pi's first boot, Bluetooth kept the image's hostname,
  `archlinux`, as the adapter's name until the next boot: bluetoothd starts
  before the wizard sets the hostname. The wizard now restarts it after
  setting the hostname (ARM3-06).
- `scripts/configure-build.sh` no longer rewrites the emoji font's
  `pixelsize=14` to the interface font size (#464). Its font-size pattern
  matched the `size=` inside `pixelsize=`, so even a run with every default
  wrote a `config.h` that differed from `config.def.h`, and `make
  install-user` copied it to `~/.config/lyona/config.h` as a customised one,
  where it went stale as `config.def.h` changed. Only a `:size=` is changed
  now.
- Updates no longer build with a stale copy of `config.h` that only holds the
  `configure-build.sh` answers (#464). `make install-user` keeps such a
  `config.h` as its answers, in `~/.config/lyona/build.conf`, and
  `lyona-update` makes each release's `config.h` from that release's own
  `config.def.h` with them. That covers a refresh rate detected from the
  monitor too, which also made every install on a display other than 60 Hz
  count as customised. An existing `~/.config/lyona/config.h` that holds
  nothing but answers, as every fresh install's did, becomes `build.conf` on
  the next `make install-user` or update, and is kept as
  `config.h.bak.<time>`. A `config.h` edited in any other way is copied and
  kept as before.
- The install guide says to boot the image with Secure Boot off. The image's
  boot loader is not signed, and firmware with Secure Boot on refuses it
  ("Access Denied"), as libvirt and virt-manager's default aarch64 firmware
  did in ARM2-05; nothing said so. `docs/src/install.md` gives the
  `virt-install` option that turns it off.
- The install-medium builder checks for `rsync` before it stages anything,
  and `docs/RELEASING.md` lists it among the build host's packages. archiso
  does not depend on it, and a host without it failed late, after the
  package layer and the splash, with `rsync: command not found`. Found
  building the aarch64 medium for ARM2-05; it applies to x86_64 too.
- A system updated with `lyona-update` records the release's commit in
  `/etc/lyona-release` (#457). The Makefile took the commit from `git
  rev-parse`, which has nothing to say in an extracted release archive, so
  every update stamped `LYONA_COMMIT=unknown`, which `lyona-update check`
  and Settings -> System then showed, where an image install records the
  commit. `make release` now writes the commit the archive was made from into
  it as `.lyona-commit`, part of what the release workflow signs, and the
  Makefile reads that stamp first, then a checkout's own HEAD.
  `make release-check` fails when the archive lacks it or an install from the
  extracted archive would record anything else. Found in the
  2026.10.0-beta.7 qualification.
- `lyona-update rollback` removes the commands, helpers and polkit actions the
  release being rolled back had added (#456). The backup an update takes
  holds the files the new release replaces; a file the new release adds was
  never there to back up, and a rollback restored everything but left it, as
  the 2026.10.0-beta.7 qualification found with `install-yay` on a system
  rolled back to beta.6. The backup now also records the managed paths the
  release is about to add, and a rollback removes them after restoring,
  naming each one. A backup taken by an older helper has no such list and
  restores as before.
- The runtime check after `lyona-update apply` or `rollback`, and after
  `scripts/dev-sync-install.sh`, checks the restarted Quickshell (#460). The
  restart returns before its detached copy has stopped the old shell (#394),
  so the check could ask the old shell, which still answered, and its
  `pgrep -xc quickshell` also counted the `quickshell kill` the restart runs:
  a rollback that restored every file reported "expected one Quickshell
  process, found 2". The check now waits for the shell it restarted to exit,
  counts this session's managed instances by identity, and asks that
  instance's tray by pid.
- An update or rollback no longer crashes the running Quickshell (#461).
  Quickshell 0.3.2 crashes when a shell that has hot-reloaded its config is
  stopped, and every install replaced `~/.config/quickshell` under the running
  shell, which reloaded it, often half copied, before the restart that follows
  stopped it: Quickshell's crash dialog stayed on the desktop. The managed
  shell no longer watches its own config files, as lyona restarts it after
  every install, update and rollback; settings, theme and font changes still
  apply live. `make install-user` builds the new tree beside the live one and
  swaps it in at once (`mv --exchange`, two renames where the filesystem cannot
  exchange), as a rollback now restores it too. A shell from an older release,
  which still watches its files, is stopped before its config is replaced and
  started again after, so the first update from such a release does not crash
  it either.

- Settings' Appearance pane no longer waits for its 5-second loading cap on a
  machine without Bluetooth (ARM1-06). Settings' capability discovery ran
  `bluetoothctl show`, which waits for a Bluetooth daemon that is not running
  until its 2-second timeout. Discovery runs twice when Appearance is opened,
  so the pane always appeared at the cap. Discovery now first asks the system
  bus whether a daemon owns `org.bluez`, and reports Bluetooth unavailable at
  once when none does. In an Arch Linux ARM VM, discovery went from 3.9 s to
  1.8 s, and Appearance appears in about 2.6 s.

- `tests/measure-picom-cost.sh` names the processor on aarch64, where
  `/proc/cpuinfo` has no `model name`: it asks the same parser System
  Information uses.

- `check-herdr-install` passes again: since the architecture comes from
  `$HOSTTYPE` (#25), its plan cases set it with `DWM_MACHINE` instead of a
  `uname` stub, and an aarch64 plan case is added.

## [2026.10.0-beta.7] - 2026-10-24

Eighth beta of the Arch Linux line. Keys typed straight after Super+R reach
the launcher, and shortcuts, popups and menus keep the keyboard on a busy
machine (#389, #391, #395, #397, #411, #431, #443). The shell is no longer
restarted while it starts, and comes back after the X server dies (#394,
#448). A portrait layout no longer crashes dwm at login, display and input
previews recover from an interrupted change, and autorandr stops Picom around
its changes on AMD (#369, #371, #372, #386). Menus work without a compositor
(#384); Wi-Fi gets its regulatory database and Bluetooth is enabled (#365,
#380); an installed system boots with the Plymouth splash; a failed update
says why, and the root helper builds as its own user (#333, #334, #336,
#399); and the tests no longer touch the session they run from (#368, #404,
#408). See `docs/RELEASE-NOTES-2026.10.0-beta.7.md`.

### Added

- Systems the image installs boot with the lyona Plymouth splash, the one the
  install medium boots with, and an encrypted disk asks for its passphrase
  there instead of on the bare console: the message, then a box with a
  blinking cursor and a dot for each character typed (the splash used to add
  `***` after the message). The postinstall installs `plymouth`
  and the medium's generated theme, puts the `plymouth` hook before `encrypt`,
  and adds `splash` through `/etc/default/grub.d/90-lyona-splash.cfg`;
  `install.sh`'s GRUB theme step regenerates `grub.cfg` with it. A failure puts
  the hooks back and is listed on the closing screen. In a VM, LightDM started
  about 0.1 s later with it (8 boots each way). `docs/src/install.md` says how
  to turn it off. `install.sh` on an existing system does not add it.

### Changed

- The image installer's archinstall configuration uses archinstall 4.5's
  current forms: `disk_encryption` inside `disk_config`, `audio_config` under
  `app_config`, no `debug`, `offline` or `no_pkg_lookups` (which archinstall
  reads only as command-line flags), and `version` 4.5. Arch has shipped 4.5
  since 2026-09-29; it still read the old forms, but only as backwards
  compatibility. Installed in a VM from the `2026.10.0-beta.6` image on UEFI
  with LUKS and on legacy BIOS (`docs/evidence/arch001-archinstall-4.5.md`).
  `tests/test-arch-iso-builder.sh` fails when a deprecated key comes back.
- The record catches up with the published `2026.10.0-beta.6`, which is
  `1bfafac`: its changelog section and release notes list #317 to #328; SPEC
  and the install guide describe the base-system download as it is since
  #328 (baseline on the medium, raised afterwards); the updating guide covers
  the unprivileged `config.h` build, the downgrade prompt and what a rollback
  restores; `CONTRIBUTING.md` gives the default `/usr/local` layout; and
  `tests/test-changelog-record.sh` fails when a tagged version has no dated
  changelog section or release notes (#335).
- A portrait display layout kept from the last session is now checked from
  login to the docked panel (#387, follow-up to #376). dwm turns the screen
  while it has no bar yet; `tests/test-dwm-portrait-login-xvfb.py`
  (`make check-dwm-portrait-login-xvfb`) checks that dwm survives it (it
  fails without the #376 fix), that the panel docks across the portrait
  width, and that windows mapped before and after the panel tile the portrait
  screen below it, and again after the screen turns back and forth with the
  panel docked. Nothing needed changing: dwm no longer paints a bar of its
  own, so its drawing surface is never shown, and nothing divides by the bar
  height.
- The Makefile is the one owner of what the update's root helper needs from a
  release tree: `make all-root` builds everything that never includes
  `config.h`, `GTK_THEME_IDS` lists the palettes once (for `uninstall`, the
  legacy removal, the release manifest and the helper's backups, where the same
  awk was written four times), and SPEC section 6 freezes those names as the
  release-tree contract. `tests/test-update-root-contract.sh` runs the previous
  release's helper's reads against the current tree, and
  `tests/test-lyona-update.sh` orders the same version pairs through both rank
  functions (#337).
- `scripts/install-yay` is the one place yay is built and installed, for
  `install.sh` and the image's postinstall (`--build-only`), as
  `install-topgrade` is for Topgrade: the pinned build, the closed sudo
  timestamp and the non-interactive rules live once. The postinstall takes the
  AUR build prerequisites (`base-devel`, `git`) from the shared map's
  `aur-build` profile (#339).

### Fixed

- Settings' Picom opacity sliders read an opacity such as 57% back from
  Picom's file as 56.99999999999999, and moving the other slider wrote it to
  the file as `0.5699999999999999`. `dwm-settings-picom status` now rounds the
  percentages. Found in the #447 deep dive.
- After the X server died, from a crash or a killed Xorg, the next login had
  no panel (#448). The old Quickshell hung as it lost its X server (in Qt's
  image-cache teardown) and stayed in the dead login, which logind keeps
  `closing`, and autostart took it for the new login's shell still starting,
  as it was on the same display (`:0` again), and waited for it. Autostart
  now tells the shells apart by logind session as well as display, and
  replaces a dead login's shell; it also ends what is left of the user's own
  X11 logins that logind reports `closing`, so a dead login's helpers do not
  stay until a reboot. Reproduced and checked in a VM by killing Xorg and logging in again.
- The first time the launcher opened in a session, the first keys typed
  straight after Super+R could be lost (#443): the query was missing its
  opening letters, and they did not reach the window underneath either. dwm
  held the keys and handed them over as it focused the launcher (#391), but
  the search field only took the focus a moment later, and Qt dropped what
  came before. The search field is now the launcher's focus item from the
  start. Seen once in `check-launcher-hold-keys-xvfb` on aarch64; with the
  field's focus delayed 300 ms, every key of the first query was lost before
  the change and none after.
- Settings says so when it cannot read the theme file the way dwm does
  (#437). The Appearance provider checks `themes.toml` with its own linter,
  then reads it with `lyona-toml`, dwm's parser, so a theme dwm applies is
  listed even where the linter objects (for example a `[theme.dracula]
  trailing` header). When `lyona-toml` was missing or failed, the provider
  kept the linter's verdict without a word, and such a theme was left out.
  It now reports a `dwm-reader` finding and a partial state. A file dwm cannot
  parse either still keeps the linter's verdict.
- A wallpaper preview no longer loses its automatic rollback when it starts on
  a busy machine (#436). The preview's watchdog reads the preview's record
  without the lock while the preview replaces it to note the watchdog's pid; a
  read that met the old file just as it was replaced failed, and the watchdog
  took that for an ended preview and quit. The preview then stayed until a
  later status check noticed. The watchdog now tries such a read again. Found
  by the wallpaper test, which also waits for the watchdog where it depended on
  its timing, and says which line failed when it stops.
- A panel menu open while Picom starts or stops no longer keeps the wrong
  height (#431). The menu switches between the menu alone and a click-away
  surface over the screen below the panel. Qt sends the new width and height
  to X as two requests, and Quickshell moves the popup to its place at the
  size X last reported. When X's answer to the first request came after the
  second was sent, that move sent the old height again, last: after Picom
  stopped, a transparent strip under the menu kept catching clicks; after it
  started, the surface stopped short of the bottom of the screen. Seen in the
  panel-menus test on loaded CI runners, and here in 2 of 40 switches on two
  busy cores. The popup now asks again for a size that is still wrong once
  X's answers have settled.

- Closing Settings while it is still discovering capabilities no longer
  leaves part of the discovery running (#432). Settings stops the capability
  provider with a TERM to that one process; a probe it was waiting on, with
  its `timeout` and the subshell around it, kept running orphaned for up to
  6 s. Seen in the Settings Xvfb test on a two-core aarch64 runner, and on
  x86_64 in 16 of 40 TERMs sent during discovery. The provider now runs
  discovery in a session of its own and ends all of it when it is stopped.

- A dwm shortcut pressed just as the keyboard changes is no longer lost
  (#411). dwm grabs its keys again whenever the keymap changes, and the X
  server reports a change when the keyboard in use switches devices: the
  first key from a second keyboard, or the first `xdotool` key. dwm let go of
  every key before grabbing them again, so a key pressed in between went to
  the focused window instead: the desktop smoke test's first Super+R, now and
  then on a loaded CI runner. dwm now grabs the new keys first and lets go
  only of the ones no longer bound. `check-dwm-regrab-xvfb` changes the keymap
  200 times and fails if dwm ever lets go of Super+R.
- Closing Settings, or leaving its Displays or Input section, no longer
  sometimes leaves an idle `bash` process behind until logout (#420). The
  section's udev watcher, stopped while it was still starting, left the copy
  of itself that starts `udevadm monitor` waiting for good to open the pipe
  between them, about once in 40 starts in a test. That copy no longer waits,
  and a watcher stopped as it starts no longer leaves an empty
  `dwm-settings-*-watch.*` directory in the session's runtime directory.
- `install.sh` no longer replaces a GTK theme someone else set without a
  word. On the first install for an account, a `~/.config/gtk-3.0` or
  `gtk-4.0` `settings.ini`, or a `~/.gtkrc-2.0`, that already sets a theme,
  cursor or dark preference is kept as `FILE.bak.<time>` before lyona's theme
  is written into it, and the summary names those files. Found while
  qualifying the installer on an existing Arch system (ARCH-003): the user's
  `Adwaita-dark` was overwritten, with no copy kept and nothing said.
- The LightDM greeter shows the whole lyona logo (#414). slick-greeter draws
  it at its own size two 40px grid cells above the bottom of the screen, so
  the 512px icon was cut off at every resolution. The login monitor now gets
  `assets/logo/lyona-logo-greeter.png`, the horizontal logo at 80px tall,
  installed as `/usr/share/pixmaps/lyona-greeter-logo.png`; other monitors
  keep the icon, which they draw centred. `tests/test-lightdm-config.sh`
  fails when the login logo is taller than 80px.

- The greeter's top bar is one even shade (#414). slick-greeter paints the
  bar itself, the blurred wallpaper under a dark tint, and only the hostname,
  clock and power items took the Tokyo Night background, so the middle of the
  bar was lighter than its ends. The items are now transparent; their text
  and hover colours are unchanged.

- Opening Settings, System Health or the notification history while it is
  already open on another tag brings it forward (#413): dwm views its tag and
  focuses it. Settings stays on the page it was on, or goes to the page asked
  for (the Control Center's lyona version row asks for System), and System
  Health scans again, as opening it always did. Each used to stay out of
  sight on its old tag until it was closed and opened again, because an open
  window is already mapped. The shell asks dwm through the new
  `dwm-quickshell-state focus-shell PID TITLE`, which activates the window of
  that process with exactly that title, as the panel's running apps do. An
  open Settings or System Health also keeps its screen.
  `check-quickshell-settings-xvfb` and `check-quickshell-large-surfaces-xvfb`
  now stage `dwm-quickshell-state` too, so they no longer run the copy
  installed on the machine that runs the tests.
- Setting a fresh account's default applications no longer prints a raw
  `ln: failed to create hard link ... File exists` when a preference written
  meanwhile is kept, just before saying it was kept. `ln`'s own message now
  shows only when the defaults could not be published, after "Could not
  publish application defaults", so the reason is still given.
- `check-overview-thumbnails-xvfb` no longer fails now and then on its idle
  check. It compared the idle CPU of two different shells: the baseline
  came from the shell that had the preview helper, and the final reading
  from the shell restarted without it, whose compositor watcher (#384)
  restarts the missing helper 3 s in, inside the 3 s sample. Under load that
  one spawn cost two 10 ms ticks, 0.667 points against a 0.5 allowance. The
  test now takes the final reading on the same shell as the baseline, before
  the helper is taken away. An installed shell has the helper, so it never
  pays that cost.
- `check-desktop-smoke-xvfb` now says where a Super+R that opened no
  launcher was lost (#411): whether dwm ran the binding, whether the shell
  holds the launcher open (a new read-only `isOpen` call on the launcher
  IPC), whether a launcher window exists, and which window has the focus.
  The one failure on CI logged nothing on either side, so the cause is still
  open.
- `check-quickshell-system-management-xvfb` prepares the regional preview
  the way a user does, once the Review change... button would be enabled
  (#409): it waits for the button's own reason to clear, through a new
  read-only `systemManagementRegionalActionReason` test call, instead of
  retrying the request blindly, and reports that reason if the gate never
  opens. Nothing in the product changed: a user sees the button disabled,
  with the reason under it, while regional status refreshes.
- Tests no longer inherit the `DWM_*` and `LYONA_*` overrides of the shell
  they run from (#408). `CONTRIBUTING.md` has a developer export
  `LYONA_DEV_SCRIPTS` for the whole session, and helpers take that and the
  other overrides (`DWM_DISPLAY_KEPT_LAYOUT`, the `DWM_APPEARANCE_*_HELPER`
  programs, `DWM_APPEARANCE_DATA_DIRS`, `LYONA_AUTORANDR_PICOM_HELPER`) as
  where to read, write or run, so a test that did not set one used the
  caller's. A check goal of the Makefile, `scripts/run-tests` and
  `tests/lib.sh` now drop them all but for a short list of test knobs no
  helper reads, and `make check-session-isolation` fails if one still
  reaches a test or the three lists differ. A value given on make's command
  line still reaches the test.
- `dwm-settings-picom` and `dwm-settings-display-profiles` no longer fall
  back to the passwd home when `HOME` is unset (#406), and the display
  profiles helper no longer treats an empty or relative `XDG_CONFIG_HOME` as
  the current directory (#407). Both resolve their directories as
  `dwm-xdg.sh` does: an absolute XDG variable, else `HOME`, else a clear
  error. A helper run with a scrubbed environment used to read and write the
  real user's Picom state and autorandr profiles.
- Tests no longer reach the session's configuration, data, state and cache
  directories (#404). A session that exports `XDG_CONFIG_HOME`,
  `XDG_DATA_HOME`, `XDG_STATE_HOME` and `XDG_CACHE_HOME`, as the reporter's
  does, handed them to every test, and helpers prefer them to `HOME`, so a
  test that gave its helper a `HOME` of its own still wrote the real files:
  a run of the display tests replaced the user's kept display layout
  (`~/.local/state/lyona/display-kept.conf`) with its fixture, and a Picom
  started by a test emptied the user's Picom log, the per-session
  `~/.local/state/lyona/picom/session.log`, which the next Picom start writes
  again. A check goal of the Makefile, `scripts/run-tests` and `tests/lib.sh`
  now give a test private configuration, data, state and cache directories,
  as they give it a private runtime directory (#368), and
  `make check-session-isolation` fails if the session's still reach a test.
  A kept layout lost this way has to be set again: choose it in Settings >
  Displays, Apply changes, then Keep changes.
- `check-quickshell-panel-menus` no longer fails now and then (#396). When
  Picom stopped with a menu open, the test waited for the menu's width only,
  but the shell sets the width and the height in two steps, and under load
  the test saw the height still on its way. It now waits for the whole
  geometry and reports what it found if that never comes. It also waits for
  the panel to map instead of looking for it once, which failed when the
  shell answered before its panel was mapped.
- A panel menu no longer vanishes as it opens on a busy machine (#397). Qt
  6.12 closes every popup at once when its own activation of a popup and the
  X server's FocusIn for it arrive in the other order, and load made that
  happen. The shell's menus (ClickAwayPopup) are no longer Qt popups: they
  ask dwm for the keyboard and close on losing it themselves, as they already
  did without a compositor (#384), so Qt has no popup to close. Owners say
  whether a menu wants the keyboard with `wantsKeyboard` instead of
  `grabFocus` (the network popup's password prompt, the overview's closing
  fade).
  `tests/test-quickshell-health-xvfb.sh` now waits for each popup to be
  placed before it clicks it, where a fixed 0.1 s missed it under load.
- An update that finds desktop packages missing now says how to install them
  (#399). A missing required package stopped the update with the
  `sudo pacman -S --needed ...` command; a missing desktop package was only a
  warning in the log, with no command, and nothing installed it later. The
  warning, the notification and Settings -> System now give the command. A
  system installed from `2026.10.0-beta.6` or earlier lacks three packages
  added since (`wireless-regdb` and `iw` for Wi-Fi, #365; `xorg-xmessage` for
  the shell's start-up message, #343) and gets them with
  `sudo pacman -S --needed wireless-regdb iw xorg-xmessage`.
- Keys typed straight after Super+R now go to the app launcher, not to the
  window you were in (#391). The launcher appears 30 to 50 ms after the key
  (more on a busy machine), and what was typed before then went to the
  focused window: in a private Xvfb, 101 of 220 key presses typed with no
  pause after Super+R reached the previous window (161 of 220 under CPU
  load), and with a terminal there, an Enter would have run them. A
  hotkeys.toml binding can now say `hold_keys="WINDOW"`: dwm grabs that key
  synchronously, so from the moment it goes down the X server queues what is
  typed, and the keys are released, in order, once a window whose title,
  class or instance contains WINDOW has mapped and has the focus, or after
  one second if none does. The default Super+R has `hold_keys="dwm
  launcher"`, and the installer's hotkeys migration adds it to a Super+R line
  still as shipped. `make check-launcher-hold-keys-xvfb` types a query and
  Enter straight after Super+R and checks that nothing reaches the previous
  window, the launcher gets the whole query and the application starts. The
  launcher's IPC gains a read-only `query`.
- Closing a popup that had the keyboard now always gives it back to the
  focused window (#395). dwm returned it only for a popup whose
  `_NET_ACTIVE_WINDOW` request it had already handled; a popup that focused a
  window inside itself and closed before dwm read the request (a quick menu on
  a busy machine), or never asked, left no window with the keyboard until a
  click; so did one closed before dwm read its MapNotify. dwm now gives the
  focus back whenever a window that is not a client unmaps and the focus has
  reverted to nothing. This was the occasional "the focus did not return to
  the client after its popup closed" failure of
  `tests/test-dwm-activate-xvfb.py`, which now checks both cases with dwm
  stopped while the popup comes and goes. That test still failed now and
  then under load: events that arrived just as dwm's event loop finished a
  pass were read into Xlib's queue by the flush before dwm waited for more,
  and dwm then waited on an empty connection until some later event. It now
  handles them first, so a burst of events with nothing after it (a popup
  that opens and closes while dwm is busy) is no longer left unhandled.
- A shell that is still starting, or too busy to answer within a second, is no
  longer restarted (#394). At login, autostart restarted a running shell whose
  tray did not answer within a second, and a shell key such as Super+R pressed
  early did the same, through `restart-quickshell`, even stopping the shell
  autostart had just started: on a slow or loaded login that killed a shell
  that was nearly up, the key did nothing, and the replacement could be killed
  again by the next key. Now autostart and `lyona-shell` leave this display's
  shell running and wait for it, and the key then does what it asks; with no
  shell running, a key starts one (the Control Center helper's new
  `start-quickshell` action) and stops none. A shell that never answers is
  still restarted by Super+Shift+R; one left from another display is still
  replaced at login. `tests/test-desktop-smoke-xvfb.sh` failed now and then
  under load with "Launcher window did not open on Super+R" because of this.
- A layout change by autorandr, such as on a display hotplug, no longer risks
  crashing Xorg on AMD graphics while Picom runs (#386). Settings already
  stopped Picom around its own changes; autorandr now does too, through a
  pre/postswitch hook installed in `/etc/xdg/autorandr/`. Picom starts again
  after the change, or 30 seconds later when autorandr could not apply the
  layout; a Picom that was not running stays stopped. This covers autorandr
  only, not a plain `xrandr`; whether the crash still happens on a current
  xorg-server is for the AMD test in `docs/plans/386-amd-layout-crash.md`
  (its option E). Nothing to do: an update installs the hook and
  `make uninstall` removes it.
- New terminals no longer print Starship's "Scanning current directory timed
  out" warning now and then (#385). Its 30 ms default `scan_timeout` was too
  short on a cold disk cache or a busy system; the mybash pin moves to
  `dfe4ffd`, whose `starship.toml` sets it to 500 ms. A re-run of
  `install-mybash` (or the installer) picks it up.
- Enter in the app launcher is no longer lost when it comes before the
  application list has loaded (#389). The launcher reloads the list each time it
  opens, which takes tens of milliseconds (more on a busy machine or with many
  applications), and an Enter pressed in that time did nothing: a quick
  Super+R, query and Enter left the launcher open with the match shown. Enter
  now launches the best match as soon as the list arrives, unless the query or
  selection changed after it or the launcher was opened again.
  `tests/test-desktop-smoke-xvfb.sh` checks it
  with the list held back, and this was its occasional "Test application did
  not launch from the launcher" failure.
- Settings > Appearance no longer stops following a Picom include that was
  added while its live updates were re-arming (#389). The watcher chose which
  files to watch from one read of the configuration and reported the revision
  of a later one, so an edit landing between the two (several files written
  at once, or a slow start) could leave a newly included file unwatched behind
  a matching revision, and its edits went unseen until Settings was reopened
  (Refresh rereads once but does not watch again). The watcher now re-arms
  when the configuration moved while it was setting up.
- Settings > Appearance keeps following the Picom configuration when a
  directory it watches is removed, and Refresh restarts live updates that did
  stop (#392). A directory removed between the watcher choosing it and
  `inotifywait` watching it made the watcher fail with "use Refresh", and
  Refresh only reread the status, so live updates stayed off until Settings
  was reopened. That removal now counts as a change and the watcher re-arms
  on the nearest directory still there; a link into a missing directory is
  watched the same way, and a link loop no longer ends the watcher (Python
  before 3.13 raised for it). A directory that is there but cannot be watched
  still ends the watch, now with `inotifywait`'s reason, and Refresh starts
  it again; it is still not retried on its own (#279). The watcher also no
  longer hangs, left running, when Settings closes just as it starts waiting
  for `inotifywait`: its SIGTERM handler raised `SystemExit`, which could land
  as `subprocess` took its waitpid lock and leave the lock held.
  A `XDG_CONFIG_HOME` that is itself a link, retargeted, is now seen too: the
  directory holding the link is watched, not only the one it points at.
  So is an include that was already broken when the watcher first saw it
  (#400): it watched only the files of a configuration it could read, and
  fixing that include went unseen until Refresh.
- Bluetooth is no longer inactive after a reboot (#380). `bluez` was
  installed with the desktop but nothing enabled `bluetooth.service`, so the
  panel and Settings showed no adapter until it was started by hand. The
  image install now enables it on the new system, and `install.sh`
  (recommended and full) enables and starts it when the unit is installed,
  leaving a masked or missing one alone; its summary says which.
- Settings > Appearance > Toolkit now looks for GTK, icon and cursor themes
  where the theme applier does: under `XDG_DATA_HOME` and every
  `XDG_DATA_DIRS` entry (or `DWM_APPEARANCE_DATA_DIRS`), then `~/.themes` or
  `~/.icons` (#383). It searched four fixed directories, so with a non-default
  `XDG_DATA_DIRS` (a Flatpak export, `/opt/share`) a theme the applier would
  use was never offered, and one from a directory left out was offered and
  then fell back to Adwaita when applied. Both now share the resolver's
  `lyona_theme_dirs` and the new `lyona_icon_dirs`.
- Shell menus no longer black out the screen when no compositor runs (#384):
  Picom stopped, or a Raspberry Pi 4, where it cannot run. Each menu covered
  the screen below the panel with a transparent window, which only a
  compositor shows as see-through. Without one, the menu's window is now the
  menu alone, and a click outside it still closes it: dwm hands the keyboard
  back on a click on the desktop or on the selected window, as it already did
  for any other window, and a menu closes when it loses the keyboard. That
  click also reaches what was clicked. With Picom nothing changes, and Picom
  starting or stopping while a menu is open switches it over at once
  (`dwm-window-thumb watch-compositor`, which needs libxcb's XFixes, part of
  `libxcb`). The overview no longer fades in or out without a compositor,
  where a part-transparent window draws dark. A menu that closed by losing
  the keyboard also tells its owner now, so opening it again takes one click.
- A display or input preview that died while applying its change, after
  recording its session but before starting the automatic rollback, no longer
  stays "active" for good on the same X server. Once older than any preview
  timeout it is reported as a failed rollback, so Keep and Revert work. The
  input preview got this in #371's review; display previews now match.
- dwm no longer crashes at login when the display layout kept from Settings >
  Displays rotates a screen to portrait (#371). The kept layout is applied
  early in the session, before the panel has docked, while dwm's bar height
  is still 0, and resizing its drawing surface asked X for an empty pixmap,
  which X refuses and dwm treats as fatal: every login ended at once. A layout
  of the same size (inverted) was not affected.
- Settings > Input no longer gets stuck on an interrupted preview (#371), as
  Settings > Displays no longer does (#369). An input preview left behind when
  the session ended mid-preview, or by a Keep or Revert that was killed, is
  now dropped without applying anything if its X session is gone, reported as
  a failed rollback (with Keep and Revert working) if only its automatic
  rollback stopped, and a leftover lock no longer blocks the next Keep or
  Revert. `dwm-settings-input` reports a dropped preview as `result stale`.
- Rotating the screen Settings is on to portrait keeps the display preview's
  **Keep changes** and **Revert** on screen (#372). Settings kept its old width
  after the rotation, so on a single rotated screen the buttons were
  off-screen and the countdown always reverted. Settings now follows its
  screen's size, and dwm re-centers a floating window resized past the screen
  edge in the area below the panel, where it first places it, instead of half
  under the panel. A Keep, Revert or Discard clicked while Settings is busy
  is no longer dropped, and closing Settings while a display preview cannot be
  restored leaves the preview in place with one notification saying so.
- `docs/src/install.md` lists every `dwm-settings-display` and
  `dwm-settings-input` action, with the arguments their usage text gives, and a
  test keeps the two in step (#373).
- Settings > Displays no longer gets stuck asking "Keep these display
  settings?" after an interrupted change (#369). If the session ended during a
  preview (Xorg crashed rotating an output), Settings now drops the preview the
  next time it checks, without applying anything, instead of asking forever,
  and a Keep or Revert that was killed no longer locks out the next one. When
  the previous layout cannot be restored, because its automatic rollback
  stopped or it names a display that is no longer connected (as after a change
  of X driver renames the outputs), the prompt says why and offers **Keep
  current** (also used at the next login) or **Discard** (this session only).
  A preview already stuck this way is dropped the next time Settings >
  Displays opens, once it is ten minutes old; nothing needs doing.
  `dwm-settings-display` has a new `discard TOKEN` action and reports a
  dropped preview as `result stale`.
- Running lyona's tests inside a desktop session no longer makes the whole
  desktop flash or changes its theme (#368). The tests inherited the session's
  display, D-Bus and GSettings: theme tests reloaded the live Picom, which
  redraws every screen, and wrote the user's GTK theme (a run left it on a
  test theme), and the update test reached the installed root helper through
  polkit. A check goal of the Makefile, `scripts/run-tests` and a test run on
  its own now drop the session's display and bus, keep GSettings in memory,
  use a private runtime directory and find no installed root helper
  (`LYONA_NO_TRUSTED_HELPERS`). Tests that need X start their own Xvfb, as
  before. `make check-session-isolation` fails if a test reaches the session
  again. A machine where the suite ran in a session may still have a test GTK
  theme: apply your theme again from Settings > Appearance.
- Wi-Fi on an installed system connects quickly on boot and resume, including
  on 5 GHz (#365). The `network` packages now include `wireless-regdb`, the
  kernel's regulatory database, and `iw`. Without the database every boot
  logged `failed to load regulatory.db` and Wi-Fi stayed on the world domain,
  where 5 GHz is passive only and the access point's country is ignored, so
  each connection first timed out on 5 GHz. The live medium had the database,
  so the installer never showed the problem. The image installer also sets the
  Wi-Fi country from the timezone (shown on its summary) in
  `/etc/modprobe.d/lyona-regdom.conf`, and sets none for a zone with no
  country such as `UTC`. On an existing system `install.sh` does not set the
  country; on a machine with Wi-Fi and no country it says how to set one in
  `/etc/conf.d/wireless-regdom`. Troubleshooting covers chips that stay
  unreliable on 5 GHz, such as the Broadcom BCM43224 in older MacBooks.
- A fresh install no longer starts with System Health warnings for things that
  are not wrong. Autorandr's own login entry ran `autorandr --change --default
  default` and failed until a profile named `default` existed; the installer
  now hides it from dwm sessions, and the session runs `autorandr --change`
  itself, falling back to `default` only when that profile exists. The DNS
  check reads `/etc/resolv.conf` when systemd-resolved is not running, as on
  a NetworkManager install, instead of warning that no resolver is reported.
  A nearly full USB or other hotplug drive, such as an install stick's EFI
  partition, is shown as information rather than a warning. The uptime card
  names the host without `hostname(1)`, which Arch does not install.
- Clicking a running app's icon in the panel switches to its workspace and
  focuses it without moving the mouse pointer to the middle of the window; the
  pointer stays on the panel. This holds for a window on another workspace,
  which the panel reaches through a workspace switch first, and for the
  panel's workspace buttons. Tag and monitor keys and the window overview
  still move the pointer to the window, as before.
- Steam's menu bar menus (Steam, View, Friends, Games, Help) stay open. Steam
  focuses a window inside each menu and also asks for the focus with
  `_NET_ACTIVE_WINDOW`; dwm answered by focusing the menu itself, which took
  the keyboard off Steam's inner window, and Steam closed the menu at once.
  dwm now leaves the focus where it is when it is already inside the popup
  (#318), including when Steam's own focus change reaches dwm before the
  request, which dwm had taken for the popup grabbing the keyboard by itself.
- Right-clicking a tray icon, such as Steam's, opens its menu again, drawn in
  the panel's own popup style; a submenu opens in place with Back to return,
  and Escape closes it. The menu used to need Quickshell's QApplication mode,
  which the shell does not run in, so the click opened nothing.
- An app with a window open no longer shows twice on the panel: its tray icon
  is hidden while its running-app button is there, and comes back when the
  window closes to the tray (Steam, among others).
- System Health opens again after being closed from outside, as with dwm's
  kill-window key. The window hid while its model still read open, so every
  later open changed nothing until Quickshell restarted.
- XDG autostart applications come back after a session that ended without
  logging out, such as an Xorg crash. The user's graphical-session targets
  stayed active, so the next login started nothing and an applet that died
  with the old X server, such as Blueman, stayed failed and showed in System
  Health. Login now ends targets left by another login when no other graphical
  login of the user is active, through `dwm-session.sh`, which autostop.sh now
  shares.
- Rotating a display from Settings no longer crashes the whole session on AMD
  graphics. The resize under Picom's queued page flip failed the flip, and the
  amdgpu driver (xf86-video-amdgpu 25.0) crashed Xorg while aborting it.
  Settings now stops a running Picom for each live layout change (preview,
  revert, automatic rollback) and starts it again afterwards. A layout changed
  by other tools, such as autorandr on hotplug, is not covered.
- The install medium no longer sits on its splash screen for most of a minute
  when booted from a USB stick. archiso copied the whole root image into RAM
  before boot continued, hidden behind the splash; the primary boot entries
  now pass `copytoram=n`, so the stick must stay plugged in during the
  install, as it already had to. Not yet validated on real hardware.
- A failed update says what failed. The progress popup, the notification and
  Settings > System showed "Installing V (authentication required)" for every
  failure after the password prompt, whatever had gone wrong; they now show the
  reason (a build error, a missing package, a full disk). When the system
  install itself stops part-way, which can leave two releases mixed, the update
  says so instead of "the live install is untouched", names the backup it took
  first and tells you to run `lyona-update rollback`; the root helper exits 3
  for that case, apart from a refusal (#333).
- Dismissing the password dialog cancels the update from a terminal too, where
  it used to ask for the `sudo` password next; `sudo` is asked only when polkit
  could not authorize at all (#333).
- A downgrade is called one before the password prompt. When the channel's
  release is older than the installed one, Settings > System offers **Go back
  to VERSION**, its confirmation names both versions and points at Roll back,
  and the update's progress names both too; `--allow-downgrade` is passed only
  then, never on a routine update. The downgrade prompt no longer refers to a
  terminal warning you did not see (#334).
- With the shell not running, a shell key (Super+R, the power keys) starts it
  again and then does what it was pressed for, where it showed a hint through
  the shell's own notification daemon, which was down with it, so nothing
  appeared. When the shell cannot start, the message is shown with `xmessage`
  (new in the desktop profile) and names the keys as `hotkeys.toml` binds them,
  not the defaults (#338).
- A non-interactive `install.sh` says in its summary and its closing warnings
  that yay is installed only where `sudo` needs no password, instead of
  promising it and then skipping it with one line in the log (#339).

### Security

- `lyona-update-root` builds dwm, the one program that includes your
  `config.h`, as lyona's own system user `lyona-build`, not as the shared
  `nobody`, which any process already running as `nobody` could have written
  the build through. The account is declared in
  `/usr/lib/sysusers.d/lyona-update.conf` and created by `make install-system`
  (`systemd-sysusers`); nothing else runs as it, and the build refuses to start
  while anything does. Only the sources, headers, objects and Makefile are
  copied for it, not the whole tree. Decision D-36 (#336).
- The root helper refuses an install when the installed or the requested
  version cannot be compared, instead of skipping the age check that keeps an
  older release off the routine prompt (#336).
- The root helper runs `make` from a fixed, checked path (`/usr/bin/make`), as
  it does `cosign` and `setpriv`, and its backups list files to `tar` with
  `--verbatim-files-from` (#336).

## [2026.10.0-beta.6] - 2026-10-10

Seventh beta of the Arch Linux line. Updates work end to end: `lyona-update` verifies an update without a false
mismatch, rolls back with the cursor themes, and keeps the shared data where the system was installed. The panel's
popups take the keyboard while a window is open, and the overview no longer lists the panel. The image installer times
its steps and names the first keys; AUR builds go through one pinned helper; the desktop starts fewer resident
processes; Settings and `install.sh` read clearer; and dwm's runtime configuration is its own file, `config.c`
(#269-#295, #308, #310). See `docs/RELEASE-NOTES-2026.10.0-beta.6.md`.

Published 2026-10-10 from `1bfafac`, a day after the first cut (`34c8021`,
2026-10-09), with the fixes from the 2026-10-09 whole-repo review: the entries
marked #317 to #328 below are in the published release and were not in the
first cut.

### Added

- The image installer shows how long each step has run, how long it usually
  takes, and the newest line of its log, redrawn every second, so a slow
  archinstall or `install.sh` is told from a hung one (#291). Ctrl+C or a kill
  during a step stops the step and everything it started.
- The first keys after an image install (#295): the installer's last screen
  names `Super`+`/` (every key), `Super`+`R` (the app launcher) and `Super`+`F1`
  (the Control Center), and the first login says so in one notification.
- Settings search finds "shortcut", "hotkey" and "keybind": a **Keyboard
  shortcuts** row, reached with the arrow keys after the matching sections,
  opens the keybind viewer (#293).
- **Settings > Appearance > Compositor** can let full-screen windows bypass the
  compositor (Picom's `unredir-if-possible`), off by default (#288).

### Changed

- `remove-legacy-shared-data` (run by `install-system` as root) removes nothing
  through a directory that is a symlink or not root's, and skips a palette id
  that is not a plain name (#324).
- Settings > System says how its two package-update areas differ: Update
  packages in a terminal (yay or pacman, AUR included) and System updates
  through PackageKit (#326).
- dwm takes as a monitor's bar only a dock that reserves space at the top or
  bottom of the screen (the EWMH `_NET_WM_STRUT_PARTIAL`, which the lyona panel
  sets for its exclusive zone), not any window named "quickshell" or any wide
  dock. A banner or OSD dock from the shell can no longer take the bar's place
  and move the work area, and a dock that reserves nothing is shown, never
  tiled as a window. A dock that sets its strut later becomes the bar then.
  **Migration:** a panel of your own needs a non-zero `exclusiveZone` (#322).
- Window previews in the overview are scaled by the X server (XRender), and
  one small image is read per window: about 160 KB, where every row of the
  window was read (33 MB for a 4K window). Measured under Xvfb with a 4K
  window: 6 ms per preview, from 23 ms; at 1280x800 and below the time is
  about the same (27 ms against 25 ms in a VM), with a twentieth of the data.
  Without Render the old path is used.
  `dwm-window-thumb` now links libXrender, which Xft already needs (#323).
- `man dwm` describes lyona's dwm instead of stock dwm: the Super key, the
  bindings read from `hotkeys.toml` at run time (Super+/ lists them), the three
  runtime TOML files and their hot reload, SIGUSR1 and SIGUSR2, and the
  emergency keys (#317).
- `lyona-version --help` and `dwm-diagnostics --help` explain each command and
  format and exit 0, where they printed a one-line usage (#317).
- The documentation catches up with the 2026-10-09 review (#317): the beta.6
  qualification cites the final image, `docs/RELEASING.md` records the
  2026-10-09 VM run and the release-notes retention rule, the roadmap, tasks
  and sprint records match the evidence, `docs/SHELL-STATE-PROTOCOL.md` covers
  the shell's `_NET_ACTIVE_WINDOW` requests and the dock exclusion and links the
  other shell protocols, and the README offers the published image before the
  build.
- The "invalid config" notification says why a file was refused, for example
  "invalid config (line 14: an array is never closed) - kept the previous
  config" (#319).
- dwm, not its config loader, makes `XDG_CONFIG_HOME` and `XDG_DATA_HOME`
  absolute for the session; the programs dwm starts see the same values as
  before (#319).
- `autostart.sh` and the Control Center's Restart Quickshell share one start
  sequence (`dwm-quickshell-lifecycle.sh`), and `dwm-controlcenter`,
  `dwm-keybinds` and `dwm-settings` go through `lyona-shell`, which now also
  opens Settings (#320).
- `scripts/run-tests` stops, names and fails on any process a test left
  running, even one that left the test's process group (#321).
- The shipped defaults are documented where a standard install puts them,
  `/usr/local/share/lyona/` (#319).
- `install.sh --skip-yay` leaves yay alone; the image installer passes it,
  having built yay itself before its temporary sudo rule exists (#328).
- Every AUR build goes through one helper, `dwm-aur.sh`, with one table of
  reviewed pins (#281): `yay-bin`, `topgrade-bin` and the legacy NVIDIA drivers.
  Each is fetched at its pinned commit, refused when a source has no checksum,
  and built by `makepkg` as the user within a time limit; root installs only the
  packages. `yay-bin` used to be built with `makepkg -si`, with no checksum check
  or time limit. `make check-aur-policy` reads the one table.

- Control Center > Restart NetworkManager is the System Health repair (#282):
  polkit asks for your password and NetworkManager restarts, where it ran
  `sudo systemctl restart NetworkManager` in a terminal.
- The power provider is its own helper, `dwm-settings-power` (#282), split from
  `dwm-quickshell-controlcenter`; the power records and their subcommands are
  unchanged, and the Control Center helper still forwards `power-*` to it.
- Settings > Appearance is four models, one per helper, as Picom's already was
  (#282): `ToolkitModel.qml`, `FontModel.qml` and `WallpaperModel.qml` beside
  the theme and inventory in `AppearanceModel.qml`, which shrinks from about
  2,000 lines to 1,000.
- The shell reads the XDG base directories in one place, `core/Xdg.qml`, with
  `dwm-xdg.sh`'s rule (#282). A relative `XDG_CACHE_HOME` or `XDG_DATA_HOME`
  is now ignored there too, as the specification requires.
- The dwm state bridge uses its per-window `xprop -spy` watchers only as a
  fallback, when `dwm-xwatch` is missing or cannot watch the display (#282);
  the test-only `DWM_STATE_WATCHER=spies` switch is gone.

- Process identity is read in one place (#277): `dwm-proc.sh` reads a PID's
  state, parent and start time from `/proc/PID/stat` with shell builtins, where
  twelve scripts each had a copy, and a contract test forbids new ones. The
  Settings preview helpers share their lock, token, clock, atomic-exchange
  check and watchdog identity through `dwm-preview-core.sh`: font and toolkit
  (through `dwm-preview.sh`), wallpaper, theme, display and input. Theme and
  input locks now refuse a symbolic link or a second hard link, as wallpaper's
  did, and the autostart settings watcher checks its parent every 0.25 s
  without starting `sed` and `awk`.
- Every resident shell watcher is a `WatchedProcess` (#279), which gains a
  restart policy (`never` reports the end, with its stderr, and leaves the
  retry to the user), a generation guard and the run's failure text. The
  Controls `pactl` fallback watcher backs off instead of restarting every 3 s;
  Picom's and the Appearance inventory's watches use `never`.
- Settings > System runs one watcher process for all its domains, where it
  started eight: about 37 MB where it was about 30 MB each (#286).
  `dwm-system-management watch-domains` holds every domain's subscription on one
  GLib loop; one domain failing no longer affects the others, and its retry
  starts a fresh subscription (`stop DOMAIN`).
- Fewer resident processes (#285): Bluetooth changes come through Quickshell's
  Bluetooth service and media through its MPRIS service, instead of a resident
  `gdbus monitor` and `playerctl --follow`, and the accessibility settings are
  watched as one file instead of an `inotifywait` on all of `~/.config/lyona`.
  The Bluetooth snapshot runs one `jq` instead of three. The network watcher
  stays (Quickshell's networking service does not report saved profiles), but a
  change while no network window is open no longer lists Wi-Fi networks, and
  `nm-connection-editor` is looked up once.
- Closed popups hold no list items (#287): notification history, the network,
  Bluetooth and audio lists are built only while their popup is open.
- Smaller costs (#288): the Defaults snapshot reads `mimeapps.list` and the
  desktop entries once (about 40% faster here); login waits for the tray on its
  D-Bus name instead of polling Quickshell; notification history keeps at most
  256 characters of a summary and 1024 of a body; `checkupdates` keeps its
  database copy in `~/.cache/lyona` instead of `/tmp` (RAM); the Controls popup
  takes the Bluetooth status from the Bluetooth model; the input settings watcher
  waits on the session process instead of checking it every 5 seconds.
- Every script reads desktop entries through `scripts/dwm-desktop-entry.sh`
  (#308): the launcher, Defaults, XDG autostart, web-app launch, the autostart
  seeding and the package checks. It refuses an entry with control characters,
  a repeated group or a duplicate key in every one of them. The launcher indexes
  as fast as before.
- Clearer wording (#293): Quick Actions names the action it runs and says "done"
  or "opened in a terminal"; Self-Heal is shown only once it is set up; the Picom
  failure notification points at the XRender backend; Settings > System lists
  only what needs attention, and a missing helper says "Reinstall lyona to
  restore ..."; every notification comes from "lyona", with timeouts such as
  "10 minutes"; the keybind viewer says "Taller window in stack" rather than
  "Cfact grow".

- Updates reach existing accounts (#273). `install.sh` and `lyona-update` both
  run `scripts/lyona-reconcile-user`, which records the install profile and
  applies the per-user steps that only a fresh install used to: the browser,
  media and image defaults and the AppImage handler. Key bindings in
  `hotkeys.toml` that are still an earlier release's default move to this
  release's (lyona-shell instead of raw Quickshell IPC, logout and reboot that
  ask first), after a backup; bindings you changed are kept.
- The session no longer starts `dwm-status` (#284). dwm draws no bar and the
  panel takes the battery from UPower, so nothing read the root name it wrote,
  while it kept three processes, woke every 30 seconds and made the panel's
  state bridge rebuild on every power-supply event. Login also skips the
  process scan that kept it to one copy per display.
- `install.sh`'s summary leads with what it changes on the system: the
  upgrade, the `~/.bashrc` replacement, GRUB, LightDM, the repositories (#294).
  Package groups follow as counts with the names wrapped underneath, then what
  it sets up for your account. It no longer shows a package command that said
  `--noconfirm` while pacman asks, or repeats the header. The CachyOS question
  comes after the summary, just before the confirmation, instead of before the
  plan on every run.
- The recommended profile includes the Thunar file manager, so Super+E opens
  one, and NetworkManager, which the panel's network status reads (#292).
  NetworkManager is enabled only when no other network manager
  (systemd-networkd, iwd, ConnMan, dhcpcd, netctl) is in use, and starts at
  the next boot. Without it the panel says "NetworkManager not installed" or
  "NetworkManager not running" instead of "NET unavailable".
- Settings > Defaults shows the AppImage handler and can change it (#276).
  `install.sh`, `lyona-update` and `install-gearlever` now set it through
  `dwm-default-apps`, the one writer of `mimeapps.list`, with its lock and
  recovery, instead of each calling `xdg-mime` directly. A user-scoped Gear
  Lever is found even in a shell without Flatpak's directories on
  `XDG_DATA_DIRS`.
- Desktop entries are read and their `Exec=` lines written by one library,
  `scripts/dwm-desktop-entry.sh` (#275). Its reader refuses a file with
  control characters, a NUL byte, a repeated group or a duplicate key, so an
  AppImage's own entry cannot carry a hidden second value. `lyona-appimage` and
  `webapp-create` use it; `lyona-appimage` now quotes an `Exec=` path only
  when it needs quoting, as `webapp-create` did. A test stops new hand-written
  readers.
- `install.sh` ends with the run's warnings (#290): "Finished with N
  warning(s)" and the list, under a different title, instead of "Installation
  Complete!" over warnings that scrolled past in pacman's output.
- The panel's state bridge starts about 80% fewer processes when a window's
  title changes (#283): 4 instead of 22, measured with five windows. The
  active window now comes with the root properties instead of from
  `xdotool`, its title and class from what the bridge already read, and the
  occupied tags are sorted in bash. A torrent client or chat window whose
  title changes every second now costs a fraction of what it did on an old
  CPU. A window without `_NET_WM_NAME` now shows its `WM_NAME` in the panel
  instead of "Desktop".
- dwm's runtime TOML loading, inotify watch and reload moved from `dwm.c` into
  `config.c`, behind a narrow interface (`rtconfig.h`) that touches no X state
  (#280). There is no behaviour change. The source tests search every file
  dwm is built from instead of `dwm.c` by name.
- With `PREFIX` `/usr` or `/usr/local`, `make install-system` puts the shared
  data (cursor and GTK themes, the GRUB theme, licenses) in `/usr/share` by
  default, as `install.sh` always did, instead of `/usr/local/share` (#280);
  any other `PREFIX` keeps it in `PREFIX/share`. The update helper installs with the paths
  it was installed with, recorded in `/etc/lyona-release`, so an update no
  longer moves the cursors to `/usr/local/share`. **Migration:** nothing to do.
  `install-system` removes the copies earlier updates left under
  `/usr/local/share`, which `XDG_DATA_DIRS` found before `/usr/share` and so
  shadowed the current themes: lyona's GTK themes (one per palette; a theme of
  your own named `Lyona-something` is kept), AppImage entry, cursor and GRUB
  themes, only where lyona's own license directory shows lyona installed
  there. Each removal is named. The update's backup holds the cursor themes and
  license directory it removes there, so a rollback puts them back.

### Removed

- `power-management.sh` is no longer installed (#282), and an install removes
  an earlier copy. It changed `/etc/tlp.conf` and sysctl settings as root,
  outside Settings' preview and recovery; Settings > Power is the way to
  change power settings.

### Fixed

- `lyona-update rollback` restores `PREFIX/lib/lyona` and `PREFIX/share/lyona`
  whole (removing what the newer release added), the polkit actions and the GTK
  themes, where it restored only the commands: after a rollback, the old
  commands sourced the new shared code. A restore takes only the paths its
  backup recorded (#324).
- A rollback also restores the account's install record
  (`~/.local/state/lyona/install.state`), which the update had rewritten:
  Settings called the rolled-back install damaged ("Installed records
  disagree") (#324).
- The update and its root helper take the install layout from the same record,
  `/etc/lyona-release`: an install with another `PREFIX` or `DATADIR` is backed
  up, verified and restored where it was installed. `install.sh` no longer
  passes its own `DATADIR` (#325).
- Updating from Settings: cancelling the password prompt says "Update
  cancelled: authorization was not given. Nothing was changed.", not a failure
  with `sudo` errors about terminals; Settings shows why the last update or
  rollback failed even while an update is still available, and no outcome
  older than a day; a failed rollback is called one (#326). An update started
  after a rollback is no longer titled "Rolling back Lyona" while it runs.
- A successful update removes what it downloaded and built (about 25 MB each
  time), which stayed under `~/.local/state/lyona/updates` for good (#326).
- The image's live medium adds only the baseline CachyOS repository, which needs
  no CachyOS pacman, so it is never partially upgraded; the new system moves to
  its CPU's level afterwards (`lyona-cachyos raise-level`, with full upgrades)
  (#328).
- A window closing by itself on the other monitor (a finished download, a
  terminal that exits) no longer takes the keyboard focus from where you are
  typing, nor drops it to nowhere; only a window closing on your monitor moves
  the focus (#318).
- After you click back into a window while a popup is open, the popup can no
  longer keep the keyboard by taking it back (#318).
- A `hotkeys.toml` with a typo, a missing comma or `}`, or an unknown key name
  now says so: one "dwm: bad config" notification names the first problem and
  how many there are, and the rest of the file loads. A file cut off inside its
  array (a half-saved edit) is refused as a whole, so a running session keeps
  every key it has; the notification says which line opened the array. The
  same applies to `window-rules.toml` and `themes.toml` (#319).
- A `hotkeys.toml` binding (or window rule) with more than 32 `exec` arguments
  no longer makes dwm lose every entry after it (#319).
- The panel and the overview keep updating after their state watcher
  (`dwm-xwatch`) dies: the bridge exits and is started again, where it waited
  for ever (#320).
- A window that retitles without pause (a progress title) rebuilds the shell's
  state at most five times a second, where it was about 17 times, about 70
  processes a second (#320).
- With the shell not running, Super+Shift+Q, Super+R and the other shell keys
  show how to get it back (Super+Shift+R), and the power keys how to quit at once
  (Super+Ctrl+Shift+Q), instead of doing nothing (#320).
- A process whose name holds a space no longer gives the input watcher a wrong
  session start time (#277): `autostart.sh` read field 22 of `/proc/PID/stat`
  with `awk`, which counts the name's words as fields.
- The dwm state bridge is restarted, with back-off, when its watcher exits
  (#279); before, the panel stopped following dwm until the next login.
- The install guide names the session **lyona**, as the display manager lists
  it (#272).
- Image installs in QEMU/KVM get the guest utilities again (#310). The
  hypervisor was detected inside `arch-chroot`, which answers `container-other`,
  so no VM ever got `qemu-guest-agent` or `spice-vdagent`.
- `Super`+`W` says Looking Glass is not installed instead of failing silently;
  no profile installs `looking-glass-client` (#293).
- A Settings > System snapshot still running when Quickshell dies is stopped
  with it (#310).
- The launcher's ChatGPT lookup no longer consumes the rest of the entry list it
  is searching.
- `lyona-update apply` no longer ends every update with "MISMATCH: privileged
  helper lyona-update-root" and a call to roll back (#280). Its check filled in
  only `@PREFIX@` of the four paths install-system wrote into the helper. The
  helper now carries only `@PREFIX@` and reads the rest of its layout from
  `/etc/lyona-release`, root's own record, so the update from beta.5, checked
  by beta.5's code, passes too.
- `lyona-update rollback` restores the cursor themes again (#280). It refused
  a backup holding `usr/share/icons`, because the update had reinstalled the
  helper for `/usr/local/share`; backups from earlier updates, holding
  `usr/local/share/icons`, restore too.
- Closing a window focuses the window you were on before it, from dwm's focus
  history, instead of the first tiled window (the master) (#280). The same for
  the launcher and the keybind viewer: Escape goes back to where you were.
- The image installer's step status lines up with the screen above it and
  wraps within the screen instead of cutting at its edge (#280): the step and
  its progress bar in at most two lines, then how long it has run on the same
  line or the next (a longer name ends in "..."), the newest log line in at
  most three. It shows the last redraw of pacman's progress
  without the remains of its escape codes ("[3F"), its spinner is ASCII (the
  console font has no braille), and the console cursor no longer blinks beside
  it.
- A rollback names the version it restores (#280). Each backup was labelled
  with the release about to replace it, so rolling back from beta.6 to beta.5
  said "Log in now to start using 2026.10.0-beta.6"; backups now take the
  version and commit from the live install's `/etc/lyona-release`. Backups made
  before keep their old label.
- After a failed update or rollback, the panel's popup keeps the reason (#280).
  The update check that runs afterwards replaced it with "The installed release
  matches the channel." under "The update did not finish".
- Escape, the arrow keys and typing reach the window overview, the Control
  Center, the power menu and the other panel popups while a window is open
  (#280). On X11 a popup is not managed by dwm, so the keyboard stayed with the
  focused window. A popup now asks for the focus, dwm gives it, and gives it
  back to that window when the popup closes.
- The window overview and the panel's window list no longer show the panel
  itself as a window called "quickshell" (#280): dwm lists the bar with its
  windows, and the state bridge now leaves docks out. A window that stops being
  a dock is read again (`dwm-xwatch` watches `_NET_WM_WINDOW_TYPE`).
- Choosing a window in the overview, or a running app in the panel, switches to
  it (#280). dwm answered `_NET_ACTIVE_WINDOW` only by marking the window
  urgent, so the selection did nothing on its own tag. A request from a pager
  or the user's own tool (EWMH source 2) now switches to the window's tag and
  focuses it; an application asking for itself is still only marked urgent.
- Each monitor's panel names the window on that monitor (#280): dwm publishes
  `_DWM_MONITOR_WINDOWS`, each monitor's selected window. Before, every panel
  showed the one focused window, so the other monitor's said "Desktop".
- A window whose class has no themed icon shows the generic application icon in
  the panel, the overview and the launcher (#280), instead of an empty button.
- A reload asked for with SIGUSR1 takes effect at once (#280); its key grabs and
  theme changes waited in dwm's X buffer for the next X event.
- The panel stays the bar when the shell's configuration reloads, as an update
  does (#280). Quickshell's "reloaded" notice is a dock too, and dwm took it
  for the bar: the two were raised over each other without end (about 40% of a
  core), and when the notice went, windows covered the panel until the next
  login. A monitor keeps one bar; another dock replaces it only when wider.
- Restart Quickshell works from a TTY, ssh or a service (#280). There Qt's
  "not UTF-8" warning went to stdout, the instance list did not parse, and the
  restart did nothing; `lyona-update`'s check read the tray count the same way.

- Settings > Appearance shows a Toolkit GTK or cursor theme as applied
  (#274). It worked out the expected theme with its own copy of
  `theme-apply.sh`'s rule, which ignored the Toolkit overrides, searched other
  directories and expected an `Adwaita-dark` GTK no longer has, so an
  overridden theme showed as stale for good. Both now use
  `scripts/dwm-theme-resolve.sh`.
- The volume keys change the default output, the device the panel's slider
  shows, instead of the ALSA Master control (#278). With a USB, Bluetooth or
  HDMI output they changed a different device. They now go through
  `dwm-quickshell-controls`, which uses PipeWire or PulseAudio, and volume up
  and down still unmute, from the keys and from the panel. An existing
  `hotkeys.toml` gets the new bindings on update unless you changed them.
- A TOML line longer than 4 KB is skipped whole (#271). Its remainder used to
  be read as the next line, so text inside a long string, such as a
  `browser = "..."` entry in `[vars]`, could become a key of its own. dwm and
  `lyona-toml` now say how many lines were skipped.
- Lock no longer reports success when nothing locked the screen (#269).
  `loginctl lock-session` succeeds whether or not anything listens, so it now
  comes after i3lock, slock and xlock, and counts only once logind reports
  the session locked. When nothing locks, `dwm-lock` fails and says so in a
  notification. Auto Lock shows as unavailable, with the reason, outside a
  LightDM login, where light-locker cannot run (startx, GDM, SDDM).

### Security

- `lyona-update-root` builds the dwm binary, the one program that includes your
  `config.h`, as the `nobody` user, not as root: an `#include` or `#embed` in
  `config.h` can no longer read root-only files into the build output or the
  installed binary. Everything root runs during the install is built from the
  verified sources alone. The update prompt says a `config.h` is compiled in
  (#327).
- An older release than the installed one is no longer installed on the
  routine "verified update" prompt: the root helper refuses it there, and it
  goes through its own polkit action (`install-downgrade`, "Install an older
  lyona release"), only with its signature verified. To go back to what was
  installed before an update, use `lyona-update rollback` (#327).
- The image install builds yay before the install's temporary passwordless sudo
  exists, as Topgrade is built after it, and `install.sh` closes the sudo
  timestamp before building yay. A temporary sudo rule left by a power-off
  during the install is removed at the next boot (#328).
- The image wizard asks before looking up the timezone online, which sends the
  IP address to ipinfo.io or ipapi.co; a no goes straight to the list. This
  updates decision D-30 (#328).

## [2026.10.0-beta.5] - 2026-10-08

Sixth beta of the Arch Linux line, and the first since beta.4. Three security fixes for lyona's update path and root
helpers (GHSA-x538-46gg-v37h, GHSA-xfhv-7h9c-m966, GHSA-c897-2mjw-fwhh). The install image connects to Wi-Fi, uses your
keyboard layout for the passwords, can change an answer or retry a failed base install, and downloads from mirrors near
you; installs are faster, with one kernel, one pacman transaction and timed steps. AppImages open without Gear Lever's
runtimes, peripheral batteries are shown, Picom is part of the desktop, time sync is on by default, and re-running
`install.sh` keeps your `~/.bashrc` and your time settings; the dwm build questions are opt-in (#237, #239, #240,
#243-#250, #258, #260, #265-#268, #270, #289). See `docs/RELEASE-NOTES-2026.10.0-beta.5.md`.

### Added

- **The image installer's summary can change an answer.** **Change an answer...** asks any one question again instead
  of cancelling and starting over (a new keyboard layout also asks for the passwords again), and **Cancel** is the
  first choice, so Enter alone never wipes the disk. In the timezone and country lists, Esc goes back to the question
  instead of ending the installer (#266).
- **Peripheral batteries.** Settings > Power gains a **Devices** section, and the Control Center's power page a row per
  device, listing the batteries of wireless mice, keyboards, headsets, game controllers and other peripherals that
  UPower reports, with the level and whether it is charging. A device that reports only a coarse level, such as a
  Logitech mouse on its receiver, shows the word ("Full", "Low") rather than a made-up percentage. Without any, nothing
  new appears. A peripheral dropping below 15% sends one notification, not repeated until it has been charged. The list
  follows UPower's signals, with no polling, and never includes the laptop's own battery; the display profiles' laptop
  detection is unchanged (#243).
- **`install.sh` turns on time synchronization.** When no other time service keeps the clock, it enables and starts
  `systemd-timesyncd`, part of `systemd`, in every profile, and the summary says so before anything is changed. A
  `chronyd`, `ntpd` or `openntpd` that is enabled or running is kept, a masked `systemd-timesyncd` is left masked, and
  a second run changes nothing. Image installs already had it, from `archinstall`. Once lyona has seen it on, it records
  that in `/var/lib/lyona/time-sync`, so turning it off later in Settings or with `timedatectl set-ntp false` lasts:
  running the installer again leaves it off and says so (#258, #268).

- **The image installer downloads from mirrors near you.** After the timezone, it asks to use the package mirrors in
  that timezone's country (worldwide for a zone with no country, such as `UTC`), or lets you choose another country.
  Before anything is downloaded, `reflector` ranks that country's recently synced HTTPS mirrors by their speed from
  your machine, adding worldwide ones when the country has fewer than three; the new system keeps the list. The
  summary screen shows the choice. If the ranking fails or takes more than 30 seconds, the install goes on with the
  medium's own mirrorlist. In the baseline install, one slow mirror took 7 minutes over 80 MiB (#249).
- **Notifications can ask.** A notification that comes with buttons (actions) now shows them, up to three, and stays
  until one is pressed or it is closed instead of timing out. Other programs' notifications with actions get their
  buttons too. The history keeps only the text (#260).
- **Both installers say how long each step took.** The image installer logs each step's start and duration, and
  `/var/log/lyona-postinstall.log` ends with a table of every step, archinstall included. `install.sh` prints a
  `[TIME]` line after each section and the same table at the end. They are the measurements the install-speed work
  is checked against (#250).
- **The image installer offers Wi-Fi** when there is no wired connection and the machine has a Wi-Fi card. It lists the
  networks it finds with their signal and security, plus hidden networks, and asks for the passphrase. Open and WPA
  personal networks are supported, but enterprise and WEP networks aren't. The passphrase goes only into iwd's own
  profile (mode 600), never into a command line or the install log. The new system gets a NetworkManager profile for
  the same network, so its first boot is online. A Wi-Fi chip with no driver on the image is named, with a note for the
  Broadcom chips that need `broadcom-wl` (#237).
- **Firefox is installed** in the recommended and full profiles, image installs included, and a fresh account gets it
  as its default browser, for web links and HTML pages only. Before this, SUPER+B had no browser to open. An existing
  system whose default browser is another installed browser keeps it and gets no Firefox (#240).

### Changed

- **`install.sh` asks the dwm build questions only with `--configure-build`.** It used to ask eight dwm internals
  (refresh rate, font size, modifier key, master-area ratio and so on) after the summary, on every interactive run,
  and one wrong answer stopped the install there with no message. A new `config.h` now uses `config.def.h`'s defaults;
  `--configure-build` asks before the summary, asks again when an answer is not valid, and writes `config.h` only once
  the summary is accepted. An existing `config.h` is kept, as before, and then nothing is asked (#289).
- **AppImages open without Gear Lever's 1.7 GB of runtimes.** Opening an AppImage now uses the new `lyona-appimage`.
  The first time, it asks: **Add and run**, **Add only** or **Cancel**, in a notification (or in the terminal when run
  from one), with where the file was downloaded from when the browser recorded it. Closing the question cancels, and
  nothing changes; a downloaded program never runs from one click unasked. Adding moves the file to `~/Applications`,
  makes it executable, and adds it to the launcher with the name and icon from inside it (read with `unsquashfs`,
  never by running it). Opening it again later just starts it, and one that fails right away is reported.
  `lyona-appimage remove NAME` takes it out again, the file to the trash. `fuse2` and `squashfs-tools` join the recommended desktop, so the classic AppImages, which need
  `libfuse.so.2`, run at all; before, only the newer static-runtime ones did. Gear Lever is now opt-in:
  `install.sh --with-gearlever` installs it from Flathub, and it then takes AppImages over (#260).
  - **Migration:** an installed Gear Lever is kept, and stays the AppImage handler. If an image install left Gear Lever
    pending for the first login, the next `install.sh` run cancels that unless `--with-gearlever` is given.
  - **Updating with `lyona-update` or Settings:** that installs `lyona-appimage` but not its packages, and does not make
    it the handler. Run `install.sh` again (it does both), or install `fuse2` and `squashfs-tools` with
    `sudo pacman -S --needed fuse2 squashfs-tools` and set the handler with
    `xdg-mime default lyona-appimage.desktop application/vnd.appimage`.
- **Picom is part of the lyona desktop.** The overview's window previews need it, so the recommended and full profiles
  treat it as required: `check-deps.sh` and `dwm-diagnostics` report it missing as a required failure when Quickshell
  is installed (the core profile is unchanged), and System Health calls a stopped Picom a warning that turns previews
  off. When it is missing or cannot start at login, the session still starts, the overview shows icon-and-title cards,
  and one notification says why; nothing retries in a loop. dwm itself never depends on it (#244).
- **A lean default Picom configuration.** lyona now ships its own `picom.conf`, used when you have none of your own:
  no shadows, fading, blur or animations, and every window opaque. It leaves the backend to `dwm-settings-picom`'s
  Automatic choice (GLX on accelerated Intel and AMD graphics, XRender otherwise), which the package's configuration
  used to override with XRender everywhere. Like the package's file, it is copied to `~/.config/picom.conf` before
  Settings edits it, never edited in place (#244).
  - **Migration:** a session that used the package's `/etc/xdg/picom.conf` (no `~/.config/picom.conf` of your own)
    loses its shadows and fading at the next login. To keep them, copy that file to `~/.config/picom/picom.conf`.
    Your own configuration is never changed.
  - **Migration:** if you stopped or uninstalled Picom on purpose, for example because of an old GPU, you now get one
    notification at each login that it is not running, and System Health reports it. Try **XRender** in
    **Settings > Appearance > Compositor** first; see Troubleshooting > Picom.
- **Image installs have one kernel, `linux-cachyos`, installed by `archinstall`** instead of the stock `linux`, then
  `linux-cachyos` and `linux-cachyos-lts` after it. With CachyOS unavailable, the stock kernel is the one. Each
  kernel, microcode, driver and firmware update rebuilds one initramfs instead of three. The separate CPU microcode
  step is gone, because `archinstall` installs microcode with the base system on real hardware. No fallback initramfs
  is built, and `grub-mkconfig` runs once instead of four times (#246).
  - **Recovery** is from the install medium (`arch-chroot`); `docs/src/install.md` shows how to add
    `linux-cachyos-lts` or the fallback image back. Existing installs keep their kernels and fallback images.
- **The gaming packages are in the same pacman transaction as everything else.** Once `multilib` is approved and
  enabled in `pacman.conf`, Steam, Gamescope, GameMode, MangoHud and this machine's Vulkan drivers join the one
  `pacman -Syu --needed` transaction. The separate system upgrade that synced `multilib`, and the two gaming
  transactions after it, are gone, so `install.sh` now runs pacman once. Declining `multilib` still skips the gaming
  packages with a warning (#248).
- **`install.sh` installs every package in one `pacman -Syu --needed` transaction** instead of about sixteen
  separate pacman runs, each with its own dependency resolution, download and system hooks. That transaction also
  upgrades the system. The `pacman -Si` availability checks before each profile are gone: the release check
  (`make check-aur-policy`) already confirms every package is in the repositories. If an optional package is missing
  anyway, it is left out with a warning and the transaction retried once without it; a missing required package stops
  the install before anything of lyona's is installed (#247).
  - **Qt theming** is now `qt6ct` alone; `qt5ct` is no longer installed when `qt6ct` is missing. **Terminals:**
    Alacritty comes with the other packages, and kitty, st or xterm are used only if it is missing afterwards.
- **Topgrade comes from the AUR's `topgrade-bin` package** instead of being built with cargo. The installer builds it
  with `makepkg` from a PKGBUILD pinned to a reviewed commit, and installs it with `pacman`. That takes seconds instead
  of several minutes, and no longer installs `rustup`, a Rust toolchain or about 300 MB of crates; nothing is built
  from source. Topgrade updates itself through `yay`; `pacman -Syu` does
  not update it (#245).
  - **Migration:** a Topgrade an older install built with cargo stays in `~/.cargo/bin`, before the package on
    `PATH`. `install-topgrade` offers to remove it in a terminal, and otherwise says how (`cargo uninstall topgrade`);
    it never removes it silently. Remove `rustup` with `sudo pacman -Rns rustup` if
    nothing else of yours needs it.
- **The image downloads 10 packages at a time**, up from 5, on the live medium and on the installed system.
  `install.sh` does not change an existing system's `/etc/pacman.conf`; it suggests `ParallelDownloads = 10` when
  the setting is lower (#249).
- **MesloLGS Nerd Font comes from the Arch repositories** (`ttf-meslo-nerd`, in the `fonts` profile) instead of a
  112 MB release zip from GitHub, downloaded and unpacked by both `install.sh` and `install-mybash`. The repository
  package is a 5.7 MiB download with the same `MesloLGS Nerd Font` families, and updates with the system (#250).
  - **Migration:** an earlier install left a copy in `~/.local/share/fonts/Meslo` or
    `~/.local/share/fonts/MesloLGS Nerd Font Mono`. Nothing removes it, and it does no harm beside the package. To
    use only the package, delete those folders and run `fc-cache`.
- **`make install-user` no longer forces a rebuild of every font cache** (`fc-cache -f`, about 2 s on a fast machine
  and much longer on an old disk). It writes no fonts, so a plain `fc-cache`, which only rescans changed folders, is
  enough (#250).

### Fixed

- **A Wi-Fi passphrase ending in `=` reaches the installed system.** The image installer read it back with `read`
  split at `=`, which drops one trailing `=`, so the new system's first boot was offline while the log said the network
  was saved (#270).
- **The image installer uses your keyboard layout for the passwords.** The layout you chose was set only on the new
  system, while the disk-encryption and user passwords were typed in a US layout on the live medium. On a French or
  German keyboard, the same keys then gave other characters at the LUKS prompt and at login, so the disk would not
  unlock and the password did not match. The layout now applies to the console as soon as it is chosen, and the password prompts name it; one the console cannot
  load is not installed either (keep the active layout or choose another), so the two always match. The list is
  searchable, names the common layouts, and offers every console keymap; Swedish, Turkish and Slovenian were listed
  as `se`, `tr` and `si`, which are not keymaps, and are now `sv-latin1`, `trq` and `slovene` (#265).
- **A failed `archinstall` in the image installer can be retried.** It ended at a root prompt with one line, possibly
  with the disk already erased, though a recovery menu was documented. It now shows the menu (Retry, View full log,
  Exit to shell) with what state the disk is in, and Retry runs `archinstall` again with the same answers. Its
  working directory, which holds the passwords for `archinstall`, is removed however the run ends, and a postinstall
  failure before `install.sh` also says what state the machine is in (#266).
- **Running `install.sh` again no longer throws away your `~/.bashrc` edits.** `~/.bashrc`, the Starship and Fastfetch
  configuration and `starship-theme` are links into the mybash checkout, and every run deleted it and cloned it again,
  without a backup; offline, the clone then failed and left those links pointing at nothing. The checkout is now
  updated in place, one with your changes is left as it is, and an offline run keeps it. A first clone is moved into
  place only once complete. The fzf fallback is also pinned to a reviewed commit, not only its tag (#267).
  - **Migration:** edits a run already deleted cannot be recovered. From now on they are kept.
- **An install no longer fails when the CachyOS repositories are part way through a Qt update.** CachyOS can publish
  some Qt modules of a new release before the rest: on 2026-10-07, `qt6-declarative 6.12.0` with `qt6-base 6.11.2`.
  pacman installed the mix, Quickshell could not start (`version 'Qt_6.12' not found`), and `install.sh` stopped at
  its Quickshell check, in every image install. After its package transaction, `install.sh` now checks that the
  installed Qt modules are one Qt release; when they are not, it installs them again from Arch's `extra`, where each
  Qt release is published whole, and says so. A later update brings back CachyOS's builds once theirs is newer. When
  the modules match, which is nearly always, it costs well under a second and installs nothing. It covers installs
  only: a system update made during such a window can still install the mix until CachyOS finishes.
- **The image goes straight from the boot splash to the installer:** tty1 briefly showed a root console in between
  (agetty's banner and automatic-login line, then the Arch install guide message of the day, over the boot text). Now
  agetty clears the screen and prints nothing, login is quiet, and the installer draws its first screen before it
  checks the network, which used to leave the console blank for a few seconds when offline. The message of the day
  still appears on other consoles.
- **The GRUB menu no longer lists every firmware boot entry:** GRUB 2.16 added a top-level `... (EFI BootNext)` entry
  for each one (the firmware's boot manager, a DVD drive and so on). `lyona-grub-theme apply`, which the installers run,
  now turns that off with `GRUB_DISABLE_BOOTNEXT=true` in `/etc/default/grub.d/90-lyona-menu.cfg`. That file is a
  drop-in, so `/etc/default/grub` is not edited for it. `remove` deletes it, and a value you set yourself in
  `/etc/default/grub` is kept (#239).

### Security

- **The privileged update helper verifies the release signature itself** (GHSA-x538-46gg-v37h). `lyona-update`
  checked a release's Sigstore signature as the user, but `lyona-update-root` installed any tarball whose checksum
  its caller passed, behind the routine "install a lyona system update" prompt: code already running as the user
  could have had an approved prompt install its own tarball as root. The helper now checks the signature on its own
  copy, against the release workflow's identity fixed in the helper, before it installs on that prompt. A release
  from before signing, or an offline `--sha256` file, is installed through a separate polkit action whose prompt says
  the signature was NOT verified. Each of the helper's three actions (install, roll back, unverified install) is tied
  to its subcommand.
  - **Migration:** nothing to do. An update from an earlier release still runs that release's helper for this one
    install; the check applies from the next update on.
- **Release signing moved into its own job** (GHSA-xfhv-7h9c-m966). The ISO build job held the OIDC token Sigstore signs
  with while it ran the repository's code and freshly synced packages in a privileged container, so a compromised
  build input could have signed any file as a lyona release, which `lyona-update` would accept. The build now has a
  read-only token; a separate `sign` job, which runs no repository code, attests what the build made; and the release
  job publishes it. The signature's identity is unchanged (`build-iso.yml` on `main`), so `lyona-update` needs no
  change. The build and release containers are pinned by digest (`docs/RELEASING.md` says how to update the pin).
- **The display and System Health root helpers no longer read the user's files as root** (GHSA-c897-2mjw-fwhh). The
  display helper ran `dwm-display-setup` with the invoking user's `HOME`, and checked the X authority file in the
  user's home before opening it as root, so the file could be swapped between the check and the open; with none
  given, Xlib looked for `~/.Xauthority` through that `HOME`. It now runs with root's own `HOME` and a root-owned copy
  of the X authority, read with the user's permissions. The System Health helper now checks, before it runs
  `dwm-system-health` as root, that every library the tool sources is root-owned and nobody else can write it, as it
  already did for the tool; a contract test keeps that list in step with the tool.

## [2026.10.0-beta.4] - 2026-10-04

Fifth beta of the Arch Linux line: image installs boot with GRUB instead of systemd-boot, on legacy BIOS and UEFI,
with the CyberRe theme (#235). See `docs/RELEASE-NOTES-2026.10.0-beta.4.md`.

### Changed

- **Image installs boot with GRUB instead of systemd-boot,** on UEFI and legacy BIOS alike: the wizard refused every
  machine that booted without UEFI. On UEFI, GRUB is installed in the removable fallback path, which firmware that
  ignores boot entries (Apple's among it) still boots; on legacy BIOS the disk is MBR with an ext4 `/boot`. The menu
  uses the CyberRe theme, and `linux-cachyos` is its default entry (`GRUB_TOP_LEVEL`); `lyona-cachyos install-kernel
  --make-default` sets that under GRUB too. The installed system is about 45 MiB larger (#235).

### Fixed

- **The GRUB theme reaches the menu on UEFI:** `lyona-grub-theme` and `lyona-cachyos` looked for `/boot/grub` as the
  user, but a UEFI `/boot` is the EFI system partition, which Arch mounts root-only, so the menu was never regenerated
  with the theme. They now look as root. Found installing the GRUB image in a UEFI VM (#235).

## [2026.10.0-beta.3] - 2026-10-04

Fourth beta of the Arch Linux line: a smaller install image that boots the CachyOS kernel, and fixes for the desktop
session and Settings found in `2026.10.0-beta.2` (#229, #230, #231). See `docs/RELEASE-NOTES-2026.10.0-beta.3.md`.

### Fixed

- Windows that open fullscreen keep their monitor bounds instead of being shifted below the panel.
- **Restart Quickshell** (Control Center, System Health) left no shell at all: it ran as a child of the Quickshell it
  stopped, which killed it before it could start the new one. The restart now runs in its own session (#230).
- **A resolution chosen in Settings is kept across logins:** Keep lasted only for the session unless you also chose
  "Use at next login". The kept layout is saved for your account and applied again at login, when exactly the same
  monitors are connected (#230).
- **The wallpaper is redrawn after a resolution or layout change,** instead of staying drawn for the old size (#230).
- **Settings search finds what each section holds:** "weather", "battery", "wifi", "timezone" and others found
  nothing, as only the section names and descriptions were searched (#231).
- **The image install's closing screen lists only what went wrong:** the GameMode re-login, the deferred display setup
  and the Picom tooltip rule (which Picom 13's syntax never matches, and which does not reach Quickshell's windows)
  are notes now, not warnings (#229).

### Changed

- **The install image is estimated to be about 700 MB smaller:** it no longer carries the desktop's 66 packages, which
  the live medium never used, as the new system downloads every package it installs. It keeps what the wizard runs on
  top of `releng` (`gum`, `jq`, `curl`, `openssl`, `pciutils`, `plymouth`). Neither the install nor its time change,
  and the image is expected to build faster (#229).
- **Settings and System Health open below the panel,** filling the rest of the screen, instead of fullscreen over it.
  dwm now centers a new floating window in the area below the bar, not on the whole monitor, so a window as tall as
  that area sits right below the bar instead of half over it (#231).
- **Image installs boot `linux-cachyos` by default;** the stock Arch kernel stays in the boot menu as the fallback.
  `lyona-cachyos install-kernel --make-default` does this; an existing system's `--cachyos-kernel` still leaves the
  default alone (#229).
- **The weather popup asks for a location** when none is set, or the one set was not found, with a field and a Set
  location button, instead of sending you to Settings (#231).

## [2026.10.0-beta.2] - 2026-10-04

Third beta of the Arch Linux line, and the first signed release. Sync Sprint 16: the fixes from the 2026-10-03
whole-repo review (`docs/sprints/SYNC-SPRINT-16-REVIEW-FIXES.md`, which maps each to its test), and the image fixes a
VM install of `2026.10.0-beta.1` found. See
`4581d25^:docs/RELEASE-NOTES-2026.10.0-beta.2.md` (retired; read it with `git show`).

### Security

- Releases are signed (D-31): the release workflow signs the ISO and the source archive through Sigstore, with no key
  to keep, before anything is published, and publishes the signature as `lyona-VERSION.sigstore.json`.
  - `lyona-update` checks it with `cosign` (now a `desktop` package) before it unpacks a release, and refuses a release
    whose signature is missing or does not verify. A release from before signing is installed on its checksum alone,
    and says so.
  - `apply --file` downloads the signature, or takes it with `--bundle FILE`. `--sha256` alone, for a machine with no
    network, skips the signature (`cosign` needs the network for Sigstore's trust root); with `--bundle`, both are
    checked.
- `lyona-update check` reads only a 404 as "nothing published": a rate limit's 403 or a server error is a failed
  fetch, not an empty channel.
  - Check a download by hand with `cosign verify-blob-attestation` (`docs/RELEASING.md`), or `gh attestation verify`.
- Image installs give root no password and lock it; the new user administers with `sudo` (D-29).
- The live medium never leaves its temporary passwordless `sudo` rule on the new system, however the install ends:
  success, failure, Retry, a shell from the recovery menu, or an interrupt (R16-01).
- System Health's privileged scan and repairs always ask through polkit; a cached `sudo` session is never used (R16-14).
- As root, the display setup reads only the system Xorg log, never one in the user's home (R16-13).
- What the installers download while `sudo` is cached is pinned: mybash's Meslo font (the release and checksum
  `install.sh` uses; a mismatch is skipped) and the wallpapers (a reviewed commit) (R16-15, R16-16).
- The ISO's hostname must be a valid host name (R16-17).
- The ISO release job's own token is read-only, and the release archive is checked before the admin token is used
  (R16-11). `lyona-release` refuses to publish under a tag that names another commit (R16-04).
- The root-helper lookup is one function, and looks only in the prefix lyona is installed in (R16-46).

### Fixed

- **An image install reached a desktop no more:** `install.sh` deployed LightDM's greeter config before building the
  `lyona-toml` it needs, so on a fresh checkout it failed there, and the installed system booted to a login that
  failed ("Failed to start session"). The config is deployed after the build. Found booting `2026.10.0-beta.1` in a
  VM; a fresh existing-system install with LightDM failed the same way.
- **Cancelling the hostname prompt** in the image's wizard cancels the install, as every other prompt does, instead
  of taking the default name.
- **The image install hung** building `yay`: `makepkg` waited on pacman's "Proceed with installation?" behind the
  progress spinner, where nothing could answer it. A non-interactive `install.sh` answers it (`--noconfirm`).
- **An image install failed its first package update:** the new system already listed the CachyOS repositories, but
  their signing key was trusted only by the step after. The CachyOS step runs first now, and a key it cannot trust is
  reported.
- **Steam's Vulkan driver is chosen for the GPU,** installed before the gaming packages: with `--noconfirm` pacman took
  the first provider, which with the CachyOS repositories was `mesa-git`, conflicting with `mesa`, so the gaming
  packages failed.
- **Gear Lever is installed at the first login after an image install:** Flatpak cannot install it for the user inside
  the installer's chroot ("User 1000 does not exist").
- **The image's scripts lost their executable bit:** `mkarchiso` makes every file not in `file_permissions` mode 644,
  so the wizard took the CachyOS helper for missing. The builder lists each executable file of the checkout.
- **The closing screen no longer says to remove the install medium before rebooting,** which could crash the reboot
  while the live system still ran from it; it says to remove it only if the installer starts again.
- The image's timezone question works: it tries `ipinfo.io`, then `ipapi.co` (which often answers 429), and asks yes or
  no; otherwise you type to find your zone in a list, instead of `tzselect`'s numbered menus (D-30).
- `lyona-update check` on a channel with nothing published says so (`unknown`, and on stable how to switch to
  preview) instead of "offline"; a pre-release install starts on the preview channel (R16-02).
- The Control Center's dependency check and installer, System Health's install-dependencies repair and the default-apps
  fallback work on an installed system, not only from a checkout (R16-03).
- Updating in a terminal that returns at once (wezterm, gnome-terminal and others) waits for the update and reports its
  real result (R16-06).
- The release's `SHA256SUMS` names files, so `sha256sum -c` works on the downloads (R16-07).
- A TOML string longer than 511 characters no longer spills into extra keys (R16-08).
- dwm reloads config from a `~/.config/lyona` created, or deleted and recreated, after login (R16-09).
- No partial upgrades: the ISO's target and the ISO build run `pacman -Syu` (R16-05).
- The Bluetooth panel follows device changes: its watcher used `busctl monitor`, which the system bus refuses an
  ordinary user (R16-35).
- `restart-quickshell` restarts only the managed shell, by identity, and with `--path`, as login does (R16-49).
- The image install's progress bar counts its ten steps (R16-29).

### Changed

- **Keys:** Super+Shift+Q (log out) and Super+Ctrl+Shift+R (reboot) open the power menu at their confirmation. Quitting
  dwm at once moved to Super+Ctrl+Shift+Q. New installs only: an existing `hotkeys.toml` keeps its keys; copy the
  lines from the shipped `PREFIX/share/lyona/config/hotkeys.toml` (`/usr/local` by default) to take them (R16-24).
- **`lyona-shell TARGET ACTION`,** a new command, opens the launcher, overview, Control Center or power menu; the
  default keybinds call it rather than Quickshell's IPC (R16-47).
- **The image install** lists anything that did not go as chosen (a driver, the CachyOS kernels, `install.sh`'s
  warnings) on its last screen and waits for Enter, keeps the log on the new system, says what state the machine is in
  when a step fails, and says how to start again after a cancel (R16-22, R16-30).
- **Settings > System:** rolling back asks first; lyona's releases have their own heading, apart from system packages
  and Flatpak; Update packages waits while a PackageKit update runs (R16-25, R16-27).
- **The installer** keeps every shell file mybash replaces (`FILE.bak.TIME`), and its summary lists every change it
  makes (R16-23, R16-28).
- **Less idle work:** the input hotplug guard and the power watch check with builtins, not `awk` several times a
  second; the update indicator follows the shell's network state instead of a resident python3; watchers that keep
  exiting back off to 5 minutes; audio bursts make one refresh; a watcher Quickshell bound needs no backstop loop; the
  Topgrade build's jobs follow available memory (R16-32 to R16-38, R16-43).
- **One rule each:** `check-deps.sh` and `dwm-diagnostics` share their command tiers; the float-rule check reads TOML
  with `lyona-toml`; the shell runs every helper through `Commands`; dwm has one developer-override lookup (R16-44,
  R16-45, R16-48, R16-50).
- **The state bridge** watches every window through one new helper, `dwm-xwatch`, and reads again only the window that
  changed: with 10 windows, 1 resident process instead of 11 (R16-40). **Window previews** fetch bands of rows, a few
  X round trips per window instead of up to 640 (R16-41). **The QML models** share one protocol-header rule,
  `core/Protocol.js` (R16-53).
- **The image** puts the user's checkout in `~/.local/src/lyona`, apart from lyona's data in `~/.local/share/lyona`
  (R16-54). Existing installs keep theirs.
- **Slow tests** wait less where the wait was not what they test (R16-42).
- `book.toml` and `FUNDING.yml` name technicks89 (D-33).
- **Docs:** installing from the image, the window overview, the layout row, the update channels, the lock defaults,
  the shell state protocol (`docs/SHELL-STATE-PROTOCOL.md`), and SPEC on Topgrade; stale README, roadmap, settings,
  release and security text corrected (R16-51, R16-52, R16-55 to R16-63).

- The planning docs have their own folders.
  - **`docs/roadmap/`:** `ROADMAP.md` and `TASKS.md`, moved from the repository root.
  - **`docs/sprints/`:** the open sync sprints, their index (`UPSTREAM-SYNC.md`) and `sync-sprints-github.sh`.
  - **`docs/sprints/completed/`:** the finished sprints.
  - **`docs/reviews/`:** dated whole-repo reviews, starting with the six-reviewer review of 2026-10-03.
  - **References:** every path citation and link is updated. Commit-pinned citations (`<commit>:docs/...`) still name
    the old paths, as they should.
  - **Removed:** `attic/` (two unreachable QML files).
  - **Moved:** the README screenshot is now `assets/screenshots/lyona-qs-4x.webp`.
- Only the repository's admins and maintainers can run the release workflows (`build-iso.yml`,
  `promote-releases.yml`). Each starts with a job that checks the role of whoever started the run. The tag is created
  with `RELEASE_TOKEN`, an admin's fine-grained token kept as a secret of the `release` environment. The "Lock Tags"
  ruleset lets only admins create tags, which the workflow's own token is not (`docs/RELEASING.md`).

## [2026.10.0-beta.1] - 2026-10-03

Second beta of the Arch Linux line: everything since `2026.08.0-beta.1`, Sync
Phases 6 to 9 and Sync Sprints 1 to 15. See
`f2ed7f5f6:docs/RELEASE-NOTES-2026.10.0-beta.1.md` (retired; read it with
`git show`) for the highlights, artifacts and qualification status.

### Fixed

- The ISO builds again with archiso 91, which ends each boot entry with a `%KERNEL_PARAMS%` placeholder. The step
  that quiets the primary boot entries matched a line ending at `archisosearchuuid`, found none, and stopped the build.
  It now accepts the placeholder, still leaves the accessibility entries as they are, and the test stages both
  formats and the archiso profile installed on the build host.
- A `recommended` install now includes GNOME Keyring, so a password login through the display manager unlocks the
  login keyring (Sync Sprint 15 S15-01, from upstream `#365`). It used to come only with the `full` profile, and
  nothing reported it missing. Diagnostics and System Health now flag a missing `gnome-keyring`, and `lyona-update`
  warns about it. On an existing install, add it with `sudo pacman -S --needed gnome-keyring`, then log out and back
  in.
- Check every NVIDIA display device before choosing a driver; mixed driver
  branches keep nouveau.
- Clean up legacy NVIDIA packages newly installed by a failed CachyOS
  transaction before trying the AUR, preserving pre-existing packages.
- The shell's watchers no longer leave an `xprop -spy` or `inotifywait` running after Quickshell crashes or is killed,
  however busy the machine (Sync Sprint 13 S13-01). Each one is now bound to its watcher by the kernel, so it ends the
  moment the watcher does. This also stops the watcher-lifetime test failing under load.
- `lyona-update` can install a published release again (Sync Sprint 12 S12-19). The release asset was a runtime bundle
  with no `Makefile`, which both the updater and its root helper build from, so every release install failed at the
  first `make`. The asset is now a reproducible source archive of the repository. `make release-check` builds it from
  the extracted archive alone, and the update tests install the real archive. The cursor themes' symlinks keep their
  targets in the archive, and every file is 0644 or 0755.
- Preserve existing CachyOS signing keys when key verification fails, and stop
  on keyring listing errors.
- Remove partial web-app icon downloads and create the app without an icon
  when curl or wget fails.
- Preserve legacy data trees when their directory overlaps the source checkout,
  and include them in live-install backups so rollback can restore them.
- Run live-install verification cleanup and chained EXIT handlers once on
  interruption, preserving signal exit statuses and caller-owned signal traps.

- Rapid overview card closes now launch independent commands so each requested
  window is processed even while an earlier close command is running.

- Dark presets (Dracula, Tokyo Night, Nord, and every other shipped dark theme) could render Thunar and other plain GTK apps
  light instead of dark (#348). `lyona-gtk-theme generate-all`, which builds each palette's `Lyona-<theme>` GTK theme, is an
  install-time step (`make install-system`'s `install-gtk-themes`); on any live system where that step has not run, or whose
  `themes.toml` grew a palette since, the generated theme genuinely does not exist, and `theme-apply.sh` fell back to a
  literal `gtk-theme-name=Adwaita-dark` -- a name recent GTK3/GTK4 has no theme by (the dark variant of Adwaita is the
  `gtk-application-prefer-dark-theme` hint, not a second named theme), so it resolved to nothing and rendered light
  regardless of the preset. `theme-apply.sh` now generates the one palette actually in use on demand when it is missing, and
  the fallback (when generation itself fails) is plain `Adwaita` with the hint already set, which is always available. A
  user's own GTK theme override (Settings > Toolkit) is unaffected either way -- it already won over the palette's choice,
  and still does, now that the generated theme is more often actually present to compete with it. New
  `make check-theme-apply-gtk-fallback` (5 cases: on-demand generation, no needless regeneration, a personalization override
  surviving both with and without the generated theme present, and the corrected fallback).

- A Settings pane can no longer be hidden forever by a read that never finishes
  (#76). Since the loading gate (S5-01) a pane stays hidden and disabled until
  every read it waits on has finished, with no upper bound, so one hung helper
  left it on "Loading settings..." for as long as it hung (the System pane can
  wait about 12 s on its own when a discovery watch is slow).
  `DeferredSettingsPane` now has a `loadingTimeoutMs` cap (5 s): when it passes
  with the pane selected and its component ready, the pane is presented with
  what it has. The fast path is unchanged. New stages in the responsiveness
  harness create a pane whose reads never finish and check that it is hidden
  until its cap and usable after; removing the cap fails them.

- `tests/test-quickshell-system-management-xvfb.sh` no longer races the
  discovery subscriptions. It asserted the native provider and state statuses
  (`available`) before waiting for each discovery domain to connect, so on a
  slower host they read `partial` and it failed in the full-suite CI image; it
  now waits for every domain first. Its D-3 check also asked
  `prepareDelegate(accounts-open)` once, straight after the timezone dispatch,
  and got the shared operation model's "busy" message when that was still
  settling; it now asks again until the D-3 reason appears, still requiring
  every attempt to be refused with nothing pending. It failed 4 of 4 runs in
  the CI container before and passed 5 of 5 after.
- `tests/test-quickshell-design-system.sh` checks the CI layout as it is now.
  It still expected the hosted `c-cpp.yml` job to name the `qml-validation`
  package profile twice, which stopped being true when that job became the
  desktop smoke test (it installs `ci-smoke`) and QML validation moved to
  `full-suite.yml`, so `make check` failed there. It now requires each workflow
  to take its packages from the right profile and to hard-code neither
  `quickshell` nor `qt6-declarative`.
- The Settings > System pane now waits for the update card's own reads (#77).
  Entering the section re-runs `updateModel.refresh()` and `refreshBackups()`,
  but the pane only waited on the system-management model, so the installed
  version and the "Available: ..." row could still change after the pane had
  presented. `UpdateModel` has a read-only `initialLoading` for its local
  reads (`versionProcess`, `backupsProcess`; not the network check) and the
  System pane's `dataLoading` includes it. This also corrects the Sprint 5
  entry above, which said those reads only happen at shell start. The
  responsiveness harness delays the version read past the System snapshot and
  checks the pane stays hidden until it finishes.

- A wallpaper preview reconcile that found something blocking it is now retried
  when that clears (#95). `tryReconcileWallpaperPreview()` leaves the request
  queued while the model is busy, a font change is running or another wallpaper
  action is in flight, but the only retry was `refreshWallpaperStatus()`, which
  runs on watcher events or when a status refresh was itself queued. If none
  came along, the preview stayed `failed` for good, which is what made
  `check-quickshell-settings-xvfb` fail intermittently at "wallpaper watchdog
  reconciliation" (also on `main`). `AppearanceModel` now retries when `busy`,
  `fontBusy`, `wallpaperBusy` or `wallpaperStatusBusy` clears. New
  `make check-quickshell-wallpaper-reconcile-xvfb` blocks the reconcile with
  each of those, releases it, and requires exactly one reconcile to start (it
  fails on the previous model, and removing any one handler fails its case); the
  settings test's final check now reports the state it saw instead of failing
  silently. The flake itself could not be reproduced on demand, so this closes
  the lost-retry path rather than proving it was the only cause.

- Settings > Bluetooth device rows no longer clip their address line at large
  text sizes. The row had a fixed height (`Theme.dp(68)`) while its two text
  lines scale with the font, so at 200 percent text with Noto Sans (a line
  height of about 1.36, against about 1.2 for the FreeSans fallback) the second
  line ran a few pixels past the row. The row now grows with its content, never
  below the old height. The responsiveness harness had passed only where the
  host's font is short, and failed in the full suite's CI image; its fixture now
  pins every `UiText` to Noto Sans's line height so a local run answers the same
  way as CI.
- `tests/test-seed-default-apps.sh` no longer depends on the host lacking a real
  Celluloid. Its "handler whose program is not installed" case only removed a
  stub from its own `PATH`, so on a machine with Celluloid installed (the full
  suite's CI image) the real one satisfied the check and the case failed with
  "a handler whose program is not installed was accepted". It now runs that case
  with a `PATH` of only the tools the script needs plus stub programs, after a
  control run proving the setup is sufficient.
- `scripts/ci-local.sh` fails loudly and cleans up after itself (#78). A failing
  `git ls-files` used to be hidden by a process substitution, so tar copied only
  `.git` and the run tested an empty tree; the file list is now written to a
  file, checked, and any files tar could not copy are reported. The build
  context and file list are removed by the EXIT trap even when `docker build`
  fails; the container has a unique name, `--init`, a `lyona-ci` label and
  `--rm`, and lives at most four hours, and the trap removes only a container
  this run started (a reused PID used to make it delete an older `--keep`
  container). Logs go in a `mktemp -d` directory instead of a predictable
  `/tmp` path, host-side reads skip symlinks a test left behind, and the usage
  text and CONTRIBUTING say the tool runs the tree's own code, for trusted
  branches only. It also works from a linked git worktree now: `.git` there is
  a one-line pointer file, so the container got no repository and every
  target that reads git history failed (`check-release-helper`: "not a git
  repository"); the shared repository is shipped as `.git` with the worktree's
  own HEAD and index.

- A tiled selected window no longer covers floating windows and popups
  (`dwm.c` `raiseselectedclient()`, from the "updating floating windows" work
  of 2026-08-29). Every restack raised the selected client above the floating
  clients it had just raised, and above popups an application had raised itself,
  even when the selected client was tiled. It now raises the selected client only
  where `restack()` itself does: when it is floating or the layout is floating,
  which is what that change needed so a selected window is not left under the
  floats. Found because `make check-xvfb-runtime` had failed since that commit
  (an override window raised by an application was buried after a layout
  change); the test now passes end to end, and gained checks that a floating
  window stays above a selected tiled one and that the selected window comes to
  the front in the floating layout.
- The System update UI test fixture (`tests/fixtures/system-update-ui-provider.py`)
  now answers the storage (`watch-mounts`) and security (`watch-units security`)
  watches that Sync Sprint 2 added. It rejected them as invalid arguments, so
  `make check-quickshell-update-ui-xvfb` had failed since the Sprint 2 merge even
  though every QML assertion passed.
- The full-suite workflow and `scripts/ci-local.sh` pick the installable packages
  with one `pacman -Slq` query instead of one `pacman -Si` per package (#79).
  For the 114 packages in the list the loop took 22 s in the CI image and the
  single call under a second, and both select the same 111 (the three multilib
  gaming packages are absent from the container's repositories either way). The
  workflow step was run as the workflow's shell runs it and the generated
  Dockerfile was built with a list of real, bogus and multilib names.

- The Gear Lever installer now verifies the Flathub remote before it installs
  (Sync Sprint 5 S5-02, ported from upstream `#334` `dd64bbf`, issue `#332`).
  It refused a `flathub` remote with the wrong URL already, but accepted one
  with signature verification disabled or one that was disabled, and did not
  check a remote it had just added. A new `scripts/dwm-flatpak-setup
  --user|--system` checks the official URL, `no-gpg-verify` and `disabled`
  (reading disabled remotes too), adds the official remote when there is none
  and verifies it again, and `scripts/install-gearlever` calls it right before
  `flatpak install`. Lyona adaptation: an app that is already installed exits
  before the helper, so a remote problem never makes an installed app report a
  setup failure. The tests script the `flatpak remotes` output in upstream's
  column format; that format was then checked against real Flatpak 1.18.2 in
  the CI image (it prints `disabled,no-gpg-verify` comma-joined, as parsed), and
  the helper refused an unsigned, a disabled and a wrong-URL `flathub` remote
  and added then verified the official one (#80).
- `check-deps.sh` now recognises every terminal `dwm-terminal` can launch
  (Sync Sprint 4 S4-05, ported in part from upstream `#255`/`902a138`). Its
  fallback list stopped at Alacritty, Kitty and st, so a machine whose only
  terminal was `warp-terminal` or `xterm` was reported as having none, though
  `dwm-terminal` and `dwm-diagnostics` accept both. When no terminal is found the
  hint recommends only terminals in the official repositories (Alacritty, Kitty,
  xterm); `st` and `warp-terminal` are AUR-only, so they are detected but not
  suggested, unlike upstream's wording. The `dwmterm` integration itself is
  declined: it is packaged in neither the official repositories nor the AUR
  (re-checked 2026-09-20), and promoting it to the first probe would make
  `dwm-terminal` miss on every launch. The default stays `alacritty`.

- `scripts/install-gearlever` now finds `dwm-flatpak-setup` with `CDPATH=''`,
  like the repo's other scripts. With `CDPATH` exported and a matching
  directory on it, `cd` printed a path, the helper lookup returned two lines and
  the helper was not found (exit 127), which `install.sh` only reports as a
  warning (#80). New case in `tests/test-install-gearlever.sh`.

- Fix two installer and session start-up problems (Sync Sprint 4 S4-04,
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md`, ported from upstream
  `#283`/`378f06e` and the autostart hunk of `44800ba`). `dev-sync-install.sh`
  no longer demands a dwm restart after a reinstall that leaves the running
  binary's bytes unchanged: reinstalling unlinks the running executable, and
  the old check treated that unlinked (`(deleted)`) file as a mismatch before
  ever comparing bytes, though `/proc/PID/exe` still exposes the inode.
  It now compares the bytes even when the file is deleted. Separately,
  `autostart.sh` runs `systemctl --user daemon-reload` before starting
  `wm-graphical-session.service` every time, instead of only after a failed
  start, so autostart exclusions an installer seeded after the user manager
  began apply on the very first login. The new dev-sync test uses a private
  child process running a deleted copy of a binary, never the host window
  manager, and registers its cleanup through `lib.sh`'s stack in place of
  upstream's hand-written trap. Both new assertions were confirmed to fail on
  the previous code. Upstream's `test-fedora-packages.sh` hunk is not
  applicable.

- `MountMonitorTests.gone()` in `tests/test-system-management.py` no longer races
  a process that exits while `/proc/PID/stat` is being read (#94). That read
  raises `ProcessLookupError` (ESRCH), which the helper did not treat as "gone",
  so `test_signal_cleanup_and_parent_death` errored about once in three runs in
  the full-suite CI container. New cases pin both outcomes (an ESRCH read counts
  as gone; a process that stays alive still fails).

- Fix `scripts/webapp-launch`, which never worked for a user-scoped browser
  install: unquoted brace expansion ran before tilde expansion, so
  `~/.local/share/applications` and `~/.nix-profile/share/applications` were
  never actually searched, only `/usr/share/applications`. The browser
  resolution was also unquoted (word-split a path containing a space) and
  parsed `Exec=` with a `sed` pattern that mishandled quoted or
  backslash-escaped values. Rewritten with proper quoting, spec-correct
  `Exec=` parsing, and URL validation. A bare `Super+A` ChatGPT launch now
  prefers an installed desktop app and falls back to the web app only when
  asked to, without risking recursion back through the launcher.
- Super+M (fullscreen) no longer shrinks windows when it returns to the floating
  layout (#83). `fullscreen()` switches to monocle and back with the layout
  switch, and since the floating-toggle change (S5-03) that switch shrinks
  every visible tiled window by 15% when it enters the floating layout, so a
  round trip from the floating layout came back at 85% of the monocle size.
  `setlayout()` now takes its shrink from a `shrink` flag: the key and button
  entry point still shrinks, `fullscreen()` does not. New case in
  `tests/test-xvfb-runtime.sh` (it fails on the previous build, and checks that
  an explicit switch still shrinks).

- Fix `dwm-settings-input`'s device scan silently reporting zero devices when
  `xinput --list --short` failed outright, instead of surfacing the failure.
  It now checks the command's exit status before parsing its output and
  exits with `die` on failure.
- `make check-xvfb-runtime` now turns its test's "skipped" exit status (77:
  Xvfb/xdotool missing) into success like the other Xvfb targets do.
  `make check-quickshell-settings-loading` does the same when python3 is
  unavailable, like the other dependency-dependent checks, instead of failing
  a plain `make check` on such a host (#82). A real failure still fails.

- Fix a race in `dwm-settings-appearance`'s inventory scanner: a named
  coprocess's PID and file-descriptor bookkeeping could be unset by bash
  before the caller read them, if the scan finished first. Replaced with
  process substitution, which captures its PID synchronously and keeps it
  valid regardless of whether the process has since exited. The scan also no
  longer inherits the parent shell's stdin.
- dwm no longer exits when an X client asks for an extreme aspect ratio
  (`applysizehints()`, an issue that predates Sprint 5). With a tiny maximum
  aspect and no minimum size the aspect clamp rounded a side to 0, the
  zero-sized `XConfigureWindow` came back as BadValue, and `xerror()` treated it
  as fatal, so any X client could end the session (#81). The result is now
  floored at 1x1. New `extreme-aspect` client mode and case in
  `tests/test-xvfb-runtime.sh`, which fails on the unpatched build.

- Document the command menu's `menu open|close|toggle|summon` IPC surface,
  which shipped undocumented since the fork (`tests/test-quickshell-command-menu.sh`
  asserted the documentation but nothing had ever satisfied it, so
  `make check` failed on a from-scratch checkout).

- The TOML parser no longer corrupts window rules or drops sections (Sync Sprint 12 S12-05, issue `#168`). In a
  multi-line array, a `{` inside a trailing comment (`{ class="a" }, # see {docs}`) opened a phantom table: a window rule
  with no class, instance or title, which matched every window and reset `isterminal`, `noswallow`, `isfloating` and
  `alwaysontop`, undoing earlier rules such as terminal swallowing. Comments are now stripped from array lines. Closing
  an array on the line of its last table (`{ ... } ]`) left the parser in array mode, so every later section, such as
  `[active] theme`, was lost; an array whose first table sat on the opening line lost the rest. `true` and `false` were
  read as `0.0` inside tables and as strings elsewhere, so `isfloating=true` did nothing; they now parse as `1` and
  `0`. A `#` after an escaped quote inside a string no longer cuts the string. dwm also skips any window rule with no
  class, instance or title and logs it. New `tests/test-tomlparser.c` (`make check-tomlparser`, part of `make check`),
  the first test of the parser itself, covers each case and checks that the shipped `hotkeys.toml`,
  `window-rules.toml` and `themes.toml` parse to exactly the tables they contain; `tests/test-dwm-config-fallback.sh`
  checks the rule skip in a running dwm.

- dwm always starts with working keys, and a config file can no longer hang it (Sync Sprint 12 S12-04, issue `#167`).
  An empty, all-comment or otherwise unusable `~/.config/lyona/hotkeys.toml` at login left dwm with no key bindings at
  all, not even quit, while the notification said "loaded defaults". dwm now loads the shipped default instead and says
  so; a file with entries but nothing dwm can bind counts as unusable. On a live reload it keeps the configuration it
  already had and now says "kept the previous config" instead of "loaded defaults". If neither the user file nor the
  default loads at startup, two built-in keys remain (Super+x opens `dwm-terminal`, Super+Shift+q quits). The TOML
  parser opens files without blocking and accepts only regular files up to 1 MiB, so a `hotkeys.toml` that is a
  symlink to `/dev/zero` (which kept dwm at about 54% CPU and stopped it managing windows) or a FIFO falls back to the
  default instead. A `tag_keys` tag outside 0-8 is skipped with a message instead of shifting by an out-of-range
  amount. A SIGUSR1 (reload) or SIGUSR2 (quit) that arrived just before dwm waited for input was not handled until the
  next X event; the handlers now also write to a pipe that the wait watches. New `tests/test-dwm-config-fallback.sh`
  (`make check-dwm-config-fallback`, part of `make check`); `tests/test-xvfb-runtime.sh` expects the live-reload
  message. `docs/src/troubleshooting.md` no longer says invalid TOML fails silently or suggests a `config.h` fallback
  that does not exist.

- Qt applications follow the selected palette when `qt6ct` or `qt5ct` is installed, and GTK 2 applications can find
  the generated theme (Sync Sprint 11 S11-06, upstream `#352`, app-theme half). `theme-apply.sh` used to write only
  `color_scheme_path` into the tool's config, and only if that config already existed; `qt6ct` ignores that path
  unless `custom_palette=true` (verified: with the path alone Qt reported its default light palette, with both keys it
  reported the generated Dracula colours), so installing the tool left Qt light on a dark desktop. It now sets both
  keys, creates a minimal `[Appearance]` config when none exists (`dwm-settings-theme` already snapshots both files,
  so a created one is removed on rollback), preserves every other key and section, points at the palette's own scheme
  (falling back to the tool's `darker.conf` for a dark preset with no generated scheme), and leaves the config alone
  on a runtime-only apply. `scripts/lyona-gtk-theme` now also writes `Lyona-<id>/qt/colors.conf` (the 21 QPalette
  roles, highlighted text picked by contrast, placeholder text readable at 3:1 or better) and
  `Lyona-<id>/gtk-2.0/gtkrc`, and the `check-install` inventory lists them. New tests: `check-app-palettes` (structure
  and contrast for all 15 presets), `check-qt-palette-xvfb` (the generated scheme really becomes Qt's palette under
  `qt6ct`, with a negative control for `custom_palette`), and `check-theme-apply-qt-palette` (the real
  `theme-apply.sh`; fails against the original). Without `qt6ct`/`qt5ct`, Qt already followed the generated GTK theme.
  Not verified: GTK 2 rendering (not installed here), `qt5ct` beyond its config (same keys, only `qt6ct` was run), or
  a rendered Qt app.

- Shell text is readable on hover and selected surfaces in every palette (Sync Sprint 11 S11-01, completes Sync Sprint
  6 S6-03 and issue `#116`, ported from upstream `#352`). The shell's hover surface came from the palette's
  `term_color8`, ANSI bright-black, which is a terminal foreground and not a UI surface, and hover text was the plain
  foreground on top of it. Computed from `config/themes.toml`, all 5 light presets and 6 of the 10 dark ones fell
  below 4.5:1 on hover, and Solarized Light's strong text on hover was 1.00:1. `Theme.qml` now derives a light hover
  surface from the light background (`lightHover()`), and picks each hover, focus, selected and action text role with
  `readableText()` and `readableTextOnSurfaces()`, which keep the palette colour when it reaches 4.5:1 and fall back
  to black or white otherwise (`luminance()` also reads a `#AARRGGBB` string). 13 components take upstream's patch
  unchanged and `LauncherResultDelegate.qml` and `ControlsWindow.qml` needed small hand merges. New `make
  check-quickshell-theme-contrast` loads the real `Theme` singleton for all 15 palettes (built with the key mapping
  read from `dwm-settings-appearance`, so it cannot drift), asserts 174 role/surface pairs at 4.5:1 with its own
  independent contrast maths, and checks a dark-to-light-to-dark switch in one process; against the original
  `Theme.qml` it fails 105 of the 174 assertions across 14 presets. Not verified by eye: check a light preset
  (Solarized Light, Catppuccin Latte) and a dark one on the launcher, control center, network and Settings surfaces.

- `tests/test-xvfb-runtime.sh` no longer raises a critical "dwm: bad config" notification on the real desktop (Sync
  Sprint 11 S11-04, upstream `#354` test half). The test writes a deliberately invalid `hotkeys.toml`, and dwm reports
  it through `notify-send`; the test's separate X display still inherited the caller's D-Bus session, so every run of
  `make check` on a live desktop showed a critical notification. A fake `notify-send` now goes first on dwm's `PATH`
  and logs its arguments, and the test asserts that a valid configuration emits nothing and that the invalid one is
  reported as `-u critical dwm: bad config hotkeys.toml: invalid config - loaded defaults`. dwm reports once per load
  (its file watcher and the test's `USR1` each reload), so the assertion is "at least once". No other test that
  launches dwm writes an invalid configuration.

- The cross-tag window overview's type-to-filter and close-from-card did nothing, and the popup logged
  `WindowOverview.qml: Unable to assign [undefined] to QString` and `TypeError: Cannot read property 'length' of
  undefined` as soon as the shell loaded (Sync Sprint 10 S10-01). PR #138 merged `WindowOverview.qml`,
  `OverviewCard.qml` and `OverviewFilter.js` but not the model half: `OverviewModel.qml` defined no `query`,
  `setQuery()` or `closeCard()` and never imported `OverviewFilter.js`. It now has `query`, `closingIds`,
  `visibleWindows` (the filtered list `groups` is built from), `setQuery()`, `closeCard()`, and clamps `selectedIndex`
  whenever the card list shrinks; `open()`/`close()` reset the query and pending closes. The same error failed
  `check-quickshell-queued-run-xvfb`, `-picom-model-xvfb`, `-settings-responsiveness-xvfb`, `-update-progress-xvfb`
  and `-wallpaper-reconcile-xvfb`, which load the real shell, so `make check` stopped at the first of them and never
  reached the rest. `tests/test-quickshell-overview.sh` now also fails when any member the overview QML reads off the
  model is not defined on it, which is the check that was missing.
- `check-quickshell-command-menu` had been failing since the overview popup landed (#135), which changed
  `shell.qml`'s launcher `onVisibleChanged` block from a one-line `if` to a block that also closes the overview; the
  test pinned the old one-line text. It now pins the behavior (opening the launcher closes the command menu and the
  overview) instead of the formatting (Sync Sprint 10 S10-02).
- `make check` never ran `check-quickshell-health-navigation-xvfb`, `check-quickshell-information-ui-xvfb` or
  `check-quickshell-health-xvfb`, although Sprint 2 and `ROADMAP.md` Phase 6 cite them as evidence; it now does. The
  root-only, container-only `tests/test-settings-display-security.sh` was referenced nowhere; it now has
  `make check-settings-display-security` (skips outside a container, exit 77 convention) and a `display-security` job
  in the manual **Full suite** workflow that runs it as root in a disposable `archlinux:base-devel` container (Sync
  Sprint 10 S10-03).

- The manual **Full suite** workflow passed on `main` at `90f20f1` on 2026-09-26 (https://github.com/technicks89/Lyona/actions/runs/36242445295): `make check`
  (including the 686 `tests/test-system-management.py` tests and `check-quickshell-overview-xvfb`), the new
  `display-security` job, and the clang build all green. It had failed on all three earlier runs (2026-09-21) and had
  not been run since; this is the first passing run since the workflow was introduced (Sync Sprint 10 S10-06).

- The cross-tag window overview (Sync Sprint 7 S7-01 through S7-03, issue `#350`) was broken end to end since
  `scripts/dwm-quickshell-state` and `DwmState.qml` gained a `windowStates`/percent-encoding rework: `client_snapshot()`'s
  awk script called `sanitize_class()` without defining it, a fatal awk error that crashed `windows=`/`apps=` output
  outright whenever any client window existed; `DwmState.windowsByTag()` and `OverviewModel.qml`'s own `groups` property
  both still read a `root.windows`/`root.dwmState.windows` property that had been renamed to `windowStates`, so both threw
  `is not a function`/`undefined` errors even once the crash above was fixed; and `DwmStateWindows.js`'s `groupByTag()` --
  the function `OverviewModel.groups` actually calls -- had been dropped entirely. `client_snapshot()`'s awk script also
  carried three literal duplicate copies of its `_NET_WM_NAME`/`WM_NAME` title-parsing rules, a harmless but clearly
  accidental leftover, now down to one. Finished the in-progress percent-encoding a `WM_CLASS` needs to survive this
  wire format's own `:`/`|` separators intact rather than losing information (unlike a title's own lossy space
  replacement): `sanitize_class()` now actually escapes `%`/`:`/`|` (order matters: `%` first, so the `%` its own
  escaping introduces is never re-escaped), restored consistently in both `client_snapshot()` and `window_class()`, and
  a new `DwmStateWindows.js` `decodeClass()` reverses it on the QML side (`DwmState.qml`'s `apps`/`class` parsing and
  `parseWindows()`'s `appClass`), the same safe try/catch pattern `Icons.qml`'s own `decodeIconPart()` already uses.
  `tests/test-quickshell-state.sh` had its own problems compounding all of this: two contradictory `expect 'windows=...'`
  blocks (one with a class value neither code path ever produced), a fifth `0xee` client window referenced by its
  live-`watch` assertions but never actually given a case in the xprop stub (silently falling through to a generic
  catch-all), and a live-title-update scenario that could never pass because only the stub's `-spy` branch reacted to
  its own touch-file signals, not the regular re-poll a real X server would also reflect after an actual property
  change. Rewritten to be internally consistent, with `0xee` now a real percent-encoding round-trip case, and two
  `check-shell`-failing shellcheck issues in the same file (an unused loop variable in three `for attempt in {1..100}`
  polling loops, converted to the codebase's own `i=0`/`while` idiom; a deferred single-quoted `cleanup_add` expansion
  that is correct by design, now annotated) fixed alongside it -- `make check-shell` itself was failing on `main`.
  `tests/qml/tst_dwm_state_windows.qml` gained matching coverage for `groupByTag()` and `decodeClass()` (9 new tests,
  6/6 mutations caught across both fixes). `tests/test-quickshell-overview.sh` (Sprint 7 S7-03's own structural-pin
  test, which had merged but never actually run since: its last assertion pinned `groupByTag()`'s old 3-argument
  signature, so it always failed silently) is fixed and grown four more pins that would have caught the `windowStates`
  rename and the undefined `sanitize_class()` immediately, including one that greps `client_snapshot()`'s own awk block
  specifically -- the exact per-invocation scoping mistake that let `sanitize_class()` compile fine as a whole file
  while still being undefined where it was actually called. Found by trying to build Sprint 8 on top of what `main`
  already had, not by a report -- every one of these was reproduced directly (a real awk crash, a real qmltestrunner
  `is not a function`, a real shellcheck failure) before being fixed, not inferred from reading the diff.

### Changed

- The ISO workflow (`build-iso.yml`) now creates the release tag itself. It asks whether the release is beta or main,
  checks that against `VERSION` in `config.mk`, builds the ISO, then creates the tag and the release through
  `scripts/lyona-release`. Every release starts as a pre-release. A main release becomes a normal release, and the
  latest, only when the new `promote-releases.yml` is run by hand for its tag. `scripts/lyona-release` gains
  `--prerelease`.
- The AUR policy is now "limit the AUR to where it is needed", not "no AUR" (decision D-27). Packages still come from
  the official repositories, or the CachyOS repository, whenever one can do the job. Each AUR use is listed in
  `docs/AUR-PACKAGES.md` and allowed by the guard, which fails on any other. The uses today are the `yay` helper, the
  legacy NVIDIA drivers, and the user's own `yay -Syu` from Settings. The guard is now `make check-aur-policy`
  (`tests/test-aur-policy.sh`); `make check-no-aur` still runs it.
- Smaller hardening (Sync Sprint 12 S12-18):
  - **Display setup:** a mode timing the X server reports is checked before it is written into the system Xorg
    configuration. A mode with extra tokens or a non-numeric field is refused.
  - **Notification history:** it is private, 0600 in a 0700 `~/.cache/lyona`, even when an older install left the
    directory world-readable.
  - **`webapp-create`:** it quotes the URL in `Exec=` as the desktop-entry spec requires, and its `wget` fallback
    fetches icons over HTTPS only.
  - **`install-mybash`:** it checks out a pinned, reviewed `mybash` commit instead of the latest one.
  - **`lyona-cachyos`:** it receives the CachyOS signing key by its full fingerprint, and accepts it only when the
    keyring shows exactly that one key.
- The live medium's installer now recommends the proprietary NVIDIA driver when it detects an NVIDIA GPU the current
  driver supports, with nouveau as the alternative. It is one image for every GPU (decision D-17a; Sync Sprint 12
  S12-17).
  - An older NVIDIA card keeps nouveau without a prompt.
  - Dismissing the driver prompt aborts the wizard, as every other prompt does. The proprietary driver is installed
    only when it is chosen.
  - The install summary says which driver each machine gets, and why.
- AGENTS.md, SPEC.md and `docs/RELEASING.md` now match the code (Sync Sprint 12 S12-17):
  - one image for every GPU;
  - per-screen panels;
  - Arch package names in SPEC 5.8, which still listed Fedora's;
  - citations of retired design documents now name a commit that holds them, and a contract test keeps them
    resolvable.
- `dwm-system-management` is now a short launcher over the `lyona_system_management` Python package, installed to
  `PREFIX/lib/lyona/python` (Sync Sprint 12 S12-16).
  - The package is 14 modules, one per domain, instead of one 10,379-line file. Behaviour is unchanged.
  - The package's docstring now says what the helper does, including the updates and settings changes it makes. The
    old one called it read-only.
  - Installs verify each module, and report one the release no longer ships. The pre-update backup includes the
    package.
- The shell's `settings` IPC target now has only the commands the desktop uses: `open`, `close`, `toggle`, `refresh`,
  `select` and `status`. The test suite's 159 getters and drivers moved to a `settingsTest` target, which the shell
  creates only when `LYONA_SHELL_TEST_IPC=1` (Sync Sprint 12 S12-16). `shell.qml` is 714 lines shorter.
- Privileged-helper consistency, the package map, and lint coverage (Sync Sprint 12 S12-15).
  - **System Health's privileged scan and repairs** go through a new root-owned helper,
    `libexec/lyona/dwm-system-health-root`, under its own polkit action (`com.lyona.system-health.manage`) with a
    specific prompt and an `exec.path` pin, like the display and update helpers. Before, `dwm-system-health` ran
    `pkexec` on itself from `/usr/bin`, with the generic prompt and no action of its own.
    - The helper accepts only `scan-system`, and `repair-system` with one of the listed repairs, a service verb
      (`start`, `stop`, `restart`, `enable`, `disable`) and a well-formed `.service` name. It runs the installed
      `dwm-system-health` with a clean environment.
    - The passwordless-`sudo` path is unchanged.
  - **Package names** that installers wrote out by hand now come from the shared map in `scripts/dwm-packages.sh`:
    - the live medium's postinstall: microcode, the NVIDIA, AMD and Intel GPU drivers, NetworkManager, and the
      QEMU/KVM guest tools;
    - `install-mybash` and `xscreensaver-setup.sh`.

    The same packages are installed as before, apart from NVIDIA (below). `tests/test-arch-iso-builder.sh` fails if
    the postinstall names one of them directly again.
  - **The live medium's NVIDIA option installs `nvidia-open`** (or `nvidia-open-dkms` with any other kernel). Arch
    dropped `nvidia` and `nvidia-dkms`, so the option had been failing with "target not found"; `make check-no-aur`
    caught it once the names were in the map.
    - The open modules need a Turing (GTX 16xx, RTX 20xx) or newer GPU, and the installer's driver prompt now says
      so. Older cards need the AUR-only `nvidia-580xx` and stay on nouveau.
    - The postinstall checks the card's PCI device ID first. On a GTX 10xx or older card it installs nothing and says
      why, so the card keeps nouveau: `nvidia-utils` blacklists nouveau, so the old behaviour left those cards with
      no working driver. Sprint 14 adds their drivers.
- `protonrestart` no longer kills unrelated programs that share a name with a Proton process (`reaper` is also
  REAPER, the audio workstation). It kills those names only when the executable is inside a Steam, Proton or Lutris
  install.
  - **`make check-shell` and `make check-format`** now lint every shell script under `scripts/`, found by its
    shebang. The hand-kept lists had missed 13, including the privileged `dwm-settings-display-root`. Those 13 now
    pass: five were reformatted, whitespace only, and `webapp-create` no longer hides command failures in `local`
    assignments.
- Resident watchers on one supervisor, S12-14 step 7 (Sync Sprint 12 S12-14).
  - The network monitor, the media watch, and Settings' display, input and notification watches run on the shared
    `WatchedProcess` component, which gains a per-line signal, instead of each owning a process and timers.
  - A Settings display, input or notification watch that exits while its section is open is now restarted after 3 s.
    Before, it stayed down until the section was reopened.
  - Watchers with their own restart or failure rules keep them, each with a comment saying why: the fallback audio
    watch, the Bluetooth monitor, the Picom and appearance-inventory watches, the dwm state bridge, and System
    management.
- One preview countdown in the shell, S12-14 step 6 (Sync Sprint 12 S12-14).
  - The five "reverts in N seconds" countdowns (theme, wallpaper, font and toolkit previews in Appearance, and the
    display and input previews) use one new component, `core/PreviewCountdown.qml`, instead of five hand-written
    timers. When each runs, and what happens when it reaches zero, is unchanged.
- One preview state machine for font and toolkit, S12-14 step 5 (Sync Sprint 12 S12-14).
  - The preview, keep, revert and automatic-rollback machinery of the Settings font and toolkit pages
    (`dwm-settings-font`, `dwm-settings-toolkit`) lives once, in the new `dwm-preview.sh` (in `PREFIX/lib/lyona`).
    That covers the mutation lock, the preview tokens, the rollback watchdog, expiry, and the atomic config exchange.
    The two helpers had 37 copies of these functions, identical but for their labels, so a fix in one never reached
    the other. Messages, state files and behaviour are unchanged.
  - The display, input, wallpaper and theme helpers have different state machines and keep their own.
- The scripts read `themes.toml` as dwm does, S12-14 step 4 (Sync Sprint 12 S12-14, D-20).
  - `theme-apply.sh`, `lyona-gtk-theme`, the Control Center and the Settings appearance provider read `themes.toml`
    through `lyona-toml`, dwm's own parser, instead of three separate awk readers and a Bash one. A file now means
    the same to all of them as to dwm. Before, for example, the Control Center missed `theme="dracula"` written
    without spaces.
  - **Behaviour change in Settings:** when dwm would apply a `themes.toml`, Settings no longer rejects it over
    something only its own stricter checker objected to. Four cases changed:
    - a header with trailing text (`[theme.dracula] trailing`);
    - an array closed on the line it opens;
    - an over-long line;
    - a duplicate theme section.

    Each is still reported, with its line number, but as a warning. Colour and completeness checks are unchanged,
    and a file dwm would not apply keeps its old verdict.
  - `dwm-settings-theme` still edits `themes.toml` line by line, keeping its layout. It now also checks, with dwm's
    parser, that the edited file selects the intended theme.
  - The ISO-build boot splash and console palette generators and the Makefile keep their own readers, because they
    run where `lyona-toml` may not be built yet. A test pins that they read the shipped file exactly as dwm does.
- `lyona-toml`, one TOML reader for scripts, S12-14 step 3 (Sync Sprint 12 S12-14, D-20).
  - A small tool built from dwm's own parser and installed in `PREFIX/lib/lyona`. `lyona-toml dump FILE` prints one
    entry per line (section, table index, key and value, tab-separated, with tabs and newlines escaped), and
    `lyona-toml get FILE SECTION KEY` prints one value, as dwm finds it. Step 4 moves the scripts' own parsers onto
    it.
  - **Fixed:** dwm keeps the first 512 entries of a TOML file and used to drop the rest without a word, so the themes
    at the end of a long `themes.toml` could vanish. The shipped file has 407 entries, so four or five extra themes
    were enough. dwm now logs `<file> has more than 512 entries; the rest were ignored`, and `lyona-toml` exits
    with status 4.
- One copy of the trust checks, S12-14 step 2 (Sync Sprint 12 S12-14).
  - `trusted_parent_chain` and `trusted_file`, which decide whether a file is safe to run with more rights than
    the caller, live in the new `dwm-trust.sh` (in `PREFIX/lib/lyona`). `dwm-settings-display`,
    `dwm-system-health`, `dwm-settings-provider` and `lyona-update` source it; five hand-written copies are gone.
  - The two root helpers, which source nothing at run time, keep a verbatim copy that a test pins to the library.
  - **Fixed:** `lyona-update` checked its root helper's own owner and mode but not the directories above it. It
    now refuses a helper in a directory an ordinary user can write to, like the other callers.
- XDG directories from one place, S12-14 step 1 (Sync Sprint 12 S12-14).
  - 29 scripts that computed `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME` and `XDG_CACHE_HOME` inline now
    call `lyona_xdg_dirs` from the new `dwm-xdg.sh` (in `PREFIX/lib/lyona`). It uses a set value only when it is
    absolute, as the XDG Base Directory spec requires.
  - **Behaviour change:** a relative `XDG_*_HOME` is now ignored everywhere, falling back to the directory under
    `HOME`. Most scripts used to take it relative to their working directory; `lyona-update` and a few Settings
    helpers already ignored it.
  - `autostart.sh`, the control center and the other helpers that must not stop without `HOME` use the lenient
    form, which leaves a directory empty instead of exiting.
  - Still inline, each with a comment saying why: `dwm-system-health`'s deny list, `lyona-install-verify.sh`
    (which works under `USER_HOME`), and three one-line wrappers.

- One runtime source for helpers, step 1 (Sync Sprint 12 S12-13).
  - The shared shell code the commands source (`dwm-paths.sh`, `dwm-utils.sh`, `dwm-packages.sh`,
    `dwm-watchdog.sh`, `dwm-simple-watch.sh`, `dwm-xsettings-config.sh`, `dev-sync-install.sh`) installs to
    `PREFIX/lib/lyona`, mode 0644, instead of `PREFIX/bin`. These files are not commands and no longer sit on `PATH`.
    `make install-system` removes the old copies from `PREFIX/bin`; `make uninstall` removes both.
  - A command finds the shared code beside itself in a checkout, and in `../lib/lyona` once installed.
  - `scripts/dev-sync-install.sh --check` verifies the libraries in `PREFIX/lib/lyona` and reports a copy left in
    `PREFIX/bin` as stale.
- One runtime source for helpers, step 5 (Sync Sprint 12 S12-13): a set `LYONA_DEV_SCRIPTS` is always visible.
  - `dwm-diagnostics` prints a "Runtime source" section naming it, or "not set".
  - `lyona-update check` adds `override\tdev-scripts\t<path>` (JSON: `devScripts`, `null` when unset).
  - Settings -> System shows a "Helpers: Development checkout" card with the path while it is set.
  - dwm logs `running autostart.sh from LYONA_DEV_SCRIPTS=...` each time it runs a session script from it.
- One runtime source for helpers, step 4 (Sync Sprint 12 S12-13).
  - `make install-user` (and so `lyona-update apply`) no longer copies `scripts/` and `config/` into
    `~/.local/share/lyona`, and removes the copies an earlier install left. Nothing reads them any more. Both trees
    were replaced wholesale on every install, so they held nothing of yours; the rest of `~/.local/share/lyona` is
    untouched.
  - **Migration:** if you ran a modified script from `~/.local/share/lyona/scripts`, run it from a checkout with
    `LYONA_DEV_SCRIPTS` set (see `CONTRIBUTING.md`).
  - `lyona-update` shares its verification and backup code with `scripts/dev-sync-install.sh` through the new
    library `lyona-install-verify.sh` in `PREFIX/lib/lyona`. `dev-sync-install.sh` is a checkout tool again and is
    no longer installed; the copy an earlier install put in `PREFIX/lib/lyona` is removed.
  - The live-install check verifies the shipped defaults in `PREFIX/share/lyona/config`, and reports a leftover
    per-user copy as stale, instead of comparing that copy with the checkout.
  - New backups no longer include `lyona-data.tar`. A rollback to an older backup still restores it as it is,
    because the version it restores runs its session from that copy.
- One runtime source for helpers, step 3 (Sync Sprint 12 S12-13).
  - `autostart.sh` and `autostop.sh` install to `PREFIX/lib/lyona`, and dwm runs them from there. They used to exist
    only in each user's copy under `~/.local/share/lyona/scripts`, so an account that never ran `make install-user`
    had no session startup at all. dwm no longer looks in `~/.local/share/lyona/scripts` or `~/.lyona`.
  - The shell runs every helper as the installed command on `PATH`. It no longer prefers a per-user copy for 23 of
    them.
  - Developers: set `LYONA_DEV_SCRIPTS` to a checkout's `scripts/` to run the session scripts, `theme-apply.sh`
    and the shell's helpers from it. No install sets it. dwm ignores it when running as root, and logs when it
    falls back to the installed copy of a script the override lacks.
  - dwm runs `theme-apply.sh` on a theme reload from beside its own executable (`PREFIX/bin`), or from the
    override.
- One runtime source for helpers, step 2 (Sync Sprint 12 S12-13).
  - The shipped default TOMLs (`hotkeys.toml`, `themes.toml`, `window-rules.toml`) install to
    `PREFIX/share/lyona/config`. dwm, `theme-apply.sh`, `dwm-settings-appearance`, `dwm-settings-theme` and the
    Control Center read them there, found from their own location, instead of from the per-user copy in
    `~/.local/share/lyona/config`. That copy is no longer read. A checkout run in place uses its own `config/`.
  - dwm logs where it found the defaults (`dwm: shipped defaults from ...`).
  - The appearance snapshot adds a `managed` record naming the shipped `themes.toml`, which the shell watches.
  - `dwm-controlcenter`, `dwm-keybinds` and `dwm-settings` no longer fall back to
    `~/.local/share/lyona/config/quickshell/shell.qml`; the managed shell is only in `~/.config/quickshell`.

- Overview close, hidden windows and the thumbnail tests (Sync Sprint 12 S12-12, issue `#175`).
  - Closing a window from the overview now asks it to close, as the close key does, so an application can ask about
    unsaved work or refuse. It used `xdotool windowclose`, which destroys the window without asking. dwm now handles
    the standard `_NET_CLOSE_WINDOW` request (what `xdotool windowquit` and `wmctrl -c` send). Before, dwm ignored it,
    so those tools did nothing under Lyona.
  - Every managed window is listed in the overview and the panel's task list. Windows whose `_NET_WM_PID` named a
    root-owned process were left out: any window could hide itself that way, and graphical tools run as root never
    appeared.
  - The window-preview tests run as part of `make check` (`make check-window-thumb-xvfb`,
    `make check-overview-thumbnails-xvfb`); no target ran them before. New `tests/test-overview-close-xvfb.py`
    (`make check-overview-close-xvfb`).

- Install and update correctness (Sync Sprint 12 S12-11, issue `#174`).
  - `lyona-update apply` checks the packages the new release needs, from the release's own package list, before it
    builds. A missing required package stops the update with nothing changed and prints the command to install it
    (`sudo pacman -S --needed ...`); a missing desktop package only warns. It used to install helpers that then
    failed at runtime.
  - `apply --file PATH --version V --sha256 HASH` installs with no network at all. Before, `--file` still looked
    the checksum up online, so the offline install its own error message suggested could not work.
  - The release checksum is taken from the asset's exact file name; the name used to be a pattern, where "." matched
    any character.
  - A rollback replaces the Quickshell config and the Lyona data directory whole, instead of unpacking the backup over
    them, which left behind files a newer version had added.
  - `install.sh` upgrades the system (`pacman -Syu`, shown) after enabling multilib, instead of a database refresh
    alone (`-Sy`), which left a partial upgrade before packages were installed.
  - `make install-user` no longer copies the polkit action templates into `~/.config/polkit`.
  - The ISO installer builds its credentials file with `jq` and hashes the password through stdin. A passphrase with a
    `"` broke the install, and one with a backslash escape silently became a different passphrase, which locked the
    user out.

- Screens turn off and the desktop locks when idle, by default (Sync Sprint 12 S12-10, issue `#173`, decision
  D-13). After 10 minutes idle the screen turns off (DPMS), and light-locker locks the desktop 5 seconds later;
  before, both were off by default, so screens never blanked. The Control Center's Power Settings card turns either
  off or changes the timeout. With no Control Center helper, autostart now applies the saved power settings the same
  way, or blanks at 10 minutes when nothing is saved, instead of always turning blanking off.
  - **Migration:** a choice already saved in `~/.config/lyona/power.conf` (`dpms_enabled`, `lock_enabled`) is kept.
    The new defaults only apply where nothing was saved.
  - The automatic lock needs LightDM; in a `startx` session the screen still turns off.

- Less needless work on events, and no processes left behind (Sync Sprint 12 S12-09, issue `#172`).
  - `dwm-status` sets the root window name to the power state only (`BAT 82% Discharging` or `AC`), and only when
    it changes. The unused volume half and its `pactl` watcher are gone. A `dwm-status` whose X server has gone
    away now exits instead of running on.
  - dwm runs `theme-apply.sh` on a config reload only when `themes.toml` changed (still at start-up and on
    `SIGUSR1`), not for a `hotkeys.toml` or `window-rules.toml` edit.
  - The unused dwmblocks support is removed, with its `popen("pidof ...")` in the event loop. A `hotkeys.toml`
    binding for `sigstatusbar` is now ignored as an unknown function.
  - `dwm-window-thumb` no longer adds a server round trip per captured row.
  - Every resident shell watcher now ends with Quickshell, a crash or SIGKILL included (`Commands.watchCommand`).
    Before, 12 of 20 processes lived on until logout.
  - The Settings display and input watchers no longer wake 10 times a second.
  - The display and input helpers no longer leave temporary files in `/tmp` when they fail or are stopped.
  - The tests keep their workspaces under `${DWM_TEST_TMP_ROOT:-$HOME/tmp}` and stop everything their sessions
    started. `make check-quickshell-qml` no longer leaves a folder behind on every run.
  - New `tests/test-dwm-reload-theme-xvfb.py` (`make check-dwm-reload-theme-xvfb`) and
    `tests/test-quickshell-watcher-lifetime-xvfb.py` (`make check-quickshell-watcher-lifetime-xvfb`), both in
    `make check`.

- The panel's dwm state bridge no longer rebuilds on every property event (Sync Sprint 12 S12-08, issue `#171`).
  `dwm-quickshell-state watch` (now bash) takes every event that arrives within 50 ms of the first into one rebuild,
  and keeps one `xprop -spy` per window, starting and stopping watchers only for windows that appear or go instead
  of restarting all of them on every client-list change. With 10 windows, a tag switch now causes one rebuild (was
  3 to 5), and opening 10 windows causes 10 (was 286, over a full core for several seconds). dwm writes
  `_DWM_FULLSCREEN_MONITORS` only when it changes and publishes a window's desktop only when its tags do. The shell
  skips state keys whose text is unchanged, so unchanged lists no longer rebuild their views, and the closed window
  overview no longer recreates a card per window on every update. With no windows open, the bridge no longer
  reports a phantom window named "found." or a status of "not found.". New `tests/test-quickshell-state-bridge-xvfb.py`
  (`make check-quickshell-state-bridge-xvfb`) and `tests/test-quickshell-state-model-xvfb.py`
  (`make check-quickshell-state-model-xvfb`), both in `make check`.

- The always-on shell watchers stop polling (Sync Sprint 12 S12-07, issue `#170`). `run_parent_bound`
  (`scripts/dwm-watchdog.sh`), which keeps `nmcli monitor`, `pactl subscribe`, `playerctl --follow` and the control
  center's power watcher tied to Quickshell, checked its parent every 0.25 s by running `sed`, `awk` and `sleep`:
  about 12 process starts and 4 wake-ups a second per watcher, for the whole session (the efficiency review measured
  1.7% of a core idle with the network watcher alone). A program child now runs under `setpriv --pdeathsig TERM`
  (util-linux), so the kernel ends it the moment its helper exits, however it exits; the loop that remains only
  covers Quickshell crashing without taking its helpers along, reads `/proc` with shell builtins every 5 s
  (`LYONA_PARENT_BOUND_INTERVAL`), and is bound to its helper the same way, sleep included. A Quickshell crash is
  now noticed within 5 s instead of 0.25 s. The media watcher is no longer restarted every 3 s for the whole
  session when `playerctl` is missing, and the network model debounces monitor bursts (300 ms, like Bluetooth's)
  and no longer drops a change that arrives while a snapshot is running. Each bound process
  checks, once the signal is armed, that its parent is still the one that started it, so a helper dying mid-start
  leaves nothing behind; a zero or malformed interval falls back to 5 s instead of spinning. Idle, the full shell's
  watchers now use 0.07% of a core over 30 s (1.70% before). New `tests/test-dwm-watchdog.py`
  (`make check-dwm-watchdog`), `tests/test-quickshell-watchers-xvfb.py` (`make check-quickshell-watchers-xvfb`) and
  `tests/test-quickshell-idle-watchers-xvfb.py` (`make check-quickshell-idle-watchers-xvfb`), all in `make check`.

- Updates keep your compile-time options (Sync Sprint 12 S12-02, decision D-18). `lyona-update` looked for `config.h`
  only next to its own scripts directory, so updates from Settings or from the installed command always built from
  `config.def.h` and silently dropped compile-time changes. It now builds with
  `${XDG_CONFIG_HOME:-$HOME/.config}/lyona/config.h` first, then a checkout's `config.h`, says which one it used, and
  names it if the build fails. `make install-user` copies a customised checkout `config.h` there once and never
  overwrites an existing one (an unchanged default is not copied). `docs/src/configuration.md` now leads with the TOML
  files as the way to customise and lists the few compile-time options `config.h` still holds; it still described
  `rules[]`, `keys[]`, `colors[]` and `autostart[]` in `config.h`, which no longer exist.

- The window overview now fades out before hiding, with immediate closure under reduced motion.
  Overview load tests enforce absolute CPU and timing budgets only with `DWM_OVERVIEW_STRICT=1`.

- A qualification ledger closes Sprint 10 (Sync Sprint 10 S10-07, issue `#147`,
  `docs/sprints/completed/SYNC-SPRINT-10-COMPLETION-AUDIT.md#s10-07-qualification-ledger-for-sprints-closed-with-hardware-checks-open`). Sprints 4, 5 and Phases 5 to 7 were left
  with checks that need real hardware, a real install, or elevated access (the Picom NVIDIA
  backend, fresh-install media defaults on both ISOs, a full privileged `lyona-update` run,
  Settings panes and floating toggles on a slow provider, a Flathub-remote refusal, a fresh
  LightDM login, a live PackageKit transaction, a live polkit denial, D-4's read-only
  `pacman.lck` check), and those closed milestones did not say so. Nothing here can run in this
  sandbox and none of it is done by this entry; the ledger table in the plan doc is the one
  place all of it is now tracked instead of implied-done by a closed issue. `docs/sprints/UPSTREAM-SYNC.md`'s
  Sprint 10 row and D-4's "Open decisions" row now point at it, and `TASKS.md` marks the sprint done
  on that basis.

- Clicking the empty part of the top bar closes the launcher, the command menu, notification history and the control
  center's utility windows as well as open panel popups (Sync Sprint 11 S11-03, upstream `#340` click-away half).
  `DwmPanel.qml` gets a background `MouseArea` that calls `popupRequested(root, "")`, and `selectPanelPopup()` already
  closes all of those for an empty id. Panel popups already dismissed on a bar click through their input grab
  (`tests/test-panel-popup.py` asserts it); the floating windows hold no grab, so they stayed open.
  `test-quickshell-panel-menus.sh` pins the `MouseArea` and the four closers. Not verified: an interaction test
  against the real `DwmPanel` (it needs eleven models), or that buttons in the bar still receive their own clicks;
  check by hand.

- Popups and notification cards are square, and the keyboard focus ring is 1 px (Sync Sprint 11 S11-07, decision D-10,
  upstream `#340` geometry half). `Theme.popupRadius` and `Theme.notificationAccentRadius` are `0`, so every surface
  built on `ShellSurface` (13 QML files) is square; `NotificationCard.qml` and `NotificationHistoryWindow.qml` take
  `Theme.popupRadius` instead of `largeSurfaceCardRadius`. `Theme.controlFocusBorderWidth` is now
  `controlBorderWidth`, so the focus ring matches the idle border (1 px, or 2 px in high-contrast mode, was 2 px and 3
  px) and focus is shown by the border colour alone. Controls inside a square popup (`controlRadius`,
  `largeSurfaceCardRadius`) keep their rounded corners. Five places apply `controlFocusBorderWidth` unconditionally as
  an emphasis border, not on focus (`PanelSlider.qml:83` and `AppearanceSettingsPane.qml` lines 361, 502, 737, 934),
  so they thin from 2 px to 1 px too; check them by eye. The accessibility pin for the focus width changed with it,
  and `test-quickshell-design-system.sh` now pins the three radius values.

- `PanelTooltip.qml`'s horizontal position is now a live property binding
  (Sync Sprint 6 S6-01, `docs/sprints/completed/SYNC-SPRINT-6-THEME-CONSISTENCY-AND-WINDOW-OVERVIEW.md`,
  small portable fix from upstream `#343` `2461027`), not only recomputed from
  `anchor.onAnchoring`, an event that does not necessarily fire on every
  geometry-relevant change. The clamping math moves to a small pure function,
  `PanelTooltipPosition.js`'s `clampedX()`, unit-tested directly
  (`tests/qml/tst_panel_tooltip_position.qml`, via `qmltestrunner`) instead of
  only through the six panel widgets that use `PanelTooltip`.

- Floating a tiled window now visibly changes it (Sync Sprint 5 S5-03, decision
  D-9, ported from upstream `#331` `2e77c11` and `#333` `841d3cd`).
  `togglefloating` used to float a window at its current tile size, so
  `Super+Space` seemed to do nothing. An explicit toggle (a key or button
  binding) now pops a tiled window out at 85 percent of its tile, centered and
  clamped to the monitor's work area through a new `shrinkfloating()`, as far as
  the window's size hints allow: a minimum size larger than the work area wins,
  and the window then starts at the work area's top-left corner and extends past
  it. Toggling back retiles it. Switching a
  monitor to the floating layout, from tiling or monocle, shrinks each visible
  tiled window the same way, once: choosing the floating layout again does not
  shrink them again, and `Super+T` retiles. Windows already floated
  individually, fixed-size windows, and fullscreen windows (other than fake
  fullscreen) are left alone, and mouse drags, which call `togglefloating` with
  no argument, keep their geometry. `tests/test-xvfb-runtime.sh` covers the
  toggle cycles, both layout transitions, individually floated and fixed-size
  windows and windows whose minimum size exceeds the work area; it gained a
  `Super+L` floating-layout key in its own hotkeys and `border`, `min-size` and
  `fixed` modes in its X client.

- Settings panes stay hidden until their data has loaded (Sync Sprint 5
  S5-01, `docs/sprints/SYNC-SPRINT-5-SETTINGS-LOADING-FLATHUB-FLOATING.md`, ported from
  upstream `#335` `709bcd0` and `4b0d438`; completes Lyona's `#315` work from
  Sprint 3). A pane used to fade in as soon as its component loaded, so cards
  still appeared and reflowed inside a visible pane while its first reads
  finished. `DeferredSettingsPane.qml` (now upstream's file) takes a
  `dataLoading` input from `SettingsWindow.qml` and keeps the pane invisible
  and disabled, behind a fixed "Loading settings..." message, until its
  component is ready and `dataLoading` is false; it then presents once, and
  later refreshes never hide controls again. Every model behind a pane reports
  its finite initial reads as a read-only `initialLoading` (never a resident
  watch subscription), and `SettingsModel` adds `displayActionBusy` and
  `inputActionBusy` so a preview-recovery read holds the Display and Input
  panes. Each queued-refresh flag (`snapshotPending`, `refreshPending`,
  `capabilityRefreshPending`, and the display, input, appearance, font,
  toolkit and Picom ones) now clears only after the process it queued has
  started, and no longer inside `onRunningChanged`, so there is no frame in
  which a refresh is about to run but nothing reports it. Lyona adaptations:
  the Appearance pane also waits on the toolkit provider and Picom (Lyona has
  no personalization provider), and upstream's `desktopUpdateModel` term is
  dropped because that git-`main` updater is declined (D-8). (Lyona's own update
  card is gated separately: see the System pane fix below.) The responsiveness harness now delays the
  display and input preview-recovery reads, the accessibility, panel and
  System-management reads and the notification policy, and asserts each pane
  stays hidden with an unchanged viewport until its data arrives, that no pane
  presents while one of its models is still loading, and that a queued flag is
  never cleared while nothing is running; the new
  `make check-quickshell-settings-loading` pins the wiring in the source.

- Stop depending on AUR-based packages, and audit the repository for any
  (`docs/AUR-PACKAGES.md`). The one package Lyona needed from the AUR,
  `xkbset` (sticky, slow, bounce and mouse keys and the AccessX shortcuts in
  Settings), is replaced by the in-tree `scripts/dwm-xkbset`: a Python helper
  over libX11's XKB calls, using `ctypes` like `dwm-cursor-reload`, so it adds
  no package. It speaks the subset of `xkbset` that Settings used, so
  `dwm-settings-input` and `dwm-settings-provider` only changed the command
  name and their messages; a checkout that has not been installed finds it
  beside the script. `xkbset` is dropped from the `desktop-optional` profile
  and from `check-deps.sh`. The AUR helper (`yay`) that `install.sh`
  bootstraps stays, by decision; no package Lyona installs uses it. All 113
  packages in the profiles and the live ISO resolve in `core`, `extra` or
  `multilib`. Two new checks: `make check-xkbset` runs the helper against a
  real X server and compares its masks with the system `XKB.h`, and
  `make check-no-aur` fails if an AUR helper installs a package, if anything
  but `install.sh` reaches the AUR, or if a profile names a package outside
  the official repositories. As a side effect the Settings xvfb suite no
  longer skips on hosts without `xkbset`.

- Qualify that missing optional components stay capability-scoped, and coalesce
  capability refreshes (Sync Sprint 3 S3-09, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  ported from upstream `#188`/`c8f574b` and `#191`/`4d776bc`, pre-survey gaps).
  A new `make check-phase5-optional-components` target and a combined
  optional-loss scenario in the Settings xvfb suite remove the wallpaper
  folder, Feh, cursor/icon/GTK assets, the Qt backend and Picom at once and
  check that only those capabilities degrade while the font and toolkit
  providers, terminal integrations, inventory watch and theme controls keep
  reporting what they did when healthy, then that everything recovers. The
  Appearance model now exposes wallpaper mutation and reset state and detail,
  and `shell.qml` gains read-only probes for them. Capability discovery
  requested while a provider run is in flight is queued as one follow-up
  run, and `capabilityById()` reports "Capability discovery is still
  refreshing" instead of a stale answer; the accessibility text-scale
  grouping from `#191` stays diverged by decision. The wallpaper preview
  watchdog now allows up to about one second (100 tries at 10 ms, was 20) to
  confirm its process identity, so a loaded machine no longer fails a preview
  that had started correctly.
  Lyona adaptations: upstream's personalization test is not ported because
  Lyona's toolkit has no delegate records; instead
  `tests/test-dwm-settings-toolkit.sh` checks that a missing `qt5ct`/`qt6ct`
  stays scoped to Qt, run against a PATH without them so it holds whether or
  not the host has them installed. The scenario probes `toolkit*` and the
  managed-font provider where upstream probed personalization, and the
  fixture now installs `dwm-settings-toolkit`, which it previously omitted.
  Fixture names follow Lyona's (`Lyona-nord`, not `Nordic`).

- Stop automatic theme-preview status retries once their bounded failure
  budget is exhausted (Sync Sprint 3 S3-09, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  ported from upstream `#183`/`e91d018`, a pre-survey gap): after more than
  three zero-remaining or unparseable `preview-status` reads Appearance stops
  polling and reports that rollback status needs a manual refresh. Opening
  Appearance or pressing Refresh still performs one explicit retry, and every
  definitive result (none, expired, failed, a positive remaining time, or a
  finished keep/revert/abandon) re-arms automatic observation. Applied
  unchanged.

- Keep the panel sharp under popups, and make shell surfaces usable at large
  text (Sync Sprint 3 S3-07 and S3-08, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  ported from upstream `#324`/`c44dae4` and the surface fixes of `#327`/`a5b829d`).
  Popups now start below the panel so a compositor can no longer blur the bar
  through the transparent click-away surface, and a popup taller or wider than
  the screen scrolls inside a clamped viewport instead of running off-screen.
  The Wi-Fi password dialog grows with its content, wraps its hint text, and
  scrolls when it would exceed the screen. Notification stacks, System Health,
  the Controls and Bluetooth windows and the panel icon glyphs size from the
  text scale; launcher, Wi-Fi and Bluetooth rows grow with their text instead
  of clipping it, the notification stack is clamped to the panel width and
  scrolls in its own viewport, and Health summary tiles wrap. Font sizes go through the new `Theme.scaledFontSize()` and the
  shell text scale accepts 0.75–2.0 (was 0.8–1.5). Status and rollback
  readiness for the wallpaper now list files by name and metadata only and
  never start an image decoder; the decode check moves to apply/preview.
  Lyona adaptations (decision D-7, amended 2026-09-20): geometry stays on
  `Theme.dp()` — upstream's `scaledSize()` is not ported, and the fixed
  pixel sizes it touched are wrapped in `dp()` instead. Upstream's
  desktop-typography port (`desktopFont*`, `applySharedTypography()`) is not
  taken because it needs a desktop font and text-size provider Lyona doesn't
  have; the managed shell font and its controls stay as they are. Upstream
  `68a0d1f` is not taken either: Lyona's default-wallpaper selection already
  decodes only a sample. `devicePixelRatio` was confirmed to be 1.0 at 144 DPI
  under Lyona's `QT_ENABLE_HIGHDPI_SCALING=0` launch, so no native-scale
  compensation is needed.
  `tests/qml/SettingsResponsiveness.inc` now renders these surfaces at 200
  percent text and checks that text stays inside its row, popups and the
  Wi-Fi prompt stay on screen and scroll, and the last notification's dismiss
  control is reachable.

- Settings > Appearance reads the Picom configuration once when nothing changed, not
  twice (#85). The watcher used to say `ready` right after starting `inotifywait`,
  before its watches existed, and the model answered every `ready` with a second
  `dwm-settings-picom status` (about 0.2 s of Python start-up) to close the gap; the
  compositor term of the pane's loading gate could flap false then true 150 ms
  apart. `dwm-settings-picom watch` now waits for `inotifywait`'s "Watches
  established." and says `ready<TAB>revision` with the configuration revision as of
  that moment, and `PicomModel` reads again only when that revision differs from the
  one it already holds (or the watcher could not give one, or the first read
  failed), so an edit made between the first read and the watcher going live is
  still shown. Covered by two helper tests in `tests/test-picom.py` (an edit right
  after `ready` is never missed) and the new `make check-quickshell-picom-model-xvfb`,
  which plays eight watcher scenarios against the real model and counts the reads:
  opening Settings went from 2 reads to 1 when nothing changed.

- Compact the Control Center and Settings detail pane (Sync Sprint 3 S3-04,
  `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`, ported from upstream
  `c3e9a18` "refactor(quickshell): compact control surfaces", open since the
  first survey): remove the Control Center overview's redundant "Launch"/
  "Desktop"/"Utilities" section headers and the Power page's duplicate
  status text lines (their information now lives in each row's own
  `detail`, which shows the remaining duration instead of a bare On/Off),
  tighten row heights via a new `compactRowHeight` token, margins, and
  spacing throughout, and shrink the Settings detail pane's header and
  capability cards to match.
  Lyona adaptations: `Theme.compactSpacing` already existed, so no new
  token was needed; every new pixel constant (`compactRowHeight`, the
  `PresetButton` height) is wrapped in `Theme.dp()`, matching this sprint's
  established convention; duration formatting uses Lyona's own
  `Theme.formatDuration()` (not upstream's local `root.formatDuration()`,
  which Lyona hoisted into `Theme.qml` earlier); the Auto Lock row keeps
  Lyona's own "Unknown" state for an unavailable lock backend alongside
  upstream's new duration-when-enabled behavior. Two `xdotool` click
  coordinates in `tests/test-quickshell-health-xvfb.sh` needed updating for
  the now-shorter rows; rather than porting upstream's own new coordinates
  (tuned to its own layout), the correct values for Lyona's real rendering
  were read directly off a live xvfb run instrumented with a temporary
  `mapToGlobal()` probe, then verified end to end against the genuine
  compacted UI.

- Reduce hosted CI to one Arch build and desktop smoke job
  (`tests/test-desktop-smoke-xvfb.sh`, `check-desktop-smoke-xvfb`): build
  dwm, then start the real managed Quickshell shell in a private Xvfb+dbus
  session and check its panel, the launcher's Super+R/Escape keys, and an
  application launch. Skip documentation-only pushes. The full Xvfb/Settings
  suite (`scripts/run-tests` / `make check`) stays a local check rather than
  a hosted CI job; local validation and independent review remain the merge
  gate. The previous full desktop suite, `clang-build`, and `quickshell-qml`
  hosted jobs are removed; `workflow_dispatch` now runs the same smoke job.
- Three of the test-harness coupling problems from #93 are fixed. `tests/test-quickshell-settings-loading.sh`'s pane count is
  derived from `SettingsModel.qml`'s `sections` list instead of a hard-coded `9`, so an added or removed section (with a
  matching pane) needs no test edit and a mismatched one is still caught. `tests/test-quickshell-appearance-model.sh` no longer
  restates the S5-01 pending-flag ordering rule with its own awk block; the settings-loading test's generic rule is the one
  place that checks it. `make check-xvfb-runtime` gained the case the issue named: a tiled window that only later gains a
  min==max hint (the existing "fixed" client is fixed from creation, so it is never tiled to begin with, and the
  `!c->isfixed` branch in `togglefloating` was unreachable). It pops out at exactly that fixed size and keeps its top-left
  corner, rather than being shrunk and recentred through `shrinkfloating`'s 85 percent the way an ordinary tiled window is
  (both produce the same 300x200 for a min==max client, since `applysizehints` clamps either way, so the position, not the
  size, is what the case actually has to check). Not done in this pass: the larger, more invasive change of replacing the
  harness's text-patching (blind `"dataLoading: "`/`"DeferredSettingsPane {"`/`"id: root"` replacement, the `core/UiText.qml`
  patch) with production test hooks -- a bigger surface better suited to its own follow-up than folding into this one.

- Open Settings full screen on the active screen, like System Health (Sync
  Sprint 3 S3-06 `#302`, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  upstream `#307`/`56ec27b`), and tighten its navigation rows, pane margins,
  capability cards, and display controls so more options remain visible
  without reducing the configured text scale. This supersedes the earlier
  1180x760-with-clamping window size from this same Unreleased section.

### Added

- A `recommended` or `full` install now includes Topgrade, which updates everything with one command (Sync Sprint 15
  S15-06, decision D-28).
  - **How it is built:** Topgrade is AUR-only on Arch, so its newest crates.io release is built with
    `cargo install --locked`; rerunning `install-topgrade` upgrades to the newest. It is built with `rustup` by
    preference, which sets up the stable toolchain (minimal profile) when none is set. Another Rust toolchain already
    installed, such as Arch's `rust`, is kept and its `cargo` used.
  - **When it runs:** last, after every step that needs `sudo`, with the `sudo` timestamp closed. On the live medium it
    runs after the install's passwordless `sudo` rule is removed.
  - **What it leaves:** the binary goes to `${CARGO_HOME:-~/.cargo}/bin`. Its build directory, and a crate cache it
    created, are removed.
  - **Opting out:** `--skip-topgrade` (or `DWM_INSTALL_TOPGRADE=false`) skips it. A failed build does not stop the
    install.
  - **Migration:** on an existing install, run `sudo pacman -S --needed rustup` (skip this if another Rust toolchain is
    installed), then `install-topgrade`.
- Settings > System can update packages and Flatpak apps in your terminal (Sync Sprint 15 S15-03 and S15-04, from
  upstream `#363`, decision D-26). Packages use `yay -Syu` when `yay` is installed, so AUR packages such as the legacy
  NVIDIA drivers update too, and `sudo pacman -Syu` otherwise. Flatpak updates the system and user installations each
  on its own. You see the tool's plan and confirm it yourself, and the result shown is the command's. The PackageKit
  preview stays beside it. The panel's count now includes pending Flatpak updates.
  - **Migration:** the terminal can float through a new default rule,
    `{ class="lyona-update-float", isfloating=1 }`. An existing `window-rules.toml` is not changed; add the rule to
    float it, as Settings explains.
- The panel shows an update icon with a count when updates are available (Sync Sprint 15 S15-02, from upstream
  `#363`). The count is the pending system packages, counted with `checkupdates`, plus one for a new lyona release. A
  click opens Settings > System, where updates are run. It checks a few minutes after login, every 6 hours by default,
  and on reconnecting. Settings > System sets the interval and whether the icon stays when everything is current. This
  adds `pacman-contrib` to the desktop packages.
- The live medium installs a working proprietary driver on older NVIDIA cards (Sync Sprint 14):
  - Maxwell, Pascal and Volta cards (GTX 750 to GTX 10xx) get the 580xx driver, and Kepler cards (GTX 600 and 700)
    the 470xx one. The card's device ID decides, from a table generated from NVIDIA's own list.
  - The driver comes from the CachyOS repository when it is available, and is otherwise built from a pinned, reviewed
    AUR PKGBUILD. That is the project's one AUR exception (`docs/AUR-PACKAGES.md`).
  - Fermi and older cards keep nouveau. Not yet tested on real hardware.
- Calendar and weather panel widgets (Sync Sprint 12 S12-20, upstream `#358`):
  - **Calendar:** click the clock for a month calendar, with keyboard navigation. It can be turned off, and has a
    `calendar` IPC target.
  - **Weather:** it shows the current temperature from Open-Meteo for a location you type in Settings, Appearance.
    It is off by default, and nothing is sent until it is turned on and given a location (decision D-19).
  - **How it fetches:** at most every 30 minutes, with units from the locale unless set. Failures show
    "Unavailable", with no retry loop.
  - **Bar Widgets:** both switches are in Control Center's Bar Widgets and in Settings. An existing
    `panel-widgets.conf` keeps its choices.
- Two overview tests (Sync Sprint 9 S9-03, S9-04): `check-overview-keyboard-xvfb` drives the popup with real key
  events and no mouse, and `check-overview-load-xvfb` runs it over 60 windows on 9 tags and checks the closed
  Quickshell CPU before and after opening, open, filter and navigation time budgets, and that the selection scrolls to
  the top and bottom. Measured up to 600 windows: the card list needs no virtualization. The tests exit 77 (skip)
  without xdotool, quickshell or a built dwm.

- The window overview is keyboard-operable, accessible and animated (Sync Sprint 9 S9-02, S9-03). Ctrl+W closes the
  selected card (from the popup and from the search box), a keyboard selection scrolls into view, each card is an
  accessible list item with the window title as its name and "Tag N, class, monitor M" as its description, the close
  button and search box are named, and the popup is a named dialog. Card colours are Theme tokens only, including the
  text roles, and state changes and the popup fade use Theme.animationFast/Normal, so they are instant under reduced
  motion. Fixes the monitor label, which never rendered on a multi-monitor setup because the card read a count nothing
  provided. Not verified: a screen reader, how the motion looks, or two real monitors.

- A layout switcher in the Control Center (Sync Sprint 11 S11-08, decision D-12, the layout half of upstream issue
  `#297`). The main page has a "Window layout" row of Tile, Floating and Monocle buttons; the current layout is
  highlighted and follows the hotkeys, and layouts stay per tag. It needed a small change to the dwm core: dwm
  publishes the selected monitor's layout for its current tag as the root property `_DWM_LAYOUT` (an index into
  `layouts[]`, written only when it changes) and takes a request through `_DWM_SET_LAYOUT`, which it reads, deletes,
  range-checks and applies with `setlayout()`; out of range and negative values are ignored. `dwm-quickshell-state`
  gains a `layout=` field, watches the property, and has a `layout <index>` command that sets it with `xprop`;
  `DwmState.qml` gains `layoutIndex` and `setLayout()`. An older dwm publishes nothing, so the buttons are disabled.
  Any local X client could already set root properties or send key events, so this adds no new capability. Tests: the
  dwm harness (`check-xvfb-runtime`) sets, ignores, consumes and per-tag checks the property and fails against the
  original `dwm.c`; `check-quickshell-state` covers the `layout=` field and command; `check-quickshell-panel-menus`
  pins the wiring and that the button list has one entry per layout in `config.def.h`. Not verified: the buttons under
  a real mouse, more than one monitor, or a `config.h` with different layouts (the button list is static).

- A window corner-radius slider in Settings > Appearance > Compositor (Sync Sprint 11 S11-09, decision D-12, the
  corner half of upstream issue `#297`). It sets Picom's `corner-radius` from 0 to 32 px through a new
  `dwm-settings-picom set-corner-radius <px> <revision>` action that follows `set-backend`: comments and formatting
  are preserved, a value in an included file is changed at its source, a stale revision is refused, a fractional,
  negative, non-finite or over-range value is refused, editing is refused while Picom runs with a command-line
  `--corner-radius`, and `0` removes the entry. `status` reports `corner_radius`, and its detail text notes that
  fullscreen windows stay square, per-window rules can override it and it does not combine well with
  `transparent-clipping`. `PicomModel.qml` validates and sets it and `PicomSettingsPane.qml` adds the slider with the
  same debounce as the opacity sliders. No dwm change. Picom itself does not type-check the value (`--diagnostics`
  exits 0 for a string), so the helper's own check is the guard. Tests: 5 new helper tests (56 in the file,
  mutation-checked) and a case in `test-picom-xvfb.py` that sets, replaces and clears the radius through the real
  helper and the real pane (fails when the model's command name is broken). Not verified: the rounding itself (Xvfb
  cannot composite), how Picom clips dwm's 1 px border at a rounded corner, or the slider under a mouse.

- A "Dependencies and Package Profiles" page in the book (Sync Sprint 11 S11-05, upstream `2a0e9b3`, written for
  Arch). `docs/src/dependencies.md` explains what the `core`, `recommended` and `full` installer profiles install, how
  the groups in `scripts/dwm-packages.sh` are composed, and lists every group's packages with its purpose;
  `install.md` links to it and `SUMMARY.md` includes it. The package lists were generated from the map, and
  `tests/test-arch-packages.sh` now fails if a package that `full`, `iso`, `terminal`, `lightdm` or the QML groups can
  install is missing from the page (verified by removing one). Upstream's page describes Fedora package names and an
  Astro site, so nothing was copied. Not checked: the mdBook build (`mdbook` is not installed here).

- Switching theme now tells already-running GTK 3 applications (Sync Sprint 11 S11-02, upstream `#351` live-broadcast
  half). `theme-apply.sh` writes `Net/ThemeName` (and `Net/IconThemeName`) into `xsettingsd.conf` next to the cursor
  keys, through the shared `xsettingsd_write_line()` writer, so the daemon reloads and applications such as Thunar
  repaint without a restart; the earlier `xfconf-query` call is not read by `xsettingsd`. Each line replaces its own
  previous line, other keys survive, a quote or backslash in the name is escaped, and a name containing a carriage
  return or newline, or over 1024 characters, is refused with a warning and the previous value is kept. The icon theme
  follows the same set, replace or remove rule as the GTK 2 branch. Upstream's dark-theme name resolution is not
  ported: Lyona generates its own `Lyona-<theme>` (S6-02) and already knows the name. `test-dwm-settings-theme.sh`
  covers the broadcast, replace-not-duplicate, escaping and rejection, and fails against the original
  `theme-apply.sh`. Not verified: a running GTK application actually repainting.

- Multi-monitor labels, type-to-filter and close-from-card for the cross-tag window overview (Sync Sprint 8 S8-02
  through S8-04, `docs/sprints/completed/SYNC-SPRINT-8-OVERVIEW-INTERACTION.md`, issue `#350`; the model half landed in Sync Sprint 10
  S10-01, see "Fixed"). `OverviewCard.qml` shows a monitor label only when more than one monitor is present; a search
  box in `WindowOverview.qml` narrows the cards by title or class through `OverviewFilter.js`'s `filterWindows()`
  (case-insensitive substring, the launcher's own convention); each card has a close button that sends
  `WM_DELETE_WINDOW` through `dwm-quickshell-state close` (`DwmState.closeWindow()`) and hides the card at once via
  `OverviewFilter.js`'s `excludeIds()`, without waiting for the next `_NET_CLIENT_LIST` update. A window that ignores
  the close request stays hidden until the popup is reopened. `tests/test-quickshell-overview-xvfb.sh` (new,
  `make check-quickshell-overview-xvfb`) loads the real `OverviewModel` and `WindowOverview` under Xvfb against a stub
  `dwmState` and asserts filtering, selection clamping, close-from-card, a window vanishing mid-use, and a clean
  reopen (22 assertions, mutation-checked against three broken models); real key presses and mouse clicks are not
  simulated, the model calls their handlers make are.

- `DwmState.qml` exposes the per-window list as `windowStates` and resolves each window to a tag and monitor through
  `DwmStateWindows.js` (`windowsByTag()`, `groupByTag()`) (Sync Sprint 7 S7-02,
  `docs/sprints/completed/SYNC-SPRINT-7-OVERVIEW-FOUNDATION.md`, issue `#350`), covered by `tests/qml/tst_dwm_state_windows.qml`.
  Recorded here after the fact: the original PR (#134) carried no changelog entry.

- A cross-tag window overview popup (`config/quickshell/overview/`): one card per open window grouped by tag, click to
  switch tag and focus the window, Escape or click-away to close (Sync Sprint 7 S7-03,
  `docs/sprints/completed/SYNC-SPRINT-7-OVERVIEW-FOUNDATION.md`, issue `#350`). Recorded here after the fact: the original PR (#135)
  carried no changelog entry.

- Keyboard navigation for the cross-tag window overview (Sync Sprint 8 S8-01,
  `docs/sprints/completed/SYNC-SPRINT-8-OVERVIEW-INTERACTION.md`, part of the cross-tag window overview, issue `#350`): the exact
  `Keys.onPressed` shape `LauncherWindow.qml` already has (arrows/Home/End move the selection, Enter activates it;
  Escape already closed the popup since S7-03). `OverviewModel.qml` gains `selectedIndex`, `flatCards` (the tag-grouped
  card list flattened into keyboard-navigation order, using a new `flatIndex` `DwmStateWindows.js`'s `groupByTag()` now
  assigns to each window in render order), `selectRelative()`/`selectAbsolute()`/`activateSelected()`. The wrap-around
  and clamping math itself lives in a new pure library, `OverviewSelection.js` (`.pragma library`, the same split
  `PanelTooltipPosition.js` and `DwmStateWindows.js` already established), unit-tested directly via
  `tests/qml/tst_overview_selection.qml` under `qmltestrunner` rather than only through `OverviewModel.qml`, which
  cannot be instantiated live there (it imports `Quickshell`, unavailable outside a real Quickshell process). The
  selected card gets a visible highlight, the same `Theme.menuSelectedBackground`/`controlSelectedBorder` styling
  `LauncherResultDelegate.qml`'s own `selected` state already uses, distinct from mouse hover since the two can
  disagree (arrow keys move the selection without the mouse moving). Multi-monitor label polish and the
  window-closes-while-open edge case remain the rest of S8-02, not this item.

- `scripts/dwm-quickshell-state` gains a `windows=` field alongside `apps=` (Sync Sprint 7 S7-01,
  `docs/sprints/completed/SYNC-SPRINT-7-OVERVIEW-FOUNDATION.md`, part of the cross-tag window overview, issue `#350`): one entry per managed
  window (`id:desktop:class:title`), never deduplicated by class the way `apps=` is for the panel's running-apps row, which
  it leaves untouched. Adds both title atoms (`_NET_WM_NAME`, preferred, and `WM_NAME` as the fallback) to the same per-window query
  `apps=`/`occupied=` already make, so this rides the existing `watch` loop for free rather than adding a new round trip.

- `scripts/ci-local.sh` runs the "Full suite (manual)" workflow's job in a local
  Docker container (see `CONTRIBUTING.md`): the same base image, package set
  and unprivileged runner, on a copy of the working tree, so a CI-only failure
  can be found and fixed without a push. `--each` runs every target of the
  `check` recipe separately and lists all failures in one pass, where `make
  check` stops at the first. Running it found and reproduced the failure below.

- Desktop update experience (Sync Sprint 4 S4-06,
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md`, decision D-8: upstream's
  mechanism for `#318`-`#323` is declined because `lyona-update`'s signed
  release tarballs already cover it, and only its user-facing ideas are ported).
  Progress is now visible outside Settings and survives the Quickshell restart
  an apply causes: a **progress popup** under the panel shows the current step
  with a **View log** button, and a **panel indicator** next to the battery
  brings the popup back after **Hide**. When the shell restarts mid-update both
  reappear by themselves, still in progress or showing how it ended. Only news is
  shown: a finished update does not reappear at a login ten minutes later, and a
  status left "in progress" by a crash more than an hour ago does not spin
  forever. A successful update dismisses itself after 20 seconds; a failed one
  stays until dismissed. `lyona-update` now sends a desktop **notification**
  when an apply or rollback ends (critical, and naming the log, for a failure),
  from the same place it writes the terminal status, and only after Quickshell
  has been restarted so the notification reaches the new shell rather than the
  one being replaced. Declining the confirmation prompt is not announced as a
  failure. **Update log:** the plan assumed `lyona-update` already wrote a log;
  it did not (the model only held the output in memory, which the restart
  destroys), so each apply or rollback now writes `update.log` with its full
  output, readable only by its owner and replaced on the next run, while a dry
  run keeps the previous log. The model reads at most the last 64 KiB, cut at a
  line boundary, and **Settings > System** has a matching **View update log**.
  Nothing new was needed for "one authorization per update": apply asks once
  (its two privileged call sites are release versus checkout mode) and rollback
  once, and a step that ran and failed is not retried through a second prompt;
  that is now pinned by a test. Issue `#311`'s acceptance was re-verified against
  `tests/test-lyona-update.sh`: up to date reports `current`, outdated reports
  `behind` and offers it, an unreachable network reports `offline`, and
  deferring leaves the install record, backups and `update.conf` unchanged,
  which had no test until now.
  Lyona adaptations: the popup is centered under the panel like the notification
  stack (so it needs no new dwm window rule) instead of a window of its own, the
  new tests never run a real `notify-send`, and the mechanism-side upstream
  commits are recorded as covered in `docs/sprints/UPSTREAM-SYNC.md`.
  Verified by `tests/test-lyona-update.sh` (log, notifications, defer,
  authorization count) and the new `tests/test-quickshell-update-progress-xvfb.sh`,
  which runs an isolated copy of the shell against real status and log files and
  was mutation-checked four ways.


- Icon themes and first-login theme convergence (Sync Sprint 4 S4-03,
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md`, ported from upstream
  `#301`/`69240ea`; `#328`/`d4c6d89` recorded as not needed): the `theme`
  package profile now includes `adwaita-icon-theme` and `papirus-icon-theme`
  next to `dconf` (all in official `extra`, and on the live ISO, which now
  also carries `dconf` for first-login theming), so GTK applications have
  icons on a fresh install. `make install-user` now runs `scripts/theme-apply.sh`
  before recording the install, so first login already has the selected theme
  applied instead of waiting for a manual theme change. A failure there is a
  warning rather than an aborted install. The ISO package list is now the union
  of the `required`, `desktop`, `theme`, `media` and `iso` profiles.
  Upstream `#328` fixed `xsettingsd` inheriting an installer's lock descriptors
  through `dwm-xsettings`. Lyona has no `dwm-xsettings`, `theme-apply.sh` never
  starts `xsettingsd` (it edits its configuration and sends `SIGHUP`;
  `autostart.sh` starts it at login and already closes the descriptors it
  owns), and no install path holds a lock, so the plan's Python launcher wrapper
  was not ported. That was checked, not assumed: the real script was run under
  a held lock with real `gsettings` and `xfconf-query` on a private D-Bus
  session, the lock was free afterwards and no process held it. The new
  `tests/test-theme-apply-install-lock.sh` (in `check-appearance`) pins this and
  fails if `theme-apply.sh` ever launches the daemon with an inherited lock.

- Media and image defaults on fresh installs (Sync Sprint 4 S4-02,
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md`, ported from upstream issue
  `#308` and the fixes `#317` and the MIME hunk of `c679937`): the recommended and
  full install profiles now install Celluloid, mpv, and sxiv (all in official
  `extra`, and on the live ISO too), and a new `scripts/seed-default-apps.sh`
  makes Celluloid the handler for audio and video, sxiv the handler for images,
  and, when Thunar is installed, Thunar the handler for folders on a fresh
  account. It runs before Gear
  Lever, which writes its own AppImage MIME preference file, and does nothing
  when a `mimeapps.list`, a desktop-specific `*-mimeapps.list`, or a legacy
  `defaults.list` already exists. Every handler is validated before anything is
  written, the file is published atomically, and a preference written while the
  script runs is kept rather than replaced. Settings > Defaults now lists menu-hidden
  handlers such as sxiv (its desktop entry sets `NoDisplay=true`), which used to
  be excluded, while still excluding disabled entries and missing executables and
  keeping menu-visibility filtering for the browser, file-manager and terminal
  roles. GIF, BMP and TIFF join the supported image types.
  Lyona adaptations: upstream's browser seeding is dropped (Lyona does not ship
  Brave), the seed runs inside the recommended branch of `install.sh` just before
  Gear Lever instead of moving the Gear Lever block, and the ISO package list is
  now the union of the `required`, `desktop`, `media` and `iso` profiles. `python`
  and the four new packages were checked against the official repositories with
  `make check-no-aur`. The `.desktop` IDs were confirmed from the shipped Arch
  packages (`sxiv.desktop` sets `NoDisplay=true`; Celluloid is
  `io.github.celluloid_player.Celluloid.desktop`). Not yet verified: the
  acceptance in the sprint doc that a fresh ISO install (standard and NVIDIA) and an
  existing-system `install.sh` both open `.mkv` in Celluloid and `.png` in sxiv
  from Thunar, and still do after logout and reboot, which needs real installs.

- The application launcher hides desktop entries scoped to other desktops (#104,
  ported in part from upstream PR #340). `scripts/dwm-quickshell-launcher` now
  reads `OnlyShowIn` and `NotShowIn` and compares them with the tokens of
  `XDG_CURRENT_DESKTOP` (a Lyona session exports `X-DWM` and `dwm`; unset means
  the same), so other environments' preference panels, such as the XFCE panel
  settings that Thunar pulls in, no longer appear. Any one matching token is
  enough, the comparison is case sensitive, an empty `OnlyShowIn` shows the
  entry nowhere, and GLib-compatible ordered token handling checks
  `OnlyShowIn` before `NotShowIn` for each token (falling back to the existing
  behavior when no token matches). A key inside an action group never scopes
  the whole entry. Opening a panel popup now also closes the launcher, the
  notification history and the Control Center utility window instead of
  leaving them open behind it. The rest of upstream's PR (screen-sized
  click-away windows, square corners, 1 px focus borders) was declined and
  Lyona keeps its behaviour. New cases in `tests/test-quickshell-launcher.sh`
  and `tests/test-quickshell-command-menu.sh`.

- Configuration-backed Picom controls (Sync Sprint 4 S4-01,
  `docs/sprints/SYNC-SPRINT-4-COMPOSITOR-DEFAULTS-RELEASE.md`, ported from upstream
  `#312`/`#313`/`#314`, closing upstream issue `#309`): **Settings > Appearance >
  Compositor** now has foreground and background opacity sliders, a backend
  selector (Automatic, XRender, GLX, experimental EGL) and start/stop, driven by
  the Picom configuration file instead of process polling, so the controls no
  longer appear and disappear. The new `scripts/dwm-settings-picom` (Python,
  JSON protocol 1) edits `picom.conf` while preserving comments, unrelated
  settings and included files, validates before publishing, keeps the ten most
  recent backups and rolls back a failed activation. Automatic picks GLX for an
  accelerated Intel/AMD renderer and XRender otherwise (NVIDIA adds
  `--xrender-sync-fence`), retrying XRender once if automatic GLX fails to start.
  Autostart, the Control Center's Restart Picom and Toggle Compositor, and
  `theme-apply.sh` all go through the helper, so the backend no longer differs
  between login and a manual restart (the Control Center used to start Picom
  without `--backend`); theme changes reapply opacity without storing it in
  themes. The old process watcher and its `dwm-settings-appearance
  watch-compositor` command are gone, and the compositor inventory and
  integration now report "controls use its configuration file". `python` is now
  listed in the `desktop` profile and the live ISO because login starts the
  compositor through the helper.
  Lyona adaptations: state, backup and include paths use `lyona`, not
  `dwm-titus`; every new pixel constant in the pane uses `Theme` tokens.
  **Race fixed beyond upstream:** the helper's `picom --diagnostics` status probe
  claims the compositor selection for a moment, so a Settings refresh landing
  during `start` made Picom refuse with "Another composite manager is already
  running". `launch()` now waits up to two seconds for that owner to release
  the selection and retries up to three times, while a real second compositor
  (which keeps the selection) still fails immediately. The Picom runtime test
  failed in four of six runs before this and passes six of six after, and three
  new unit tests cover the retry, the real-second-compositor case and the bound.
  Not yet verified: the NVIDIA image (`auto` should resolve to XRender with
  `--xrender-sync-fence`, and `picom --diagnostics` must work without a running
  compositor on the proprietary driver) needs a check on real hardware, to be
  recorded in `docs/evidence/`.

- Polish the Power menu, Settings, cursor updates, tray, and Quick Actions
  (Sync Sprint 3 S3-06, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`, ported
  from upstream `#307`/`56ec27b`, closing issues `#302`–`#306`, plus the
  focused-screen hunk from `44800ba`): Power menu labels simplify ("Log Out"
  → "Logout") and unavailable actions stay selectable so choosing one can
  explain why, instead of just disappearing from tab order. Settings opens
  fullscreen on the focused screen like System Health — reversing this same
  Unreleased section's earlier 1180x760-clamped window size. Appearance now
  scrolls vertically without diagonal drift or overscroll bounce. The system
  tray hides Blueman's redundant icon while keeping the Bluetooth widget
  itself. Quick Actions gains Self-Heal, running a user-configured script in
  a terminal with its progress and any authorization prompts visible; with
  no script configured it explains that rather than silently doing nothing
  (decision D-6: upstream parity, no default script ships, not auto-wired to
  `dwm-system-health`'s own repair flow — filed in `ROADMAP.md` Future
  Evaluation). Cursor theme/size changes now take effect immediately: a new
  `scripts/dwm-cursor-reload` (ctypes against libX11/libXcursor/libXfixes,
  no new Python dependency) replaces named cursors already held by existing
  X11 clients, and the choice is published through xsettingsd for GTK
  applications, without requiring a reboot or re-login.
  Lyona adaptations: Lyona has no `dwm-xsettings`, so cursor publication was
  built on top of `scripts/dwm-settings-display`'s existing DPI xsettingsd
  writer instead of a separate daemon-lifecycle helper — its atomic,
  symlink-safe write-and-reload logic is now a small shared, sourced
  function (`scripts/dwm-xsettings-config.sh`) so both DPI and cursor keys
  can edit the same `xsettingsd.conf` without clobbering each other, verified
  directly: writing a cursor key preserves an existing `Xft/DPI` line and
  vice versa. `scripts/theme-apply.sh` calls the new
  `scripts/dwm-cursor-reload` after applying a theme; since Lyona's
  theme-apply.sh has no upstream `STRICT_PERSONALIZATION`/`XSETTINGS_HELPER`
  concept, a failed live cursor refresh logs a warning rather than failing
  the whole apply, matching this script's existing tolerant style for other
  best-effort desktop-integration steps (gsettings, xfconf-query). Verified
  live against this sandbox's real X11 session: `dwm-cursor-reload` updates
  73–122 named cursors across runs with no errors, and the full X11
  cursor-replacement/rollback round trip (`tests/test-cursor-reload.py`,
  ported minus the `dwm-xsettings`-specific XSETTINGS-publication half,
  which doesn't apply) passes end to end under `xvfb-run`, matching the
  ported `check-cursor-reload` Makefile target. Caught and fixed along the
  way: `tests/test-dwm-settings-theme.sh`'s real `theme-apply.sh` calls were
  unintentionally reaching this sandbox's real DISPLAY, since the tests
  never explicitly isolated it, which would have live-mutated real cursor
  state on every run wherever DISPLAY happens to be set — the whole file now
  defaults `DWM_APPEARANCE_CURSOR_HELPER` to a no-op, matching a similar
  isolation fix upstream made independently in `tests/test-install-preservation.sh`
  (also ported).
- Reduce Settings startup work and readiness (Sync Sprint 3 S3-05,
  `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`, ported from upstream `#291`
  (Settings half of `d359a4f`), `#294`/`080b39e`, and Lyona's own fix for
  open issue `#315`): every Settings pane is now lazily loaded through a new
  `DeferredSettingsPane.qml` (`Loader { active: visited }`) that stays
  instantiated once visited, so switching sections preserves drafts, scroll
  positions, and each pane's own operation model instead of recreating it;
  `SettingsModel.qml` skips re-activating an already-selected section (three
  call sites) and opens with a new, narrower `refreshCapabilities()` instead
  of a full `refresh()`, since `activateSection()` already refreshes the
  newly-selected section on its own. `InputSettingsPane.qml`'s label column
  now wraps instead of pushing controls off-screen for long labels.
  `scripts/seed-autostart-overrides.sh` now strips stray `X-DWM`/`dwm`
  tokens out of a vendor entry's `OnlyShowIn` (which otherwise silently wins
  over `NotShowIn` and defeats the exclusion after a user-service restart
  reseeds it) and refuses to scope an entry that has both keys, rather than
  producing an ambiguous result.
  For open issue `#315` (no upstream fix; Lyona's own implementation):
  `DeferredSettingsPane` reserves the pane's layout space and shows a
  "Loading…" placeholder while its `Loader` is still async-instantiating,
  then fades the real content in (`Theme.reducedMotion`-aware), instead of
  popping in and reflowing the window on first visit.
  Lyona adaptations: `refreshCapabilities()` and its `capabilityRefreshPending`
  debounce didn't exist in Lyona yet (upstream had already split them out of
  `refresh()` before Sprint 3's own scope) — added them as the minimal
  dependency this port actually needs, without porting the unrelated
  `capabilityById()` staleness guard that came bundled with them upstream,
  since nothing in this diff touches that function. New
  `tests/test-quickshell-settings-responsiveness-xvfb.sh` (with
  `tests/fixtures/settings-responsiveness.py` and
  `tests/qml/SettingsResponsiveness.inc`) verified passing end to end against
  the real `quickshell` runtime. Upstream's `#295`/`8df119c` (a race fix for
  a "restart quickshell, verify notification policy persisted" test) was
  **not ported**: that test scenario doesn't exist in Lyona, which already
  tests notification-policy persistence a different, race-free way (through
  `ipc`-polled `policyState` assertions in
  `tests/test-quickshell-large-surfaces-xvfb.sh`, tracing back to Lyona's own
  history rather than upstream's `#204`) — there is nothing for the fix to
  apply to. `.github/PULL_REQUEST_TEMPLATE.md`, `AGENTS.md`, `CONTRIBUTING.md`,
  `TASKS.md`, and `docs/PRE-P7-MAINTENANCE.md` changes were not ported
  (review-process wording and Lyona's own separately-maintained planning
  docs).
- Hide the Docked/Undocked automatic-layout controls when no system battery
  is present (Sync Sprint 3 S3-03, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  upstream issue `#310`, still open upstream — no upstream code exists, this
  is Lyona's own implementation): `scripts/dwm-settings-display-profiles`
  gains `system_battery_present()`, reading
  `/sys/class/power_supply/*/{type,scope}` and treating only `type=Battery`
  with a `scope` other than `Device` (or no `scope` file, for older ACPI
  drivers) as a real system battery — peripheral HID batteries (mice,
  keyboards) report `scope=Device` and are excluded, matching the issue's
  acceptance criteria exactly. `status()` reports the new `battery` field and
  returns early (empty profiles) when it's false. Settings' new
  `automaticDisplaysRelevant` property binds the whole "Automatic layouts"
  section's visibility to that field. Verified against this sandbox's real
  `/sys/class/power_supply`, which holds exactly the peripheral case the
  issue calls out (a `hidpp_battery_18` wireless-mouse battery,
  `scope=Device`): `system_battery_present()` correctly excludes it and
  reports `battery: false`.
- Add explicit Docked and Undocked automatic display layouts to Settings
  (Sync Sprint 3 S3-02, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`, ported
  from upstream `#290`/`6b7548b`): a new unprivileged
  `scripts/dwm-settings-display-profiles` (Python) edits autorandr's `mobile`
  (Undocked) and `docked` profiles without ever applying a layout — autorandr
  itself applies it at login/hotplug. Settings gains saved-layout previews,
  detected/currently-applied status, draft editing (Edit saved/Create draft),
  and confirmed saves with backups, alongside the existing manual "Saved
  layouts" (named, privileged Use-at-next-login) controls, which this does
  not touch. Confirmed saves merge `set,crtc` into autorandr's
  `skip-options` so session-specific CRTC assignments and output properties
  can't invalidate layout matches.
  Lyona adaptations: `autorandr` added to the `arch:desktop-optional`
  package group (`scripts/dwm-packages.sh`) so a missing package degrades
  the automatic-layouts UI rather than failing installs — verified on this
  sandbox, where `autorandr` is genuinely absent, that `status()` reports
  `available: false` with the adapted message instead of erroring; the
  install message itself reads "Install the optional autorandr package
  (pacman -S autorandr)...", not upstream's Fedora wording; backups move
  from upstream's `~/.config/dwm-titus/display-profile-backups/` to
  `~/.config/lyona/display-profile-backups/`, matching the existing
  `~/.config/lyona/display-profiles` convention; the Python helper is
  registered in `INSTALL_COMMANDS` only (not `check-shell`/`check-format`),
  matching the existing `dwm-system-management` exception, with its own new
  `check-display-profiles` Makefile target rather than folding into
  `check-settings` as upstream does. `scripts/autostart.sh` runs no
  competing profile-apply at login, so no autostart change was needed.
- The CI package set and environment now have one source each (#92). The
  full-suite workflow and `scripts/ci-local.sh` each assembled the package list
  by hand (three profiles plus a literal list of extras) and repeated the job's
  environment (image, security options, the `nobody` runner's directories). A
  new `ci-full` profile in `scripts/dwm-packages.sh` (with `ci-tools` for the
  extras) is now what both install, and a new `scripts/ci-env.sh` holds the
  constants that `ci-local.sh` uses; the workflow, being YAML, repeats the values
  and the new `make check-ci-parity` fails if the workflow, `ci-local.sh` and
  `ci-env.sh` drift apart, or if either one grows a package list of its own. The
  generated list is byte-identical to the old one (114 packages), so the
  cached `ci-local.sh` image stays valid.

- Replace the Displays pane's raw X/Y position inputs with relative
  placement (Sync Sprint 3 S3-01, `docs/sprints/completed/SYNC-SPRINT-3-DISPLAYS-AND-SETTINGS.md`,
  ported from upstream `#289`/`55dbd76`, plus `6b7548b`'s driver-quirk fix to
  `discover()` pulled in early since it affects placement too): a new pure
  `config/quickshell/settings/DisplayLayout.js` computes placement math and a
  numbered, proportionally-scaled layout preview from monitor geometry; each
  output card now has a "position relative to" selector and Left of/Right
  of/Above/Below buttons instead of numeric X/Y fields.
  `scripts/dwm-settings-display discover()` emits new `mode-size` records
  parsed from `xrandr --verbose`, since RandR mode labels are driver-arbitrary
  strings that can't reliably be parsed for pixel dimensions.
  Lyona adaptations: the upstream diff was ported into Lyona's existing
  `DisplaySettingsPane.qml` and `SettingsModel.qml` rather than taking
  upstream's files, since Lyona's pane already carries the resolution
  countdown, `ShellButton` primary/pending states, and DPI-decoupling
  workflow from an earlier sync phase; every new pixel constant in the
  preview tile is wrapped in `Theme.dp()`. Verified against this sandbox's
  real dual-monitor hardware (`DisplayPort-0` 2560x1440 normal/primary,
  `DisplayPort-1` 1920x1080 rotated right at x=2560): `discover()` emits
  correct `mode-size` records for both real outputs.
- Close `ROADMAP.md` Phase 6 (System Management) (Sync Sprint 2 S2-07,
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, upstream closed its own Phase 6
  with docs-only commits whose Fedora-44-evidence prose isn't ported; used as
  a qualification checklist instead): measured, not assumed, idle CPU with
  all seven `watch-*` domains (updates, time, locale, accounts, printers,
  storage/`watch-mounts`, security/`watch-units`) subscribed — a new
  CPU-sampling stage in
  `tests/test-quickshell-system-management-xvfb.sh`, Phase 5's own
  closed-shell methodology applied to this pane's live subscriptions, read
  0.00% and 0.50% across two runs. Added a new "System information, storage,
  and security" record-source reference and a "Settings Information Card and
  Health Navigation" section to `docs/P6-SYSTEM-MANAGEMENT.md`. `ROADMAP.md`
  Phase 6 is now `Status: Complete (2026-09-19)` with a Completion Evidence
  section recording D-5's permanent firewall-manager generalization and the
  sprint's carried-forward limitations (no PackageKitGlib bindings or
  multi-monitor hardware in this sandbox; `xkbset` still unavailable, carried
  from Phase 5). `docs/sprints/UPSTREAM-SYNC.md`'s status table now reflects Sprint 1
  and Sprint 2 as done. `TASKS.md` replaced with a first-pass Phase 7 (Arch
  Image and Release Qualification) task breakdown, grounded in
  `docs/RELEASING.md`'s own already-documented gap ("has not been
  boot-tested end-to-end on real hardware or in a VM") rather than invented
  from nothing; genuinely open questions (legacy BIOS scope, specific
  hardware/VM targets, NVIDIA hardware availability) are flagged inline for
  the user to resolve rather than guessed, per their own explicit direction
  when asked how to scope it.
- Add the System Settings information card and Health navigation for the
  minor-2 records S2-05 wired in (Sync Sprint 2 S2-06,
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported from upstream `#287`,
  commits `cc96efd`/`0c9d07c`; `39ce924` targets a harness Lyona never
  ported, nothing to port): new
  `config/quickshell/settings/SystemInformationControls.qml` renders system
  information, a virtualized (240px, bounded to 256 rows) storage overview,
  privacy/security status, and diagnostics/recovery guidance in the System
  pane. The fixed "Open System Health" button calls the now-wired
  `SystemManagementModel.openHealth()`, which opens the existing
  `dwm-system-health` full-screen window and closes Settings;
  `shell.qml` resolves the target screen through a three-way fallback (the
  Settings window's own current screen, then a requested screen, then the
  active panel's screen) so Health always opens where Settings actually was,
  including after the window moved between screens.
  Lyona adaptations: the security list carries D-5's 7 identifiers
  (`firewalld`/`ufw`/`nftables` as three distinct rows, not upstream's single
  "Firewall service" row); action-availability checks read `.status`, not
  upstream's `.availability` (matches `parseSnapshot()`'s actual field name —
  the same mismatch already found and fixed for `canNtp` back in S1-08);
  recovery guidance names Arch/Lyona tooling (`pacman -Qkk`, `arch-chroot`
  from the Lyona installation media, `lyona-update rollback`) in place of
  upstream's Fedora-specific `dnf`/`rpm -Va`/Anaconda rescue references, with
  a grep gate now built into `tests/test-quickshell-system-management.sh` so
  none can silently reappear.
  Also ported upstream's `tests/qml/SystemInformationUi.qml` and
  `tests/qml/SystemHealthNavigation.qml` harnesses, each as Lyona's own
  standalone `tests/test-quickshell-{information-ui,health-navigation}-xvfb.sh`
  + `Makefile` target (following `tests/test-quickshell-update-ui-xvfb.sh`'s
  established isolated-shell.qml pattern, `cp -a`-ing the real
  `config/quickshell` directories into a scratch dir rather than upstream's
  single-giant-xvfb-file convention) — the health-navigation one
  programmatically extracts `shell.qml`'s actual `targetScreen:` expression
  via a small Python template step, so it can never silently drift out of
  sync with the real production binding. Verified: both new xvfb suites pass
  3/3 consecutive runs (the information view across all three of upstream's
  own evidence window sizes); the full `tests/test-quickshell-system-management-xvfb.sh`
  integration suite and full-tree qmllint (still the same 15-warning
  baseline) both stayed clean after wiring the new card into the live pane.
- `scripts/ci-local.sh --each --jobs N` runs the check targets on N containers at once
  (#86). The targets are dealt longest first to the least-loaded worker, using the
  durations the previous run recorded (`scripts/ci-schedule.sh`, unit-tested by
  `make check-ci-schedule` without Docker), the output is prefixed `[wN]`, and the
  summary lists every failure plus any target that did not run because its worker
  died, with a ready-to-paste `--targets "..."` line to rerun them. N is capped by
  the cores and the target count. The run says up front that a parallel pass is a
  weaker signal than a serial one, since timing-sensitive tests can fail under the extra load.
  `scripts/ci-validate-parallel.sh` records the required serial comparison and five
  four-worker runs, including every per-target outcome and timing.

- Wire the information/storage/security readers from S2-01 through S2-04
  into the system-management snapshot protocol as minor `2`, both on the
  Python provider and the Quickshell consumer (Sync Sprint 2 S2-05,
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported from upstream `#285`/
  `#286`, commits `7954c54`/`177e3c3`/`b19fb90`/`3232932`/`4aee614`):
  `InformationSnapshotSources`/`build_information_snapshot()` assemble the
  new records; `snapshot`/`snapshot-core`/`snapshot-without-storage` are now
  three distinct fixed CLI commands — a required (recovery-only) read always
  asks for `snapshot-core` (native rows only, no information block, so it
  never opens the filesystem inventory's unmonitored initialization gap or
  falsely marks storage/security as freshly re-verified when it didn't
  actually probe them); an optional read asks for `snapshot-without-storage`
  until the `storage` domain's own `watch-mounts` subscription is ready,
  then `snapshot`. New
  `config/quickshell/systemmanagement/SystemInformationProtocol.js` mirrors
  the Python side's ownership/validity rules for the QML parser
  (`SystemManagementModel.qml`) without duplicating either list. Two new
  discovery domains, `storage` and `security`, join the existing four in
  `SystemProviderDiscovery.qml`, which also gained upstream's per-launch
  isolated monitor (a `generation`/`serial`-stamped identity and callback
  set created fresh per `Process` launch via `Component.createObject()`), so
  a stale timer, parser line, or exit signal from a retired monitor can
  never be mistaken for a replacement one's, even within one pane cycle.
  `openHealth()`/`healthModel`/`targetScreen`/`onHealthOpened` wire the
  `health-open` action through to the existing `dwm-system-health` view,
  closing Settings on open.
  Lyona adaptation (D-5): `INFORMATION_SECURITY_IDS`/`securityIds()` carry 7
  identifiers (selinux, secure-boot, firewalld, ufw, nftables,
  root-encryption, screen-lock), not upstream's 5 — `InformationSnapshotSources.security()`
  dispatches firewall identifiers through the existing `read_firewall_status(kind)`
  from S2-02; every state-count assertion (Python and QML) is 21, not
  upstream's 19.
  **Real bug found and fixed during verification** (not a mechanical port
  issue — a genuine correctness gap this session's own live xvfb testing
  caught): a required (recovery-only) snapshot read can silently "steal" the
  exact execution slot that a *different*, settling discovery domain's own
  pending-cycle signal had just triggered, because a queued
  `root.requiredPending` flag upgrades the very call that signal produced.
  Since required reads intentionally skip discovery-token draining, that
  domain's cycle was left stuck in `settling-pending` forever with nothing
  left to re-trigger it — reproduced live via a delegated `printers-open`
  dispatch that never recovered even after 100 seconds of retries. Fixed in
  `SystemManagementModel.qml`'s `requestSnapshot()`: when a call proceeds as
  required and other domains still have work pending, it now queues
  `root.snapshotPending = true` so the existing `onRunningChanged` retry
  logic follows up with a real optional drain once the required read
  finishes.
  Also fixed a pre-existing, unrelated dead/wasteful code path found in the
  same function while making this required edit: `main()`'s `try: backend =
  PackageKitBackend(); lines = build_snapshot(backend)` discarded that
  second call's result unconditionally a few lines later; removed.
  New `tests/qml/tst_system_information_protocol.qml` (16 tests, matching
  `tst_system_regional_preflight_protocol.qml`'s established pattern for
  testing a pure `.pragma library` protocol file directly) — a Lyona-specific
  addition per the sprint document's own suggestion, since upstream never had
  a dedicated test file for this library. Did not port upstream's separate
  `tests/qml/SystemNativeDiscovery.qml`/`SystemProviderGeneration.qml`
  integration-level harness (`b19fb90`, `3232932`) or the matching
  `ComposedFixtureSnapshotTests` Python class (`4aee614`) and their
  supporting fixtures — Lyona never ported that harness family for the
  original four discovery domains either, and the generation/serial monitor
  isolation it targets is already exercised end-to-end (including the
  starvation-bug fix above) by the existing, much larger
  `tests/test-quickshell-system-management-xvfb.sh`, which this change
  extends with new minor-2 content, six-domain-readiness, and
  `openHealth()`/Settings-closing assertions instead.
  Verified live on this sandbox: `snapshot`/`snapshot-core`/
  `snapshot-without-storage` all produce correct real output (real OS/
  hardware/security/filesystem data at minor 2, correctly empty/partial
  information at minor 1 and mid-storage-startup); the full ported
  `InformationSnapshotTests` (10 tests) and new `tst_system_information_protocol.qml`
  (16 tests) pass; the xvfb integration suite passed 5/5 consecutive runs
  including the new S2-05 assertions; the full `tests/test-system-management.py`
  suite (684 tests) matches the established baseline (only the 16 pre-existing,
  unrelated PackageKitGlib-unavailable failures in this sandbox).
- Add a bounded mount change monitor to `dwm-system-management` (Sync Sprint
  2 S2-04, `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported from upstream
  `#284`, commits `5b246a0`/`dbbfde1`/`994011f`/`088069b`/`6ac6f5a`):
  `watch-mounts` supervises one fixed `findmnt --poll` child, arming
  parent-death cleanup (`prctl(PR_SET_PDEATHSIG)`) and re-checking the
  original parent PID to close the startup race before `execv`. Readiness is
  observed only from the live, unreaped child's own `/proc/PID/fd` — the
  exact `mountinfo` descriptor opened without `O_CLOEXEC` — never a merely
  temporary parsing descriptor, and never before a one-second deadline
  expires. A pidfd and a signal-wakeup pipe alongside the child's output mean
  no idle polling timer runs once ready. The helper requires write-only pipe
  output (as Quickshell supplies): a socket can half-close without an event,
  and a read/write FIFO retains its own reader, so both are rejected before
  starting a child, and losing the pipe's reader is itself a bounded event,
  not an idle spin. `parse_filesystem_information()` now rejects (rather
  than silently discarding into "partial") a filesystem inventory beyond its
  256-record limit, since silently dropping is not the same information as
  what a client asked for. Lyona adaptation: replaced upstream's one
  Fedora-specific comment about `CLOEXEC` parsing-descriptor timing with
  neutral wording, since Lyona never targets Fedora; confirmed `findmnt`
  (util-linux) is already tracked in `arch:runtime-required`. Verified on
  this sandbox with a real unprivileged mount namespace (`unshare -rm`):
  `watch-mounts` correctly reports `mount-monitor-ready` then
  `mount-change\tmount`/`mount-change\tumount` for actual `mount -t tmpfs`/
  `umount` calls. The full ported `MountMonitorTests` suite (15 tests,
  including real subprocess signal-cleanup, orphan-reaping, and an
  `LD_PRELOAD`-based real-`findmnt` timing test) passes 3/3 consecutive
  runs. Does not yet wire `watch-mounts` into the snapshot protocol or
  `SystemProviderDiscovery.qml`'s domain list — that's S2-05.
- Reuse the shared power helper's automatic screen-lock evidence in
  `dwm-system-management` through a bounded internal information reader
  (Sync Sprint 2 S2-03, `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported
  from upstream `#282`, commits `92c4543`/`76d0739`/`2fe6f7d`):
  `read_screen_lock()`/`parse_screen_lock()` consume
  `dwm-quickshell-controlcenter power-lock-snapshot`, a new lock-only
  snapshot that reuses `power_status()` without querying UPower, profiles,
  suspend, or lid policy. Hardened the shared probe per upstream: the xset
  screen-saver timeout and gsettings lock-after/lock-on-suspend values are
  now bounds- and type-validated, reporting `partial` (not stale configured
  fallback values) on malformed evidence, tracked through a new
  `lock_malformed` status row. Locker readiness now matches the user's
  effective UID and current `DISPLAY` through bounded procps environment
  matching, so a locker on another display or missing display evidence
  cannot establish readiness. Lyona adaptation: Lyona autostarts
  `dwm-lock-watch` (a reactive watcher for logind's `Lock` signal,
  independent of X11-idle timeouts) alongside `light-locker`; a new
  `configured_lock_running()` recognizes either mechanism as "running"
  evidence when `power_lock_managed=1`, while `start_configured_light_locker`/
  `stop_configured_light_locker` keep using the light-locker-only,
  DISPLAY-scoped check since they only ever manage that daemon's own
  lifecycle. `dwm-watchdog.sh`'s shared `run_bounded()` gained an optional
  `bounded_foreground` flag so a nested X11/GSettings probe stays inside the
  information reader's own timeout-owned process group instead of escaping
  it. `PowerModel.qml`/`PowerSettingsPane.qml`/`ControlCenterWindow.qml` now
  show "Unknown" instead of a stale enabled/disabled/timeout value when the
  lock record isn't `available`. Verified against this sandbox's real
  session: `power-lock-snapshot` and `read_screen_lock()` both correctly
  report `available`/`enabled` from the real X11/gsettings/light-locker
  state; `tests/test-quickshell-power-backend.sh` (including a new
  Lyona-specific managed-lock case exercising real `dwm-lock-watch`
  evidence via `pgrep --pid`) and `tests/test-quickshell-controlcenter.sh`
  pass 3/3 consecutive runs; the full `tests/test-system-management.py`
  suite (659 tests, +8 new `ScreenLockTests`) passes with only the
  pre-existing, unrelated PackageKitGlib-unavailable failures.
  `tests/test-quickshell-settings-xvfb.sh`'s new lock-record fixture cases
  were ported but could not be executed in this sandbox, which lacks the
  suite's required `xkbset` binary (a pre-existing, unrelated gap).
- Add bounded security status readers to `dwm-system-management` (Sync
  Sprint 2 S2-02, `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported from
  upstream `#280`/`#281`): `read_selinux_status()` (runtime enforcement
  first, config fallback only when the runtime interface is absent),
  `read_secure_boot_status()` (the fixed EFI `SecureBoot` variable, never
  inferring "disabled" from mere absence or a denied read),
  `read_root_encryption()` (resolves LUKS/dm-crypt ancestry above `/` from
  bounded `lsblk --json`, requiring a complete, unambiguous block-device
  graph before claiming either answer). Lyona adaptation (D-5, decided
  2026-09-16): upstream's `FirewalldRead` only ever asks about
  `firewalld.service`, but a default Arch/CachyOS install runs no firewall
  at all -- generalized into `FirewallUnitRead`/`read_firewall_status(kind)`
  over `firewalld`, `ufw`, and `nftables`, the same real, distinct systemd
  units either package ships, so the eventual Settings card shows honest
  per-manager status instead of only ever reporting on firewalld. Verified
  against this sandbox's own real system: SELinux correctly `unsupported`,
  Secure Boot correctly read as disabled from the real EFI variable,
  firewalld/ufw correctly `unsupported` (not installed) while nftables
  correctly reads as installed-but-disabled, and root encryption correctly
  resolves to `unencrypted` from this machine's real block-device topology.
- Add bounded local, hardware, and filesystem information readers to
  `dwm-system-management` (Sync Sprint 2 S2-01,
  `docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md`, ported from upstream
  `#277`/`#278`/`#279`): `read_local_information()` reads OS identity
  (`/etc/os-release`), CPU model (`/proc/cpuinfo`), memory/swap
  (`/proc/meminfo`), kernel release/architecture (`uname`), logical CPU
  count, and boot-time uptime, each field failing independently rather than
  blanking the whole read. `read_hardware_information()` reads vendor/model
  from `org.freedesktop.hostname1` over a fresh, bounded D-Bus connection.
  `read_filesystem_information()` runs a fixed, deadline-bounded
  `findmnt --json` and validates its output into per-mount rows (source,
  target, filesystem type, size/used/available bytes), rejecting duplicate
  or oversized JSON without losing valid peer rows. None of this is wired
  into the snapshot protocol or any UI yet -- that starts at S2-05.
  Lyona adaptation: upstream's OS-identity mapping only reads `VERSION_ID`,
  which renders "unknown" on Arch and CachyOS since both are rolling
  releases with no `VERSION_ID` at all; `parse_os_information()` now falls
  back to `BUILD_ID` (which Arch's `os-release` sets to `rolling`) only
  when `VERSION_ID` itself was not available, verified against both a
  synthetic fixture and this repository's own CachyOS sandbox.
- Add a manual `Full suite (manual)` GitHub Actions workflow
  (`.github/workflows/full-suite.yml`, Sync Sprint 1 S1-01,
  `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`) that runs `scripts/run-tests
  make check` (or one named target) as an unprivileged user in an
  `archlinux:base-devel` container, uploads the log, and optionally builds
  dwm with clang. Push and pull-request CI is unchanged.
- Add confirmed delegated administration (Sync Sprint 1 S1-04,
  `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`, ported from upstream `#266`/`#267`):
  the Accounts/Password/Printers/Software-sources launch buttons in
  Settings → System now show a visible "Open *tool*?" confirmation card
  before launching, the same as regional (timezone/NTP/locale) changes
  already do, instead of dispatching on the first click.
  `SystemManagementModel.qml` gains `nativeConfirmation`/
  `prepareDelegate()`/`confirmDelegate()`/`discardDelegate()`/
  `delegateActionReason()`, replacing `launchDelegated()`, which dispatched
  immediately with no confirmation step. A live account or printer change
  retires an in-progress confirmation prepared against stale data. The new
  `config/quickshell/settings/SystemDelegateControls.qml` also lists the
  accounts and software sources the system currently reports, read-only.
  D-3 (`accounts-open`/`sources-open` permanently `unsupported` on Arch, no
  `lxqt-admin-user`/`dnfdragora` equivalent) is unchanged; their launch
  buttons stay disabled and now show the helper's own reason text.
- `dwm.c` floating code separates mechanism from policy, and names its shared
  pieces (#91; no behaviour change). `setfloating(c, shrink)` does the toggle and
  `shrink` alone decides whether a tiled client pops out smaller: `togglefloating`
  (keys and buttons) passes 1 and the two mouse-drag paths pass 0, where before
  `togglefloating(NULL)` meant "this is a drag" by an unenforced convention.
  `restack()` and `raiseselectedclient()` share `restackraisesselected()` instead
  of each spelling out "floating, or the floating layout". The pop-out percentage
  is `FLOATSHRINKPCT` in `config.def.h` (default 85; `dwm.c` falls back to 85, so
  a `config.h` written before it existed still builds), and
  `docs/PATCH-OWNERSHIP.md` gains a "Stacking and floating geometry" section.
  `make check-dwm-floating-guards` pins the structure and the default; compared
  at `-O0`, `shrinkfloating` compiles to identical code and the mouse paths differ
  only at the call.

- Give regional (timezone/locale/NTP) preview and confirmation its own model
  (Sync Sprint 1 S1-05, `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`, ported
  from upstream `#268`/`#269`): the new
  `config/quickshell/systemmanagement/SystemRegionalSettingsModel.qml`
  replaces the regional preview/confirm state that used to live directly on
  `SystemManagementModel.qml` (`regionalPreview`/`prepareRegional()`/
  `confirmRegional()`/`discardRegional()`), the same split S1-04 already
  gave delegated actions. `SystemRegionalControls.qml` is rewritten to
  match: timezone and locale changes now load a reported choices catalog
  first and require an exact selection from it, rather than accepting free
  text, before reviewing and confirming a change. A pending update,
  delegated, or regional confirmation now blocks starting any of the other
  two consistently in both directions -- closing gaps in the S1-04 mutual
  exclusion where an update confirmation in flight did not block starting a
  delegated one, and a live confirmation-invalidation signal did not clear
  a pending delegated confirmation.
- `scripts/ci-local.sh --clang` now runs the workflow's clang job the way the
  workflow does (#87): a clean container with only the `build` profile and clang,
  as root, `make clean all CC=clang`. It was `pacman -S clang` into a container
  that already had every package, which could hide a build dependency missing from
  the `build` profile and re-downloaded clang on every run. That container's image
  is cached as `lyona-ci-clang:<hash>` (about 2 GB, built in a minute, rebuilt when
  the `build` profile changes or with `--refresh`), and the suite's image is
  untouched. `--clang-only` runs just this leg. Checked by dropping `libxft` from
  the `build` profile: the leg now fails on the missing `xft`.

- Share one timezone-aware minute clock between the panel and Settings
  (Sync Sprint 1 S1-06, `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`, ported
  from upstream `#270`): the new `config/quickshell/core/ClockModel.qml`
  replaces a bare `SystemClock` instance in the panel that never noticed a
  live `timezone-set` change -- Qt's `Date` does not re-read the system
  timezone on its own, so nothing previously called
  `Date.timeZoneUpdated()` after a confirmed timezone mutation. The
  System Settings page now also shows the current local date and time next
  to the timezone/locale controls.
- Add a bounded, event-driven read path for network time status to
  `dwm-system-management` (Sync Sprint 1 S1-07,
  `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`, ported from upstream
  `#271`/`#272`/`#273`): new `ntp-sample` and `time-status` CLI commands
  publish one finite record each, and a new `watch-time` command emits a
  `time-event\towner-arrived` record distinct from an actual `timedate1`
  property change, separating "the service came back, state is uncertain"
  from "state actually changed" for the first time. A local stop (SIGTERM/
  SIGINT/SIGHUP) during a regional change or its verifying read now
  terminalizes the in-flight journal operation as `interrupted` and returns
  promptly instead of leaving it ambiguous or blocking on the change's own
  timeout; a repeated stop coalesces rather than reordering cleanup, and an
  unrelated `SystemExit` (such as the locale catalog collector's own signal
  handling) is never reclassified as a stop. `finite_status_command()` also
  fixes a case the ported test suite caught during development: a closed,
  readonly, or Python-level-closed stdout previously reached the network
  read before failing on the write, wasting a live D-Bus round trip on
  output nobody could receive; it now fails immediately instead.
- Reconcile network-time-service owner arrivals and sample synchronization
  while System Settings is open (Sync Sprint 1 S1-08,
  `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`, ported from upstream
  `#274`/`#275`/`#276`): the "time" domain now watches with S1-07's
  `watch-time` instead of `watch-regional time`, so an authenticated
  `timedate1` owner arrival (uncertainty) is reconciled with a bounded
  `time-status` read through the new `SystemTimeReconciliationModel.qml`,
  instead of being treated as an unconditional invalidation the way every
  other watched property change is. A confirmed `ntp-set` change now also
  triggers an immediate `ntp-sample` read, and network time synchronization
  is sampled every 30 seconds while Settings is open rather than only at the
  last full snapshot; `SystemRegionalControls.qml` preserves and restores
  keyboard focus around either read the same way it already does around a
  regional confirmation. Found and fixed along the way: porting
  `tests/qml/SystemRegionalPreflightOwner.qml` (upstream's own bespoke
  integration harness for `SystemRegionalPreflightModel.qml`, closing a
  coverage gap Sync Phase 9 deferred) against a real Quickshell process
  surfaced a real crash -- `SystemRegionalPreflightProtocol.js`'s `consume()`
  threw a `TypeError` on the empty buffer a reused `StdioCollector` can
  deliver when its process restarts or fails to start, never previously
  exercised; a `0`-byte buffer is now a no-op instead.
- Show live per-package update progress and recover user-service session
  evidence (Sync Sprint 1 S1-09, `docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`,
  ported from the system-management half of upstream `#291`): PackageKit's
  `Package`/`ItemProgress` signals now publish a bounded, ephemeral
  `package-progress` record (name, phase, percent) separate from the
  operation's own overall progress and log, and System Settings shows it as
  a labeled progress bar in place of the previous raw operation-log
  scrollback. A terminal operation's `error` record now always carries the
  operation's own detail rather than a caller-supplied override, so a failed
  acknowledgment's recovery instructions ("Reload status to retry") stay
  visible instead of being replaced by unrelated internal audit text. Restart
  evidence (`session_started()`) now also works when the helper is launched
  as a `systemd --user` service outside any login session scope: it falls
  back to logind's verified primary graphical display instead of failing
  outright on `NoSessionForPID`, re-verifying that display's identity hasn't
  changed before trusting its session timestamp. Ported and verified at the
  Python and QML-model/protocol layers (7 new/adapted Python tests, 1 new
  qmltestrunner test), plus upstream's own dedicated `SystemUpdateUi.qml`
  xvfb integration harness (a pre-`#291` file, predating this item by a
  long way -- see the sprint doc's S1-09 implementation notes) as
  `make check-quickshell-update-ui-xvfb`: porting it surfaced and fixed a
  real gap in its own fixture, not in production code -- with no active
  operation and a `partial` recovery reading, `journalAdmitted` (S1-03,
  from upstream's `#262`) had no evidence to trust the journal, since this
  update-only fixture never emitted the minor-1 native provider/state/
  action rows a real `dwm-system-management` always does; `operationModel`
  correctly, if unhelpfully, retried into `blocked`. Fixed in the fixture,
  not the model.
- Add a durable, crash-safe operation journal to `dwm-system-management`
  (Sync Phase 5, `docs/SYNC-P5-OPERATION-JOURNAL.md`): a double-buffered
  8,192-byte frame codec, an `openat`-relative directory chain hardened
  against symlink/group-writable tampering, operation/restart/handoff record
  codecs, admission control, and collision-safe operation IDs. Ships no
  user-visible behavior on its own — it is the crash-durable record Sync
  Phase 6 writes into and recovers from.
- Turn the journal into a working, confirmed execution owner (Sync Phase 6,
  `docs/SYNC-P6-UPDATE-EXECUTION.md`): `dwm-system-management` gains
  `updates-refresh`, `updates-install-all GENERATION`,
  `watch-operation OPERATION_ID`, `ack-operation OPERATION_ID`, and
  `updates-cancel OPERATION_ID` CLI commands that actually run PackageKit
  transactions, stream bounded progress, can be cancelled, and recover exact
  evidence (never a fabricated success) after a crash or shell restart mid
  update. `require_mutation_safe()`'s PackageKit-version gate now checks the
  daemon's own D-Bus version properties directly instead of Fedora's RPM
  database (Arch has neither). Still CLI-only; the Settings/Control Center
  button is Sync Phase 7. `config/quickshell/systemmanagement/SystemManagementModel.qml`
  gains `active-operation`/`terminal-handoff` snapshot parsing so a
  Quickshell restart mid-update can reattach via `watch-operation` instead of
  showing nothing.
- Put a button on the confirmed execution path (Sync Phase 7,
  `docs/SYNC-P7-OPERATION-SURFACE.md`): Settings -> System can now refresh
  PackageKit metadata and install Arch updates, not just read their status.
  `SystemOperationProtocol.js` (new) is a pure UTF-8-safe stream parser over
  `watch-operation`/`ack-operation` output; `SystemOperationModel.qml` (new)
  owns the process lifecycle over it, including reattaching to an operation
  the shell did not start after a Quickshell restart. Confirmation is a
  captured snapshot, not a flag: `SystemManagementModel.qml`'s
  `prepareUpdate()`/`confirmUpdate()` re-validate the plan's generation, this
  model's own read counter, and the live discovery cycle epoch all still
  match at confirm time, invalidating the prompt rather than dispatching a
  stale plan. `SystemUpdateControls.qml` (new) is the confirm/cancel UI,
  mounted in the System pane above the status grid, with live progress, a
  verified-result card, and cancellation gated on PackageKit reporting it
  safe. `build_snapshot()`/`build_managed_snapshot()` now thread a
  `mutation_blocker`/`mutation_failure` result so `updates-refresh`/
  `updates-install-all` actually report `available` once recovery evidence
  and `require_mutation_safe()` allow it -- ported from the same upstream
  commit as the rest of this phase, but missed in the original port (found
  and fixed while starting Sync Phase 8; without it every confirm/cancel
  control above was unconditionally disabled).
- Add five bounded, read-only backend readers to `dwm-system-management`
  (Sync Phase 8, `docs/SYNC-P8-REGIONAL-READERS.md`): system timezone/NTP
  (`RegionalRead`), locale (`RegionalRead`, `read_locale_choices()`), the
  local `AccountsService` account list (`AccountRead`, current-user-reserved,
  concurrency-bounded, overflow-safe), CUPS's running state (`CupsRead`,
  a systemd unit query, not a print-queue connection), and the PackageKit
  repository list (`RepositoryRead`, reusing the update snapshot's
  transaction handshake). Four `ServiceRead` subclasses back these five
  reads (`RegionalRead` is instantiated fresh per kind, for both the
  timezone/NTP and locale reads); each read is its own single-use instance
  with an independent deadline, so one source failing (e.g. `timedate1`
  unreachable) never blanks another. No mutation, no D-Bus write, and
  no caller yet -- these are backend building blocks with no snapshot
  protocol record, model property, or Settings row until Sync Phase 9 wires
  them into the snapshot alongside the timezone/NTP/locale/account/printer/
  source mutation and delegated-tool-launch actions.
- Wire Sync Phase 8's readers into a confirmed timezone/NTP/locale mutation
  path and delegated administration (Sync Phase 9,
  `docs/SYNC-P9-REGIONAL-MUTATION.md`): `dwm-system-management` gains
  `regional-choices`/`regional-preview` read-only preflight commands, a
  confirmed `timezone-set`/`ntp-set`/`locale-set` mutation path
  (`RegionalMutation`) that never fabricates a terminal state -- a sent
  change whose reply is lost is reported `interrupted`, never guessed
  success or failure -- and `accounts-open`/`password-open`/
  `printers-open`/`sources-open` delegated tool launching, each a fixed,
  root-owned, isolated `posix_spawn`. Since a regional/delegated operation
  has no PackageKit transaction to attach to, it gets its own crash-durable
  journal-owner lease (a dedicated `flock` on the active record, independent
  of the directory admission lock) and its own inotify-based watch.
  `watch-regional time|locale`, `watch-accounts`, and `watch-units printers`
  generalize Sync Phase 4's update monitor into a live-watch family covering
  four more domains. `accounts-open` and `sources-open` ship permanent
  `unsupported` on Arch -- neither `lxqt-admin-user` nor `dnfdragora` is
  packaged for it, and `system-config-printer` (`printers-open`) is the only
  one of the four with a real target; edit `/etc/pacman.conf` directly for
  repositories. `SystemRegionalPreflightProtocol.js`/
  `SystemRegionalPreflightModel.qml` (new) are the QML-side parser and
  process lifecycle for the read-only preflight commands, ported unchanged
  from upstream. This closes out Sync Phase 9 and, with it, the whole
  nine-phase system-management port -- Settings UI wiring for all of this
  (pickers, toggles, launch buttons) is left for later, same as it was for
  every reader Sync Phase 8 added.
- Add the Sync Phase 9 Settings UI (`sync-p9-settings-ui`, PR #33): a new
  `config/quickshell/settings/SystemRegionalControls.qml` (timezone/locale
  pickers, NTP toggle, delegated-launch buttons, a confirmation card) mounted
  in `SystemSettingsPane.qml`; `SystemOperationModel.startRegional()`/
  `startDelegated()` and `SystemManagementModel`'s `prepareRegional()`/
  `confirmRegional()`/`discardRegional()`/`launchDelegated()` family driving
  a private `SystemRegionalPreflightModel` instance; and `shell.qml` IPC
  probes for regional preview/confirm and delegated launch. This is the
  Settings UI half Sync Phase 9's own entry above left for later --
  timezone/locale/NTP changes and delegated administration (accounts,
  password, printers, sources) are now reachable from Settings, not only the
  CLI. `launchDelegated()` dispatches without its own confirmation step;
  Sync Sprint 1 (`docs/sprints/completed/SYNC-SPRINT-1-SYSTEM-MANAGEMENT.md`) converges this
  surface onto upstream's structure, which adds one.
- Add the update surface to Settings and Control Center (UPDATE-003,
  `docs/P6-UPDATE-SURFACE.md`): a new `config/quickshell/system/UpdateModel.qml`
  root model over `lyona-update`/`lyona-version`, and a Settings -> System pane
  showing the installed-version card (turning red and naming which of
  system/user/binary disagree when the install is damaged), current update
  status, a confirmed **Update now** action with phase-by-phase progress
  (downloading, verifying, building, installing, verifying, restarting), a
  stable/preview channel selector, and a backups list with per-backup
  rollback. Control Center gets a one-line installed-version row plus a
  conditional **Update available** row when behind — no apply action there by
  design, since a multi-minute privileged operation does not belong behind a
  one-click row. `lyona-update` gained `set-channel` (persists the channel
  selection through the same seed-never-overwrite `update.conf` convention)
  and a `$XDG_STATE_HOME/lyona/update.status` file, written at every phase of
  `apply`/`rollback`, that lets a fresh model instance report the outcome of
  an update that completed across its own Quickshell restart — without it,
  every successful update would look like a crash to the UI. `rollback` now
  also restarts Quickshell itself when a desktop session is present (falling
  back to a plain "log in now" message from a bare TTY, where it always
  worked), instead of leaving the running shell out of sync with what was
  just restored. New `docs/src/updating.md` walks through checking, applying,
  channels, and rollback, prominently including the bare-TTY recovery path;
  mirrored in `README.md`'s Troubleshooting section.

- Add install provenance (UPDATE-001, `docs/P6-UPDATE-PROVENANCE.md`):
  `make install-system` and `make install-user` now each write a stamped
  record last, only on success — `/etc/lyona-release` (system) and
  `$XDG_STATE_HOME/lyona/install.state` (user) — and the new `lyona-version`
  helper reads them back through the same safety idiom used elsewhere
  (`status`, `status --json`, `print`). A record that is missing reads as
  `defaults`; one that is symlinked, wrong-owner, oversized, or writable by
  group/other reads as `unavailable` and is never read through or rewritten.
  `consistent` is `yes` only when the system record, the user record, and the
  running `dwm -v` binary all agree, catching a half-applied install rather
  than reporting a version nobody can act on. An ISO install now carries its
  real build commit onto the target instead of recording `unknown`
  (`archiso/airootfs/root/lyona-postinstall.sh` passes `LYONA_SOURCE=iso`/
  `LYONA_COMMIT` through explicitly, since `su -` resets the environment),
  and `install.sh`'s completion banner reports the version that was actually
  stamped. Nothing else about the install path changed; this is the
  foundation the rest of Phase 6's update path (`lyona-update`) builds on.

- Add `lyona-update` (UPDATE-002, `docs/P6-UPDATE-HELPER.md`): a `check` /
  `apply` / `rollback` / `backups` helper that lets an installed machine move
  to a newer release and back again, on top of UPDATE-001's provenance
  record. `check` compares the installed version against a `stable` or
  `preview` GitHub release (calendar-version ordering, with a short-lived
  cache so a panel indicator does not hammer the API) and reports `current`,
  `behind`, `ahead`, `downgrade-offered`, `unknown`, or `offline` — never an
  error for an unreachable network. `apply` downloads and SHA-256-verifies a
  release tarball *before* unpacking it, builds unprivileged, backs up the
  live install, then runs one confirmed privileged step
  (`scripts/lyona-update-root`, installed via
  `config/polkit/com.lyona.update.policy`) before verifying the result and
  restamping provenance last — a build failure or a declined privileged step
  costs nothing but time, never a half-applied system. `rollback` is the
  missing half of `scripts/dev-sync-install.sh`'s existing backup machinery
  (now reusable as a library via a `DEV_SYNC_INSTALL_LIB_ONLY` sourcing
  guard that leaves its own direct-invocation behavior unchanged): it
  refuses on any checksum or environment mismatch, and is designed to work
  from a bare TTY with no desktop running by falling back from `pkexec` to
  `sudo` when no agent is reachable — not yet exercised from an actual bare
  TTY; that scenario is pending the disposable-VM verification pass in
  `docs/P6-UPDATE-HELPER.md`. Channel and backup retention are configured in
  `~/.config/lyona/update.conf`, seeded on first use and never overwritten.
  The privileged step re-verifies the release tarball's checksum immediately
  before use and then extracts, rebuilds, and installs from a scratch
  directory the invoking user never has write access to, rather than running
  a Makefile from a directory that was still writable by that user at the
  moment root acted on it; `rollback`'s restore likewise validates every
  backup archive member's path, type, and mode before extracting — refusing
  anything outside the managed install locations, any non-regular member
  (symlink, hardlink, device, FIFO, socket), and any setuid, setgid, or
  sticky bit — rather than trusting GNU tar's own default root-extraction
  behavior against a directory the invoking user could have replaced.

- Persist workspace, volume, Bluetooth, network, and power panel visibility in
  one versioned user-owned state file shared by every monitor, Control Center,
  and Settings. An absent file migrates from the prior implicit all-on state;
  malformed, incomplete, unsafe, or unsupported state falls back all-on
  without preventing shell startup. Atomic set/reset actions preserve the file
  mode and refuse concurrent or unsafe replacements.

- Theme the GRUB boot menu by default. The `CyberRe` theme (vendored from
  [ChrisTitusTech/bootloader-themes](https://github.com/ChrisTitusTech/bootloader-themes),
  MIT) installs to `/usr/share/grub/themes/CyberRe`, and the installer
  selects it on machines that boot with GRUB. New `lyona-grub-theme` helper
  with `status`, `list`, `apply`, and `remove`.

  Installing the theme files changes nothing about booting. Selecting the
  theme edits `/etc/default/grub`, so it backs the file up first, prints
  every key it rewrites (`GRUB_THEME`, a `GRUB_TERMINAL_OUTPUT` that would
  disable the graphical terminal, and `GRUB_GFXMODE` when unset), comments
  replaced lines out instead of deleting them, and regenerates
  `/boot/grub/grub.cfg`. Which entry boots, the kernel command line, and the
  timeout are untouched.

  Machines that do not boot with GRUB -- including installs from the lyona
  image, which use systemd-boot -- are reported and left alone, and a failed
  theme step does not fail the install. Opt out with `--skip-grub-theme` or
  `DWM_INSTALL_GRUB_THEME=false`; revert an applied theme with
  `lyona-grub-theme remove`.

- Add text scaling, contrast, reduced motion, notification policy, and
  keyboard/pointer accessibility capability records to `dwm-settings-provider
  discover`, so Settings can report accessibility maturity per capability
  instead of a single all-or-nothing accessibility state. Text scale is
  probed live against `dwm-settings-font`; contrast and reduced motion report
  static `partial`/`unsupported` states describing the semantic-theme
  subsystem's current maturity; notification policy probes the D-Bus
  notification owner; keyboard/pointer access reflects XInput discovery
  readiness. Every emitted record is bounded and validated the same way as
  the rest of `dwm-settings-provider`'s helper output.

- Add a persistent high-contrast and reduced-motion policy, applied across
  every managed Quickshell surface. New `dwm-accessibility-settings` helper
  (`status`/`watch`/`set`/`reset`) stores the policy at
  `~/.config/lyona/accessibility.conf`, with the same atomic-publish,
  concurrent-edit-refusal, and symlink/hard-link-refusal safety as the
  existing settings helpers. High contrast widens control borders and pins
  muted text to full-strength text; reduced motion collapses animation
  durations to zero. Both compose over the active theme rather than
  replacing it, so hot-reloading a theme while an override is active still
  repaints the palette and the override survives -- `Theme.qml`'s
  `textMuted` is now a read-only value derived from a separate
  `paletteTextMuted` palette slot for exactly this reason. A missing or
  unreadable policy file falls back to standard contrast and full motion
  without preventing shell startup.

- Add keyboard- and screen-reader-accessible controls for the new high
  contrast and reduced motion policy: a Settings → Appearance "Accessibility"
  section with two toggles, a status card explaining why a control is
  disabled when the provider is read-only, and a reset action. `Settings`
  and the Bluetooth power toggle in the Control Center gained proper
  `Accessible.*` metadata and a shared `requestToggle()`/`requestActivation()`
  guard, so a screen reader's press action can no longer bypass the same
  enabled/busy check the keyboard and mouse paths already enforce.
  `dwm-settings-provider`'s `accessibility-contrast` and
  `accessibility-reduced-motion` capability records now reflect whether the
  policy can actually be changed right now (backed by a real atomic-exchange
  readiness probe against the configuration filesystem) instead of the
  static placeholders Phase 4 shipped.

- Add XKB accessibility controls -- sticky keys, slow keys, bounce keys, and
  mouse keys -- to Settings → Input, backed by `xkbset` through the existing
  `dwm-settings-input` provider. The new "Keyboard accessibility" group uses
  the same bounded preview-then-keep-or-revert flow, and reset, as every
  other input setting. Reflects live in `dwm-settings-provider`'s
  `accessibility-input` capability record, which now distinguishes "xkbset
  is missing," "xkbset is installed but unresponsive," and "fully available"
  instead of a single static state. `xkbset` has no official Arch package
  and is AUR-only; it is listed as an optional dependency that installs
  automatically only when already resolvable, and every code path degrades
  cleanly to an explicit unsupported state when it is absent.

- Each Settings section's `dataLoading:` line is now exactly one or more
  `<model>.initialLoading` / `settingsModel.<x>Loading` terms, never a
  SettingsModel internal (a `*Pending` flag, a `*Busy` flag, `busy`, a `*State`
  string) inlined and recomposed in `SettingsWindow.qml` (#90). Displays and
  Input each get a new `SettingsModel` readonly property (`displaysLoading`,
  `inputLoading`), and Appearance's two loose terms (`busy`,
  `capabilityRefreshPending`) fold into `capabilitiesLoading`.
  `tests/test-quickshell-settings-loading.sh` pins the rule generically instead
  of trusting the file to stay that way. `AppearanceModel.qml` documents what
  `initialLoading` means (every read a model starts or has queued, never a
  resident subscription once it is confirmed live) and the one deliberate
  exception: `wallpaperStatusBusy` also counts the inventory watcher's own
  not-yet-live handshake, for the same reason an unconfirmed Picom watch could
  miss an edit (#85). The dynamic responsiveness harness gained the coverage the
  static rule alone cannot give: a delayed read now keeps Network, Bluetooth,
  Audio, Power and Defaults hidden until it ends, the same way Displays, Input,
  Appearance and System were already covered (Audio's own case is a known gap --
  its snapshot also runs once at shell startup for the tray volume control, and
  a stub delay long enough to still be in flight when Settings reaches it was
  not reliably reproducible in the harness; the static rule is what actually
  protects it, and its `dataLoading` line was not changed by this refactor).

- Add a managed notification policy: Do Not Disturb and a configurable popup
  duration (4/6/10 seconds), in a new Settings → Appearance → Notifications
  section. The existing D-Bus notification owner is never touched -- the
  policy gates which popups *display*, not which notifications are
  *received*, so history keeps recording everything even while Do Not
  Disturb is on. Critical-urgency notifications always show regardless of
  the policy. The policy fails closed: an unreadable or malformed policy
  file suppresses all non-critical popups rather than defaulting to
  "show everything." `dwm-settings-provider`'s `accessibility-notifications`
  capability now inspects the real D-Bus owner process (via
  `/proc/<pid>/exe` and its Quickshell config selectors) to confirm it is
  actually the managed Lyona shell before reporting `available`, rather
  than just checking that some owner exists.

- Replace the Displays pane's single mode-cycling button with dependent
  resolution and refresh-rate dropdowns, and replace immediate mode changes
  with an explicit **Apply changes** step: a 15-second countdown, **Keep
  changes** to confirm, or **Revert**/timeout/closing Settings to restore the
  captured layout automatically. `ShellButton` gains a `primary` visual state
  for the Apply/Keep/Use-at-next-login actions. Saved layouts are relabeled
  from implementation-oriented wording ("Profile", "Install persistent",
  "Rollback system") to "Layout name", "Use at next login", and "Restore
  login backup". `AppearanceModel`'s theme-mutation readiness probe now
  queues and re-checks itself instead of racing a concurrent action or
  refresh, so a refresh that lands while a readiness check or mutation is
  already running no longer reports a stale `mutationReady` value.

### Security

- The shell shows text from other programs as text, never as markup (Sync Sprint 12 S12-06, issue `#169`). Qt's default
  `Text.AutoText` rendered notification summaries and bodies, window titles, and network, device and application names
  as rich text: a notification carrying `<img src="http://...">` made the shell fetch it (a tracking beacon, and remote
  images fed to Qt's decoders), and a window title could restyle the panel. `UiText`, `SectionLabel` and every other
  `Text` in the managed shell (91 elements in 23 files) now set `textFormat: Text.PlainText`; nothing in the shell used
  markup, so nothing else changes. New `tests/test-quickshell-plain-text.sh` (`make check-quickshell-plain-text`)
  fails on any `Text` without it or any request for another format, and `tests/test-quickshell-plain-text-xvfb.sh`
  (`make check-quickshell-plain-text-xvfb`) sends a notification and opens a window whose text points `<img>` tags at a
  local listener, and asserts nothing is fetched and Qt parses no markup. Both are part of `make check`.

- The privileged update helper no longer builds a user's checkout as root or writes through paths in their home
  (Sync Sprint 12 S12-03, issue `#166`, decision D-15). `lyona-update apply --from-checkout DIR` and
  `lyona-update-root install-system checkout` are removed: after one password prompt, root ran `make install-system` in a
  directory the user owned, so any program running as the user could change the Makefile or its scripts first. To
  install a checkout, run `sudo make install-system` (or `scripts/dev-sync-install.sh`), where you type what runs as
  root; `lyona-update apply --from-checkout` now says so. The helper also wrote `~/.local/state/lyona/update.log` as
  root, so a symlink there made root create or append to any file; it now writes the log as the invoking user, with
  control characters in the logged path replaced. `make install-cursors` copied the cursor themes with `cp -a`, which as
  root kept the building user's ownership; it now installs them root-owned, like the GRUB theme. Tested as root in a
  disposable container (`make check-update-root-backups`) and in `tests/test-lyona-update.sh`, whose apply cases now
  install a source tarball with `--file`.

- The privileged release install hashes, unpacks and builds one root-owned copy of the tarball (Sync Sprint 12 S12-02,
  issue `#165`). `lyona-update-root install-system release` used to hash the user-owned tarball in
  `~/.local/state/lyona/updates/` and then extract it by reading the same path again, so it could be swapped between
  the two reads, and it copied `config.h` with `cp -a` as root. It now reads the tarball and `config.h` with the invoking
  user's own permissions (`runuser ... cat`) into files only root can reach, checks the digest on that copy, and
  extracts and builds only that copy, so no swap, symlink or path can make root read or build anything the user could
  not read themselves. `docs/src/updating.md` now says what the digest proves: the download is intact, not that the
  release is genuine, since releases are not signed yet (decision D-14) and the administrator prompt is the boundary.
  It also no longer claims the build never runs with elevated privileges; the privileged step rebuilds its own copy.
  Tested as root in a disposable container (`make check-update-root-backups`) and pinned in
  `tests/test-quickshell-update-model.sh`.

- Rolling back an update no longer installs anything from the user's home directory as root (Sync Sprint 12 S12-01,
  issue `#164`). `lyona-update-root restore-system` used to extract `system-files.tar` from
  `~/.local/state/lyona/live-update-backups/<id>/` as root with `tar -xpf`, keeping the archive's owners and modes and
  checking only member paths, so any program running as the user could plant a backup whose next authenticated
  rollback put root-owned files of its choosing into `/usr/local/bin` or replaced the helper itself. The helper now
  makes the system backup itself, as root, just before `install-system` installs (release and checkout modes), from the
  live files into `/var/lib/lyona/backups/<id>/` (0700, root-owned), and keeps the newest 5. `restore-system` takes a
  backup id, not a path, and restores only that root-owned archive; the member checks stay as defence in depth. The
  backup now also covers `dwm-window-thumb` and `/etc/lyona-release`, and cursor-theme symlinks no longer abort a
  restore (every restore of a backup that held the cursor themes used to fail on them). **Migration:** backups taken
  before this change have no system half, and `lyona-update rollback` refuses them with a message saying so. Tested
  as root in a disposable container by `tests/test-lyona-update-root-backups.sh` (`make check-update-root-backups`,
  and a new `update-helper-backups` job in the manual Full suite workflow).

- `install-mybash`'s Starship fallback no longer pipes a remote script
  straight into `sudo sh` on a transient `pacman` failure: it now downloads
  `https://starship.rs/install.sh` to a temp file, verifies it against a
  pinned SHA-256, and runs it as the invoking user (the installer itself only
  escalates internally if `/usr/local/bin` is not already writable). The fzf
  fallback now clones a pinned release tag and installs with `--bin`, which
  never needs `sudo`, instead of an unpinned clone plus `sudo ~/.fzf/install`.
  The zoxide curl fallback is dropped entirely in favor of the official Arch
  package, since Lyona targets Arch only.
- `xscreensaver-setup.sh` now writes `lock: True` instead of `lock: False`,
  and `dwm-lock` gained a guarded fallback branch (only taken when the
  daemon is actually running) so a screen that blanks via xscreensaver is
  also actually locked, instead of dismissible with any keypress.
- `lyona-cachyos` now verifies the CachyOS signing key's fingerprint against
  a pinned value before `pacman-key --lsign-key` trusts it, and deletes any
  key that doesn't match rather than signing it. Previously it trusted
  whatever a keyserver returned for the key ID with no independent check.
- `install.sh`'s `yay-bin` AUR bootstrap now clones a specific reviewed
  commit instead of an unpinned moving ref, and no longer passes
  `--noconfirm` to `makepkg -si`, restoring the normal PKGBUILD review pause.
- `config.mk` now builds `dwm` with `-D_FORTIFY_SOURCE=2`,
  `-fstack-protector-strong`, `-fPIE`/`-pie`, `-Wl,-z,relro,-z,now`, and
  `-Wformat -Wformat-security`. Fixed one real issue `-Wformat-security`
  surfaced: `getparentprocess()` never checked `fscanf`'s return value.
- `webapp-create` rejects a name or URL containing a newline before writing
  the generated `.desktop` file, closing a `.desktop`-key-injection path, and
  restricts icon downloads to HTTPS with a 10 MiB cap.
- Added a dedicated polkit `.policy` action
  (`config/polkit/com.lyona.settings-display.policy`) for
  `dwm-settings-display`'s `pkexec` call, replacing the generic
  `org.freedesktop.policykit.exec` prompt with a scoped message and icon.

## [2026.08.0-beta.1] - 2026-08-28

First beta of the Arch Linux line. See
`docs/RELEASE-NOTES-2026.08.0-beta.1.md` for artifacts and qualification
status.

### Changed

- Port the entire distribution target from Fedora to Arch Linux: the
  installer, dependency map, and diagnostics now use `pacman` and Arch
  package names; the Fedora Kickstart/RPM Fusion/COPR image path is replaced
  by a best-effort `archiso`-based install medium
  (`scripts/build-lyona-arch-iso.sh`); an AUR helper (`yay`) is installed
  as a standing convenience tool. Project branding moves to
  `technicks89`/`technicks89.com`. Arch Linux is now the sole supported
  platform.

- Rename the project from `dwm-titus` to `lyona`, to avoid confusion with
  the original Fedora-based `dwm-titus` project this was forked from.
  Renames the compiled-in XDG config/data subdirectory
  (`~/.config/lyona`, `~/.local/share/lyona`), install paths, the archiso
  install medium and its `lyona-install`/`lyona-postinstall.sh` scripts,
  and all documentation. The `dwm` window manager itself and its
  `dwm-*` tool family (`dwm-status`, `dwm-settings-*`, etc.) are unaffected
  -- only the project's own branding changes. No migration path is provided
  from an existing `dwm-titus`-named install; reinstall onto the new paths
  instead.

- Enable the `multilib` repository on the ISO. The archiso `pacman.conf` ships
  it uncommented and the generated archinstall configuration requests it, so
  the installed system has 32-bit packages available without a manual
  `pacman.conf` edit. `install.sh` now treats an already-enabled `multilib` as
  approval, so the ISO's full profile installs the Arch gaming packages it
  advertises instead of skipping them.

- Switch the shipped default theme from Nord to Tokyo Night and drop the
  stale `include ./nord.conf` line from `kitty.conf`, which overrode the
  generated `active-theme.conf` and pinned kitty to the Nord palette
  regardless of the selected theme.

- Apply a display-scale change to the running session instead of only to
  applications started afterwards. `dwm-settings-display dpi-set` still persists
  `Xft.dpi` and merges it into the running resource database, and now also
  publishes the value over XSETTINGS, sets the X server's reported DPI, and
  writes a runtime record the managed shell watches. dwm rescales its border
  width and snap distance when the resource database changes, and the Quickshell
  panel, popups, Control Center, launcher, and Settings window scale their
  metrics from the active DPI. A 96 DPI session renders exactly as before.
  Rescaling applications that are *already open* needs `xsettingsd`, which joins
  the X11 dependency set along with `xorg-xrdb` -- a hard requirement of the DPI
  actions that was missing from the dependency map and failed silently. Without
  `xsettingsd` a scale change still reaches the desktop immediately and reaches
  each application as it restarts. The scale is set from Displays in Settings.

### Fixed

- Keep floating windows above the tiling layout. Restacking placed every visible
  tiled client directly beneath the bar, which is the top of the window stack, so
  any floating window that was not the selected one was buried the moment focus
  moved to a tiled client. Windows that a rule, a transient hint, or a fixed size
  makes floating now stay above the tiled clients, and below the always-on-top,
  panel, override, and fullscreen layers as before. Tiled clients also restack
  correctly on a monitor that has not adopted a panel, where the previous sibling
  chain resolved to no window and the request was discarded without a diagnostic.

- Float windows matching the `RAIL` window rule. The rule set an unrecognised
  `float` key rather than `isfloating`, so it was parsed and then ignored.

- Prefer an installed ChatGPT desktop application for Super+A and hide its duplicate ChatGPT web entry from the managed application launcher, while retaining the web app as the fallback when no native desktop entry exists.

[Unreleased]: https://github.com/technicks89/Lyona/compare/v2027.01.0...HEAD
[2027.01.0]: https://github.com/technicks89/Lyona/compare/v2027.01.0-beta.1...v2027.01.0
[2027.01.0-beta.1]: https://github.com/technicks89/Lyona/compare/v2026.12.0...v2027.01.0-beta.1
[2026.12.0]: https://github.com/technicks89/Lyona/compare/v2026.12.0-beta.2...v2026.12.0
[2026.12.0-beta.2]: https://github.com/technicks89/Lyona/compare/v2026.12.0-beta.1...v2026.12.0-beta.2
[2026.12.0-beta.1]: https://github.com/technicks89/Lyona/compare/v2026.11.0-beta.2...v2026.12.0-beta.1
[2026.11.0-beta.2]: https://github.com/technicks89/Lyona/compare/v2026.11.0-beta.1...v2026.11.0-beta.2
[2026.11.0-beta.1]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.7...v2026.11.0-beta.1
[2026.10.0-beta.7]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.6...v2026.10.0-beta.7
[2026.10.0-beta.6]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.5...v2026.10.0-beta.6
[2026.10.0-beta.5]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.4...v2026.10.0-beta.5
[2026.10.0-beta.4]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.3...v2026.10.0-beta.4
[2026.10.0-beta.3]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.2...v2026.10.0-beta.3
[2026.10.0-beta.2]: https://github.com/technicks89/Lyona/compare/v2026.10.0-beta.1...v2026.10.0-beta.2
[2026.10.0-beta.1]: https://github.com/technicks89/Lyona/compare/v2026.08.0-beta.1...v2026.10.0-beta.1
[2026.08.0-beta.1]: https://github.com/technicks89/Lyona/releases/tag/v2026.08.0-beta.1
