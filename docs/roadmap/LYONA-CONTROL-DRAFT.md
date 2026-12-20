# What Lyona Should Control: Draft Notes

Status: **tabled** (2026-12-19). These are working notes from a planning
discussion, not decisions. Nothing here is scheduled, and nothing here
replaces `KERNEL-BASE-APPS.md` or `LYONA-REPOSITORY.md` until the scope is
settled.

## The goal

Lyona's apps should depend on no other developers, so Lyona can be
maintained and supported in full even if an upstream project stops. Writing
everything ourselves is the long-term aim. Until each outside piece is
replaced, it is either mirrored and buildable by Lyona alone, or a named
exception.

## Scope being considered

**Must be under Lyona's control:**

1. The kernel.
2. Arch Linux: either a full derivative distribution (as CachyOS, Devuan and
   others are built on their bases), or only kernel-style upkeep of a few
   patched Arch packages. See "Open questions".
3. The terminal.

**Most likely:**

1. Quickshell and Qt.
2. A browser: no Chromium, no Rust.
3. An email client: lightweight, with calendar and contacts. It may not be
   needed; see "Email".

Users can always install their own browsers and email clients. Lyona's own
apps are defaults, not requirements.

## The rule, as discussed

Every app Lyona builds depends only on:

1. Lyona's own code;
2. foundation libraries with a pinned source mirror under Lyona's control,
   kept both on GitHub and on the build machine, that Lyona can build and patch
   alone;
3. exceptions named in `SPEC.md`, each with a reason and a plan to replace
   it, reviewed every release.

A CI check would fail when an app gains a dependency outside those three
groups, next to the Rust guard in `KERNEL-BASE-APPS.md`.

**Exceptions for now:**

- the Arch Linux and Arch Linux ARM repositories, and pacman/libalpm;
- the toolchain, glibc, and Mesa and the GPU drivers;
- the upstream kernel (Lyona carries patches on top);
- WebKit, for the browser (WPE WebKit plus GLib, libsoup and GStreamer);
- Qt, for now (the package manager GUI and Quickshell); to be replaced later.

**Left to replace after the exceptions, easiest first:**

| Library | Used by | Effort |
|---|---|---|
| curl | package manager downloads | Low. Only HTTPS GET with resume is needed, but TLS still comes from a library (OpenSSL or similar) that needs a mirror or an exception |
| libarchive | package manager (through libalpm) | Low to medium. Packages need tar and zstd; zstd decoding is a job of its own |
| fontconfig | terminal | Medium. A simpler font lookup for Lyona |
| freetype | terminal | High. Rasterising fonts correctly is a lot of work |
| harfbuzz | terminal (ligatures, complex scripts) | Very high. st works without it, but then has no ligatures and no shaping for non-Latin scripts |
| Qt | package manager GUI, Quickshell | Very high. Needs Lyona's own toolkit (it could start from dwm's `drw.c`); the desktop shell is the largest part |

## Arch: a derivative or patched packages

- **Patched packages (the lighter option).** `LYONA-REPOSITORY.md` already
  describes it: Lyona carries patches on a handful of Arch packages (the
  kernel, systemd, XLibre) in its own `[lyona]` repository, maintained the
  same way as the kernel. Each package is a standing job, but a known and
  limited one.
- **A full derivative.** Following every Arch update grows into a full-time
  job. It would also make the build machine and the package pipeline the
  base for everything else, so it would have to come first.
- Starting with patched packages doesn't rule out moving to a derivative
  later.

## Browser

- No Chromium and no Rust rules out every Chromium and Gecko browser,
  LibreWolf and Firefox included. LibreWolf stays the default until a
  replacement exists.
- WebKit is the engine that fits. The browser must also have no GNOME
  dependencies (no GTK, no libadwaita), which rules out WebKitGTK and the
  browsers built on it (GNOME Web, surf).
- **WPE WebKit** is WebKit's official port without GTK, made for embedded
  devices. Its UI layer is up to the embedder, and it ships a Qt 6 / QML
  module (WPEQt). A Lyona browser could be C++ with a Qt/QML UI on WPE.
- WPE still uses GLib and libsoup, two lower-level GNOME libraries.
  Replacing them would mean keeping a WebKit fork. **Open question:** are
  GLib and libsoup acceptable while GTK is excluded?
