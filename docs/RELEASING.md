# Release Checklist

Release artifacts are generated from the release build configuration. Do not
use `make native` for published binaries.

1. Update `VERSION` in `config.mk` and move the applicable `CHANGELOG.md`
   entries from Unreleased into that version.
2. Commit and push the release source. The helper refuses dirty worktrees,
   version mismatches, and commits that are unavailable on GitHub.
3. Run `scripts/run-tests`.
4. Run `scripts/run-tests make check-xvfb-runtime check-monitor-tags` in isolated X11.
5. Run `scripts/run-tests make check-arch-packages` on Arch Linux.
6. Run `scripts/run-tests make check-quickshell-qml check-quickshell-health-xvfb
   check-quickshell-settings-xvfb` when QML changed.
7. Run `scripts/run-tests make check-docs`, then `npm --prefix docs ci` and
   `npm --prefix docs run build`, when published documentation changed.
8. Run `scripts/run-tests make release-check` and confirm the artifact is named
   `release/lyona-VERSION.tar.gz`. When the release ships an installer
   image, build it per "Arch installer ISO" below and confirm it is named
   `lyona-VERSION-x86_64.iso` with a matching
   `/etc/lyona-iso-release`.
9. Record the tested Arch release, architectures, X11 environments, known
   limitations, and SHA-256 checksum in the release notes, one file per
   version under `docs/`. Keep the notes of every release published
   on the Releases page, and of the one being prepared. Notes for a version
   that was never published are retired: delete the file, and point its
   `CHANGELOG.md` entry at the deleting commit (`git show COMMIT^:PATH`).
10. Tag the release only after all applicable `SPEC.md` acceptance criteria
    and required GitHub checks pass.
11. Run the ISO workflow (see "Automated ISO builds and releases" below). It
    creates the tag and the release. It builds only when the full suite is green
    for these files, and runs the suite itself when it has no result yet.

`scripts/run-tests` creates an isolated directory below
`${DWM_TEST_TMP_ROOT:-$HOME/tmp}` and removes it on success, failure, or
interruption. Store
disposable VM disks and installer logs under a separately named directory in
that same root, then delete that exact directory after qualification. Do not
use `/tmp` for ISO or VM qualification.

lyona uses calendar versioning: `YYYY.MM`, or `YYYY.MM.PATCH` for a
second (or later) release in the same month. Before releasing, set `VERSION`
in `config.mk` to the version you're cutting (there is no automatic bump —
set it by hand each time).

### Pre-releases

A version may carry an `-alpha.N`, `-beta.N` or `-rc.N` suffix, for example
`2026.10.0-beta.1`. The suffix is part of the one `VERSION` in `config.mk`, so
it reaches the source archive, the compiled `dwm -v` string, the tag, and the
installer image together — there is no separate pre-release switch to forget.

`scripts/lyona-release` publishes a suffixed version to GitHub with
`--prerelease`, so it is never promoted to Latest. Only the three channel names
above are accepted, and the counter is required: `-beta` without a number is
rejected, as is any other word.

An ISO9660 volume identifier admits only `A-Z`, `0-9` and `_` and is capped at
32 characters, so the volume label drops the suffix punctuation:
`2026.10.0-beta.1` produces `LYONA_2026_10_0_BETA1`. The ISO filename and
`/etc/lyona-iso-release` keep the full version.

A pre-release is still a release: everything in the checklist above applies,
and step 9 must state plainly which parts are unqualified.

Release through the ISO workflow ("Automated ISO builds and releases" below).
It signs the source archive and the ISO before anything is published, which
`lyona-update` requires ("Signed releases" below); a release made by hand
cannot be signed. The workflow runs `scripts/lyona-release` as:

```sh
scripts/lyona-release --version v2027.01.0 --iso lyona-2027.01.0-x86_64.iso \
	--bundle BUNDLE --notes docs/RELEASE-NOTES-2027.01.0.md --prerelease --skip-checks
```

