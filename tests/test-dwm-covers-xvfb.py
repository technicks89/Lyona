#!/usr/bin/python3
"""#643: Settings and System health step behind the window chosen after them.

They are always on top and fill the screen below the panel, so nothing else
could be seen while one was open. With the real dwm, its shipped rules and real
client windows, on the display xvfb-run provides:
- opened, Settings is in front of what is there;
- a tiled or a floating window that opens, is clicked or is focused with a key
  comes in front of it, and Settings comes back when it is chosen again, or
  when the window in front of it closes;
- the pointer moving alone changes neither the order nor the focus;
- a prompt of the shell's own opens over Settings, which stays in front of the
  rest; a dialog of another program opens over it too.
"""
import ctypes
import ctypes.util
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
for tool in ('xdotool', 'xprop'):
    if not shutil.which(tool):
        print('SKIP: %s is unavailable' % tool)
        raise SystemExit(77)
if not os.environ.get('DISPLAY') or not (repo / 'dwm').exists():
    print('SKIP: needs an X display (xvfb-run) and a built dwm')
    raise SystemExit(77)

X = ctypes.CDLL(ctypes.util.find_library('X11'))
Window, Pointer = ctypes.c_ulong, ctypes.c_void_p
X.XOpenDisplay.argtypes, X.XOpenDisplay.restype = [ctypes.c_char_p], Pointer
X.XDefaultRootWindow.argtypes, X.XDefaultRootWindow.restype = [Pointer], Window
X.XCreateSimpleWindow.argtypes = [Pointer, Window] + [ctypes.c_int] * 2 + [ctypes.c_uint] * 3 + [ctypes.c_ulong] * 2
X.XCreateSimpleWindow.restype = Window
for name in ('XMapWindow', 'XDestroyWindow'):
    getattr(X, name).argtypes = [Pointer, Window]
X.XSync.argtypes = [Pointer, ctypes.c_int]
X.XFree.argtypes = [Pointer]
X.XStoreName.argtypes = [Pointer, Window, ctypes.c_char_p]
X.XQueryTree.argtypes = [Pointer, Window, ctypes.POINTER(Window), ctypes.POINTER(Window),
                         ctypes.POINTER(ctypes.POINTER(Window)), ctypes.POINTER(ctypes.c_uint)]


class ClassHint(ctypes.Structure):
    _fields_ = [('name', ctypes.c_char_p), ('class_name', ctypes.c_char_p)]


X.XSetClassHint.argtypes = [Pointer, Window, ctypes.POINTER(ClassHint)]


def run(*args):
    return subprocess.run(args, capture_output=True, text=True, timeout=10).stdout.strip()


def fail(message):
    print('FAIL: ' + message, file=sys.stderr)
    raise SystemExit(1)


def wait(predicate, message, seconds=5):
    deadline = time.time() + seconds
    while time.time() < deadline:
        if predicate():
            return
        time.sleep(0.05)
    fail(message() if callable(message) else message)


