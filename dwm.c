/* See LICENSE file for copyright and license details.
 *
 * dynamic window manager is designed like any other X client as well. It is
 * driven through handling X events. In contrast to other X clients, a window
 * manager selects for SubstructureRedirectMask on the root window, to receive
 * events about window (dis-)appearance. Only one X connection at a time is
 * allowed to select for this event mask.
 *
 * The event handlers of dwm are organized in an array which is accessed
 * whenever a new event has been fetched. This allows event dispatching
 * in O(1) time.
 *
 * Each child of the root window is called a client, except windows which have
 * set the override_redirect flag. Clients are organized in a linked client
 * list on each monitor, the focus history is remembered through a stack list
 * on each monitor. Each client contains a bit array to indicate the tags of a
 * client.
 *
 * Keys, buttons and window rules are loaded at run time from TOML files by
 * config.c (rtconfig.h); config.h holds the compile-time settings.
 *
 * To understand everything else, start reading main().
 */
#include <errno.h>
#include <fcntl.h>
#include <locale.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <limits.h>
#include <stdint.h>
#include <spawn.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/select.h>
#include <X11/cursorfont.h>
#include <X11/keysym.h>
#include <X11/XF86keysym.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xproto.h>
#include <X11/Xresource.h>
#include <X11/Xutil.h>
#include <X11/XKBlib.h>
#ifdef XINERAMA
#include <X11/extensions/Xinerama.h>
#endif
#include <X11/Xft/Xft.h>
#include <X11/Xlib-xcb.h>
#include <xcb/res.h>
#ifdef __OpenBSD__
#include <sys/sysctl.h>
#include <kvm.h>
#endif

#include "drw.h"
#include "util.h"
#include "rtconfig.h"
#include "fullscreen.h"

#define BUTTONMASK              (ButtonPressMask|ButtonReleaseMask)
#define CLEANMASK(mask)         (mask & ~(numlockmask|LockMask) & (ShiftMask|ControlMask|Mod1Mask|Mod2Mask|Mod3Mask|Mod4Mask|Mod5Mask))
#define INTERSECT(x,y,w,h,m)    (MAX(0, MIN((x)+(w),(m)->mx+(m)->mw) - MAX((x),(m)->mx)) \
                               * MAX(0, MIN((y)+(h),(m)->my+(m)->mh) - MAX((y),(m)->my)))
#define INTERSECTC(x,y,w,h,z)   (MAX(0, MIN((x)+(w),(z)->x+(z)->w) - MAX((x),(z)->x)) \
                               * MAX(0, MIN((y)+(h),(z)->y+(z)->h) - MAX((y),(z)->y)))
#define ISVISIBLE(C)            ((C->tags & C->mon->tagset[C->mon->seltags]))
#define MOUSEMASK               (BUTTONMASK|PointerMotionMask)
#define WIDTH(X)                ((X)->w + 2 * (X)->bw)
#define HEIGHT(X)               ((X)->h + 2 * (X)->bw)
#define TAGMASK                 ((1 << LENGTH(tags)) - 1)
#define TAGSLENGTH              (LENGTH(tags))
#define TEXTW(X)                (drw_fontset_getwidth(drw, (X)) + lrpad)
#define NET_WM_STATE_MAX        64

enum { CurResizeBR, CurResizeBL, CurResizeTR, CurResizeTL, CurNormal, CurResize, CurMove, CurLast };
enum { SchemeNorm, SchemeSel };
enum { NetSupported, NetWMName, NetWMPid, NetWMState, NetWMCheck,
       NetWMFullscreen, NetWMAbove, NetWMStaysOnTop, NetActiveWindow, NetWMWindowType, NetWMIcon,
       NetWMWindowTypeDialog, NetWMWindowTypeDock, NetWMWindowTypeTooltip, NetWMWindowTypeNotification,
       NetWMWindowTypeMenu, NetWMWindowTypePopupMenu, NetWMWindowTypeDropdownMenu,
       NetWMWindowTypeCombo, NetWMWindowTypeDnd,
       NetClientList, NetDesktopNames, NetDesktopViewport, NetNumberOfDesktops, NetCurrentDesktop,
       NetWMDesktop, NetDwmMonitorDesktops, NetDwmMonitorTagMasks, NetDwmSelectedMonitor, NetDwmMonitorWindows, NetDwmLayout, NetDwmSetLayout, NetDwmLayoutSettings,
       NetDwmKeyboardGroup, NetDwmKeyboardSymbols, NetDwmSetKeyboardGroup,
       NetCloseWindow, NetWMStrut, NetWMStrutPartial, NetLast };
enum { WMProtocols, WMDelete, WMState, WMTakeFocus, WMLast };
typedef struct Client Client;
typedef struct OverrideWindow OverrideWindow;
/* What belongs to one X window, not to the place it has (#533). Swallowing
 * gives the terminal's client another window to show: the two swap this as
 * one value, and unswallow() puts the terminal's back, so c->cw.class is the
 * class of the window shown and a field cannot be left behind in a swap. */
typedef struct {
	Window win;
	char class[256];
	char instance[256];
	int ewmhabove;
	int ignoresizehints;
	/* #477: a rule's fullscreen is applied once, at open or when a late title
	 * matches, never again over the user's own toggles. */
	int rulefullscreenapplied;
	int fsmode; /* FsNone...: fullscreen.h; changed only by setfullscreenmode() */
	unsigned int icw, ich;
	Picture icon;
} ClientWindow;
struct Client {
	char name[256];
	ClientWindow cw;
	float mina, maxa;
	float cfact;
	int x, y, w, h;
	int oldx, oldy, oldw, oldh;
	int basew, baseh, incw, inch, maxw, maxh, minw, minh;
	int bw, oldbw;
	unsigned int tags;
	unsigned int publishedtags; /* tags last published for publishedwin */
	Window publishedwin; /* None until setclientdesktop first publishes */
	int isfixed, isfloating, isurgent, neverfocus, isterminal, noswallow, alwaysontop;
	int behind; /* #643: how far a full-size shell window has stepped back */
	int issteam;
	/* Where a fullscreen that covers the monitor goes back to (#533): kept on
	 * entering it, not read from oldx..oldh, which every resize and the
	 * client's own configure requests overwrite. */
	struct { int x, y, w, h, bw, isfloating; } fsrestore;
	// int beingmoved; /* disabled: written by placemouse(), never read */
	/* #496: the title strip above a floating window, when they are on. */
	Window titlewin;
	Window titlefor; /* the window _DWM_TITLEBAR_FOR names, which swallowing changes */
	int titlemapped;
	pid_t pid;
	Client *next;
	Client *snext;
	Client *swallowing;
	Monitor *mon;
};

struct OverrideWindow {
	Window win;
	int raise;
	int alwaysontop; /* #497: a rule raises it above real fullscreen */
	OverrideWindow *next;
};

typedef struct Pertag Pertag;
struct Monitor {
	char ltsymbol[16];
	float mfact;
	int nmaster;
	int gap; /* tile gap in pixels, for the current tag (#479) */
	int layoutindex; /* logical index layout.toml was last applied for, -1 none (#479) */
	int num;
	int by, bh;
	int tx, tw;
	int mx, my, mw, mh;
	int wx, wy, ww, wh;
	unsigned int seltags;
	unsigned int sellt;
	unsigned int tagset[2];
	unsigned int tagmask;   /* cached getmontagmask(num) */
	int tagmaskvalid;
	int showbar;
	int topbar;
	Client *clients;
	Client *sel;
	Client *stack;
	Monitor *next;
	Window barwin;
	Window traywin;
	const Layout *lt[2];
	Pertag *pertag;
};

static int applyrules(Client *c);
static int applytitlerules(Client *c);
static void applyfullscreenrule(Client *c, int mode);
static void refreshoverriderules(void);
static void titlebarclamp(Client *c, Monitor *m, int *y, int *h);
static int applysizehints(Client *c, int *x, int *y, int *w, int *h, int interact);
static void arrange(Monitor *m);
static void arrangemon(Monitor *m);
static void attach(Client *c);
static void attachbottom(Client *c);
static void attachstack(Client *c);
static void configure(Client *c);
static Monitor *createmon(void);
static void detach(Client *c);
static void detachstack(Client *c);
static Monitor *dirtomon(int dir);
// static void drawbar(Monitor *m);
// static void drawbars(void);
static void focus(Client *c);
static void focusfirsttagged(unsigned int tags);
static int focusfullscreenforoverride(Window win);
static void focusmon(const Arg *arg);
static void focusstack(const Arg *arg);
static pid_t getparentprocess(pid_t p);
static int getrootptr(int *x, int *y);
static int pointeronbar(void);
static int atomlistcontains(const Atom *atoms, unsigned long nitems, Atom atom);
static unsigned long getatomproplist(Client *c, Atom prop, Atom *atoms, unsigned long maxitems, int *truncated);
static unsigned long getwinatomproplist(Window win, Atom prop, Atom *atoms, unsigned long maxitems, int *truncated);
static long getstate(Window w);
static int gettextprop(Window w, Atom atom, char *text, unsigned int size);
static void grabbuttons(Client *c, int focused);
static void grabkeys(void);
static void incnmaster(const Arg *arg);
static int hasbarstrut(Window win);
static int isaltbar(Window win, XWindowAttributes *wa);
static int isdock(Window win);
static void leavedock(Window win);
static int istransientforbar(Window win);
static int isdescprocess(pid_t p, pid_t c);
static void closeclient(Client *c);
static void killclient(const Arg *arg);
static void manage(Window w, XWindowAttributes *wa);
static void mapnotify(XEvent *e);
static void monocle(Monitor *m);
static void movemouse(const Arg *arg);
static void movestack(const Arg *arg);
static void moveorplace(const Arg *arg);
static Client *nexttiled(Client *c);
static int noborder(Client *c);
static void placemouse(const Arg *arg);
static void pop(Client *c);
static void quit(const Arg *arg);
static Client *recttoclient(int x, int y, int w, int h);
static Monitor *recttomon(int x, int y, int w, int h);
static void resize(Client *c, int x, int y, int w, int h, int interact);
static void resizeclient(Client *c, int x, int y, int w, int h);
static void resizemouse(const Arg *arg);
static int resizetiledmouse(const Arg *arg);
static int isvisiblefullscreen(Client *c);
static int monitorhasfullscreen(Monitor *m);
static void raisefullscreenclients(Client *c);
static void raisealwaysontopclients(Client *c);
static int iscover(Client *c);
static int isontop(Client *c);
static Client *frontcover(Monitor *m);
static int stepcovers(Client *c);
static void lowercovers(Client *c);
static void raisefloatingclients(Client *c);
static void raiseselectedclient(Monitor *m);
static int restackraisesselected(Monitor *m);
static void restackprioritywindows(void);
static void restack(Monitor *m);
static unsigned int scaledpx(unsigned int value);
static void updatefonts(void);
static void updatedpi(int force);
static int sendevent(Client *c, Atom proto);
static void sendmon(Client *c, Monitor *m);
static void setclientstate(Client *c, long state);
static void setatomprop(Client *c, Atom prop, Atom atom, int enabled);
static void setfocus(Client *c);
static void fullscreenevent(Client *c, int event);
static void setfullscreenmode(Client *c, int to, int ewmh);
static void fullscreen(const Arg *arg);
static void setlayout(const Arg *arg);
static void setlayoutshrink(const Arg *arg, int shrink);
static void setfloating(Client *c, int shrink);
static void shrinkfloating(Client *c);
static void setcfact(const Arg *arg);
static void setmfact(const Arg *arg);
static void seturgent(Client *c, int urg);
static void showhide(Client *c);
static void spawn(const Arg *arg);
static int swallow(Client *p, Client *c);
static Client *swallowingclient(Window w);
static void tag(const Arg *arg);
static void tagmon(const Arg *arg);
static Client *termforwin(const Client *c);
static void tile(Monitor *m);
static void togglebar(const Arg *arg);
static void togglefakefullscreen(const Arg *arg);
static void togglefloating(const Arg *arg);
static void toggletag(const Arg *arg);
static void toggleview(const Arg *arg);
static void trackoverridewindow(Window win);
static void unfocus(Client *c, int setfocus);
static void unmanage(Client *c, int destroyed);
static void untrackoverridewindow(Window win);
static void focusoverridewindow(Window win);
static int baracceptsfocus(Window win);
static int focusbar(Window win);
static void releasebar(void);
static Monitor *wintobar(Window win);
static int focusinside(Window win);
static Window focusedpopup(void);
static void activateclient(Client *c);
static void updatemonitorwindows(void);
static void unswallow(Client *c);
static int updatealtbar(Monitor *m, Window win, XWindowAttributes *wa);
static void updatebarpos(Monitor *m);
// static void updatebars(void);
static void updateclass(Client *c);
static void updateclientlist(void);
static void updatefullscreenmonitors(void);
static int updategeom(void);
static void updateoverridewindow(Window win);
static void updatenumlockmask(void);
static void updatesizehints(Client *c);
static void updatestatus(void);
static void updatetitle(Client *c);
static void updatewindowtype(Client *c);
static void updatewmhints(Client *c);
static void view(const Arg *arg);
static pid_t winpid(Window w);
static Client *wintoclient(Window w);
static Monitor *wintomon(Window w);
static int wmclasscontains(Window win, const char *class, const char *name);
static void zoom(const Arg *arg);

static void buttonpress(XEvent *e);
static void checkotherwm(void);
static void cleanup(void);
static void cleanupmon(Monitor *mon);
static void clientmessage(XEvent *e);
static void configurenotify(XEvent *e);
static void configurerequest(XEvent *e);
static void destroynotify(XEvent *e);
static void enternotify(XEvent *e);
static void expose(XEvent *e);
static void focusin(XEvent *e);
static void keypress(XEvent *e);
static void mappingnotify(XEvent *e);
static void maprequest(XEvent *e);
static void motionnotify(XEvent *e);
static void propertynotify(XEvent *e);
static void run(void);
static pid_t runautoscript(const char *script);
static void runautostart(void);
static void runautostop(void);
static void scan(void);
static void sigchld(int unused);
static void sigusr2_handler(int sig);
static void sig_wake_drain(void);
static void sig_wake_setup(void);
static void setup(void);
static void unmapnotify(XEvent *e);
static void refocusreverted(void);

static void ewmh_clear_active_window(void);
static void ewmh_clear_client_list(void);
static void ewmh_replace_root_cardinal(Atom prop, const long *data, int n);
static void ewmh_replace_window_cardinal(Window win, Atom prop, const long *data, int n);
static void ewmh_set_active_window(Window win);
static void ewmh_set_desktop_names(void);
static Atom getatomprop(Client *c, Atom prop);
static Atom getwinatomprop(Window win, Atom prop);
static void setclientdesktop(Client *c);
static void setcurrentdesktop(void);
static void setdesktopnames(void);
static void setnumdesktops(void);
static void setviewport(void);
static void updatecurrentdesktop(void);
static void updateselectedmonitor(void);
static void updatelayoutprop(void);
static void applylayoutrequest(void);
static void applysavedlayouts(int force);
static unsigned int savedlayoutvalues(const LayoutSetting *set, int n, int index, unsigned int tag,
		float *mf, int *nm, int *gap);
static void updatelayoutsettingsprop(void);
static void setupxkb(void);
static void updatekeyboard(int reread);
static void xkbnotify(XEvent *e);
static void applykeyboardrequest(void);
static int titleheight(Client *c);
static Client *wintotitleclient(Window win);
static void updatetitlebar(Client *c);
static void updatetitlebars(void);
static void restacktitlebars(void);
static void destroytitlebar(Client *c);
static int tilegap(Monitor *m, unsigned int n);

static void managealtbar(Window win, XWindowAttributes *wa);
static void strutchanged(Window win);
static void managetray(Window win, XWindowAttributes *wa);
static void scanaltbars(void);
static void scantray(void);
static void unmanagealtbar(Window w);
static void unmanagetray(Window w);

static int xerror(Display *dpy, XErrorEvent *ee);
static int xerrordummy(Display *dpy, XErrorEvent *ee);
static int xerrorstart(Display *dpy, XErrorEvent *ee);

static int session_script(char *out, size_t size, const char *name);
static void applyconfigtheme(const ConfigTheme *theme);
static void reload_config(int applytheme);

static const char autostartsh[] = "autostart.sh";
static const char autostopsh[] = "autostop.sh";
static const char broken[] = "broken";
static char stext[256];
static int statusw;
static int screen;
static int sw, sh;
static int bh;
static int lrpad;
static int (*xerrorxlib)(Display *, XErrorEvent *);
static unsigned int numlockmask = 0;
static void (*handler[LASTEvent]) (XEvent *) = {
	[ButtonPress] = buttonpress,
	[ClientMessage] = clientmessage,
	[ConfigureRequest] = configurerequest,
	[ConfigureNotify] = configurenotify,
	[DestroyNotify] = destroynotify,
	[EnterNotify] = enternotify,
	[Expose] = expose,
	[FocusIn] = focusin,
	[KeyPress] = keypress,
	[MappingNotify] = mappingnotify,
	[MapNotify] = mapnotify,
	[MapRequest] = maprequest,
	[MotionNotify] = motionnotify,
	[PropertyNotify] = propertynotify,
	[UnmapNotify] = unmapnotify
};
static Atom kdewindowtypeoverride, wmatom[WMLast], netatom[NetLast];
/* XKB's event type, -1 when the server has no XKB (#470), and the keymap's
 * group count, which a switch request wraps and clamps by. */
static int xkbeventtype = -1;
static int keyboardgroups = 1;
/* Floating-window title strips (#496), from themes.toml: off by default, and
 * the tags they apply on. */
static int titlebarsenabled;
static unsigned int titlebartags = ~0u;
static Atom titlebarforatom;
static volatile sig_atomic_t running = 1;
static Cur *cursor[CurLast];
static Clr **scheme;
static Display *dpy;
static Drw *drw;
static Monitor *mons, *selmon;
static OverrideWindow *overridewindows;
static Window root, wmcheckwin;
static xcb_connection_t *xcon;
static Window *clientlistcache;
/* The override-redirect window given the keyboard on its own request; the
 * selected client gets it back when that window goes. */
static Window overridefocus;
/* The panel given the keyboard on its own request (#534): Ctrl+Alt+Tab, to
 * move between its pills. It gets the keyboard back when a popup it opened
 * closes, until a client takes it or the panel lets it go. */
static Window barfocus;
/* Cleared while a click on the panel switches tags (activateclient() and
 * _NET_CURRENT_DESKTOP), so view() leaves the pointer on the panel. */
static int viewwarps = 1;
/* _DWM_MONITOR_WINDOWS as last written, so it is written only on a change. */
static Window *monitorwindowscache;
static int monitorwindowscachelen = -1;
/* Its working copy, and how many windows both have room for. */
static Window *monitorwindowsbuf;
static int monitorwindowscap;
static unsigned long clientlistcachelen;
static int clientlistcachevalid;
static int selectedmonitorcache;
static int selectedmonitorcachevalid;
static Atom dwmfullscreenmonitorsatom, dwmtagupdateatom;
static unsigned long tagupdatesequence;

/* The tray host is the one window still found by its class: EWMH has no role
 * for a tray. The bar is not: it is the dock that reserves space, whatever its
 * class (isaltbar(), #322). */
static const char *traywinclass = "quickshell";
static const char *alttrayname = "tray";

#include "config.h"

/* Older config.h files (lyona-update builds with the user's own) predate this. */
#ifndef FLOATSHRINKPCT
#define FLOATSHRINKPCT 85
#endif

#define DEFAULTDPI 96
#define MINDPI     72
#define MAXDPI     384

static unsigned int  dyn_borderpx;

static unsigned int  cfg_borderpx = 1;
static unsigned int  dyn_snap;
static int           dpi_value = DEFAULTDPI;

/* Written to by the SIGUSR1/SIGUSR2 handlers and watched by run()'s select(), so
 * a signal that lands between the checks and select() still wakes the loop
 * (Sync Sprint 12 S12-04). -1 when the pipe could not be made. */
static int sig_wake_fd[2] = { -1, -1 };

/* The key and modifier pairs grabbed on the root window, so that grabkeys()
 * takes back only those no longer bound (#411). keygrabs_known is 0 until the
 * first grab, and after an allocation failure. */
typedef struct {
	KeyCode code;
	unsigned int mod;
} KeyGrab;
static KeyGrab *keygrabs;
static size_t nkeygrabs;
static int keygrabs_known;

/* A hold_keys binding's keyboard hold (#391): see holdkeys_start. */
#define HOLDKEYS_MS 1000
static char holdkeys_for[256];
static struct timespec holdkeys_deadline;
static int holdkeys_active;
static void holdkeys_start(const char *what);
static void holdkeys_end(void);
static void holdkeys_mapped(const Client *c);
static int holdkeys_timeout(struct timeval *tv);

#if SHOWWINICON
static void freeicon(Client *c);
static Picture geticonprop(Window w, unsigned int *icw, unsigned int *ich);
static void updateicon(Client *c);
#endif

struct Pertag {
	unsigned int curtag, prevtag;
	int nmasters[LENGTH(tags) + 1];
	float mfacts[LENGTH(tags) + 1];
	int gaps[LENGTH(tags) + 1]; /* tile gaps, 0 by default (#479) */
	unsigned int sellts[LENGTH(tags) + 1];
	const Layout *ltidxs[LENGTH(tags) + 1][2];
	int showbars[LENGTH(tags) + 1];
};

unsigned int tagw[LENGTH(tags)];

struct NumTags { char limitexceeded[LENGTH(tags) > 31 ? -1 : 1]; };

/* Set whenever a top-level window appears or the tray goes away. The three
 * `if (!m->traywin) scantray()` sites gate on it so a missing tray no longer
 * costs a full root XQueryTree plus a WM_CLASS round-trip per top-level
 * window on every Expose -- the tree cannot have grown a tray since the last
 * scan unless something mapped. */
static int trayscanpending = 1;
static int monitorcount = 1;
static int getmonlogicalindex(Monitor *target);
static unsigned int computemontagmask(int monnum);
static unsigned int getmontagmask(int monnum);
static void invalidatemontagmasks(void);
static Monitor *montagowner(unsigned int tags);
static void updatemonitorcount(void);
static void reconcilemonitortags(void);

/* The developer override LYONA_DEV_SCRIPTS, a checkout's scripts/ that no
 * install sets: OUT is its NAME when that is executable. Never honoured as
 * root, so a user-writable copy is never run with root's rights. The one copy
 * of this rule, for the session scripts and theme-apply.sh alike (Sync Sprint
 * 16 R16-50). */
static int
dev_override(char *out, size_t size, const char *name)
{
	const char *dev = getenv("LYONA_DEV_SCRIPTS");

	if (!dev || !*dev)
		return 0;
	if (geteuid() == 0) {
		fprintf(stderr, "dwm: ignoring LYONA_DEV_SCRIPTS as root\n");
		return 0;
	}
	if (pathjoin(out, size, dev, name) && access(out, X_OK) == 0) {
		/* Said every time, so a forgotten override shows in the log. */
		fprintf(stderr, "dwm: running %s from LYONA_DEV_SCRIPTS=%s\n", name, dev);
		return 1;
	}
	fprintf(stderr, "dwm: LYONA_DEV_SCRIPTS=%s has no executable %s; "
	        "using the installed one\n", dev, name);
	return 0;
}

/* One runtime source for the session scripts (Sync Sprint 12 S12-13): the
 * developer override when it holds NAME; else PREFIX/lib/lyona beside the
 * installed dwm. */
static int
session_script(char *out, size_t size, const char *name)
{
	char dir[PATH_MAX], lib[PATH_MAX], *slash;

	if (dev_override(out, size, name))
		return 1;
	if (!exe_dir(dir, sizeof(dir)) || !(slash = strrchr(dir, '/')))
		return 0;
	*slash = '\0';                   /* PREFIX */
	return pathjoin(lib, sizeof(lib), dir, "lib/lyona")
	       && pathjoin(out, size, lib, name);
}

/* What a rule's fullscreen keys ask for (#477). */
enum { RuleFullscreenNone, RuleFullscreenReal, RuleFullscreenWindowed };

static int
rulefullscreenmode(const Rule *r)
{
	return r->fakefullscreen ? RuleFullscreenWindowed
		: (r->fullscreen ? RuleFullscreenReal : RuleFullscreenNone);
}

/* Returns the fullscreen mode the last matching rule asks for, applied by
 * manage() once the window is mapped. */
int
applyrules(Client *c)
{
	const char *class, *instance;
	unsigned int i;
	const Rule *r;
	Monitor *m;
	int fullscreen = RuleFullscreenNone;

	c->isfloating = 0;
	c->alwaysontop = 0;
	c->tags = 0;
	class    = c->cw.class[0]    ? c->cw.class    : broken;
	instance = c->cw.instance[0] ? c->cw.instance : broken;

	if (strstr(class, "Steam") || strstr(class, "steam_app_"))
		c->issteam = 1;

	const Rule *active_rules   = rt_rules;
	unsigned int n_active_rules = (unsigned int)rt_nrules;
	for (i = 0; i < n_active_rules; i++) {
		r = &active_rules[i];
		if ((!r->title || strstr(c->name, r->title))
		&& (!r->class || strstr(class, r->class))
		&& (!r->instance || strstr(instance, r->instance)))
		{
			fullscreen = rulefullscreenmode(r);
			c->cw.ignoresizehints = r->ignoresizehints;
			c->isterminal = r->isterminal;
			c->noswallow  = r->noswallow;
			c->isfloating = r->isfloating;
			c->alwaysontop = r->alwaysontop;
			if (c->alwaysontop)
				c->isfloating = 1;
			c->tags |= r->tags;
			for (m = mons; m && m->num != r->monitor; m = m->next);
			if (m)
				c->mon = m;
		}
	}

	updatemonitorcount();
	c->tags = c->tags & TAGMASK ? c->tags & TAGMASK : c->mon->tagset[c->mon->seltags];

	unsigned int montags = getmontagmask(c->mon->num);
	if (!(c->tags & montags)) {

		for (i = 0; i < LENGTH(tags); i++) {
			if (montags & (1 << i)) {
				c->tags = 1 << i;
				break;
			}
		}
	} else {

		c->tags &= montags;
	}
	return fullscreen;
}

int
applytitlerules(Client *c)
{
	const char *class, *instance;
	unsigned int i;
	const Rule *r;
	int changed = 0;
	int titlefullscreen = RuleFullscreenNone;
	int ignoresizehints = 0;

	class = c->cw.class[0] ? c->cw.class : broken;
	instance = c->cw.instance[0] ? c->cw.instance : broken;

	const Rule *active_rules = rt_rules;
	unsigned int n_active_rules = (unsigned int)rt_nrules;
	for (i = 0; i < n_active_rules; i++) {
		r = &active_rules[i];
		if ((!r->title || strstr(c->name, r->title))
		&& (!r->class || strstr(class, r->class))
		&& (!r->instance || strstr(instance, r->instance))) {
			/* Every matching rule counts for these two, a class-only one
			 * too, so the last match wins as it does at open (#477). */
			ignoresizehints = r->ignoresizehints;
			titlefullscreen = r->title ? rulefullscreenmode(r) : RuleFullscreenNone;
			if (!r->title)
				continue;
			c->isterminal = r->isterminal;
			c->noswallow = r->noswallow;
			if (r->isfloating && !c->isfloating) {
				c->isfloating = 1;
				changed = 1;
			}
			if (r->alwaysontop && !c->alwaysontop) {
				c->alwaysontop = 1;
				c->isfloating = 1;
				changed = 1;
			}
		}
	}

	if (c->cw.ignoresizehints != ignoresizehints) {
		c->cw.ignoresizehints = ignoresizehints;
		updatesizehints(c);
		changed = 1;
	}
	/* A title published after the window opened (a game behind its
	 * launcher's class) gets its fullscreen once; later title changes and
	 * the user's own toggles are left alone. */
	if (titlefullscreen != RuleFullscreenNone && !c->cw.rulefullscreenapplied) {
		applyfullscreenrule(c, titlefullscreen);
		changed = 1;
	}

	return changed;
}

/* A rule's fullscreen (#477). Both modes cover the monitor; only real
 * fullscreen tells the client, through _NET_WM_STATE_FULLSCREEN. */
void
applyfullscreenrule(Client *c, int mode)
{
	c->cw.rulefullscreenapplied = 1;
	fullscreenevent(c, mode == RuleFullscreenWindowed ? FsEvRuleWindowed : FsEvRuleReal);
	arrange(c->mon);
	updatefullscreenmonitors();
}