`BUNDLE` is the signing step's bundle. The version must match `config.mk`; a
stable one has no suffix, as here, and a beta has one, such as
`v2027.01.0-beta.1`. Run by
hand, use `--dry-run` to see the plan; without `--bundle` it publishes a
release that `lyona-update` refuses.

The helper validates and hashes local artifacts before it creates a remote tag
or release. `--version` confirms the version already committed in `config.mk`;
it does not rewrite release source.

The release asset is a source archive (Sync Sprint 12 S12-19): the repository's
files under `lyona-VERSION/`, which `lyona-update` and `lyona-update-root` build
and install the way a checkout installs, plus `.lyona-commit`, the commit the
archive was made from, which an install from the archive records as
`LYONA_COMMIT` in `/etc/lyona-release` (#457). `make release` takes git's file
list, so it runs in a checkout, and the release helper requires that checkout
to be clean.

`make release-check`:

- builds the archive twice and checks the bytes are identical;
- checks for the build files and sources (`Makefile`, `config.mk`,
  `config.def.h`, the C sources and the scripts);
- checks that nothing is built or local: no binaries, no `config.h`, no
  objects, no `.git` or `release/`;
- checks that `.lyona-commit` names the checkout's `HEAD`, and that the
  extracted archive's Makefile reads it as `LYONA_COMMIT`;
- extracts the archive alone and builds it.

## Arch installer ISO

The ISO carries the same version as the rest of the project: one `VERSION` in
`config.mk` drives the source archive, the compiled `dwm -v` string, and the
installer image. Bump `config.mk` before building the image, not after.

Build the installer image on an Arch host with the `archiso` and `rsync`
packages installed (archiso does not pull in rsync, which the builder uses to
embed the checkout):

```sh
sudo scripts/build-lyona-arch-iso.sh --output release/
```

This layers `archiso/packages.x86_64`, `archiso/pacman.conf`, and this
checkout onto the system's archiso `releng` profile, then runs `mkarchiso`.
The build reads `VERSION` from `config.mk` — `--version` overrides it for test
images — and produces:

| Artifact | Value at 2026.10.0 | Value at 2026.10.0-beta.1 |
| --- | --- | --- |
| ISO filename | `lyona-2026.10.0-x86_64.iso` | `lyona-2026.10.0-beta.1-x86_64.iso` |
| Volume label (`iso_label`) | `LYONA_2026_10_0` | `LYONA_2026_10_0_BETA1` |
| `iso_application` | `lyona 2026.10.0 Arch Linux install medium` | `lyona 2026.10.0-beta.1 Arch Linux install medium` |
| On-medium stamp | `/etc/lyona-iso-release` | `/etc/lyona-iso-release` |

`/etc/lyona-iso-release` records `LYONA_ISO_VERSION`,
`LYONA_ISO_LABEL`, `LYONA_ISO_COMMIT`, and `LYONA_ISO_BUILD_DATE`,
so a booted medium identifies exactly which build it came from. Report the
version from that file in qualification notes and bug reports.

Use `--profile-only` to stage and inspect the branded archiso profile without
root or `mkarchiso`; `tests/test-arch-iso-builder.sh` uses that path to verify
the version reaches every field above. Set `LYONA_RELENG_DIR` if the
`releng` profile is not at `/usr/share/archiso/configs/releng`.

The build produces an ISO on Arch Linux (the release workflow builds one for
every release). **VM qualification, 2026-10-03:** images built on the
maintainer's host were installed in a QEMU/KVM virtual machine three times,
each run finding faults fixed before the next (`CHANGELOG.md`,
`2026.10.0-beta.2`). The last run:
- **Image:** `lyona-2026.10.0-beta.1-x86_64.iso` built at the pre-`beta.2`
  commit of this work, SHA-256
  `19341b4cbb95cfe58a90b77de90660e277b27bb2a3418915f5fb15e1a3f17beb`,
  `archiso` 91-1, Arch with the CachyOS repositories.
- **Machine:** x86_64, UEFI (OVMF), a standard VGA adapter, no NVIDIA GPU,
  4 GiB, a 30 GiB virtio disk, btrfs, no encryption.
- **Result:** packages resolved and the wizard completed with no manual
  help; the installed system booted to LightDM, and dwm and the managed
  shell came up (the launcher, the power menu).

**VM qualification, 2026-10-09** (`2026.10.0-beta.6`, #280; details in
`docs/evidence/280-config-split.md`):
- **Image:** `lyona-2026.10.0-beta.6-x86_64.iso` built from the release tree,
  SHA-256 `9956f9f10da9bc5d12b88dd9c6edd2ec6a9bced471dd804f3f52686c3144bc32`,
  `archiso` 91-1, squashfs-tools 4.6.1, Arch with the CachyOS repositories.
- **Machine:** QEMU 11.1.2 with KVM, q35, x86_64, UEFI (OVMF), a standard VGA
  adapter, no NVIDIA GPU, 4 GiB, a 32 GiB virtio disk.
- **Result:** fresh installs with btrfs (this image) and ext4 (an earlier
  build of the same release) reached the desktop, and 96 desktop checks passed
  on each. `lyona-update` applied and rolled back with the release's own code,
  and from a fresh `2026.10.0-beta.5` install to `beta.6` with beta.5's updater.

**VM qualification, 2026-10-19** (details in
`docs/evidence/arch001-archinstall-4.5.md` and
`docs/evidence/arch001-wizard-fallback.md`):
- **Image:** the release workflow's `lyona-2026.10.0-beta.6-x86_64.iso`,
  SHA-256 `1c1722b6d0b6cd400e45d09a8fddaa571598e17343b119b0505d41ae4ef13a84`,
  archinstall 4.5-1.
- **Machine:** QEMU 11.1.2 with KVM, q35, x86_64, a standard VGA adapter, no
  NVIDIA GPU, 4 GiB, a 40 GiB virtio disk; UEFI (OVMF), and SeaBIOS for one
  run.
- **Result:** the wizard (UEFI, btrfs) and the manual `archinstall` fallback
  (UEFI, ext4) each reached the desktop. The archinstall 4.5 configuration
  installed and booted under UEFI with btrfs in LUKS and under legacy BIOS
  with ext4, without postinstall.

**Legacy BIOS, 2026-10-19** (`docs/evidence/arch004-legacy-bios.md`): an image
built from `main` at `2b7d9cc` (SHA-256
`1237d292fe1a2b0b3c2b196ce1593ee72e1ba3021f0adcf201194286880c924a`,
archinstall 4.5-1) went through the wizard under SeaBIOS (ext4) to the
desktop, in the same kind of VM.

**LUKS, 2026-10-19** (`docs/evidence/arch002-luks-desktop.md`): the same image
went through the wizard under UEFI with btrfs in LUKS. The passphrase prompt at
boot opened the root volume, and the system reached the desktop.

**VM qualification, 2026-10-24** (`2026.10.0-beta.7`; details in
`docs/evidence/arch005-beta7-image-qualification.md`):
- **Image:** the release workflow's `lyona-2026.10.0-beta.7-x86_64.iso`,
  SHA-256 `0a63f0292ecb0baebfe4788316939a72e6b32a5ce5658fcab3fcc67b244eb834`,
  archinstall 4.5-1, linux 7.2.11.arch1-1 on the medium.
- **Machine:** QEMU 11.1.2 with KVM, q35, x86_64, UEFI (OVMF), a standard VGA
  adapter, no NVIDIA GPU, 4 GiB, a 40 GiB virtio disk.
- **Result:** the wizard (btrfs, defaults) reached the desktop in 3 m 10 s;
  48 desktop checks, three logout cycles and the #448 Xorg-kill relogin
  passed. A fresh beta.6 image install was updated to beta.7 with beta.6's
  `lyona-update` (signature verified, user files kept), passed the same 48
  checks, rolled back to beta.6, and was updated again. The rollback left
  beta.7's new `install-yay` command behind.

**NVIDIA detection on real hardware, 2026-10-29:** on a machine with a GeForce
GTX 1080 Ti (`10de:1b06`, which `config/nvidia-legacy-gpus.tsv` maps to the
legacy `580xx` branch), the installer detected the card and installed the
NVIDIA driver. Stability and gaming on that driver are not yet tested.

**VM qualification, 2026-12-31 and 2027-01-01** (`2027.01.0-beta.1`):
- **Images:** the release workflow's `lyona-2027.01.0-beta.1-x86_64.iso`,
  SHA-256 `650a2bbadf02d7a44fb4200368ba419db43bac436d067a4d29ece525f2df2a9a`, and
  `lyona-2027.01.0-beta.1-aarch64.iso`, SHA-256
  `4b73bac2eb9a3de66cd79117b9305b1d13c19f9b31fa7bda7e23ccb227296873`.
- **Machines:** QEMU, UEFI, a standard VGA adapter on x86_64 (KVM, 4 GiB), and
  an emulated aarch64 machine.
- **Result:** fresh installs of both reached the desktop and passed the 48 desktop
  checks. A 2026.12.0 install was updated to the beta and rolled back: 48 checks
  passed after each, and the rollback restored every system file. On aarch64 the
  wizard offered the USB stick it was started from as the disk to erase. That was
  fixed (#640), and images built from the fix, started from a USB stick, installed
  on both architectures and passed the 48 checks.
- **Real machines:** an x86_64 desktop and an ARM laptop were updated from
  2026.12.0 and rolled back over SSH, without errors.

**Still untested:** stability and gaming on the NVIDIA driver, the current
(non-legacy) NVIDIA driver and `470xx`, other real hardware, and Wi-Fi
installs. Do not treat a release as qualified on hardware until it has been.

### The aarch64 medium

ARM Sprint 2 (`docs/sprints/ARM-SPRINT-2-GENERIC-IMAGE.md`) adds an aarch64
UEFI medium on Arch Linux ARM. The release workflow builds it with the
others (ARM5-01), and releases carry it since `2026.11.0-beta.1`. Which machines it is supported on, and which are
experimental, is `SPEC.md` section 4's table. It builds only
on an aarch64 host, natively (`docs/sprints/ARM64.md` A-3), and needs
archiso 91 or later, which Arch Linux ARM does not package, so a checkout of
it provides `mkarchiso` and the `releng` profile:

```sh
git clone --branch v91 https://gitlab.archlinux.org/archlinux/archiso.git
sudo LYONA_MKARCHISO="$PWD/archiso/archiso/mkarchiso" \
	LYONA_RELENG_DIR="$PWD/archiso/configs/releng" \
	scripts/build-lyona-arch-iso.sh --arch aarch64 --output release/
```

`mkarchiso` needs `arch-install-scripts`, `squashfs-tools`, `libisoburn`,
`mtools`, `dosfstools`, `erofs-utils`, `mkinitcpio-archiso` and `grub` on the
host, and the builder needs `rsync` and, for aarch64, `systemd-ukify` (it
refuses to build without it). It produces
`lyona-VERSION-aarch64.iso`. The medium is the x86_64 one with
`archiso-aarch64/`'s package layer, `pacman.conf` and kernel-name hook,
and the builder's changes to `releng` for Arch Linux ARM: UEFI only
(systemd-boot), `linux-aarch64`, SquashFS with the arm64 filter alone, and no
`memdisk` hook. Each change is explained in
`docs/evidence/arm2-01-spike.md` and checked by
`tests/test-arch-iso-builder.sh`. The kernel on the medium carries the
Snapdragon X device trees (ARM6-02): the builder runs a copy of `mkarchiso`
made by `scripts/lyona-mkarchiso-dtb` that fuses them, with systemd's EFI stub
and hardware-ID table, into the kernel, so one medium boots each covered laptop
and any other machine boots as before (`tests/test-arch-iso-dtb.sh`). Its wizard installs lyona with archinstall,
as on x86_64, with the aarch64 differences in
`docs/evidence/arm2-03-installer.md` (ext4 and ext4 with LUKS, on QEMU/KVM),
and it downloads from Arch Linux ARM's mirrors, not reflector's
(`docs/evidence/arm2-04-mirrors-keyring.md`). ext4 and btrfs installs from
it reached a working desktop on three virtual machine configurations on GB10
(`docs/evidence/arm2-05-generic-image.md`), and it is validated on a Dell XPS 13
9345 (`docs/evidence/arm6-06-xps13-9345.md`); UTM and Parallels are untested.

### The Raspberry Pi image

ARM Sprint 3 (`docs/sprints/ARM-SPRINT-3-RASPBERRY-PI.md`) adds a ready-to-write
image for the Raspberry Pi 4 and Pi 5, one image for both (A-5). A Pi has no
installer: the image is the installed system, without a user, and its first
boot asks the questions, creates the user and finishes the install for them
(`rpi/lyona-firstboot.sh`, ARM3-02). Releases carry it since
`2026.11.0-beta.1`. It was validated
on a real Raspberry Pi 4 on 2026-11-04 and 2026-11-05: built on that Pi,
written to an SD card, through the first boot to a working desktop, with an
update and a rollback (`docs/evidence/arm3-06-raspberry-pi.md`). It builds
natively on an aarch64 Arch Linux ARM host as root. The first builds ran in
the privileged `lyona-archlinuxarm` container on GB10, which is no longer
available (2026-10-27). By hand, it builds on a Raspberry
Pi 4 (4 GB) running Arch Linux ARM, with about 15 GB free: there, from the
Pi's own SD card, it took about 1 h 29 min. Run it as a `systemd-run` unit,
so a dropped SSH session does not stop it. The release build runs on GitHub's
arm64 runner:

```sh
sudo scripts/build-lyona-rpi-image.sh --output release/
```

The builder needs `arch-install-scripts`, `rsync`, `util-linux`, `e2fsprogs`
(1.47 or later, for `mkfs.ext4 -d`), `dosfstools`, `mtools`, `xz` and `git`,
and network access. It produces `lyona-VERSION-rpi-aarch64.img.xz` and its
`.sha256`. It `pacstrap`s the dependency map's `rpi-image` profile (the
Raspberry Pi kernel `linux-rpi`, its firmware and device trees) into a
directory, runs `install.sh --profile full` there as a temporary build user,
adds the boot configuration and the lyona boot splash (ARM3-03: `config.txt`
stays the kernel package's and includes `rpi/lyona.txt`, lyona's settings, then
`custom.txt`, the user's; Plymouth's hook and `vc4` go in the initramfs, and
`splash` on the command line; `LYONA_SPLASH_PALETTE` names the palette, default
`tokyonight`) and the first boot, then removes that user and everything
personal, and makes the MBR disk image
(a 512 MiB FAT32 boot partition and an ext4 root just large enough) from the
directory, with no loop device. `--check-root DIR` checks a root filesystem
the way the builder does before it makes the image.
`docs/evidence/arm3-01-pi-image-builder.md` records a build.

### Signed releases

The release workflow signs what users install, the ISOs, the Raspberry Pi
image and the source archive, from `2026.10.0-beta.2` on (the aarch64 images
from the first release that carries them) (decision D-31, reversing D-14). It records one
build-provenance attestation for both, signed keylessly through Sigstore with
the run's GitHub identity. There is no signing key to keep or rotate: the
signature names the repository, the workflow file, the branch (`main`) and the
commit it was built from.

The signing is its own job (GHSA-xfhv-7h9c-m966). The build job runs the
repository's code and freshly synced packages in a privileged container, so it
has a read-only token and cannot sign. The `sign` job, the only one with the
OIDC token Sigstore signs with, runs no repository code: it downloads the
images and the source archive the builds made and attests them with pinned
actions.
The signature still names `build-iso.yml` on `main`, whichever job signs, so
`lyona-update`'s check is unchanged.

The files are signed before anything is published. `scripts/lyona-release
--bundle` then publishes the signature as `lyona-VERSION.sigstore.json`, and
refuses a bundle that does not name the digests of the archive and every image
it uploads; the archive is reproducible, so its rebuild is the file that was
signed. The attestation is also kept in the repository's attestation store.

`lyona-update` checks the signature with `cosign` before it unpacks a release,
and refuses one that does not verify or has no bundle. To check a download by
hand, with `cosign` (which refuses a file over 128 MiB, as an image is, unless
its limit is raised):

```sh
COSIGN_MAX_ATTACHMENT_SIZE=4GB cosign verify-blob-attestation --bundle lyona-VERSION.sigstore.json \
	--type https://slsa.dev/provenance/v1 \
	--certificate-oidc-issuer https://token.actions.githubusercontent.com \
	--certificate-identity https://github.com/technicks89/Lyona/.github/workflows/build-iso.yml@refs/heads/main \
	lyona-VERSION-x86_64.iso
```

Or, logged in to the GitHub CLI: `gh attestation verify FILE --repo
technicks89/Lyona`. Either succeeds only for a file this repository's workflow
built. A release made by hand with `scripts/lyona-release` and no `--bundle` is
not signed, and `lyona-update` refuses it: publish through the workflow. The
architecture markers are not signed; each holds only its architecture's name.

### Using the ISO

**UEFI or legacy BIOS.** The wizard installs GRUB, which boots both (#235):
on UEFI, from an EFI system partition, in the removable fallback path; on a
legacy BIOS, from an MBR disk with an ext4 `/boot`.

Booting the image auto-logs into a root shell on tty1 (standard archiso
behavior) and **automatically launches `lyona-install`** — no command to
type. (A `/root/.lyona-install-done` sentinel, written once the base
install succeeds, stops it from relaunching and re-wiping the disk on a
later tty1 relogin; re-run `lyona-install` by hand if you ever want to.)

It's a short, opinionated wizard drawn with `gum`, not `archinstall`'s own
menu system: a LYONA wordmark banner, then keyboard layout (applied to the
console at once), Wi-Fi when there is no wired network, target disk, btrfs
or ext4 (each with optional LUKS encryption), username/password, hostname,
timezone (detected online after the user agrees, and confirmed), package mirrors, and, only if an NVIDIA
GPU is detected, a driver choice. The summary can change any one answer. There is one image for every GPU (SPEC.md).

- **A supported card:** on a Turing (GTX 16xx, RTX 20xx) or newer GPU, the
  choice recommends the proprietary driver, with open-source nouveau as the
  alternative. The driver is `nvidia-open`, or `nvidia-open-dkms` with any
  other kernel.
- **An older card (Sync Sprint 14):** a Maxwell, Pascal or Volta card (GTX
  750 to GTX 10xx) is offered the legacy 580xx driver, and a Kepler card (GTX
  600 and 700) the 470xx one.
  - The device ID decides, through `config/nvidia-legacy-gpus.tsv`, generated
    from NVIDIA's own table by `scripts/lyona-nvidia-gpu-table`.
  - The driver comes from the CachyOS repository when the medium added it, and
    is otherwise built from a pinned AUR PKGBUILD (`docs/AUR-PACKAGES.md`).
  - An AUR-built driver is not updated by `pacman -Syu`; the user updates it
    with `yay`, and the install's closing message says so.
- **A card no packaged driver supports** (Fermi and older) keeps nouveau
  without a prompt, and the summary says why.
- **Not yet hardware-tested:** the legacy driver path has been tested only
  against a stub chroot (S14-04).

There is no
desktop-environment or package picker; this always installs lyona.
After a summary and a final "Wipe `$DISK` and install" confirmation, it
generates an `archinstall` JSON config (an ESP and a root of the chosen
filesystem, encrypted when chosen; GRUB, zram swap, NetworkManager)
and runs `archinstall --config ... --creds ...
--silent` fully unattended — no menus to navigate. Once that completes, it
automatically runs `lyona-postinstall.sh` to finish the lyona
install.

The `archinstall` JSON schema is version-sensitive. It was first validated
by running real installs against loop devices, not just archinstall's own
bundled `examples/config-sample.json` (which is stale/wrong for 4.4 in
several fields), and was last validated against archinstall 4.5 on
2026-10-19, with VM installs on UEFI with LUKS and on legacy BIOS
(`docs/evidence/arch001-archinstall-4.5.md`). If this profile bumps the
archinstall package version, re-validate the schema in
`archiso/airootfs/root/lyona-install.sh` before trusting it again.

**Manual fallback** (custom partitioning): boot the ISO,
run `archinstall` yourself, then run `/root/lyona-postinstall.sh`
directly — it only requires a mounted target at `/mnt` with a regular user
already created, and works the same whether `lyona-install` or a manual
`archinstall` run got you there. It also handles a GPU driver, NetworkManager (with a profile for the Wi-Fi network the live medium is
connected to, read from iwd), and low-memory swap (`LYONA_NVIDIA_DRIVER=1` installs
the proprietary NVIDIA driver, which the wizard would have recommended),
before installing the lyona package profile
itself, then removes its temporary passwordless `sudo` rule. `lyona-upgrade-all`
comes with that install's build; the image no longer builds Topgrade (#569).

Install the image in a KVM virtual machine before treating it as
release-qualified. Boot the live medium, run `lyona-install` to
completion, reboot from the installed virtual disk, and verify LightDM, dwm,
and the managed Quickshell shell. Record the source ISO checksum, firmware
mode, architecture, package-resolution result, first-boot result, and
untested hardware. A container can validate package availability, but it
cannot replace the required boot and first-session VM qualification.

### Automated ISO builds and releases (CI)

`.github/workflows/build-iso.yml` builds the ISO in a privileged
`archlinux:base-devel` container (`build-iso`), signs it (`sign`), then
creates the tag and the release (`release`). The container image is pinned by
digest: to move to a newer one, `docker pull archlinux:base-devel`, read the
digest with `docker inspect --format '{{json .RepoDigests}}'
archlinux:base-devel`, and replace it everywhere it is used: `build-iso.yml`,
`full-suite.yml`, `c-cpp.yml` and `scripts/ci-env.sh` (`make check-ci-parity`
checks they match). Before anything is built, the full suite must be green for
these files. The `find-suite` job looks for its result
(`scripts/ci-suite-passed.sh`), from **Full suite (manual)** with its default
choices or from an earlier run of this workflow, on the release commit or on the
branch it was squash-merged from unchanged:
- **Every job passed:** the build starts.
- **Still running:** it waits for that run, for up to 170 minutes.
- **A job failed:** it stops and names the job and its run. Run that job again by
  itself, or the suite, then start the release again.
- **No result, or not for every job:** it runs the suite in this same run
  (`full-suite`), and builds only when that is green. When a job of it fails,
  **Re-run failed jobs** runs it again and goes on with the release.

`full-suite-passed` then checks the result of each job by its name. The newest
result of each job counts. A job that was cancelled does not count, unless it had
run for ten minutes: then it may have hung until its time limit, and counts as
failed. The ISO workflow is run by hand, from the Actions tab or:

```sh
gh workflow run build-iso.yml -f channel=main -f notes=docs/RELEASE-NOTES-2027.01.0.md
gh workflow run build-iso.yml -f channel=beta -f notes=docs/RELEASE-NOTES-2027.01.0-beta.1.md
```

It asks for the channel:
- **beta:** `VERSION` in `config.mk` must have an `-alpha.N`, `-beta.N` or
  `-rc.N` suffix.
- **main:** `VERSION` must be a plain `YYYY.MM.PATCH`.

A mismatch fails in seconds, before anything is built. So commit the new
`VERSION` (and `CHANGELOG.md`) first, and push it.

What it does:
- **The images** (ARM5-01): builds the x86_64 ISO, then, on GitHub's arm64
  runner, the generic aarch64 ISO (`build-aarch64-iso`) and the Raspberry Pi
  image (`build-rpi-image`), each in a privileged Arch Linux ARM container
  that `scripts/ci-archlinuxarm-image.sh` makes from Arch Linux ARM's signed
  root filesystem, through `scripts/ci-release-aarch64.sh`. Each is kept as a
  workflow artifact. The aarch64 jobs start after the x86_64 job's version
  and tag check.
- **The tag and the release:** only once every image has built (the release
  job needs all three build jobs, and none may be skipped or fail silently),
  it runs `scripts/lyona-release` with `--prerelease`. That creates `vVERSION`
  at the run's commit, with the source archive `lyona-update` installs from,
  `lyona-VERSION-x86_64.iso`, `lyona-VERSION-aarch64.iso`,
  `lyona-VERSION-rpi-aarch64.img.xz`, and a `SHA256SUMS` of all of them.
  `notes` is an optional release notes file in the repository.
- **One release, both architectures** (#53): the release carries two
  marker assets, `lyona-VERSION-architecture-x86_64` and
  `lyona-VERSION-architecture-aarch64` (`--architecture`), which
  `lyona-update` reads to know which architectures a release serves. A release
  without markers, as the earlier ones, serves x86_64 only. The markers are
  made only because the run built every image: there is no release for one
  architecture alone.
- **Every release starts as a pre-release.** A beta stays one. A main release
  stays one until you promote it, once its ISO has passed the VM
  qualification above.
- **Reruns:** rerunning for a `VERSION` already tagged at the same commit
  replaces the release's assets. A `VERSION` tagged at another commit is
  refused; bump `VERSION` to release again.

#### Who can release, and the release token

Only the repository's **admins and maintainers** can run either release
workflow. Each starts with an `authorize` job, which asks GitHub for the role of
whoever started the run and refuses anything but `admin` or `maintain`. It
follows the collaborator list as it changes.

The tag needs an admin's token. The "Lock Tags" ruleset lets only admins
create, move or delete tags, and the workflow's own `GITHUB_TOKEN` is not an
admin. On a personal repository the ruleset's bypass list cannot name GitHub
Actions. So the release step uses `RELEASE_TOKEN`: an admin's fine-grained
personal access token, kept as a secret of the `release` environment.
`build-iso.yml` fails before building anything when that secret is missing.

To set it up, once, and again when the token expires:

1. **Create the token** (GitHub -> Settings -> Developer settings -> Personal
   access tokens -> Fine-grained tokens):
   - Repository access: only `technicks89/Lyona`.
   - Repository permissions: Contents, read and write. Nothing else.
   - Expiration: your choice; note the date.
2. **The environment:** Settings -> Environments -> `release`, with deployment
   branches limited to `main`. A run from any other branch cannot use it.
3. **Store the token** in that environment, not as a repository secret:

   ```sh
   gh secret set RELEASE_TOKEN --env release
   ```

Maintainers can run the release, and it uses the token, but cannot read it.
Only admins can change the environment or its secret.

To promote a qualified main release, run `.github/workflows/promote-releases.yml`
by hand with its tag:

```sh
gh workflow run promote-releases.yml -f tag=v2026.10.0
```

It makes the release a normal one, and the latest unless a newer stable release
already is. It refuses a beta tag, a tag with no release, and a draft, and does
nothing for a release that is already normal. Nothing promotes a release
automatically.
