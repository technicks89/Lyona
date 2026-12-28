#!/bin/sh

set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

require_cmd() {
	for cmd; do
		if ! command -v "$cmd" >/dev/null 2>&1; then
			printf '%s\n' "missing required command: $cmd" >&2
			exit 77
		fi
	done
}

# assert_shrunk_centered TILE POPPED: two `xdotool getwindowgeometry --shell`
# outputs. The second must be 80-90% of the first in each dimension and
# centered on it (S5-03, upstream #331/#333).
# Reloads the rules with USR1 and waits until dwm has loaded them.
reload_rules() {
	reload_before=$(grep -c '^dwm: loaded [0-9][0-9]* window rules from config$' "$work/dwm.log" || true)
	kill -USR1 "$dwm_pid"
	reload_attempt=0
	while [ "$reload_attempt" -lt 100 ]; do
		reload_after=$(grep -c '^dwm: loaded [0-9][0-9]* window rules from config$' "$work/dwm.log" || true)
		if [ "$reload_after" -gt "$reload_before" ]; then
			return 0
		fi
		reload_attempt=$((reload_attempt + 1))
		sleep 0.05
	done
	printf '%s\n' 'dwm did not finish reloading window rules' >&2
	tail -n 40 "$work/dwm.log" >&2
	return 1
}

assert_shrunk_centered() {
	printf '%s\n---\n%s\n' "$1" "$2" | awk -F= '
		$0 == "---" { popped = 1; next }
		!popped { before[$1] = $2; next }
		{ after[$1] = $2 }
		END {
			if (after["WIDTH"] >= before["WIDTH"] * 0.9 ||
			    after["HEIGHT"] >= before["HEIGHT"] * 0.9 ||
			    after["WIDTH"] < before["WIDTH"] * 0.8 ||
			    after["HEIGHT"] < before["HEIGHT"] * 0.8)
				exit 1
			dx = 2 * (after["X"] - before["X"]) + after["WIDTH"] - before["WIDTH"]
			dy = 2 * (after["Y"] - before["Y"]) + after["HEIGHT"] - before["HEIGHT"]
			if (dx < -8 || dx > 8 || dy < -8 || dy > 8)
				exit 1
		}' || {
		printf '%s\n' "floating toggle did not shrink and center the tile" >&2
		exit 1
	}
}

wait_for_display() {
	i=0
	while [ "$i" -lt 100 ]; do
		if DISPLAY=$display xprop -root >/dev/null 2>&1; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "Xvfb did not become ready" >&2
	return 1
}

wait_for_root_property() {
	prop=$1
	i=0
	while [ "$i" -lt 100 ]; do
		if DISPLAY=$display xprop -root "$prop" 2>/dev/null |
			grep -qv 'not found'; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "root property did not appear: $prop" >&2
	return 1
}