- "Our own browser" means the program around the engine: tabs, address bar,
  settings and privacy defaults. The engine stays an exception. That is a
  large project, but a fraction of writing an engine.
- Ladybird (a new C++ engine) fits only if it hasn't moved to Rust. As far
  as we know it announced Rust adoption in early 2026, and it isn't ready
  for daily use. Check again before deciding.

## Email

**Thunderbird today** (from its Sept 2026 blog post and the Mozilla wiki):

- Its Microsoft support covers email only, over both EWS and the Graph API.
  Graph first shipped in Thunderbird 154; the 153 ESR has EWS only.
- Calendar and contacts don't work over either protocol yet, so outlook.com
  and Microsoft 365 calendars and contacts aren't available.
- Calendar over Graph is in progress, with no date. No contacts work was
  found.
- Microsoft is turning off EWS in Microsoft 365, so Graph is the long-term
  path.

**The mail provider decides more than the client.** As far as we know
(check current terms before relying on it):

| Provider | Mail | Calendar and contacts in other clients |
|---|---|---|
| Proton Mail | Only through Proton Mail Bridge, on a paid plan | No CalDAV or CardDAV; at most a read-only shared calendar link |
| Tuta | No IMAP; its own apps only | No |
| Mailbox.org | IMAP | CalDAV and CardDAV |
| Posteo | IMAP | CalDAV and CardDAV |
| Fastmail | IMAP and JMAP | CalDAV and CardDAV (less focused on privacy) |

- With a provider that supports IMAP, CalDAV and CardDAV, Thunderbird
  already does mail, calendar and contacts, and a Lyona email client is
  optional.
- With Proton or Tuta, no desktop client can show calendar and contacts,
  Lyona's included.
- If Lyona builds a client, it should target the open standards (IMAP,
  SMTP, CalDAV, CardDAV) first, and Microsoft Graph only if it's needed.

## Repositories, if the work goes ahead

Decided in the discussion: everything public. Only the signing key is
private, and it stays on the build machine.

| Repository | Contents |
|---|---|
| `lyona-pkgs` | One repo for every PKGBUILD (keyring, release, base, XLibre, kernel, systemd, config packages) plus the pipeline that watches upstream, builds, boot-tests and signs |
| `linux-lyona` | A workspace for writing kernel patches. The package builds from kernel.org tarballs plus the numbered patches kept in `lyona-pkgs` |
| `lyona-pm`, `lyona-term` | One repo per app: the libalpm package manager and the st-based terminal; later the browser and any email client |
| `Lyona` | Not forked. Gets small integration PRs late: the `[lyona]` section in `pacman.conf`, the keyring and `linux-lyona` in the installer, the C replacement for `inotifywait` |

Why public:

- the plan is already public in `KERNEL-BASE-APPS.md`;
- the kernel's GPL and systemd's LGPL require public source once binaries
  ship;
- `[lyona]` must be publicly downloadable for pacman;
- there's no private mirror to keep in sync;
- GitHub's free arm64 runners stay available as a backup to the build
  machine.

**Build and signing:** a dedicated build machine on the maintainer's
network.

## Order, as discussed (before the scope was tabled)

1. Repository setup and who holds the key; the "strictly technical" rule in
   `SPEC.md`. Separately, the legal check on AB 1043 before 2027-01-01.
2. `lyona-pkgs`: the keyring, the pipeline, XLibre for both architectures,
   `lyona-release` and `lyona-base`.
3. In parallel: a C helper that replaces `inotifywait`.
4. `linux-lyona` on x86_64.
5. systemd and `lib32-systemd` without `birthDate`. The kernel goes first: it
   has its own name and Arch's `linux` as a fallback, so the pipeline gets
   proven before systemd sits above `[core]`.
6. The package manager, then the terminal.
7. `linux-lyona` on aarch64: the Pi 4, then the XPS 13 9345.
8. Thunderbird and LibreWolf last, since they depend on upstream work. File
   upstream reports early so their review runs in parallel.
9. Later: the Lyona browser on WPE WebKit with a Qt UI.

## Open questions

- A full Arch derivative, or patched packages only?
- Is a Lyona browser on WPE WebKit worth the upkeep, and are GLib and
  libsoup acceptable?
- Is a Lyona email client needed, or does the choice of mail provider make it
  unnecessary?
- Which mail provider: one with IMAP, CalDAV and CardDAV, or Proton?
- When does Qt get replaced, and with what?
