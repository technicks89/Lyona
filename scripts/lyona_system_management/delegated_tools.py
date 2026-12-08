"""Trusted delegated administration tools and the terminal they open in."""

from __future__ import annotations

import os
import shutil
import signal
import stat

from . import shared


# D-3 (docs/sprints/UPSTREAM-SYNC.md#open-decisions), decided 2026-09-15: neither
# upstream's lxqt-admin-user (accounts-open) nor dnfdragora (sources-open)
# exists in Arch's official repositories. Both ship permanent `unavailable`
# (see delegated_command()) rather than an unverified AUR dependency or a
# new privileged repo-editing surface. Only printers-open has a real fixed
# executable; system-config-printer is confirmed in Arch `extra`.
DELEGATED_TOOLS = {
    "printers-open": ("/usr/bin/system-config-printer", "Printers"),
}
# password-open runs passwd in the terminal Super+X opens: dwm-terminal chooses
# it, as it does for the key (#552), with only root-owned folders on its PATH,
# so a program a user's own folder holds cannot be the terminal passwd runs in.
PASSWORD_PATH = "/usr/local/bin:/usr/bin:/bin"
# Bash start-up inputs: the bash that runs dwm-terminal must not read them.
SHELL_STARTUP_VARIABLES = ("BASH_ENV", "ENV", "SHELLOPTS", "BASHOPTS")


# Sync Phase 9 (92ec6e2:docs/SYNC-P9-REGIONAL-MUTATION.md §3): delegated
# administration for accounts/password/printers/software-sources.
# `password-open` has no fixed executable -- it launches Lyona's own
# `dwm-terminal -e passwd`, which opens the terminal Super+X opens (#552).
def trusted_delegated_executable(path: str, basename: str) -> str:
    """Resolve an unprivileged launch target into a root-controlled executable path."""
    try:
        resolved = os.path.realpath(path, strict=True)
        if os.path.basename(resolved) != basename:
            raise shared.SnapshotFailure("unsupported", "The configured administration command has an unsupported identity")
        current = resolved
        while True:
            value = os.stat(current, follow_symlinks=False)
            expected_type = stat.S_ISREG if current == resolved else stat.S_ISDIR
            if not expected_type(value.st_mode) or value.st_uid != 0 or value.st_mode & 0o022:
                raise shared.SnapshotFailure("unsupported", "The administration command is not in a root-controlled executable path")
            if current == "/":
                break
            current = os.path.dirname(current)
        if not os.access(resolved, os.X_OK):
            raise shared.SnapshotFailure("permission-denied", "The administration command is not executable")
        return resolved
    except FileNotFoundError as error:
        raise shared.SnapshotFailure("missing-provider", "The required administration command is not installed") from error
    except OSError as error:
        raise shared.SnapshotFailure("internal", "The administration command could not be inspected") from error


def delegated_command(action: str) -> tuple[tuple[str, ...], str]:
    """Resolve only fixed administration entries; unavailable tools are capability-local."""
    if not isinstance(action, str) or action not in shared.DELEGATED_ACTIONS:
        raise shared.SnapshotFailure("malformed", "Unknown delegated administration action")
    if action == "accounts-open":
        raise shared.SnapshotFailure("unsupported",
            "No account-management tool is packaged for Arch; see docs/src/settings.md", "unsupported")
    if action == "sources-open":
        raise shared.SnapshotFailure("unsupported",
            "No interactive repository editor is packaged for Arch; edit /etc/pacman.conf directly, "
            "see docs/src/settings.md", "unsupported")
    if action in DELEGATED_TOOLS:
        path, label = DELEGATED_TOOLS[action]
        return (trusted_delegated_executable(path, os.path.basename(path)),), label
    # action == "password-open"
    passwd = trusted_delegated_executable("/usr/bin/passwd", "passwd")
    helper = shutil.which("dwm-terminal", path=PASSWORD_PATH)
    if helper is None:
        raise shared.SnapshotFailure("missing-provider", "The managed terminal launcher is not installed")
    helper = trusted_delegated_executable(helper, "dwm-terminal")
    environment = trusted_delegated_executable("/usr/bin/env", "env")
    bash = trusted_delegated_executable("/usr/bin/bash", "bash")
    # A terminal named by path could be outside the root-owned folders: the
    # choice then falls back to hotkeys.toml's name, or the automatic one.
    unset = ("-u", "DWM_TERMINAL") if "/" in os.environ.get("DWM_TERMINAL", "") else ()
    # DWM_TERMINAL_TRUSTED: dwm-terminal uses only a terminal whose program and
    # folders are root-owned and writable by no one else; its test owner
    # override never reaches it. A fixed interpreter, not the helper's env
    # shebang through PATH.
    return (environment, *unset, "-u", "DWM_TERMINAL_TRUST_UID", "PATH=" + PASSWORD_PATH,
            "DWM_TERMINAL_TRUSTED=1", bash, helper, "-e", passwd), "Password change"


def launch_delegated_tool(command: tuple[str, ...]) -> None:
    """Accept a resolved fixed exec without waiting for the tool's internal administration."""
    if not hasattr(os, "POSIX_SPAWN_CLOSEFROM"):
        raise shared.SnapshotFailure("unsupported", "Isolated administration launches are unavailable")
    accepted = False
    try:
        null = os.open("/dev/null", os.O_RDWR | os.O_CLOEXEC)
        try:
            actions = [(os.POSIX_SPAWN_DUP2, null, descriptor) for descriptor in (0, 1, 2)]
            actions.append((os.POSIX_SPAWN_CLOSEFROM, 3))
            launch_environment = {name: value for name, value in os.environ.items()
                if name not in SHELL_STARTUP_VARIABLES and not name.startswith("BASH_FUNC_")}
            os.posix_spawn(command[0], command, launch_environment, file_actions=actions,
                setsid=True, setsigmask=(),
                setsigdef=(signal.SIGPIPE, signal.SIGINT, signal.SIGTERM, signal.SIGHUP))
            accepted = True
        finally:
            os.close(null)
    except FileNotFoundError as error:
        raise shared.SnapshotFailure("missing-provider", "The administration tool is no longer installed") from error
    except PermissionError as error:
        raise shared.SnapshotFailure("permission-denied", "The administration tool could not be launched") from error
    except NotImplementedError as error:
        raise shared.SnapshotFailure("unsupported", "Isolated administration launches are unavailable") from error
    except OSError as error:
        if accepted or isinstance(error, InterruptedError):
            raise shared.SnapshotFailure("interrupted", "Administration launch observation was interrupted; the tool may already be open") from error
        raise shared.SnapshotFailure("internal", "The administration tool could not be launched") from error
