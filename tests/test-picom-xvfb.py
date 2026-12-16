#!/usr/bin/env python3
"""Exercise real Picom, configuration watching and Appearance on an isolated X server."""

import contextlib
import ctypes
import ctypes.util
import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import ImageGrab

import lyona_tmp  # noqa: F401,E402  (workspaces under the test root, not /tmp)
import lyona_xvfb  # noqa: E402  (Xvfb's -displayfd, read to its newline)

repo = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader(
    "picom_runtime", str(repo / "scripts/dwm-settings-picom")
)
spec = importlib.util.spec_from_loader(loader.name, loader)
picom = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
loader.exec_module(picom)


def wait_until(callback, description, seconds=10):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if callback():
            return
        time.sleep(0.05)
    raise AssertionError(description() if callable(description) else description)


def main():
    for command in ("Xvfb", "picom", "quickshell", "dbus-run-session", "inotifywait"):
        if not shutil.which(command):
            raise RuntimeError(f"{command} is required")
    primary = picom.processes()
    xvfb = shell = connection = observer = None
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as directory:
        work = Path(directory)
        home, config, data, runtime = [
            work / p for p in ("home", "config", "data", "runtime")
        ]
        for path in (home, config, data, runtime):
            path.mkdir(mode=0o700)
        env = {
            **os.environ,
            "HOME": str(home),
            "XDG_CONFIG_HOME": str(config),
            "XDG_CONFIG_DIRS": str(work / "vendor"),
            "XDG_DATA_HOME": str(data),
            # The shell runs the Picom helper staged below from the override.
            "LYONA_DEV_SCRIPTS": str(data / "checkout/scripts"),
            "XDG_STATE_HOME": str(work / "state"),
            "XDG_RUNTIME_DIR": str(runtime),
            "DWM_PICOM_CONFIG": "",
            "PICOM_BACKEND": "",
            "QT_QUICK_BACKEND": "software",
            "QSG_RHI_BACKEND": "software",
            "QT_QPA_PLATFORMTHEME": "",
        }
        read_fd, write_fd = os.pipe()
        try:
            with open(work / "xvfb.log", "w") as log:
                xvfb = subprocess.Popen(
                    [
                        "Xvfb",
                        "-displayfd",
                        str(write_fd),
                        "-screen",
                        "0",
                        "1024x768x24",
                        "-nolisten",
                        "tcp",
                        # Picom is often the only client here: without this,
                        # each stop resets the server, dropping its atoms and
                        # properties before the next start (#389).
                        "-noreset",
                    ],
                    pass_fds=(write_fd,),
                    stdout=log,
                    stderr=log,
                )
            os.close(write_fd)
            # To its newline: Xvfb writes it separately, and a pipe closed
            # before then makes Xvfb exit (#393).
            display = lyona_xvfb.read_display(read_fd, 10)
            # Before the match: a failed match's cleanup stops this display's Picom.
            env["DISPLAY"] = display
            lyona_xvfb.match_screen(display)  # XLibre reports a 1280x1024 output (#599)

            def helper(*args, success=True):
                result = subprocess.run(
                    [str(repo / "scripts/dwm-settings-picom"), *args],
                    env=env,
                    text=True,
                    capture_output=True,
                    timeout=25,
                    check=False,
                )
                if success and result.returncode:
                    raise AssertionError(result.stderr)
                return json.loads(result.stdout) if success else result

            conf = config / "picom.conf"
            shipped = repo / "config/picom/picom.conf"
            shipped_text = shipped.read_text()
            helper("start")
            fresh = helper("status")
            # #244: with no configuration of the user's own, lyona's lean default is
            # the source. It is never edited in place: the first edit copies it.
            assert fresh["path"] == str(shipped), fresh["path"]
            assert not fresh["editable"] and fresh["copyable"] and not conf.exists(), fresh
            helper("copy-config", fresh["revision"])
            assert conf.exists()
            copied = helper("status")
            assert copied["editable"] and copied["path"] == str(conf), copied
            helper("set-opacity", "100", "100", copied["revision"])
            assert shipped.read_text() == shipped_text, "lyona's default was edited in place"
            helper("stop")
            print("PASS: first edit copies lyona's default", flush=True)
            conf.write_text(
                'backend="xrender";\nactive-opacity=1.0;\ninactive-opacity=1.0;\nfading=false;\nshadow=false;\nuse-ewmh-active-win=true;\n'
            )
            helper("start")
            before = helper("status")
            assert before["running"] and before["effective"] == "xrender"
            with ThreadPoolExecutor(max_workers=4) as pool:
                snapshots = list(pool.map(lambda _: helper("status"), range(8)))
            assert all(s["editable"] and s["running"] for s in snapshots)
            print(
                "PASS: diagnostic probes never appear as duplicate compositors",
                flush=True,
            )
            helper("set-opacity", "90", "50", before["revision"])
            assert helper("status")["inactive"] == 50

            lib = ctypes.CDLL(ctypes.util.find_library("X11"))
            lib.XOpenDisplay.argtypes = [ctypes.c_char_p]
            lib.XOpenDisplay.restype = ctypes.c_void_p
            lib.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
            lib.XDefaultRootWindow.restype = ctypes.c_ulong
            lib.XCreateSimpleWindow.argtypes = [
                ctypes.c_void_p,
                ctypes.c_ulong,
                ctypes.c_int,
                ctypes.c_int,
                ctypes.c_uint,
                ctypes.c_uint,
                ctypes.c_uint,
                ctypes.c_ulong,
                ctypes.c_ulong,
            ]
            lib.XCreateSimpleWindow.restype = ctypes.c_ulong
            lib.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
            lib.XSetInputFocus.argtypes = [
                ctypes.c_void_p,
                ctypes.c_ulong,
                ctypes.c_int,
                ctypes.c_ulong,
            ]
            lib.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
            lib.XCloseDisplay.argtypes = [ctypes.c_void_p]
            connection = lib.XOpenDisplay(display.encode())
            root = lib.XDefaultRootWindow(connection)
            first = lib.XCreateSimpleWindow(
                connection, root, 20, 20, 180, 180, 0, 0, 0xFF0000
            )
            second = lib.XCreateSimpleWindow(
                connection, root, 240, 20, 180, 180, 0, 0, 0xFF0000
            )
            lib.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
            lib.XInternAtom.restype = ctypes.c_ulong
            lib.XChangeProperty.argtypes = [
                ctypes.c_void_p,
                ctypes.c_ulong,
                ctypes.c_ulong,
                ctypes.c_ulong,
                ctypes.c_int,
                ctypes.c_int,
                ctypes.c_void_p,
                ctypes.c_int,
            ]
            wm_state = lib.XInternAtom(connection, b"WM_STATE", 0)
            normal_state = (ctypes.c_ulong * 2)(1, 0)
            type_atom = lib.XInternAtom(connection, b"_NET_WM_WINDOW_TYPE", 0)
            normal_type = ctypes.c_ulong(
                lib.XInternAtom(connection, b"_NET_WM_WINDOW_TYPE_NORMAL", 0)
            )
            for window in (first, second):
                lib.XChangeProperty(
                    connection, window, wm_state, wm_state, 32, 0, normal_state, 2
                )
                lib.XChangeProperty(
                    connection,
                    window,
                    type_atom,
                    4,
                    32,
                    0,
                    ctypes.byref(normal_type),
                    1,
                )
                lib.XMapWindow(connection, window)
            lib.XSync(connection, 0)
            lib.XSetInputFocus(connection, first, 1, 0)
            active_atom = lib.XInternAtom(connection, b"_NET_ACTIVE_WINDOW", 0)
            window_atom = lib.XInternAtom(connection, b"WINDOW", 0)
            value = ctypes.c_ulong(first)
            lib.XChangeProperty(
                connection,
                root,
                active_atom,
                window_atom,
                32,
                0,
                ctypes.byref(value),
                1,
            )
            lib.XSync(connection, 0)
            # Let Picom import the synthetic clients before delivering a focus
            # transition, as a window manager would after managing MapRequest.
            time.sleep(0.3)
            lib.XSetInputFocus(connection, second, 1, 0)
            lib.XSync(connection, 0)
            time.sleep(0.1)
            lib.XSetInputFocus(connection, first, 1, 0)
            lib.XSync(connection, 0)
            lib.XChangeProperty(
                connection,
                root,
                active_atom,
                window_atom,
                32,
                0,
                ctypes.byref(value),
                1,
            )
            lib.XSync(connection, 0)
            samples = []

            def opacity_visible():
                image = ImageGrab.grab(xdisplay=display)
                a, b = image.getpixel((80, 80))[0], image.getpixel((280, 80))[0]
                samples.append((a, b))
                return abs(a - 230) < 12 and abs(b - 128) < 12

            wait_until(
                opacity_visible,
                lambda: (
                    f"Active/inactive opacity must change actual rendered pixels: {samples[-5:]}"
                ),
            )
            print("PASS: real XRender focus-dependent opacity", flush=True)

            # Modern rules use the same global controls while preserving custom rules.
            conf.write_text(
                'backend="xrender";\nrules=({match="window_type = \'dock\'"; opacity=1.0;});\n'
            )
            helper("set-opacity", "85", "65", helper("status")["revision"])
            assert helper("status")["active"] == 85
            assert "window_type = 'dock'" in conf.read_text()
            helper("restart")
            dialog_type = ctypes.c_ulong(
                lib.XInternAtom(connection, b"_NET_WM_WINDOW_TYPE_DIALOG", 0)
            )
            for window in (first, second):
                lib.XChangeProperty(
                    connection,
                    window,
                    type_atom,
                    4,
                    32,
                    0,
                    ctypes.byref(dialog_type),
                    1,
                )
            lib.XSync(connection, 0)

            def dialog_opacity_visible():
                image = ImageGrab.grab(xdisplay=display)
                a, b = image.getpixel((80, 80))[0], image.getpixel((280, 80))[0]
                return abs(a - 217) < 12 and abs(b - 166) < 12

            wait_until(
                dialog_opacity_visible, "Modern rules must apply opacity to dialogs"
            )
            print("PASS: modern rules apply opacity to dialogs", flush=True)
            helper("set-backend", "auto", helper("status")["revision"])
            assert helper("status")["policy"] == "auto"
            assert (
                helper("status")["effective"] == "xrender"
            )  # Xvfb is software-rendered.
            print(
                "PASS: modern rules, restart, and software-renderer selection",
                flush=True,
            )

            # Native Picom resolves resources and nested includes at the root.
            modern_text = conf.read_text()
            shader = config / "custom.frag"
            shader.write_text(
                "vec4 window_shader() { return default_post_processing(window_color()); }\n"
            )
            sub = config / "sub"
            sub.mkdir()
            (sub / "child.conf").write_text('@include "values.conf"')
            (config / "values.conf").write_text(
                "active-opacity=.9; inactive-opacity=.7;"
            )
            (sub / "values.conf").write_text("active-opacity=.1;")
            conf.write_text(
                'backend="xrender"; window-shader-fg="custom.frag";\n@include "sub/child.conf"'
            )
            helper("set-opacity", "82", "62", helper("status")["revision"])
            assert helper("status")["active"] == 82
            assert (sub / "values.conf").read_text() == "active-opacity=.1;"
            assert 'window-shader-fg="custom.frag"' in conf.read_text()
            assert not list(config.glob(".dwm-picom-validate-*"))
            conf.write_text(modern_text)
            helper("restart")
            print(
                "PASS: native relative shader and root-relative nested include edits",
                flush=True,
            )
            helper("stop")
            vendor = work / "vendor"
            vendor.mkdir()
            vendor_shader = vendor / "vendor.frag"
            vendor_shader.write_text(shader.read_text())
            vendor_config = vendor / "picom.conf"
            vendor_config.write_text(
                'backend="xrender"; window-shader-fg="vendor.frag";'
            )
            # A system configuration listed ahead of lyona's default (#244): the
            # helper keeps an order it is given, so this one is the source.
            env["XDG_CONFIG_DIRS"] = "%s:%s" % (vendor, repo / "config")
            conf.unlink()
            helper("copy-config", helper("status")["revision"])
            assert str(vendor_shader) in conf.read_text()
            helper("start")
            assert helper("status")["running"]
            helper("stop")
            conf.write_text(modern_text)
            helper("start")
            print(
                "PASS: vendor shader references survive user configuration copy and startup",
                flush=True,
            )

            # Use the actual managed-path QML model and controls, with IPC for assertions.
            qml = config / "quickshell"
            shutil.copytree(repo / "config/quickshell", qml)
            scripts = data / "checkout/scripts"
            scripts.mkdir(parents=True)
            shutil.copy2(repo / "scripts/dwm-settings-picom", scripts)
            (qml / "shell.qml").write_text("""import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "appearance"
import "settings"
import qs.core
ShellRoot {
    PicomModel { id: provider; active: true }
    FloatingWindow {
        visible: true
        color: Theme.bg
        implicitWidth: 700
        implicitHeight: 600
        ColumnLayout { anchors.fill: parent; anchors.margins: 20; PicomSettingsPane { id: pane; model: provider } }
    }
    IpcHandler {
        target: "picomTest"
        function state(): string { return JSON.stringify(provider.snapshot); }
        function error(): string { return provider.failure; }
        function opacity(a: int, b: int): void { provider.setOpacity(a, b); }
        function cornerRadius(n: int): void { provider.setCornerRadius(n); }
        function paneRadius(): string { return String(pane.cornerRadius); }
        function sliderRadius(n: int): void {
            pane.radiusRevision = provider.snapshot.revision;
            pane.cornerRadius = n;
            pane.radiusChanged = true;
            pane.applyCornerRadius();
        }
        function enabled(value: bool): void { provider.active = value; }
        function refresh(): void { provider.refresh(); }
        function injectFailures(): void {
            provider.statusFailure = "status failed";
            provider.actionFailure = "mutation failed";
        }
        function statusError(): string { return provider.statusFailure; }
        function clearActionError(): void { provider.actionFailure = ""; }
        function staleEdit(newRevision: string): void {
            pane.editRevision = provider.snapshot.revision;
            pane.activeOpacity = 42;
            pane.changed = true;
            provider.snapshot = Object.assign({}, provider.snapshot, {revision: newRevision});
            pane.applyOpacity();
        }
        function pendingReadonly(): string {
            pane.activeOpacity = 42;
            pane.changed = true;
            provider.snapshot = Object.assign({}, provider.snapshot, {editable: false, active: 81});
            return JSON.stringify({changed: pane.changed, active: pane.activeOpacity});
        }
    }
}
""")
            with open(work / "qml.log", "w") as log:
                shell = subprocess.Popen(
                    [
                        "dbus-run-session",
                        "--",
                        "quickshell",
                        "--no-duplicate",
                        "--path",
                        str(qml / "shell.qml"),
                    ],
                    env=env,
                    stdout=log,
                    stderr=log,
                    start_new_session=True,
                )

            def ipc(method, *args, timeout=8):
                return subprocess.run(
                    [
                        "quickshell",
                        "ipc",
                        "--path",
                        str(qml / "shell.qml"),
                        "call",
                        "picomTest",
                        method,
                        *args,
                    ],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=timeout,
                    check=False,
                )

            def ui_matches(key, expected):
                result = ipc("state")
                if result.returncode:
                    return False
                return json.loads(result.stdout).get(key) == expected

            wait_until(lambda: ui_matches("active", 85), "QML did not load Picom state")
            assert ipc("injectFailures").returncode == 0
            assert ipc("refresh").returncode == 0
            wait_until(
                lambda: ipc("statusError").stdout.strip() == "",
                "Recovered status error remains",
            )
            assert ipc("error").stdout.strip() == "mutation failed"
            assert ipc("clearActionError").returncode == 0
            pending = json.loads(ipc("pendingReadonly").stdout)
            assert pending == {"changed": False, "active": 81}
            assert ipc("refresh").returncode == 0
            wait_until(
                lambda: ui_matches("active", 85), "QML did not restore refreshed state"
            )
            print(
                "PASS: QML status recovery preserves mutation failures; readonly state cancels pending edits",
                flush=True,
            )
            # The helper revision is changed on disk while the pane still has
            # the old snapshot. A newer accepted snapshot must not rebase its edit.
            assert ipc("enabled", "false").returncode == 0
            conf.write_text(conf.read_text() + "\n# concurrent edit\n")
            assert ipc("staleEdit", helper("status")["revision"]).returncode == 0
            wait_until(
                lambda: "changed" in ipc("error").stdout,
                "Staged opacity failed to retain its original revision",
            )
            assert helper("status")["active"] == 85
            assert ipc("clearActionError").returncode == 0
            assert ipc("refresh").returncode == 0
            assert ipc("enabled", "true").returncode == 0
            wait_until(
                lambda: ui_matches("revision", helper("status")["revision"]),
                "Revision did not refresh after conflict",
            )
            assert ipc("opacity", "80", "60").returncode == 0
            wait_until(
                lambda: ui_matches("active", 80), "QML mutation did not converge"
            )
            final_state = helper("status")
            assert final_state["inactive"] == 60, (
                final_state,
                ipc("state").stdout,
                ipc("error").stdout,
                conf.read_text(),
            )
            # Corner radius (Sync Sprint 11 S11-09): through the model, then through
            # the pane's own slider path, then cleared again.
            assert ipc("cornerRadius", "8").returncode == 0
            wait_until(
                lambda: ui_matches("corner_radius", 8),
                "QML corner radius mutation did not converge",
            )
            assert helper("status")["corner_radius"] == 8
            assert "corner-radius = 8;" in conf.read_text(), conf.read_text()
            assert ipc("paneRadius").stdout.strip() == "8"
            assert ipc("sliderRadius", "12").returncode == 0
            wait_until(
                lambda: ui_matches("corner_radius", 12),
                "The slider edit did not reach the configuration",
            )
            assert conf.read_text().count("corner-radius") == 1, conf.read_text()
            assert ipc("sliderRadius", "0").returncode == 0
            wait_until(
                lambda: ui_matches("corner_radius", 0),
                "Clearing the corner radius did not converge",
            )
            assert "corner-radius" not in conf.read_text(), conf.read_text()
            assert ui_matches("active", 80) and helper("status")["inactive"] == 60
            print("PASS: corner radius is set, replaced and cleared through the pane", flush=True)
            conf.write_text(
                conf.read_text().replace("opacity = 0.8;", "opacity = 0.7;")
            )
            wait_until(
                lambda: ui_matches("active", 70),
                "External configuration edit was not observed",
            )
            helper("stop")
            assert ui_matches("active", 70)
            assert ipc("enabled", "false").returncode == 0
            assert ipc("enabled", "true").returncode == 0
            wait_until(
                lambda: ui_matches("running", False),
                "Stopped compositor state did not load",
            )
            assert ui_matches("editable", True)
            assert ipc("error").stdout.strip() == ""
            if os.environ.get("DWM_TEST_PICOM_CAPTURE"):
                ImageGrab.grab(xdisplay=display).save(
                    os.environ["DWM_TEST_PICOM_CAPTURE"]
                )
            # The step below failed once in CI with the model never refreshing
            # after the fix (#389), and could not be reproduced. A second watcher
            # with the same environment records what the helper says and when,
            # beside when this test wrote, so a failure shows which event was
            # missed. Diagnostics only: it is read only when the step fails.
            began = time.monotonic()
            timeline = []

            def note(text):
                timeline.append("%.2fs %s" % (time.monotonic() - began, text))

            observer = subprocess.Popen(
                [str(repo / "scripts/dwm-settings-picom"), "watch"],
                env=env,
                text=True,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
            )

            def observe():
                for line in observer.stdout:
                    note("watcher said %r" % line.rstrip("\n"))

            threading.Thread(target=observe, daemon=True).start()
            watched = config / "picom/include/deep/opacity.conf"
            watched.parent.mkdir(parents=True)
            # Not 70, which the step above left: the wait must see the include
            # load, or the malformed write below races the watcher learning of
            # the include (#400).
            watched.write_text("active-opacity=.72;")
            conf.write_text('@include "' + str(watched) + '"')
            wait_until(lambda: ui_matches("active", 72), "Include did not load")
            note("wrote a malformed include")
            watched.write_text("malformed included configuration")
            wait_until(
                lambda: ui_matches("editable", False),
                "Malformed include was not observed",
            )
            # Allow the watcher to rearm while parsing is broken.
            time.sleep(0.3)
            note("wrote the fix")
            watched.write_text("active-opacity=.65;")
            # Seen once in CI and never since (#389): say what the model held.
            # Diagnostics only, so bounded (2 s each), and a shell that no
            # longer answers does not replace the assertion with a timeout.
            def answer(method):
                try:
                    return ipc(method, timeout=2).stdout.strip()
                except (OSError, subprocess.TimeoutExpired):
                    return "<no answer>"

            wait_until(
                lambda: ui_matches("active", 65),
                lambda: "Fixed nested include was not observed: state %s, error %r, status error %r; "
                "timeline: %s"
                % (
                    answer("state"),
                    answer("error"),
                    answer("statusError"),
                    " | ".join(timeline),
                ),
            )
            observer.terminate()
            observer.wait(timeout=5)
            print("PASS: nested include watch recovers after parse failure", flush=True)
            conf.write_text(
                'backend="xrender"; daemon=true; active-opacity=.8; inactive-opacity=.6;'
            )
            helper("start")
            helper("set-opacity", "75", "55", helper("status")["revision"])
            assert helper("status")["running"]
            conf.write_text("malformed configuration")
            helper("stop")
            nested = work / "nested-wintypes.conf"
            nested.write_text("tooltip = { opacity = 0.8; };")
            native_text = (
                'backend="xrender"; wintypes = {\n@include "' + str(nested) + '"\n};'
            )
            conf.write_text(native_text)
            helper("start")
            assert helper("status")["running"]
            assert not helper("status")["editable"]
            helper("reload")
            helper("restart")
            assert helper("status")["running"]
            assert conf.read_text() == native_text
            helper("stop")
            print(
                "PASS: daemonized Picom, malformed-config stop, and native nested-include sessions",
                flush=True,
            )
            log_text = (work / "qml.log").read_text()
            assert not any(
                text in log_text
                for text in (
                    "ReferenceError:",
                    "TypeError:",
                    "Failed to load configuration",
                )
            )
            print(
                "PASS: real QML controls, mutations, file watch, and stable stopped-compositor controls",
                flush=True,
            )
        except Exception:
            for path in (
                work / "xvfb.log",
                work / "qml.log",
                work / "state/lyona/picom/session.log",
            ):
                if path.exists():
                    print(path.name + ":\n" + path.read_text()[-6000:])
            raise
        finally:
            if observer and observer.poll() is None:
                observer.terminate()
                with contextlib.suppress(subprocess.TimeoutExpired):
                    observer.wait(timeout=5)
            if shell:
                with contextlib.suppress(ProcessLookupError):
                    os.killpg(shell.pid, 15)
                try:
                    shell.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    with contextlib.suppress(ProcessLookupError):
                        os.killpg(shell.pid, 9)
                    with contextlib.suppress(subprocess.TimeoutExpired):
                        shell.wait(timeout=8)
            if "display" in locals():
                with contextlib.suppress(OSError, subprocess.TimeoutExpired):
                    subprocess.run(
                        [str(repo / "scripts/dwm-settings-picom"), "stop"],
                        env=env,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=10,
                        check=False,
                    )
            if connection:
                lib.XCloseDisplay(connection)
            if xvfb:
                xvfb.terminate()
                xvfb.wait(timeout=8)
        assert picom.processes() == primary, (
            "The primary display compositor was changed"
        )
        print("PASS: primary display compositor unchanged", flush=True)


if __name__ == "__main__":
    main()
