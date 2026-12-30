# Security Policy

## Supported Versions

Security fixes are developed on `main` and included in the next release. While
lyona is in beta every release is a pre-release, so there is no stable line yet:
the newest published release is the supported one
(`lyona-update set-channel preview` follows them). Older releases may be asked
to upgrade before receiving a fix.

## Reporting a Vulnerability

Do not open a public issue for a suspected vulnerability. Email
`namato@technicks89.com` with the subject `lyona security report`.

Include affected versions or commits, reproduction steps, impact, relevant
logs, and any proposed mitigation. Do not include credentials, private keys,
tokens, or unrelated personal data.

The maintainer will assess severity and scope, then coordinate a fix and
disclosure when the report is confirmed. Please allow a reasonable remediation
window before public disclosure.

## Security Boundaries

The installer and helpers must preserve the privilege and configuration rules
in `SPEC.md`: package and system installation are explicit, user configuration
is preserved, downloaded artifacts are verified where checksums are available,
and privileged repair actions remain allowlisted and bounded. lyona's own
releases are signed through Sigstore by the release workflow, and
`lyona-update` refuses one whose signature does not verify (decision D-31,
`docs/RELEASING.md`). The privileged helper checks the signature again itself,
against the release workflow's identity fixed in the helper; an install it
cannot verify (a release from before signing, or an offline file) goes through
its own, explicitly worded polkit action.

## Hardening Notes

- **2026-12-28** — The aarch64 install medium uses the Arch Linux ARM mirrors
  that have a valid certificate (`ca.us`, `fl.us` and `de3`) over HTTPS, first
  in their country (#625). The rest, and the geo-balanced default, serve HTTP
  only and stay as the fallback. pacman checks every package's signature, but
  Arch Linux ARM does not sign its databases, so on HTTP whoever controls the
  network path can hold back updates or see what is downloaded; it cannot
  install a changed package. Moving an installed system to one of the three is
  a `Server` line in `/etc/pacman.d/mirrorlist`.
- **2026-12-28** — Avahi runs by default on recommended and full, on x86_64 and
  aarch64, so network printers are found (#620). It listens on UDP port 5353
  and announces the computer's name and addresses on each network it joins,
  public Wi-Fi included; Arch's configuration announces no other service, and
  lyona sets up no firewall. `disable-publishing=yes` in
  `/etc/avahi/avahi-daemon.conf` stops the announcement and keeps discovery;
  masking `avahi-daemon.service` and `avahi-daemon.socket` turns it off, and the
  installer leaves a masked unit alone. CUPS listens only on its local socket
  and `localhost:631`, and `cups-browsed`, the network entry point of the 2024
  CUPS vulnerabilities (CVE-2024-47176), is not installed. Any device on the
  network can answer for a `.local` name, as mDNS works; names in `/etc/hosts`
  are looked up first. On an install from before this, System Health's root
  helper can turn it on (#623): one fixed action, with no argument, behind the
  same polkit prompt as its other repairs. `lyona-avahi-hostname.path` watches
  `/etc/hostname`, which only root writes, and restarts a running Avahi.
- **2026-12-15** — XLibre is the X server of a new x86_64 install (#599), so
  such an install trusts the XLibre for Arch Linux maintainers' key from the
  start, with the same pinned fingerprint and checks as the opt-in below. The
  image adds the repository and key to the new system before its GPU drivers,
  so XLibre's own driver packages (`xlibre-video-amdgpu`) come from it; Mesa,
  Vulkan and NVIDIA's packages still come from Arch. Choosing Xorg at the summary, or
  `--x-server xorg`, adds neither; a proprietary NVIDIA driver, and aarch64,
  get Xorg. A system that already has an X server, and every update, keeps
  it: no update adds the repository or the key.
- **2026-12-15** — XLibre as an opt-in X server (#599): choosing it makes
  pacman trust a second third-party signer, the XLibre for Arch Linux
  maintainers' key, for a server that runs as root under `Xorg.wrap` when a
  display manager starts it. `scripts/lyona-x-server` pins that key's full
  fingerprint (`0C92313001CFCA27627B9098B97F7C613F359424`). It received the
  key from keyserver.ubuntu.com, or over HTTPS from XLibre's site, and checks
  the fingerprint in gpg's machine-readable listing before signing it locally.
  The keys a downloaded file holds are read before it is imported, and a
  file whose keys cannot be read is not imported. Every key
  the import added is deleted again when anything fails: a listing that fails
  after the import, a fingerprint mismatch, a key it cannot sign, and a switch
  that is refused, or fails before pacman changes a package. Any other key a
  download held is deleted even when the import succeeds; only the pinned key
  is ever locally signed. If `pacman-key --delete` fails, the key stays in the
  keyring, and the helper says so with the command that deletes it. A switch
  cut off part-way keeps the repository and the signed key, since finishing
  it or going back needs them; the helper says so. The repository is used
  only after that explicit choice. Switching back to Xorg removes the
  `[xlibre-stable]` section lyona added, and leaves one the user wrote. The
  key itself stays locally signed, and so trusted by pacman's shared keyring,
  until it is deleted (`pacman-key --delete`): the switch back says so.
  Verify the fingerprint again when XLibre rotates its key (it expires on
  2028-07-01).

- **2026-09-06** — closed a read-only security audit of `scripts/`, `config/`,
  `install.sh`, and `config.mk` (see `CHANGELOG.md`'s "Security" section;
  its planning document, `fcd007a:docs/SYNC-P11-SECURITY-HARDENING.md`, was removed
  once implemented): removed the last
  unverified `curl | sudo sh` and unpinned-clone-then-root-install paths in
  the installer (`install-mybash`'s Starship/fzf/zoxide fallbacks,
  `install.sh`'s `yay-bin` bootstrap), pinned the CachyOS signing key's
  fingerprint before it is locally signed, wired `xscreensaver-setup.sh`
  into `dwm-lock`'s real locker chain so it actually locks, added standard
  compiler hardening flags to the `dwm` build, closed a `.desktop`-key
  injection path in `webapp-create`, and added a dedicated polkit action for
  `dwm-settings-display`'s `pkexec` call.
