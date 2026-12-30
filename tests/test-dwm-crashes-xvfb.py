#!/usr/bin/python3
"""dwm survives an empty workspace, bad colors and a removed monitor (#625).

A real dwm on a private Xvfb. With an address sanitizer (ASan) in the compiler,
dwm is built with it from a copy of the sources, so a read of freed memory
fails here too, where a normal build may get away with it. Checked:

1. Every default binding that dwm handles itself, except quit, pressed with no
   window open: Super+Shift+J crashed dwm (movestack).
2. A color X does not know, in themes.toml: dwm keeps the last valid one, says
   which is wrong, and starts with one too. It used to exit, at each login. A
   color name longer than 7 characters works. Read from the windows' borders.
3. A monitor without windows is removed: _DWM_MONITOR_DESKTOPS drops it.
4. A terminal that swallowed a window on a monitor since removed is closed.
"""
import ctypes
import ctypes.util
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import tomllib
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(repo / 'tests'))
import lyona_xvfb  # noqa: E402

CLIENT = r'''
import ctypes, ctypes.util, subprocess, sys, time
X = ctypes.CDLL(ctypes.util.find_library('X11'))
X.XOpenDisplay.restype = ctypes.c_void_p
X.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
X.XDefaultRootWindow.restype = ctypes.c_ulong
X.XCreateSimpleWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong] + [ctypes.c_int] * 2 + [ctypes.c_uint] * 3 + [ctypes.c_ulong] * 2
X.XCreateSimpleWindow.restype = ctypes.c_ulong
X.XStoreName.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_char_p]
X.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
class Hint(ctypes.Structure):
    _fields_ = [('name', ctypes.c_char_p), ('cls', ctypes.c_char_p)]
X.XSetClassHint.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(Hint)]
name = sys.argv[1].encode()
display = X.XOpenDisplay(None)
window = X.XCreateSimpleWindow(display, X.XDefaultRootWindow(display), 0, 0, 200, 100, 0, 0, 0)
X.XSetClassHint(display, window, ctypes.byref(Hint(name, name)))
X.XStoreName(display, window, name)
X.XMapWindow(display, window)
X.XSync(display, 0)
print(window, flush=True)
sys.stdin.readline()
if len(sys.argv) > 2:
    subprocess.run([sys.executable, '-c', sys.argv[3], sys.argv[2]])
'''

for tool in ('Xvfb', 'xprop', 'xrandr', 'xdotool'):
    if not shutil.which(tool):
        print('SKIP: %s is unavailable' % tool)
        raise SystemExit(77)
if not (repo / 'dwm').exists():
    print('SKIP: dwm is not built')
    raise SystemExit(77)

temp_root = Path(os.environ.get('DWM_TEST_TMP_ROOT') or Path.home() / 'tmp')
temp_root.mkdir(parents=True, exist_ok=True)


class ConfigureEvent(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('send_event', ctypes.c_int),
                ('display', ctypes.c_void_p), ('event', ctypes.c_ulong), ('window', ctypes.c_ulong),
                ('x', ctypes.c_int), ('y', ctypes.c_int), ('width', ctypes.c_int), ('height', ctypes.c_int),
                ('border_width', ctypes.c_int), ('above', ctypes.c_ulong), ('override', ctypes.c_int),
                ('pad', ctypes.c_long * 24)]


def sanitized_dwm(base):
    """dwm built with ASan from a copy of the sources, or None without ASan."""
    probe = base / 'probe.c'
    probe.write_text('int main(void) { return 0; }\n')
    if subprocess.run(['cc', '-fsanitize=address', str(probe), '-o', str(base / 'probe')],
                      capture_output=True).returncode or \
       subprocess.run([str(base / 'probe')], capture_output=True).returncode:
        return None
    build = base / 'build'
    build.mkdir()
    for source in [*repo.glob('*.c'), *repo.glob('*.h'), repo / 'Makefile', repo / 'config.mk']:
        shutil.copy(source, build / source.name)
    result = subprocess.run(['make', '-C', str(build), 'dwm', 'CC=cc -fsanitize=address -g'],
                            capture_output=True, text=True)
    if result.returncode:
        raise SystemExit('FAIL: the ASan build of dwm failed\n' + result.stdout[-1500:] + result.stderr[-1500:])
    return build / 'dwm'