wait_for_current_desktop() {
	expected=$1
	i=0
	while [ "$i" -lt 100 ]; do
		current=$(DISPLAY=$display xprop -root _NET_CURRENT_DESKTOP 2>/dev/null |
			sed -n 's/.*= //p')
		if [ "$current" = "$expected" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "current desktop did not become $expected" >&2
	return 1
}

wait_for_monitor_desktops() {
	expected=$1
	i=0
	while [ "$i" -lt 100 ]; do
		desktops=$(DISPLAY=$display xprop -root _DWM_MONITOR_DESKTOPS 2>/dev/null |
			sed -n 's/.*= //p' |
			tr -d '[:space:]')
		if [ "$desktops" = "$expected" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "monitor desktops did not become $expected" >&2
	return 1
}

wait_for_fullscreen_monitors() {
	expected=$1
	i=0
	while [ "$i" -lt 100 ]; do
		property=$(DISPLAY=$display xprop -root _DWM_FULLSCREEN_MONITORS 2>/dev/null || true)
		monitors=$(printf '%s\n' "$property" |
			sed -n 's/^[^=]*=[[:space:]]*//p' |
			tr -d '[:space:]')
		if printf '%s\n' "$property" | grep -Fq '_DWM_FULLSCREEN_MONITORS(' &&
			[ "$monitors" = "$expected" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "fullscreen monitors did not become ${expected:-empty}" >&2
	return 1
}

wait_for_window_state() {
	win=$1
	needle=$2
	i=0
	while [ "$i" -lt 100 ]; do
		if DISPLAY=$display xprop -id "$win" _NET_WM_STATE 2>/dev/null |
			grep -q "$needle"; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $win did not gain state $needle" >&2
	return 1
}

wait_for_window_state_absent() {
	win=$1
	needle=$2
	i=0
	while [ "$i" -lt 100 ]; do
		if ! DISPLAY=$display xprop -id "$win" _NET_WM_STATE 2>/dev/null |
			grep -q "$needle"; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $win retained state $needle" >&2
	return 1
}

wait_for_top_window() {
	expected=$1
	i=0
	while [ "$i" -lt 100 ]; do
		top=$(DISPLAY=$display xdotool search --class '^DwmXvfb(Runtime|Terminal)$' 2>/dev/null |
			tail -n 1 || true)
		if [ -n "$top" ] && [ "$(printf '0x%x' "$top")" = "$expected" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $expected did not reach the top of the stack" >&2
	return 1
}

wait_for_window_above() {
	expected=$1
	other=$2
	i=0
	while [ "$i" -lt 100 ]; do
		if [ "$(DISPLAY=$display "$work/xclient" above "$expected" "$other")" = 1 ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $expected did not move above $other" >&2
	return 1
}

wait_for_active_window() {
	expected_win=$1
	i=0
	while [ "$i" -lt 100 ]; do
		active=$(DISPLAY=$display xprop -root _NET_ACTIVE_WINDOW 2>/dev/null |
			sed -n 's/.*# //p')
		if [ "$active" = "$expected_win" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $expected_win did not become active" >&2
	return 1
}

wait_for_input_focus() {
	expected_win=$(printf '%d' "$1")
	i=0
	while [ "$i" -lt 100 ]; do
		focused=$(DISPLAY=$display xdotool getwindowfocus 2>/dev/null || true)
		if [ "$focused" = "$expected_win" ]; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $1 did not receive input focus" >&2
	return 1
}

wait_for_client_window() {
	expected_win=$1
	i=0
	while [ "$i" -lt 100 ]; do
		if DISPLAY=$display xprop -root _NET_CLIENT_LIST 2>/dev/null |
			grep -q "$expected_win"; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	printf '%s\n' "window $expected_win did not enter the client list" >&2
	return 1
}

require_cmd Xvfb awk cc pkg-config xdotool xprop sed grep tail
pkg-config --exists x11

work=$(mktemp -d)
trap 'set +e; [ -n "${plain_overlay_pid:-}" ] && kill "$plain_overlay_pid" 2>/dev/null; [ -n "${swallow_client_pid:-}" ] && kill "$swallow_client_pid" 2>/dev/null; [ -n "${many_state_client_pid:-}" ] && kill "$many_state_client_pid" 2>/dev/null; [ -n "${fullscreen_client_pid:-}" ] && kill "$fullscreen_client_pid" 2>/dev/null; [ -n "${panel_pid:-}" ] && kill "$panel_pid" 2>/dev/null; [ -n "${popup_client_pid:-}" ] && kill "$popup_client_pid" 2>/dev/null; [ -n "${second_above_client_pid:-}" ] && kill "$second_above_client_pid" 2>/dev/null; [ -n "${stack_client_pid:-}" ] && kill "$stack_client_pid" 2>/dev/null; [ -n "${above_client_pid:-}" ] && kill "$above_client_pid" 2>/dev/null; [ -n "${second_client_pid:-}" ] && kill "$second_client_pid" 2>/dev/null; [ -n "${client_pid:-}" ] && kill "$client_pid" 2>/dev/null; [ -n "${dwm_pid:-}" ] && kill "$dwm_pid" 2>/dev/null; [ -n "${xvfb_pid:-}" ] && kill "$xvfb_pid" 2>/dev/null; rm -rf "$work"' EXIT HUP INT TERM

home="$work/home"
mkdir -p "$home/.config/lyona" "$home/.local/share/lyona/config"
cp "$repo/config/hotkeys.toml" "$home/.config/lyona/hotkeys.toml"
cp "$repo/config/themes.toml" "$home/.config/lyona/themes.toml"
cp "$repo/config/window-rules.toml" "$home/.config/lyona/window-rules.toml"
cp "$repo/config/"*.toml "$home/.local/share/lyona/config/"
sed -i '/^rules = \[/a\  { class="DwmXvfbTerminal", isterminal=1 },' \
	"$home/.config/lyona/window-rules.toml"

cat >"$work/xclient.c" <<'EOF'
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile sig_atomic_t running = 1;

static void
stop(int sig)
{
	(void)sig;
	running = 0;
}

int
main(int argc, char **argv)
{
	Display *dpy;
	Window win;
	XClassHint classhint;
	Atom wm_delete;
	XEvent ev;
	int set_hints = 1;
	int malformed_icon = 0;
	int initial_above = 0;
	int initial_many_states = 0;
	int override_redirect = 0;
	int panel = 0;
	int preconfigure_panel = 0;
	Window transient_for = None;
	const char *popup_state = NULL;
	const char *popup_type = NULL;
	int swallow_terminal = 0;
	int fixed_size = 0;
	int rewards_overlay = 0;
	int extreme_aspect = 0;
	pid_t child_pid = -1;

	signal(SIGTERM, stop);
	signal(SIGINT, stop);

	dpy = XOpenDisplay(NULL);
	if (!dpy)
		return 2;
	if (argc == 3 && strcmp(argv[1], "attributes") == 0) {
		XWindowAttributes attributes;

		win = strtoul(argv[2], NULL, 0);
		if (!XGetWindowAttributes(dpy, win, &attributes)) {
			XCloseDisplay(dpy);
			return 3;
		}
		printf("override_redirect=%d\n", attributes.override_redirect);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 3 && strcmp(argv[1], "border") == 0) {
		XWindowAttributes attributes;

		win = strtoul(argv[2], NULL, 0);
		if (!XGetWindowAttributes(dpy, win, &attributes)) {
			XCloseDisplay(dpy);
			return 3;
		}
		printf("border_width=%d\n", attributes.border_width);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 5 && strcmp(argv[1], "min-size") == 0) {
		XSizeHints hints = {0};

		win = strtoul(argv[2], NULL, 0);
		hints.flags = PMinSize;
		hints.min_width = atoi(argv[3]);
		hints.min_height = atoi(argv[4]);
		XSetWMNormalHints(dpy, win, &hints);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 5 && strcmp(argv[1], "fixed-size") == 0) {
		XSizeHints hints = {0};

		win = strtoul(argv[2], NULL, 0);
		hints.flags = PMinSize | PMaxSize;
		hints.min_width = hints.max_width = atoi(argv[3]);
		hints.min_height = hints.max_height = atoi(argv[4]);
		XSetWMNormalHints(dpy, win, &hints);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 3 && strcmp(argv[1], "map-state") == 0) {
		XWindowAttributes attributes;

		win = strtoul(argv[2], NULL, 0);
		if (!XGetWindowAttributes(dpy, win, &attributes)) {
			XCloseDisplay(dpy);
			return 3;
		}
		printf("%d\n", attributes.map_state);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 4 && strcmp(argv[1], "above") == 0) {
		Window root_return, parent_return, *children = NULL;
		Window first = strtoul(argv[2], NULL, 0);
		Window second = strtoul(argv[3], NULL, 0);
		unsigned int child_count = 0;
		int first_index = -1, second_index = -1;
		unsigned int i;

		if (!XQueryTree(dpy, DefaultRootWindow(dpy), &root_return,
		    &parent_return, &children, &child_count)) {
			XCloseDisplay(dpy);
			return 3;
		}
		for (i = 0; i < child_count; i++) {
			if (children[i] == first)
				first_index = i;
			if (children[i] == second)
				second_index = i;
		}
		if (children)
			XFree(children);
		printf("%d\n", first_index >= 0 && second_index >= 0
			&& first_index > second_index);
		XCloseDisplay(dpy);
		return 0;
	}
	if ((argc == 3 && strcmp(argv[1], "fullscreen") == 0)
	|| (argc == 5 && strcmp(argv[1], "state") == 0)) {
		XEvent ev;
		Atom state = XInternAtom(dpy, "_NET_WM_STATE", False);
		Atom requested;
		long action = 1;

		win = strtoul(argv[2], NULL, 0);
		if (strcmp(argv[1], "fullscreen") == 0) {
			requested = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
		} else {
			action = strtol(argv[3], NULL, 10);
			requested = XInternAtom(dpy, argv[4], False);
		}
		memset(&ev, 0, sizeof(ev));
		ev.xclient.type = ClientMessage;
		ev.xclient.window = win;
		ev.xclient.message_type = state;
		ev.xclient.format = 32;
		ev.xclient.data.l[0] = action;
		ev.xclient.data.l[1] = requested;
		XSendEvent(dpy, DefaultRootWindow(dpy), False,
			SubstructureRedirectMask | SubstructureNotifyMask, &ev);
		XFlush(dpy);
		XCloseDisplay(dpy);
		return 0;
	}
	if (argc == 2 && strcmp(argv[1], "minimal") == 0)
		set_hints = 0;
	else if (argc == 2 && strcmp(argv[1], "malformed-icon") == 0)
		malformed_icon = 1;
	else if (argc == 2 && strcmp(argv[1], "initial-above") == 0)
		initial_above = 1;
	else if (argc == 2 && strcmp(argv[1], "initial-many-states") == 0)
		initial_many_states = 1;
	else if (argc == 2 && strcmp(argv[1], "panel") == 0)
		panel = preconfigure_panel = 1;
	else if (argc == 2 && strcmp(argv[1], "override") == 0)
		override_redirect = 1;
	else if (argc == 3 && strcmp(argv[1], "override-transient") == 0) {
		override_redirect = 1;
		transient_for = strtoul(argv[2], NULL, 0);
	}
	else if (argc == 2 && strcmp(argv[1], "override-tooltip") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_TOOLTIP";
	}
	else if (argc == 2 && strcmp(argv[1], "override-kde") == 0) {
		override_redirect = 1;
		popup_type = "_KDE_NET_WM_WINDOW_TYPE_OVERRIDE";
	}
	else if (argc == 2 && strcmp(argv[1], "override-notification") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_NOTIFICATION";
	}
	else if (argc == 2 && strcmp(argv[1], "override-menu") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_MENU";
	}
	else if (argc == 2 && strcmp(argv[1], "override-popup-menu") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_POPUP_MENU";
	}
	else if (argc == 2 && strcmp(argv[1], "override-dropdown-menu") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU";
	}
	else if (argc == 2 && strcmp(argv[1], "override-combo") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_COMBO";
	}
	else if (argc == 2 && strcmp(argv[1], "override-dnd") == 0) {
		override_redirect = 1;
		popup_type = "_NET_WM_WINDOW_TYPE_DND";
	}
	else if (argc == 2 && strcmp(argv[1], "override-above") == 0) {
		override_redirect = 1;
		popup_state = "_NET_WM_STATE_ABOVE";
	}
	else if (argc == 2 && strcmp(argv[1], "override-stays-on-top") == 0) {
		override_redirect = 1;
		popup_state = "_NET_WM_STATE_STAYS_ON_TOP";
	}
	else if (argc == 2 && strcmp(argv[1], "rewards-overlay") == 0)
		override_redirect = rewards_overlay = 1;
	else if (argc == 2 && strcmp(argv[1], "swallow-terminal") == 0)
		swallow_terminal = 1;
	/* #533: the child waits for the file $DWM_XVFB_CHILD_GO before it maps,
	 * so the test can put the terminal in a mode first. */
	else if (argc == 2 && strcmp(argv[1], "swallow-terminal-late") == 0)
		swallow_terminal = 2;
	else if (argc == 2 && strcmp(argv[1], "fixed") == 0)
		fixed_size = 1;
	else if (argc == 2 && strcmp(argv[1], "extreme-aspect") == 0)
		extreme_aspect = 1;

	win = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy),
		panel ? 1 : 20, panel ? 1 : 20,
		panel ? 1 : 320, panel ? 1 : 180,
		0, 0, WhitePixel(dpy, DefaultScreen(dpy)));
	if (override_redirect) {
		XSetWindowAttributes attributes = { .override_redirect = True };

		XChangeWindowAttributes(dpy, win, CWOverrideRedirect, &attributes);
	}
	if (set_hints) {
		XStoreName(dpy, win, "dwm-xvfb-runtime");
		classhint.res_name = panel ? "quickshell" : "dwm-xvfb-runtime";
		classhint.res_class = panel ? "quickshell"
			: (swallow_terminal ? "DwmXvfbTerminal" : "DwmXvfbRuntime");
		XSetClassHint(dpy, win, &classhint);
	}
	if (rewards_overlay) {
		/* WFHelper's Relic Rewards toolbar, as the shipped rule names it. */
		XStoreName(dpy, win, "WFHelper Relic Rewards");
		classhint.res_name = "wfhelper";
		classhint.res_class = "wfhelper";
		XSetClassHint(dpy, win, &classhint);
	}
	if (swallow_terminal) {
		unsigned long pid = (unsigned long)getpid();

		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_PID", False),
			XA_CARDINAL, 32, PropModeReplace, (unsigned char *)&pid, 1);
	}
	if (malformed_icon) {
		unsigned long icon[] = { 8, 8, 0xff00ff00 };
		Atom net_wm_icon = XInternAtom(dpy, "_NET_WM_ICON", False);
		XChangeProperty(dpy, win, net_wm_icon, XA_CARDINAL, 32,
			PropModeReplace, (unsigned char *)icon, 3);
	}
	if (popup_type) {
		Atom type = XInternAtom(dpy, popup_type, False);

		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False),
			XA_ATOM, 32, PropModeReplace, (unsigned char *)&type, 1);
	}
	if (popup_state) {
		Atom state = XInternAtom(dpy, popup_state, False);

		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_STATE", False),
			XA_ATOM, 32, PropModeReplace, (unsigned char *)&state, 1);
	}
	if (transient_for != None)
		XSetTransientForHint(dpy, win, transient_for);
	if (extreme_aspect) {
		/* An aspect window so narrow that the aspect clamp rounds one side to 0. */
		XSizeHints hints = {0};

		hints.flags = PAspect;
		hints.min_aspect.x = 1;
		hints.min_aspect.y = 1;
		hints.max_aspect.x = 1;
		hints.max_aspect.y = 2000000000;
		XSetWMNormalHints(dpy, win, &hints);
	}
	if (fixed_size) {
		XSizeHints hints = {0};

		hints.flags = PMinSize | PMaxSize;
		hints.min_width = hints.max_width = 300;
		hints.min_height = hints.max_height = 200;
		XSetWMNormalHints(dpy, win, &hints);
	}
	if (initial_many_states) {
		Atom states[65];
		char name[64];
		int i;

		states[0] = XInternAtom(dpy, "_NET_WM_STATE_ABOVE", False);
		for (i = 1; i < 64; i++) {
			snprintf(name, sizeof(name), "_DWM_XVFB_STATE_%d", i);
			states[i] = XInternAtom(dpy, name, False);
		}
		states[64] = XInternAtom(dpy, "_NET_WM_STATE_STAYS_ON_TOP", False);
		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_STATE", False),
			XA_ATOM, 32, PropModeReplace, (unsigned char *)states, 65);
	} else if (initial_above) {
		Atom states[2];

		states[0] = XInternAtom(dpy, "_NET_WM_STATE_ABOVE", False);
		states[1] = XInternAtom(dpy, "_NET_WM_STATE_STAYS_ON_TOP", False);
		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_STATE", False),
			XA_ATOM, 32, PropModeReplace, (unsigned char *)states, 2);
	}
	wm_delete = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
	XSetWMProtocols(dpy, win, &wm_delete, 1);
	XSelectInput(dpy, win, StructureNotifyMask);
	if (preconfigure_panel) {
		/* As Quickshell's panel declares itself the bar on X11: a dock that
		 * reserves its height at the top (exclusiveZone), #322. */
		Atom dock = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DOCK", False);
		long strut_partial[12] = { 0, 0, 24, 0, 0, 0, 0, 0, 0, 1023, 0, 0 };
		long strut[4] = { 0, 0, 24, 0 };

		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False),
			XA_ATOM, 32, PropModeReplace, (unsigned char *)&dock, 1);
		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_STRUT_PARTIAL", False),
			XA_CARDINAL, 32, PropModeReplace, (unsigned char *)strut_partial, 12);
		XChangeProperty(dpy, win, XInternAtom(dpy, "_NET_WM_STRUT", False),
			XA_CARDINAL, 32, PropModeReplace, (unsigned char *)strut, 4);
		XMoveResizeWindow(dpy, win, 0, 0, 1024, 24);
		XFlush(dpy);
		usleep(100000);
	}
	XMapWindow(dpy, win);
	XFlush(dpy);

	printf("0x%lx\n", win);
	fflush(stdout);
	if (swallow_terminal && (child_pid = fork()) == 0) {
		Atom states[1];
		Display *child_dpy;
		Window child_win;
		unsigned long pid = (unsigned long)getpid();

		close(ConnectionNumber(dpy));
		usleep(200000);
		if (swallow_terminal == 2) {
			const char *go = getenv("DWM_XVFB_CHILD_GO");
			int waited;

			for (waited = 0; go && access(go, F_OK) != 0 && waited < 200; waited++)
				usleep(50000);
		}
		child_dpy = XOpenDisplay(NULL);
		if (!child_dpy)
			return 3;
		child_win = XCreateSimpleWindow(child_dpy, DefaultRootWindow(child_dpy),
			40, 40, 320, 180, 0, 0, WhitePixel(child_dpy, DefaultScreen(child_dpy)));
		XStoreName(child_dpy, child_win, "dwm-xvfb-swallowed");
		classhint.res_name = "dwm-xvfb-swallowed";
		classhint.res_class = "DwmXvfbRuntime";
		XSetClassHint(child_dpy, child_win, &classhint);
		XChangeProperty(child_dpy, child_win,
			XInternAtom(child_dpy, "_NET_WM_PID", False), XA_CARDINAL, 32,
			PropModeReplace, (unsigned char *)&pid, 1);
		states[0] = XInternAtom(child_dpy, "_NET_WM_STATE_ABOVE", False);
		XChangeProperty(child_dpy, child_win,
			XInternAtom(child_dpy, "_NET_WM_STATE", False), XA_ATOM, 32,
			PropModeReplace, (unsigned char *)states, 1);
		XSelectInput(child_dpy, child_win, StructureNotifyMask);
		XMapWindow(child_dpy, child_win);
		XFlush(child_dpy);
		printf("0x%lx\n", child_win);
		fflush(stdout);
		while (running) {
			while (XPending(child_dpy)) {
				XNextEvent(child_dpy, &ev);
				if (ev.type == DestroyNotify)
					running = 0;
			}
			usleep(50000);
		}
		XDestroyWindow(child_dpy, child_win);
		XCloseDisplay(child_dpy);
		return 0;
	}

	while (running) {
		while (XPending(dpy)) {
			XNextEvent(dpy, &ev);
			if (ev.type == DestroyNotify)
				running = 0;
		}
		usleep(50000);
	}
	if (child_pid > 0) {
		kill(child_pid, SIGTERM);
		waitpid(child_pid, NULL, 0);
	}

	XDestroyWindow(dpy, win);
	XCloseDisplay(dpy);
	return 0;
}
EOF
# shellcheck disable=SC2046
cc "$work/xclient.c" -o "$work/xclient" $(pkg-config --cflags --libs x11)

