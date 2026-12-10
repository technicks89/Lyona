import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "DwmStateWindows.js" as WindowsLib

Scope {
    id: root

    property int currentWorkspace: 0
    property int focusedMonitorIndex: -1
    // Index into dwm's layouts[] for the selected monitor's current tag
    // (0 tile, 1 floating, 2 monocle), or -1 until dwm publishes _DWM_LAYOUT.
    property int layoutIndex: -1
    property var monitorWorkspaceRows: []
    // Each monitor's tag mask in logical order, from _DWM_MONITOR_TAGMASKS
    // (#583); [] from a dwm that publishes none.
    property var monitorTagMasks: []
    // The active XKB group from 0, and a label per group (#470), from
    // _DWM_KEYBOARD_GROUP and _DWM_KEYBOARD_SYMBOLS; -1 and [] until dwm
    // publishes them (or without XKB).
    property int keyboardGroup: -1
    property var keyboardLayouts: []
    readonly property string keyboardLabel: root.keyboardGroup >= 0
        && root.keyboardGroup < root.keyboardLayouts.length
        ? root.keyboardLayouts[root.keyboardGroup] : ""
    // Layout clicks not yet sent: one request runs at a time, and the rest
    // wait for it, so quick clicks each step one group. A request dwm does not
    // take drops the waiting ones.
    property int pendingKeyboardSteps: 0
    property var workspaceNames: ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    property var occupiedWorkspaces: []
    property var fullscreenMonitorIndexes: []
    property var runningApps: []
    property var windowStates: []
    property string activeWindowTitle: "Desktop"
    property string activeWindowId: ""
    // Each monitor's selected window by logical index ("" for none), from
    // _DWM_MONITOR_WINDOWS; empty with a dwm that does not publish it.
    property var monitorWindows: []
    property string activeWindowClass: "application-x-executable"
    property string statusText: ""
    property var statusSegments: []
    property bool batteryAvailable: false
    property int batteryPercent: 0
    property string batteryStatus: ""
    // The last raw text of each key. The watcher sends the whole state on every
    // change, and reassigning an unchanged list would still rebuild every view of it.
    property var rawValues: ({})

    function parseState(text) {
        const lines = text.trim().split("\n");

        for (const line of lines) {
            const separator = line.indexOf("=");

            if (separator < 0) {
                continue;
            }

            const key = line.slice(0, separator);
            const value = line.slice(separator + 1);

            if (root.rawValues[key] === value) {
                continue;
            }
            root.rawValues[key] = value;

            if (key === "current") {
                const parsed = parseInt(value, 10);

                root.currentWorkspace = isNaN(parsed) ? 0 : parsed;
            } else if (key === "monitor_desktops") {
                const fields = value.length > 0 ? value.split(",") : [];
                const rows = [];

                for (let index = 0; index + 4 < fields.length; index += 5) {
                    rows.push({
                        "x": parseInt(fields[index], 10),
                        "y": parseInt(fields[index + 1], 10),
                        "width": parseInt(fields[index + 2], 10),
                        "height": parseInt(fields[index + 3], 10),
                        "desktop": parseInt(fields[index + 4], 10)
                    });
                }
                root.monitorWorkspaceRows = rows;
            } else if (key === "monitor_tagmasks") {
                const masks = value.length > 0 ? value.split(",").map(function(field) {
                    return parseInt(field, 10);
                }) : [];

                root.monitorTagMasks = masks.every(function(mask) {
                    return !isNaN(mask) && mask > 0;
                }) ? masks : [];
            } else if (key === "focused_monitor") {
                const parsed = parseInt(value, 10);

                root.focusedMonitorIndex = isNaN(parsed) ? -1 : parsed;
            } else if (key === "layout") {
                const parsed = parseInt(value, 10);

                root.layoutIndex = isNaN(parsed) ? -1 : parsed;
            } else if (key === "keyboard_group") {
                const fields = value.split("|");
                const group = parseInt(fields[0], 10);
                const count = parseInt(fields[1], 10);

                root.keyboardGroup = fields.length === 2 && group >= 0 && group < count ? group : -1;
            } else if (key === "keyboard_layouts") {
                root.keyboardLayouts = value.length > 0 ? value.split("|") : [];
            } else if (key === "names") {
                root.workspaceNames = value.length > 0 ? value.split("|") : [];
            } else if (key === "occupied") {
                root.occupiedWorkspaces = value.length > 0 ? value.split("|").map(function(workspace) {
                    return parseInt(workspace, 10);
                }) : [];
            } else if (key === "fullscreen_monitors") {
                root.fullscreenMonitorIndexes = value.length > 0 ? value.split("|").map(function(monitor) {
                    return parseInt(monitor, 10);
                }) : [];
            } else if (key === "apps") {
                root.runningApps = value.length > 0 ? value.split("|").map(function(app) {
                    const separator = app.indexOf(":");
                    return { "windowId": app.slice(0, separator), "appClass": WindowsLib.decodeClass(app.slice(separator + 1)) };
                }) : [];
            } else if (key === "windows") {
                // Delegates to WindowsLib.parseWindows() (DwmStateWindows.js)
                // rather than repeating its field-splitting inline, so this
                // stays exactly what tst_dwm_state_windows.qml already covers
                // -- including decodeClass() for a percent-encoded class.
                root.windowStates = WindowsLib.parseWindows(value);
            } else if (key === "active_window") {
                root.activeWindowId = value;
            } else if (key === "monitor_windows") {
                root.monitorWindows = value.length > 0 ? value.split("|") : [];
            } else if (key === "title") {
                root.activeWindowTitle = value.length > 0 ? value : "Desktop";
            } else if (key === "class") {
                root.activeWindowClass = value.length > 0 ? WindowsLib.decodeClass(value) : "application-x-executable";
            } else if (key === "status") {
                root.statusText = value;
                root.updateStatusSegments();
            }
        }
    }

    // The title for the panel on SCREEN: its own monitor's window.
    function titleForScreen(screen) {
        return WindowsLib.titleForMonitor(root.monitorWindows, root.screenIndex(screen), root.activeWindowId,
            root.activeWindowTitle, root.windowStates);
    }

    function workspaceOccupied(index) {
        return root.occupiedWorkspaces.indexOf(index) !== -1;
    }

    function screenIndex(screen) {
        const pixelRatio = screen && screen.devicePixelRatio > 0
            ? screen.devicePixelRatio : 1;
        const pixelX = screen ? Math.round(screen.x) : 0;
        const pixelY = screen ? Math.round(screen.y) : 0;
        const pixelWidth = screen ? Math.round(screen.width * pixelRatio) : 0;
        const pixelHeight = screen ? Math.round(screen.height * pixelRatio) : 0;

        for (let index = 0; index < root.monitorWorkspaceRows.length; index++) {
            const row = root.monitorWorkspaceRows[index];
            const logicalMatch = screen && row.x === screen.x && row.y === screen.y
                && row.width === screen.width && row.height === screen.height;
            const pixelMatch = screen && row.x === pixelX && row.y === pixelY
                && row.width === pixelWidth && row.height === pixelHeight;

            if (logicalMatch || pixelMatch) {
                return index;
            }
        }

        for (let index = 0; index < Quickshell.screens.length; index++) {
            if (Quickshell.screens[index] === screen
                    || (screen && Quickshell.screens[index].name === screen.name)) {
                return index;
            }
        }

        return 0;
    }

    function screenForMonitorIndex(monitorIndex) {
        if (monitorIndex < 0 || monitorIndex >= root.monitorWorkspaceRows.length) {
            return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
        }

        const row = root.monitorWorkspaceRows[monitorIndex];
        for (let screenIndex = 0; screenIndex < Quickshell.screens.length; screenIndex++) {
            const screen = Quickshell.screens[screenIndex];
            const pixelRatio = screen.devicePixelRatio > 0 ? screen.devicePixelRatio : 1;
            const logicalMatch = row.x === screen.x && row.y === screen.y
                && row.width === screen.width && row.height === screen.height;
            const pixelMatch = row.x === Math.round(screen.x) && row.y === Math.round(screen.y)
                && row.width === Math.round(screen.width * pixelRatio)
                && row.height === Math.round(screen.height * pixelRatio);

            if (logicalMatch || pixelMatch) return screen;
        }

        return monitorIndex < Quickshell.screens.length
            ? Quickshell.screens[monitorIndex]
            : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
    }

    // Resolves each entry in `windows` to the tag/monitor it belongs to, for
    // the overview popup (Sprint 7 S7-03) to group by. The actual math is
    // DwmStateWindows.js's own pure workspaceIndexesForMonitor() range
    // check -- the same split monitorWorkspaceRows/workspaceNames already
    // describe -- kept out of this Scope so it stays directly unit-testable.
    function windowsByTag() {
        return WindowsLib.windowsByTag(root.windowStates, root.monitorWorkspaceRows, root.workspaceNames.length,
            root.monitorCount(), root.monitorTagMasks);
    }

    function focusedScreen() {
        if (root.focusedMonitorIndex >= 0) {
            return root.screenForMonitorIndex(root.focusedMonitorIndex);
        }

        for (let index = 0; index < root.monitorWorkspaceRows.length; index++) {
            if (root.monitorWorkspaceRows[index].desktop === root.currentWorkspace) {
                return root.screenForMonitorIndex(index);
            }
        }

        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function monitorCount() {
        return Math.max(1, root.monitorWorkspaceRows.length > 0
            ? root.monitorWorkspaceRows.length : Quickshell.screens.length);
    }

    // The tags dwm publishes for the monitor (#583), or dwm's rule worked out
    // here for a dwm from before (DwmStateWindows.js).
    function workspaceIndexes(screen) {
        return WindowsLib.monitorWorkspaceIndexes(root.screenIndex(screen), root.monitorCount(),
            root.workspaceNames.length, root.monitorTagMasks);
    }

    function currentWorkspaceForScreen(screen) {
        const logicalIndex = root.screenIndex(screen);
        const indexes = root.workspaceIndexes(screen);
        const reported = logicalIndex < root.monitorWorkspaceRows.length
            ? root.monitorWorkspaceRows[logicalIndex].desktop : root.currentWorkspace;

        return indexes.indexOf(reported) !== -1
            ? reported : (indexes.length > 0 ? indexes[0] : -1);
    }

    function switchWorkspaceForScreen(screen, index) {
        if (root.workspaceIndexes(screen).indexOf(index) === -1) {
            return;
        }

        root.switchWorkspace(index);
    }

    function updateStatusSegments() {
        const text = root.statusText.trim();

        root.batteryAvailable = false;
        root.batteryPercent = 0;
        root.batteryStatus = "";

        if (text.length === 0 || text.indexOf("lyona:") === 0) {
            root.statusSegments = [];
            return;
        }

        root.statusSegments = text.split(/\s+\|\s+| {2,}/).filter(function(segment) {
            const trimmed = segment.trim();

            if (trimmed.indexOf("BAT ") === 0) {
                const battery = trimmed.match(/^BAT\s+([0-9]+)%\s*(.*)$/);

                if (battery) {
                    root.batteryAvailable = true;
                    root.batteryPercent = Math.max(0, Math.min(100, parseInt(battery[1], 10)));
                    root.batteryStatus = battery[2].trim();
                }

                return false;
            }

            return trimmed.length > 0 && trimmed !== "AC"
                && trimmed.indexOf("NET ") !== 0 && trimmed.indexOf("VOL ") !== 0;
        });
    }

    function switchWorkspace(index) {
        switchWorkspaceProcess.command = Commands.stateHelperCommand("switch", [index.toString()]);
        switchWorkspaceProcess.running = true;
    }

    function focusWindow(windowId) {
        focusWindowProcess.command = Commands.stateHelperCommand("focus", [windowId]);
        focusWindowProcess.running = true;
    }

    // Closing a card from the overview (Sync Sprint 8 S8-04,
    // docs/sprints/completed/SYNC-SPRINT-8-OVERVIEW-INTERACTION.md) is not selmon->sel, the
    // only client dwm.c's own killclient() ever closes -- most cards are
    // not the focused window. No dwm.c change: dwm-quickshell-state's own
    // "close" action sends a plain WM_DELETE_WINDOW directly to the target.
    function closeWindow(windowId) {
        // Each request owns its command, even while an earlier close is running.
        Quickshell.execDetached(Commands.stateHelperCommand("close", [windowId]));
    }

    // Ask dwm to switch the selected monitor's current tag to a layout, by index
    // into its layouts[]. dwm ignores an index it does not have.
    function setLayout(index) {
        Quickshell.execDetached(Commands.stateHelperCommand("layout", [String(index)]));
    }

    // The next keyboard layout, after any request still running (#470).
    function nextKeyboardLayout() {
        if (root.keyboardLayouts.length < 2) return;
        root.pendingKeyboardSteps = Math.min(root.pendingKeyboardSteps + 1, 8);
        root.sendKeyboardStep();
    }

    function sendKeyboardStep() {
        if (keyboardProcess.running || root.pendingKeyboardSteps <= 0) return;
        root.pendingKeyboardSteps--;
        keyboardProcess.running = true;
    }

    Process {
        id: keyboardProcess

        command: Commands.stateHelperCommand("keyboard", ["next"])
        running: false
        onExited: exitCode => {
            if (exitCode !== 0) root.pendingKeyboardSteps = 0;
            else Qt.callLater(root.sendKeyboardStep);
        }
    }

    // Always on. Each record is the whole state, so a restarted watcher's
    // first one catches up on anything missed while it was down; it had no
    // restart at all before #279.
    WatchedProcess {
        id: stateWatch
        command: Commands.watchCommand(Commands.stateHelperCommand("watch"))
        active: true
        splitMarker: "\n\n"
        onLine: data => root.parseState(data)
    }

    Component.onCompleted: stateWatch.start()

    Process {
        id: switchWorkspaceProcess

        command: Commands.stateHelperCommand("switch", [root.currentWorkspace.toString()])
        running: false
    }

    Process {
        id: focusWindowProcess

        command: Commands.stateHelperCommand("focus", ["0"])
        running: false
    }
}