/* Moves a floating window down so its title strip is below the panel (#496),
 * and when that pushes its bottom past the work area, shortens it to fit
 * (#529): a window as tall as the work area lost its bottom edge, and the
 * buttons there. A window held at the strip's top is fitted on every pass,
 * since the size hints (a minimum height) put its height back each time; one
 * the user drags lower keeps its size. */
static void
titlebarclamp(Client *c, Monitor *m, int *y, int *h)
{
	int top = m->wy + titleheight(c), bottom = m->wy + m->wh;

	if (*y > top)
		return;
	*y = top;
	if (*y + *h + 2 * c->bw > bottom)
		*h = MAX(1, bottom - *y - 2 * c->bw);
}

int
applysizehints(Client *c, int *x, int *y, int *w, int *h, int interact)
{
	int baseismin;
	Monitor *m = c->mon;

	*w = MAX(1, *w);
	*h = MAX(1, *h);
	if (interact) {
		if (*x > sw)
			*x = sw - WIDTH(c);
		if (*y > sh)
			*y = sh - HEIGHT(c);
		if (*x + *w + 2 * c->bw < 0)
			*x = 0;
		if (*y + *h + 2 * c->bw < 0)
			*y = 0;
	} else {
		if (*x >= m->wx + m->ww)
			*x = m->wx + m->ww - WIDTH(c);
		if (*y >= m->wy + m->wh)
			*y = m->wy + m->wh - HEIGHT(c);
		if (*x + *w + 2 * c->bw <= m->wx)
			*x = m->wx;
		if (*y + *h + 2 * c->bw <= m->wy)
			*y = m->wy;
	}
	if (*h < bh)
		*h = bh;
	if (*w < bh)
		*w = bh;
	if (!c->cw.ignoresizehints
	&& (resizehints || c->isfloating || !c->mon->lt[c->mon->sellt]->arrange)) {

		baseismin = c->basew == c->minw && c->baseh == c->minh;
		if (!baseismin) {
			*w -= c->basew;
			*h -= c->baseh;
		}

		if (c->mina > 0 && c->maxa > 0) {
			if (c->maxa < (float)*w / *h)
				*w = *h * c->maxa + 0.5;
			else if (c->mina < (float)*h / *w)
				*h = *w * c->mina + 0.5;
		}
		if (baseismin) {
			*w -= c->basew;
			*h -= c->baseh;
		}

		if (c->incw)
			*w -= *w % c->incw;
		if (c->inch)
			*h -= *h % c->inch;

		*w = MAX(*w + c->basew, c->minw);
		*h = MAX(*h + c->baseh, c->minh);
		if (c->maxw)
			*w = MIN(*w, c->maxw);
		if (c->maxh)
			*h = MIN(*h, c->maxh);
	}
	/* The aspect clamp above can round a side to 0 (a tiny max aspect), and a
	 * zero-sized configure is a BadValue that ends the session. */
	*w = MAX(1, *w);
	*h = MAX(1, *h);
	/* A title strip stays below the panel, where it can be grabbed (#496). */
	if (titleheight(c))
		titlebarclamp(c, interact ? recttomon(*x, *y, *w, *h) : m, y, h);
	return *x != c->x || *y != c->y || *w != c->w || *h != c->h;
}

void
arrange(Monitor *m)
{
	if (m)
		showhide(m->stack);
	else for (m = mons; m; m = m->next)
		showhide(m->stack);
	if (m) {
		arrangemon(m);
		restack(m);
	} else for (m = mons; m; m = m->next)
		arrangemon(m);
	updatelayoutsettingsprop();
}

void
arrangemon(Monitor *m)
{
	copystr(m->ltsymbol, sizeof m->ltsymbol, m->lt[m->sellt]->symbol);
	if (m->lt[m->sellt]->arrange)
		m->lt[m->sellt]->arrange(m);
	for (Client *c = m->clients; c; c = c->next)
		updatetitlebar(c);
}

void
attach(Client *c)
{
	c->next = c->mon->clients;
	c->mon->clients = c;
}

void
attachbottom(Client *c) {
    Client **tc, *lastNonChatterino = NULL;

    for (tc = &c->mon->clients; *tc; tc = &(*tc)->next) {
        if (!strstr((*tc)->cw.class, "chatterino")) {
            lastNonChatterino = *tc;
        }
    }

    if (lastNonChatterino) {

        c->next = lastNonChatterino->next;
        lastNonChatterino->next = c;
    } else {

        c->next = c->mon->clients;
        c->mon->clients = c;
    }
}

void
attachstack(Client *c)
{
	c->snext = c->mon->stack;
	c->mon->stack = c;
}

void
buttonpress(XEvent *e)
{
	unsigned int i, x, click;
	Arg arg = {0};
	Client *c;
	Monitor *m;
	XButtonPressedEvent *ev = &e->xbutton;
	char *text, *s, ch;
	click = ClkRootWin;

	/* A title strip: its close control asks the window to close, the rest
	 * moves it, as the move key does (#496). */
	if ((c = wintotitleclient(ev->window))) {
		if (ev->button != Button1)
			return;
		if (selmon != c->mon) {
			unfocus(selmon->sel, 1);
			selmon = c->mon;
		}
		focus(c);
		restack(c->mon);
		if (ev->x >= WIDTH(c) - titleheight(c))
			closeclient(c);
		else
			movemouse(NULL);
		return;
	}
	if ((m = wintomon(ev->window)) && m != selmon) {
		unfocus(selmon->sel, 1);
		selmon = m;
		focus(NULL);
	} else if (ev->window == root && overridefocus) {
		/* A click on the desktop takes the keyboard back from a popup,
		 * as a click on a window does: a shell menu closes when it loses
		 * the keyboard, its only click-away without a compositor (#384). */
		overridefocus = None;
		focus(NULL);
	}
	if (ev->window == selmon->barwin) {
		i = x = 0;
		unsigned int occ = 0;
		for(c = m->clients; c; c=c->next)
			occ |= c->tags == TAGMASK ? 0 : c->tags;

		updatemonitorcount();
		unsigned int montags = getmontagmask(m->num);

		do {

			if (!(montags & (1 << i)))
				continue;

			if (!(occ & 1 << i || m->tagset[m->seltags] & 1 << i))
				continue;
 			x += TEXTW(tags[i]);
		} while (ev->x >= x && ++i < LENGTH(tags));
		if (i < LENGTH(tags)) {
			click = ClkTagBar;
			arg.ui = 1 << i;
		} else if (ev->x < x + TEXTW(selmon->ltsymbol))
			click = ClkLtSymbol;
		else if (ev->x > selmon->ww - statusw) {
			x = selmon->ww - statusw;
			click = ClkStatusText;
			for (text = s = stext; *s && x <= ev->x; s++) {
				if ((unsigned char)(*s) < ' ') {
					ch = *s;
					*s = '\0';
					x += TEXTW(text) - lrpad;
					*s = ch;
					text = s + 1;
					if (x >= ev->x)
						break;
				}
			}
		} else
			click = ClkWinTitle;
	} else if ((c = wintoclient(ev->window))) {
		focus(c);
		restack(selmon);
		XAllowEvents(dpy, ReplayPointer, CurrentTime);
		click = ClkClientWin;
	}
	for (i = 0; rt_buttons && i < (unsigned int)rt_nbuttons; i++)
		if (click == rt_buttons[i].click && rt_buttons[i].func && rt_buttons[i].button == ev->button
		&& CLEANMASK(rt_buttons[i].mask) == CLEANMASK(ev->state))
			rt_buttons[i].func(click == ClkTagBar && rt_buttons[i].arg.i == 0 ? &arg : &rt_buttons[i].arg);
}

void
checkotherwm(void)
{
	xerrorxlib = XSetErrorHandler(xerrorstart);

	XSelectInput(dpy, DefaultRootWindow(dpy), SubstructureRedirectMask);
	XSync(dpy, False);
	XSetErrorHandler(xerror);
	XSync(dpy, False);
}

void
cleanup(void)
{
	Monitor *m;
	OverrideWindow *ow;
	Layout foo = { "", NULL };
	size_t i;

	selmon->lt[selmon->sellt] = &foo;
	for (m = mons; m; m = m->next)
		while (m->stack)
			unmanage(m->stack, 0);
	XUngrabKey(dpy, AnyKey, AnyModifier, root);
	free(keygrabs);
	keygrabs = NULL;
	nkeygrabs = 0;
	keygrabs_known = 0;
	holdkeys_end();
	while (mons)
		cleanupmon(mons);
	while (overridewindows) {
		ow = overridewindows;
		overridewindows = overridewindows->next;
		free(ow);
	}
	for (i = 0; i < CurLast; i++)
		drw_cur_free(drw, cursor[i]);
	for (i = 0; i < 2; i++)
		drw_scm_free(drw, scheme[i], 3);
	free(scheme);
	free(monitorwindowscache);
	free(monitorwindowsbuf);
	XDestroyWindow(dpy, wmcheckwin);
	drw_free(drw);
	XSync(dpy, False);
	XSetInputFocus(dpy, PointerRoot, RevertToPointerRoot, CurrentTime);
	ewmh_clear_active_window();
}

void
cleanupmon(Monitor *mon)
{
	Monitor *m;

	if (mon == mons)
		mons = mons->next;
	else {
		for (m = mons; m && m->next != mon; m = m->next);
		m->next = mon->next;
	}

	free(mon);
}

void
clientmessage(XEvent *e)
{
	XClientMessageEvent *cme = &e->xclient;
	Client *c = wintoclient(cme->window);
	Atom state, states[NET_WM_STATE_MAX];
	unsigned long i, j, nstates, out;
	int changed = 0, enabled, truncated, updateabove = 0;

	if (cme->message_type == netatom[NetCurrentDesktop]) {
		long desktop = cme->data.l[0];

		if (desktop >= 0 && desktop < TAGSLENGTH) {
			Arg arg = { .ui = 1U << desktop };
			/* A click on the panel (a workspace button, or a running
			 * app on another workspace: xdotool windowactivate switches
			 * the workspace first) leaves the pointer on the panel. */
			viewwarps = !pointeronbar();
			view(&arg);
			viewwarps = 1;
		}
		return;
	}
	if (!c) {
		if (cme->message_type == netatom[NetActiveWindow]) {
			if (wintobar(cme->window))
				focusbar(cme->window);
			else
				focusoverridewindow(cme->window);
		}
		return;
	}
	if (cme->message_type == netatom[NetCloseWindow]) {
		closeclient(c);
		return;
	}
	if (cme->message_type == netatom[NetWMState]) {
		if (cme->data.l[1] == netatom[NetWMFullscreen]
		|| cme->data.l[2] == netatom[NetWMFullscreen]) {
			/* A windowed rule stays windowed when the client, prompted by
			 * the resize, asks for fullscreen itself (#477): fs_step(). */
			fullscreenevent(c, (cme->data.l[0] == 1
				|| (cme->data.l[0] == 2 && !fs_active(c->cw.fsmode)))
				? FsEvClientOn : FsEvClientOff);
		}
		nstates = getatomproplist(c, netatom[NetWMState], states, LENGTH(states), &truncated);
		for (i = 1; i <= 2; i++) {
			state = (Atom)cme->data.l[i];
			if (state != netatom[NetWMAbove] && state != netatom[NetWMStaysOnTop])
				continue;
			if (cme->data.l[0] < 0 || cme->data.l[0] > 2)
				continue;
			if (truncated) {
				updateabove = 1;
				continue;
			}
			enabled = cme->data.l[0] == 1
				|| (cme->data.l[0] == 2 && !atomlistcontains(states, nstates, state));
			if (enabled && !atomlistcontains(states, nstates, state)) {
				if (nstates < LENGTH(states)) {
					states[nstates++] = state;
					changed = 1;
				}
			} else if (!enabled) {
				for (j = 0, out = 0; j < nstates; j++)
					if (states[j] != state)
						states[out++] = states[j];
				if (out != nstates) {
					nstates = out;
					changed = 1;
				}
			}
			updateabove = 1;
		}
		if (updateabove) {
			if (changed)
				XChangeProperty(dpy, c->cw.win, netatom[NetWMState], XA_ATOM, 32,
					PropModeReplace, (unsigned char *)states, (int)nstates);
			c->cw.ewmhabove = atomlistcontains(states, nstates, netatom[NetWMAbove])
				|| atomlistcontains(states, nstates, netatom[NetWMStaysOnTop]);
			restack(c->mon);
		}
	} else if (cme->message_type == netatom[NetActiveWindow]) {
		/* EWMH source 2 is a pager, or the user's own tool (the window
		 * overview, the panel's running apps, xdotool windowactivate): switch
		 * to the window. An application asking for itself (1, or 0 from an
		 * older client) is only marked urgent, so no window steals the focus. */
		if (cme->data.l[0] == 2)
			activateclient(c);
		else if (c != selmon->sel && !c->isurgent)
			seturgent(c, 1);
	} else if (cme->message_type == netatom[NetWMDesktop]) {

		long desktop = cme->data.l[0];
		if (desktop >= 0 && desktop < TAGSLENGTH) {
			Monitor *m;
			unsigned int newtag = 1 << desktop;

			m = montagowner(newtag);
			if (m) {
				if (c->mon != m) {
					sendmon(c, m);

					c->tags = newtag;
					setclientdesktop(c);
					updateclientlist();
					arrange(NULL);
				} else {
					c->tags = newtag;
					setclientdesktop(c);
					updateclientlist();
					arrange(c->mon);
				}
				focus(NULL);
			} else {
				c->tags = newtag;
				setclientdesktop(c);
				focus(NULL);
				arrange(c->mon);
			}
		} else if (desktop == 0xFFFFFFFF) {

			c->tags = TAGMASK;
			setclientdesktop(c);
			focus(NULL);
			arrange(c->mon);
		}
	}
}

void
configure(Client *c)
{
	XConfigureEvent ce;

	ce.type = ConfigureNotify;
	ce.display = dpy;
	ce.event = c->cw.win;
	ce.window = c->cw.win;
	ce.x = c->x;
	ce.y = c->y;
	ce.width = c->w;
	ce.height = c->h;
	ce.border_width = c->bw;

	if (noborder(c) && enable_noborder) {
		ce.width += c->bw * 2;
		ce.height += c->bw * 2;
		ce.border_width = 0;
	}

	ce.above = None;
	ce.override_redirect = False;
	XSendEvent(dpy, c->cw.win, False, StructureNotifyMask, (XEvent *)&ce);
}

void
configurenotify(XEvent *e)
{
	Monitor *m, *oldm;
	Client *c;
	XConfigureEvent *ev = &e->xconfigure;
	XWindowAttributes wa;
	int dirty;

	if (ev->window == root) {
		dirty = (sw != ev->width || sh != ev->height);
		sw = ev->width;
		sh = ev->height;
		if (updategeom() || dirty) {
			selectedmonitorcachevalid = 0;
			reconcilemonitortags();
			/* A monitor that came back gets its saved layout (#479). */
			applysavedlayouts(1);
			drw_resize(drw, sw, bh);
			// updatebars();
			scanaltbars();
			updateclientlist();
			for (m = mons; m; m = m->next) {
				for (c = m->clients; c; c = c->next) {
					if (fs_covers(c->cw.fsmode))
						resizeclient(c, m->mx, m->my, m->mw, m->mh);
				}
				if (m->barwin)
					XMoveResizeWindow(dpy, m->barwin, m->wx, m->by, m->ww, m->bh);
			}
			arrange(NULL);
			focus(NULL);
			updatecurrentdesktop();
		}
	} else if (!wintoclient(ev->window)
	    && XGetWindowAttributes(dpy, ev->window, &wa)
	    && isaltbar(ev->window, &wa)) {
		for (oldm = mons; oldm && oldm->barwin != ev->window;
		     oldm = oldm->next);
		m = recttomon(wa.x, wa.y, wa.width, wa.height);
		if (m && INTERSECT(wa.x, wa.y, wa.width, wa.height, m) <= 0)
			m = oldm;
		if (oldm && m && oldm != m) {
			oldm->barwin = 0;
			oldm->bh = 0;
			updatebarpos(oldm);
			arrange(oldm);
		}
		if (m && updatealtbar(m, ev->window, &wa)) {
			arrange(m);
			XRaiseWindow(dpy, ev->window);
			updateclientlist();
		}
	}
}

void
configurerequest(XEvent *e)
{
	Client *c;
	Monitor *m;
	XConfigureRequestEvent *ev = &e->xconfigurerequest;
	XWindowChanges wc;

	if ((c = wintoclient(ev->window))) {
		if (fs_windowed(c->cw.fsmode)) {
			/* A windowed game may ask for its old size after the resize. */
			configure(c);
			XSync(dpy, False);
			return;
		}
		if (ev->value_mask & CWBorderWidth)
			c->bw = ev->border_width;
		else if (c->isfloating || !selmon->lt[selmon->sellt]->arrange) {
			m = c->mon;
			if (!c->issteam) {
				if (ev->value_mask & CWX) {
					c->oldx = c->x;
					c->x = m->mx + ev->x;
				}
				if (ev->value_mask & CWY) {
					c->oldy = c->y;
					c->y = m->my + ev->y;
				}
			}
			if (ev->value_mask & CWWidth) {
				c->oldw = c->w;
				c->w = ev->width;
			}
			if (ev->value_mask & CWHeight) {
				c->oldh = c->h;
				c->h = ev->height;
			}
			/* Centered in the area the bar leaves, as manage() places it: a
			 * floating window resized past the edge (Settings filling the
			 * screen after it rotates, #372) went half under the bar. */
			if ((c->x + c->w) > m->mx + m->mw && c->isfloating)
				c->x = MAX(m->wx, m->wx + (m->ww - WIDTH(c)) / 2);
			if ((c->y + c->h) > m->my + m->mh && c->isfloating)
				c->y = MAX(m->wy, m->wy + (m->wh - HEIGHT(c)) / 2);
			if (titleheight(c))
				titlebarclamp(c, m, &c->y, &c->h);
			if ((ev->value_mask & (CWX|CWY)) && !(ev->value_mask & (CWWidth|CWHeight)))
				configure(c);
			if (ISVISIBLE(c))
				XMoveResizeWindow(dpy, c->cw.win, c->x, c->y, c->w, c->h);
		} else
			configure(c);
		updatetitlebar(c);
	} else {
		wc.x = ev->x;
		wc.y = ev->y;
		wc.width = ev->width;
		wc.height = ev->height;
		wc.border_width = ev->border_width;
		wc.sibling = ev->above;
		wc.stack_mode = ev->detail;
		XConfigureWindow(dpy, ev->window, ev->value_mask, &wc);
	}
	XSync(dpy, False);
}

Monitor *
createmon(void)
{
	Monitor *m;
	unsigned int i;

	m = ecalloc(1, sizeof(Monitor));

	m->num = 0;
	if (mons) {
		Monitor *temp;
		for (temp = mons; temp; temp = temp->next)
			m->num++;
	}

	m->tagset[0] = m->tagset[1] = 1;

	m->mfact = mfact;
	m->nmaster = nmaster;
	m->showbar = showbar;
	m->topbar = topbar;
	m->bh = bh;
	m->lt[0] = &layouts[0];
	m->lt[1] = &layouts[1 % LENGTH(layouts)];
	copystr(m->ltsymbol, sizeof m->ltsymbol, layouts[0].symbol);
	m->layoutindex = -1;
	m->pertag = ecalloc(1, sizeof(Pertag));
	m->pertag->curtag = m->pertag->prevtag = 1;

	for (i = 0; i <= LENGTH(tags); i++) {
		m->pertag->nmasters[i] = m->nmaster;
		m->pertag->mfacts[i] = m->mfact;

		m->pertag->ltidxs[i][0] = m->lt[0];
		m->pertag->ltidxs[i][1] = m->lt[1];
		m->pertag->sellts[i] = m->sellt;

		m->pertag->showbars[i] = m->showbar;
	}

	return m;
}

void
destroynotify(XEvent *e)
{
	Client *c;
	Monitor *m;
	XDestroyWindowEvent *ev = &e->xdestroywindow;

	/* A strip destroyed by someone else: forget it; the next update makes
	 * another. */
	if ((c = wintotitleclient(ev->window))) {
		c->titlewin = None;
		c->titlemapped = 0;
		updatetitlebar(c);
		return;
	}
	untrackoverridewindow(ev->window);
	if ((c = wintoclient(ev->window)))
		unmanage(c, 1);
	else if ((c = swallowingclient(ev->window)))
		unmanage(c->swallowing, 1);
	else if ((m = wintomon(ev->window)) && m->barwin == ev->window)
		unmanagealtbar(ev->window);
	else if (m && m->traywin == ev->window)
		unmanagetray(ev->window);
}

void
detach(Client *c)
{
	Client **tc;

	for (tc = &c->mon->clients; *tc && *tc != c; tc = &(*tc)->next);
	*tc = c->next;
	c->next = NULL;
}

void
detachstack(Client *c)
{
	Client **tc, *t;

	for (tc = &c->mon->stack; *tc && *tc != c; tc = &(*tc)->snext);
	*tc = c->snext;

	if (c == c->mon->sel) {
		for (t = c->mon->stack; t && !ISVISIBLE(t); t = t->snext);
		c->mon->sel = t;
	}
	c->snext = NULL;
}

Monitor *
dirtomon(int dir)
{
	Monitor *m = NULL;

	if (dir > 0) {
		if (!(m = selmon->next))
			m = mons;
	} else if (selmon == mons)
		for (m = mons; m->next; m = m->next);
	else
		for (m = mons; m->next != selmon; m = m->next);
	return m;
}

#if 0 /* disabled: internal bar drawing, superseded by the external
         Quickshell panel. Unreachable since an early return was added
         to drawbar(); kept for reference until the panel has soaked. */
void
drawbar(Monitor *m)
{
	int x, w, tw = 0;
	int boxs = drw->fonts->h / 9;
	int boxw = drw->fonts->h / 6 + 2;
	unsigned int i, occ = 0, urg = 0;
	Client *c;

	if (!m->showbar)
		return;

	if (m == selmon) {
		drw_setscheme(drw, scheme[SchemeNorm]);
		tw = TEXTW(stext) - lrpad + 2;
		drw_text(drw, m->ww - tw, 0, tw, bh, 0, stext, 0);
	}

	x = 0;
	if (m->ltsymbol[0] != '\0' && strcmp(m->ltsymbol, "") != 0) {
		w = TEXTW(m->ltsymbol);
		drw_setscheme(drw, scheme[SchemeNorm]);
		x = drw_text(drw, x, 0, w, bh, lrpad / 2, m->ltsymbol, 0);
	}

	for (c = m->clients; c; c = c->next) {
		occ |= c->tags == TAGMASK ? 0 : c->tags;
		if (c->isurgent)
			urg |= c->tags;
	}

	updatemonitorcount();
	unsigned int montags = getmontagmask(m->num);

	x = 0;
	for (i = 0; i < LENGTH(tags); i++) {

		if (!(montags & (1 << i)))
			continue;

		if(!(occ & 1 << i || m->tagset[m->seltags] & 1 << i))
			continue;
		w = TEXTW(tags[i]);
		drw_setscheme(drw, scheme[m->tagset[m->seltags] & 1 << i ? SchemeSel : SchemeNorm]);
		drw_text(drw, x, 0, w, bh, lrpad / 2, tags[i], urg & 1 << i);
		x += w;
	}

	if ((w = m->ww - tw - x) > bh) {
		if (m->sel) {
			drw_setscheme(drw, scheme[m == selmon ? SchemeSel : SchemeNorm]);
			#if SHOWWINICON
			drw_text(drw, x, 0, w, bh, lrpad / 2 + (m->sel->cw.icon ? m->sel->cw.icw + ICONSPACING : 0), m->sel->name, 0);
			if (m->sel->cw.icon) drw_pic(drw, x + lrpad / 2, (bh - m->sel->cw.ich) / 2, m->sel->cw.icw, m->sel->cw.ich, m->sel->cw.icon);
			#else
			drw_text(drw, x, 0, w, bh, lrpad / 2, m->sel->name, 0);
			#endif
			if (m->sel->isfloating)
				drw_rect(drw, x + boxs, boxs, boxw, boxw, m->sel->isfixed, 0);
		} else {
			drw_setscheme(drw, scheme[SchemeNorm]);
			drw_rect(drw, x, 0, w, bh, 1, 1);
		}
	}

	drw_map(drw, m->barwin, 0, 0, m->ww, bh);
}

void
drawbars(void)
{
	Monitor *m;
	for (m = mons; m; m = m->next)
		drawbar(m);
}
#endif

void
enternotify(XEvent *e)
{
	Client *c;
	Monitor *m;
	XCrossingEvent *ev = &e->xcrossing;

	if ((ev->mode != NotifyNormal || ev->detail == NotifyInferior) && ev->window != root)
		return;
	if (!(c = wintotitleclient(ev->window)))
		c = wintoclient(ev->window);
	m = c ? c->mon : wintomon(ev->window);
	/* The pointer alone never brings a full-size shell window forward or
	 * sends it back (#643): the window in front there keeps the focus. */
	if (c && (c->behind || (frontcover(m) && !iscover(c) && !isontop(c)
			&& !isvisiblefullscreen(c))))
		c = m->sel;
	if (m != selmon) {
		unfocus(selmon->sel, 1);
		selmon = m;
	} else if (!c || c == selmon->sel)
		return;
	focus(c);
}

void
expose(XEvent *e)
{
	Monitor *m;
	Client *c;
	XExposeEvent *ev = &e->xexpose;

	if ((c = wintotitleclient(ev->window))) {
		if (ev->count == 0)
			updatetitlebar(c);
		return;
	}
	if (ev->count == 0 && (m = wintomon(ev->window))) {
		// drawbar(m);
		if (!m->traywin && trayscanpending)
			scantray();
	}
}

void
focus(Client *c)
{
	XEvent ev;

	/* A client (or the desktop) has the keyboard now: a popup the panel
	 * opened gives it to the client when it closes, not to the panel. */
	barfocus = None;
	if (!c || !ISVISIBLE(c))
		for (c = selmon->stack; c && !ISVISIBLE(c); c = c->snext);
	if (selmon->sel && selmon->sel != c)
		unfocus(selmon->sel, 0);
	if (c) {
		if (c->mon != selmon)
			selmon = c->mon;
		if (c->isurgent)
			seturgent(c, 0);
		/* A client has the keyboard now, not the popup that asked for it:
		 * focusin() corrects a later FocusIn on that popup again (#318). */
		overridefocus = None;
		detachstack(c);
		attachstack(c);
		grabbuttons(c, 1);
		XSetWindowBorder(dpy, c->cw.win, scheme[SchemeSel][ColBorder].pixel);
		setfocus(c);
	} else {
		XSetInputFocus(dpy, root, RevertToPointerRoot, CurrentTime);
		ewmh_clear_active_window();
	}
	selmon->sel = c;
	if (c && stepcovers(c)) {
		restackprioritywindows();
		XSync(dpy, False);
		while (XCheckMaskEvent(dpy, EnterWindowMask, &ev));
	}
	updateselectedmonitor();
	updatelayoutprop();
	updatetitlebars();
	// drawbars();
}

int
focusfullscreenforoverride(Window win)
{
	Client *c;
	Monitor *m;
	OverrideWindow *ow;
	Window trans;

	for (ow = overridewindows; ow && ow->win != win; ow = ow->next);
	if (!ow || !ow->raise || !XGetTransientForHint(dpy, win, &trans))
		return 0;
	for (m = mons; m && m->barwin != trans; m = m->next);
	if (!m || !monitorhasfullscreen(m))
		return 0;
	for (c = m->stack; c && !isvisiblefullscreen(c); c = c->snext);
	if (!c)
		return 0;
	focus(c);
	return 1;
}

void
focusin(XEvent *e)
{
	OverrideWindow *ow;
	XFocusChangeEvent *ev = &e->xfocus;

	/* The popup focusoverridewindow() just gave the keyboard keeps it. */
	if (overridefocus && ev->window == overridefocus)
		return;
	for (ow = overridewindows; ow && ow->win != ev->window; ow = ow->next);
	/* The popup's own client focused a window inside it, as Steam does for
	 * its menu bar menus before asking for the popup: leave it there. */
	if (ow && (ev->detail == NotifyVirtual || ev->detail == NotifyNonlinearVirtual))
		return;
	if (ow && (focusfullscreenforoverride(ev->window)
	    || istransientforbar(ev->window)))
		return;
	if (selmon->sel && ev->window != selmon->sel->cw.win)
		setfocus(selmon->sel);
}