# Xvfb picks a free display, so this never lands on another test's server, and
# -noreset keeps the readiness xprop's exit from resetting it, and dropping
# dwm's connection, as dwm starts (#393).
Xvfb -displayfd 3 -noreset -screen 0 1024x768x24 -nolisten tcp -extension GLX \
	3>"$work/display" >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
i=0
while [ ! -s "$work/display" ] && [ "$i" -lt 100 ]; do
	i=$((i + 1))
	sleep 0.05
done
display_number=$(sed -n '1p' "$work/display")
case $display_number in
'' | *[!0-9]*) fail "Xvfb did not report a display: $(cat "$work/xvfb.log")" ;;
esac
display=:$display_number
wait_for_display
# XLibre's Xvfb reports a 1280x1024 output whatever -screen says (#599).
lyona_xvfb_match_screen "$display"

# dwm posts "dwm: bad config" through notify-send when a config fails to load.
# A separate X display still inherits the caller's D-Bus session, so capture the
# call instead of raising a critical notification on the real desktop (Sync
# Sprint 11 S11-04).
mkdir -p "$work/bin"
: >"$work/notifications.log"
cat >"$work/bin/notify-send" <<'NOTIFY'
#!/bin/sh
set -eu
printf '%s\n' "$*" >>"${DWM_XVFB_NOTIFICATION_LOG:?}"
NOTIFY
chmod 755 "$work/bin/notify-send"

# The autostop.sh stub written below is found through the developer override,
# looked up when dwm quits (Sync Sprint 12 S12-13).
DISPLAY=$display \
	HOME=$home \
	XDG_CONFIG_HOME="$home/.config" \
	XDG_DATA_HOME="$home/.local/share" \
	LYONA_DEV_SCRIPTS="$home/.local/share/checkout/scripts" \
	PATH="$work/bin:$repo:$PATH" \
	DWM_XVFB_NOTIFICATION_LOG="$work/notifications.log" \
	"$repo/dwm" >"$work/dwm.log" 2>&1 &
dwm_pid=$!

wait_for_root_property _NET_SUPPORTED
wait_for_root_property _NET_NUMBER_OF_DESKTOPS
wait_for_root_property _DWM_MONITOR_DESKTOPS
wait_for_root_property _DWM_SELECTED_MONITOR
wait_for_root_property _DWM_FULLSCREEN_MONITORS
wait_for_current_desktop 0
wait_for_monitor_desktops 0,0,1024,768,0
DISPLAY=$display xprop -root _DWM_SELECTED_MONITOR | grep -Eq '= 0$'

# Sync Sprint 11 S11-08: dwm publishes the selected monitor's layout for the
# current tag as _DWM_LAYOUT and takes a request through _DWM_SET_LAYOUT.
wait_for_layout() {
	i=0
	while [ "$i" -lt 100 ]; do
		[ "$(DISPLAY=$display xprop -root _DWM_LAYOUT 2>/dev/null | sed 's/.*= //')" = "$1" ] && return 0
		i=$((i + 1))
		sleep 0.05
	done
	printf 'expected _DWM_LAYOUT %s\n' "$1" >&2
	return 1
}
set_layout_property() {
	DISPLAY=$display xprop -root -f _DWM_SET_LAYOUT 32c -set _DWM_SET_LAYOUT "$1"
}
wait_for_layout 0
set_layout_property 2
wait_for_layout 2
# Out-of-range and negative requests change nothing, and a request is consumed.
set_layout_property 7
set_layout_property -1
sleep 0.2
wait_for_layout 2
DISPLAY=$display xprop -root _DWM_SET_LAYOUT 2>&1 | grep -q 'not found'
# Wrong types and extra values must also be consumed without applying the
# first value (which would otherwise switch away from layout 2).
for format in 32c 32i 8s; do
	DISPLAY=$display xprop -root -f _DWM_SET_LAYOUT "$format" -set _DWM_SET_LAYOUT '0, 1'
	sleep 0.2
	wait_for_layout 2
	DISPLAY=$display xprop -root _DWM_SET_LAYOUT 2>&1 | grep -q 'not found'
done
# Layouts are per tag: another tag has its own.
DISPLAY=$display xdotool set_desktop 1
wait_for_layout 0
DISPLAY=$display xdotool set_desktop 0
wait_for_layout 2
set_layout_property 0
wait_for_layout 0
wait_for_fullscreen_monitors ''
DISPLAY=$display xprop -root _NET_SUPPORTED | grep -q _NET_WM_STATE_ABOVE
DISPLAY=$display xprop -root _NET_SUPPORTED | grep -q _NET_WM_STATE_STAYS_ON_TOP

DISPLAY=$display "$work/xclient" >"$work/window-id" 2>"$work/xclient.log" &
client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
win=$(cat "$work/window-id")
[ -n "$win" ]

wait_for_active_window "$win"
DISPLAY=$display xprop -root _NET_CLIENT_LIST | grep -q "$win"

DISPLAY=$display xdotool key Super+2
wait_for_current_desktop 1
wait_for_monitor_desktops 0,0,1024,768,1

printf '%s\n' \
	'keys = [' \
	'  { mod="SUPER", key="0", desc="Xvfb all tags", func="view", ui=511 },' \
	'  { mod="SUPER", key="1", desc="Xvfb tag 1", func="view", ui=1 },' \
	'  { mod="SUPER", key="2", desc="Xvfb tag 2", func="view", ui=2 },' \
	'  { mod="SUPER", key="m", desc="Xvfb fullscreen", func="fullscreen" },' \
	'  { mod="SUPER", key="o", desc="Xvfb monocle", func="setlayout", layout_idx=2 },' \
	'  { mod="SUPER", key="t", desc="Xvfb tile", func="setlayout", layout_idx=0 },' \
	'  { mod="SUPER", key="f", desc="Xvfb toggle floating", func="togglefloating" },' \
	'  { mod="SUPER", key="l", desc="Xvfb floating layout", func="setlayout", layout_idx=1 },' \
	'  { mod="SUPER", key="k", desc="Xvfb focus previous", func="focusstack", i=-1 },' \
	'  { mod="SUPER", key="v", desc="Xvfb mouse resize", func="resizemouse" },' \
	'  { mod="SUPER", key="u", desc="Xvfb reload tag", func="view", ui=16 },' \
	'  { mod="SUPER SHIFT", key="y", desc="Xvfb fake fullscreen", func="togglefakefullscreen" },' \
	']' >"$home/.config/lyona/hotkeys.toml"
kill -USR1 "$dwm_pid"
sleep 0.2
DISPLAY=$display xdotool key Super+u
wait_for_current_desktop 4

DISPLAY=$display xdotool key Super+1
wait_for_current_desktop 0

# Loading the default and the valid reloaded configuration raised no notification.
[ ! -s "$work/notifications.log" ] || {
	printf '%s\n' 'a valid configuration emitted a notification:' >&2
	cat "$work/notifications.log" >&2
	exit 1
}

