# A Lyona Package Repository on Top of Arch

Status: evaluation (requested 2026-12-15). Nothing here is scheduled. It
records what it would take for Lyona to run its own pacman repository, on top
of Arch Linux and Arch Linux ARM, for:

- XLibre for x86_64 and aarch64 (#599 left aarch64 on Xorg, because XLibre
  publishes no aarch64 packages);
- a modified Linux kernel;
- modified Arch packages;
- a modified systemd.

The distribution stays Arch Linux and Arch Linux ARM, as `ROADMAP.md`
requires. CachyOS, EndeavourOS and Arch Linux ARM itself already run
repositories this way. Setting one up is a few days of work. The lasting cost is
keeping every package current, every week, for as long as it ships.

The same repository, key and pipeline would also serve the design in
`ROADMAP.md` ("Future Evaluation"): shipping Lyona itself as a signed pacman
package, for updates and rollbacks without an administrator password.

## What every package needs

- **A signing key, and a `lyona-keyring` package.** Users install the keyring
  once, and pacman then trusts what Lyona signs. It would replace the
  per-repository key handling `lyona-x-server` does for XLibre.
  - The private key is the most sensitive asset: whoever holds it can push code
    that runs as root on every Lyona machine.
  - Keep it offline or in a hardware key, or at least in a protected GitHub
    environment secret, with a written rotation plan.
- **A build pipeline:**
  - build each package in a clean chroot with Arch's own tooling (`devtools`,
    `pkgctl build`);
  - sign it, and publish it with `repo-add`;
  - x86_64 builds on GitHub's standard runners;
  - aarch64 builds on GitHub's arm64 runners, which the release workflow
    already uses for the aarch64 images. Building under QEMU is several times
    slower.
- **Hosting:**
  - GitHub Releases is enough to start: one fixed tag per architecture, which
    pacman downloads from directly.
  - Object storage behind a CDN (Cloudflare R2, for example) is sturdier once
    traffic grows.
  - Either way, `/etc/pacman.conf` gains a `[lyona]` section.
- **Its place in `pacman.conf`:**
  - Packages with names of their own (`linux-lyona`) can go anywhere.
  - Replacing an Arch package under the same name (`systemd`) needs `[lyona]`
    above `[core]`. From then on, every Lyona system depends on that copy being
    current.

## The four kinds of package, easiest first

### 1. XLibre for x86_64 and aarch64: easy, low risk

- **Names:** the packages have their own names, so nothing collides with Arch.
- **Upkeep:** rebuild XLibre's PKGBUILDs (X11Libre/pkgbuilds-arch-based) on
  each XLibre release, a few times a month. A scheduled job can watch upstream
  and build without help; someone steps in only when a build breaks.
- **What it gives:** x86_64 and aarch64 run the same server again. aarch64
  gets the default #599 gave x86_64.

### 2. A modified kernel: moderate, and well-trodden

- **Ship it under its own name,** `linux-lyona`, as CachyOS ships
  `linux-cachyos`. Arch's `linux` can stay installed as a fallback boot entry,
  so a bad kernel never leaves a machine unbootable.
- **The cost is pace.** Kernel stable releases come about weekly. Each one
  means:
  - reapplying the patches;
  - rebuilding, which takes roughly an hour or more per architecture on a
    standard runner (`ccache` helps);
  - checking it boots.
- **aarch64 needs more than one kernel:** the Raspberry Pi (`linux-rpi`) and the
  Snapdragon X laptops have different needs.
- **Check CachyOS first:** if the change is mostly configuration or a scheduler
  patch, CachyOS's kernels may already do it, and Lyona supports them already.

### 3. Modified Arch packages: depends on the change

- **Branding and defaults are cheap:**
  - a `lyona-release` package (`os-release`, the logo);
  - a `lyona-base` meta-package that pulls in Lyona's choices;
  - mirror and configuration defaults.
- **Rebuilding Arch's core packages with changes is a fork of the
  distribution.** Every changed package must follow every Arch update, and that
  grows into a full-time job quickly.
- **Trademark:** Arch's trademark policy doesn't let a derivative call itself
  Arch. "Lyona Linux" already respects that.

### 4. A modified systemd: hard, and advised against without a specific need

- **It must keep Arch's name and `pkgver`.** `systemd-libs` and many other
  packages depend on that version. The `pkgrel` is Arch's, extended so
  Lyona's build sorts newer and has its own file name (decided 2026-12-18;
  the rule is in `docs/roadmap/KERNEL-BASE-APPS.md`). An exact copy of Arch's
  version would not replace Arch's installed build.
- **Lyona's copy must ship within hours of each Arch systemd update.**
  Otherwise users' `pacman -Syu` fails with dependency conflicts, or leaves a
  partial upgrade.
- **It is on the security-critical path:** a CVE fix in Arch must come through
  Lyona just as fast.
- **Most changes need no rebuild:** drop-in units, presets, `tmpfiles.d`,
  `sysctl.d` and configuration files, as Lyona already ships its systemd
  changes.

## Ongoing effort

- **Automation:**
  - jobs that watch upstream (Arch's GitLab, kernel.org, XLibre) and rebase
    the patches;
  - a build, a boot test in a VM, then signing and publishing.

  Once built, most weeks need nobody.
- **People:** someone answers when a rebase or a boot test fails, sometimes the
  same day for a security fix.
- **Compute:**
  - GitHub-hosted runners are free for public repositories, within their
    limits: six-hour jobs, and about 14 GB of disk.
  - A kernel per architecture plus XLibre fits within that.
  - Rebuilding systemd, or many of Arch's packages, moves towards paid larger
    runners or a build machine of our own.
- **Documentation:** `SECURITY.md` records the new trust root, and `SPEC.md`
  states which packages the repository may replace.

## Suggested phases

1. **The repository itself:**
   - the keyring and the signing key;
   - CI and hosting;
   - XLibre for both architectures as its first packages.

   This is low risk, brings XLibre to aarch64, and proves the pipeline.
2. **`lyona-release` and `lyona-base`:** branding and defaults, with no forks.
3. **`linux-lyona`,** beside Arch's kernel: x86_64 first, then aarch64 board by
   board.
4. **systemd only for a change that drop-ins can't make,** kept in exact step
   with Arch, plus a small patch set.

## Open questions

The kernel and systemd questions were decided on 2026-12-17: Arch's `linux`
config with Lyona's patches and `CONFIG_RUST=n`, and a systemd build that
patches out the `birthDate` field, a change drop-ins can't make. Those
decisions and their phases are in `docs/roadmap/KERNEL-BASE-APPS.md`, which
supersedes phases 2 to 4 above (the base, the kernel and systemd).

- **What should change in the kernel, in Arch's packages and in systemd?** The
  specific changes decide whether each is a one-off job, a standing commitment,
  or something a configuration file already does.
- **Who holds the signing key, and where does signing run:** CI, or the
  maintainer's machine?
- **Where should packages be hosted** once GitHub Releases is outgrown?
