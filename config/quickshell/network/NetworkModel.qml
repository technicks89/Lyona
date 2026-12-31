import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "../core/Protocol.js" as Protocol

Scope {
    id: root

    readonly property bool initialLoading: snapshotProcess.running || editorCheckProcess.running

    property bool visible: false
    property bool settingsVisible: false
    property bool busy: false
    // A refresh asked for while a snapshot is running, kept so it runs once the
    // snapshot ends instead of being dropped (Sync Sprint 12 S12-07).
    property bool refreshPending: false
    property bool refreshPendingRescan: false
    property bool editorAvailable: false
    property bool actionUsesPasswordStdin: false
    property bool wifiPasswordPromptVisible: false
    property string wifiPasswordPromptOrigin: ""
    // The network the prompt is for, kept so that a refresh meanwhile cannot
    // put another one in its place, and why it asks again.
    property var wifiPromptNetwork: null
    property string wifiPromptMessage: ""
    // The prompt was opened, or asks again: its field takes the keyboard.
    signal wifiPasswordAsked
    // The network an action joins, or null for any other action.
    property var actionNetwork: null
    // The saved profile an action starts, or null for any other action.
    property var actionProfile: null
    property int selectedIndex: 0
    property int selectedWifiIndex: -1
    property string statusText: "Offline"
    // "connected", "offline" or "unavailable", as statusText says in words.
    property string linkState: "offline"
    // A snapshot that looks for Wi-Fi networks again is running or waiting.
    property bool scanning: false
    // NetworkManager reports full connectivity ("connected", not site or
    // local only). Followed by the update indicator (Sync Sprint 16 R16-34).
    property bool online: false
    // Set once the first snapshot has been read, so that "online" changing
    // from its default at login is not taken for a connection coming up.
    property bool stateKnown: false
    property string message: ""
    property string providerState: "idle"
    property string providerDetail: ""
    property string operationState: "read-only"
    property string actionOrigin: ""
    property string actionLabel: ""
    property bool actionFailed: false
    property string wifiPassword: ""
    property var devices: []
    property var connections: []
    property var wifiNetworks: []
    property bool editorChecked: false
    // Joining a hidden network (#471, upstream dwm-titus #379). The prompt
    // opens once a snapshot has named the adapters, and a snapshot never closes
    // it: one that fails keeps a pending prompt waiting, and one that changes
    // the adapters only updates what it says.
    property bool hiddenPromptVisible: false
    property bool hiddenPromptPending: false
    property string hiddenSsid: ""
    property string hiddenSecurity: "wpa-psk"
    property string hiddenPassword: ""
    property string hiddenMessage: ""
    // The adapter the join uses (#534): chosen in the prompt when there are
    // several, else the connected one, else the first.
    property string hiddenDevice: ""
    readonly property string hiddenJoinDevice: {
        if (root.wifiDeviceNames.indexOf(root.hiddenDevice) >= 0) return root.hiddenDevice;
        const connected = root.devices.filter(function(device) {
            return device.type === "wifi" && device.state === "connected";
        });
        if (connected.length > 0) return connected[0].device;
        return root.wifiDeviceNames.length > 0 ? root.wifiDeviceNames[0] : "";
    }
    readonly property var wifiDeviceNames: root.devices.filter(function(device) {
        return device.type === "wifi";
    }).map(function(device) {
        return device.device;
    })
    readonly property bool promptVisible: root.wifiPasswordPromptVisible || root.hiddenPromptVisible

    readonly property var activeConnections: root.connections.filter(function(profile) {
        return profile.active;
    })
    readonly property var savedProfiles: root.connections.filter(function(profile) {
        return !profile.active && root.isSupportedProfile(profile.type);
    })
    readonly property bool active: true
    readonly property bool actionsAvailable: (providerState === "available" || providerState === "restricted")
        && operationState === "delegated"

    function isSupportedProfile(type) {
        return type === "802-3-ethernet" || type === "ethernet" || type === "802-11-wireless" || type === "wifi" || type === "vpn";
    }

    function isWifiProfile(type) {
        return type === "802-11-wireless" || type === "wifi";
    }

    function supportsFixedWifiSecurity(security) {
        const value = (security || "").toUpperCase();
        return value.indexOf("802.1X") < 0 && value !== "IEEE8021X" && value.indexOf("EAP") < 0
            && value.indexOf("ENTERPRISE") < 0;
    }

    function open() {
        root.visible = true;
        root.refresh(true);
    }

    // The shell closes what is not open too: that leaves Settings alone. A
    // snapshot that is running goes on, as the panel shows its state: cut short,
    // it read as "Unavailable" until the network next changed.
    function close() {
        if (!root.visible) return;
        root.visible = false;
        if (!hiddenJoinProcess.running) root.cancelHiddenPrompt();
        root.selectedIndex = 0;
        root.dropWifiPrompt("panel");
        if (!actionProcess.running) root.message = "";
    }

    function openSettings() {
        root.settingsVisible = true;
        root.refresh(false);
    }

    function closeSettings() {
        if (!root.settingsVisible) return;
        root.settingsVisible = false;
        root.dropWifiPrompt("settings");
    }

    // ORIGIN's window closes: its password prompt goes, not the other window's.
    function dropWifiPrompt(origin) {
        if (root.wifiPasswordPromptVisible && root.wifiPasswordPromptOrigin !== origin) return;
        root.selectedWifiIndex = -1;
        root.wifiPasswordPromptVisible = false;
        root.wifiPasswordPromptOrigin = "";
        root.wifiPromptNetwork = null;
        root.wifiPromptMessage = "";
        root.forgetTypedPassword();
    }

    // Not one an action is about to read.
    function forgetTypedPassword() {
        if (!root.actionUsesPasswordStdin) root.wifiPassword = "";
    }

    // Closing the window leaves an action to finish: only a failure is said,
    // as a notification.
    function notify(title, text) {
        Quickshell.execDetached(["notify-send", "-a", "lyona", "-i", "network-wireless", "--", title, text]);
    }

    function toggle() {
        if (root.visible) {
            root.close();
        } else {
            root.open();
        }
    }

    function refresh(rescanWifi) {
        if (!root.active) return;
        if (snapshotProcess.running) {
            root.refreshPending = true;
            root.refreshPendingRescan = root.refreshPendingRescan || rescanWifi === true;
            if (rescanWifi === true) root.scanning = true;
            return;
        }
        // Only before the first answer: a later refresh leaves the state as it
        // was, or Connect did nothing for as long as a scan took (#629).
        if (!root.stateKnown) root.providerState = "loading";
        // The Wi-Fi list only while a network window shows it (#285): a
        // change while both are closed reads the rest of the state alone.
        const wantWifi = root.visible || root.settingsVisible;
        root.scanning = rescanWifi === true && wantWifi;
        snapshotProcess.command = Commands.networkHelperCommand("snapshot",
            ["--wifi", wantWifi ? "yes" : "no", "--rescan", rescanWifi && wantWifi ? "yes" : "no"]);
        snapshotProcess.running = true;
        // nm-connection-editor is looked up once, not on every refresh.
        if (!root.editorChecked && !editorCheckProcess.running) {
            editorCheckProcess.running = true;
        }
    }

    function parseSnapshot(text) {
        const devices = [];
        const connections = [];
        const wifiNetworks = [];
        let protocolValid = false;
        let providerSeen = false;
        let malformed = false;
        let connectedDevice = "";
        let connectedName = "";
        let generalState = "";
        root.operationState = "read-only";

        for (const line of text.trim().split("\n")) {
            if (line.length === 0) continue;
            const fields = line.split("\t");
            if (fields[0] === "connectivity-protocol") {
                protocolValid = Protocol.validHeader(fields, 1);
            } else if (fields[0] === "provider") {
                if (fields.length < 5 || fields[1] !== "network") { malformed = true; continue; }
                providerSeen = true;
                root.providerState = fields[2];
                root.operationState = fields[3];
                root.providerDetail = fields[4];
            } else if (fields[0] === "network-state") {
                if (fields.length >= 2) generalState = fields[1];
            } else if (fields[0] === "network-device") {
                if (fields.length < 5) { malformed = true; continue; }
                devices.push({ "device": fields[1], "type": fields[2], "state": fields[3], "connection": fields[4] === "-" ? "" : fields[4] });
                if (connectedDevice.length === 0 && fields[3] === "connected") {
                    connectedDevice = fields[1];
                    connectedName = fields[4] === "-" ? fields[1] : fields[4];
                }
            } else if (fields[0] === "network-profile") {
                if (fields.length < 6) { malformed = true; continue; }
                connections.push({ "name": fields[1], "uuid": fields[2], "type": fields[3], "active": fields[4] === "yes", "device": fields[5] === "-" ? "" : fields[5] });
            } else if (fields[0] === "wifi-network") {
                if (fields.length < 8) { malformed = true; continue; }
                const security = fields[5] === "--" ? "" : fields[5];
                // "row" names it in the lists: two adapters can see one access point.
                wifiNetworks.push({ "row": fields[2] + " " + fields[7], "active": fields[1] === "*", "bssid": fields[2], "ssid": fields[3],
                    "signal": fields[4], "security": security, "channel": fields[6], "device": fields[7], "secured": security.length > 0 });
            }
        }

        if (!protocolValid || !providerSeen || malformed) {
            root.providerState = "failure";
            root.providerDetail = !protocolValid ? "Unsupported connectivity protocol" : "Malformed network provider record";
            root.statusText = "Unavailable";
            root.linkState = "unavailable";
            root.online = false;
            root.stateKnown = true;
            root.devices = [];
            root.connections = [];
            root.wifiNetworks = [];
            root.message = root.providerDetail;
            return;
        }

        root.devices = devices;
        root.connections = connections;
        // The same network stays selected wherever it is in the new list.
        const selected = root.selectedWifiNetwork();
        root.wifiNetworks = wifiNetworks;
        if (selected !== null)
            root.selectedWifiIndex = wifiNetworks.findIndex(network => network.bssid === selected.bssid
                && network.device === selected.device);
        root.online = generalState === "connected";
        root.stateKnown = true;
        const stateReadable = root.providerState === "available" || root.providerState === "restricted";
        // Unavailable names the missing service, such as "NetworkManager not
        // installed", rather than a bare "Unavailable" (#292).
        root.linkState = !stateReadable ? "unavailable" : connectedDevice.length > 0 ? "connected" : "offline";
        root.statusText = stateReadable ? (connectedDevice.length > 0 ? "Connected: " + connectedName : "Offline")
            : root.providerState === "unavailable" && root.providerDetail.length > 0 ? root.providerDetail
            : "Unavailable";
        if (root.providerState !== "available") root.message = root.providerDetail;
        else if (!root.actionFailed && !root.busy) root.message = "";
        if (root.selectedIndex >= connections.length) root.selectedIndex = Math.max(0, connections.length - 1);
        root.hiddenSnapshotRead();
    }

    // A snapshot was read: a pending prompt opens, and an open one says
    // whether there is an adapter to join with.
    function hiddenSnapshotRead() {
        if (root.hiddenPromptPending) {
            root.hiddenPromptPending = false;
            root.hiddenPromptVisible = true;
        }
        if (!root.hiddenPromptVisible || hiddenJoinProcess.running) return;
        const noAdapter = "No Wi-Fi adapter: connect one to join a network.";
        if (root.wifiDeviceNames.length === 0) root.hiddenMessage = noAdapter;
        else if (root.hiddenMessage === noAdapter) root.hiddenMessage = "";
    }

    function openHiddenPrompt() {
        if (root.busy || root.hiddenPromptVisible) return;
        root.hiddenPassword = "";
        root.hiddenMessage = "";
        root.dropWifiPrompt("panel");
        root.message = "";
        // Until a snapshot has been read the adapters are unknown.
        if (!root.stateKnown || snapshotProcess.running) {
            root.hiddenPromptPending = true;
            if (!snapshotProcess.running) root.refresh(false);
            return;
        }
        root.hiddenPromptVisible = true;
        root.hiddenSnapshotRead();
    }

    property string hiddenCancelledName: ""

    // Cancel in the prompt (#529): closes it at once, also while joining. The
    // helper is stopped and removes the profile it was adding; it can only do
    // that once its nmcli call returns, so the popover says so until it has.
    function cancelHiddenJoin() {
        if (!hiddenJoinProcess.running) {
            root.cancelHiddenPrompt();
            return;
        }
        root.hiddenCancelledName = root.hiddenSsid;
        root.cancelHiddenPrompt();
        root.message = "Cancelling the join of " + root.hiddenCancelledName + "...";
        hiddenJoinProcess.running = false;
    }

    // The window closed, not cancelled: a join that has begun finishes, as any
    // other connection does, and only a failure is said, as a notification.
    function closeHiddenPrompt() {
        if (!hiddenJoinProcess.running) {
            root.cancelHiddenPrompt();
            return;
        }
        root.hiddenPromptVisible = false;
        root.message = "Joining " + root.hiddenSsid + "...";
    }

    function cancelHiddenPrompt() {
        root.hiddenPromptVisible = false;
        root.hiddenPromptPending = false;
        root.hiddenSsid = "";
        root.hiddenPassword = "";
        root.hiddenMessage = "";
        root.hiddenSecurity = "wpa-psk";
        root.hiddenDevice = "";
    }

    // The name in UTF-8 bytes, which 802.11 limits to 32.
    function utf8Length(text) {
        return encodeURIComponent(text).replace(/%[0-9A-F]{2}/g, "x").length;
    }

    // Why the hidden join cannot start yet, or "" when it can; the helper
    // checks the same again.
    function hiddenJoinProblem() {
        if (!root.actionsAvailable) return "NetworkManager is not available";
        if (root.wifiDeviceNames.length === 0) return "No Wi-Fi adapter";
        const length = root.utf8Length(root.hiddenSsid);
        if (length < 1) return "Enter the network name";
        if (length > 32) return "A network name is at most 32 bytes";
        if (/[\u0000-\u001f\u007f]/.test(root.hiddenSsid)) return "The network name has a control character";
        if (root.hiddenSecurity === "wpa-psk") {
            const password = root.hiddenPassword;
            if (password.length === 64 ? !/^[0-9A-Fa-f]{64}$/.test(password)
                    : password.length < 8 || password.length > 63)
                return "A WPA password is 8 to 63 characters";
        } else if (root.hiddenSecurity === "sae" && root.hiddenPassword.length === 0) {
            return "Enter the password";
        }
        return "";
    }

    function joinHidden() {
        if (root.busy || hiddenJoinProcess.running || root.hiddenJoinProblem().length > 0) return;
        const args = [root.hiddenJoinDevice, root.hiddenSsid, root.hiddenSecurity];
        if (root.hiddenSecurity !== "open") args.push("--password-stdin");
        root.busy = true;
        root.hiddenMessage = "Joining " + root.hiddenSsid + "...";
        hiddenJoinProcess.command = Commands.networkHelperCommand("wifi-connect-hidden", args);
        hiddenJoinProcess.running = true;
    }

    function selectedWifiNetwork() {
        if (root.selectedWifiIndex < 0 || root.selectedWifiIndex >= root.wifiNetworks.length) {
            return null;
        }

        return root.wifiNetworks[root.selectedWifiIndex];
    }

    function selectWifi(index) {
        if (index < 0 || index >= root.wifiNetworks.length) {
            return;
        }

        if (root.selectedWifiIndex === index) {
            return;
        }

        root.selectedWifiIndex = index;
        root.wifiPasswordPromptVisible = false;
        root.wifiPromptNetwork = null;
        root.wifiPromptMessage = "";
        root.wifiPassword = "";
        root.message = "";
    }

    // Asks for NETWORK's password, saying why when it asks again. Enterprise
    // networks need more than a password: those are the editor's.
    function askWifiPassword(network, origin, reason) {
        if (!root.supportsFixedWifiSecurity(network.security)) {
            root.message = "Enterprise Wi-Fi opens in Advanced NetworkManager settings";
            root.openEditor();
            return;
        }
        root.selectedWifiIndex = root.wifiNetworks.findIndex(row => row.bssid === network.bssid
            && row.device === network.device);
        root.wifiPromptNetwork = network;
        root.wifiPromptMessage = reason;
        root.wifiPasswordPromptVisible = true;
        root.wifiPasswordPromptOrigin = origin || "panel";
        root.message = "";
        root.wifiPasswordAsked();
    }

    function cancelWifiPasswordPrompt() {
        root.wifiPasswordPromptVisible = false;
        root.wifiPromptNetwork = null;
        root.wifiPromptMessage = "";
        root.wifiPasswordPromptOrigin = "";
        root.selectedWifiIndex = -1;
        root.wifiPassword = "";
        root.message = "";
    }

    function connectWifi(network, origin) {
        if (!network || network.device.length === 0 || network.bssid.length === 0 || network.ssid.length === 0) {
            return;
        }
        if (!root.actionsAvailable || root.busy || actionProcess.running) {
            return;
        }

        // The profile saved for it is tried first (#629). The helper finds it by
        // network name, which a profile's own name need not be. A password typed
        // because that profile's was refused goes to it, not to a second one.
        const withPassword = network.secured && root.wifiPassword.length > 0;
        const useSaved = network.secured && (withPassword ? network.savedUuid !== undefined
            : root.connections.some(profile => root.isWifiProfile(profile.type)));
        if (network.secured && !withPassword && !useSaved) {
            root.askWifiPassword(network, origin, "");
            return;
        }

        const args = useSaved ? [network.device, network.ssid] : [network.device, network.bssid, network.ssid];
        if (withPassword && useSaved) args.push(network.savedUuid);
        if (withPassword) args.push("--password-stdin");
        if (withPassword && !useSaved) args.push(network.security);

        root.busy = true;
        root.actionFailed = false;
        root.actionOrigin = origin || "panel";
        root.actionLabel = "Could not connect to " + network.ssid;
        root.actionNetwork = network;
        root.actionUsesPasswordStdin = withPassword;
        root.wifiPasswordPromptVisible = false;
        root.wifiPromptNetwork = null;
        root.wifiPromptMessage = "";
        root.wifiPasswordPromptOrigin = "";
        root.message = "Connecting to " + network.ssid + "...";
        actionProcess.command = Commands.networkHelperCommand(useSaved ? "connect-saved" : "wifi-connect", args);
        actionProcess.running = true;
    }

    function connectSelectedWifi(origin) {
        const network = root.wifiPromptNetwork || root.selectedWifiNetwork();
        if (network && network.uuid) root.connectProfile(network, origin, root.wifiPassword.length > 0);
        else root.connectWifi(network, origin);
    }

    // WITHPASSWORD: with the one typed in the prompt.
    function connectProfile(profile, origin, withPassword) {
        if (!profile || profile.uuid.length === 0) {
            return;
        }
        if (!root.actionsAvailable || root.busy || actionProcess.running) {
            return;
        }

        root.busy = true;
        root.actionFailed = false;
        root.actionOrigin = origin || "panel";
        root.actionLabel = "Could not connect to " + profile.name;
        root.actionNetwork = null;
        root.actionProfile = { "uuid": profile.uuid, "name": profile.name };
        root.actionUsesPasswordStdin = withPassword === true;
        root.wifiPasswordPromptVisible = false;
        root.wifiPromptNetwork = null;
        root.wifiPromptMessage = "";
        root.wifiPasswordPromptOrigin = "";
        root.message = "Connecting to " + profile.name + "...";
        actionProcess.command = Commands.networkHelperCommand("connect",
            withPassword === true ? [profile.uuid, "--password-stdin"] : [profile.uuid]);
        actionProcess.running = true;
    }

    function disconnectDevice(device, origin) {
        if (!device || device.length === 0) {
            return;
        }
        if (!root.actionsAvailable || root.busy || actionProcess.running) {
            return;
        }

        root.busy = true;
        root.actionFailed = false;
        root.actionOrigin = origin || "panel";
        root.actionLabel = "Could not disconnect " + device;
        root.actionNetwork = null;
        root.actionUsesPasswordStdin = false;
        root.message = "Disconnecting " + device;
        actionProcess.command = Commands.networkHelperCommand("disconnect", [device]);
        actionProcess.running = true;
    }

    function forgetProfile(profile, origin) {
        if (!root.actionsAvailable || !profile || profile.uuid.length === 0 || root.busy || actionProcess.running) return;
        root.busy = true;
        root.actionFailed = false;
        root.actionOrigin = origin || "panel";
        root.actionLabel = "Could not forget " + profile.name;
        root.actionNetwork = null;
        root.actionUsesPasswordStdin = false;
        root.message = "Forgetting " + profile.name;
        actionProcess.command = Commands.networkHelperCommand("forget", [profile.uuid]);
        actionProcess.running = true;
    }

    // How an action ended (#629). A network that was not joined asks for its
    // password again, with the reason; the rest is a message. The helper's
    // first line is the plain reason. A saved profile whose password was refused
    // names its adapter, if it is bound to one, its security and its network in
    // the output, which need not be in the list, as when Wi-Fi cannot be scanned.
    // The password asked for goes to that profile, not to a second one.
    function finishAction(exitCode, error, output) {
        const named = exitCode === 21 && root.actionNetwork === null ? output.split("\n")
            .map(line => line.split("\t")).find(fields => fields[0] === "network") : undefined;
        const saved = exitCode === 21 ? output.split("\n").find(line => line.startsWith("saved\t")) : undefined;
        const ssid = named ? named.slice(3).join("\t") : "";
        const network = named ? Object.assign({}, root.wifiNetworks.find(row => row.ssid === ssid
            && (named[1].length === 0 || row.device === named[1]))
            || { "ssid": ssid, "bssid": "", "device": named[1], "security": named[2], "secured": true },
            root.actionProfile) : root.actionNetwork === null ? null
            : Object.assign({}, root.actionNetwork, { "savedUuid": saved ? saved.slice(6) : undefined });
        const origin = root.actionOrigin;
        const label = root.actionLabel;
        const watched = origin === "settings" ? root.settingsVisible : root.visible;
        const reason = error.split("\n")[0];
        const askAgain = network !== null && network.secured
            && (exitCode === 20 || exitCode === 21 || reason.indexOf("wrong password") === 0);
        root.busy = false;
        root.actionUsesPasswordStdin = false;
        root.actionNetwork = null;
        root.actionProfile = null;
        root.actionOrigin = "";
        root.actionLabel = "";
        root.wifiPassword = "";
        root.message = "";
        root.actionFailed = exitCode !== 0 && watched;
        if (exitCode !== 0 && !watched)
            root.notify(label, exitCode === 20 ? "It needs a password: choose it again to type one." : reason);
        if (root.actionFailed) {
            if (askAgain) root.askWifiPassword(network, origin, exitCode === 20 ? "" : reason);
            else root.message = label + (reason.length > 0 ? ": " + reason : "");
        }
        root.refresh(false);
    }

    function openEditor() {
        if (!root.editorAvailable) {
            return;
        }

        editorProcess.running = true;
    }

    Process {
        id: snapshotProcess

        command: Commands.networkHelperCommand("snapshot", ["--rescan", "no"])
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseSnapshot(this.text) }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = this.text.trim();
                if (error.length > 0) {
                    root.providerState = "failure";
                    root.providerDetail = error;
                    root.message = error;
                }
            }
        }
        onRunningChanged: {
            if (running) return;
            root.scanning = root.refreshPending && root.refreshPendingRescan;
            if (root.refreshPending) {
                const rescan = root.refreshPendingRescan;
                root.refreshPending = false;
                root.refreshPendingRescan = false;
                Qt.callLater(root.refresh, rescan);
            }
        }
    }

    Process {
        id: actionProcess

        command: ["sh", "-c", "exit 0"]
        running: false
        stdinEnabled: true

        onStarted: {
            if (root.actionUsesPasswordStdin) {
                write(root.wifiPassword + "\n");
                root.actionUsesPasswordStdin = false;
                root.wifiPassword = "";
            }
        }

        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionError }
        onExited: exitCode => root.finishAction(exitCode, actionError.text.trim(), actionOutput.text)
        // A helper that could not be started never exits.
        onRunningChanged: if (!running) Qt.callLater(function() {
            if (root.actionLabel.length > 0 && !actionProcess.running)
                root.finishAction(127, "dwm-quickshell-network could not be started", "");
        })
    }

    // The hidden join: the password on stdin, then forgotten; on failure the
    // prompt stays, with the name kept and the reason shown.
    Process {
        id: hiddenJoinProcess

        running: false
        stdinEnabled: true
        stderr: StdioCollector { id: hiddenJoinError }

        onStarted: {
            if (root.hiddenSecurity !== "open") write(root.hiddenPassword + "\n");
            root.hiddenPassword = "";
        }
        onExited: exitCode => {
            root.busy = false;
            if (root.hiddenCancelledName.length > 0) {
                // A join that finished before the stop took effect is kept by
                // the helper (it exits 0): say so, not that it was cancelled.
                root.message = (exitCode === 0 ? "Joined " : "Did not join ") + root.hiddenCancelledName;
                root.hiddenCancelledName = "";
                root.refresh(false);
                return;
            }
            if (exitCode === 0) {
                const name = root.hiddenSsid;
                root.cancelHiddenPrompt();
                root.message = "Joined " + name;
            } else {
                const reason = hiddenJoinError.text.trim().split("\n")[0];
                if (root.hiddenPromptVisible) {
                    root.hiddenMessage = reason.length > 0 ? reason : "Could not join the network";
                } else {
                    root.notify("Could not join " + root.hiddenSsid, reason);
                    root.cancelHiddenPrompt();
                    root.message = "";
                }
            }
            root.refresh(false);
        }
    }

    // Always on, and restarted 3 s after it exits. A burst of monitor lines (one
    // change prints several) is one refresh, after the lines settle for 300 ms
    // (Sync Sprint 12 S12-14: on WatchedProcess, not its own Process and timers).
    WatchedProcess {
        id: networkMonitor
        command: Commands.watchCommand(Commands.networkHelperCommand("monitor"))
        active: true
        settleInterval: 300
        onSettled: root.refresh(false)
        Component.onCompleted: networkMonitor.start()
    }

    Process {
        id: editorProcess

        command: Commands.networkHelperCommand("editor")
        running: false
    }

    Process {
        id: editorCheckProcess

        command: ["sh", "-c", "command -v nm-connection-editor >/dev/null 2>&1 && printf yes || printf no"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.editorAvailable = this.text.trim() === "yes";
                root.editorChecked = true;
            }
        }
    }
}