printf '%s\n' '=' >"$home/.config/lyona/hotkeys.toml"
kill -USR1 "$dwm_pid"
sleep 0.2
DISPLAY=$display xdotool key Super+u
wait_for_current_desktop 4
DISPLAY=$display xdotool key Super+1
wait_for_current_desktop 0

# The invalid configuration is reported at least once, and the report was captured
# here. dwm reloads on the file change (its watcher) and again on USR1, so it
# reports once per load. On a live reload it keeps the keys it already had (the
# Super+u and Super+1 presses above still worked), and says so (Sync Sprint 12
# S12-04; tests/test-dwm-config-fallback.sh covers startup).
i=0
while [ "$i" -lt 100 ] &&
	! grep -Fxq -- '-u critical dwm: bad config hotkeys.toml: invalid config (line 1 could not be read) - kept the previous config' "$work/notifications.log"; do
	i=$((i + 1))
	sleep 0.05
done
grep -Fxq -- '-u critical dwm: bad config hotkeys.toml: invalid config (line 1 could not be read) - kept the previous config' "$work/notifications.log" || {
	printf '%s\n' 'missing captured invalid-config notification' >&2
	cat "$work/notifications.log" >&2
	exit 1
}

wait_for_active_window "$win"
DISPLAY=$display xdotool key Super+o
sleep 0.2
monocle_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
monocle_width=$(printf '%s\n' "$monocle_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
monocle_height=$(printf '%s\n' "$monocle_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')

DISPLAY=$display xdotool mousemove --window "$win" 100 100
DISPLAY=$display xdotool key Super+v
sleep 0.05
DISPLAY=$display xdotool mousemove_relative --sync 120 90
DISPLAY=$display xdotool click 3
sleep 0.2

floating_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
floating_width=$(printf '%s\n' "$floating_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
floating_height=$(printf '%s\n' "$floating_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
if [ "$floating_width" -ge "$monocle_width" ] || [ "$floating_height" -ge "$monocle_height" ]; then
	printf '%s\n' "monocle mouse resize did not fall back to floating resize" >&2
	exit 1
fi

DISPLAY=$display xdotool key Super+t
DISPLAY=$display xdotool key Super+f
sleep 0.2
single_tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
single_tiled_width=$(printf '%s\n' "$single_tiled_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
single_tiled_height=$(printf '%s\n' "$single_tiled_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')

DISPLAY=$display xdotool mousemove --window "$win" 100 100
DISPLAY=$display xdotool key Super+v
sleep 0.05
DISPLAY=$display xdotool mousemove_relative --sync 120 90
DISPLAY=$display xdotool click 3
sleep 0.2

single_floating_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
single_floating_width=$(printf '%s\n' "$single_floating_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
single_floating_height=$(printf '%s\n' "$single_floating_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
if [ "$single_floating_width" -ge "$single_tiled_width" ] || [ "$single_floating_height" -ge "$single_tiled_height" ]; then
	printf '%s\n' "single tiled client mouse resize did not fall back to floating resize" >&2
	exit 1
fi

DISPLAY=$display xdotool key Super+f
DISPLAY=$display "$work/xclient" >"$work/second-window-id" 2>"$work/second-client.log" &
second_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/second-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
second_win=$(cat "$work/second-window-id")
[ -n "$second_win" ]
wait_for_active_window "$second_win"

two_tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$second_win")
two_tiled_width=$(printf '%s\n' "$two_tiled_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
two_tiled_height=$(printf '%s\n' "$two_tiled_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
outer_x=$((two_tiled_width - 100))

DISPLAY=$display xdotool mousemove --window "$second_win" "$outer_x" 100
DISPLAY=$display xdotool key Super+v
sleep 0.05
DISPLAY=$display xdotool mousemove_relative --sync -- -120 90
DISPLAY=$display xdotool click 3
sleep 0.2

two_floating_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$second_win")
two_floating_width=$(printf '%s\n' "$two_floating_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
two_floating_height=$(printf '%s\n' "$two_floating_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
if [ "$two_floating_width" -ge "$two_tiled_width" ] || [ "$two_floating_height" -ge "$two_tiled_height" ]; then
	printf '%s\n' "outer-edge tiled resize without an adjustable split did not fall back to floating resize" >&2
	exit 1
fi

kill "$second_client_pid"
wait "$second_client_pid" 2>/dev/null || true
second_client_pid=
wait_for_active_window "$win"

# S5-03 (upstream #331/#333): an explicit floating toggle pops a tiled window
# out at 85 percent, centered on its tile, and toggling back retiles it exactly.
# The mouse-resize checks above cover the other half: a drag calls
# togglefloating(NULL) and must keep the geometry it started from.
tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
for toggle_cycle in 1 2; do
	DISPLAY=$display xdotool key Super+f
	sleep 0.2
	popped_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
	assert_shrunk_centered "$tiled_geometry" "$popped_geometry"
	DISPLAY=$display xdotool key Super+f
	sleep 0.2
	restored_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
	if [ "$restored_geometry" != "$tiled_geometry" ]; then
		printf '%s\n' "floating toggle did not restore tiled geometry (cycle $toggle_cycle)" >&2
		exit 1
	fi
done

# Entering the floating layout shrinks every visible tiled client once, from
# the tile layout and from monocle alike; asking for it again does not shrink
# them again, and retiling restores the tile geometry.
DISPLAY=$display "$work/xclient" >"$work/layout-window-id" 2>"$work/layout-client.log" &
second_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/layout-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
layout_win=$(cat "$work/layout-window-id")
[ -n "$layout_win" ]
wait_for_active_window "$layout_win"
sleep 0.2
first_tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
second_tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")
for layout_key in t o; do
	DISPLAY=$display xdotool key "Super+$layout_key"
	sleep 0.2
	first_tile=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
	second_tile=$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")
	DISPLAY=$display xdotool key Super+l
	sleep 0.2
	first_float=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
	second_float=$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")
	assert_shrunk_centered "$first_tile" "$first_float"
	assert_shrunk_centered "$second_tile" "$second_float"
	DISPLAY=$display xdotool key Super+l
	sleep 0.2
	if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")" != "$first_float" ] ||
		[ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")" != "$second_float" ]; then
		printf '%s\n' "choosing the floating layout again shrank the windows a second time" >&2
		exit 1
	fi
	DISPLAY=$display xdotool key Super+t
	sleep 0.2
	if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")" != "$first_tiled_geometry" ] ||
		[ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")" != "$second_tiled_geometry" ]; then
		printf '%s\n' "retiling after the floating layout did not restore the tile geometry" >&2
		exit 1
	fi
done

# A window floated on its own keeps its geometry across layout changes.
DISPLAY=$display xdotool key Super+f
sleep 0.2
individual_float=$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")
DISPLAY=$display xdotool key Super+l
sleep 0.2
if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")" != "$individual_float" ]; then
	printf '%s\n' "a window floated on its own changed when the floating layout was chosen" >&2
	exit 1
fi
DISPLAY=$display xdotool key Super+t
sleep 0.2
if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")" != "$individual_float" ]; then
	printf '%s\n' "a window floated on its own was retiled by the tile layout" >&2
	exit 1
fi
# Stacking: in the tile layout a selected tiled window does not cover a
# floating one, while in the floating layout the selected window comes to the
# front of the floating ones.
DISPLAY=$display xdotool key Super+k
wait_for_active_window "$win"
DISPLAY=$display xdotool key Super+t
sleep 0.2
wait_for_window_above "$layout_win" "$win"
DISPLAY=$display xdotool key Super+l
sleep 0.2
wait_for_window_above "$win" "$layout_win"
DISPLAY=$display xdotool key Super+t
sleep 0.2
DISPLAY=$display xdotool key Super+k
wait_for_active_window "$layout_win"
DISPLAY=$display xdotool key Super+f
sleep 0.2

# A new minimum-size hint can exceed the tile, or the whole work area: the
# popped window is clamped to the screen instead of leaving it.
tile_top=$(printf '%s\n' "$second_tiled_geometry" | awk -F= '$1 == "Y" { print $2 }')
for min_dimensions in '900 700' '1200 900'; do
	min_width=${min_dimensions% *}
	min_height=${min_dimensions#* }
	DISPLAY=$display "$work/xclient" min-size "$layout_win" "$min_width" "$min_height"
	sleep 0.2
	DISPLAY=$display xdotool key Super+f
	sleep 0.2
	hinted_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$layout_win")
	hinted_attributes=$(DISPLAY=$display "$work/xclient" border "$layout_win")
	printf '%s\n%s\n' "$hinted_geometry" "$hinted_attributes" |
		awk -F= -v minw="$min_width" -v minh="$min_height" -v tile_top="$tile_top" '
			{ geometry[$1] = $2 }
			END {
				x = geometry["X"]; y = geometry["Y"]
				w = geometry["WIDTH"]; h = geometry["HEIGHT"]
				bw = geometry["border_width"]
				if (x < 0 || y < 0 || w < minw || h < minh)
					exit 1
				if (minw < 1024 && (x + w + 2 * bw > 1024 || y + h + 2 * bw > 768))
					exit 1
				if (minw > 1024 && (x != 0 || y > tile_top))
					exit 1
			}' || {
			printf '%s\n' "floating size hints left the window outside the work area" >&2
			exit 1
		}
	DISPLAY=$display "$work/xclient" min-size "$layout_win" 0 0
	sleep 0.2
	DISPLAY=$display xdotool key Super+f
	sleep 0.2
done
kill "$second_client_pid"
wait "$second_client_pid" 2>/dev/null || true
second_client_pid=
wait_for_active_window "$win"

# A fixed-size window is always floating: toggling it and changing layout must
# leave its size and place alone.
DISPLAY=$display "$work/xclient" fixed >"$work/fixed-window-id" 2>"$work/fixed-client.log" &
second_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/fixed-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
fixed_win=$(cat "$work/fixed-window-id")
[ -n "$fixed_win" ]
wait_for_active_window "$fixed_win"
sleep 0.2
fixed_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$fixed_win")
for fixed_key in f l t; do
	DISPLAY=$display xdotool key "Super+$fixed_key"
	sleep 0.2
	if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$fixed_win")" != "$fixed_geometry" ]; then
		printf '%s\n' "a fixed-size window was resized by Super+$fixed_key" >&2
		exit 1
	fi
done
kill "$second_client_pid"
wait "$second_client_pid" 2>/dev/null || true
second_client_pid=
wait_for_active_window "$win"

# A tiled window that only later gains a min==max hint (unlike the "fixed"
# client above, which starts fixed and so is always floating): togglefloating
# must recognise isfixed at that point and pop it out at exactly that fixed
# size, not run it through shrinkfloating's 85 percent the way an ordinary
# tiled window is popped out (#93 -- this path was unreachable through the
# "fixed" client, which is never tiled to begin with).
DISPLAY=$display xdotool key Super+t
sleep 0.2
DISPLAY=$display "$work/xclient" >"$work/tile-fixed-window-id" 2>"$work/tile-fixed-client.log" &
second_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/tile-fixed-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
tile_fixed_win=$(cat "$work/tile-fixed-window-id")
[ -n "$tile_fixed_win" ]
wait_for_active_window "$tile_fixed_win"
sleep 0.2
tile_fixed_tiled_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$tile_fixed_win")
DISPLAY=$display "$work/xclient" fixed-size "$tile_fixed_win" 300 200
sleep 0.2
DISPLAY=$display xdotool key Super+f
sleep 0.2
tile_fixed_floated_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$tile_fixed_win")
tile_fixed_tiled_x=$(printf '%s\n' "$tile_fixed_tiled_geometry" | awk -F= '$1 == "X" { print $2 }')
tile_fixed_tiled_y=$(printf '%s\n' "$tile_fixed_tiled_geometry" | awk -F= '$1 == "Y" { print $2 }')
tile_fixed_floated_x=$(printf '%s\n' "$tile_fixed_floated_geometry" | awk -F= '$1 == "X" { print $2 }')
tile_fixed_floated_y=$(printf '%s\n' "$tile_fixed_floated_geometry" | awk -F= '$1 == "Y" { print $2 }')
if [ "$tile_fixed_tiled_x" -ne "$tile_fixed_floated_x" ] || [ "$tile_fixed_tiled_y" -ne "$tile_fixed_floated_y" ]; then
	printf '%s\n' "a tiled window that gained a min==max hint moved on Super+f (shrinkfloating recentres; a fixed window must keep its top-left corner)" >&2
	exit 1
fi
tile_fixed_width=$(printf '%s\n' "$tile_fixed_floated_geometry" | awk -F= '$1 == "WIDTH" { print $2 }')
tile_fixed_height=$(printf '%s\n' "$tile_fixed_floated_geometry" | awk -F= '$1 == "HEIGHT" { print $2 }')
if [ "$tile_fixed_width" -ne 300 ] || [ "$tile_fixed_height" -ne 200 ]; then
	printf '%s\n' "a tiled window that gained a min==max hint was not popped out at exactly that size (${tile_fixed_width}x${tile_fixed_height}, wanted 300x200 -- shrinkfloating's 85 percent would give a different pair)" >&2
	exit 1
fi
DISPLAY=$display xdotool key Super+f
sleep 0.2
if [ "$(DISPLAY=$display xdotool getwindowgeometry --shell "$tile_fixed_win")" != "$tile_fixed_floated_geometry" ]; then
	printf '%s\n' "a fixed window changed size or moved on a second Super+f (it can never go back to tiling)" >&2
	exit 1
fi
kill "$second_client_pid"
wait "$second_client_pid" 2>/dev/null || true
second_client_pid=
wait_for_active_window "$win"

# Super+M (fullscreen) goes to monocle and back through the layout switch. Going
# back to the floating layout must not shrink the windows the way an explicit
# switch to it does: they come back exactly as monocle left them.
DISPLAY=$display xdotool key Super+l
sleep 0.2
DISPLAY=$display xdotool key Super+m
sleep 0.2
monocle_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
DISPLAY=$display xdotool key Super+m
sleep 0.2
back_geometry=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
if [ "$back_geometry" != "$monocle_geometry" ]; then
	printf '%s\n' "leaving fullscreen for the floating layout changed the window: $monocle_geometry -> $back_geometry" >&2
	exit 1
fi
# The window really went through monocle and came back to the floating layout:
# from there an explicit retile-and-float still shrinks it (S5-03 unchanged).
DISPLAY=$display xdotool key Super+t
sleep 0.2
tiled_after=$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")
DISPLAY=$display xdotool key Super+l
sleep 0.2
assert_shrunk_centered "$tiled_after" "$(DISPLAY=$display xdotool getwindowgeometry --shell "$win")"
DISPLAY=$display xdotool key Super+t
sleep 0.2

DISPLAY=$display "$work/xclient" fullscreen "$win"
wait_for_window_state "$win" _NET_WM_STATE_FULLSCREEN

kill "$client_pid"
wait "$client_pid" 2>/dev/null || true
client_pid=

DISPLAY=$display "$work/xclient" minimal >"$work/minimal-window-id" 2>"$work/minimal-client.log" &
client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/minimal-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
minimal_win=$(cat "$work/minimal-window-id")
[ -n "$minimal_win" ]
wait_for_active_window "$minimal_win"
DISPLAY=$display xprop -root _NET_CLIENT_LIST | grep -q "$minimal_win"

kill "$client_pid"
wait "$client_pid" 2>/dev/null || true
client_pid=

DISPLAY=$display "$work/xclient" malformed-icon >"$work/icon-window-id" 2>"$work/icon-client.log" &
client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/icon-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
icon_win=$(cat "$work/icon-window-id")
[ -n "$icon_win" ]
wait_for_active_window "$icon_win"
DISPLAY=$display xprop -root _NET_CLIENT_LIST | grep -q "$icon_win"
kill -0 "$dwm_pid"

DISPLAY=$display "$work/xclient" initial-above >"$work/above-window-id" 2>"$work/above-client.log" &
above_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/above-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
above_win=$(cat "$work/above-window-id")
[ -n "$above_win" ]
wait_for_window_state "$above_win" _NET_WM_STATE_ABOVE
wait_for_window_state "$above_win" _NET_WM_STATE_STAYS_ON_TOP
DISPLAY=$display "$work/xclient" initial-above >"$work/second-above-window-id" 2>"$work/second-above-client.log" &
second_above_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/second-above-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
second_above_win=$(cat "$work/second-above-window-id")
[ -n "$second_above_win" ]
wait_for_top_window "$second_above_win"
DISPLAY=$display xdotool key Super+k
wait_for_active_window "$above_win"
wait_for_top_window "$above_win"

DISPLAY=$display "$work/xclient" override >"$work/stack-window-id" 2>"$work/stack-client.log" &
stack_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/stack-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
stack_win=$(cat "$work/stack-window-id")
[ -n "$stack_win" ]
wait_for_top_window "$above_win"
DISPLAY=$display xdotool key Super+t
wait_for_top_window "$above_win"

DISPLAY=$display xprop -id "$stack_win" \
	-f _NET_WM_WINDOW_TYPE 32a \
	-set _NET_WM_WINDOW_TYPE _NET_WM_WINDOW_TYPE_TOOLTIP
wait_for_top_window "$stack_win"
DISPLAY=$display xprop -id "$stack_win" -remove _NET_WM_WINDOW_TYPE
wait_for_top_window "$above_win"

for popup_marker in tooltip kde notification menu popup-menu dropdown-menu combo dnd above stays-on-top; do
	DISPLAY=$display "$work/xclient" "override-$popup_marker" \
		>"$work/popup-$popup_marker-window-id" \
		2>"$work/popup-$popup_marker-client.log" &
	popup_client_pid=$!
	i=0
	while [ "$i" -lt 100 ] && [ ! -s "$work/popup-$popup_marker-window-id" ]; do
		i=$((i + 1))
		sleep 0.05
	done
	popup_win=$(cat "$work/popup-$popup_marker-window-id")
	[ -n "$popup_win" ]
	[ "$(DISPLAY=$display "$work/xclient" attributes "$popup_win")" = "override_redirect=1" ]
	case $popup_marker in
	tooltip)
		popup_atom=_NET_WM_WINDOW_TYPE_TOOLTIP
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	kde)
		popup_atom=_KDE_NET_WM_WINDOW_TYPE_OVERRIDE
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	notification)
		popup_atom=_NET_WM_WINDOW_TYPE_NOTIFICATION
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	menu)
		popup_atom=_NET_WM_WINDOW_TYPE_MENU
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	popup-menu)
		popup_atom=_NET_WM_WINDOW_TYPE_POPUP_MENU
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	dropdown-menu)
		popup_atom=_NET_WM_WINDOW_TYPE_DROPDOWN_MENU
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	combo)
		popup_atom=_NET_WM_WINDOW_TYPE_COMBO
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	dnd)
		popup_atom=_NET_WM_WINDOW_TYPE_DND
		popup_property=_NET_WM_WINDOW_TYPE
		;;
	above)
		popup_atom=_NET_WM_STATE_ABOVE
		popup_property=_NET_WM_STATE
		;;
	stays-on-top)
		popup_atom=_NET_WM_STATE_STAYS_ON_TOP
		popup_property=_NET_WM_STATE
		;;
	esac
	DISPLAY=$display xprop -id "$popup_win" "$popup_property" |
		grep -q "$popup_atom"
	wait_for_top_window "$popup_win"
	DISPLAY=$display xdotool windowfocus "$popup_win"
	wait_for_input_focus "$above_win"
	DISPLAY=$display xdotool key Super+t
	wait_for_top_window "$popup_win"
	kill "$popup_client_pid"
	wait "$popup_client_pid" 2>/dev/null || true
	popup_client_pid=