void
focusmon(const Arg *arg)
{
	Monitor *m;

	if (!mons->next)
		return;
	if ((m = dirtomon(arg->i)) == selmon)
		return;
	unfocus(selmon->sel, 0);
	selmon = m;
	focus(NULL);
	if (cursorwarp && selmon->sel)
		XWarpPointer(dpy, None, selmon->sel->cw.win, 0, 0, 0, 0, selmon->sel->w / 2, selmon->sel->h / 2);
	updatecurrentdesktop();
}

void
focusstack(const Arg *arg)
{
	Client *c = NULL, *i;

	/* Not out of a window covering its monitor, whichever mode (#533). */
	if (!selmon->sel || fs_covers(selmon->sel->cw.fsmode))
		return;
	if (arg->i > 0) {
		for (c = selmon->sel->next; c && !ISVISIBLE(c); c = c->next);
		if (!c)
			for (c = selmon->clients; c && !ISVISIBLE(c); c = c->next);
	} else {
		for (i = selmon->clients; i != selmon->sel; i = i->next)
			if (ISVISIBLE(i))
				c = i;
		if (!c)
			for (; i; i = i->next)
				if (ISVISIBLE(i))
					c = i;
	}
	if (c) {
		focus(c);
		restack(selmon);
		if (cursorwarp)
			XWarpPointer(dpy, None, c->cw.win, 0, 0, 0, 0, c->w / 2, c->h / 2);
	}
}

#if SHOWWINICON
void
freeicon(Client *c)
{
	if (c->cw.icon) {
		XRenderFreePicture(dpy, c->cw.icon);
		c->cw.icon = None;
	}
}
#endif

Atom
getatomprop(Client *c, Atom prop)
{
	return getwinatomprop(c->cw.win, prop);
}

int
atomlistcontains(const Atom *atoms, unsigned long nitems, Atom atom)
{
	unsigned long i;

	for (i = 0; i < nitems; i++)
		if (atoms[i] == atom)
			return 1;
	return 0;
}

unsigned long
getatomproplist(Client *c, Atom prop, Atom *atoms, unsigned long maxitems, int *truncated)
{
	return getwinatomproplist(c->cw.win, prop, atoms, maxitems, truncated);
}

unsigned long
getwinatomproplist(Window win, Atom prop, Atom *atoms, unsigned long maxitems, int *truncated)
{
	int format;
	unsigned long extra, nitems = 0;
	unsigned char *data = NULL;
	Atom actual;

	if (truncated)
		*truncated = 0;
	if (XGetWindowProperty(dpy, win, prop, 0L, maxitems, False, XA_ATOM,
	    &actual, &format, &nitems, &extra, &data) != Success)
		return 0;
	if (actual != XA_ATOM || format != 32) {
		if (data)
			XFree(data);
		return 0;
	}
	if (nitems)
		memcpy(atoms, data, nitems * sizeof(*atoms));
	if (truncated)
		*truncated = extra != 0;
	if (data)
		XFree(data);
	return nitems;
}

void
setatomprop(Client *c, Atom prop, Atom atom, int enabled)
{
	Atom atoms[NET_WM_STATE_MAX];
	unsigned long i, nitems, out;
	int truncated;

	nitems = getatomproplist(c, prop, atoms, LENGTH(atoms), &truncated);
	if (truncated)
		return;
	if (enabled) {
		if (atomlistcontains(atoms, nitems, atom) || nitems == LENGTH(atoms))
			return;
		atoms[nitems++] = atom;
	} else {
		for (i = 0, out = 0; i < nitems; i++)
			if (atoms[i] != atom)
				atoms[out++] = atoms[i];
		if (out == nitems)
			return;
		nitems = out;
	}
	XChangeProperty(dpy, c->cw.win, prop, XA_ATOM, 32, PropModeReplace,
		(unsigned char *)atoms, (int)nitems);
}

Atom
getwinatomprop(Window win, Atom prop)
{
	Atom atom = None;

	return getwinatomproplist(win, prop, &atom, 1, NULL) ? atom : None;
}

#if SHOWWINICON
static uint32_t prealpha(uint32_t p) {
	uint8_t a = p >> 24u;
	uint32_t rb = (a * (p & 0xFF00FFu)) >> 8u;
	uint32_t g = (a * (p & 0x00FF00u)) >> 8u;
	return (rb & 0xFF00FFu) | (g & 0x00FF00u) | (a << 24u);
}

Picture
geticonprop(Window win, unsigned int *picw, unsigned int *pich)
{
	int format;
	unsigned long n, extra, *p = NULL;
	Atom real;

	if (XGetWindowProperty(dpy, win, netatom[NetWMIcon], 0L, LONG_MAX, False, AnyPropertyType,
						   &real, &format, &n, &extra, (unsigned char **)&p) != Success)
		return None;
	if (n == 0 || format != 32) { XFree(p); return None; }

	unsigned long *bstp = NULL;
	uint32_t w = 0, h = 0, sz;
	{
		unsigned long pos;
		uint32_t bstd = UINT32_MAX, d, m;
		for (pos = 0; pos + 2 <= n; pos += sz) {
			w = (uint32_t)p[pos++];
			h = (uint32_t)p[pos++];
			if (w == 0 || h == 0 || w >= 16384 || h >= 16384) break;
			if (w > UINT32_MAX / h) break;
			if ((sz = w * h) > n - pos) break;
			if ((m = w > h ? w : h) >= ICONSIZE && (d = m - ICONSIZE) < bstd) { bstd = d; bstp = p + pos; }
		}
		if (!bstp) {
			for (pos = 0; pos + 2 <= n; pos += sz) {
				w = (uint32_t)p[pos++];
				h = (uint32_t)p[pos++];
				if (w == 0 || h == 0 || w >= 16384 || h >= 16384) break;
				if (w > UINT32_MAX / h) break;
				if ((sz = w * h) > n - pos) break;
				if ((d = ICONSIZE - (w > h ? w : h)) < bstd) { bstd = d; bstp = p + pos; }
			}
		}
		if (!bstp) { XFree(p); return None; }
	}

	if ((w = *(bstp - 2)) == 0 || (h = *(bstp - 1)) == 0) { XFree(p); return None; }

	uint32_t icw, ich;
	if (w <= h) {
		ich = ICONSIZE; icw = w * ICONSIZE / h;
		if (icw == 0) icw = 1;
	}
	else {
		icw = ICONSIZE; ich = h * ICONSIZE / w;
		if (ich == 0) ich = 1;
	}
	*picw = icw; *pich = ich;

	uint32_t i, *bstp32 = (uint32_t *)bstp;
	for (sz = w * h, i = 0; i < sz; ++i) bstp32[i] = prealpha(bstp[i]);

	Picture ret = drw_picture_create_resized(drw, (char *)bstp, w, h, icw, ich);
	XFree(p);

	return ret;
}

#endif

pid_t
getparentprocess(pid_t p)
{
	unsigned int v = 0;

#ifdef __linux__
	FILE *f;
	char buf[256];
	snprintf(buf, sizeof(buf) - 1, "/proc/%u/stat", (unsigned)p);

	if (!(f = fopen(buf, "r")))
		return 0;

	if (fscanf(f, "%*u %*s %*c %u", &v) != 1)
		v = 0;
	fclose(f);
#endif

#ifdef __OpenBSD__
	int n;
	kvm_t *kd;
	struct kinfo_proc *kp;

	kd = kvm_openfiles(NULL, NULL, NULL, KVM_NO_FILES, NULL);
	if (!kd)
		return 0;

	kp = kvm_getprocs(kd, KERN_PROC_PID, p, sizeof(*kp), &n);
	v = kp->p_ppid;
#endif

	return (pid_t)v;
}

int
getrootptr(int *x, int *y)
{
	int di;
	unsigned int dui;
	Window dummy;

	return XQueryPointer(dpy, root, &dummy, &dummy, x, y, &di, &di, &dui);
}

/* True when the pointer is on a monitor's panel, as when a running app's icon
 * there was just clicked. */
int
pointeronbar(void)
{
	int di;
	unsigned int dui;
	Window dummy, child;
	Monitor *m;

	if (!XQueryPointer(dpy, root, &dummy, &child, &di, &di, &di, &di, &dui) || !child)
		return 0;
	for (m = mons; m && m->barwin != child; m = m->next);
	return m != NULL;
}

long
getstate(Window w)
{
	int format;
	long result = -1;
	unsigned char *p = NULL;
	unsigned long n, extra;
	Atom real;

	if (XGetWindowProperty(dpy, w, wmatom[WMState], 0L, 2L, False, wmatom[WMState],
		&real, &format, &n, &extra, (unsigned char **)&p) != Success)
		return -1;
	if (n != 0)
		result = *p;
	XFree(p);
	return result;
}

int
gettextprop(Window w, Atom atom, char *text, unsigned int size)
{
	char **list = NULL;
	int n;
	XTextProperty name;

	if (!text || size == 0)
		return 0;
	text[0] = '\0';
	if (!XGetTextProperty(dpy, w, &name, atom) || !name.nitems)
		return 0;
	if (name.encoding == XA_STRING) {
		strncpy(text, (char *)name.value, size - 1);
	} else if (XmbTextPropertyToTextList(dpy, &name, &list, &n) >= Success && n > 0 && *list) {
		strncpy(text, *list, size - 1);
		XFreeStringList(list);
	}
	text[size - 1] = '\0';
	XFree(name.value);
	return 1;
}

void
grabbuttons(Client *c, int focused)
{
	updatenumlockmask();
	{
		unsigned int i, j;
		unsigned int modifiers[] = { 0, LockMask, numlockmask, numlockmask|LockMask };
		XUngrabButton(dpy, AnyButton, AnyModifier, c->cw.win);
		if (!focused)
			XGrabButton(dpy, AnyButton, AnyModifier, c->cw.win, False,
				BUTTONMASK, GrabModeSync, GrabModeSync, None, None);
		if (rt_buttons)
		for (i = 0; i < (unsigned int)rt_nbuttons; i++)
			if (rt_buttons[i].click == ClkClientWin)
				for (j = 0; j < LENGTH(modifiers); j++)
					XGrabButton(dpy, rt_buttons[i].button,
						rt_buttons[i].mask | modifiers[j],
						c->cw.win, False, BUTTONMASK,
						GrabModeAsync, GrabModeSync, None, None);
	}
}

static int
keygrab_listed(const KeyGrab *grabs, size_t n, KeyGrab grab)
{
	size_t i;

	for (i = 0; i < n; i++)
		if (grabs[i].code == grab.code && grabs[i].mod == grab.mod)
			return 1;
	return 0;
}

/* Grabs every bound key, then takes back the grabs no longer bound. A grab
 * made again replaces the old one in place, so a bound key is never left
 * ungrabbed meanwhile: dwm runs this on every keyboard MappingNotify, and the
 * X server sends one as the core keyboard switches devices (the first XTest
 * key, or another keyboard). Taking every grab back first lost a key pressed
 * during the regrab to the focused window (#411). */
void
grabkeys(void)
{
	updatenumlockmask();
	{
		unsigned int i, j, k;
		unsigned int modifiers[] = { 0, LockMask, numlockmask, numlockmask|LockMask };
		int start, end, skip;
		size_t g, n = 0, total = 0;
		KeySym *syms;
		KeyGrab *grabs = NULL;

		XDisplayKeycodes(dpy, &start, &end);
		syms = XGetKeyboardMapping(dpy, start, end - start + 1, &skip);
		if (!syms)
			return;
		const Key  *akeys        = rt_keys;
		unsigned int nkeys_active = akeys ? (unsigned int)rt_nkeys : 0;
		for (k = start; k <= end; k++)
			for (i = 0; i < nkeys_active; i++)
				if (akeys[i].keysym == syms[(k - start) * skip])
					total += LENGTH(modifiers);
		if (total)
			grabs = calloc(total, sizeof(*grabs));
		/* Without a list of the old grabs, or room for the new one, take
		 * every grab back first. */
		if (!keygrabs_known || (total && !grabs)) {
			XUngrabKey(dpy, AnyKey, AnyModifier, root);
			free(keygrabs);
			keygrabs = NULL;
			nkeygrabs = 0;
		}
		for (k = start; k <= end; k++)
			for (i = 0; i < nkeys_active; i++)

				if (akeys[i].keysym == syms[(k - start) * skip])
					for (j = 0; j < LENGTH(modifiers); j++) {
						/* A hold_keys binding freezes the keyboard
						 * as it is pressed (#391): see keypress. */
						XGrabKey(dpy, k,
							 akeys[i].mod | modifiers[j],
							 root, True, GrabModeAsync,
							 akeys[i].holdkeys ? GrabModeSync : GrabModeAsync);
						if (grabs) {
							grabs[n].code = (KeyCode)k;
							grabs[n].mod = akeys[i].mod | modifiers[j];
							n++;
						}
					}
		for (g = 0; g < nkeygrabs; g++)
			if (!keygrab_listed(grabs, n, keygrabs[g]))
				XUngrabKey(dpy, keygrabs[g].code, keygrabs[g].mod, root);
		free(keygrabs);
		keygrabs = grabs;
		nkeygrabs = n;
		keygrabs_known = !total || grabs;
		XFree(syms);
	}
}

void
incnmaster(const Arg *arg)
{
	selmon->nmaster = selmon->pertag->nmasters[selmon->pertag->curtag] = MAX(selmon->nmaster + arg->i, 0);
	arrange(selmon);
}

int
isdescprocess(pid_t p, pid_t c)
{
	while (p != c && c != 0)
		c = getparentprocess(c);

	return (int)c;
}

#ifdef XINERAMA
static int
isuniquegeom(XineramaScreenInfo *unique, size_t n, XineramaScreenInfo *info)
{
	while (n--)
		if (unique[n].x_org == info->x_org && unique[n].y_org == info->y_org
		&& unique[n].width == info->width && unique[n].height == info->height)
			return 0;
	return 1;
}
#endif

void
keypress(XEvent *e)
{
	unsigned int i;
	int keysyms_return;
	KeySym* keysym;
	XKeyEvent *ev;

	ev = &e->xkey;
	keysym = XGetKeyboardMapping(dpy, (KeyCode)ev->keycode, 1, &keysyms_return);
	const Key  *akeys        = rt_keys;
	unsigned int nkeys_active = (unsigned int)rt_nkeys;
	for (i = 0; akeys && keysym && i < nkeys_active; i++)
		if (*keysym == akeys[i].keysym
				&& CLEANMASK(akeys[i].mod) == CLEANMASK(ev->state)
				&& akeys[i].func) {
			/* Before the function, so a window that maps at once is not missed. */
			if (akeys[i].holdkeys)
				holdkeys_start(akeys[i].holdkeys);
			akeys[i].func(&(akeys[i].arg));
		}
	XFree(keysym);
	/* A hold_keys binding's passive grab is synchronous, so the X server
	 * froze the keyboard as the key went down, before dwm could hold it:
	 * keys typed while dwm gets here are queued too. Unless a hold took
	 * over that freeze, let the keyboard go; for any other key this does
	 * nothing. */
	if (!holdkeys_active)
		XAllowEvents(dpy, AsyncKeyboard, CurrentTime);
}

void
killclient(const Arg *arg)
{
	if (!selmon->sel)
		return;
	closeclient(selmon->sel);
}

/* Asks the client to close (WM_DELETE_WINDOW), so it can ask about unsaved work;
 * only a client that does not support that is killed. The close key and a
 * _NET_CLOSE_WINDOW request both come here: the overview's close sends one
 * (xdotool windowquit sends _NET_CLOSE_WINDOW when a window manager runs), as
 * does wmctrl -c (Sync Sprint 12 S12-12). */
void
closeclient(Client *c)
{
	if (!sendevent(c, wmatom[WMDelete])) {
		XGrabServer(dpy);
		XSetErrorHandler(xerrordummy);
		XSetCloseDownMode(dpy, DestroyAll);
		XKillClient(dpy, c->cw.win);
		XSync(dpy, False);
		XSetErrorHandler(xerror);
		XUngrabServer(dpy);
	}
}

void
manage(Window w, XWindowAttributes *wa)
{
	Client *c, *t = NULL, *term = NULL, *shown;
	Window trans = None;
	XWindowChanges wc;
	int rulefullscreen = 0;

	c = ecalloc(1, sizeof(Client));
	c->cw.win = w;
	c->pid = winpid(w);

	c->x = c->oldx = wa->x;
	c->y = c->oldy = wa->y;
	c->w = c->oldw = wa->width;
	c->h = c->oldh = wa->height;
	c->oldbw = wa->border_width;
	c->cfact = 1.0;

	#if SHOWWINICON
	updateicon(c);
	#endif
	updatetitle(c);
	updateclass(c);
	if (XGetTransientForHint(dpy, w, &trans) && (t = wintoclient(trans))) {
		c->mon = t->mon;
		c->tags = t->tags;
		c->cw.rulefullscreenapplied = 1; /* a transient follows its parent */
	} else {
		c->mon = selmon;
		rulefullscreen = applyrules(c);
		term = termforwin(c);
	}

	if (c->x + WIDTH(c) > c->mon->wx + c->mon->ww)
		c->x = c->mon->wx + c->mon->ww - WIDTH(c);
	if (c->y + HEIGHT(c) > c->mon->wy + c->mon->wh)
		c->y = c->mon->wy + c->mon->wh - HEIGHT(c);
	c->x = MAX(c->x, c->mon->mx);
	c->y = MAX(c->y, c->mon->wy);
	c->bw = dyn_borderpx;

	wc.border_width = c->bw;
	XConfigureWindow(dpy, w, CWBorderWidth, &wc);
	XSetWindowBorder(dpy, w, scheme[SchemeNorm][ColBorder].pixel);
	configure(c);
	updatewindowtype(c);
	updatesizehints(c);
	updatewmhints(c);
	if (!fs_active(c->cw.fsmode)) {
		/* Centered in the area the bar leaves, not on the whole monitor, so a window
		 * as tall as that area sits right below the bar instead of half over it. */
		c->x = MAX(c->mon->wx, c->mon->wx + (c->mon->ww - WIDTH(c)) / 2);
		c->y = MAX(c->mon->wy, c->mon->wy + (c->mon->wh - HEIGHT(c)) / 2);
	}
	XSelectInput(dpy, w, EnterWindowMask|FocusChangeMask|PropertyChangeMask|StructureNotifyMask);
	grabbuttons(c, 0);
	if (!c->isfloating)
		c->isfloating = trans != None || c->isfixed;
	if (c->isfloating)
		XRaiseWindow(dpy, c->cw.win);
	attachbottom(c);
	attachstack(c);
	updateclientlist();
	XMoveResizeWindow(dpy, c->cw.win, c->x + 2 * sw, c->y, c->w, c->h);
	setclientstate(c, NormalState);
	setclientdesktop(c);
	if (c->mon == selmon)
		unfocus(selmon->sel, 0);
	c->mon->sel = c;
	arrange(c->mon);
	XMapWindow(dpy, c->cw.win);
	/* After a swallow the terminal's client shows the new window. */
	shown = c;
	if (term && swallow(term, c))
		shown = term;
	if (rulefullscreen)
		applyfullscreenrule(shown, rulefullscreen);
	focus(NULL);
	holdkeys_mapped(c);
}

/* A dock's strut changed: it becomes a bar when it reserves space, and stops
 * being one when it no longer does (#322). */
void
strutchanged(Window win)
{
	XWindowAttributes wa;
	Monitor *m;

	if (!XGetWindowAttributes(dpy, win, &wa) || wa.map_state != IsViewable)
		return;
	for (m = mons; m && m->barwin != win; m = m->next);
	if (isaltbar(win, &wa))
		managealtbar(win, &wa);
	else if (m)
		unmanagealtbar(win);
}

void
managealtbar(Window win, XWindowAttributes *wa)
{
	int changed;
	Monitor *m;
	if (!(m = recttomon(wa->x, wa->y, wa->width, wa->height)))
		return;

	changed = updatealtbar(m, win, wa);

	if (changed)
		arrange(m);
	XSelectInput(dpy, win, EnterWindowMask|FocusChangeMask|PropertyChangeMask|StructureNotifyMask|ExposureMask);
	XMoveResizeWindow(dpy, win, wa->x, wa->y, wa->width, wa->height);
	XRaiseWindow(dpy, win);
	XMapWindow(dpy, win);
	updateclientlist();
	if (!m->traywin && trayscanpending)
		scantray();
}

/* Whether WIN reserves space at the top or bottom of the screen, by the EWMH
 * strut a panel sets for its exclusive zone (Quickshell's exclusiveZone sets
 * _NET_WM_STRUT_PARTIAL and _NET_WM_STRUT). */
int
hasbarstrut(Window win)
{
	Atom props[2] = { netatom[NetWMStrutPartial], netatom[NetWMStrut] };
	Atom type;
	int format, res = 0;
	unsigned long n, after;
	unsigned char *data;
	size_t i;

	for (i = 0; i < LENGTH(props); i++) {
		data = NULL;
		if (XGetWindowProperty(dpy, win, props[i], 0L, 12L, False, XA_CARDINAL,
		                       &type, &format, &n, &after, &data) != Success || !data)
			continue;
		if (type == XA_CARDINAL && format == 32 && n >= 4) {
			long *v = (long *)data; /* left, right, top, bottom, ... */
			res = v[2] > 0 || v[3] > 0;
			XFree(data);
			return res;
		}
		XFree(data);
	}
	return 0;
}

/* A bar is a dock that reserves space at the top or bottom of its screen: the
 * panel declares itself so (#322). dwm used to take any window of class
 * "quickshell", or any dock wider than tall, and then chose between them by
 * width: a banner or an OSD from the shell could take the bar's place. */
int
isaltbar(Window win, XWindowAttributes *wa)
{
	if (wa && wa->override_redirect)
		return 0;
	return isdock(win) && hasbarstrut(win);
}

int
isdock(Window win)
{
	return getwinatomprop(win, netatom[NetWMWindowType]) == netatom[NetWMWindowTypeDock];
}

/* A dock that is not a bar (a notice, a banner) is shown, not managed: it is
 * no window to tile or focus. Its properties are watched, so it becomes the
 * bar if it reserves space later (#322). */
/* A dock dwm leaves unmanaged is still watched, for the strut it may set or
 * clear later (strutchanged()): the one rule for every such dock, whether it
 * maps now or was there at scan time. */
static void
watchdock(Window win)
{
	XSelectInput(dpy, win, PropertyChangeMask);
}

void
leavedock(Window win)
{
	watchdock(win);
	XMapWindow(dpy, win);
	XRaiseWindow(dpy, win);
}

int
istransientforbar(Window win)
{
	Window trans;
	XWindowAttributes wa;

	return XGetTransientForHint(dpy, win, &trans)
		&& XGetWindowAttributes(dpy, trans, &wa)
		&& !wa.override_redirect
		&& isaltbar(trans, &wa);
}

void
managetray(Window win, XWindowAttributes *wa)
{
	Monitor *m;
	if (!(m = recttomon(wa->x, wa->y, wa->width, wa->height)))
		return;

	m->traywin = win;
	m->tx = wa->x;
	m->tw = wa->width;
	updatebarpos(m);
	arrange(m);
	XSelectInput(dpy, win, EnterWindowMask|FocusChangeMask|PropertyChangeMask|StructureNotifyMask);
	XMoveResizeWindow(dpy, win, wa->x, wa->y, wa->width, wa->height);
	XMapWindow(dpy, win);
	updateclientlist();
}

void
mappingnotify(XEvent *e)
{
	XMappingEvent *ev = &e->xmapping;

	XRefreshKeyboardMapping(ev);
	if (ev->request == MappingKeyboard)
		grabkeys();
}

void
mapnotify(XEvent *e)
{
	XMapEvent *ev = &e->xmap;

	if (wintotitleclient(ev->window))
		return;
	trayscanpending = 1;
	trackoverridewindow(ev->window);
	restackprioritywindows();
}

void
maprequest(XEvent *e)
{
	static XWindowAttributes wa;
	XMapRequestEvent *ev = &e->xmaprequest;
	if (!XGetWindowAttributes(dpy, ev->window, &wa) || wa.override_redirect)
		return;
	if (isaltbar(ev->window, &wa))
		managealtbar(ev->window, &wa);
	else if (isdock(ev->window))
		leavedock(ev->window);
	else if (!wintoclient(ev->window))
		manage(ev->window, &wa);
}

void
monocle(Monitor *m)
{
	int w, h, x, y;
	Client *c;

	for (c = nexttiled(m->clients); c; c = nexttiled(c->next)) {
		x = m->wx;
		y = m->wy;
		w = m->ww - 2 * c->bw;
		h = m->wh - 2 * c->bw;
		applysizehints(c, &x, &y, &w, &h, 0);
		resizeclient(c, x, y, w, h);
	}
}

void
motionnotify(XEvent *e)
{
	static Monitor *mon = NULL;
	Monitor *m;
	XMotionEvent *ev = &e->xmotion;

	if (ev->window != root)
		return;
	if ((m = recttomon(ev->x_root, ev->y_root, 1, 1)) != mon && mon) {
		unfocus(selmon->sel, 1);
		selmon = m;
		focus(NULL);
	}
	mon = m;
}

void
moveorplace(const Arg *arg) {
	if ((!selmon->lt[selmon->sellt]->arrange || (selmon->sel && selmon->sel->isfloating)))
		movemouse(arg);
	else
		placemouse(arg);
}

void
movemouse(const Arg *arg)
{
	int x, y, ocx, ocy, nx, ny;
	Client *c;
	Monitor *m;
	XEvent ev;
	Time lasttime = 0;

	if (!(c = selmon->sel))
		return;
	if (fs_covers(c->cw.fsmode))
		return;
	restack(selmon);
	nx = ocx = c->x;
	ny = ocy = c->y;
	if (XGrabPointer(dpy, root, False, MOUSEMASK, GrabModeAsync, GrabModeAsync,
		None, cursor[CurMove]->cursor, CurrentTime) != GrabSuccess)
		return;
	if (!getrootptr(&x, &y))
		return;
	do {
		XMaskEvent(dpy, MOUSEMASK|ExposureMask|SubstructureRedirectMask, &ev);
		switch(ev.type) {
		case ConfigureRequest:
		case Expose:
		case MapRequest:
			handler[ev.type](&ev);
			break;
		case MotionNotify:
			if ((ev.xmotion.time - lasttime) <= (1000 / refresh_rate))
				continue;
			lasttime = ev.xmotion.time;

			nx = ocx + (ev.xmotion.x - x);
			ny = ocy + (ev.xmotion.y - y);
			if (abs(selmon->wx - nx) < (int)dyn_snap)
				nx = selmon->wx;
			else if (abs((selmon->wx + selmon->ww) - (nx + WIDTH(c))) < (int)dyn_snap)
				nx = selmon->wx + selmon->ww - WIDTH(c);
			if (abs(selmon->wy - ny) < (int)dyn_snap)
				ny = selmon->wy;
			else if (abs((selmon->wy + selmon->wh) - (ny + HEIGHT(c))) < (int)dyn_snap)
				ny = selmon->wy + selmon->wh - HEIGHT(c);
			if (!c->isfloating && selmon->lt[selmon->sellt]->arrange
			&& (abs(nx - c->x) > (int)dyn_snap || abs(ny - c->y) > (int)dyn_snap))
				setfloating(selmon->sel, 0);
			if (!selmon->lt[selmon->sellt]->arrange || c->isfloating)
				resize(c, nx, ny, c->w, c->h, 1);
			break;
		}
	} while (ev.type != ButtonRelease);
	XUngrabPointer(dpy, CurrentTime);
	if ((m = recttomon(c->x, c->y, c->w, c->h)) != selmon) {
		sendmon(c, m);
		updateclientlist();
		selmon = m;
		focus(NULL);
	}
}

void
movestack(const Arg *arg) {
	Client *c = NULL, *p = NULL, *pc = NULL, *i;

	if (!selmon->sel)
		return;

	if(arg->i > 0) {

		for(c = selmon->sel->next; c && (!ISVISIBLE(c) || c->isfloating); c = c->next);
		if(!c)
			for(c = selmon->clients; c && (!ISVISIBLE(c) || c->isfloating); c = c->next);

	}
	else {

		for(i = selmon->clients; i != selmon->sel; i = i->next)
			if(ISVISIBLE(i) && !i->isfloating)
				c = i;
		if(!c)
			for(; i; i = i->next)
				if(ISVISIBLE(i) && !i->isfloating)
					c = i;
	}

	for(i = selmon->clients; i && (!p || !pc); i = i->next) {
		if(i->next == selmon->sel)
			p = i;
		if(i->next == c)
			pc = i;
	}

	if(c && c != selmon->sel) {
		Client *temp = selmon->sel->next==c?selmon->sel:selmon->sel->next;
		selmon->sel->next = c->next==selmon->sel?c:c->next;
		c->next = temp;

		if(p && p != c)
			p->next = c;
		if(pc && pc != selmon->sel)
			pc->next = selmon->sel;

		if(selmon->sel == selmon->clients)
			selmon->clients = c;
		else if(c == selmon->clients)
			selmon->clients = selmon->sel;

		arrange(selmon);
	}
}

