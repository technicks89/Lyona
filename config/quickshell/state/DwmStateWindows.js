.pragma library

// Pure parsing/resolution helpers for the windows= field DwmState.qml's watch
// stream carries as of Sync Sprint 7 S7-01
// (docs/sprints/completed/SYNC-SPRINT-7-OVERVIEW-FOUNDATION.md). Split out of DwmState.qml the
// same way Sprint 6 S6-01 split PanelTooltipPosition.js out of
// PanelTooltip.qml: plain functions with no QML/Process dependency, so they
// are directly testable via qmltestrunner without instantiating a live
// "dwm-quickshell-state watch" Process, matching tst_display_layout.qml's and
// tst_system_information_protocol.qml's own precedent for testing a
// pure-logic library this way.

// A WM_CLASS is percent-encoded by dwm-quickshell-state's own
// sanitize_class() before it reaches windows=/apps=/class= ("%" -> %25,
// ":" -> %3A, "|" -> %7C, so a class value can never collide with this wire
// format's own field/record separators) and must be decoded back here, the
// same way Icons.qml's own decodeIconPart() already unwraps a percent-encoded
// icon name. A class with no encoded sequences (the common case) round-trips
// through decodeURIComponent() unchanged.
function decodeClass(value) {
    try {
        return decodeURIComponent(value);
    } catch (error) {
        return value;
    }
}

// windows=<id>:<desktop>:<class>:<title>|... (dwm-quickshell-state's own
// shape, S7-01). A title may itself contain ":" (a clock, a path), so
// everything after the third colon is rejoined rather than taken as a single
// field; "|" and control characters were already stripped from the title by
// dwm-quickshell-state's own sanitize_title() before it reached this line.
// class is decoded (never stripped) since it is percent-encoded, not
// space-replaced, so it always has exactly one colon-delimited field.
function parseWindows(value) {
    if (!value || value.length === 0) {
        return [];
    }

    return value.split("|").map(function(entry) {
        const fields = entry.split(":");

        return {
            "windowId": fields[0],
            "desktop": parseInt(fields[1], 10),
            "appClass": decodeClass(fields[2]),
            "title": fields.slice(3).join(":")
        };
    });
}

// The title one monitor's panel shows (#280 VM: the second monitor's panel showed
// the other monitor's window). monitorWindows is dwm's _DWM_MONITOR_WINDOWS,
// each monitor's selected window by logical index ("" for none); empty while a
// dwm without it still runs (after an update, until the next login), and then
// every panel keeps the one active title, as before. The active window keeps
// its full title; another monitor's window has the windows= title, whose "|"
// became a space.
function titleForMonitor(monitorWindows, monitorIndex, activeWindowId, activeTitle, windows) {
    if (!monitorWindows || monitorWindows.length === 0) {
        return activeTitle;
    }

    const windowId = monitorIndex >= 0 && monitorIndex < monitorWindows.length
        ? monitorWindows[monitorIndex] : "";

    if (windowId.length === 0) {
        return "Desktop";
    }
    if (windowId === activeWindowId) {
        return activeTitle;
    }
    for (const win of windows) {
        if (win.windowId === windowId) {
            return win.title.length > 0 ? win.title : "Desktop";
        }
    }

    return "Desktop";
}

// The workspaces a monitor owns, by its logical index (0 is the main
// monitor): the bits of the tag mask dwm publishes for it in
// _DWM_MONITOR_TAGMASKS (#583), so the bar and the overview show exactly the
// tags dwm uses. A dwm from before 2026.12.0-beta.1 publishes no masks (and
// one is still running after an update, until the user logs out), so without
// a usable mask this falls back to workspaceIndexesForMonitor(), dwm's rule
// worked out here. Takes plain values instead of a Quickshell screen, so it
// runs the same way with no display attached.
function monitorWorkspaceIndexes(monitorIndex, screenCount, workspaceCount, monitorTagMasks) {
    const masks = monitorTagMasks || [];

    if (workspaceCount > 0 && masks.length === screenCount && monitorIndex >= 0 && monitorIndex < masks.length) {
        const indexes = [];

        for (let index = 0; index < workspaceCount && index < 31; index++) {
            if (masks[monitorIndex] & (1 << index)) {
                indexes.push(index);
            }
        }
        if (indexes.length > 0) {
            return indexes;
        }
    }

    return workspaceIndexesForMonitor(monitorIndex, screenCount, workspaceCount);
}