done

DISPLAY=$display "$work/xclient" state "$above_win" 0 _NET_WM_STATE_STAYS_ON_TOP
wait_for_window_state_absent "$above_win" _NET_WM_STATE_STAYS_ON_TOP
wait_for_top_window "$above_win"

DISPLAY=$display "$work/xclient" state "$above_win" 0 _NET_WM_STATE_ABOVE
wait_for_window_state_absent "$above_win" _NET_WM_STATE_ABOVE
DISPLAY=$display xdotool windowraise "$stack_win"
wait_for_top_window "$stack_win"

DISPLAY=$display "$work/xclient" state "$above_win" 1 _NET_WM_STATE_STAYS_ON_TOP
wait_for_window_state "$above_win" _NET_WM_STATE_STAYS_ON_TOP
wait_for_top_window "$above_win"

DISPLAY=$display "$work/xclient" >"$work/fullscreen-window-id" 2>"$work/fullscreen-client.log" &
fullscreen_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/fullscreen-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
fullscreen_win=$(cat "$work/fullscreen-window-id")
[ -n "$fullscreen_win" ]
wait_for_active_window "$fullscreen_win"

DISPLAY=$display "$work/xclient" panel >"$work/panel-window-id" 2>"$work/panel-client.log" &
panel_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/panel-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
panel_win=$(cat "$work/panel-window-id")
[ -n "$panel_win" ]
DISPLAY=$display xprop -root _NET_CLIENT_LIST | grep -q "$panel_win"
[ "$(DISPLAY=$display "$work/xclient" map-state "$panel_win")" = 2 ]