Client *
nexttiled(Client *c)
{
	for (; c && (c->isfloating || !ISVISIBLE(c)); c = c->next);
	return c;
}

int
noborder(Client *c)
{
	int monocle_layout = 0;

	if (&monocle == c->mon->lt[c->mon->sellt]->arrange)
		monocle_layout = 1;

	if (!monocle_layout && (nexttiled(c->mon->clients) != c || nexttiled(c->next)))
		return 0;

	if (c->isfloating)
		return 0;

	if (!c->mon->lt[c->mon->sellt]->arrange)
		return 0;

	if (fs_covers(c->cw.fsmode))
		return 0;

	return 1;
}

void
placemouse(const Arg *arg)
{
	int x, y, px, py, ocx, ocy, nx = -9999, ny = -9999, freemove = 0;
	Client *c, *r = NULL, *at, *prevr;
	Monitor *m;
	XEvent ev;
	XWindowAttributes wa;
	Time lasttime = 0;
	int attachmode, prevattachmode;
	attachmode = prevattachmode = -1;

	if (!(c = selmon->sel) || !c->mon->lt[c->mon->sellt]->arrange)
		return;
	if (fs_active(c->cw.fsmode))
		return;
	restack(selmon);
	prevr = c;
	if (XGrabPointer(dpy, root, False, MOUSEMASK, GrabModeAsync, GrabModeAsync,
		None, cursor[CurMove]->cursor, CurrentTime) != GrabSuccess)
		return;

	c->isfloating = 0;
	// c->beingmoved = 1;

	XGetWindowAttributes(dpy, c->cw.win, &wa);
	ocx = wa.x;
	ocy = wa.y;

	if (!getrootptr(&x, &y))
		return;

	do {
		XMaskEvent(dpy, MOUSEMASK|ExposureMask|SubstructureRedirectMask, &ev);
		switch (ev.type) {
		case ConfigureRequest:
		case Expose:
		case MapRequest:
			handler[ev.type](&ev);
			break;
		case MotionNotify:
			if ((ev.xmotion.time - lasttime) <= (1000 / refresh_rate))
				continue;
			lasttime = ev.xmotion.time;

			nx = ocx + (ev.xmotion.x - x);
			ny = ocy + (ev.xmotion.y - y);

			if (!freemove && (abs(nx - ocx) > (int)dyn_snap || abs(ny - ocy) > (int)dyn_snap))
				freemove = 1;

			if (freemove)
				XMoveWindow(dpy, c->cw.win, nx, ny);

			if ((m = recttomon(ev.xmotion.x, ev.xmotion.y, 1, 1)) && m != selmon)
				selmon = m;

			if (arg->i == 1) {
				px = nx + wa.width / 2;
				py = ny + wa.height / 2;
			} else {
				px = ev.xmotion.x;
				py = ev.xmotion.y;
			}

			r = recttoclient(px, py, 1, 1);

			if (!r || r == c)
				break;

			if ((((float)(r->y + r->h - py) / r->h) > ((float)(r->x + r->w - px) / r->w)
			    	&& (abs(r->y - py) < r->h / 2)) || (abs(r->x - px) < r->w / 2))
				attachmode = 1;
			else
				attachmode = 0;

			if ((r && r != prevr) || (attachmode != prevattachmode)) {
				detachstack(c);
				detach(c);
				if (c->mon != r->mon) {
					arrangemon(c->mon);
					c->tags = r->mon->tagset[r->mon->seltags];
				}

				c->mon = r->mon;
				r->mon->sel = r;

				if (attachmode) {
					if (r == r->mon->clients)
						attach(c);
					else {
						for (at = r->mon->clients; at->next != r; at = at->next);
						c->next = at->next;
						at->next = c;
					}
				} else {
					c->next = r->next;
					r->next = c;
				}

				attachstack(c);
				arrangemon(r->mon);
				prevr = r;
				prevattachmode = attachmode;
			}
			break;
		}
	} while (ev.type != ButtonRelease);
	XUngrabPointer(dpy, CurrentTime);

	if ((m = recttomon(ev.xmotion.x, ev.xmotion.y, 1, 1)) && m != c->mon) {
		detach(c);
		detachstack(c);
		arrangemon(c->mon);
		c->mon = m;
		c->tags = m->tagset[m->seltags];
		attach(c);
		attachstack(c);
		selmon = m;
	}

	focus(c);
	// c->beingmoved = 0;

	if (nx != -9999)
		resize(c, nx, ny, c->w, c->h, 0);
	arrangemon(c->mon);
}

void
pop(Client *c)
{
	detach(c);
	attach(c);
	focus(c);
	arrange(c->mon);
}

void
propertynotify(XEvent *e)
{
	Client *c;
	OverrideWindow *ow;
	Window trans;
	XPropertyEvent *ev = &e->xproperty;

	for (ow = overridewindows; ow && ow->win != ev->window; ow = ow->next);
	if (ow && (ev->atom == netatom[NetWMState]
	    || ev->atom == netatom[NetWMWindowType]
	    || ev->atom == XA_WM_CLASS || ev->atom == XA_WM_NAME
	    || ev->atom == netatom[NetWMName]
	    || ev->atom == XA_WM_TRANSIENT_FOR)) {
		updateoverridewindow(ev->window);
		restackprioritywindows();
	}
	if ((ev->window == root) && (ev->atom == XA_WM_NAME)) {
		updatestatus();
	} else if ((ev->window == root) && (ev->atom == XA_RESOURCE_MANAGER)) {
		updatedpi(0);
	} else if ((ev->window == root) && (ev->atom == netatom[NetDwmSetLayout])) {
		if (ev->state == PropertyNewValue)
			applylayoutrequest();
	} else if ((ev->window == root) && (ev->atom == netatom[NetDwmSetKeyboardGroup])) {
		if (ev->state == PropertyNewValue)
			applykeyboardrequest();
	} else if (barfocus && ev->window == barfocus && ev->atom == XA_WM_HINTS) {
		/* The panel no longer takes input: it let the keyboard go. */
		if (!baracceptsfocus(ev->window))
			releasebar();
	} else if ((ev->atom == netatom[NetWMStrutPartial] || ev->atom == netatom[NetWMStrut])
	           && !wintoclient(ev->window)) {
		strutchanged(ev->window);
	} else if (ev->state == PropertyDelete) {
		return;
	} else if ((c = wintoclient(ev->window))) {
		switch(ev->atom) {
		default: break;
		case XA_WM_TRANSIENT_FOR:
			if (!c->isfloating && (XGetTransientForHint(dpy, c->cw.win, &trans)) &&
				(c->isfloating = (wintoclient(trans)) != NULL))
				arrange(c->mon);
			break;
		case XA_WM_NORMAL_HINTS:
			updatesizehints(c);
			break;
		case XA_WM_HINTS:
			updatewmhints(c);
			// drawbars();
			break;
		case XA_WM_CLASS:
			updateclass(c);
			break;
		}
		if (ev->atom == XA_WM_NAME || ev->atom == netatom[NetWMName]) {
			updatetitle(c);
			if (applytitlerules(c)) {
				arrange(c->mon);
				restackprioritywindows();
			}
			// if (c == c->mon->sel)
			//	drawbar(c->mon);
		}
		#if SHOWWINICON
		else if (ev->atom == netatom[NetWMIcon]) {
			updateicon(c);
			// if (c == c->mon->sel)
			//	drawbar(c->mon);
		}
		#endif
	}
}

void
quit(const Arg *arg)
{
	running = 0;
}

Client *
recttoclient(int x, int y, int w, int h)
{
	Client *c, *r = NULL;
	int a, area = 0;

	for (c = nexttiled(selmon->clients); c; c = nexttiled(c->next)) {
		if ((a = INTERSECTC(x, y, w, h, c)) > area) {
			area = a;
			r = c;
		}
	}
	return r;
}

Monitor *
recttomon(int x, int y, int w, int h)
{
	Monitor *m, *r = selmon;
	int a, area = 0;

	for (m = mons; m; m = m->next)
		if ((a = INTERSECT(x, y, w, h, m)) > area) {
			area = a;
			r = m;
		}
	return r;
}

void
resize(Client *c, int x, int y, int w, int h, int interact)
{
	if (applysizehints(c, &x, &y, &w, &h, interact))
		resizeclient(c, x, y, w, h);
}

void
resizeclient(Client *c, int x, int y, int w, int h)
{
	XWindowChanges wc;

	c->oldx = c->x; c->x = wc.x = x;
	c->oldy = c->y; c->y = wc.y = y;
	c->oldw = c->w; c->w = wc.width = w;
	c->oldh = c->h; c->h = wc.height = h;
	wc.border_width = c->bw;
	if (noborder(c) && enable_noborder) {
		wc.width += c->bw * 2;
		wc.height += c->bw * 2;
		wc.border_width = 0;
	}
	XConfigureWindow(dpy, c->cw.win, CWX|CWY|CWWidth|CWHeight|CWBorderWidth, &wc);
	configure(c);
	updatetitlebar(c);
	XSync(dpy, False);
}

void
resizemouse(const Arg *arg)
{
	int ocx, ocy, nw, nh, nx, ny;
	int opx, opy, och, ocw;
	int horizcorner, vertcorner;
	unsigned int dui;
	Window dummy;
	Client *c;
	Monitor *m;
	XEvent ev;
	Time lasttime = 0;

	if (!(c = selmon->sel))
		return;
	if (fs_covers(c->cw.fsmode))
		return;
	if (!c->isfloating && selmon->lt[selmon->sellt]->arrange == tile
	&& resizetiledmouse(arg))
		return;
	restack(selmon);
	nx = ocx = c->x;
	ny = ocy = c->y;
	nh = c->h;
	nw = c->w;
	och = c->h;
	ocw = c->w;
	if (!XQueryPointer(dpy, c->cw.win, &dummy, &dummy, &opx, &opy, &nx, &ny, &dui))
		return;
	horizcorner = nx < c->w / 2;
	vertcorner  = ny < c->h / 2;
	if (XGrabPointer(dpy, root, False, MOUSEMASK, GrabModeAsync, GrabModeAsync,
		None, cursor[horizcorner | (vertcorner << 1)]->cursor, CurrentTime) != GrabSuccess)
		return;
	do {
		XMaskEvent(dpy, MOUSEMASK|ExposureMask|SubstructureRedirectMask, &ev);
		switch(ev.type) {
		case ConfigureRequest:
		case Expose:
		case MapRequest:
			handler[ev.type](&ev);
			break;
		case MotionNotify:
			if ((ev.xmotion.time - lasttime) <= (1000 / refresh_rate))
				continue;
			lasttime = ev.xmotion.time;

			nx = horizcorner ? (ocx + ev.xmotion.x - opx) : c->x;
			ny = vertcorner ? (ocy + ev.xmotion.y - opy) : c->y;
			nw = MAX(horizcorner ? (ocx + ocw - nx) : (ocw + (ev.xmotion.x - opx)), 1);
			nh = MAX(vertcorner ? (ocy + och - ny) : (och + (ev.xmotion.y - opy)), 1);
			if (c->mon->wx + nw >= selmon->wx && c->mon->wx + nw <= selmon->wx + selmon->ww
			&& c->mon->wy + nh >= selmon->wy && c->mon->wy + nh <= selmon->wy + selmon->wh)
			{
				if (!c->isfloating && selmon->lt[selmon->sellt]->arrange
				&& (abs(nw - c->w) > (int)dyn_snap || abs(nh - c->h) > (int)dyn_snap)) {
					setfloating(selmon->sel, 0);
				}
			}
			if (!selmon->lt[selmon->sellt]->arrange || c->isfloating) {
				resize(c, nx, ny, nw, nh, 1);
			}
			break;
		}
	} while (ev.type != ButtonRelease);
	XUngrabPointer(dpy, CurrentTime);
	while (XCheckMaskEvent(dpy, EnterWindowMask, &ev));
	if ((m = recttomon(c->x, c->y, c->w, c->h)) != selmon) {
		sendmon(c, m);
		selmon = m;
		focus(NULL);
	}
}

static int
resizetiledmouse(const Arg *arg)
{
	int group_clients, index, n, opx, opy, px, py, horizcorner, vertcorner;
	int horizontal_split, gap;
	float initial_cfact, group_facts;
	unsigned int dui;
	Window dummy;
	Client *c, *it;
	XEvent ev;
	Time lasttime = 0;

	(void)arg;
	if (!(c = selmon->sel))
		return 0;

	for (n = 0, index = -1, it = nexttiled(selmon->clients); it; it = nexttiled(it->next), n++) {
		if (it == c)
			index = n;
	}
	if (index < 0)
		return 0;
	gap = tilegap(selmon, (unsigned int)n);
	if (!XQueryPointer(dpy, c->cw.win, &dummy, &dummy, &opx, &opy, &px, &py, &dui))
		return 0;

	horizcorner = px < c->w / 2;
	vertcorner = py < c->h / 2;
	horizontal_split = n > selmon->nmaster && selmon->nmaster > 0
		&& ((index < selmon->nmaster && !horizcorner)
			|| (index >= selmon->nmaster && horizcorner));
	initial_cfact = c->cfact;
	group_facts = 0.0f;
	group_clients = 0;
	for (int i = 0; (it = nexttiled(i ? it->next : selmon->clients)); i++) {
		if ((index < selmon->nmaster && i < selmon->nmaster)
		|| (index >= selmon->nmaster && i >= selmon->nmaster)) {
			group_facts += it->cfact;
			group_clients++;
		}
	}
	if (!horizontal_split && group_clients < 2)
		return 0;

	if (XGrabPointer(dpy, root, False, MOUSEMASK, GrabModeAsync, GrabModeAsync,
		None, cursor[horizcorner | (vertcorner << 1)]->cursor, CurrentTime) != GrabSuccess)
		return 0;
	do {
		XMaskEvent(dpy, MOUSEMASK|ExposureMask|SubstructureRedirectMask, &ev);
		switch (ev.type) {
		case ConfigureRequest:
		case Expose:
		case MapRequest:
			handler[ev.type](&ev);
			break;
		case MotionNotify:
			if ((ev.xmotion.time - lasttime) <= (1000 / refresh_rate))
				continue;
			lasttime = ev.xmotion.time;
			if (horizontal_split) {
				/* tile()'s master edge: wx + gap + (ww - 3 gap) * mfact. */
				float f = (float)(ev.xmotion.x - selmon->wx - gap)
					/ (float)(selmon->ww - 3 * gap);
				if (f >= 0.05f && f <= 0.95f)
					selmon->mfact = selmon->pertag->mfacts[selmon->pertag->curtag] = f;
			}
			if (group_facts > 0.0f) {
				float delta = ((float)(ev.xmotion.y - opy) / (float)selmon->wh) * group_facts;
				float f = initial_cfact + (vertcorner ? -delta : delta);
				if (f < 0.25f)
					f = 0.25f;
				else if (f > 4.0f)
					f = 4.0f;
				c->cfact = f;
			}
			arrange(selmon);
			break;
		}
	} while (ev.type != ButtonRelease);
	XUngrabPointer(dpy, CurrentTime);
	while (XCheckMaskEvent(dpy, EnterWindowMask, &ev));
	return 1;
}

void
restack(Monitor *m)
{
	Client *c;
	XEvent ev;
	Window sibling;
	XWindowChanges wc;

	// drawbar(m);
	if (!m->sel) {
		restackprioritywindows();
		return;
	}
	/* The selected window may have been tiled, or left fullscreen, without a
	 * change of the focus: a full-size shell window goes behind it as it is now. */
	if (ISVISIBLE(m->sel))
		stepcovers(m->sel);
	if (restackraisesselected(m))
		XRaiseWindow(dpy, m->sel->cw.win);
	if (m->lt[m->sellt]->arrange) {
		sibling = m->barwin;
		wc.stack_mode = Below;
		for (c = m->stack; c; c = c->snext)
			if (!c->isfloating && ISVISIBLE(c)) {
				if (sibling == None) {
					XLowerWindow(dpy, c->cw.win);
				} else {
					wc.sibling = sibling;
					XConfigureWindow(dpy, c->cw.win, CWSibling|CWStackMode, &wc);
				}
				sibling = c->cw.win;
			}
	}
	restackprioritywindows();
	XSync(dpy, False);
	while (XCheckMaskEvent(dpy, EnterWindowMask, &ev));
}

int
isvisiblefullscreen(Client *c)
{
	return fs_covers(c->cw.fsmode) && ISVISIBLE(c);
}

int
monitorhasfullscreen(Monitor *m)
{
	Client *c;

	for (c = m->clients; c; c = c->next)
		if (isvisiblefullscreen(c))
			return 1;
	return 0;
}

void
raisefullscreenclients(Client *c)
{
	if (!c)
		return;
	raisefullscreenclients(c->snext);
	if (isvisiblefullscreen(c))
		XRaiseWindow(dpy, c->cw.win);
}

/* Whether restack() raises the selected client of m: it is floating, or the
 * layout is the floating one. raiseselectedclient() must agree with this. */
int
restackraisesselected(Monitor *m)
{
	return m->sel && !m->sel->behind
		&& (m->sel->isfloating || !m->lt[m->sellt]->arrange);
}

void
restackprioritywindows(void)
{
	int revert;
	Monitor *m;
	OverrideWindow *ow;
	Window focused;

	for (m = mons; m; m = m->next)
		lowercovers(m->stack);
	for (m = mons; m; m = m->next)
		raisefloatingclients(m->stack);
	for (m = mons; m; m = m->next)
		raiseselectedclient(m);
	for (m = mons; m; m = m->next)
		raisealwaysontopclients(m->stack);
	for (m = mons; m; m = m->next)
		if (!monitorhasfullscreen(m)) {
			if (m->barwin)
				XRaiseWindow(dpy, m->barwin);
			if (m->traywin)
				XRaiseWindow(dpy, m->traywin);
		}
	for (ow = overridewindows; ow; ow = ow->next)
		if (ow->raise)
			XRaiseWindow(dpy, ow->win);
	for (m = mons; m; m = m->next)
		raisefullscreenclients(m->stack);
	/* Above real fullscreen: only unmanaged overlays a rule names (#497). */
	for (ow = overridewindows; ow; ow = ow->next)
		if (ow->alwaysontop)
			XRaiseWindow(dpy, ow->win);
	restacktitlebars();
	if (XGetInputFocus(dpy, &focused, &revert))
		focusfullscreenforoverride(focused);
}

/* The shell's full-size windows, Settings and System health, are always on top
 * and fill the area below the panel, so nothing else could be seen while one
 * was open, the update terminal Settings opens included (#643). Such a window
 * is in front only until another one is chosen: opened, clicked, or focused
 * with a key. It then steps back: behind a floating window as any floating
 * window does, and behind a tiled one under all the others. Chosen again, it is
 * in front. This needs no rule, so a window-rules.toml from before it works. */
enum { BehindNone, BehindFloating, BehindAll };

/* The shell's windows have no WM_CLASS: their titles tell them, as in the
 * rules. Nine tenths each way: the exact size depends on the panel's height. */
int
iscover(Client *c)
{
	return c->alwaysontop && c->isfloating && !fs_active(c->cw.fsmode)
		&& !strncmp(c->name, "dwm ", 4)
		&& c->w * 10 >= c->mon->ww * 9 && c->h * 10 >= c->mon->wh * 9;
}

int
isontop(Client *c)
{
	return (c->alwaysontop || c->cw.ewmhabove) && !c->behind;
}

/* The full-size shell window in front on M, if there is one. */
Client *
frontcover(Monitor *m)
{
	Client *c;

	for (c = m->clients; c; c = c->next)
		if (!c->behind && ISVISIBLE(c) && iscover(c))
			return c;
	return NULL;
}

/* C was given the focus: brings it forward when it had stepped back, and steps
 * the full-size shell windows on its monitor back behind it. Not for a window
 * that is on top itself: the shell's own prompts open over Settings. Returns
 * whether anything has to be restacked. */
int
stepcovers(Client *c)
{
	Client *w;
	int behind, changed = c->behind != BehindNone;

	c->behind = BehindNone;
	if (isontop(c))
		return changed;
	behind = c->isfloating ? BehindFloating : BehindAll;
	for (w = c->mon->clients; w; w = w->next)
		if (w != c && w->behind < behind && ISVISIBLE(w) && (w->behind || iscover(w))) {
			w->behind = behind;
			changed = 1;
		}
	return changed;
}

void
lowercovers(Client *c)
{
	for (; c; c = c->snext)
		if (c->behind == BehindAll && ISVISIBLE(c))
			XLowerWindow(dpy, c->cw.win);
}

void
raisealwaysontopclients(Client *c)
{
	if (!c)
		return;
	raisealwaysontopclients(c->snext);
	if (isontop(c) && ISVISIBLE(c))
		XRaiseWindow(dpy, c->cw.win);
}

void
raisefloatingclients(Client *c)
{
	if (!c)
		return;
	raisefloatingclients(c->snext);
	if (c->isfloating && ISVISIBLE(c) && c->behind != BehindAll
	    && !isontop(c) && !isvisiblefullscreen(c))
		XRaiseWindow(dpy, c->cw.win);
}

void
raiseselectedclient(Monitor *m)
{
	Client *c;

	if (!m || !(c = m->sel) || !ISVISIBLE(c))
		return;
	if (isontop(c) || isvisiblefullscreen(c))
		return;
	/* Only where restack() itself raises the selected client, so that it is not
	 * left under the floating clients raised just before it. A tiled selected
	 * client stays below floating clients and below popups an application
	 * raised itself. */
	if (!restackraisesselected(m))
		return;
	XRaiseWindow(dpy, c->cw.win);
}

/* Keys typed right after a hold_keys binding (the launcher's Super+R) belong
 * to the window it opens, which maps tens of milliseconds later (#391). Until
 * then they would go to the window that has the focus, a terminal say. So the
 * binding's passive grab is synchronous (grabkeys), and keypress turns it into
 * an active synchronous grab here: the X server queues key events instead of
 * delivering them, from the moment the key went down, however long dwm takes
 * to see it. When a window whose title, class or instance
 * contains the hold_keys text maps, manage() has focused it, and releasing
 * the grab lets the server deliver the queued events, as real events in
 * their order, through the passive grabs (dwm's own hotkeys) and the focus.
 * Nothing is replayed by hand, so nothing is reordered, lost or synthetic.
 * HOLDKEYS_MS bounds the hold: a window that never maps gets the keys where
 * they would have gone without it, late. */
static int
holdkeys_matches(const Client *c)
{
	return strstr(c->name, holdkeys_for) || strstr(c->cw.class, holdkeys_for)
	       || strstr(c->cw.instance, holdkeys_for);
}

static void
holdkeys_start(const char *what)
{
	Monitor *m;
	Client *c;

	if (holdkeys_active)
		return;
	copystr(holdkeys_for, sizeof(holdkeys_for), what);
	/* Already open: the binding closes it, so nothing will map. */
	for (m = mons; m; m = m->next)
		for (c = m->clients; c; c = c->next)
			if (holdkeys_matches(c))
				return;
	if (clock_gettime(CLOCK_MONOTONIC, &holdkeys_deadline) != 0)
		return;
	/* Another client's grab (AlreadyGrabbed, Frozen): keys go as they did. */
	if (XGrabKeyboard(dpy, root, False, GrabModeAsync, GrabModeSync, CurrentTime)
	    != GrabSuccess) {
		fprintf(stderr, "dwm: hold_keys: the keyboard is grabbed elsewhere; keys are not held\n");
		return;
	}
	holdkeys_deadline.tv_sec += HOLDKEYS_MS / 1000;
	holdkeys_deadline.tv_nsec += (long)(HOLDKEYS_MS % 1000) * 1000000L;
	if (holdkeys_deadline.tv_nsec >= 1000000000L) {
		holdkeys_deadline.tv_sec++;
		holdkeys_deadline.tv_nsec -= 1000000000L;
	}
	holdkeys_active = 1;
}

static void
holdkeys_end(void)
{
	if (!holdkeys_active)
		return;
	holdkeys_active = 0;
	XUngrabKeyboard(dpy, CurrentTime);
	XFlush(dpy);
}

/* C has just been managed and focused: the queued keys are its. */
static void
holdkeys_mapped(const Client *c)
{
	if (holdkeys_active && holdkeys_matches(c))
		holdkeys_end();
}

/* For select(): 0 and no timeout without a hold; otherwise 1 and the time left,
 * ending the hold once that has run out. */
static int
holdkeys_timeout(struct timeval *tv)
{
	struct timespec now;
	long long ms;

	if (!holdkeys_active)
		return 0;
	if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
		holdkeys_end();
		return 0;
	}
	ms = (long long)(holdkeys_deadline.tv_sec - now.tv_sec) * 1000
	     + (holdkeys_deadline.tv_nsec - now.tv_nsec) / 1000000L;
	if (ms <= 0) {
		fprintf(stderr, "dwm: hold_keys: no '%s' window within %d ms; keys released\n",
		        holdkeys_for, HOLDKEYS_MS);
		holdkeys_end();
		return 0;
	}
	tv->tv_sec = (time_t)(ms / 1000);
	tv->tv_usec = (suseconds_t)(ms % 1000) * 1000;
	return 1;
}

void
run(void)
{
	XEvent ev;
	int x11_fd = ConnectionNumber(dpy);
	int config_fd, changed;
	fd_set rfds;
	struct timeval tv;

	XSync(dpy, False);
	while (running) {

		while (XPending(dpy)) {
			XNextEvent(dpy, &ev);
			/* An extension's event type is past handler[]. */
			if (ev.type == xkbeventtype)
				xkbnotify(&ev);
			else if (ev.type < LASTEvent && handler[ev.type])
				handler[ev.type](&ev);
		}
		if (!running) break;

		if (runtime_config_take_pending())
			reload_config(1);
		updatemonitorwindows();
		/* Requests made since XPending() last flushed (the two above) would
		 * otherwise wait in Xlib's buffer for the next X event. XPending()
		 * flushes them, as XFlush() did, and says whether events came in
		 * meanwhile: a flush also reads the socket, so they are in Xlib's
		 * queue, and select() would sleep on a socket that has nothing left
		 * to read until some later event (#395, a popup's events arriving
		 * just as the loop above ended). Handle them first. */
		if (XPending(dpy))
			continue;

		FD_ZERO(&rfds);
		FD_SET(x11_fd, &rfds);
		int maxfd = x11_fd;
		config_fd = runtime_config_fd();
		if (config_fd >= 0) {
			FD_SET(config_fd, &rfds);
			if (config_fd > maxfd)
				maxfd = config_fd;
		}
		if (sig_wake_fd[0] >= 0) {
			FD_SET(sig_wake_fd[0], &rfds);
			if (sig_wake_fd[0] > maxfd)
				maxfd = sig_wake_fd[0];
		}

		if (select(maxfd + 1, &rfds, NULL, NULL,
		           holdkeys_timeout(&tv) ? &tv : NULL) < 0) {
			if (errno == EINTR) continue;
			break;
		}
		/* The flags it woke us for are handled at the top of the loop. */
		if (sig_wake_fd[0] >= 0 && FD_ISSET(sig_wake_fd[0], &rfds))
			sig_wake_drain();

		if (config_fd >= 0 && FD_ISSET(config_fd, &rfds)
		    && (changed = runtime_config_poll()))
			reload_config(changed & CONFIG_THEMES);
	}
}

pid_t
runautoscript(const char *script)
{
	char path[PATH_MAX];
	pid_t pid = 0;

	if (!session_script(path, sizeof(path), script))
		return 0;

	if (access(path, X_OK) == 0) {
		pid = fork();
		if (pid == 0) {
			sigset_t mask;

			setsid();

			if (sigprocmask(SIG_SETMASK, NULL, &mask) == 0) {
				sigdelset(&mask, SIGCHLD);
				sigprocmask(SIG_SETMASK, &mask, NULL);
			}
			execl(path, path, (char *)NULL);
			_exit(127);
		}
		if (pid < 0) {
			perror("dwm: cannot launch session script");
			pid = 0;
		}

	}

	return pid;
}