with tempfile.TemporaryDirectory(prefix='dwm-covers-', dir=os.environ.get('DWM_TEST_TMP_ROOT')) as temp:
    base = Path(temp)
    (base / 'config/lyona').mkdir(parents=True)
    for toml in ('hotkeys.toml', 'themes.toml', 'window-rules.toml', 'layout.toml'):
        shutil.copy(repo / 'config' / toml, base / 'config/lyona')
    # Gaps, so that Settings shows between the tiles: shipped, there are none.
    (base / 'config/lyona/layout.toml').write_text('layouts = [\n  { monitor=0, tag=1, gap=40 },\n]\n')
    env = {**os.environ, 'HOME': str(base), 'XDG_CONFIG_HOME': str(base / 'config'), 'XDG_RUNTIME_DIR': str(base)}
    log = (base / 'dwm.log').open('w')
    wm = subprocess.Popen([str(repo / 'dwm')], env=env, stdout=log, stderr=log)
    try:
        wait(lambda: '#' in run('xprop', '-root', '_NET_SUPPORTING_WM_CHECK'), 'dwm did not start', 8)
        display = X.XOpenDisplay(os.environ['DISPLAY'].encode())
        root = X.XDefaultRootWindow(display)
        width, height = (int(word) for word in run('xdotool', 'getdisplaygeometry').split())
        names = {}

        def focused():
            out = run('xdotool', 'getwindowfocus')
            return int(out) if out.isdigit() else 0

        def window(title, class_name='test', size=(300, 200)):
            """Without a class, one of the shell's: Quickshell sets none."""
            win = X.XCreateSimpleWindow(display, root, 10, 40, *size, 0, 0, 0x336699)
            X.XStoreName(display, win, title.encode())
            if class_name:
                X.XSetClassHint(display, win, ClassHint(class_name.encode(), class_name.encode()))
            names[win] = title
            X.XMapWindow(display, win)
            X.XSync(display, 0)
            wait(lambda: focused() == win, 'the window "%s" did not get the keyboard when it opened' % title)
            return win

        def order():
            """The test's windows, the front one first."""
            unused, children, count = Window(), ctypes.POINTER(Window)(), ctypes.c_uint()
            X.XQueryTree(display, root, ctypes.byref(unused), ctypes.byref(unused),
                         ctypes.byref(children), ctypes.byref(count))
            wins = [children[i] for i in range(count.value)]
            if children:
                X.XFree(children)
            return [win for win in reversed(wins) if win in names]

        def expect(what, focus, *front_to_back):
            """FOCUS has the keyboard; each window is in front of the next."""
            def right():
                wins = order()
                places = [wins.index(win) for win in front_to_back]
                return focused() == focus and places == sorted(places)
            wait(right, lambda: '%s: expected %s with the keyboard on %s, got %s with it on %s' % (
                what, [names[w] for w in front_to_back], names[focus], [names[w] for w in order()],
                names.get(focused(), hex(focused()))))

        def close(win):
            X.XDestroyWindow(display, win)
            X.XSync(display, 0)
            del names[win]

        def full(title):
            return window(title, None, (width, height))

        def point(x, y):
            run('xdotool', 'mousemove', str(x), str(y))

        def activate(win):
            run('xdotool', 'windowactivate', str(win))

        # Opened over a tiled window, and the pointer moves over it.
        point(width // 2, height // 2)
        tiled = window('tiled')
        settings = full('dwm settings')
        expect('Settings opened', settings, settings, tiled)
        point(width // 2 + 40, height // 2)
        time.sleep(0.3)
        expect('the pointer moved over Settings', settings, settings, tiled)

        # A tiled window opens: both tiled ones are in front.
        terminal = window('terminal')
        expect('a terminal opened over Settings', terminal, terminal, settings)
        expect('a terminal opened over Settings', terminal, tiled, settings)
        # The gap between the tiles shows Settings: the pointer there changes
        # nothing, and a click brings Settings forward.
        # Between the tiles, the pointer chooses as ever.
        point(width * 3 // 4, height // 2)
        point(width // 4, height // 2)
        expect('the pointer moved to the other tile', tiled, tiled, settings)
        point(width * 3 // 4, height // 2)
        expect('the pointer moved back to the terminal', terminal, terminal, settings)
        point(10, height // 2)
        time.sleep(0.3)
        expect('the pointer moved onto Settings behind the tiles', terminal, tiled, settings)
        run('xdotool', 'click', '1')
        expect('a click on Settings behind the tiles', settings, settings, terminal)
        expect('a click on Settings behind the tiles', settings, settings, tiled)

        # The keys go round the windows, and each one comes in front.
        for _ in range(3):
            run('xdotool', 'key', 'super+j')
            time.sleep(0.2)
            now = focused()
            if now == settings:
                expect('Super+J to Settings', settings, settings, terminal)
            else:
                expect('Super+J to a tile', now, now, settings)
        # Opened again (#413), or chosen in the panel.
        activate(terminal)
        expect('the terminal chosen in the panel', terminal, terminal, settings)
        activate(settings)
        expect('Settings opened again', settings, settings, terminal)
        # Another tag and back: as it was left. (Which tile then has the keyboard
        # is dwm's choice, as without Settings.)
        for front, rest in ((settings, (terminal, tiled)), (terminal, (settings,))):
            activate(front)
            expect('before the other tag', front, front, *rest[:1])
            run('xdotool', 'set_desktop', '1')
            time.sleep(0.3)
            run('xdotool', 'set_desktop', '0')
            time.sleep(0.5)
            for behind in rest:
                expect('back from another tag', focused(), front, behind)
            if (focused() == settings) != (front == settings):
                fail('back from another tag, the keyboard is on %s, with %s in front'
                     % (names.get(focused()), names[front]))

        # The terminal in front closes: what had the focus before is next. Once
        # that is Settings, it is in front, not hidden with the keyboard.
        activate(settings)
        activate(terminal)
        close(terminal)
        expect('the terminal closed', settings, settings, tiled)

        # A floating window, and another program's dialog: over Settings, which
        # stays in front of the tiles.
        floating = window('floating', 'lyona-update-float')
        expect('a floating window opened', floating, floating, settings, tiled)
        activate(settings)
        expect('Settings over the floating window', settings, settings, floating)
        activate(floating)
        expect('the floating window chosen', floating, floating, settings, tiled)
        activate(settings)

        # The shell's own prompt: over Settings, which stays in front.
        prompt = window('dwm network password', None)
        expect('a prompt of the shell opened', prompt, prompt, settings, floating)
        expect('a prompt of the shell opened', prompt, prompt, settings, tiled)
        close(prompt)
        expect('the prompt closed', settings, settings, floating)

        # Two of them: the one opened last is in front, and both step back.
        health = full('dwm system health')
        expect('System health opened', health, health, settings, tiled)
        activate(tiled)
        expect('a tile chosen over both', tiled, tiled, settings)
        expect('a tile chosen over both', tiled, tiled, health)
        activate(health)
        expect('System health chosen', health, health, tiled, settings)
        close(health)

        # Settings there first, and a window opened after it: the window is still
        # the one in front after another tag.
        run('xdotool', 'set_desktop', '2')
        time.sleep(0.3)
        close(settings)
        settings = full('dwm settings')
        later = window('later')
        expect('a window opened after Settings', later, later, settings)
        run('xdotool', 'set_desktop', '1')
        time.sleep(0.3)
        run('xdotool', 'set_desktop', '2')
        time.sleep(0.5)
        expect('back to Settings and a later window', later, later, settings)
        close(later)
        expect('the later window closed', settings, settings)

        # Another program's always-on-top window of that size stays on top.
        close(settings)
        activate(tiled)
        with (base / 'config/lyona/window-rules.toml').open('r+') as rules:
            text = rules.read().replace('rules = [', 'rules = [\n  { title="user on top", isfloating=1, alwaysontop=1 },', 1)
            rules.seek(0)
            rules.write(text)
        time.sleep(1)
        other = window('user on top', 'other', (width, height))
        activate(tiled)
        expect("another program's always-on-top window", tiled, other, tiled)
        if wm.poll() is not None:
            fail('dwm ended (status %d)' % wm.returncode)
    except SystemExit as stopped:
        if stopped.code:
            log.flush()
            print((base / 'dwm.log').read_text()[-1500:], file=sys.stderr)
        raise
    finally:
        wm.terminate()
        wm.wait(10)
print('Full-size shell windows step behind the chosen window: PASS')