DISPLAY=$display xdotool key Super+Shift+y
wait_for_window_state "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors ''
DISPLAY=$display xdotool windowraise "$stack_win"
DISPLAY=$display xdotool key Super+t
wait_for_top_window "$above_win"
DISPLAY=$display xdotool key Super+Shift+y
wait_for_window_state_absent "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors ''

DISPLAY=$display "$work/xclient" override-transient "$panel_win" \
	>"$work/popup-panel-transient-window-id" \
	2>"$work/popup-panel-transient-client.log" &
popup_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/popup-panel-transient-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
popup_win=$(cat "$work/popup-panel-transient-window-id")
[ -n "$popup_win" ]
[ "$(DISPLAY=$display "$work/xclient" attributes "$popup_win")" = "override_redirect=1" ]
DISPLAY=$display xprop -id "$popup_win" WM_TRANSIENT_FOR | grep -q "$panel_win"
wait_for_window_above "$popup_win" "$above_win"
wait_for_window_above "$popup_win" "$fullscreen_win"
DISPLAY=$display xdotool windowfocus "$popup_win"
wait_for_input_focus "$popup_win"

DISPLAY=$display "$work/xclient" fullscreen "$fullscreen_win"
wait_for_window_state "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0
wait_for_window_above "$fullscreen_win" "$popup_win"
wait_for_input_focus "$fullscreen_win"

DISPLAY=$display xdotool key Super+t
wait_for_top_window "$fullscreen_win"
wait_for_window_above "$fullscreen_win" "$popup_win"
DISPLAY=$display xdotool windowfocus "$popup_win"
wait_for_input_focus "$fullscreen_win"
kill "$popup_client_pid"
wait "$popup_client_pid" 2>/dev/null || true
popup_client_pid=
DISPLAY=$display xdotool key Super+2
wait_for_current_desktop 1
wait_for_fullscreen_monitors ''
DISPLAY=$display xdotool key Super+0
wait_for_fullscreen_monitors 0
DISPLAY=$display xdotool key Super+1
wait_for_current_desktop 0
wait_for_fullscreen_monitors 0

DISPLAY=$display "$work/xclient" state "$fullscreen_win" 0 _NET_WM_STATE_FULLSCREEN
wait_for_window_state_absent "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors ''
kill "$fullscreen_client_pid"
wait "$fullscreen_client_pid" 2>/dev/null || true
fullscreen_client_pid=

DISPLAY=$display "$work/xclient" >"$work/unselected-fullscreen-window-id" \
	2>"$work/unselected-fullscreen-client.log" &
fullscreen_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/unselected-fullscreen-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
fullscreen_win=$(cat "$work/unselected-fullscreen-window-id")
[ -n "$fullscreen_win" ]
wait_for_active_window "$fullscreen_win"
DISPLAY=$display "$work/xclient" fullscreen "$fullscreen_win"
wait_for_window_state "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0

DISPLAY=$display "$work/xclient" >"$work/fullscreen-peer-window-id" \
	2>"$work/fullscreen-peer-client.log" &
second_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/fullscreen-peer-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
fullscreen_peer_win=$(cat "$work/fullscreen-peer-window-id")
[ -n "$fullscreen_peer_win" ]
wait_for_active_window "$fullscreen_peer_win"
wait_for_fullscreen_monitors 0
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_win" "$panel_win"

DISPLAY=$display "$work/xclient" fullscreen "$fullscreen_peer_win"
wait_for_window_state "$fullscreen_peer_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_peer_win" "$fullscreen_win"
wait_for_window_above "$fullscreen_win" "$panel_win"
kill "$second_client_pid"
wait "$second_client_pid" 2>/dev/null || true
second_client_pid=
kill "$fullscreen_client_pid"
wait "$fullscreen_client_pid" 2>/dev/null || true
fullscreen_client_pid=
wait_for_fullscreen_monitors ''

# --- #477: fullscreen, fakefullscreen and ignoresizehints rule keys ----------
rules_file=$home/.config/lyona/window-rules.toml
cp "$rules_file" "$work/rules-backup"
# Starts the client in mode $1 (empty for a plain window), prints its id.
start_rule_client() {
	: >"$work/rule-window-id"
	# shellcheck disable=SC2086 # an empty mode passes no argument
	DISPLAY=$display "$work/xclient" $1 >"$work/rule-window-id" 2>"$work/rule-client.log" &
	fullscreen_client_pid=$!
	i=0
	while [ "$i" -lt 100 ] && [ ! -s "$work/rule-window-id" ]; do
		i=$((i + 1))
		sleep 0.05
	done
	rule_win=$(cat "$work/rule-window-id")
	[ -n "$rule_win" ]
}
stop_rule_client() {
	kill "$fullscreen_client_pid"
	wait "$fullscreen_client_pid" 2>/dev/null || true
	fullscreen_client_pid=
}
# Rules for the test client: $1 first, then $2 (an override) last.
set_client_rules() {
	cp "$work/rules-backup" "$rules_file"
	sed -i '/^rules = \[/a\  { class="DwmXvfbRuntime", '"$1"' },' "$rules_file"
	[ -z "${2:-}" ] || sed -i '/^]/i\  { class="DwmXvfbRuntime", '"$2"' },' "$rules_file"
	reload_rules
}
assert_geometry() { # WINDOW X Y WIDTH HEIGHT
	DISPLAY=$display xdotool getwindowgeometry --shell "$1" >"$work/rule-geometry"
	for pair in "X=$2" "Y=$3" "WIDTH=$4" "HEIGHT=$5"; do
		grep -qx "$pair" "$work/rule-geometry" || {
			printf 'window %s: expected %s, got:\n' "$1" "$pair" >&2
			cat "$work/rule-geometry" >&2
			return 1
		}
	done
}

# fullscreen=1 opens in real fullscreen; a later matching rule overrides it,
# by omission too, and only the integer 1 turns it on.
for override in '' 'fullscreen=0' 'noswallow=1' 'fullscreen="1"' 'fullscreen=2'; do
	set_client_rules 'fullscreen=1' "$override"
	start_rule_client ''
	wait_for_active_window "$rule_win"
	if [ -z "$override" ]; then
		wait_for_window_state "$rule_win" _NET_WM_STATE_FULLSCREEN
		wait_for_fullscreen_monitors 0
		assert_geometry "$rule_win" 0 0 1024 768
		[ "$(DISPLAY=$display "$work/xclient" border "$rule_win")" = border_width=0 ]
		wait_for_window_above "$rule_win" "$panel_win"
		DISPLAY=$display xdotool key super+2
		wait_for_current_desktop 1
		wait_for_fullscreen_monitors ''
		DISPLAY=$display xdotool key super+1
		wait_for_current_desktop 0
		wait_for_fullscreen_monitors 0
		DISPLAY=$display "$work/xclient" state "$rule_win" 0 _NET_WM_STATE_FULLSCREEN
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		wait_for_fullscreen_monitors ''
	else
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		wait_for_fullscreen_monitors ''
	fi
	stop_rule_client
done

# ignoresizehints=1 releases a fixed-size window (300x200): it is not forced
# floating and fills its tile; a late title applies it; 0, omission and a
# non-integer in a later rule keep the hints.
for hints_case in enabled late zero omitted invalid; do
	hints_fields='ignoresizehints=1'
	[ "$hints_case" != late ] || hints_fields='title="Ignore Hints", ignoresizehints=1'
	case $hints_case in
	zero) hints_override='ignoresizehints=0' ;;
	omitted) hints_override='noswallow=1' ;;
	invalid) hints_override='ignoresizehints="1"' ;;
	*) hints_override= ;;
	esac
	set_client_rules "$hints_fields" "$hints_override"
	start_rule_client fixed
	wait_for_active_window "$rule_win"
	if [ "$hints_case" = late ]; then
		# The hints still hold until the title matches.
		DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" >"$work/hints-before"
		grep -qx 'WIDTH=300' "$work/hints-before"
		grep -qx 'HEIGHT=200' "$work/hints-before"
		DISPLAY=$display xdotool set_window --name 'Ignore Hints' "$rule_win"
		sleep 0.2
		# It floated, as a fixed window, before the title matched: tile it now.
		DISPLAY=$display xdotool key Super+f
	fi
	DISPLAY=$display xdotool key Super+t
	sleep 0.2
	DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" >"$work/hints-geometry"
	if [ -z "$hints_override" ]; then
		if grep -qx 'WIDTH=300' "$work/hints-geometry" || grep -qx 'HEIGHT=200' "$work/hints-geometry"; then
			printf 'ignoresizehints (%s) kept the fixed size:\n' "$hints_case" >&2
			cat "$work/hints-geometry" >&2
			exit 1
		fi
	else
		grep -qx 'WIDTH=300' "$work/hints-geometry"
		grep -qx 'HEIGHT=200' "$work/hints-geometry"
	fi
	wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
	stop_rule_client
done