void
runautostart(void)
{
	runautoscript(autostartsh);
}

void
runautostop(void)
{
	const int timeout_ms = 5000;
	const int interval_us = 50000;
	int elapsed_ms = 0;
	int status;
	pid_t result;
	pid_t pid;
	sigset_t mask, oldmask;
	int restore_mask = 0;

	sigemptyset(&mask);
	sigaddset(&mask, SIGCHLD);
	if (sigprocmask(SIG_BLOCK, &mask, &oldmask) == 0)
		restore_mask = 1;

	pid = runautoscript(autostopsh);

	if (pid <= 0)
		goto restore;

	while (elapsed_ms < timeout_ms) {
		result = waitpid(pid, &status, WNOHANG);
		if (result == pid) {
			if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
				fprintf(stderr, "dwm: autostop failed with status %d\n",
					WIFEXITED(status) ? WEXITSTATUS(status) : -1);
			goto restore;
		}
		if (result < 0) {
			if (errno == EINTR)
				continue;

			if (errno == ECHILD)
				goto restore;
			perror("dwm: cannot wait for autostop");
			goto restore;
		}
		usleep(interval_us);
		elapsed_ms += interval_us / 1000;
	}

	fprintf(stderr, "dwm: autostop timed out after %d ms\n", timeout_ms);
	if (kill(-pid, SIGTERM) < 0 && errno == ESRCH)
		kill(pid, SIGTERM);

restore:
	if (restore_mask)
		sigprocmask(SIG_SETMASK, &oldmask, NULL);
}

void
scan(void)
{
	unsigned int i, num;
	Window d1, d2, *wins = NULL;
	/* Transients have to be managed after their parents, hence two passes.
	 * Probing each window once up front rather than once per pass halves the
	 * attribute round-trips and drops a redundant WM_TRANSIENT_FOR fetch for
	 * every window on the display. */
	struct {
		XWindowAttributes wa;
		int probed;
		int transient;
	} *probe;

	if (!XQueryTree(dpy, root, &d1, &d2, &wins, &num))
		return;

	probe = ecalloc(num ? num : 1, sizeof *probe);
	for (i = 0; i < num; i++) {
		if (!XGetWindowAttributes(dpy, wins[i], &probe[i].wa))
			continue;
		probe[i].probed = 1;
		probe[i].transient = XGetTransientForHint(dpy, wins[i], &d1) != 0;
	}

	for (i = 0; i < num; i++) {
		if (!probe[i].probed)
			continue;
		if (probe[i].wa.override_redirect) {
			if (probe[i].wa.map_state == IsViewable)
				trackoverridewindow(wins[i]);
			continue;
		}
		if (probe[i].transient)
			continue;
		if (isaltbar(wins[i], &probe[i].wa))
			managealtbar(wins[i], &probe[i].wa);
		else if (isdock(wins[i]))
			watchdock(wins[i]);
		else if (probe[i].wa.map_state == IsViewable
		|| getstate(wins[i]) == IconicState)
			manage(wins[i], &probe[i].wa);
	}
	for (i = 0; i < num; i++) {
		if (!probe[i].probed || !probe[i].transient)
			continue;
		/* A dock is a bar or left alone, transient or not, as in maprequest(). */
		if (isaltbar(wins[i], &probe[i].wa))
			managealtbar(wins[i], &probe[i].wa);
		else if (isdock(wins[i]))
			watchdock(wins[i]);
		else if (probe[i].wa.map_state == IsViewable
		|| getstate(wins[i]) == IconicState)
			manage(wins[i], &probe[i].wa);
	}

	free(probe);
	XFree(wins);
}

void
scanaltbars(void)
{
	unsigned int i, j, monitorcount, num;
	int pass;
	Monitor *m, *oldm;
	Window d1, d2, *wins = NULL;
	Window *knownbars;
	XWindowAttributes wa;

	for (monitorcount = 0, m = mons; m; m = m->next)
		monitorcount++;
	knownbars = ecalloc(monitorcount ? monitorcount : 1, sizeof(Window));
	for (i = 0, m = mons; m; m = m->next, i++)
		knownbars[i] = m->barwin;

	if (!XQueryTree(dpy, root, &d1, &d2, &wins, &num)) {
		free(knownbars);
		return;
	}

	for (m = mons; m; m = m->next) {
		m->barwin = 0;
		m->bh = 0;
		updatebarpos(m);
	}

	/* The bars already in place first, so one still shown keeps its monitor;
	 * only a monitor that lost its bar takes another (a panel waiting through
	 * a shell reload), whatever their stacking order (#322). */
	for (pass = 0; pass < 2; pass++)
	for (i = 0; i < num; i++) {
		for (j = 0, oldm = mons; oldm && j < monitorcount;
		     oldm = oldm->next, j++)
			if (knownbars[j] == wins[i])
				break;
		if ((pass == 0) != (oldm != NULL))
			continue;
		if (!XGetWindowAttributes(dpy, wins[i], &wa)
		    || wa.override_redirect || wa.map_state != IsViewable
		    || !isaltbar(wins[i], &wa))
			continue;
		m = recttomon(wa.x, wa.y, wa.width, wa.height);
		if (!m || INTERSECT(wa.x, wa.y, wa.width, wa.height, m) <= 0)
			m = oldm;
		if (!m)
			continue;
		updatealtbar(m, wins[i], &wa);
	}
	free(knownbars);
	XFree(wins);
}

void
scantray(void)
{
	unsigned int num;
	Window d1, d2, *wins = NULL;
	XWindowAttributes wa;

	trayscanpending = 0;
	if (XQueryTree(dpy, root, &d1, &d2, &wins, &num)) {
		for (unsigned int i = 0; i < num; i++) {
			if (wmclasscontains(wins[i], traywinclass, alttrayname)) {
				if (!XGetWindowAttributes(dpy, wins[i], &wa))
					break;
				managetray(wins[i], &wa);
			}
		}
	}

	if (wins)
		XFree(wins);
}

void
sendmon(Client *c, Monitor *m)
{
	unsigned int montags;
	int i;

	if (!c || !m || c->mon == m)
		return;
	unfocus(c, 1);
	detach(c);
	detachstack(c);
	c->mon = m;

	updatemonitorcount();
	montags = getmontagmask(m->num);

	if (!(c->tags & montags)) {

		for (i = 0; i < LENGTH(tags); i++) {
			if (montags & (1 << i)) {
				c->tags = 1 << i;
				break;
			}
		}

		if (!(c->tags & montags)) {
			c->tags = m->tagset[m->seltags] ? m->tagset[m->seltags] : 1;
		}
	} else {

		c->tags &= montags;
	}

	setclientdesktop(c);
	attachbottom(c);
	attachstack(c);
	arrange(NULL);
	focus(NULL);
}

static void
ewmh_clear_active_window(void)
{
	XDeleteProperty(dpy, root, netatom[NetActiveWindow]);
}

static void
ewmh_clear_client_list(void)
{
	XDeleteProperty(dpy, root, netatom[NetClientList]);
	clientlistcachevalid = 0;
}

static void
ewmh_replace_root_cardinal(Atom prop, const long *data, int n)
{
	XChangeProperty(dpy, root, prop, XA_CARDINAL, 32, PropModeReplace,
		(unsigned char *)data, n);
}

static void
ewmh_replace_window_cardinal(Window win, Atom prop, const long *data, int n)
{
	XChangeProperty(dpy, win, prop, XA_CARDINAL, 32, PropModeReplace,
		(unsigned char *)data, n);
}

static void
ewmh_set_active_window(Window win)
{
	XChangeProperty(dpy, root, netatom[NetActiveWindow], XA_WINDOW, 32,
		PropModeReplace, (unsigned char *)&win, 1);
}

static void
ewmh_set_desktop_names(void)
{
	XTextProperty text;

	if (Xutf8TextListToTextProperty(dpy, (char **)tags, TAGSLENGTH,
	    XUTF8StringStyle, &text) == Success) {
		XSetTextProperty(dpy, root, &text, netatom[NetDesktopNames]);
		XFree(text.value);
	}
}

void
setclientstate(Client *c, long state)
{
	long data[] = { state, None };

	XChangeProperty(dpy, c->cw.win, wmatom[WMState], wmatom[WMState], 32,
		PropModeReplace, (unsigned char *)data, 2);
}

void
setcurrentdesktop(void){
	updatecurrentdesktop();
}

void setdesktopnames(void){
	ewmh_set_desktop_names();
}

void
setclientdesktop(Client *c)
{
	long data[] = { 0 };
    int i;

    if (!c)
        return;
    /* Unchanged tags publish nothing: every write wakes the status clients
     * watching these properties. Monitor moves still re-check fullscreen. */
    if (c->publishedwin == c->cw.win && c->publishedtags == c->tags) {
        updatefullscreenmonitors();
        return;
    }

    for (i = 0; i < TAGSLENGTH && !(c->tags & (1 << i)); i++);

    if (i < TAGSLENGTH) {
        data[0] = i;
    } else {
        data[0] = 0xFFFFFFFF;
    }

	ewmh_replace_window_cardinal(c->cw.win, netatom[NetWMDesktop], data, 1);
	c->publishedwin = c->cw.win;
	c->publishedtags = c->tags;
	updatefullscreenmonitors();
	data[0] = ++tagupdatesequence;
	ewmh_replace_root_cardinal(dwmtagupdateatom, data, 1);
}

int
sendevent(Client *c, Atom proto)
{
	int n;
	Atom *protocols;
	int exists = 0;
	XEvent ev;

	if (XGetWMProtocols(dpy, c->cw.win, &protocols, &n)) {
		while (!exists && n--)
			exists = protocols[n] == proto;
		XFree(protocols);
	}
	if (exists) {
		ev.type = ClientMessage;
		ev.xclient.window = c->cw.win;
		ev.xclient.message_type = wmatom[WMProtocols];
		ev.xclient.format = 32;
		ev.xclient.data.l[0] = proto;
		ev.xclient.data.l[1] = CurrentTime;
		XSendEvent(dpy, c->cw.win, False, NoEventMask, &ev);
	}
	return exists;
}

void
setnumdesktops(void){
	long data[] = { TAGSLENGTH };
	ewmh_replace_root_cardinal(netatom[NetNumberOfDesktops], data, 1);
}

void
setfocus(Client *c)
{
	if (!c->neverfocus) {
		XSetInputFocus(dpy, c->cw.win, RevertToPointerRoot, CurrentTime);
		ewmh_set_active_window(c->cw.win);
	}
	sendevent(c, wmatom[WMTakeFocus]);
}

/* EVENT, in the client's fullscreen mode (#533): fs_step() says where it
 * leads, setfullscreenmode() goes there. */
void
fullscreenevent(Client *c, int event)
{
	int to = fs_step(c->cw.fsmode, event);

	if (to >= 0)
		setfullscreenmode(c, to, 1);
}

/* The only place a client's fullscreen mode changes (#533). Entering a mode
 * that covers the monitor keeps the geometry to come back to, in fsrestore;
 * leaving one puts it back; a move between two that cover keeps it. ewmh:
 * whether to write the window's _NET_WM_STATE, which a window being given
 * up (unswallow()) is not. Staying in the same mode only puts the property
 * back: a windowed game asking for fullscreen again gets no new configure
 * to answer. */
void
setfullscreenmode(Client *c, int to, int ewmh)
{
	XEvent ev;
	int from = c->cw.fsmode;

	if (to < 0 || to >= FsModeLast)
		return;
	if (ewmh)
		setatomprop(c, netatom[NetWMState], netatom[NetWMFullscreen], fs_ewmh(to));
	if (to == from)
		return;
	c->cw.fsmode = to;

	if (!fs_covers(from) && fs_covers(to)) {
		c->fsrestore.x = c->x;
		c->fsrestore.y = c->y;
		c->fsrestore.w = c->w;
		c->fsrestore.h = c->h;
		c->fsrestore.bw = c->bw;
		c->fsrestore.isfloating = c->isfloating;
		c->bw = 0;
		c->isfloating = 1;
		resizeclient(c, c->mon->mx, c->mon->my, c->mon->mw, c->mon->mh);
		XRaiseWindow(dpy, c->cw.win);
	} else if (fs_covers(from) && !fs_covers(to)) {
		int x = c->fsrestore.x, y = c->fsrestore.y;
		int w = c->fsrestore.w, h = c->fsrestore.h;

		c->bw = c->fsrestore.bw;
		c->isfloating = c->fsrestore.isfloating;
		/* Placed as dwm places a window: on the monitor it is on now (it
		 * may have been sent to another while fullscreen), with room for a
		 * title strip. */
		applysizehints(c, &x, &y, &w, &h, 0);
		resizeclient(c, x, y, w, h);
		/* The monitor was arranged without it while it covered it. */
		arrange(c->mon);
	} else
		resizeclient(c, c->x, c->y, c->w, c->h);

	if (!fs_active(to))
		while (XCheckMaskEvent(dpy, EnterWindowMask, &ev));
	if (fs_covers(from) != fs_covers(to)) {
		updatefullscreenmonitors();
		restackprioritywindows();
	}
}

Layout *last_layout;

void
fullscreen(const Arg *arg)
{
	int monocle_pos = 0;
	if (selmon->showbar || last_layout == NULL) {
		for (monocle_pos = 0, last_layout = (Layout *)layouts; !last_layout->arrange || last_layout->arrange != &monocle; monocle_pos++, last_layout++ );
		for (last_layout = (Layout *)layouts; last_layout != selmon->lt[selmon->sellt]; last_layout++);
		setlayoutshrink(&((Arg) { .v = &layouts[monocle_pos] }), 0);
	} else {
		setlayoutshrink(&((Arg) { .v = last_layout }), 0);
	}
	togglebar(arg);
}

void
setlayout(const Arg *arg)
{
	setlayoutshrink(arg, 1);
}

/* shrink: shrink the visible tiled windows when the layout goes from an
 * arranged one to the floating one. An explicit choice of the floating layout
 * does; fullscreen()'s round trip through monocle does not, or leaving
 * fullscreen would leave the windows at 85% of their monocle size. */
void
setlayoutshrink(const Arg *arg, int shrink)
{
	Client *c;
	int wasarranged = selmon->lt[selmon->sellt]->arrange != NULL;

	if (!arg || !arg->v || arg->v != selmon->lt[selmon->sellt]) {
		selmon->pertag->sellts[selmon->pertag->curtag] ^= 1;
		selmon->sellt = selmon->pertag->sellts[selmon->pertag->curtag];
	}
	if (arg && arg->v)
		selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt] = (Layout *)arg->v;
	selmon->lt[selmon->sellt] = selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt];

	if (shrink && wasarranged && !selmon->lt[selmon->sellt]->arrange)
		for (c = selmon->clients; c; c = c->next)
			if (ISVISIBLE(c) && !c->isfloating && !c->isfixed
			    && !fs_covers(c->cw.fsmode))
				shrinkfloating(c);

	copystr(selmon->ltsymbol, sizeof selmon->ltsymbol,
	        selmon->lt[selmon->sellt]->symbol);
	updatelayoutprop();
	if (selmon->sel)
		arrange(selmon);
	// else
	//	drawbar(selmon);
}

void
setcfact(const Arg *arg)
{
	float f;
	Client *c;

	c = selmon->sel;

	if (!arg || !c || !selmon->lt[selmon->sellt]->arrange)
		return;
	if (!arg->f)
		f = 1.0;
	else if (arg->f > 4.0)
		f = arg->f - 4.0;
	else
		f = arg->f + c->cfact;
	if (f < 0.25)
		f = 0.25;
	else if (f > 4.0)
		f = 4.0;
	c->cfact = f;
	arrange(selmon);
}

void
setmfact(const Arg *arg)
{
	float f;

	if (!arg || !selmon->lt[selmon->sellt]->arrange)
		return;
	f = arg->f < 1.0 ? arg->f + selmon->mfact : arg->f - 1.0;
	if (f < 0.05 || f > 0.95)
		return;
	selmon->mfact = selmon->pertag->mfacts[selmon->pertag->curtag] = f;
	arrange(selmon);
}

static void
sig_wake(void)
{
	int saved_errno = errno;

	if (sig_wake_fd[1] >= 0 && write(sig_wake_fd[1], "", 1) < 0) {
		/* Full pipe: a wake-up is already pending, which is all we need. */
	}
	errno = saved_errno;
}

static void
sig_wake_setup(void)
{
	int i, flags;

	if (pipe(sig_wake_fd) < 0) {
		perror("dwm: signal wake pipe");
		sig_wake_fd[0] = sig_wake_fd[1] = -1;
		return;
	}
	for (i = 0; i < 2; i++) {
		if ((flags = fcntl(sig_wake_fd[i], F_GETFL)) < 0
		    || fcntl(sig_wake_fd[i], F_SETFL, flags | O_NONBLOCK) < 0
		    || fcntl(sig_wake_fd[i], F_SETFD, FD_CLOEXEC) < 0) {
			perror("dwm: signal wake pipe");
			close(sig_wake_fd[0]);
			close(sig_wake_fd[1]);
			sig_wake_fd[0] = sig_wake_fd[1] = -1;
			return;
		}
	}
}

static void
sig_wake_drain(void)
{
	char buf[64];

	while (sig_wake_fd[0] >= 0 && read(sig_wake_fd[0], buf, sizeof(buf)) > 0)
		;
}

static void
sigusr1_handler(int sig)
{
	(void)sig;
	runtime_config_mark_reload_pending();
	sig_wake();
}

static void
sigusr2_handler(int sig)
{
	(void)sig;
	running = 0;
	sig_wake();
}

/* The session's XDG_CONFIG_HOME and XDG_DATA_HOME, made absolute (from HOME
 * when unset or relative), so dwm, config.c and every program dwm starts agree
 * on them. Session policy, so here rather than in config.c (#319). */
static void
normalizexdgenv(void)
{
	static const struct { const char *var, *fallback; } dirs[] = {
		{ "XDG_CONFIG_HOME", ".config" },
		{ "XDG_DATA_HOME",   ".local/share" },
	};
	const char *home = getenv("HOME"), *value;
	char path[PATH_MAX];
	size_t i;

	for (i = 0; i < LENGTH(dirs); i++) {
		value = getenv(dirs[i].var);
		if (value && value[0] == '/')
			continue;
		if (!home || !home[0]) {
			fprintf(stderr, "dwm: HOME is required for XDG fallback paths\n");
			return;
		}
		if (!pathjoin(path, sizeof(path), home, dirs[i].fallback)) {
			fprintf(stderr, "dwm: %s fallback path exceeds PATH_MAX\n", dirs[i].var);
			continue;
		}
		if (setenv(dirs[i].var, path, 1) < 0)
			perror("dwm: cannot normalize XDG environment");
	}
}

/* The functions hotkeys.toml may bind, by name (config.c). */
static const ConfigFunc configfuncs[] = {
	{ "spawn",                spawn },
	{ "killclient",           killclient },
	{ "quit",                 quit },
	{ "focusstack",           focusstack },
	{ "movestack",            movestack },
	{ "incnmaster",           incnmaster },
	{ "setmfact",             setmfact },
	{ "setcfact",             setcfact },
	{ "zoom",                 zoom },
	{ "view",                 view },
	{ "toggleview",           toggleview },
	{ "tag",                  tag },
	{ "toggletag",            toggletag },
	{ "togglebar",            togglebar },
	{ "togglefloating",       togglefloating },
	{ "fullscreen",           fullscreen },
	{ "togglefakefullscreen", togglefakefullscreen },
	{ "setlayout",            setlayout },
	{ "focusmon",             focusmon },
	{ "tagmon",               tagmon },
	{ "moveorplace",          moveorplace },
	{ "resizemouse",          resizemouse },
};

/* Used only when neither the user's hotkeys.toml nor the shipped default loads
 * at startup, so the session always keeps a way to open a terminal and quit. */
static const char *emergency_termcmd[] = { "dwm-terminal", NULL };
static const Key emergency_keys[] = {
	{ MODKEY,           XK_x, spawn, { .v = emergency_termcmd }, NULL },
	{ MODKEY|ShiftMask, XK_q, quit,  { 0 },                      NULL },
};

/* Whether X knows the colour: "#rgb" to "#rrrrggggbbbb", or a name. */
static int
validcolor(const char *name)
{
	XColor color;

	return XParseColor(dpy, DefaultColormap(dpy, screen), name, &color) != 0;
}

static const ConfigEnv configenv = {
	configfuncs, LENGTH(configfuncs),
	layouts, LENGTH(layouts),
	LENGTH(tags), MODKEY,
	emergency_keys, LENGTH(emergency_keys),
	validcolor,
};

/* The colours and border width themes.toml gives, on the schemes and every
 * client. */
static void
applyconfigtheme(const ConfigTheme *theme)
{
	/* Title strips (#496): a change shows at once; an invalid value (-1)
	 * keeps the last valid one. */
	int titlebars = theme->titlebars >= 0 ? theme->titlebars : titlebarsenabled;
	unsigned int strip_tags = theme->titlebartags >= 0 ? (unsigned int)theme->titlebartags & TAGMASK : titlebartags;

	if (titlebars != titlebarsenabled || strip_tags != titlebartags) {
		titlebarsenabled = titlebars;
		titlebartags = strip_tags;
		if (mons) {
			arrange(NULL);
			restackprioritywindows();
		}
	}

	if (scheme && drw) {
		const char *new_clrs[2][3] = {
			{ theme->colors[0][0], theme->colors[0][1], theme->colors[0][2] },
			{ theme->colors[1][0], theme->colors[1][1], theme->colors[1][2] }
		};
		int i;
		for (i = 0; i < 2; i++) {
			/* NULL when X could not allocate one: the old colors stay. */
			Clr *newscm = drw_scm_create(drw, new_clrs[i], 3);
			if (newscm) {
				drw_scm_free(drw, scheme[i], 3);
				scheme[i] = newscm;
			}
		}
	}

	if (theme->borderpx >= 0) {
		unsigned int newbpx;
		/* themes.toml states the border at 96 dpi; keep it so updatedpi() can
		 * rescale from the authored value instead of from a scaled one. */
		cfg_borderpx = (unsigned int)theme->borderpx;
		newbpx = scaledpx(cfg_borderpx);
		if (newbpx != dyn_borderpx) {
			dyn_borderpx = newbpx;
			if (mons) {
				Monitor *m;
				Client  *c;
				for (m = mons; m; m = m->next)
					for (c = m->clients; c; c = c->next) {
						if (fs_covers(c->cw.fsmode)) {
							c->fsrestore.bw = dyn_borderpx;
							continue;
						}
						c->bw = dyn_borderpx;
						XSetWindowBorderWidth(dpy, c->cw.win, c->bw);
					}
			}
		}
	}

	/* Every monitor: borders changed on all of them. */
	if (mons)
		arrange(NULL);
}

/* applytheme: also run theme-apply.sh, which regenerates the GTK, Qt, terminal
 * and other application themes from themes.toml. A change to hotkeys.toml or
 * window-rules.toml alone does not need it. */
static void
reload_config(int applytheme)
{
	ConfigTheme theme;

	if (runtime_config_load(&theme))
		applyconfigtheme(&theme);
	if (dpy) grabkeys();
	if (dpy) applysavedlayouts(0);
	if (dpy) refreshoverriderules();

	if (applytheme) {
		/* theme-apply.sh is a command, installed beside dwm; the override
		 * holds a checkout's copy (Sync Sprint 12 S12-13). */
		char script[PATH_MAX], dir[PATH_MAX];
		int found = dev_override(script, sizeof(script), "theme-apply.sh");

		if (!found)
			found = exe_dir(dir, sizeof(dir))
			        && pathjoin(script, sizeof(script), dir, "theme-apply.sh");
		if (found && fork() == 0) {
			if (setenv("DWM_THEME_APPLY_AUTOMATIC", "1", 1) == 0)
				execl(script, script, (char *)NULL);
			_exit(0);
		}
	}
}

unsigned int
scaledpx(unsigned int value)
{
	if (value == 0)
		return 0;
	return MAX(1u, (value * (unsigned int)dpi_value + DEFAULTDPI / 2) / DEFAULTDPI);
}

void
updatefonts(void)
{
	char scaled[LENGTH(fonts)][256];
	const char *names[LENGTH(fonts)];
	Fnt *previous;
	size_t i;

	if (!drw)
		return;

	for (i = 0; i < LENGTH(fonts); i++) {
		if (strstr(fonts[i], "pixelsize="))
			snprintf(scaled[i], sizeof scaled[i], "%s", fonts[i]);
		else
			snprintf(scaled[i], sizeof scaled[i], "%s:dpi=%d", fonts[i], dpi_value);
		names[i] = scaled[i];
	}

	previous = drw->fonts;
	drw->fonts = NULL;
	if (!drw_fontset_create(drw, names, LENGTH(fonts))) {
		drw->fonts = previous;
		fprintf(stderr, "dwm: could not reload fonts at %d dpi\n", dpi_value);
		return;
	}
	drw_fontset_free(previous);
	lrpad = drw->fonts->h;
}

void
updatedpi(int force)
{
	char *resources;
	char *type = NULL;
	XrmDatabase db;
	XrmValue value;
	int parsed, newdpi = DEFAULTDPI;
	unsigned int newborder;
	Monitor *m;
	Client *c;

	if (!dpy)
		return;

	if ((resources = XResourceManagerString(dpy))) {
		if ((db = XrmGetStringDatabase(resources))) {
			if (XrmGetResource(db, "Xft.dpi", "Xft.Dpi", &type, &value)
			    && value.addr) {
				parsed = atoi(value.addr);
				if (parsed >= MINDPI && parsed <= MAXDPI)
					newdpi = parsed;
			}
			XrmDestroyDatabase(db);
		}
	}

	if (!force && newdpi == dpi_value)
		return;
	dpi_value = newdpi;

	updatefonts();
	dyn_snap = scaledpx(snap);

	newborder = scaledpx(cfg_borderpx);
	if (newborder != dyn_borderpx) {
		dyn_borderpx = newborder;
		for (m = mons; m; m = m->next)
			for (c = m->clients; c; c = c->next) {
				if (fs_covers(c->cw.fsmode)) {
					c->fsrestore.bw = dyn_borderpx;
					continue;
				}
				c->bw = dyn_borderpx;
				XSetWindowBorderWidth(dpy, c->cw.win, c->bw);
			}
	}

	if (mons) {
		arrange(NULL);
		restackprioritywindows();
	}
	fprintf(stderr, "dwm: display scale is now %d dpi\n", dpi_value);
}