class Session:
    def __init__(self, base, binary, monitors=1, theme=None):
        self.base = Path(tempfile.mkdtemp(prefix='session-', dir=base))
        self.clients = []
        self.wm = self.xvfb = None
        self.log_path = self.base / 'dwm.log'
        self.config = self.base / 'config/lyona'
        self.config.mkdir(parents=True)
        for toml in ('hotkeys.toml', 'themes.toml', 'window-rules.toml', 'layout.toml'):
            shutil.copy(repo / 'config' / toml, self.config / toml)
        if theme:
            self.set_color(*theme)
        stubs = self.base / 'bin'
        stubs.mkdir()
        self.notices = self.base / 'notices'
        self.notices.touch()
        (stubs / 'notify-send').write_text('#!/bin/sh\nprintf "%s\\n" "$*" >>"' + str(self.notices) + '"\n')
        (stubs / 'notify-send').chmod(0o755)
        (self.base / 'runtime').mkdir(mode=0o700)
        # Stubs, or dwm runs an installed Lyona's own autostart and theme scripts.
        hooks = self.base / 'hooks'
        hooks.mkdir()
        for hook in ('autostart.sh', 'autostop.sh', 'theme-apply.sh'):
            (hooks / hook).write_text('#!/bin/sh\nexit 0\n')
            (hooks / hook).chmod(0o755)
        read_fd, write_fd = os.pipe()
        self.xvfb = subprocess.Popen(
            ['Xvfb', '-displayfd', str(write_fd), '-noreset', '-nolisten', 'tcp',
             '-screen', '0', '%dx600x24' % (800 * monitors)],
            pass_fds=(write_fd,), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        os.close(write_fd)
        self.display = lyona_xvfb.read_display(read_fd)
        lyona_xvfb.match_screen(self.display, self.xvfb)
        self.env = {**os.environ, 'DISPLAY': self.display, 'HOME': str(self.base),
                    'XDG_CONFIG_HOME': str(self.base / 'config'), 'XDG_DATA_HOME': str(self.base / 'data'),
                    'XDG_RUNTIME_DIR': str(self.base / 'runtime'), 'LYONA_DEV_SCRIPTS': str(hooks),
                    'PATH': str(stubs) + ':' + os.environ['PATH'], 'ASAN_OPTIONS': 'detect_leaks=0'}
        if monitors > 1:
            for index in range(monitors):
                self.run('xrandr', '--setmonitor', 'M%d' % index, '800/200x600/150+%d+0' % (800 * index),
                         'none' if index else 'screen')
        self.wm = subprocess.Popen([str(binary)], env=self.env, stdout=self.log_path.open('w'),
                                   stderr=subprocess.STDOUT, start_new_session=True)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        for client in self.clients:
            try:
                os.killpg(client.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            client.wait()
        if self.wm:
            try:
                os.killpg(self.wm.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            self.wm.wait()
        self.xvfb.kill()
        self.xvfb.wait()

    def run(self, *command):
        return subprocess.run(command, env=self.env, capture_output=True, text=True).stdout

    def fail(self, message):
        print('FAIL: ' + message, file=sys.stderr)
        print(self.log_path.read_text(errors='replace')[-3500:], file=sys.stderr)
        raise SystemExit(1)

    def alive(self, message):
        """dwm answers a round trip: one that is only about to die does not."""
        self.run('xdotool', 'key', 'super+shift+k')
        time.sleep(0.3)
        if self.wm.poll() is not None:
            self.fail('%s: dwm exited with status %s' % (message, self.wm.returncode))

    def wait_for(self, predicate, message, seconds=15):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            if predicate():
                return
            if self.wm.poll() is not None:
                self.fail('%s: dwm exited with status %s' % (message, self.wm.returncode))
            time.sleep(0.05)
        self.fail(message)

    def monitors(self):
        numbers = re.findall(r'\d+', self.run('xprop', '-root', '_DWM_MONITOR_DESKTOPS').partition('=')[2])
        return len(numbers) // 5

    def ready(self, monitors=1):
        self.wait_for(lambda: self.monitors() == monitors, 'dwm did not start with %d monitor(s)' % monitors)

    def set_color(self, field, value):
        path = self.config / 'themes.toml'
        text = path.read_text()
        path.write_text(re.sub(r'(?m)^(%s\s*=).*$' % field, r'\1 "%s"' % value, text))

    def remove_monitor(self, name):
        """Removes a monitor and has dwm look: the root size stays the same."""
        self.run('xrandr', '--delmonitor', name)
        library = ctypes.CDLL(ctypes.util.find_library('X11'))
        library.XOpenDisplay.argtypes = [ctypes.c_char_p]
        library.XOpenDisplay.restype = ctypes.c_void_p
        library.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
        library.XDefaultRootWindow.restype = ctypes.c_ulong
        library.XDisplayWidth.argtypes = library.XDisplayHeight.argtypes = [ctypes.c_void_p, ctypes.c_int]
        library.XSendEvent.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_long, ctypes.c_void_p]
        library.XCloseDisplay.argtypes = [ctypes.c_void_p]
        display = library.XOpenDisplay(self.display.encode())
        root = library.XDefaultRootWindow(display)
        # The root window's own size, which dwm has: another one would have it
        # look again whatever the monitors are.
        width = library.XDisplayWidth(display, 0)
        height = library.XDisplayHeight(display, 0)
        event = ConfigureEvent(type=22, event=root, window=root, width=width, height=height)
        library.XSendEvent(display, root, 0, 1 << 17, ctypes.byref(event))
        library.XCloseDisplay(display)

    def client(self, *names):
        """A window of class NAMES[0]; go() then has it open NAMES[1]'s from a child."""
        process = subprocess.Popen([sys.executable, '-c', CLIENT, *names, *([CLIENT] if len(names) > 1 else [])],
                                   env=self.env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                                   start_new_session=True)
        self.clients.append(process)
        return process, int(process.stdout.readline())

    def unfocused_border(self):
        """Moves the focus, then the border color of the window without it."""
        self.run('xdotool', 'key', 'super+j')
        time.sleep(0.1)
        active = re.search(r'0x[0-9a-f]+', self.run('xprop', '-root', '_NET_ACTIVE_WINDOW'))
        others = [window for window in self.managed() if not active or window != int(active[0], 16)]
        if not active or len(others) != 1:
            return None
        library = ctypes.CDLL(ctypes.util.find_library('X11'))
        pointer, number, window = ctypes.c_void_p, ctypes.c_int, ctypes.c_ulong
        library.XOpenDisplay.argtypes, library.XOpenDisplay.restype = [ctypes.c_char_p], pointer
        library.XDefaultRootWindow.argtypes, library.XDefaultRootWindow.restype = [pointer], window
        library.XTranslateCoordinates.argtypes = [pointer, window, window, number, number] + [pointer] * 3
        library.XGetImage.argtypes = [pointer, window, number, number, ctypes.c_uint, ctypes.c_uint,
                                      ctypes.c_ulong, number]
        library.XGetImage.restype = pointer
        library.XGetPixel.argtypes, library.XGetPixel.restype = [pointer, number, number], ctypes.c_ulong
        library.XDestroyImage.argtypes = library.XCloseDisplay.argtypes = [pointer]
        display = library.XOpenDisplay(self.display.encode())
        root = library.XDefaultRootWindow(display)
        x, y, child = number(), number(), window()
        # The pixel just outside the window's own top left corner.
        library.XTranslateCoordinates(display, others[0], root, -1, -1,
                                      ctypes.byref(x), ctypes.byref(y), ctypes.byref(child))
        image = library.XGetImage(display, root, x.value, y.value, 1, 1, 0xffffffff, 2)
        color = library.XGetPixel(image, 0, 0) & 0xffffff
        library.XDestroyImage(image)
        library.XCloseDisplay(display)
        return '#%06x' % color

    def managed(self):
        found = re.findall(r'0x[0-9a-f]+', self.run('xprop', '-root', '_NET_CLIENT_LIST'))
        return [int(window, 16) for window in found]


def default_keys():
    keys = tomllib.loads((repo / 'config/hotkeys.toml').read_text())['vars']['keys']
    for binding in keys:
        if binding['func'] in ('spawn', 'quit'):
            continue
        mods = binding.get('mod', '')
        mods = mods if isinstance(mods, str) else ' '.join(mods)
        yield binding['func'], '+'.join([*mods.lower().split(), binding['key']])


with tempfile.TemporaryDirectory(prefix='dwm-crashes-', dir=str(temp_root)) as temp:
    base = Path(temp)
    sanitized = sanitized_dwm(base)
    dwm = sanitized or repo / 'dwm'

    with Session(base, dwm) as session:
        session.ready()
        pressed = 0
        for func, keys in default_keys():
            session.run('xdotool', 'key', keys)
            time.sleep(0.03)
            if session.wm.poll() is not None:
                session.fail('%s (%s) with no window open ended dwm' % (keys, func))
            pressed += 1
        if pressed < 10:
            session.fail('only %d default bindings were found' % pressed)
        session.alive('the default bindings with no window open')

    with Session(base, dwm) as session:
        session.ready()
        for name in ('first', 'second'):
            _, window = session.client(name)
            session.wait_for(lambda: window in session.managed(), 'the %s window was not managed' % name)

        def border(color, message):
            session.wait_for(lambda: session.unfocused_border() == color, message)
        # Not the default, which an invalid color must not bring back.
        session.set_color('normbordercolor', '#123456')
        border('#123456', 'a valid border color is not shown')
        for value in ('#12345g', 'no-such-color'):
            before = session.notices.read_text().count('normbordercolor is not a color')
            session.set_color('normbordercolor', value)
            session.wait_for(lambda: session.notices.read_text().count('normbordercolor is not a color') > before,
                             'no notice for the color %s' % value)
            session.alive('the color %s' % value)
            border('#123456', 'the color %s did not keep the last valid one' % value)
        before = session.notices.read_text()
        loads = session.log_path.read_text().count('loaded theme from config')
        session.set_color('normbordercolor', 'steelblue')
        session.wait_for(lambda: session.log_path.read_text().count('loaded theme from config') > loads,
                         'the color steelblue was not loaded')
        session.alive('the color steelblue')
        border('#4682b4', 'the color steelblue is not shown')
        if session.notices.read_text() != before:
            session.fail('the color steelblue was refused: ' + session.notices.read_text())

    with Session(base, dwm, theme=('selbordercolor', '#12345g')) as session:
        session.ready()
        session.alive('a start with a bad color')

    with Session(base, dwm, monitors=2) as session:
        session.ready(2)
        session.remove_monitor('M1')
        session.wait_for(lambda: session.monitors() == 1, 'a removed monitor without windows is still published')

    with Session(base, dwm, monitors=2) as session:
        session.ready(2)
        terminal, window = session.client('kitty', 'swallowed')
        session.wait_for(lambda: window in session.managed(), 'the terminal was not managed')

        def left_edge():
            position = session.run('xdotool', 'getwindowgeometry', '--shell', str(window))
            return int(re.search(r'^X=(-?\d+)', position, re.M)[1])
        if left_edge() < 800:
            session.run('xdotool', 'key', 'super+shift+period')
        session.wait_for(lambda: left_edge() >= 800, 'the terminal is not on the second monitor')
        terminal.stdin.write('go\n')
        terminal.stdin.flush()
        shown = int(terminal.stdout.readline())
        session.wait_for(lambda: shown in session.managed() and window not in session.managed(),
                         'the terminal did not swallow its window')
        session.remove_monitor('M1')
        session.wait_for(lambda: session.monitors() == 1, 'the second monitor was not removed')
        os.kill(terminal.pid, signal.SIGKILL)
        session.alive('closing a terminal whose monitor was removed')

print('dwm with no window, bad colors and removed monitors%s: PASS' % ('' if sanitized else ' (no ASan in the compiler)'))