# fakefullscreen=1 is borderless windowed fullscreen: the monitor, with no
# _NET_WM_STATE_FULLSCREEN, held against the client's own resize, move and
# fullscreen requests; Super+Shift+Y restores the window.
for windowed_case in startup late both ignore-hints zero omitted invalid; do
	case $windowed_case in
	late) windowed_fields='title="DC Universe Online [DCUOT.", fakefullscreen=1' ;;
	ignore-hints) windowed_fields='fakefullscreen=1, ignoresizehints=1' ;;
	both) windowed_fields='fullscreen=1, fakefullscreen=1' ;;
	*) windowed_fields='fakefullscreen=1' ;;
	esac
	case $windowed_case in
	zero) windowed_override='fakefullscreen=0' ;;
	omitted) windowed_override='noswallow=1' ;;
	invalid) windowed_override='fakefullscreen="1"' ;;
	*) windowed_override= ;;
	esac
	set_client_rules "$windowed_fields" "$windowed_override"
	start_rule_client fixed
	wait_for_active_window "$rule_win"
	if [ "$windowed_case" = late ]; then
		DISPLAY=$display xdotool set_window --name 'DC Universe Online' "$rule_win"
		sleep 0.2
		wait_for_fullscreen_monitors ''
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		DISPLAY=$display xdotool set_window --name 'DC Universe Online [DCUOT.619986]' "$rule_win"
	fi
	if [ -z "$windowed_override" ]; then
		wait_for_fullscreen_monitors 0
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		assert_geometry "$rule_win" 0 0 1024 768
		[ "$(DISPLAY=$display "$work/xclient" border "$rule_win")" = border_width=0 ]
		wait_for_window_above "$rule_win" "$panel_win"
		DISPLAY=$display xdotool windowsize "$rule_win" 640 480
		DISPLAY=$display xdotool windowmove "$rule_win" 100 120
		sleep 0.2
		assert_geometry "$rule_win" 0 0 1024 768
		DISPLAY=$display "$work/xclient" state "$rule_win" 1 _NET_WM_STATE_FULLSCREEN
		DISPLAY=$display "$work/xclient" state "$rule_win" 0 _NET_WM_STATE_FULLSCREEN
		sleep 0.2
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		wait_for_fullscreen_monitors 0
		DISPLAY=$display xdotool key super+2
		wait_for_current_desktop 1
		wait_for_fullscreen_monitors ''
		DISPLAY=$display xdotool key super+1
		wait_for_current_desktop 0
		wait_for_fullscreen_monitors 0
		DISPLAY=$display xdotool key Super+Shift+y
		wait_for_fullscreen_monitors ''
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
		if [ "$windowed_case" != ignore-hints ]; then
			DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" >"$work/windowed-restored"
			grep -qx 'WIDTH=300' "$work/windowed-restored"
			grep -qx 'HEIGHT=200' "$work/windowed-restored"
		fi
		# Once applied, a rule does not come back on a later title change.
		DISPLAY=$display xdotool set_window --name 'DC Universe Online [DCUOT.620000]' "$rule_win"
		sleep 0.2
	fi
	wait_for_fullscreen_monitors ''
	wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
	stop_rule_client
done

# A title published after the window maps (Wine does this) applies
# fullscreen=1 once; the user's exit stays, even when the title leaves the
# match and comes back.
for late_override in '' 'fullscreen=0' 'noswallow=1'; do
	set_client_rules 'title="DC Universe Online [DCUOT.", fullscreen=1' "$late_override"
	start_rule_client ''
	wait_for_active_window "$rule_win"
	DISPLAY=$display xdotool set_window --name 'DC Universe Online' "$rule_win"
	sleep 0.2
	wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
	DISPLAY=$display xdotool set_window --name 'DC Universe Online [DCUOT.619986]' "$rule_win"
	if [ -z "$late_override" ]; then
		wait_for_window_state "$rule_win" _NET_WM_STATE_FULLSCREEN
		wait_for_fullscreen_monitors 0
		assert_geometry "$rule_win" 0 0 1024 768
		wait_for_window_above "$rule_win" "$panel_win"
		DISPLAY=$display "$work/xclient" state "$rule_win" 0 _NET_WM_STATE_FULLSCREEN
		wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
	fi
	DISPLAY=$display xdotool set_window --name 'DC Universe Online' "$rule_win"
	sleep 0.2
	DISPLAY=$display xdotool set_window --name 'DC Universe Online [DCUOT.620000]' "$rule_win"
	sleep 0.2
	wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
	wait_for_fullscreen_monitors ''
	stop_rule_client
done

# Real fullscreen over fake mode (#533): a window in fake fullscreen
# (Super+Shift+Y) that a late title rule makes really fullscreen covers the
# monitor. (a) Super+K does not move focus out of it, as in every mode that
# covers the monitor (before, this one let it). (b) Its own repeated request
# changes nothing (before, it dropped to fake but kept the monitor's size and
# lost the tile it came from), so Super+Shift+Y twice brings it back to its
# tile.
set_client_rules 'title="DC Universe Online [DCUOT.", fullscreen=1'
: >"$work/rof-other-id"
DISPLAY=$display "$work/xclient" >"$work/rof-other-id" 2>"$work/rof-other.log" &
rof_other_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/rof-other-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
start_rule_client ''
wait_for_active_window "$rule_win"
DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" | grep -E '^(WIDTH|HEIGHT|X|Y)=' >"$work/rof-tile"
DISPLAY=$display xdotool key Super+Shift+y
wait_for_window_state "$rule_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display xdotool set_window --name 'DC Universe Online [DCUOT.619986]' "$rule_win"
wait_for_fullscreen_monitors 0
assert_geometry "$rule_win" 0 0 1024 768
DISPLAY=$display xdotool key Super+k
sleep 0.3
wait_for_active_window "$rule_win"
DISPLAY=$display "$work/xclient" state "$rule_win" 1 _NET_WM_STATE_FULLSCREEN
sleep 0.3
wait_for_fullscreen_monitors 0
assert_geometry "$rule_win" 0 0 1024 768
DISPLAY=$display xdotool key Super+Shift+y
wait_for_fullscreen_monitors ''
wait_for_window_state "$rule_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display xdotool key Super+Shift+y
wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
sleep 0.2
DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" | grep -E '^(WIDTH|HEIGHT|X|Y)=' >"$work/rof-after"
cmp -s "$work/rof-tile" "$work/rof-after" || {
	printf 'real fullscreen over fake mode did not come back to its tile:\n' >&2
	cat "$work/rof-tile" "$work/rof-after" >&2
	exit 1
}
stop_rule_client
kill "$rof_other_pid"
wait "$rof_other_pid" 2>/dev/null || true
cp "$work/rules-backup" "$rules_file"
reload_rules

# A tiled window leaving fullscreen goes back into the tiling (#533): the
# monitor was arranged without it while it was fullscreen (here by a tag
# switch), so it is arranged again, and the two do not overlap.
: >"$work/tile-other-id"
DISPLAY=$display "$work/xclient" >"$work/tile-other-id" 2>"$work/tile-other.log" &
tile_other_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/tile-other-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
tile_other_win=$(cat "$work/tile-other-id")
start_rule_client ''
wait_for_active_window "$rule_win"
sleep 0.2
DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" | grep -E '^(X|Y|WIDTH|HEIGHT)=' >"$work/tile-a"
DISPLAY=$display xdotool getwindowgeometry --shell "$tile_other_win" | grep -E '^(X|Y|WIDTH|HEIGHT)=' >"$work/tile-b"
DISPLAY=$display "$work/xclient" state "$rule_win" 1 _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0
DISPLAY=$display xdotool key super+2
wait_for_current_desktop 1
DISPLAY=$display xdotool key super+1
wait_for_current_desktop 0
DISPLAY=$display "$work/xclient" state "$rule_win" 0 _NET_WM_STATE_FULLSCREEN
wait_for_window_state_absent "$rule_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors ''
sleep 0.3
DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" | grep -E '^(X|Y|WIDTH|HEIGHT)=' >"$work/tile-a-after"
DISPLAY=$display xdotool getwindowgeometry --shell "$tile_other_win" | grep -E '^(X|Y|WIDTH|HEIGHT)=' >"$work/tile-b-after"
if ! cmp -s "$work/tile-a" "$work/tile-a-after" || ! cmp -s "$work/tile-b" "$work/tile-b-after"; then
	printf 'the tiling was not restored after fullscreen (before, then after):\n' >&2
	cat "$work/tile-a" "$work/tile-b" "$work/tile-a-after" "$work/tile-b-after" >&2
	exit 1
fi
stop_rule_client
kill "$tile_other_pid"
wait "$tile_other_pid" 2>/dev/null || true

# A fullscreen rule for a window opened on a hidden tag: fullscreen there,
# shown when its tag is.
set_client_rules 'fullscreen=1, tags=2'
start_rule_client ''
wait_for_window_state "$rule_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors ''
DISPLAY=$display xdotool getwindowgeometry --shell "$rule_win" | grep -q '^X=-'
DISPLAY=$display xdotool key super+2
wait_for_current_desktop 1
wait_for_fullscreen_monitors 0
assert_geometry "$rule_win" 0 0 1024 768
stop_rule_client
DISPLAY=$display xdotool key super+1
wait_for_current_desktop 0