void
setup(void)
{
	int i;
	XSetWindowAttributes wa;
	Atom utf8string;

	sigchld(0);

	sig_wake_setup();
	signal(SIGUSR2, sigusr2_handler);
	dyn_borderpx = 1;

	putenv("_JAVA_AWT_WM_NONREPARENTING=1");

	screen = DefaultScreen(dpy);
	sw = DisplayWidth(dpy, screen);
	sh = DisplayHeight(dpy, screen);
	root = RootWindow(dpy, screen);
	drw = drw_create(dpy, screen, root, sw, sh);
	if (!drw_fontset_create(drw, fonts, LENGTH(fonts)))
		die("no fonts could be loaded.");
	lrpad = drw->fonts->h;
	dyn_snap = snap;
	updatedpi(1);
	bh = 0;
	updategeom();

	reconcilemonitortags();

	utf8string = XInternAtom(dpy, "UTF8_STRING", False);
	wmatom[WMProtocols] = XInternAtom(dpy, "WM_PROTOCOLS", False);
	wmatom[WMDelete] = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
	wmatom[WMState] = XInternAtom(dpy, "WM_STATE", False);
	wmatom[WMTakeFocus] = XInternAtom(dpy, "WM_TAKE_FOCUS", False);
	netatom[NetActiveWindow] = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
	netatom[NetCloseWindow] = XInternAtom(dpy, "_NET_CLOSE_WINDOW", False);
	netatom[NetSupported] = XInternAtom(dpy, "_NET_SUPPORTED", False);
	netatom[NetWMName] = XInternAtom(dpy, "_NET_WM_NAME", False);
	netatom[NetWMPid] = XInternAtom(dpy, "_NET_WM_PID", False);
	#if SHOWWINICON
	netatom[NetWMIcon] = XInternAtom(dpy, "_NET_WM_ICON", False);
	#endif
	netatom[NetWMState] = XInternAtom(dpy, "_NET_WM_STATE", False);
	netatom[NetWMCheck] = XInternAtom(dpy, "_NET_SUPPORTING_WM_CHECK", False);
	netatom[NetWMFullscreen] = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
	netatom[NetWMAbove] = XInternAtom(dpy, "_NET_WM_STATE_ABOVE", False);
	netatom[NetWMStaysOnTop] = XInternAtom(dpy, "_NET_WM_STATE_STAYS_ON_TOP", False);
	netatom[NetWMWindowType] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False);
	netatom[NetWMWindowTypeDialog] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DIALOG", False);
	netatom[NetWMWindowTypeDock] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DOCK", False);
	netatom[NetWMStrut] = XInternAtom(dpy, "_NET_WM_STRUT", False);
	netatom[NetWMStrutPartial] = XInternAtom(dpy, "_NET_WM_STRUT_PARTIAL", False);
	netatom[NetWMWindowTypeTooltip] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_TOOLTIP", False);
	netatom[NetWMWindowTypeNotification] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_NOTIFICATION", False);
	netatom[NetWMWindowTypeMenu] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_MENU", False);
	netatom[NetWMWindowTypePopupMenu] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_POPUP_MENU", False);
	netatom[NetWMWindowTypeDropdownMenu] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU", False);
	netatom[NetWMWindowTypeCombo] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_COMBO", False);
	netatom[NetWMWindowTypeDnd] = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DND", False);
	kdewindowtypeoverride = XInternAtom(dpy, "_KDE_NET_WM_WINDOW_TYPE_OVERRIDE", False);
	netatom[NetClientList] = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
	netatom[NetDesktopViewport] = XInternAtom(dpy, "_NET_DESKTOP_VIEWPORT", False);
	netatom[NetNumberOfDesktops] = XInternAtom(dpy, "_NET_NUMBER_OF_DESKTOPS", False);
	netatom[NetCurrentDesktop] = XInternAtom(dpy, "_NET_CURRENT_DESKTOP", False);
	netatom[NetDesktopNames] = XInternAtom(dpy, "_NET_DESKTOP_NAMES", False);
	netatom[NetWMDesktop] = XInternAtom(dpy, "_NET_WM_DESKTOP", False);
	netatom[NetDwmMonitorDesktops] = XInternAtom(dpy, "_DWM_MONITOR_DESKTOPS", False);
	netatom[NetDwmMonitorTagMasks] = XInternAtom(dpy, "_DWM_MONITOR_TAGMASKS", False);
	netatom[NetDwmSelectedMonitor] = XInternAtom(dpy, "_DWM_SELECTED_MONITOR", False);
	netatom[NetDwmMonitorWindows] = XInternAtom(dpy, "_DWM_MONITOR_WINDOWS", False);
	netatom[NetDwmLayout] = XInternAtom(dpy, "_DWM_LAYOUT", False);
	netatom[NetDwmSetLayout] = XInternAtom(dpy, "_DWM_SET_LAYOUT", False);
	netatom[NetDwmLayoutSettings] = XInternAtom(dpy, "_DWM_LAYOUT_SETTINGS", False);
	netatom[NetDwmKeyboardGroup] = XInternAtom(dpy, "_DWM_KEYBOARD_GROUP", False);
	netatom[NetDwmKeyboardSymbols] = XInternAtom(dpy, "_DWM_KEYBOARD_SYMBOLS", False);
	netatom[NetDwmSetKeyboardGroup] = XInternAtom(dpy, "_DWM_SET_KEYBOARD_GROUP", False);
	titlebarforatom = XInternAtom(dpy, "_DWM_TITLEBAR_FOR", False);
	dwmfullscreenmonitorsatom = XInternAtom(dpy, "_DWM_FULLSCREEN_MONITORS", False);
	dwmtagupdateatom = XInternAtom(dpy, "DWM_TAG_UPDATE", False);

	cursor[CurNormal] = drw_cur_create(drw, XC_left_ptr);
	// cursor[CurResize] = drw_cur_create(drw, XC_sizing); /* disabled: slot never read */
	cursor[CurResizeBR] = drw_cur_create(drw, XC_bottom_right_corner);
	cursor[CurResizeBL] = drw_cur_create(drw, XC_bottom_left_corner);
	cursor[CurResizeTR] = drw_cur_create(drw, XC_top_right_corner);
	cursor[CurResizeTL] = drw_cur_create(drw, XC_top_left_corner);
	cursor[CurMove] = drw_cur_create(drw, XC_fleur);

	{
		static const char *init_clrs[2][3] = {
			{ "#D8DEE9", "#434C5E", "#3B4252" },
			{ "#ECEFF4", "#434C5E", "#81A1C1" },
		};
		scheme = ecalloc(2, sizeof(Clr *));
		for (i = 0; i < 2; i++)
			if (!(scheme[i] = drw_scm_create(drw, init_clrs[i], 3)))
				die("dwm: cannot allocate the built-in colors");
	}

	// updatebars();
	updatestatus();

	wmcheckwin = XCreateSimpleWindow(dpy, root, 0, 0, 1, 1, 0, 0, 0);
	{
		unsigned long wm_pid = (unsigned long)getpid();

		XChangeProperty(dpy, wmcheckwin, netatom[NetWMPid], XA_CARDINAL, 32,
			PropModeReplace, (unsigned char *)&wm_pid, 1);
	}
	XChangeProperty(dpy, wmcheckwin, netatom[NetWMCheck], XA_WINDOW, 32,
		PropModeReplace, (unsigned char *) &wmcheckwin, 1);
	XChangeProperty(dpy, wmcheckwin, netatom[NetWMName], utf8string, 8,
		PropModeReplace, (unsigned char *) "dwm", 3);
	XChangeProperty(dpy, root, netatom[NetWMCheck], XA_WINDOW, 32,
		PropModeReplace, (unsigned char *) &wmcheckwin, 1);

	XChangeProperty(dpy, root, netatom[NetSupported], XA_ATOM, 32,
		PropModeReplace, (unsigned char *) netatom, NetLast);
	setnumdesktops();
	setcurrentdesktop();
	setdesktopnames();
	setviewport();
	ewmh_clear_client_list();

	wa.cursor = cursor[CurNormal]->cursor;
	wa.event_mask = SubstructureRedirectMask|SubstructureNotifyMask
		|ButtonPressMask|PointerMotionMask|EnterWindowMask
		|LeaveWindowMask|StructureNotifyMask|PropertyChangeMask;
	XChangeWindowAttributes(dpy, root, CWEventMask|CWCursor, &wa);
	XSelectInput(dpy, root, wa.event_mask);
	setupxkb();

	signal(SIGUSR1, sigusr1_handler);
	normalizexdgenv();
	runtime_config_setup(&configenv);
	reload_config(1);
	grabkeys();
	focus(NULL);
}

void
setviewport(void){
	long data[] = { 0, 0 };
	ewmh_replace_root_cardinal(netatom[NetDesktopViewport], data, 2);
}

void
seturgent(Client *c, int urg)
{
	XWMHints *wmh;

	c->isurgent = urg;
	if (!(wmh = XGetWMHints(dpy, c->cw.win)))
		return;
	wmh->flags = urg ? (wmh->flags | XUrgencyHint) : (wmh->flags & ~XUrgencyHint);
	XSetWMHints(dpy, c->cw.win, wmh);
	XFree(wmh);
}

void
showhide(Client *c)
{
	if (!c)
		return;
	if (ISVISIBLE(c)) {

		XMoveWindow(dpy, c->cw.win, c->x, c->y);
		if ((!c->mon->lt[c->mon->sellt]->arrange || c->isfloating) && !fs_active(c->cw.fsmode))
			resize(c, c->x, c->y, c->w, c->h, 0);
		showhide(c->snext);
	} else {

		showhide(c->snext);
		XMoveWindow(dpy, c->cw.win, WIDTH(c) * -2, c->y);
	}
}

void
sigchld(int unused)
{
	if (signal(SIGCHLD, sigchld) == SIG_ERR)
		die("can't install SIGCHLD handler:");
	while (waitpid(-1, NULL, WNOHANG) > 0);
}

int
swallow(Client *p, Client *c)
{
	if (c->noswallow > 0)
		return 0;
	if (!swallowfloating && c->isfloating)
		return 0;

	destroytitlebar(c);
	detach(c);
	detachstack(c);

	setclientstate(c, WithdrawnState);
	XUnmapWindow(dpy, p->cw.win);

	p->swallowing = c;
	c->mon = p->mon;

	/* The terminal's client shows the new window: the two swap what belongs
	 * to a window, the terminal's kept for unswallow() (#533). The rules
	 * then match the window shown, and its fullscreen mode goes with it,
	 * from whatever mode the place was in. */
	int shownmode = c->cw.fsmode;
	ClientWindow terminal = p->cw;

	p->cw = c->cw;
	c->cw = terminal;
	p->cw.fsmode = terminal.fsmode;
	updatesizehints(p);
	setfullscreenmode(p, shownmode, 1);

	XChangeProperty(dpy, c->cw.win, netatom[NetClientList], XA_WINDOW, 32, PropModeReplace,
		(unsigned char *) &(p->cw.win), 1);

	updatetitle(p);
	XMoveResizeWindow(dpy, p->cw.win, p->x, p->y, p->w, p->h);
	arrange(p->mon);
	configure(p);
	XMapWindow(dpy, p->cw.win);
	updateclientlist();
	return 1;
}

Client *
swallowingclient(Window w)
{
	Client *c;
	Monitor *m;

	for (m = mons; m; m = m->next) {
		for (c = m->clients; c; c = c->next) {
			if (c->swallowing && c->swallowing->cw.win == w)
				return c;
		}
	}

	return NULL;
}

extern char **environ;

/* Launch through dwm-session-launch so the spawned application picks up the
 * current cursor and Qt settings. dwm's own environment was fixed at login,
 * so without this every keybind hands out whatever the theme was then.
 *
 * The wrapper is resolved beside the running binary rather than through PATH,
 * so a custom install prefix cannot go stale. Running ./dwm straight from the
 * build tree has no sibling wrapper: that takes the fallback and simply loses
 * the refresh. */
void
spawn(const Arg *arg)
{
	char **command = (char **)arg->v;
	char **wrapped;
	char launcher[PATH_MAX];
	char *separator;
	size_t argc = 0;
	ssize_t launcherlen;
	int status;

	while (command[argc])
		argc++;
	wrapped = ecalloc(argc + 2, sizeof(*wrapped));
	launcherlen = readlink("/proc/self/exe", launcher, sizeof launcher);
	if (launcherlen <= 0 || (size_t)launcherlen >= sizeof launcher)
		goto fallback;
	launcher[launcherlen] = '\0';
	separator = strrchr(launcher, '/');
	if (!separator || (size_t)(separator - launcher) + sizeof "/dwm-session-launch" > sizeof launcher)
		goto fallback;
	memcpy(separator, "/dwm-session-launch", sizeof "/dwm-session-launch");
	wrapped[0] = launcher;
	memcpy(wrapped + 1, command, (argc + 1) * sizeof(*command));
	status = posix_spawn(NULL, wrapped[0], NULL, NULL, wrapped, environ);
	if (status == 0) {
		free(wrapped);
		return;
	}

fallback:
	free(wrapped);
	posix_spawnp(NULL, command[0], NULL, NULL, command, environ);
}

void
tag(const Arg *arg)
{
    unsigned int montags;
    Monitor *targetmon = NULL;
    Client *c = selmon->sel;

    if (!c || !(arg->ui & TAGMASK))
        return;

    updatemonitorcount();
    montags = getmontagmask(selmon->num);

    if (arg->ui & montags) {

        c->tags = arg->ui & TAGMASK & montags;
        setclientdesktop(c);
        updateclientlist();
        view(arg);
    } else {

        targetmon = montagowner(arg->ui);

        if (targetmon) {

            sendmon(c, targetmon);

            c->tags = arg->ui & TAGMASK & getmontagmask(targetmon->num);
            setclientdesktop(c);
            updateclientlist();

            if (selmon != targetmon) {
                unfocus(selmon->sel, 0);
                selmon = targetmon;
            }
            arrange(NULL);
            view(arg);
        }
    }
}

void
tagmon(const Arg *arg)
{
	Client *c = selmon->sel;
	if (!c || !mons->next)
		return;
	if (fs_active(c->cw.fsmode)) {
		/* Moved as a normal window, then given its mode back as it was (no
		 * move between modes) and the new monitor's size if it covers one. */
		int mode = c->cw.fsmode;

		c->cw.fsmode = FsNone;
		sendmon(c, dirtomon(arg->i));
		c->cw.fsmode = mode;
		updatefullscreenmonitors();
		if (fs_covers(mode)) {
			resizeclient(c, c->mon->mx, c->mon->my, c->mon->mw, c->mon->mh);
			XRaiseWindow(dpy, c->cw.win);
		}
	} else
		sendmon(c, dirtomon(arg->i));
}

Client *
termforwin(const Client *w)
{
	Client *c;
	Monitor *m;

	if (!w->pid || w->isterminal)
		return NULL;

	for (m = mons; m; m = m->next) {
		for (c = m->clients; c; c = c->next) {
			if (c->isterminal && !c->swallowing && c->pid && isdescprocess(c->pid, w->pid))
				return c;
		}
	}

	return NULL;
}

void
getfacts(Monitor *m, int msize, int ssize, float *mf, float *sf, int *mr, int *sr)
{
	unsigned int n;
	float mfacts = 0, sfacts = 0;
	int mtotal = 0, stotal = 0;
	Client *c;

	for (n = 0, c = nexttiled(m->clients); c; c = nexttiled(c->next), n++)
		if (n < m->nmaster)
			mfacts += c->cfact;
		else
			sfacts += c->cfact;

	for (n = 0, c = nexttiled(m->clients); c; c = nexttiled(c->next), n++)
		if (n < m->nmaster)
			mtotal += msize * (c->cfact / mfacts);
		else
			stotal += ssize * (c->cfact / sfacts);

	*mf = mfacts;
	*sf = sfacts;
	*mr = msize - mtotal;
	*sr = ssize - stotal;
}

/* The gap tile() leaves around and between N tiled windows (#479, upstream
 * dwm-titus #424): the tag's gap, bounded so many windows or a small monitor
 * stay usable. resizetiledmouse() places the master edge with it too. */
static int
tilegap(Monitor *m, unsigned int n)
{
	int masters = MIN(n, (unsigned int)m->nmaster), stacks = n - masters;

	return MIN(m->gap, MIN(m->ww / 8, m->wh / (2 * (MAX(masters, stacks) + 1))));
}

static void
tile(Monitor *m)
{
	unsigned int i, n;
	int gap, masters, stacks;
	int mx = 0, my = 0, mh = 0, mw = 0;
	int sx = 0, sy = 0, sh = 0, sw = 0;
	float mfacts, sfacts;
	int mrest, srest;
	Client *c;

	for (n = 0, c = nexttiled(m->clients); c; c = nexttiled(c->next), n++);

	if (n == 0)
		return;

	/* With a gap of 0 every line below is the arithmetic tile() always did. */
	masters = MIN(n, (unsigned int)m->nmaster);
	stacks = n - masters;
	gap = tilegap(m, n);
	sx = mx = m->wx + gap;
	sy = my = m->wy + gap;
	sh = mh = m->wh - 2 * gap;
	sw = mw = m->ww - 2 * gap;

	if (m->nmaster && n > m->nmaster) {
		sw = (mw - gap) * (1 - m->mfact);
		mw = (mw - gap) * m->mfact;
		sx = mx + mw + gap;
	}

	mh -= MAX(0, masters - 1) * gap;
	sh -= MAX(0, stacks - 1) * gap;
	getfacts(m, mh, sh, &mfacts, &sfacts, &mrest, &srest);

	for (i = 0, c = nexttiled(m->clients); c; c = nexttiled(c->next), i++)
		if (i < m->nmaster) {
			resize(c, mx, my, mw - (2*c->bw), (mh / mfacts) * c->cfact + (i < mrest ? 1 : 0) - (2*c->bw), 0);
			my += HEIGHT(c) + gap;
		} else {
			resize(c, sx, sy, sw - (2*c->bw), (sh / sfacts) * c->cfact + ((i - m->nmaster) < srest ? 1 : 0) - (2*c->bw), 0);
			sy += HEIGHT(c) + gap;
		}
}

void
togglebar(const Arg *arg)
{

	if (!selmon->traywin && trayscanpending)
		scantray();

	selmon->showbar = selmon->pertag->showbars[selmon->pertag->curtag] = !selmon->showbar;
	updatebarpos(selmon);
	XMoveResizeWindow(dpy, selmon->barwin, selmon->wx, selmon->by, selmon->ww, selmon->bh);
	XMoveResizeWindow(dpy, selmon->traywin, selmon->tx, selmon->by, selmon->tw, selmon->bh);
	arrange(selmon);
}

void
togglefakefullscreen(const Arg *arg)
{
	Client *c = selmon->sel;
	int waswindowed;

	if (!c)
		return;
	waswindowed = fs_windowed(c->cw.fsmode);
	fullscreenevent(c, FsEvUserFake);
	/* Out of a rule's windowed fullscreen, back to the tile. */
	if (waswindowed)
		arrange(c->mon);
}

void
shrinkfloating(Client *c)
{
	int x, y, w, h;

	x = c->x;
	y = c->y;
	w = MAX(1, c->w * FLOATSHRINKPCT / 100);
	h = MAX(1, c->h * FLOATSHRINKPCT / 100);
	applysizehints(c, &x, &y, &w, &h, 0);
	x = c->x + (c->w - w) / 2;
	y = c->y + (c->h - h) / 2;
	x = MAX(c->mon->wx, MIN(x, c->mon->wx + c->mon->ww - w - 2 * c->bw));
	y = MAX(c->mon->wy, MIN(y, c->mon->wy + c->mon->wh - h - 2 * c->bw));
	resizeclient(c, x, y, w, h);
}

/* Toggle c between tiled and floating. shrink is the policy: an explicit
 * toggle pops a tiled client out at FLOATSHRINKPCT percent of its tile, while a
 * mouse drag (shrink = 0) keeps the geometry it started from. */
void
setfloating(Client *c, int shrink)
{
	int wasfloating;

	if (!c)
		return;
	if (fs_covers(c->cw.fsmode))
		return;
	wasfloating = c->isfloating;
	c->isfloating = !wasfloating || c->isfixed;
	if (c->isfloating) {
		if (shrink && !wasfloating && !c->isfixed && c->mon->lt[c->mon->sellt]->arrange)
			shrinkfloating(c);
		else
			resize(c, c->x, c->y, c->w, c->h, 0);
	}
	arrange(selmon);
}

void
togglefloating(const Arg *arg)
{
	setfloating(selmon->sel, 1);
}

void
toggletag(const Arg *arg)
{
    unsigned int newtags;
    unsigned int montags;

    if (!selmon->sel)
        return;

    updatemonitorcount();
    montags = getmontagmask(selmon->num);

    newtags = selmon->sel->tags ^ (arg->ui & TAGMASK & montags);
    if (newtags && (newtags & montags)) {
        selmon->sel->tags = newtags & montags;
        setclientdesktop(selmon->sel);
        arrange(selmon);
        focus(NULL);
    }
    updatecurrentdesktop();
}

void
toggleview(const Arg *arg)
{
	unsigned int newtagset;
	unsigned int montags;
	int i;

	updatemonitorcount();
	montags = getmontagmask(selmon->num);

	newtagset = selmon->tagset[selmon->seltags] ^ (arg->ui & TAGMASK & montags);

	if (newtagset) {
		selmon->tagset[selmon->seltags] = newtagset;

		if (newtagset == montags)
		{
			selmon->pertag->curtag = 0;
		}

		if (!(newtagset & 1 << (selmon->pertag->curtag - 1))) {
			for (i = 0; !(newtagset & 1 << i); i++) ;
			selmon->pertag->curtag = i + 1;
		}

		selmon->nmaster = selmon->pertag->nmasters[selmon->pertag->curtag];
		selmon->mfact = selmon->pertag->mfacts[selmon->pertag->curtag];
		selmon->gap = selmon->pertag->gaps[selmon->pertag->curtag];
		selmon->sellt = selmon->pertag->sellts[selmon->pertag->curtag];
		selmon->lt[selmon->sellt] = selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt];
		selmon->lt[selmon->sellt^1] = selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt^1];
		arrange(selmon);
		focus(NULL);
	}
	updatecurrentdesktop();
}

void
unfocus(Client *c, int setfocus)
{
	if (!c)
		return;
	grabbuttons(c, 0);
	XSetWindowBorder(dpy, c->cw.win, scheme[SchemeNorm][ColBorder].pixel);
	if (setfocus) {
		XSetInputFocus(dpy, root, RevertToPointerRoot, CurrentTime);
		ewmh_clear_active_window();
	}
}

void
unmanage(Client *c, int destroyed)
{
	Monitor *m = c->mon;
	Client *top = NULL;
	XWindowChanges wc;

	if (c->swallowing) {
		unswallow(c);
		return;
	}

	Client *s = swallowingclient(c->cw.win);
	if (s) {
		#if SHOWWINICON
		freeicon(s->swallowing);
		#endif
		free(s->swallowing);
		s->swallowing = NULL;
		/* Not c's monitor: it is the one the two were on when s swallowed
		 * c, and may be gone by now. */
		arrange(s->mon);
		focus(NULL);
		return;
	}

	destroytitlebar(c);
	detach(c);
	detachstack(c);
	#if SHOWWINICON
	freeicon(c);
	#endif
	if (!destroyed) {
		wc.border_width = c->oldbw;
		XGrabServer(dpy);
		XSetErrorHandler(xerrordummy);
		XSelectInput(dpy, c->cw.win, NoEventMask);
		XConfigureWindow(dpy, c->cw.win, CWBorderWidth, &wc);
		XUngrabButton(dpy, AnyButton, AnyModifier, c->cw.win);
		setclientstate(c, WithdrawnState);
		XSync(dpy, False);
		XSetErrorHandler(xerror);
		XUngrabServer(dpy);
	}

	free(c);
	if (!s) {

		/* Only a window closing on the monitor you are on moves the focus,
		 * to the window focused before it, from the focus history (#280 VM),
		 * or to none. On another monitor detachstack() has already chosen
		 * that monitor's next window, and the focus stays where you are
		 * typing: it went there, or to the root, before (#318). */
		if (m == selmon) {
			for (top = m->stack; top && !ISVISIBLE(top); top = top->snext);
			focus(top);
			if (top)
				XSetInputFocus(dpy, top->cw.win, RevertToPointerRoot, CurrentTime);
		}

		updateclientlist();
		arrange(m);
	}
}

void
unmanagealtbar(Window w)
{
	Monitor *m = wintomon(w);

	if (!m)
		return;

	if (barfocus == w)
		barfocus = None;
	m->barwin = 0;
	m->by = 0;
	m->bh = 0;
	updatebarpos(m);
	/* Another bar may be waiting for the place: the panel Quickshell maps
	 * before it destroys the old one on a reload. */
	scanaltbars();
	arrange(m);
	updateclientlist();
}

void
unmanagetray(Window w)
{
	Monitor *m = wintomon(w);

	if (!m)
		return;

	m->traywin = 0;
	m->tx = 0;
	m->tw = 0;
	trayscanpending = 1;
	updatebarpos(m);
	arrange(m);
	updateclientlist();
}

void
unmapnotify(XEvent *e)
{
	Client *c;
	Monitor *m;
	XUnmapEvent *ev = &e->xunmap;

	untrackoverridewindow(ev->window);
	if ((c = wintoclient(ev->window))) {
		if (ev->send_event)
			setclientstate(c, WithdrawnState);
		else
			unmanage(c, 0);
	} else if ((m = wintomon(ev->window)) && m->barwin == ev->window)
		unmanagealtbar(ev->window);
	else if (m && m->traywin == ev->window)
		unmanagetray(ev->window);
	else if (!ev->send_event)
		refocusreverted();
}

/* A window that is not a client unmapped, and the server may have reverted
 * the keyboard focus to nothing with it: a popup that focused a window inside
 * itself, or that closed before dwm read its _NET_ACTIVE_WINDOW request (or
 * its MapNotify) and so was never overridefocus, left no window with the
 * keyboard until a click (#395). Give it back to the selected client. A
 * destroyed window that was mapped unmaps first, so this covers it too. */
void
refocusreverted(void)
{
	Window win;
	int revert;

	XGetInputFocus(dpy, &win, &revert);
	if (win == None || ((win == PointerRoot || win == root) && selmon->sel))
		focus(NULL);
}

void
trackoverridewindow(Window win)
{
	OverrideWindow *ow;
	OverrideWindow **tail;
	XWindowAttributes wa;

	if (wintotitleclient(win))
		return;
	if (!XGetWindowAttributes(dpy, win, &wa)
	    || !wa.override_redirect || wa.map_state != IsViewable)
		return;
	for (ow = overridewindows; ow && ow->win != win; ow = ow->next);
	if (!ow) {
		ow = ecalloc(1, sizeof(*ow));
		ow->win = win;
		for (tail = &overridewindows; *tail; tail = &(*tail)->next);
		*tail = ow;
		XSelectInput(dpy, win,
			wa.your_event_mask | FocusChangeMask | PropertyChangeMask);
	}
	updateoverridewindow(win);
}

/* Show C: its first tag on its own monitor when it is hidden, then focus it,
 * raise it and, with cursorwarp, put the pointer on it, as a tag key does.
 * A click on the panel's running apps leaves the pointer on the panel: the
 * jump to the middle of the window was not asked for. The overview still
 * warps, as the window under the pointer takes the focus once it closes. */
void
activateclient(Client *c)
{
	Arg arg;
	int warp = cursorwarp && !pointeronbar();

	if (!ISVISIBLE(c)) {
		arg.ui = c->tags & -c->tags;
		viewwarps = warp;
		view(&arg);
		viewwarps = 1;
	}
	if (!ISVISIBLE(c))
		return;
	if (c->mon != selmon) {
		unfocus(selmon->sel, 0);
		selmon = c->mon;
	}
	focus(c);
	restack(c->mon);
	if (warp)
		XWarpPointer(dpy, None, c->cw.win, 0, 0, 0, 0, c->w / 2, c->h / 2);
}

/* Each monitor's selected window, by logical index as _DWM_MONITOR_DESKTOPS
 * orders them, None for a monitor with none, so each panel can name the window
 * on its own monitor. Called once per pass of the event loop; written only when
 * it changed. */
void
updatemonitorwindows(void)
{
	Monitor *m;
	Window *grown;
	int count = 0, index;

	for (m = mons; m; m = m->next)
		count++;
	/* Grown only when monitors are added: no allocation on an idle pass. */
	if (count > monitorwindowscap) {
		if (!(grown = realloc(monitorwindowsbuf, count * sizeof(Window))))
			return;
		monitorwindowsbuf = grown;
		if (!(grown = realloc(monitorwindowscache, count * sizeof(Window))))
			return;
		monitorwindowscache = grown;
		monitorwindowscachelen = -1;
		monitorwindowscap = count;
	}
	for (index = 0; index < count; index++)
		monitorwindowsbuf[index] = None;
	for (m = mons; m; m = m->next)
		if ((index = getmonlogicalindex(m)) >= 0 && index < count)
			monitorwindowsbuf[index] = m->sel ? m->sel->cw.win : None;
	if (count == monitorwindowscachelen
	&& (!count || !memcmp(monitorwindowsbuf, monitorwindowscache, count * sizeof(Window))))
		return;
	XChangeProperty(dpy, root, netatom[NetDwmMonitorWindows], XA_WINDOW, 32,
		PropModeReplace, (unsigned char *)monitorwindowsbuf, count);
	if (count)
		memcpy(monitorwindowscache, monitorwindowsbuf, count * sizeof(Window));
	monitorwindowscachelen = count;
}

/* A shell popup (Quickshell's, on X11) is override-redirect, so dwm never
 * manages it and nothing gave it the keyboard: Escape and the arrow keys went
 * to the focused client (#280 VM). Qt asks for the focus the EWMH way, with
 * _NET_ACTIVE_WINDOW, which dwm otherwise answers only for its clients. Only a
 * viewable override-redirect window gets it; any X client could focus its own
 * such window directly, so this grants nothing new. untrackoverridewindow()
 * gives the focus back to the selected client when the window goes.
 *
 * Steam asks the same way for each menu bar menu, then focuses a window inside
 * the menu itself. Focusing the menu over that took the keyboard off Steam's
 * own window, and Steam closed the menu at once. So the focus is left where it
 * is when it is already inside WIN. (Not the request's timestamp: Qt's can be
 * older than dwm's last focus change, and the shell's popups lost the keyboard
 * again.) */