// The fallback for a dwm that publishes no masks: the same rule as dwm.c's
// computemontagmask(), an even split with the leftover workspaces going to
// the first monitors in logical order, so the main monitor never has fewer
// than another (2 monitors: 1-5 / 6-9, #550).
function workspaceIndexesForMonitor(monitorIndex, screenCount, workspaceCount) {
    const indexes = [];

    if (workspaceCount <= 0 || screenCount <= 0) {
        return indexes;
    }

    const logicalIndex = Math.min(Math.max(0, monitorIndex), screenCount - 1);
    const workspacesPerScreen = Math.floor(workspaceCount / screenCount);
    const extra = workspaceCount % screenCount;
    let start = logicalIndex * workspacesPerScreen + Math.min(logicalIndex, extra);
    let end = start + workspacesPerScreen + (logicalIndex < extra ? 1 : 0);

    if (start >= workspaceCount) {
        start = workspaceCount - 1;
    }
    end = Math.min(end, workspaceCount);

    for (let index = start; index < end; index++) {
        indexes.push(index);
    }

    return indexes;
}

// A window's raw desktop number is already a global tag index -- the same
// number DwmPanel.qml's own workspaceIndexes(screen) model iterates and hands
// straight to DwmState.switchWorkspace() -- so resolving it only needs to
// find which monitor's range contains it. When rows are empty, use the
// caller's Quickshell screen count instead. A desktop that matches no range
// (a stale window mid monitor-layout change) falls back to tag 0 / monitor 0,
// the same defensive pattern DwmState.qml's screenForMonitorIndex() uses.
function resolveWindowLocation(desktop, monitorWorkspaceRows, workspaceCount, fallbackScreenCount, monitorTagMasks) {
    const screenCount = Math.max(1, monitorWorkspaceRows.length > 0
        ? monitorWorkspaceRows.length : (fallbackScreenCount || 0));

    for (let monitorIndex = 0; monitorIndex < screenCount; monitorIndex++) {
        if (monitorWorkspaceIndexes(monitorIndex, screenCount, workspaceCount, monitorTagMasks).indexOf(desktop) !== -1) {
            return { "tagIndex": desktop, "monitorIndex": monitorIndex };
        }
    }

    return { "tagIndex": 0, "monitorIndex": 0 };
}

// Decorates each parsed window entry with its resolved {tagIndex,
// monitorIndex}, ready for the overview popup (Sprint 7 S7-03) to group by
// tag without repeating this math.
function windowsByTag(windows, monitorWorkspaceRows, workspaceCount, fallbackScreenCount, monitorTagMasks) {
    return windows.map(function(win) {
        const location = resolveWindowLocation(win.desktop, monitorWorkspaceRows, workspaceCount, fallbackScreenCount,
            monitorTagMasks);

        return {
            "windowId": win.windowId,
            "desktop": win.desktop,
            "appClass": win.appClass,
            "title": win.title,
            "tagIndex": location.tagIndex,
            "monitorIndex": location.monitorIndex
        };
    });
}

// Groups a parsed windows list by resolved tag, in ascending tag order, for
// the overview popup (Sprint 7 S7-03, OverviewModel.qml) to render one
// SectionLabel per occupied tag -- an empty tag is simply absent, never an
// empty group, since there is nothing to show a heading for. OverviewModel.qml
// calls this directly; without it defined, its own `groups` property throws
// every time it evaluates, which is constantly (a real bug found and fixed
// alongside this file's other issues -- see CHANGELOG). Each window is also
// decorated with a `flatIndex`, a sequential 0-based index across the whole
// groups list in the exact order WindowOverview.qml's nested Repeaters render
// it (group by group, ascending tag, windows within a group in their
// existing order) -- Sprint 8 S8-01's keyboard navigation selects by this
// index rather than duplicating the traversal order in two places.
function groupByTag(windows, monitorWorkspaceRows, workspaceNames, fallbackScreenCount, monitorTagMasks) {
    const resolved = windowsByTag(windows, monitorWorkspaceRows, workspaceNames.length, fallbackScreenCount,
        monitorTagMasks);
    const byTag = {};
    const order = [];

    for (const win of resolved) {
        if (!(win.tagIndex in byTag)) {
            byTag[win.tagIndex] = [];
            order.push(win.tagIndex);
        }
        byTag[win.tagIndex].push(win);
    }

    order.sort(function(a, b) { return a - b; });

    let flatIndex = 0;

    return order.map(function(tagIndex) {
        const windowsInTag = byTag[tagIndex].map(function(win) {
            return Object.assign({}, win, { "flatIndex": flatIndex++ });
        });

        return {
            "tagIndex": tagIndex,
            "tagLabel": tagIndex < workspaceNames.length ? workspaceNames[tagIndex] : String(tagIndex + 1),
            "windows": windowsInTag
        };
    });
}
