# lyona 2026.12.0-beta.2

A hot-fix for 2026.12.0-beta.1, published the day before. This is a
**pre-release**: the ISO workflow publishes every release with `--prerelease`,
and a beta is never promoted to Latest.

Everything in 2026.12.0-beta.1 is unchanged and still applies: its notes,
`docs/RELEASE-NOTES-2026.12.0-beta.1.md`, list what is new, the packages to
install, and what has and has not been tested.

Changed:
- **`lyona-update` installs `tomlplusplus` and `cli11`** when they are
  missing: these are the headers `lyona-upgrade-all` is built with, so a
  system installed before `lyona-upgrade-all` no longer stays without it.
  After you confirm an update, it asks for your password once more, for those
  two packages alone (`pacman -S --needed`, no database refresh), then builds
  and installs `lyona-upgrade-all` with the rest. Decline, or let pacman fail,
  and the update goes on without it and says how to install them, as before.
  The root helper's new `install-build-packages` subcommand has its own polkit
  action, `com.lyona.update.packages`, and installs only those two packages,
  named by the helper itself (#592).

Fixed:
- **Restart Quickshell** (Control Center, `Super`+`Shift`+`R`) stopped the
  shell and started none when the shell had itself been started by a restart:
  lyona-update's after an update, or an earlier Restart Quickshell (#592).

`CHANGELOG.md` has the complete list.

## Artifacts

| Artifact | Name |
| --- | --- |
| Source archive | `lyona-2026.12.0-beta.2.tar.gz` |
| Installer image, x86_64 | `lyona-2026.12.0-beta.2-x86_64.iso` |
| Installer image, aarch64 (UEFI) | `lyona-2026.12.0-beta.2-aarch64.iso` |
| Raspberry Pi image | `lyona-2026.12.0-beta.2-rpi-aarch64.img.xz` |
| Checksums | `lyona-2026.12.0-beta.2-SHA256SUMS` |
| Signature | `lyona-2026.12.0-beta.2.sigstore.json` |
| Architecture markers | `lyona-2026.12.0-beta.2-architecture-x86_64`, `lyona-2026.12.0-beta.2-architecture-aarch64` |

- **The signature** covers the source archive and all three images. Check an
  image with `cosign` (`docs/src/install.md`).
- **The architecture markers** hold only their architecture's name.
  `lyona-update` reads them to know which architectures a release serves.
- **The installer images** carry `iso_label=LYONA_2026_12_0_BETA2`.
- **All three images are built from the same commit, by one workflow run.**

The aarch64 targets and their status are unchanged from 2026.11.0-beta.2
(`SPEC.md` section 4).

## Upgrading

- **From 2026.12.0-beta.1:** use `lyona-update` (or Settings), or from a
  checkout run `git pull` and `./install.sh`. **Log out and back in
  afterwards.** `dwm` is unchanged, but a shell started by a restart under
  beta.1 still carries the restart marker, so its first Restart Quickshell
  fails, even with the fixed script; `./install.sh` does not restart the shell
  at all. A new login starts a clean shell.
- **This update runs beta.1's updater, once.** It does not install the header
  packages yet; updates from this release on do. If `lyona-upgrade-all` is
  missing, install them yourself, before or after the update, and the next
  update builds it:
  `sudo pacman -S --needed tomlplusplus cli11`.
- **From 2026.11.0-beta.2:** follow "Upgrading from 2026.11.0-beta.2" in the
  2026.12.0-beta.1 notes; it applies unchanged.
- **Before a rollback to beta.1:** beta.1's Restart Quickshell has the bug
  again, and its updater does not install the header packages.

## Known issues

Unchanged from 2026.12.0-beta.1 (see its notes).

## Qualification status

**Done:**
- **The beta.1 qualification** carries over for everything this release does
  not change.

**Not tested yet:**
- **The full suite** on this release's commit, on GitHub's x86_64 and aarch64
  runners: pending.
- **This release's own images:** none has been installed yet.
- **The header install on a real update:** `lyona-update` from beta.2 to the
  next release, with `tomlplusplus` and `cli11` missing, on real hardware.
  Until then it is covered only by `tests/test-lyona-update.sh`.
- Everything listed under "Not tested yet" in the 2026.12.0-beta.1 notes.