void
focusoverridewindow(Window win)
{
	XWindowAttributes wa;

	if (!XGetWindowAttributes(dpy, win, &wa) || !wa.override_redirect
	    || wa.map_state != IsViewable)
		return;
	overridefocus = win;
	if (!focusinside(win))
		XSetInputFocus(dpy, win, RevertToPointerRoot, CurrentTime);
	/* The selected window no longer has the keyboard either: take its
	 * clicks, as for any unfocused window, so a click on it focuses it and
	 * closes a shell menu, which closes when it loses the keyboard (#384).
	 * focus() grabs as for a focused window again. */
	if (selmon->sel)
		grabbuttons(selmon->sel, 0);
}

/* The monitor whose bar WIN is, NULL when it is no bar. */
Monitor *
wintobar(Window win)
{
	Monitor *m;

	if (!win)
		return NULL;
	for (m = mons; m && m->barwin != win; m = m->next);
	return m;
}

/* True when the bar WIN is viewable and says it takes input (WM_HINTS):
 * Quickshell's PanelWindow says so only while its focusable is on, which the
 * panel turns on to ask for the keyboard and off to let it go (#534). */
int
baracceptsfocus(Window win)
{
	XWindowAttributes wa;
	XWMHints *wmh;
	int input = 0;

	if (!XGetWindowAttributes(dpy, win, &wa) || wa.map_state != IsViewable)
		return 0;
	if ((wmh = XGetWMHints(dpy, win))) {
		input = (wmh->flags & InputHint) && wmh->input;
		XFree(wmh);
	}
	return input;
}

/* The panel asked for the keyboard with _NET_ACTIVE_WINDOW (#534). A bar is
 * a dock, not a client, so nothing else would give it the keyboard. As for a
 * popup (focusoverridewindow()), the selected client takes its clicks again,
 * so a click on it takes the keyboard back. Refused, returning 0, while a
 * fullscreen window covers the bar's monitor: the bar is hidden under it, and
 * the keyboard would go to a panel nobody can see. */
int
focusbar(Window win)
{
	Monitor *m = wintobar(win);

	if (!m || monitorhasfullscreen(m) || !baracceptsfocus(win))
		return 0;
	barfocus = overridefocus = win;
	if (!focusinside(win))
		XSetInputFocus(dpy, win, RevertToPointerRoot, CurrentTime);
	if (selmon->sel)
		grabbuttons(selmon->sel, 0);
	return 1;
}

/* The panel let the keyboard go (Escape): to the selected client, when the
 * panel still has it; a popup it opened gives it there when it closes. */
void
releasebar(void)
{
	Window win = barfocus;

	barfocus = None;
	if (win && overridefocus == win) {
		overridefocus = None;
		focus(NULL);
	}
}

/* True when the keyboard focus is WIN or a window inside it. */
int
focusinside(Window win)
{
	int depth, revert;
	unsigned int n;
	Window w, parent, rootret, *children;

	if (!XGetInputFocus(dpy, &w, &revert))
		return 0;
	/* Bounded, as a reparenting loop in a broken client must not hang dwm. */
	for (depth = 0; depth < 32 && w != None && w != PointerRoot && w != root; depth++) {
		if (w == win)
			return 1;
		if (!XQueryTree(dpy, w, &rootret, &parent, &children, &n))
			return 0;
		if (children)
			XFree(children);
		w = parent;
	}
	return 0;
}

/* The popup (a viewable override-redirect window that is no bar) that has the
 * keyboard, itself or in a window inside it; None when no popup has it. */
Window
focusedpopup(void)
{
	int depth, revert;
	unsigned int n;
	Window w, parent, rootret, *children;
	XWindowAttributes wa;

	if (!XGetInputFocus(dpy, &w, &revert))
		return None;
	/* Bounded, as in focusinside(). */
	for (depth = 0; depth < 32 && w != None && w != PointerRoot && w != root; depth++) {
		if (!XQueryTree(dpy, w, &rootret, &parent, &children, &n))
			return None;
		if (children)
			XFree(children);
		if (parent == root)
			return !wintobar(w) && XGetWindowAttributes(dpy, w, &wa)
				&& wa.override_redirect && wa.map_state == IsViewable ? w : None;
		w = parent;
	}
	return None;
}

void
untrackoverridewindow(Window win)
{
	OverrideWindow **ow;

	if (win == overridefocus) {
		/* Qt focuses a popup itself, before dwm reads its request. When
		 * dwm is late to read that the popup before it closed, the new
		 * one has the keyboard already: taken from it, even for the
		 * moment until its request is read, it closed at once.
		 * In one step for every other client: a popup that got the keyboard
		 * between the check and focus() lost it again. */
		XGrabServer(dpy);
		overridefocus = focusedpopup();
		/* A popup the panel opened from the keyboard: back to the panel,
		 * on the pill that opened it (#534). */
		if (!overridefocus && (!barfocus || barfocus == win || !focusbar(barfocus)))
			focus(NULL);
		XUngrabServer(dpy);
		XFlush(dpy);
	}

	for (ow = &overridewindows; *ow && (*ow)->win != win; ow = &(*ow)->next);
	if (*ow) {
		OverrideWindow *removed = *ow;

		*ow = removed->next;
		free(removed);
	}
}

void
unswallow(Client *c)
{
	/* The terminal's window back, and its own fullscreen mode (#533): one
	 * move from the mode the swallowed window was shown in. */
	int shownmode = c->cw.fsmode;

	#if SHOWWINICON
	freeicon(c);
	#endif
	c->cw = c->swallowing->cw;
	updatesizehints(c);
	int terminalmode = c->cw.fsmode;
	c->cw.fsmode = shownmode;
	setfullscreenmode(c, terminalmode, 1);

	free(c->swallowing);
	c->swallowing = NULL;

	XDeleteProperty(dpy, c->cw.win, netatom[NetClientList]);

	updatetitle(c);
	arrange(c->mon);
	XMapWindow(dpy, c->cw.win);
	XMoveResizeWindow(dpy, c->cw.win, c->x, c->y, c->w, c->h);
	setclientstate(c, NormalState);
	focus(NULL);
	arrange(c->mon);
	configure(c);
	updateclientlist();
}

#if 0 /* disabled: dwm no longer creates its own bar window; the external
         Quickshell panel is adopted through updatealtbar() instead. */
void
updatebars(void)
{
	Monitor *m;
	XSetWindowAttributes wa = {
		.override_redirect = True,
		.background_pixmap = ParentRelative,
		.event_mask = ButtonPressMask|ExposureMask
	};
	XClassHint ch = {"dwm", "dwm"};
	for (m = mons; m; m = m->next) {
		if (m->barwin)
			continue;
		m->barwin = XCreateWindow(dpy, root, m->wx, m->by, m->ww, bh, 0, DefaultDepth(dpy, screen),
				CopyFromParent, DefaultVisual(dpy, screen),
				CWOverrideRedirect|CWBackPixmap|CWEventMask, &wa);
		XDefineCursor(dpy, m->barwin, cursor[CurNormal]->cursor);
		XMapRaised(dpy, m->barwin);
		XSetClassHint(dpy, m->barwin, &ch);
	}
}
#endif

void
updatebarpos(Monitor *m)
{
	m->wy = m->my;
	m->wh = m->mh;
	if (m->showbar) {
		m->wh -= m->bh;
		m->by = m->topbar ? m->wy : m->wy + m->wh;
		m->wy = m->topbar ? m->wy + m->bh : m->wy;
	} else
		m->by = -m->bh;
}

static int
updatealtbar(Monitor *m, Window win, XWindowAttributes *wa)
{
	int changed, newbh, newtopbar;
	XWindowAttributes current;

	if (!m || !wa)
		return 0;
	if (wa->override_redirect)
		return 0;
	/* A monitor keeps one bar while it is shown: a second one (the panel
	 * Quickshell maps before it destroys the old one on a reload) takes the
	 * place when the first goes (unmanagealtbar rescans). Two taking it in
	 * turn on each ConfigureNotify raised each other without end (#280 VM). */
	if (m->barwin && m->barwin != win
	    && XGetWindowAttributes(dpy, m->barwin, &current)
	    && current.map_state == IsViewable)
		return 0;

	newtopbar = wa->y < m->my + m->mh / 2;
	newbh = wa->height > 0 ? wa->height : bh;
	changed = m->barwin != win || m->topbar != newtopbar || m->bh != newbh;
	m->barwin = win;
	m->topbar = newtopbar;
	m->bh = newbh;
	bh = m->bh;
	updatebarpos(m);
	return changed;
}

/* Cache WM_CLASS on the client. attachbottom() inspects every existing client
 * on the monitor and used to issue one XGetClassHint round-trip per client per
 * attach, which reconcilemonitortags() turned into a monitors x clients^2 walk
 * on every hotplug. WM_CLASS is fixed for the lifetime of nearly every window,
 * and propertynotify() refreshes the cache for the ones that set it late.
 * Both fields are left empty when the window has no WM_CLASS. */
void
updateclass(Client *c)
{
	XClassHint ch = { NULL, NULL };

	c->cw.class[0] = '\0';
	c->cw.instance[0] = '\0';
	if (!XGetClassHint(dpy, c->cw.win, &ch))
		return;
	if (ch.res_class) {
		copystr(c->cw.class, sizeof c->cw.class, ch.res_class);
		XFree(ch.res_class);
	}
	if (ch.res_name) {
		copystr(c->cw.instance, sizeof c->cw.instance, ch.res_name);
		XFree(ch.res_name);
	}
}

void
updateclientlist(void)
{
	Client *c;
	Monitor *m;
	XWindowAttributes wa;
	Window *clients;
	unsigned long count, index;

	for (count = 0, m = mons; m; m = m->next) {
		if (m->barwin)
			count++;
		if (m->traywin)
			count++;
		for (c = m->clients; c; c = c->next)
			count++;
	}
	clients = ecalloc(count ? count : 1, sizeof(Window));
	index = 0;
	for (m = mons; m; m = m->next) {
		if (m->barwin && XGetWindowAttributes(dpy, m->barwin, &wa) &&
		    !wa.override_redirect)
			clients[index++] = m->barwin;
		if (m->traywin)
			clients[index++] = m->traywin;
		for (c = m->clients; c; c = c->next)
			clients[index++] = c->cw.win;
	}
	count = index;

	if (clientlistcachevalid && count == clientlistcachelen
	&& (!count || !memcmp(clients, clientlistcache, count * sizeof(Window)))) {
		free(clients);
		return;
	}

	if (count)
		XChangeProperty(dpy, root, netatom[NetClientList], XA_WINDOW, 32,
			PropModeReplace, (unsigned char *)clients, count);
	else
		XDeleteProperty(dpy, root, netatom[NetClientList]);

	free(clientlistcache);
	clientlistcache = clients;
	clientlistcachelen = count;
	clientlistcachevalid = 1;
	updatefullscreenmonitors();
}

/* Written only when the list changes, like updatelayoutprop: it is called on
 * every tag switch and client-list update, and a status client watches it. */
void
updatefullscreenmonitors(void)
{
	static long *cache;
	static unsigned int cachelen;
	static int cachevalid;
	Monitor *m;
	long *monitors;
	int logicalindex;
	unsigned int count = 0;

	for (m = mons; m; m = m->next)
		count++;
	monitors = count ? ecalloc(count, sizeof(*monitors)) : NULL;
	count = 0;
	for (m = mons; m; m = m->next) {
		if (!monitorhasfullscreen(m))
			continue;
		logicalindex = getmonlogicalindex(m);
		if (logicalindex >= 0)
			monitors[count++] = logicalindex;
	}
	if (cachevalid && count == cachelen
	&& (count == 0 || memcmp(monitors, cache, count * sizeof(*monitors)) == 0)) {
		free(monitors);
		return;
	}
	XChangeProperty(dpy, root, dwmfullscreenmonitorsatom, XA_CARDINAL, 32,
		PropModeReplace, (unsigned char *)monitors, count);
	free(cache);
	cache = monitors;
	cachelen = count;
	cachevalid = 1;
}

/* _DWM_MONITOR_TAGMASKS (#583): each monitor's tags, one mask a monitor in
 * logical order (as _DWM_MONITOR_DESKTOPS), so the panel and the overview
 * show the tags dwm uses instead of working the split out again. A property
 * of its own: _DWM_MONITOR_DESKTOPS keeps its five numbers a monitor, so a
 * reader from before still reads it. Written only when a mask changes, which
 * is when the monitors do. */
static void
updatemonitortagmasks(int count)
{
	static long *cache;
	static int cachelen = -1;
	long *masks;
	Monitor *m;
	int logicalindex;

	masks = ecalloc(count, sizeof(long));
	for (m = mons; m; m = m->next) {
		logicalindex = getmonlogicalindex(m);
		if (logicalindex >= 0 && logicalindex < count)
			masks[logicalindex] = getmontagmask(m->num);
	}
	if (cachelen == count && !memcmp(cache, masks, count * sizeof(long))) {
		free(masks);
		return;
	}
	XChangeProperty(dpy, root, netatom[NetDwmMonitorTagMasks], XA_CARDINAL, 32,
		PropModeReplace, (unsigned char *)masks, count);
	free(cache);
	cache = masks;
	cachelen = count;
}

void
updatecurrentdesktop(void)
{
	long data[] = { 0 };
	long *monitor_desktops;
	Monitor *m;
	int count, i, logicalindex;
	unsigned int tagset = selmon->tagset[selmon->seltags];

	for (i = 0; i < TAGSLENGTH && !(tagset & 1 << i); i++);

	if (i < TAGSLENGTH) {
		data[0] = i;
	} else {
		data[0] = 0;
	}

	ewmh_replace_root_cardinal(netatom[NetCurrentDesktop], data, 1);

	for (count = 0, m = mons; m; m = m->next)
		count++;
	if (count == 0)
		return;

	monitor_desktops = ecalloc(count * 5, sizeof(long));
	for (m = mons; m; m = m->next) {
		logicalindex = getmonlogicalindex(m);
		if (logicalindex < 0 || logicalindex >= count)
			continue;

		tagset = m->tagset[m->seltags];
		for (i = 0; i < TAGSLENGTH && !(tagset & 1 << i); i++);
		monitor_desktops[logicalindex * 5] = m->mx;
		monitor_desktops[logicalindex * 5 + 1] = m->my;
		monitor_desktops[logicalindex * 5 + 2] = m->mw;
		monitor_desktops[logicalindex * 5 + 3] = m->mh;
		monitor_desktops[logicalindex * 5 + 4] = i < TAGSLENGTH ? i : 0;
	}
	XChangeProperty(dpy, root, netatom[NetDwmMonitorDesktops], XA_INTEGER, 32,
		PropModeReplace, (unsigned char *)monitor_desktops, count * 5);
	free(monitor_desktops);
	updatemonitortagmasks(count);
	updateselectedmonitor();
	updatefullscreenmonitors();
	updatelayoutprop();
}

void
updateselectedmonitor(void)
{
	long data[] = { 0 };
	int logicalindex;

	if (!selmon)
		return;
	logicalindex = getmonlogicalindex(selmon);
	if (logicalindex < 0
	|| (selectedmonitorcachevalid && logicalindex == selectedmonitorcache))
		return;
	data[0] = logicalindex;
	ewmh_replace_root_cardinal(netatom[NetDwmSelectedMonitor], data, 1);
	selectedmonitorcache = logicalindex;
	selectedmonitorcachevalid = 1;
}

/* Publish the selected monitor's layout for the current tag as an index into
 * layouts[] (the same index hotkeys.toml's layout_idx uses), so a status
 * client can show and highlight it. Written only when the value changes: a
 * status client watches this property. */
void
updatelayoutprop(void)
{
	static long cache = -1;
	long data[] = { 0 };
	long idx;

	/* The settings follow the selected monitor and tag too (#479). */
	updatelayoutsettingsprop();
	if (!selmon)
		return;
	idx = (long)(selmon->lt[selmon->sellt] - layouts);
	if (idx < 0 || idx >= (long)LENGTH(layouts) || idx == cache)
		return;
	data[0] = idx;
	ewmh_replace_root_cardinal(netatom[NetDwmLayout], data, 1);
	cache = idx;
}

/* The selected monitor's master size, master count and gap for its current
 * tag (#479): CARDINAL 5, the logical monitor index, the tag (0 for a view of
 * several tags), the master size in percent, the master count and the gap in
 * pixels. Written only when a value changes: the Settings pane watches it. */
void
updatelayoutsettingsprop(void)
{
	static long cache[5];
	static int cachevalid;
	long data[5];
	unsigned int tag, tagset;

	if (!selmon || !selmon->pertag)
		return;
	tag = selmon->pertag->curtag;
	tagset = selmon->tagset[selmon->seltags];
	data[0] = MAX(0, getmonlogicalindex(selmon));
	/* A view of several tags uses its first tag's values, but saving them
	 * would change that one tag: publish 0, which Settings does not save. */
	data[1] = tag <= LENGTH(tags) && !(tagset & (tagset - 1)) ? (long)tag : 0;
	data[2] = (long)(selmon->mfact * 100.0f + 0.5f);
	data[3] = MAX(0, selmon->nmaster);
	data[4] = MAX(0, selmon->gap);
	if (cachevalid && !memcmp(data, cache, sizeof(data)))
		return;
	ewmh_replace_root_cardinal(netatom[NetDwmLayoutSettings], data, 5);
	memcpy(cache, data, sizeof(data));
	cachevalid = 1;
}

#define SAVED_MFACT   1u
#define SAVED_NMASTER 2u
#define SAVED_GAP     4u

/* The value layout.toml sets for one tag of one logical monitor, or the
 * default when no entry sets it: the later entry wins, as when applying.
 * Returns which of the three an entry sets (SAVED_*), so a value saved equal to
 * the default still counts as saved. */
static unsigned int
savedlayoutvalues(const LayoutSetting *set, int n, int index, unsigned int tag,
		float *mf, int *nm, int *gap)
{
	unsigned int saved = 0;
	int i;

	*mf = mfact;
	*nm = nmaster;
	*gap = 0;
	for (i = 0; i < n; i++) {
		if (set[i].monitor != index || set[i].tag != (int)tag)
			continue;
		if (set[i].mfact >= 0) {
			*mf = set[i].mfact / 100.0f;
			saved |= SAVED_MFACT;
		}
		if (set[i].nmaster >= 0) {
			*nm = set[i].nmaster;
			saved |= SAVED_NMASTER;
		}
		if (set[i].gap >= 0) {
			*gap = set[i].gap;
			saved |= SAVED_GAP;
		}
	}
	return saved;
}

/* layout.toml's saved values (#479). With FORCE (the monitors changed), a
 * monitor that is new or now has another logical index starts every tag from
 * the defaults and takes its entries; a monitor that kept its index keeps its
 * live values. When the file changed, only the values whose saved setting
 * changed are applied (#515): a Settings save of one tag's gap must not undo a
 * live Super+H/L tweak on that tag's master size, or on any other tag or
 * monitor. A value changes when it is newly saved, no longer saved, or saved
 * with another value: saving one equal to the default still applies it over a
 * live change. An entry removed from the file sends its values back to the
 * defaults, as before. */
void
applysavedlayouts(int force)
{
	static unsigned int applied;
	static LayoutSetting *prev;
	static int nprev;
	Monitor *m;
	int index, changed, nm, pnm, gap, pgap;
	float mf, pmf;
	unsigned int t, saved, psaved, diff;

	changed = applied != rt_layouts_generation;
	if (!force && !changed)
		return;
	applied = rt_layouts_generation;
	for (m = mons; m; m = m->next) {
		if (!m->pertag)
			continue;
		index = getmonlogicalindex(m);
		if (m->layoutindex != index) {
			m->layoutindex = index;
			for (t = 1; t <= LENGTH(tags); t++) {
				savedlayoutvalues(rt_layouts, rt_nlayouts, index, t, &mf, &nm, &gap);
				m->pertag->mfacts[t] = mf;
				m->pertag->nmasters[t] = nm;
				m->pertag->gaps[t] = gap;
			}
			m->pertag->mfacts[0] = mfact;
			m->pertag->nmasters[0] = nmaster;
			m->pertag->gaps[0] = 0;
		} else if (changed) {
			for (t = 1; t <= LENGTH(tags); t++) {
				psaved = savedlayoutvalues(prev, nprev, index, t, &pmf, &pnm, &pgap);
				saved = savedlayoutvalues(rt_layouts, rt_nlayouts, index, t, &mf, &nm, &gap);
				diff = saved ^ psaved;
				if ((diff & SAVED_MFACT) || mf != pmf)
					m->pertag->mfacts[t] = mf;
				if ((diff & SAVED_NMASTER) || nm != pnm)
					m->pertag->nmasters[t] = nm;
				if ((diff & SAVED_GAP) || gap != pgap)
					m->pertag->gaps[t] = gap;
			}
		} else {
			continue;
		}
		m->mfact = m->pertag->mfacts[m->pertag->curtag];
		m->nmaster = m->pertag->nmasters[m->pertag->curtag];
		m->gap = m->pertag->gaps[m->pertag->curtag];
	}
	if (changed) {
		free(prev);
		prev = NULL;
		nprev = 0;
		if (rt_nlayouts > 0) {
			prev = ecalloc(rt_nlayouts, sizeof(*prev));
			memcpy(prev, rt_layouts, rt_nlayouts * sizeof(*prev));
			nprev = rt_nlayouts;
		}
	}
	arrange(NULL);
}

/* A status client asks for a layout by setting the root property
 * _DWM_SET_LAYOUT to an index into layouts[]. The request is consumed
 * (deleted) and range-checked, then applied to the selected monitor exactly as
 * the setlayout hotkey would. Any X client can set a root property, which is
 * the same trust the EWMH messages dwm already accepts carry. */
void
applylayoutrequest(void)
{
	Atom type;
	int format, status;
	unsigned long n, after;
	unsigned char *data = NULL;
	long idx;

	status = XGetWindowProperty(dpy, root, netatom[NetDwmSetLayout], 0, 1, False,
	    XA_CARDINAL, &type, &format, &n, &after, &data);
	XDeleteProperty(dpy, root, netatom[NetDwmSetLayout]);
	if (status != Success || !data ||
	    type != XA_CARDINAL || format != 32 || n != 1 || after != 0) {
		if (data)
			XFree(data);
		return;
	}
	idx = *(long *)data;
	if (idx >= 0 && idx < (long)LENGTH(layouts))
		setlayout(&(Arg){ .v = &layouts[idx] });
	XFree(data);
}

/* Floating-window title strips (#496, upstream dwm-titus #423), off unless
 * themes.toml turns them on: an override-redirect window dwm draws just above
 * a floating window on an allowed tag, never a frame (the client is not
 * reparented). Dragging it is the move key's movemouse(); its close control,
 * closeclient(). Tiled, fullscreen and windowed-fullscreen windows have none,
 * nor does an always-on-top one: the shell's own windows are, by their rules,
 * and have their own controls. 
 * No process, timer or library of its own; _DWM_TITLEBAR_FOR names its client. */
int
titleheight(Client *c)
{
	if (!titlebarsenabled || !c || !c->mon || fs_active(c->cw.fsmode) || c->alwaysontop
	    || !(c->tags & c->mon->tagset[c->mon->seltags] & titlebartags)
	    || (!c->isfloating && c->mon->lt[c->mon->sellt]->arrange))
		return 0;
	return MIN((int)drw->fonts->h + scaledpx(8), MAX(1, c->mon->wh / 4));
}

Client *
wintotitleclient(Window win)
{
	Monitor *m;
	Client *c;

	if (!win)
		return NULL;
	for (m = mons; m; m = m->next)
		for (c = m->clients; c; c = c->next)
			if (c->titlewin == win)
				return c;
	return NULL;
}

void
destroytitlebar(Client *c)
{
	if (c->titlewin)
		XDestroyWindow(dpy, c->titlewin);
	c->titlewin = None;
	c->titlefor = None;
	c->titlemapped = 0;
}

void
updatetitlebar(Client *c)
{
	int height = titleheight(c), width = MAX(1, WIDTH(c));
	XSetWindowAttributes wa = { .override_redirect = True,
		.event_mask = ButtonPressMask | ExposureMask | EnterWindowMask };
	XWindowChanges stack = { .sibling = c->cw.win, .stack_mode = Above };
	XClassHint class = { "dwm-titlebar", "DwmTitlebar" };

	if (!height || !ISVISIBLE(c)) {
		if (c->titlemapped)
			XUnmapWindow(dpy, c->titlewin);
		c->titlemapped = 0;
		return;
	}
	if (!c->titlewin) {
		c->titlewin = XCreateWindow(dpy, root, c->x, c->y - height, width, height, 0,
			CopyFromParent, InputOutput, CopyFromParent, CWOverrideRedirect | CWEventMask, &wa);
		if (!c->titlewin)
			return;
		XSetClassHint(dpy, c->titlewin, &class);
		XDefineCursor(dpy, c->titlewin, cursor[CurMove]->cursor);
		c->titlefor = None;
	}
	/* Swallowing gives the client another window: the strip names this one. */
	if (c->titlefor != c->cw.win) {
		XChangeProperty(dpy, c->titlewin, titlebarforatom, XA_WINDOW, 32,
			PropModeReplace, (unsigned char *)&c->cw.win, 1);
		c->titlefor = c->cw.win;
	}
	XMoveResizeWindow(dpy, c->titlewin, c->x, c->y - height, width, height);
	if (drw->w < (unsigned int)width || drw->h < (unsigned int)height)
		drw_resize(drw, MAX(drw->w, (unsigned int)width), MAX(drw->h, (unsigned int)height));
	drw_setscheme(drw, scheme[c == c->mon->sel ? SchemeSel : SchemeNorm]);
	drw_rect(drw, 0, 0, width, height, 1, 1);
	if (width > height)
		drw_text(drw, 0, 0, width - height, height, lrpad / 2, c->name, 0);
	drw_text(drw, MAX(0, width - height), 0, MIN(width, height), height,
		MAX(0, (height - (int)TEXTW("x") + lrpad) / 2), "x", 0);
	drw_map(drw, c->titlewin, 0, 0, width, height);
	if (!c->titlemapped)
		XMapWindow(dpy, c->titlewin);
	c->titlemapped = 1;
	XConfigureWindow(dpy, c->titlewin, CWSibling | CWStackMode, &stack);
}

void
updatetitlebars(void)
{
	Monitor *m;
	Client *c;

	for (m = mons; m; m = m->next)
		for (c = m->clients; c; c = c->next)
			if (c->titlemapped || titleheight(c))
				updatetitlebar(c);
}

/* Each strip just above its client, after anything that restacked them. */
void
restacktitlebars(void)
{
	Monitor *m;
	Client *c;
	XWindowChanges stack = { .stack_mode = Above };

	for (m = mons; m; m = m->next)
		for (c = m->clients; c; c = c->next)
			if (c->titlemapped) {
				stack.sibling = c->cw.win;
				XConfigureWindow(dpy, c->titlewin, CWSibling | CWStackMode, &stack);
			}
}

/* The keyboard layout (#470, upstream dwm-titus #383): dwm reads and sets
 * the XKB group, nothing more. It publishes _DWM_KEYBOARD_GROUP, CARDINAL 2
 * (the active group from 0 and the number of groups), and
 * _DWM_KEYBOARD_SYMBOLS, the keymap's symbols name ("pc+us+de:2+inet(evdev)"),
 * from which the state bridge names the groups. Without XKB neither is set,
 * and requests are ignored. */
void
setupxkb(void)
{
	int opcode, eventbase, error, major = XkbMajorVersion, minor = XkbMinorVersion;
	const unsigned int names = XkbSymbolsNameMask | XkbGroupNamesMask;

	if (!XkbQueryExtension(dpy, &opcode, &eventbase, &error, &major, &minor))
		return;
	/* Group changes only, not every modifier press; and keymap changes
	 * (setxkbmap), which can change the groups and their names. */
	if (!XkbSelectEventDetails(dpy, XkbUseCoreKbd, XkbStateNotify,
	        XkbGroupStateMask, XkbGroupStateMask)
	    || !XkbSelectEventDetails(dpy, XkbUseCoreKbd, XkbNamesNotify, names, names)
	    || !XkbSelectEventDetails(dpy, XkbUseCoreKbd, XkbControlsNotify,
	        XkbAllControlsMask, XkbAllControlsMask)
	    || !XkbSelectEvents(dpy, XkbUseCoreKbd, XkbNewKeyboardNotifyMask,
	        XkbNewKeyboardNotifyMask))
		return;
	xkbeventtype = eventbase + XkbEventCode;
	updatekeyboard(1);
}

/* Publishes the group (and, with REREAD, first reads the group count and
 * symbols again); a property is written only when its value changed. */