# --- #497: alwaysontop rules for unmanaged overlays ------------------------
# Over a real fullscreen window: the shipped WFHelper rule raises the overlay
# above it, without moving the overlay or taking focus; an overlay no rule
# names stays below; a title change, a later rule and the rule's removal take
# the raise away, and putting the rule back restores it.
cp "$work/rules-backup" "$rules_file"
reload_rules
start_rule_client ''
fullscreen_win=$rule_win
wait_for_active_window "$fullscreen_win"
DISPLAY=$display "$work/xclient" fullscreen "$fullscreen_win"
wait_for_window_state "$fullscreen_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0
DISPLAY=$display "$work/xclient" rewards-overlay >"$work/overlay-window-id" 2>"$work/overlay-client.log" &
popup_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/overlay-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
overlay_win=$(cat "$work/overlay-window-id")
[ -n "$overlay_win" ]
[ "$(DISPLAY=$display "$work/xclient" attributes "$overlay_win")" = "override_redirect=1" ]
wait_for_window_above "$overlay_win" "$fullscreen_win"
wait_for_input_focus "$fullscreen_win"
assert_geometry "$overlay_win" 20 20 320 180
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$overlay_win" "$fullscreen_win"
wait_for_input_focus "$fullscreen_win"
# An overlay no rule names stays below real fullscreen.
DISPLAY=$display "$work/xclient" override >"$work/plain-overlay-id" 2>"$work/plain-overlay.log" &
plain_overlay_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/plain-overlay-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
plain_overlay_win=$(cat "$work/plain-overlay-id")
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_win" "$plain_overlay_win"
wait_for_window_above "$overlay_win" "$fullscreen_win"
kill "$plain_overlay_pid"
wait "$plain_overlay_pid" 2>/dev/null || true
plain_overlay_pid=
# Its identity changes: a title the rule does not match drops the raise.
DISPLAY=$display xdotool set_window --name 'WFHelper Settings' "$overlay_win"
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_win" "$overlay_win"
DISPLAY=$display xdotool set_window --name 'WFHelper Relic Rewards' "$overlay_win"
wait_for_window_above "$overlay_win" "$fullscreen_win"
# The last matching rule wins, and one without alwaysontop sets it to 0.
sed -i '/^]/i\  { class="wfhelper", noswallow=1 },' "$rules_file"
reload_rules
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_win" "$overlay_win"
# Back to the shipped rules: the raise comes back on reload.
cp "$work/rules-backup" "$rules_file"
reload_rules
wait_for_window_above "$overlay_win" "$fullscreen_win"
# The rule removed: the overlay is ordinary again.
sed -i '/WFHelper Relic Rewards/d' "$rules_file"
reload_rules
DISPLAY=$display xdotool key Super+t
wait_for_window_above "$fullscreen_win" "$overlay_win"
wait_for_input_focus "$fullscreen_win"
assert_geometry "$overlay_win" 20 20 320 180
kill "$popup_client_pid"
wait "$popup_client_pid" 2>/dev/null || true
popup_client_pid=
stop_rule_client
wait_for_fullscreen_monitors ''
cp "$work/rules-backup" "$rules_file"
reload_rules

kill "$panel_pid"
wait "$panel_pid" 2>/dev/null || true
panel_pid=

DISPLAY=$display "$work/xclient" initial-many-states >"$work/many-state-window-id" 2>"$work/many-state-client.log" &
many_state_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/many-state-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
many_state_win=$(cat "$work/many-state-window-id")
[ -n "$many_state_win" ]
wait_for_window_state "$many_state_win" _NET_WM_STATE_ABOVE
wait_for_window_state "$many_state_win" _NET_WM_STATE_STAYS_ON_TOP
DISPLAY=$display "$work/xclient" state "$many_state_win" 0 _NET_WM_STATE_ABOVE
sleep 0.2
wait_for_window_state "$many_state_win" _NET_WM_STATE_ABOVE
wait_for_window_state "$many_state_win" _NET_WM_STATE_STAYS_ON_TOP
kill "$many_state_client_pid"
wait "$many_state_client_pid" 2>/dev/null || true
many_state_client_pid=

DISPLAY=$display "$work/xclient" fullscreen "$above_win"
wait_for_window_state "$above_win" _NET_WM_STATE_FULLSCREEN
wait_for_window_state "$above_win" _NET_WM_STATE_STAYS_ON_TOP
DISPLAY=$display "$work/xclient" state "$above_win" 0 _NET_WM_STATE_FULLSCREEN
wait_for_window_state_absent "$above_win" _NET_WM_STATE_FULLSCREEN
wait_for_window_state "$above_win" _NET_WM_STATE_STAYS_ON_TOP

kill "$second_above_client_pid"
wait "$second_above_client_pid" 2>/dev/null || true
second_above_client_pid=
kill "$stack_client_pid"
wait "$stack_client_pid" 2>/dev/null || true
stack_client_pid=
kill "$above_client_pid"
wait "$above_client_pid" 2>/dev/null || true
above_client_pid=

DISPLAY=$display "$work/xclient" override >"$work/restore-stack-window-id" 2>"$work/restore-stack-client.log" &
stack_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ ! -s "$work/restore-stack-window-id" ]; do
	i=$((i + 1))
	sleep 0.05
done
stack_win=$(cat "$work/restore-stack-window-id")
[ -n "$stack_win" ]

# A swallowed window keeps its own identity for the rules (#477 review): a
# late title rule naming the child's instance applies to it, and once the
# child is gone the terminal is matched as itself again.
cp "$work/rules-backup" "$rules_file"
sed -i '/^rules = \[/a\  { instance="dwm-xvfb-swallowed", title="Late Child Title", fullscreen=1 },' "$rules_file"
reload_rules
: >"$work/swallow-window-ids"
DISPLAY=$display "$work/xclient" swallow-terminal >"$work/swallow-window-ids" 2>"$work/swallow-client.log" &
swallow_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ "$(wc -l <"$work/swallow-window-ids")" -lt 2 ]; do
	i=$((i + 1))
	sleep 0.05
done
terminal_win=$(sed -n '1p' "$work/swallow-window-ids")
swallowed_win=$(sed -n '2p' "$work/swallow-window-ids")
[ -n "$terminal_win" ]
[ -n "$swallowed_win" ]
wait_for_active_window "$swallowed_win"
DISPLAY=$display xdotool set_window --name 'Late Child Title' "$swallowed_win"
wait_for_window_state "$swallowed_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display "$work/xclient" state "$swallowed_win" 0 _NET_WM_STATE_FULLSCREEN
wait_for_window_state_absent "$swallowed_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display xdotool windowraise "$stack_win"
DISPLAY=$display xdotool key Super+t
wait_for_top_window "$swallowed_win"

DISPLAY=$display xdotool windowkill "$swallowed_win"
wait_for_client_window "$terminal_win"
DISPLAY=$display xdotool set_window --name 'Late Child Title' "$terminal_win"
sleep 0.3
wait_for_window_state_absent "$terminal_win" _NET_WM_STATE_FULLSCREEN
cp "$work/rules-backup" "$rules_file"
reload_rules
DISPLAY=$display xdotool windowraise "$stack_win"
DISPLAY=$display xdotool key Super+t
wait_for_top_window "$stack_win"

kill "$swallow_client_pid"
wait "$swallow_client_pid" 2>/dev/null || true
swallow_client_pid=

# A swallowed window has its own fullscreen mode, and the terminal keeps its
# own (#533). The terminal in fake fullscreen (Super+Shift+Y) swallows a
# window: the window does not inherit the fake mode, so its own request
# covers the monitor (before, the request was taken as fake and it stayed
# in the tile); once it closes, the terminal is back in its own fake mode
# (before, unswallowing turned the terminal's fake mode off).
rm -f "$work/swallow-child-go"
: >"$work/swallow-window-ids"
DISPLAY=$display DWM_XVFB_CHILD_GO="$work/swallow-child-go" "$work/xclient" swallow-terminal-late \
	>"$work/swallow-window-ids" 2>"$work/swallow-client.log" &
swallow_client_pid=$!
i=0
while [ "$i" -lt 100 ] && [ "$(wc -l <"$work/swallow-window-ids")" -lt 1 ]; do
	i=$((i + 1))
	sleep 0.05
done
terminal_win=$(sed -n '1p' "$work/swallow-window-ids")
[ -n "$terminal_win" ]
wait_for_active_window "$terminal_win"
DISPLAY=$display xdotool key Super+Shift+y
wait_for_window_state "$terminal_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display xdotool getwindowgeometry --shell "$terminal_win" >"$work/terminal-geometry"
: >"$work/swallow-child-go"
i=0
while [ "$i" -lt 100 ] && [ "$(wc -l <"$work/swallow-window-ids")" -lt 2 ]; do
	i=$((i + 1))
	sleep 0.05
done
swallowed_win=$(sed -n '2p' "$work/swallow-window-ids")
[ -n "$swallowed_win" ]
wait_for_active_window "$swallowed_win"
DISPLAY=$display "$work/xclient" state "$swallowed_win" 1 _NET_WM_STATE_FULLSCREEN
wait_for_window_state "$swallowed_win" _NET_WM_STATE_FULLSCREEN
wait_for_fullscreen_monitors 0
assert_geometry "$swallowed_win" 0 0 1024 768
DISPLAY=$display xdotool windowkill "$swallowed_win"
wait_for_client_window "$terminal_win"
wait_for_fullscreen_monitors ''
sleep 0.3
wait_for_window_state "$terminal_win" _NET_WM_STATE_FULLSCREEN
DISPLAY=$display xdotool getwindowgeometry --shell "$terminal_win" >"$work/terminal-geometry-after"
grep -E '^(WIDTH|HEIGHT)=' "$work/terminal-geometry" >"$work/terminal-size"
grep -E '^(WIDTH|HEIGHT)=' "$work/terminal-geometry-after" >"$work/terminal-size-after"
cmp -s "$work/terminal-size" "$work/terminal-size-after" || {
	printf 'the terminal did not get its tile back after the swallowed window closed:\n' >&2
	cat "$work/terminal-geometry" "$work/terminal-geometry-after" >&2
	exit 1
}
kill "$swallow_client_pid"
wait "$swallow_client_pid" 2>/dev/null || true
swallow_client_pid=
kill "$stack_client_pid"
wait "$stack_client_pid" 2>/dev/null || true
stack_client_pid=

mkdir -p "$home/.local/share/checkout/scripts"
cat >"$home/.local/share/checkout/scripts/autostop.sh" <<EOF
#!/bin/sh
sleep 0.2
: >"$work/autostop.called"
EOF
chmod +x "$home/.local/share/checkout/scripts/autostop.sh"
cp "$repo/config/hotkeys.toml" "$home/.config/lyona/hotkeys.toml"
kill -USR1 "$dwm_pid"
sleep 0.2
# The direct quit (Sync Sprint 16 R16-24 moved it off Super+Shift+Q, which now
# asks first in the power menu).
DISPLAY=$display xdotool key Super+Ctrl+Shift+q
i=0
while [ "$i" -lt 100 ] && kill -0 "$dwm_pid" 2>/dev/null; do
	i=$((i + 1))
	sleep 0.05
done
if kill -0 "$dwm_pid" 2>/dev/null; then
	printf '%s\n' 'Super+Ctrl+Shift+Q did not exit dwm' >&2
	exit 1
fi
wait "$dwm_pid"
dwm_pid=
if [ ! -f "$work/autostop.called" ]; then
	printf '%s\n' 'dwm exited before the session-stop hook completed' >&2
	exit 1
fi

printf '%s\n' "Xvfb runtime smoke: PASS"
