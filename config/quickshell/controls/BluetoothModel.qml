import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.core
import "../core/Protocol.js" as Protocol

Scope {
    id: root

    readonly property bool initialLoading: snapshotProcess.running

    property bool visible: false
    property bool settingsVisible: false
    property bool busy: false
    property string statusText: "Unavailable"
    // "on", "off" or "unavailable", as statusText says in words.
    property string linkState: "unavailable"
    readonly property bool scanning: scanProcess.running
    property string providerState: "idle"
    property string providerDetail: ""
    property string daemonState: "unknown"
    property string adapterState: "unknown"
    property string operationState: "unavailable"
    property var adapters: []
    property var devices: []
    property string message: ""
    property string actionOrigin: ""
    property string actionName: ""
    property string actionAddress: ""
    property string actionTarget: ""
    property string snapshotOrigin: ""
    property string scanOrigin: ""
    property bool actionFailed: false
    // The code the device wants typed, while it pairs.
    property string actionCode: ""
    property bool cancelling: false
    readonly property bool canCancel: root.busy && root.actionName === "bluetooth-pair" && !root.cancelling
    readonly property bool actionWatched: root.actionOrigin === "settings" ? root.settingsVisible : root.visible
    readonly property bool available: linkState !== "unavailable"
    readonly property bool powered: linkState === "on"
    readonly property bool actionsAvailable: operationState === "delegated"
    readonly property bool active: true

    function open() {
        root.visible = true;
        root.refresh();
    }

    function close() {
        if (!root.visible) return;
        root.visible = false;
        if (!root.busy) root.message = "";
        root.stopUnownedWork("panel");
    }

    function openSettings() {
        root.settingsVisible = true;
        root.refresh(false, "settings");
    }

    function closeSettings() {
        if (!root.settingsVisible) return;
        root.settingsVisible = false;
        root.stopUnownedWork("settings");
    }

    // Closing the window leaves an action to finish: only a failure is said,
    // as a notification.
    function notify(title, text) {
        Quickshell.execDetached(["notify-send", "-a", "lyona", "-i", "bluetooth", "--", title, text]);
    }

    // The code has to be readable until it is typed.
    function notifyCode() {
        root.notify("Pairing with " + root.actionTarget, "Type " + root.actionCode + " on it, then Enter.");
    }

    function stopUnownedWork(origin) {
        if (root.actionOrigin === origin && root.actionCode.length > 0 && !root.cancelling) root.notifyCode();
        if (root.snapshotOrigin === origin && snapshotProcess.running) snapshotProcess.running = false;
        if (root.scanOrigin === origin && scanProcess.running) scanProcess.running = false;
    }

    function toggle() {
        if (root.visible) root.close(); else root.open();
    }

    function refresh(scan, origin) {
        if (!root.active) return;
        if (scan) {
            if (!scanProcess.running) {
                root.scanOrigin = origin || (root.visible ? "panel" : "shared");
                scanProcess.running = true;
            }
            return;
        }
        if (!snapshotProcess.running) {
            root.snapshotOrigin = origin || (root.visible ? "panel" : "shared");
            snapshotProcess.running = true;
        }
    }

    function parseSnapshot(text) {
        const adapters = [];
        const devices = [];
        let protocolValid = false;
        let providerSeen = false;
        let malformed = false;
        root.daemonState = "unknown";
        root.adapterState = "unknown";
        root.operationState = "unavailable";

        for (const line of text.trim().split("\n")) {
            if (line.length === 0) continue;
            const fields = line.split("\t");
            if (fields[0] === "connectivity-protocol") {
                protocolValid = Protocol.validHeader(fields, 1);
            } else if (fields[0] === "provider") {
                if (fields.length < 5 || fields[1] !== "bluetooth") { malformed = true; continue; }
                providerSeen = true;
                root.providerState = fields[2];
                root.providerDetail = fields[4];
            } else if (fields[0] === "bluetooth-adapter") {
                if (fields.length < 7) { malformed = true; continue; }
                adapters.push({ "path": fields[1], "address": fields[2], "name": fields[3] === "-" ? "" : fields[3],
                    "powered": fields[4] === "yes", "discovering": fields[5] === "yes", "pairable": fields[6] === "yes" });
            } else if (fields[0] === "bluetooth-support") {
                if (fields.length < 4) { malformed = true; continue; }
                if (fields[1] === "daemon") root.daemonState = fields[2];
                else if (fields[1] === "adapter") root.adapterState = fields[2];
                else if (fields[1] === "operations") root.operationState = fields[2];
            } else if (fields[0] === "bluetooth-device") {
                if (fields.length < 8) { malformed = true; continue; }
                devices.push({ "path": fields[1], "address": fields[2], "name": fields[3] === "-" ? "" : fields[3],
                    "paired": fields[4] === "yes", "trusted": fields[5] === "yes",
                    "connected": fields[6] === "yes", "adapterPath": fields[7] === "-" ? "" : fields[7] });
            }
        }

        if (!protocolValid || !providerSeen || malformed) {
            root.providerState = "failure";
            root.providerDetail = !protocolValid ? "Unsupported connectivity protocol" : "Malformed Bluetooth provider record";
            root.statusText = "Unavailable";
            root.linkState = "unavailable";
            root.message = root.providerDetail;
            root.adapters = [];
            root.devices = [];
            return;
        }

        root.adapters = adapters;
        root.devices = devices;
        root.linkState = root.providerState !== "available" || adapters.length === 0 ? "unavailable"
            : adapters[0].powered ? "on" : "off";
        const connected = devices.filter(device => device.connected);
        root.statusText = root.linkState === "unavailable" ? "Unavailable" : root.linkState === "off" ? "Off"
            : connected.length === 0 ? "On, nothing connected"
            : connected.length === 1 ? "Connected: " + (connected[0].name || connected[0].address)
            : connected.length + " devices connected";
        if (root.providerState !== "available") root.message = root.providerDetail;
    }

    // What an action is called while it runs, and when it fails.
    readonly property var actionWords: ({
        "bluetooth-pair": ["Pairing with ", "Could not pair with "],
        "bluetooth-connect": ["Connecting to ", "Could not connect to "],
        "bluetooth-disconnect": ["Disconnecting ", "Could not disconnect "],
        "bluetooth-trust": ["Trusting ", "Could not trust "],
        "bluetooth-remove": ["Removing ", "Could not remove "],
        "bluetooth-power": ["Turning Bluetooth ", "Could not turn Bluetooth "]
    })

    // The device's name, or its address when it has not said one.
    function deviceName(address) {
        const device = root.devices.find(row => row.address === address);
        return device && device.name.length > 0 ? device.name : address;
    }

    function finishAction(exitCode, error) {
        const watched = root.actionWatched;
        // What was cancelled has not failed.
        const failed = exitCode !== 0 && !root.cancelling;
        const words = root.actionWords[root.actionName] || ["", "Bluetooth: "];
        const reason = error.split("\n")[0];
        root.busy = false;
        root.actionFailed = failed && watched;
        root.message = root.actionFailed ? words[1] + root.actionTarget
            + (reason.length > 0 ? ": " + reason : "") : "";
        if (failed && !watched) root.notify(words[1] + root.actionTarget, reason);
        root.actionCode = "";
        root.cancelling = false;
        root.actionOrigin = "";
        root.actionName = "";
        root.actionAddress = "";
        root.actionTarget = "";
        root.refresh(false);
    }

    function action(name, args, origin) {
        if (root.busy) return;
        const actionArgs = args || [];
        const address = actionArgs.length > 0 && name !== "bluetooth-power" ? actionArgs[0] : "";
        if (address.length > 0 && !/^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(address)) {
            root.message = "Invalid Bluetooth device address";
            return;
        }
        root.busy = true;
        root.actionFailed = false;
        root.actionOrigin = origin || "panel";
        root.actionName = name;
        root.actionAddress = address;
        root.actionTarget = address.length > 0 ? root.deviceName(address) : (actionArgs[0] || "");
        root.message = (root.actionWords[name] || ["", ""])[0] + root.actionTarget + "...";
        actionProcess.command = Commands.controlsHelperCommand(name, actionArgs);
        actionProcess.running = true;
    }

    // Ends the helper, which has BlueZ stop too, and then exits.
    function cancelPairing() {
        if (!root.canCancel) return;
        root.cancelling = true;
        root.message = "Cancelling the pairing with " + root.actionTarget + "...";
        actionProcess.running = false;
    }

    Process {
        id: snapshotProcess
        command: Commands.controlsHelperCommand("bluetooth-snapshot")
        stdout: StdioCollector { onStreamFinished: root.parseSnapshot(this.text) }
        stderr: StdioCollector { onStreamFinished: { const error = this.text.trim(); if (error.length > 0) root.message = error; } }
        onRunningChanged: if (!running) root.snapshotOrigin = ""
    }

    Process {
        id: scanProcess
        command: Commands.controlsHelperCommand("bluetooth-scan")
        stderr: StdioCollector {
            onStreamFinished: if (this.text.trim().length > 0) root.message = "Bluetooth discovery failed"
        }
        onRunningChanged: if (!running) {
            const completedOrigin = root.scanOrigin;
            if (root.active && !snapshotProcess.running) {
                root.snapshotOrigin = completedOrigin;
                snapshotProcess.running = true;
            }
            root.scanOrigin = "";
        }
    }

    // What the snapshot shows, as Quickshell already follows BlueZ over D-Bus
    // (#285): a change to any of it reads the snapshot again. This replaces a
    // resident D-Bus monitor process, which ran all session even without an
    // adapter.
    readonly property string bluezState: {
        const parts = [];
        for (const adapter of Bluetooth.adapters.values)
            parts.push([adapter.dbusPath, adapter.name, adapter.enabled, adapter.discovering,
                adapter.pairable].join("|"));
        for (const device of Bluetooth.devices.values)
            parts.push([device.dbusPath, device.name, device.paired, device.trusted,
                device.connected].join("|"));
        return parts.join("\n");
    }
    onBluezStateChanged: monitorSettleTimer.restart()

    Timer {
        id: monitorSettleTimer
        interval: 600
        onTriggered: root.refresh(false, "shared")
    }

    Process {
        id: actionProcess
        command: ["sh", "-c", "exit 0"]
        stdout: SplitParser {
            onRead: data => {
                const fields = data.split("\t");
                if (fields[0] !== "bluetooth-code" || fields.length < 2 || root.cancelling) return;
                root.message = "Type " + fields[1] + " on " + root.actionTarget + ", then Enter";
                // Said again for every key typed on the device.
                if (root.actionCode === fields[1]) return;
                root.actionCode = fields[1];
                if (!root.actionWatched) root.notifyCode();
            }
        }
        stderr: StdioCollector { id: actionError }
        onExited: exitCode => root.finishAction(exitCode, actionError.text.trim())
        // A helper that could not be started never exits.
        onRunningChanged: if (!running) Qt.callLater(function() {
            if (root.busy && !actionProcess.running)
                root.finishAction(127, "dwm-quickshell-controls could not be started");
        })
    }
}