void
updatekeyboard(int reread)
{
	static long cache[2] = { -1, -1 };
	static char symbols[512];
	XkbStateRec state;
	XkbDescPtr xkb;
	char *name;
	long data[2];

	if (xkbeventtype < 0)
		return;
	if (reread && (xkb = XkbAllocKeyboard())) {
		xkb->device_spec = XkbUseCoreKbd;
		if (XkbGetControls(dpy, XkbAllControlsMask, xkb) == Success && xkb->ctrls)
			keyboardgroups = MAX(1, MIN(XkbNumKbdGroups, (int)xkb->ctrls->num_groups));
		if (XkbGetNames(dpy, XkbSymbolsNameMask, xkb) == Success && xkb->names
		    && xkb->names->symbols != None
		    && (name = XGetAtomName(dpy, xkb->names->symbols))) {
			if (strcmp(name, symbols) != 0) {
				copystr(symbols, sizeof(symbols), name);
				XChangeProperty(dpy, root, netatom[NetDwmKeyboardSymbols],
					XInternAtom(dpy, "UTF8_STRING", False), 8, PropModeReplace,
					(unsigned char *)symbols, (int)strlen(symbols));
			}
			XFree(name);
		}
		XkbFreeKeyboard(xkb, 0, True);
	}
	if (XkbGetState(dpy, XkbUseCoreKbd, &state) != Success)
		return;
	data[0] = MIN(state.group, keyboardgroups - 1);
	data[1] = keyboardgroups;
	if (data[0] == cache[0] && data[1] == cache[1])
		return;
	ewmh_replace_root_cardinal(netatom[NetDwmKeyboardGroup], data, 2);
	cache[0] = data[0];
	cache[1] = data[1];
}

void
xkbnotify(XEvent *e)
{
	XkbEvent *ev = (XkbEvent *)e;

	switch (ev->any.xkb_type) {
	case XkbStateNotify:
		updatekeyboard(0);
		break;
	case XkbNewKeyboardNotify:
	case XkbNamesNotify:
	case XkbControlsNotify:
		updatekeyboard(1);
		break;
	}
}

/* _DWM_SET_KEYBOARD_GROUP, CARDINAL 1: a group from 0 (past the last one, the
 * last), or KBGROUPNEXT or KBGROUPPREV, which wrap. Consumed like
 * _DWM_SET_LAYOUT, and taken from the server's group at that moment, so quick
 * requests step one group each. */
#define KBGROUPNEXT 0x100
#define KBGROUPPREV 0x101
void
applykeyboardrequest(void)
{
	Atom type;
	int format, status, target, lock;
	unsigned long n, after;
	unsigned char *data = NULL;
	XkbStateRec state;
	long request;

	status = XGetWindowProperty(dpy, root, netatom[NetDwmSetKeyboardGroup], 0, 1, False,
	    XA_CARDINAL, &type, &format, &n, &after, &data);
	XDeleteProperty(dpy, root, netatom[NetDwmSetKeyboardGroup]);
	if (status != Success || !data ||
	    type != XA_CARDINAL || format != 32 || n != 1 || after != 0) {
		if (data)
			XFree(data);
		return;
	}
	request = *(long *)data;
	XFree(data);
	if (xkbeventtype < 0 || XkbGetState(dpy, XkbUseCoreKbd, &state) != Success)
		return;
	if (request == KBGROUPNEXT)
		target = (state.group + 1) % keyboardgroups;
	else if (request == KBGROUPPREV)
		target = (state.group + keyboardgroups - 1) % keyboardgroups;
	else if (request >= 0 && request < XkbNumKbdGroups)
		target = MIN((int)request, keyboardgroups - 1);
	else
		return;
	/* The effective group is the base, latched and locked groups added
	 * (wrapped, XKB's default): lock what makes it TARGET, even with a
	 * group latched or held. The two are signed counts in unsigned shorts. */
	if (target != state.group) {
		lock = (target - (short)state.base_group - (short)state.latched_group) % keyboardgroups;
		XkbLockGroup(dpy, XkbUseCoreKbd, (unsigned int)(lock < 0 ? lock + keyboardgroups : lock));
	}
}

#if SHOWWINICON
void
updateicon(Client *c)
{
	freeicon(c);
	c->cw.icon = geticonprop(c->cw.win, &c->cw.icw, &c->cw.ich);
}
#endif

int
updategeom(void)
{
	int dirty = 0;

#ifdef XINERAMA
	if (XineramaIsActive(dpy)) {
		int i, j, n, nn;
		Client *c;
		Monitor *m;
		XineramaScreenInfo *info = XineramaQueryScreens(dpy, &nn);
		XineramaScreenInfo *unique = NULL;

		for (n = 0, m = mons; m; m = m->next, n++);

		unique = ecalloc(nn, sizeof(XineramaScreenInfo));
		for (i = 0, j = 0; i < nn; i++)
			if (isuniquegeom(unique, j, &info[i]))
				memcpy(&unique[j++], &info[i], sizeof(XineramaScreenInfo));
		XFree(info);
		nn = j;

		for (i = n; i < nn; i++) {
			for (m = mons; m && m->next; m = m->next);
			if (m)
				m->next = createmon();
			else
				mons = createmon();
		}
		for (i = 0, m = mons; i < nn && m; m = m->next, i++)
			if (i >= n
			|| unique[i].x_org != m->mx || unique[i].y_org != m->my
			|| unique[i].width != m->mw || unique[i].height != m->mh)
			{
				dirty = 1;
				m->num = i;
				m->mx = m->wx = unique[i].x_org;
				m->my = m->wy = unique[i].y_org;
				m->mw = m->ww = unique[i].width;
				m->mh = m->wh = unique[i].height;
				updatebarpos(m);
			}

		for (i = nn; i < n; i++) {
			for (m = mons; m && m->next; m = m->next);
			/* Also without windows: what dwm publishes names it. */
			dirty = 1;
			while ((c = m->clients)) {
				m->clients = c->next;
				detachstack(c);
				c->mon = mons;
				attach(c);
				attachstack(c);
			}
			if (m == selmon)
				selmon = mons;
			cleanupmon(m);
		}
		free(unique);
	} else
#endif
	{
		if (!mons)
			mons = createmon();
		if (mons->mw != sw || mons->mh != sh) {
			dirty = 1;
			mons->mw = mons->ww = sw;
			mons->mh = mons->wh = sh;
			updatebarpos(mons);
		}
	}
	if (dirty) {
		/* Monitor numbers and geometry both feed the cached tag masks. */
		invalidatemontagmasks();
		selmon = mons;
		selmon = wintomon(root);
	}
	return dirty;
}

void
updatenumlockmask(void)
{
	unsigned int i, j;
	XModifierKeymap *modmap;

	numlockmask = 0;
	modmap = XGetModifierMapping(dpy);
	for (i = 0; i < 8; i++)
		for (j = 0; j < modmap->max_keypermod; j++)
			if (modmap->modifiermap[i * modmap->max_keypermod + j]
				== XKeysymToKeycode(dpy, XK_Num_Lock))
				numlockmask = (1 << i);
	XFreeModifiermap(modmap);
}

void
updatesizehints(Client *c)
{
	long msize;
	XSizeHints size;

	if (!XGetWMNormalHints(dpy, c->cw.win, &size, &msize))

		size.flags = PSize;
	if (size.flags & PBaseSize) {
		c->basew = size.base_width;
		c->baseh = size.base_height;
	} else if (size.flags & PMinSize) {
		c->basew = size.min_width;
		c->baseh = size.min_height;
	} else
		c->basew = c->baseh = 0;
	if (size.flags & PResizeInc) {
		c->incw = size.width_inc;
		c->inch = size.height_inc;
	} else
		c->incw = c->inch = 0;
	if (size.flags & PMaxSize) {
		c->maxw = size.max_width;
		c->maxh = size.max_height;
	} else
		c->maxw = c->maxh = 0;
	if (size.flags & PMinSize) {
		c->minw = size.min_width;
		c->minh = size.min_height;
	} else if (size.flags & PBaseSize) {
		c->minw = size.base_width;
		c->minh = size.base_height;
	} else
		c->minw = c->minh = 0;
	if (size.flags & PAspect) {
		c->mina = (float)size.min_aspect.y / size.min_aspect.x;
		c->maxa = (float)size.max_aspect.x / size.max_aspect.y;
	} else
		c->maxa = c->mina = 0.0;
	c->isfixed = !c->cw.ignoresizehints
		&& (c->maxw && c->maxh && c->maxw == c->minw && c->maxh == c->minh);
}

void
updatestatus(void)
{
	if (!gettextprop(root, XA_WM_NAME, stext, sizeof(stext))) {
		strcpy(stext, "lyona:"VERSION);
		statusw = TEXTW(stext) - lrpad + 2;
	} else {
		char *text, *s, ch;

		statusw  = 0;
		for (text = s = stext; *s; s++) {
			if ((unsigned char)(*s) < ' ') {
				ch = *s;
				*s = '\0';
				statusw += TEXTW(text) - lrpad;
				*s = ch;
				text = s + 1;
			}
		}
		statusw += TEXTW(text) - lrpad + 2;

	}
	// drawbar(selmon);
}

void
updatetitle(Client *c)
{
	if (!gettextprop(c->cw.win, netatom[NetWMName], c->name, sizeof c->name))
		gettextprop(c->cw.win, XA_WM_NAME, c->name, sizeof c->name);
	if (c->name[0] == '\0')
		strcpy(c->name, broken);
	if (c->titlemapped)
		updatetitlebar(c);
}

void
updatewindowtype(Client *c)
{
	Atom states[NET_WM_STATE_MAX];
	Atom wtype = getatomprop(c, netatom[NetWMWindowType]);
	unsigned long nstates;

	nstates = getatomproplist(c, netatom[NetWMState], states, LENGTH(states), NULL);
	if (atomlistcontains(states, nstates, netatom[NetWMFullscreen]))
		fullscreenevent(c, FsEvClientOn);
	c->cw.ewmhabove = atomlistcontains(states, nstates, netatom[NetWMAbove])
		|| atomlistcontains(states, nstates, netatom[NetWMStaysOnTop]);
	if (wtype == netatom[NetWMWindowTypeDialog])
		c->isfloating = 1;
}

/* Window rules changed: each unmanaged overlay is matched again, and the
 * stacking follows (#497). */
void
refreshoverriderules(void)
{
	OverrideWindow *ow;

	for (ow = overridewindows; ow; ow = ow->next)
		updateoverridewindow(ow->win);
	restackprioritywindows();
}

void
updateoverridewindow(Window win)
{
	Atom states[NET_WM_STATE_MAX], types[NET_WM_STATE_MAX];
	OverrideWindow *ow;
	unsigned long nstates, ntypes;
	XClassHint ch = { NULL, NULL };
	char title[256];
	const char *class, *instance;
	int i;

	for (ow = overridewindows; ow && ow->win != win; ow = ow->next);
	if (!ow)
		return;
	/* An unmanaged window stays unmanaged: of a matching rule, only
	 * alwaysontop applies, and the last match wins (#497). */
	XGetClassHint(dpy, win, &ch);
	class = ch.res_class ? ch.res_class : broken;
	instance = ch.res_name ? ch.res_name : broken;
	title[0] = '\0';
	if (!gettextprop(win, netatom[NetWMName], title, sizeof title))
		gettextprop(win, XA_WM_NAME, title, sizeof title);
	ow->alwaysontop = 0;
	for (i = 0; i < rt_nrules; i++) {
		const Rule *r = &rt_rules[i];

		if ((!r->title || strstr(title, r->title))
		&& (!r->class || strstr(class, r->class))
		&& (!r->instance || strstr(instance, r->instance)))
			ow->alwaysontop = r->alwaysontop;
	}
	if (ch.res_class)
		XFree(ch.res_class);
	if (ch.res_name)
		XFree(ch.res_name);
	nstates = getwinatomproplist(win, netatom[NetWMState],
		states, LENGTH(states), NULL);
	ntypes = getwinatomproplist(win, netatom[NetWMWindowType],
		types, LENGTH(types), NULL);
	ow->raise = atomlistcontains(states, nstates, netatom[NetWMAbove])
		|| atomlistcontains(states, nstates, netatom[NetWMStaysOnTop])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeTooltip])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeNotification])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeMenu])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypePopupMenu])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeDropdownMenu])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeCombo])
		|| atomlistcontains(types, ntypes, netatom[NetWMWindowTypeDnd])
		|| atomlistcontains(types, ntypes, kdewindowtypeoverride)
		|| istransientforbar(win);
}

void
updatewmhints(Client *c)
{
	XWMHints *wmh;

	if ((wmh = XGetWMHints(dpy, c->cw.win))) {
		if (c == selmon->sel && wmh->flags & XUrgencyHint) {
			wmh->flags &= ~XUrgencyHint;
			XSetWMHints(dpy, c->cw.win, wmh);
		} else
			c->isurgent = (wmh->flags & XUrgencyHint) ? 1 : 0;
		if (wmh->flags & InputHint)
			c->neverfocus = !wmh->input;
		else
			c->neverfocus = 0;
		XFree(wmh);
	}
}

/* Focus the first visible client on the selected monitor carrying any of
 * `tags` and warp the pointer onto it. With no such client the pointer goes to
 * the monitor centre instead, so a warp-enabled view() never leaves it behind
 * on the monitor it came from. With a full-size shell window there (#643), the
 * window focused last, which view() has just focused again, keeps the focus:
 * another one would change what is in front. */
static void
focusfirsttagged(unsigned int tags)
{
	Client *c, *first = NULL;

	for (c = selmon->clients; c; c = c->next)
		if ((c->tags & tags) && ISVISIBLE(c)) {
			if (!first)
				first = c;
			if (c->behind || iscover(c)) {
				first = selmon->sel;
				break;
			}
		}
	if ((c = first)) {
		focus(c);
		if (cursorwarp && viewwarps)
			XWarpPointer(dpy, None, c->cw.win, 0, 0, 0, 0,
				c->w / 2, c->h / 2);
		return;
	}
	if (cursorwarp && viewwarps)
		XWarpPointer(dpy, None, root, 0, 0, 0, 0,
			selmon->mx + selmon->mw / 2, selmon->my + selmon->mh / 2);
}

void
view(const Arg *arg)
{
	int i;
	unsigned int tmptag;
	unsigned int montags;
	Monitor *targetmon = NULL;

	updatemonitorcount();

	if (arg->ui & TAGMASK) {
		montags = getmontagmask(selmon->num);

		if (!(arg->ui & montags)) {
			targetmon = montagowner(arg->ui);

			if (targetmon && targetmon != selmon) {
				if (selmon->sel)
					unfocus(selmon->sel, 0);
				selmon = targetmon;
				focus(NULL);
				montags = getmontagmask(selmon->num);
			} else {

				return;
			}
		}
	} else {
		montags = getmontagmask(selmon->num);
	}

	if ((arg->ui & TAGMASK) == selmon->tagset[selmon->seltags]) {
		if (targetmon) {

			arrange(selmon);
			focus(NULL);
			focusfirsttagged(arg->ui);
		}
		updatecurrentdesktop();
		return;
	}

	selmon->seltags ^= 1;
	if (arg->ui & TAGMASK) {
		selmon->tagset[selmon->seltags] = arg->ui & TAGMASK & montags;
		selmon->pertag->prevtag = selmon->pertag->curtag;

		if (arg->ui == ~0)
			selmon->pertag->curtag = 0;
		else {
			for (i = 0; !(arg->ui & 1 << i); i++) ;
			selmon->pertag->curtag = i + 1;
		}
	} else {
		tmptag = selmon->pertag->prevtag;
		selmon->pertag->prevtag = selmon->pertag->curtag;
		selmon->pertag->curtag = tmptag;
	}

	selmon->nmaster = selmon->pertag->nmasters[selmon->pertag->curtag];
	selmon->mfact = selmon->pertag->mfacts[selmon->pertag->curtag];
	selmon->gap = selmon->pertag->gaps[selmon->pertag->curtag];
	selmon->sellt = selmon->pertag->sellts[selmon->pertag->curtag];
	selmon->lt[selmon->sellt] = selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt];
	selmon->lt[selmon->sellt^1] = selmon->pertag->ltidxs[selmon->pertag->curtag][selmon->sellt^1];

	if (selmon->showbar != selmon->pertag->showbars[selmon->pertag->curtag])
		togglebar(NULL);

	arrange(selmon);
	focus(NULL);

	focusfirsttagged(arg->ui);
	updatecurrentdesktop();
}

pid_t
winpid(Window w)
{
	pid_t result = 0;

#ifdef __linux__
	xcb_res_client_id_spec_t spec = {0};
	spec.client = w;
	spec.mask = XCB_RES_CLIENT_ID_MASK_LOCAL_CLIENT_PID;

	xcb_generic_error_t *e = NULL;
	xcb_res_query_client_ids_cookie_t c = xcb_res_query_client_ids(xcon, 1, &spec);
	xcb_res_query_client_ids_reply_t *r = xcb_res_query_client_ids_reply(xcon, c, &e);

	if (!r)
		return (pid_t)0;

	xcb_res_client_id_value_iterator_t i = xcb_res_query_client_ids_ids_iterator(r);
	for (; i.rem; xcb_res_client_id_value_next(&i)) {
		spec = i.data->spec;
		if (spec.mask & XCB_RES_CLIENT_ID_MASK_LOCAL_CLIENT_PID) {
			uint32_t *t = xcb_res_client_id_value_value(i.data);
			result = *t;
			break;
		}
	}

	free(r);

	if (result == (pid_t)-1)
		result = 0;

#endif

#ifdef __OpenBSD__
        Atom type;
        int format;
        unsigned long len, bytes;
        unsigned char *prop;
        pid_t ret;

        if (XGetWindowProperty(dpy, w, XInternAtom(dpy, "_NET_WM_PID", 0), 0, 1, False, AnyPropertyType, &type, &format, &len, &bytes, &prop) != Success || !prop)
               return 0;

        ret = *(pid_t*)prop;
        XFree(prop);
        result = ret;

#endif
	return result;
}

Client *
wintoclient(Window w)
{
	Client *c;
	Monitor *m;

	for (m = mons; m; m = m->next)
		for (c = m->clients; c; c = c->next)
			if (c->cw.win == w)
				return c;
	return NULL;
}

Monitor *
wintomon(Window w)
{
	int x, y;
	Client *c;
	Monitor *m;

	if (w == root && getrootptr(&x, &y))
		return recttomon(x, y, 1, 1);
	for (m = mons; m; m = m->next)
		if (w == m->barwin || w == m->traywin)
			return m;
	if ((c = wintoclient(w)))
		return c->mon;
	return selmon;
}

int
wmclasscontains(Window win, const char *class, const char *name)
{
	XClassHint ch = { NULL, NULL };
	int res = 1;

	if (XGetClassHint(dpy, win, &ch)) {
		if (ch.res_name && strstr(ch.res_name, name) == NULL)
			res = 0;
		if (ch.res_class && strstr(ch.res_class, class) == NULL)
			res = 0;
	} else
		res = 0;

	if (ch.res_class)
		XFree(ch.res_class);
	if (ch.res_name)
		XFree(ch.res_name);

	return res;
}

int
xerror(Display *dpy, XErrorEvent *ee)
{
	if (ee->error_code == BadWindow
	|| (ee->request_code == X_SetInputFocus && ee->error_code == BadMatch)
	|| (ee->request_code == X_PolyText8 && ee->error_code == BadDrawable)
	|| (ee->request_code == X_PolyFillRectangle && ee->error_code == BadDrawable)
	|| (ee->request_code == X_PolySegment && ee->error_code == BadDrawable)
	|| (ee->request_code == X_ConfigureWindow && ee->error_code == BadMatch)
	|| (ee->request_code == X_GrabButton && ee->error_code == BadAccess)
	|| (ee->request_code == X_GrabKey && ee->error_code == BadAccess)
	|| (ee->request_code == X_CopyArea && ee->error_code == BadDrawable))
		return 0;
	fprintf(stderr, "dwm: fatal error: request code=%d, error code=%d\n",
		ee->request_code, ee->error_code);
	return xerrorxlib(dpy, ee);
}

int
xerrordummy(Display *dpy, XErrorEvent *ee)
{
	return 0;
}

int
xerrorstart(Display *dpy, XErrorEvent *ee)
{
	die("dwm: another window manager is already running");
	return -1;
}

void
zoom(const Arg *arg)
{
	Client *c = selmon->sel;

	if (!selmon->lt[selmon->sellt]->arrange || !c || c->isfloating)
		return;
	if (c == nexttiled(selmon->clients) && !(c = nexttiled(c->next)))
		return;
	pop(c);
}

void
updatemonitorcount(void)
{
	Monitor *m;
	int count = 0;

	for (m = mons; m; m = m->next)
		count++;

	count = count > 0 ? count : 1;
	if (count != monitorcount) {
		monitorcount = count;
		invalidatemontagmasks();
	}
}

int
getmonlogicalindex(Monitor *target)
{
	Monitor *m;
	Monitor *primary = NULL;
	int index = 0;

	if (!target || monitorcount <= 1)
		return 0;

	for (m = mons; m; m = m->next) {
		if (m->my >= 1080) {
			primary = m;
			break;
		}
	}

	if (!primary) {
		primary = mons;
	}

	if (target == primary) {
		return 0;
	}

	index = 1;
	for (m = mons; m; m = m->next) {
		if (m == target)
			return index;
		if (m != primary)
			index++;
	}

	return index;
}

/* First monitor whose tag mask covers any bit in `tags`, or NULL when no
 * monitor claims them. */
static Monitor *
montagowner(unsigned int tags)
{
	Monitor *m;

	for (m = mons; m; m = m->next)
		if (tags & getmontagmask(m->num))
			return m;
	return NULL;
}

/* getmontagmask() walks `mons` and then getmonlogicalindex() walks it twice
 * more, and the result depends only on the monitor layout -- so it is cached
 * per monitor and recomputed only here. */
static unsigned int
computemontagmask(int monnum)
{
	int tagspermon, extra, start, end, i;
	unsigned int mask = 0;
	Monitor *m;
	int logicalindex;

	for (m = mons; m; m = m->next) {
		if (m->num == monnum) {
			logicalindex = getmonlogicalindex(m);
			break;
		}
	}

	if (!m) {
		logicalindex = monnum;
	}

	if (logicalindex < 0 || monitorcount <= 0)
		return TAGMASK;

	if (monitorcount <= 1)
		return TAGMASK;

	/* An even split, with the leftover tags going to the first monitors in
	 * logical order, so the main monitor (index 0) never has fewer than
	 * another: 2 monitors are 1-5 / 6-9 (#550). DwmStateWindows.js's
	 * workspaceIndexesForMonitor() applies the same rule for the bar and
	 * the overview. */
	tagspermon = LENGTH(tags) / monitorcount;
	extra = LENGTH(tags) % monitorcount;

	start = logicalindex * tagspermon + MIN(logicalindex, extra);
	end = start + tagspermon + (logicalindex < extra);

	if (start >= LENGTH(tags)) start = LENGTH(tags) - 1;
	if (end > LENGTH(tags)) end = LENGTH(tags);
	if (start >= end) {
		return 1 << (monnum % LENGTH(tags));
	}

	for (i = start; i < end; i++)
		mask |= 1 << i;

	return mask ? mask : (1 << (monnum % LENGTH(tags)));
}

unsigned int
getmontagmask(int monnum)
{
	Monitor *m;

	for (m = mons; m; m = m->next) {
		if (m->num == monnum) {
			if (!m->tagmaskvalid) {
				m->tagmask = computemontagmask(monnum);
				m->tagmaskvalid = 1;
			}
			return m->tagmask;
		}
	}
	/* No monitor owns this number, so there is nowhere to cache it. */
	return computemontagmask(monnum);
}

/* The cached masks depend on the monitor list and on monitorcount, both of
 * which only change in updategeom(). */
void
invalidatemontagmasks(void)
{
	Monitor *m;

	for (m = mons; m; m = m->next)
		m->tagmaskvalid = 0;
}

void
reconcilemonitortags(void)
{
	Client *c, *next;
	Monitor *m;
	Monitor *owner;
	unsigned int fallbacktag, montags;
	int i, s, wasfocused, wasselected;

	updatemonitorcount();

	for (m = mons; m; m = m->next) {
		montags = getmontagmask(m->num);
		for (c = m->clients; c; c = next) {
			next = c->next;
			if (c->tags == TAGMASK)
				continue;
			if (c->tags & montags) {
				c->tags &= montags;
				setclientdesktop(c);
				continue;
			}

			for (owner = mons; owner; owner = owner->next)
				if (c->tags & getmontagmask(owner->num))
					break;
			if (!owner || owner == m)
				continue;

			wasselected = c == m->sel;
			wasfocused = wasselected && m == selmon;
			detach(c);
			detachstack(c);
			if (c->isfloating) {
				c->x = owner->mx + c->x - m->mx;
				c->y = owner->my + c->y - m->my;
				c->x = MAX(owner->wx,
					MIN(c->x, owner->wx + owner->ww - WIDTH(c)));
				c->y = MAX(owner->wy,
					MIN(c->y, owner->wy + owner->wh - HEIGHT(c)));
			}
			c->mon = owner;
			c->tags &= getmontagmask(owner->num);
			setclientdesktop(c);
			attachbottom(c);
			attachstack(c);
			if (wasselected)
				owner->sel = c;
			if (wasfocused)
				selmon = owner;
			if (c->isfloating)
				resizeclient(c, c->x, c->y, c->w, c->h);
		}
	}

	for (m = mons; m; m = m->next) {
		montags = getmontagmask(m->num);
		fallbacktag = 0;

		for (i = 0; i < LENGTH(tags); i++) {
			if (montags & (1 << i)) {
				fallbacktag = 1 << i;
				break;
			}
		}

		if (!fallbacktag)
			fallbacktag = 1;

		for (s = 0; s < 2; s++) {
			m->tagset[s] &= montags;
			if (!m->tagset[s])
				m->tagset[s] = fallbacktag;
		}

		if (m->tagset[m->seltags] == montags) {
			m->pertag->curtag = 0;
		} else if (m->pertag->curtag == 0
		|| !(m->tagset[m->seltags] & (1 << (m->pertag->curtag - 1)))) {
			for (i = 0; i < LENGTH(tags)
			     && !(m->tagset[m->seltags] & (1 << i)); i++);
			m->pertag->curtag = i < LENGTH(tags) ? i + 1 : 1;
		}

		if (m->tagset[m->seltags ^ 1] == montags) {
			m->pertag->prevtag = 0;
		} else if (m->pertag->prevtag == 0
		|| !(m->tagset[m->seltags ^ 1] & (1 << (m->pertag->prevtag - 1)))) {
			for (i = 0; i < LENGTH(tags)
			     && !(m->tagset[m->seltags ^ 1] & (1 << i)); i++);
			m->pertag->prevtag = i < LENGTH(tags) ? i + 1 : m->pertag->curtag;
		}

		m->nmaster = m->pertag->nmasters[m->pertag->curtag];
		m->mfact = m->pertag->mfacts[m->pertag->curtag];
		m->gap = m->pertag->gaps[m->pertag->curtag];
		m->sellt = m->pertag->sellts[m->pertag->curtag];
		m->lt[m->sellt] = m->pertag->ltidxs[m->pertag->curtag][m->sellt];
		m->lt[m->sellt ^ 1] = m->pertag->ltidxs[m->pertag->curtag][m->sellt ^ 1];
		m->showbar = m->pertag->showbars[m->pertag->curtag];
		updatebarpos(m);
	}
	if (dwmfullscreenmonitorsatom != None)
		updatefullscreenmonitors();
}

int
main(int argc, char *argv[])
{
	if (argc == 2 && !strcmp("-v", argv[1]))
		die("dwm-"VERSION);
	else if (argc != 1)
		die("usage: dwm [-v]");
	if (!setlocale(LC_CTYPE, "") || !XSupportsLocale())
		fputs("warning: no locale support\n", stderr);
	if (!(dpy = XOpenDisplay(NULL)))
		die("dwm: cannot open display");
	if (!(xcon = XGetXCBConnection(dpy)))
		die("dwm: cannot get xcb connection\n");
	checkotherwm();
	setup();
#ifdef __OpenBSD__
	if (pledge("stdio rpath proc exec ps", NULL) == -1)
		die("pledge");
#endif
	scan();
	runautostart();
	run();
	cleanup();
	XCloseDisplay(dpy);
	runautostop();
	return EXIT_SUCCESS;
}
