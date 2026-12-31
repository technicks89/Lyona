import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "DisplayLayout.js" as DisplayLayout
import "SettingsSearch.js" as SettingsSearch
import "../core/Protocol.js" as Protocol

Scope {
    id: root

    property bool visible: false
    // Open() while already open (#413): SettingsWindow asks dwm to bring
    // itself forward.
    signal bringForwardRequested()
    property bool busy: false
    property string searchQuery: ""
    property string selectedSectionId: "displays"
    property string discoveryState: "idle"
    property string message: ""
    property bool capabilityRefreshPending: false
    // What DeferredSettingsPane waits on for capability-backed sections
    // (Appearance today): a capability discovery run in flight or queued.
    readonly property bool capabilitiesLoading: root.busy || root.capabilityRefreshPending
    property string platformId: "unknown"
    property string platformFamily: "unknown"
    property string platformName: "Unknown Linux"
    property var targetScreen: null
    property var networkModel: null
    property var bluetoothModel: null
    property var controlsModel: null
    property var powerModel: null
    property var powerMenuModel: null
    // Opens the keybind viewer from a search for shortcuts (#293).
    property var controlCenterModel: null
    property var defaultsModel: null
    property var autostartModel: null
    property var appearanceModel: null
    property var accessibilityModel: null
    property var panelSettingsModel: null
    property var updateModel: null
    property var systemManagementModel: null
    // For the Layout section's output names (#530).
    property var dwmState: null
    property var capabilities: []
    // The rows the open page shows or acts on; the provider probes for nothing
    // else (#629). Opening Appearance asks again, and every page not named here
    // reads its own helper.
    readonly property var shownCapabilities: ["display-persistence", "system"].concat(
        root.selectedSectionId !== "appearance" ? [] : [
            "accessibility-text-scale", "accessibility-contrast", "accessibility-reduced-motion",
            "accessibility-notifications", "accessibility-input"])
    property int selectedIndex: 0
    property var displayOutputs: []
    readonly property var displayArrangement: DisplayLayout.preview(root.displayOutputs)
    property var displayModes: []
    property var displayProfiles: []
    property var displayUnsupportedProfiles: []
    property var automaticDisplayState: ({ available: false, battery: false, profiles: [], detected: [], current: [], default: "", error: "Loading automatic layouts" })
    readonly property bool automaticDisplaysRelevant: automaticDisplayState.battery === true
    property string automaticDisplayMessage: ""
    property string displayEditingRole: "live"
    property bool automaticDisplayRefreshPending: false
    readonly property bool automaticDisplayBusy: automaticDisplaySaveProcess.running || automaticDisplayStatusProcess.running
    // What DeferredSettingsPane waits on for Displays: any read the section itself
    // starts or queues (never the resident live-profile watcher).
    readonly property bool displaysLoading: root.displayState === "loading" || root.displayRefreshPending
        || root.automaticDisplayBusy || root.automaticDisplayRefreshPending || root.displayActionBusy
    property string displayState: "idle"
    property string displayMessage: ""
    property string displayBaseline: ""
    property bool displayRefreshPending: false
    readonly property bool displayActionBusy: displayActionProcess.running
    property int displayDpi: 96
    property string displayDpiSource: "default"
    property int displayDpiPersisted: 0
    property int displayDpiRecommended: 0
    // The laptop lid rules (#549): shown only where there is a built-in display.
    property bool displayLidAvailable: false
    property bool displayLidFollow: true
    property var inputDevices: []
    property var inputSettings: []
    property var inputUnsupported: []

    /*
     * Grouped by device, for the same reason DefaultAppsModel groups its
     * candidates: the per-device cards used to .filter() these two lists in a
     * property binding, so every card rescanned both whenever either changed.
     */
    readonly property var emptyGroup: []
    readonly property var inputSettingsByDevice: root.groupByDevice(root.inputSettings)
    readonly property var inputUnsupportedByDevice: root.groupByDevice(root.inputUnsupported)

    function groupByDevice(entries) {
        const grouped = {};
        for (const entry of entries) {
            if (grouped[entry.device] === undefined)
                grouped[entry.device] = [];
            grouped[entry.device].push(entry);
        }
        return grouped;
    }

    function inputSettingsFor(device) {
        return root.inputSettingsByDevice[device] || root.emptyGroup;
    }

    function inputUnsupportedFor(device) {
        return root.inputUnsupportedByDevice[device] || root.emptyGroup;
    }
    property string inputState: "idle"
    property string inputMessage: ""
    property bool inputRefreshPending: false
    readonly property bool inputActionBusy: inputActionProcess.running
    // What DeferredSettingsPane waits on for Input, for the same reason.
    readonly property bool inputLoading: root.inputState === "loading" || root.inputRefreshPending
        || root.inputActionBusy
    property string previewKind: ""
    property string previewToken: ""
    property alias previewSeconds: previewCountdown.remaining
    property int displayPreviewStatusAttempts: 0
	property int inputPreviewStatusAttempts: 0
    property bool previewRollbackFailed: false
    // Why the display preview's rollback failed, from the helper's
    // preview-failed record (#369), kept apart from displayMessage, which a
    // display refresh overwrites.
    property string previewFailureMessage: ""
    // A preview's outcome ("kept", "discarded"...) stays shown until the next
    // display action, not replaced by the refresh that follows it.
    property bool displayOutcomeSticky: false
    // A captured layout dwm-display-setup refused (an output no longer
    // connected) fails the same way on every Revert, so Revert is not offered.
    readonly property bool previewRestorable: !root.previewFailureMessage.startsWith("The previous layout cannot be restored")
    // A Keep, Revert or Discard clicked while another display action (a status
    // poll, a refresh) runs, run when it ends (#372): it used to be dropped.
    property var queuedDisplayAction: null
    // The preview a "not restored" notification was posted for, once each.
    property string displayPreviewNotified: ""
    property bool previewOperationLocked: false
    property bool closeRollbackPending: false
    property string pendingAction: ""

    readonly property int minDisplayDpi: 72
    readonly property int maxDisplayDpi: 384
    readonly property int maxDisplayPreviewStatusAttempts: 120
	readonly property int maxInputPreviewStatusAttempts: 120
    readonly property var displayPersistenceCapability: {
        for (const capability of root.capabilities) {
            if (capability.id === "display-persistence") return capability;
        }
        return { "status": "restricted", "detail": "Persistent display controls are unavailable" };
    }
    readonly property bool displayPersistenceAvailable: root.displayPersistenceCapability.status === "available"
    readonly property bool displayHasPendingChanges: root.displayBaseline.length > 0
        && root.displayLayoutKey(root.displayOutputs) !== root.displayBaseline

    // Fingerprint is listed while a reader is available (#483), and while a use
    // is still on without one, so it can be turned off (#522).
    readonly property var sections: SettingsSearch.sections.filter(function(section) {
        return section.id !== "fingerprint" || fingerprintModel.readerAvailable || fingerprintModel.anyUseActive;
    })
    readonly property alias fingerprintModel: fingerprintModel
    readonly property alias layoutSettingsModel: layoutSettingsModel
    // A section that leaves the list while selected (the reader went away)
    // gives way to the first one; a selection still listed stays as it is.
    onSectionsChanged: root.reconcileSelection()
    // What DeferredSettingsPane waits on for Fingerprint: its first status read.
    readonly property bool fingerprintLoading: fingerprintModel.initialLoading
    readonly property var filteredSections: SettingsSearch.filter(root.sections, root.searchQuery)
    readonly property bool shortcutsMatch: SettingsSearch.matchesShortcuts(root.searchQuery)
    // The shortcuts row follows the matching sections in keyboard order.
    readonly property bool shortcutsSelected: root.shortcutsMatch
        && root.selectedIndex === root.filteredSections.length

    function openShortcuts() {
        if (root.controlCenterModel) root.controlCenterModel.openKeybinds();
    }

    function sectionById(id) {
        for (const section of root.sections) {
            if (section.id === id) return section;
        }
        return root.sections[0];
    }

    function reconcileSelection() {
        // From the new sections themselves: filteredSections may not have
        // followed them yet when this runs.
        const filtered = SettingsSearch.filter(root.sections, root.searchQuery);
        if (root.sections.some(function(section) { return section.id === root.selectedSectionId; })) {
            // Still listed, maybe at another place (a section came or went
            // before it): the keyboard's place follows it. The shortcuts row,
            // after the sections, keeps the keyboard if it had it.
            const kept = filtered.findIndex(function(section) {
                return section.id === root.selectedSectionId;
            });
            if (root.shortcutsSelected) root.selectedIndex = filtered.length;
            else if (kept >= 0) root.selectedIndex = kept;
            return;
        }
        const fallback = root.sections[0].id;
        const index = filtered.findIndex(function(section) { return section.id === fallback; });
        root.selectedIndex = Math.max(0, index);
        root.selectedSectionId = fallback;
        if (root.visible) root.activateSection(fallback);
    }

    function selectedSection() {
        return root.sectionById(root.selectedSectionId);
    }

    function capabilitiesForSection(id) {
        return root.capabilities.filter(function(capability) {
            return capability.section === id;
        });
    }

    function capabilityById(id) {
        if (root.discoveryState !== "ready" || root.capabilityRefreshPending)
            return { "status": "unavailable", "detail": "Capability discovery is still refreshing" };
        for (const capability of root.capabilities) {
            if (capability.id === id) return capability;
        }
        return { "status": "unavailable", "detail": "" };
    }

    function watchOwnerArguments() {
        const stat = watchOwnerStat.text().trim();
        const commandEnd = stat.lastIndexOf(") ");
        if (commandEnd < 0) return [Quickshell.processId.toString(), ""];
        const fields = stat.substring(commandEnd + 2).trim().split(/\s+/);
        const starttime = fields.length >= 20 ? fields[19] : "";
        return [Quickshell.processId.toString(), /^[1-9][0-9]*$/.test(starttime) ? starttime : ""];
    }

    function setWatch(watch, wanted) {
        if (wanted) watch.start();
        else watch.stop();
    }

    function activateSection(id) {
        root.setWatch(displayWatch, id === "displays" && root.visible);
        root.setWatch(inputWatch, id === "input" && root.visible);
        root.setWatch(notificationOwnerWatch, id === "appearance" && root.visible);
			if (id !== "input") inputSettleTimer.stop();
        if (root.networkModel) {
            const wantNetwork = id === "network" && root.visible;
            if (wantNetwork && !root.networkModel.settingsVisible) root.networkModel.openSettings();
            else if (!wantNetwork && root.networkModel.settingsVisible) root.networkModel.closeSettings();
        }
        if (root.bluetoothModel) {
            const wantBluetooth = id === "bluetooth" && root.visible;
            if (wantBluetooth && !root.bluetoothModel.settingsVisible) root.bluetoothModel.openSettings();
            else if (!wantBluetooth && root.bluetoothModel.settingsVisible) root.bluetoothModel.closeSettings();
        }
        if (root.controlsModel) {
            const wantAudio = id === "audio" && root.visible;
            if (wantAudio && !root.controlsModel.settingsVisible) root.controlsModel.openSettings();
            else if (!wantAudio && root.controlsModel.settingsVisible) root.controlsModel.closeSettings();
        }
        if (root.powerModel) {
            const wantPower = id === "power" && root.visible;
            if (wantPower && !root.powerModel.settingsVisible) root.powerModel.openSettings();
            else if (!wantPower && root.powerModel.settingsVisible) root.powerModel.closeSettings();
        }
        if (id !== "power" && root.powerMenuModel)
            root.powerMenuModel.cancelConfirmation("settings");
        if (id === "fingerprint" && root.visible) fingerprintModel.refresh();
        else fingerprintModel.closeSettings();
        if (root.defaultsModel) {
            const wantDefaults = id === "defaults" && root.visible;
            if (wantDefaults && !root.defaultsModel.settingsVisible) root.defaultsModel.openSettings();
            else if (!wantDefaults && root.defaultsModel.settingsVisible) root.defaultsModel.closeSettings();
        }
        if (root.autostartModel) {
            const wantAutostart = id === "defaults" && root.visible;
            if (wantAutostart && !root.autostartModel.settingsVisible) root.autostartModel.openSettings();
            else if (!wantAutostart && root.autostartModel.settingsVisible) root.autostartModel.closeSettings();
        }
        if (root.appearanceModel) {
            const wantAppearance = id === "appearance" && root.visible;
            if (wantAppearance && !root.appearanceModel.settingsVisible) root.appearanceModel.openSettings();
            else if (!wantAppearance && root.appearanceModel.settingsVisible) root.appearanceModel.closeSettings();
        }
        if (id === "appearance") root.refreshCapabilities();
        if (id === "appearance" && root.accessibilityModel) root.accessibilityModel.refresh();
        if (id === "appearance" && root.panelSettingsModel) root.panelSettingsModel.refresh();
        if (id === "displays") root.refreshDisplays();
        if (id === "input") root.refreshInput();
        if (id === "system" && root.updateModel) {
            root.updateModel.refresh();
            root.updateModel.refreshBackups();
        }
        if (root.systemManagementModel) {
            const wantSystem = id === "system" && root.visible;
            if (wantSystem && !root.systemManagementModel.settingsVisible)
                root.systemManagementModel.openSettings();
            else if (!wantSystem && root.systemManagementModel.settingsVisible)
                root.systemManagementModel.closeSettings();
        }
    }

    function parseDisplays(text) {
        const outputs = [];
        const modes = [];
        const modeSizes = [];
        const profiles = [];
        const unsupportedProfiles = [];
        let valid = false;
        let dpi = 96;
        let dpiSource = "default";
        let dpiPersisted = 0;
        let dpiRecommended = 0;
        let lidAvailable = false;
        let lidFollow = true;
        for (const line of text.trim().split("\n")) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "display-protocol", 1)) {
                valid = true;
            } else if (fields[0] === "output" && fields.length >= 9) {
                const geometry = DisplayLayout.size({ mode: fields[4], rotation: fields[7] });
                outputs.push({
                    "name": fields[1], "enabled": fields[2] === "1",
                    "primary": fields[3] === "1", "mode": fields[4],
                    "rate": "", "x": Number(fields[5]), "y": Number(fields[6]),
                    "pixelWidth": geometry ? geometry.width : 0,
                    "pixelHeight": geometry ? geometry.height : 0,
                    "rotation": fields[7], "tearfree": fields[8],
                    "fullCompositionPipeline": fields.length >= 10 ? fields[9] : "unsupported"
                });
            } else if (fields[0] === "mode-size" && fields.length >= 6) {
                modeSizes.push({ output: fields[1], mode: fields[2], rate: fields[3],
                    pixelWidth: Number(fields[4]), pixelHeight: Number(fields[5]) });
            } else if (fields[0] === "mode" && fields.length >= 6) {
                modes.push({
                    "output": fields[1], "mode": fields[2], "rate": fields[3],
                    "current": fields[4] === "1", "preferred": fields[5] === "1"
                });
            } else if (fields[0] === "profile" && fields.length >= 2) {
                profiles.push(fields[1]);
            } else if (fields[0] === "profile-unsupported" && fields.length >= 3) {
                unsupportedProfiles.push({ "name": fields[1], "detail": fields.slice(2).join("\t") });
            } else if (fields[0] === "dpi" && fields.length >= 5) {
                dpi = Number(fields[1]);
                dpiSource = fields[2];
                dpiPersisted = fields[3] === "none" ? 0 : Number(fields[3]);
                dpiRecommended = fields[4] === "none" ? 0 : Number(fields[4]);
            } else if (fields[0] === "lid" && fields.length >= 3) {
                lidFollow = fields[1] !== "false";
                lidAvailable = fields[2] === "1";
            }
        }
        for (const mode of modes) {
            const dimensions = modeSizes.find(function(item) {
                return item.output === mode.output && item.mode === mode.mode && item.rate === mode.rate;
            });
            const size = DisplayLayout.size(dimensions || mode);
            mode.pixelWidth = size ? size.width : 0;
            mode.pixelHeight = size ? size.height : 0;
        }
        for (let index = 0; index < outputs.length; index++) {
            const current = modes.find(function(mode) {
                return mode.output === outputs[index].name && mode.current;
            });
            if (current) {
                outputs[index].mode = current.mode;
                outputs[index].rate = current.rate;
                if (current.pixelWidth && current.pixelHeight) {
                    outputs[index].pixelWidth = current.pixelWidth;
                    outputs[index].pixelHeight = current.pixelHeight;
                }
            } else {
                const preferred = modes.find(function(mode) {
                    return mode.output === outputs[index].name && mode.preferred;
                });
                if (preferred) {
                    outputs[index].mode = preferred.mode;
                    outputs[index].rate = preferred.rate;
                    outputs[index].pixelWidth = preferred.pixelWidth;
                    outputs[index].pixelHeight = preferred.pixelHeight;
                }
            }
        }
        root.displayOutputs = outputs;
        root.displayEditingRole = "live";
        root.displayBaseline = valid ? root.displayLayoutKey(outputs) : "";
        root.displayModes = modes;
        root.displayProfiles = profiles;
        root.displayUnsupportedProfiles = unsupportedProfiles;
        root.displayDpi = dpi;
        root.displayDpiSource = dpiSource;
        root.displayDpiPersisted = dpiPersisted;
        root.displayDpiRecommended = dpiRecommended;
        root.displayLidAvailable = lidAvailable;
        root.displayLidFollow = lidFollow;
        root.displayState = valid ? "ready" : "failure";
        if (!valid || !root.displayOutcomeSticky)
            root.displayMessage = valid ? outputs.length + " connected outputs" : "Unsupported display provider response";
    }

    function parseInput(text) {
        const devices = [];
        const settings = [];
        const unsupported = [];
        let valid = false;
        for (const line of text.trim().split("\n")) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "input-protocol", 1)) {
                valid = true;
            } else if (fields[0] === "device" && fields.length >= 5) {
                devices.push({ "key": fields[1], "xid": fields[2], "kind": fields[3], "name": fields[4] });
            } else if (fields[0] === "setting" && fields.length >= 9) {
                settings.push({
                    "device": fields[1], "id": fields[2], "label": fields[3],
                    "type": fields[4], "value": fields[5], "defaultValue": fields[6],
                    "minimum": Number(fields[7]), "maximum": Number(fields[8])
                });
            } else if (fields[0] === "unsupported" && fields.length >= 4) {
                unsupported.push({ "device": fields[1], "id": fields[2], "detail": fields[3] });
            }
        }
        root.inputDevices = devices;
        root.inputSettings = settings;
        root.inputUnsupported = unsupported;
        root.inputState = valid ? "ready" : "failure";
        root.inputMessage = valid ? devices.length + " input groups" : "Unsupported input provider response";
    }

    function updateDisplay(index, field, value) {
        if (root.previewOperationLocked) return;
        const outputs = root.displayOutputs.slice();
        const changed = Object.assign({}, outputs[index]);
        changed[field] = value;
        outputs[index] = changed;
        if (field === "primary" && value) {
            for (let other = 0; other < outputs.length; other++) {
                if (other !== index) outputs[other] = Object.assign({}, outputs[other], { "primary": false });
            }
        }
        root.displayOutputs = outputs;
        root.displayMessage = root.displayLayoutKey(outputs) !== root.displayBaseline
            ? "Display changes are ready to apply" : outputs.length + " connected outputs";
    }

    function displayPlacementTargets(index) {
        return DisplayLayout.targets(root.displayOutputs, index);
    }

    function displayRelation(index, anchorIndex) {
        return DisplayLayout.relation(root.displayOutputs, index, anchorIndex);
    }

    function placeDisplay(index, anchorIndex, direction) {
        if (root.previewOperationLocked) return;
        const outputs = DisplayLayout.place(root.displayOutputs, index, anchorIndex, direction);
        if (!outputs) return;
        root.displayOutputs = outputs;
        root.displayMessage = root.displayLayoutKey(outputs) !== root.displayBaseline
            ? "Display changes are ready to apply" : outputs.length + " connected outputs";
    }

    function displayLayoutKey(outputs) {
        return JSON.stringify(outputs.map(function(output) {
            return [output.name, output.enabled, output.mode, output.rate, output.x, output.y,
                output.rotation, output.primary];
        }));
    }

    function displaySizeLabel(modeName) {
        const match = /^(\d+)x(\d+)(.*)$/.exec(modeName);
        if (!match) return modeName;
        const scanVariant = /^([ip])/i.exec(match[3]);
        return match[1] + " x " + match[2]
            + (scanVariant ? scanVariant[1].toLowerCase() : "");
    }

    function displayResolutionChoices(index) {
        const output = root.displayOutputs[index];
        if (!output) return [];
        const choices = [];
        for (const mode of root.displayModes) {
            if (mode.output !== output.name) continue;
            const label = root.displaySizeLabel(mode.mode);
            if (label.length > 0 && choices.indexOf(label) < 0) choices.push(label);
        }
        return choices;
    }

    function displayResolutionIndex(index) {
        const output = root.displayOutputs[index];
        if (!output) return -1;
        return root.displayResolutionChoices(index).indexOf(root.displaySizeLabel(output.mode));
    }

    function displayRefreshRateChoices(index) {
        const output = root.displayOutputs[index];
        if (!output) return [];
        const size = root.displaySizeLabel(output.mode);
        const choices = [];
        for (const mode of root.displayModes) {
            if (mode.output !== output.name || root.displaySizeLabel(mode.mode) !== size) continue;
            if (choices.indexOf(mode.rate) < 0) choices.push(mode.rate);
        }
        return choices;
    }

    function displayRefreshRateIndex(index) {
        const output = root.displayOutputs[index];
        if (!output) return -1;
        return root.displayRefreshRateChoices(index).indexOf(output.rate);
    }

    function updateDisplayMode(index, mode) {
        if (!mode) return;
        const outputs = root.displayOutputs.slice();
        const changed = Object.assign({}, outputs[index]);
        changed.mode = mode.mode;
        changed.rate = mode.rate;
        changed.pixelWidth = mode.pixelWidth;
        changed.pixelHeight = mode.pixelHeight;
        outputs[index] = changed;
        root.displayOutputs = outputs;
        root.displayMessage = root.displayLayoutKey(outputs) !== root.displayBaseline
            ? "Display changes are ready to apply" : outputs.length + " connected outputs";
    }

    function setDisplayResolution(index, size) {
        const output = root.displayOutputs[index];
        if (!output) return;
        const choices = root.displayModes.filter(function(mode) {
            return mode.output === output.name && root.displaySizeLabel(mode.mode) === size;
        });
        if (choices.length === 0) return;
        const selected = choices.find(function(mode) { return mode.rate === output.rate; })
            || choices.find(function(mode) { return mode.preferred; }) || choices[0];
        root.updateDisplayMode(index, selected);
    }

    function setDisplayRefreshRate(index, rate) {
        const output = root.displayOutputs[index];
        if (!output) return;
        const size = root.displaySizeLabel(output.mode);
        const choices = root.displayModes.filter(function(mode) {
            return mode.output === output.name && root.displaySizeLabel(mode.mode) === size
                && mode.rate === rate;
        });
        if (choices.length === 0) return;
        const selected = choices.find(function(mode) { return mode.mode === output.mode; })
            || choices.find(function(mode) { return mode.preferred; }) || choices[0];
        root.updateDisplayMode(index, selected);
    }

    function cycleRotation(index) {
        const rotations = ["normal", "left", "right", "inverted"];
        const current = rotations.indexOf(root.displayOutputs[index].rotation);
        root.updateDisplay(index, "rotation", rotations[(current + 1) % rotations.length]);
    }

    function displaySpecs() {
        const specs = [];
        for (const output of root.displayOutputs) {
            if (!output.name || output.name.indexOf("|") >= 0
                    || (output.enabled && (!output.mode || !output.rate
                        || !Number.isInteger(output.x) || !Number.isInteger(output.y)))) {
                root.displayState = "failure";
                root.displayMessage = "Display data is incomplete; refresh before previewing or saving";
                return null;
            }
            specs.push([output.name, output.enabled ? "1" : "0", output.mode, output.rate,
                String(output.x), String(output.y), output.rotation, output.primary ? "1" : "0"].join("|"));
        }
        return specs;
    }

    function runDisplay(action, args) {
        if (displayActionProcess.running) {
            if (action === "keep" || action === "revert" || action === "discard")
                root.queuedDisplayAction = { "action": action, "args": args || [] };
            return;
        }
        if (action !== "preview-status") root.displayOutcomeSticky = false;
        root.pendingAction = "display-" + action;
        displayActionProcess.command = Commands.settingsDisplayCommand(action, args || []);
        displayActionProcess.running = true;
    }

    function previewDisplay() {
        if (root.previewOperationLocked || displayActionProcess.running || inputActionProcess.running) return;
        const specs = root.displaySpecs();
        if (!specs || specs.length === 0) return;
        root.previewOperationLocked = true;
		root.closeRollbackPending = false;
        const token = "display-" + Date.now();
        root.runDisplay("preview", [token, "15"].concat(specs));
    }

    function previewDisplayProfile(name) {
        if (root.previewOperationLocked || displayActionProcess.running || inputActionProcess.running) return;
        root.previewOperationLocked = true;
		root.closeRollbackPending = false;
        const token = "display-" + Date.now();
        root.runDisplay("preview-profile", [token, "15", name]);
    }

    function keepPreview() {
        if (root.previewKind === "display") root.runDisplay("keep", [root.previewToken]);
        else if (root.previewKind === "input") root.runInput("keep", [root.previewToken]);
    }

    function revertPreview() {
        if (!root.previewToken) return;
        if (root.previewKind === "display") root.runDisplay("revert", [root.previewToken]);
        else if (root.previewKind === "input") root.runInput("revert", [root.previewToken]);
    }

    // A display preview left unresolved while Settings is closed (a close-time
    // Revert or the automatic rollback could not restore the layout) is said
    // once (#372), or the screens stay as they are with no word why.
    function notifyUnresolvedDisplayPreview() {
        if (!root.previewToken || root.displayPreviewNotified === root.previewToken) return;
        root.displayPreviewNotified = root.previewToken;
        Quickshell.execDetached(["notify-send", "-a", "lyona", "-i", "video-display", "--",
            "Display settings were not restored",
            "Open Settings > Displays to keep the current layout or discard the preview."]);
    }

    function discardPreview() {
        if (root.previewKind === "display" && root.previewToken)
            root.runDisplay("discard", [root.previewToken]);
    }

    function saveDisplay(name) {
        const specs = root.displaySpecs();
        if (name.trim().length > 0 && specs && specs.length > 0)
            root.runDisplay("save", [name.trim()].concat(specs));
    }

    function automaticDisplayProfile(role) {
        return root.automaticDisplayState.profiles.find(function(profile) { return profile.role === role; })
            || { role: role, name: role === "undocked" ? "mobile" : "docked", saved: false, outputs: [], error: "" };
    }

    function automaticDisplaySummary(role) {
        const profile = root.automaticDisplayProfile(role);
        if (profile.error) return profile.error;
        if (!profile.saved) return "Not saved";
        return profile.outputs.filter(function(output) { return output.enabled; }).map(function(output) {
            const index = root.displayOutputs.findIndex(function(item) { return item.name === output.name; });
            return (index >= 0 ? "Monitor " + (index + 1) + " - " : "") + output.name + ": "
                + output.mode + " @ " + output.rate + " Hz" + (output.primary ? " (primary)" : "");
        }).join("\n");
    }

    function automaticDisplayArrangement(role) {
        const profile = root.automaticDisplayProfile(role);
        const ordered = root.displayOutputs.map(function(output) {
            const saved = profile.outputs.find(function(item) { return item.name === output.name; });
            if (!saved) return { name: output.name, enabled: false };
            const mode = root.displayModes.find(function(candidate) {
                return candidate.output === saved.name && candidate.mode === saved.mode && candidate.rate === saved.rate;
            });
            return Object.assign({}, mode || {}, saved);
        });
        for (const saved of profile.outputs) {
            if (!ordered.some(function(item) { return item.name === saved.name; })) ordered.push(saved);
        }
        return DisplayLayout.preview(ordered);
    }

    function editAutomaticDisplay(role) {
        if (root.previewOperationLocked || root.automaticDisplayBusy) return;
        const profile = root.automaticDisplayProfile(role);
        if (profile.error) { root.automaticDisplayMessage = profile.error; return; }
        if (profile.saved && profile.outputs.some(function(saved) {
            return saved.enabled && !root.displayOutputs.some(function(live) { return live.name === saved.name; });
        })) {
            root.automaticDisplayMessage = "Connect the saved monitors before editing this layout.";
            return;
        }
        if (!profile.saved && role === "undocked"
                && !root.displayOutputs.some(function(output) { return /^(eDP|LVDS|DSI)[-0-9]/.test(output.name); })) {
            root.automaticDisplayMessage = "No built-in monitor is connected.";
            return;
        }
        root.displayOutputs = root.displayOutputs.map(function(output) {
            const saved = profile.outputs.find(function(item) { return item.name === output.name; });
            const item = Object.assign({}, output);
            if (profile.saved) {
                item.enabled = !!saved && saved.enabled;
                item.primary = item.enabled && saved.primary;
                if (item.enabled) {
                    Object.assign(item, saved);
                    item.pixelWidth = saved.pixelWidth || 0;
                    item.pixelHeight = saved.pixelHeight || 0;
                }
            } else if (role === "undocked") {
                item.enabled = /^(eDP|LVDS|DSI)[-0-9]/.test(item.name);
                item.primary = item.enabled;
                item.x = 0; item.y = 0;
            }
            const mode = root.displayModes.find(function(candidate) {
                return candidate.output === item.name && candidate.mode === item.mode && candidate.rate === item.rate;
            });
            if (mode) { item.pixelWidth = mode.pixelWidth; item.pixelHeight = mode.pixelHeight; }
            return item;
        });
        root.displayEditingRole = role;
        root.automaticDisplayMessage = "Editing " + role + " draft below. Live monitors have not changed.";
    }

    function saveAutomaticDisplay(role) {
        if (root.previewOperationLocked || root.automaticDisplayBusy) return;
        const specs = root.displaySpecs();
        if (!specs) return;
        automaticDisplaySaveProcess.command = Commands.settingsDisplayProfilesCommand("save", [role].concat(specs));
        automaticDisplaySaveProcess.running = true;
    }

    function refreshAutomaticDisplays() {
        if (!root.visible) return;
        QueuedRun.startOrQueue(automaticDisplayStatusProcess, root, "automaticDisplayRefreshPending", false);
    }

    function installDisplayProfile(name) {
        if (name.trim().length > 0) root.runDisplay("install-profile", [name.trim()]);
    }

    function rollbackDisplaySystem() {
        root.runDisplay("rollback-system", []);
    }

    function setDisplayDpi(value) {
        const dpi = Math.round(Number(value));
        if (!isFinite(dpi) || dpi < root.minDisplayDpi || dpi > root.maxDisplayDpi) {
            root.displayMessage = "DPI must be an integer between "
                + root.minDisplayDpi + " and " + root.maxDisplayDpi;
            return;
        }
        root.runDisplay("dpi-set", [String(dpi)]);
    }

    function resetDisplayDpi() {
        root.runDisplay("dpi-reset", []);
    }

    function setDisplayLidFollow(enabled) {
        root.runDisplay("lid-set", [enabled ? "on" : "off"]);
    }

    function pollDisplayPreviewStatus() {
        if (root.displayPreviewStatusAttempts >= root.maxDisplayPreviewStatusAttempts) {
            root.previewSeconds = 0;
            root.previewOperationLocked = true;
            root.displayMessage = "Automatic rollback status timed out; use Revert to retry the captured layout";
            return;
        }
        root.displayPreviewStatusAttempts++;
        if (displayActionProcess.running) {
            root.previewSeconds = 1;
            return;
        }
        root.runDisplay("preview-status", [root.previewToken]);
    }

    function runInput(action, args) {
        if (inputActionProcess.running) return;
        root.pendingAction = "input-" + action;
        inputActionProcess.command = Commands.settingsInputCommand(action, args || []);
        inputActionProcess.running = true;
    }

	function pollInputPreviewStatus() {
		if (root.inputPreviewStatusAttempts >= root.maxInputPreviewStatusAttempts) {
			root.previewSeconds = 0;
			root.previewOperationLocked = true;
			root.inputMessage = "Automatic rollback status timed out; use Revert to retry the captured value";
			return;
		}
		root.inputPreviewStatusAttempts++;
		if (inputActionProcess.running) {
			root.previewSeconds = 1;
			return;
		}
		root.runInput("preview-status", [root.previewToken]);
	}

	function recoverInputPreview() {
		if (!root.previewToken && !inputActionProcess.running)
			root.runInput("preview-status", []);
	}

	function recoverDisplayPreview() {
		if (!root.previewToken && !displayActionProcess.running)
			root.runDisplay("preview-status", []);
	}

	function requireRecoveredPreviewRollback() {
		if (!root.visible) root.closeRollbackPending = true;
	}

    function previewInput(device, setting, value) {
        if (root.previewOperationLocked || displayActionProcess.running || inputActionProcess.running) return;
        root.previewOperationLocked = true;
		root.closeRollbackPending = false;
        const token = "input-" + Date.now();
        root.runInput("preview", [token, "15", device, setting, String(value)]);
    }

    function resetInput(device, setting) {
        root.runInput("reset", [device, setting]);
    }

    function refreshDisplays() {
        if (!root.visible) return;
        root.refreshAutomaticDisplays();
        QueuedRun.startOrQueue(displayDiscoverProcess, root, "displayRefreshPending", false,
            function() { root.displayState = "loading"; });
    }

    function refreshInput() {
        if (!root.visible) return;
        QueuedRun.startOrQueue(inputDiscoverProcess, root, "inputRefreshPending", false,
            function() { root.inputState = "loading"; });
    }

    function setSearch(value) {
        if (root.searchQuery === value) return;
        root.searchQuery = value;
        root.selectedIndex = 0;
        if (root.filteredSections.length > 0) {
            const id = root.filteredSections[0].id;
            if (root.selectedSectionId !== id) {
                root.selectedSectionId = id;
                root.activateSection(id);
            }
        }
    }

    function selectSection(id) {
        const exists = root.sections.some(function(section) {
            return section.id === id;
        });
        if (!exists) return;
        if (root.searchQuery.length > 0 && !root.filteredSections.some(function(section) {
            return section.id === id;
        })) {
            root.searchQuery = "";
        }
        for (let index = 0; index < root.filteredSections.length; index++) {
            if (root.filteredSections[index].id === id) {
                root.selectedIndex = index;
                if (root.selectedSectionId !== id) {
                    root.selectedSectionId = id;
                    root.activateSection(id);
                }
                return;
            }
        }
    }

    function selectRelative(delta) {
        const sections = root.filteredSections;
        const count = sections.length + (root.shortcutsMatch ? 1 : 0);
        if (count === 0) return;
        root.selectedIndex = (root.selectedIndex + delta + count) % count;
        // The shortcuts row: the section shown stays as it is.
        if (root.selectedIndex >= sections.length) return;
        const id = sections[root.selectedIndex].id;
        if (root.selectedSectionId !== id) {
            root.selectedSectionId = id;
            root.activateSection(id);
        }
    }

    // Enter in the search field: the selected row.
    function activateSelected() {
        const sections = root.filteredSections;
        if (root.shortcutsSelected) root.openShortcuts();
        else if (sections.length > 0)
            root.selectSection(sections[Math.min(root.selectedIndex, sections.length - 1)].id);
    }

    function parseDiscovery(text) {
        const capabilities = [];
        const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
        let validProtocol = false;

        for (const line of lines) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "settings-protocol", 1)) {
                validProtocol = true;
            } else if (fields[0] === "platform" && fields.length >= 4) {
                root.platformId = fields[1];
                root.platformFamily = fields[2];
                root.platformName = fields[3];
            } else if (fields[0] === "capability" && fields.length >= 8) {
                capabilities.push({
                    "section": fields[1],
                    "id": fields[2],
                    "label": fields[3],
                    "status": fields[4],
                    "capabilityClass": fields[5],
                    "provider": fields[6],
                    "detail": fields[7]
                });
            }
        }

        root.busy = false;
        if (!validProtocol) {
            root.discoveryState = "failure";
            root.message = "Capability provider returned an unsupported response";
            root.capabilities = [];
            return;
        }

        root.capabilities = capabilities;
        root.discoveryState = "ready";
        root.message = capabilities.length + " capabilities discovered";
    }

    function refresh() {
        if (root.selectedSectionId === "displays") root.refreshDisplays();
        if (root.selectedSectionId === "input") root.refreshInput();
        if (root.visible && root.selectedSectionId === "appearance" && root.accessibilityModel)
            root.accessibilityModel.refresh();
        if (root.visible && root.selectedSectionId === "appearance" && root.panelSettingsModel)
            root.panelSettingsModel.refresh();
        if (root.visible && root.selectedSectionId === "system" && root.systemManagementModel)
            root.systemManagementModel.refresh();
        root.refreshCapabilities();
    }

    function refreshCapabilities() {
        if (!root.visible) return;
        QueuedRun.startOrQueue(providerProcess, root, "capabilityRefreshPending", false, function() {
            root.busy = true;
            root.discoveryState = "loading";
            root.message = "Discovering capabilities...";
        });
    }

    function openWindow(sectionId) {
        if (root.visible) {
            // Already open, maybe on another tag or monitor (#413). It stays
            // mapped, so nothing would show: dwm brings it forward instead, on
            // the page it is on unless one was asked for.
            if (sectionId) root.selectSection(sectionId);
            root.bringForwardRequested();
            return;
        }
        root.visible = true;
        root.searchQuery = "";
        const targetId = sectionId || root.sections[0].id;
        let targetIndex = 0;
        for (let index = 0; index < root.sections.length; index++) {
            if (root.sections[index].id === targetId) {
                targetIndex = index;
                break;
            }
        }
        root.selectedIndex = targetIndex;
        root.selectedSectionId = targetId;
        // The PAM state only, after the first open: fprintd is not started
        // for every Settings window (#532). Opening Fingerprint reads it all.
        fingerprintModel.refreshForSettings();
        // Appearance asks for them itself, below.
        if (root.selectedSectionId !== "appearance") root.refreshCapabilities();
        root.activateSection(root.selectedSectionId);
		root.recoverDisplayPreview();
		root.recoverInputPreview();
    }

    // An open window keeps its screen: dwm brings it forward where it is (#413).
    function open(sectionId) {
        if (!root.visible) root.targetScreen = null;
        root.openWindow(sectionId);
    }

    function openOnScreen(screen, sectionId) {
        if (!root.visible) root.targetScreen = screen;
        root.openWindow(sectionId);
    }

    function close() {
			const displayPreviewStarting = displayActionProcess.running
				&& (root.pendingAction === "display-preview" || root.pendingAction === "display-preview-profile");
			const inputPreviewStarting = inputActionProcess.running && root.pendingAction === "input-preview";
			if (!root.previewToken && (displayPreviewStarting || inputPreviewStarting)) {
				root.closeRollbackPending = true;
			} else if (root.previewToken) {
				const actionBusy = root.previewKind === "display" ? displayActionProcess.running : inputActionProcess.running;
				if (root.previewKind === "display" && root.previewRollbackFailed && !root.previewRestorable) {
					// Revert would be refused again (#372): the preview stays for
					// Keep current or Discard, and the notification says so.
					root.closeRollbackPending = false;
					root.notifyUnresolvedDisplayPreview();
				} else if (actionBusy) root.closeRollbackPending = true;
			else {
				root.closeRollbackPending = false;
				root.revertPreview();
			}
		}
        providerProcess.running = false;
        root.capabilityRefreshPending = false;
        root.displayRefreshPending = false;
        displayDiscoverProcess.running = false;
        automaticDisplayStatusProcess.running = false;
        root.automaticDisplayRefreshPending = false;
        root.inputRefreshPending = false;
        inputDiscoverProcess.running = false;
        displayWatch.stop();
        inputWatch.stop();
        notificationOwnerWatch.stop();
		if (root.networkModel) root.networkModel.closeSettings();
		if (root.bluetoothModel) root.bluetoothModel.closeSettings();
		if (root.controlsModel) root.controlsModel.closeSettings();
		if (root.powerModel) root.powerModel.closeSettings();
		if (root.powerMenuModel) root.powerMenuModel.cancelConfirmation("settings");
		fingerprintModel.closeSettings();
		if (root.defaultsModel) root.defaultsModel.closeSettings();
		if (root.autostartModel) root.autostartModel.closeSettings();
		if (root.appearanceModel) root.appearanceModel.closeSettings();
		if (root.systemManagementModel) root.systemManagementModel.closeSettings();
			inputSettleTimer.stop();
        root.visible = false;
        root.busy = false;
        root.searchQuery = "";
        root.selectedIndex = 0;
    }

    function toggle() {
        if (root.visible) root.close(); else root.open();
    }

    FingerprintModel {
        id: fingerprintModel
    }

    // Settings > Appearance > Layout (#530): reads dwm only while Appearance
    // shows in an open window.
    LayoutSettingsModel {
        id: layoutSettingsModel
        active: root.visible && root.selectedSectionId === "appearance"
        dwmState: root.dwmState
    }

    Process {
        id: providerProcess

        command: Commands.settingsProviderCommand("discover", root.shownCapabilities)
        running: false

        stdout: StdioCollector {
            onStreamFinished: root.parseDiscovery(this.text)
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const error = this.text.trim();
                if (error.length > 0) root.message = error;
            }
        }

        onRunningChanged: {
            if (!running && root.capabilityRefreshPending && root.visible) {
                Qt.callLater(function() {
                    if (!providerProcess.running) root.refreshCapabilities();
                });
            }
        }
    }

    FileView {
        id: watchOwnerStat
        path: "/proc/" + Quickshell.processId.toString() + "/stat"
        blockLoading: true
        printErrors: false
    }

    Process {
        id: automaticDisplayStatusProcess
        command: Commands.settingsDisplayProfilesCommand("status")
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const state = JSON.parse(this.text);
                    if (state.version !== 1 || typeof state.battery !== "boolean" || !Array.isArray(state.profiles)
                            || !Array.isArray(state.detected) || !Array.isArray(state.current)) throw new Error("Invalid profile response");
                    root.automaticDisplayState = state;
                } catch (error) {
                    if (this.text.trim())
                        root.automaticDisplayMessage = "Could not read automatic layouts: " + error;
                }
            }
        }
        stderr: StdioCollector { onStreamFinished: { if (this.text.trim()) root.automaticDisplayMessage = this.text.trim(); } }
        onRunningChanged: {
            if (!running && root.automaticDisplayRefreshPending && root.visible)
                Qt.callLater(function() { root.refreshAutomaticDisplays(); });
        }
    }

    Process {
        id: automaticDisplaySaveProcess
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.automaticDisplayMessage = JSON.parse(this.text).message; }
                catch (error) { if (this.text.trim()) root.automaticDisplayMessage = "Invalid save response"; }
            }
        }
        stderr: StdioCollector { onStreamFinished: { if (this.text.trim()) root.automaticDisplayMessage = this.text.trim(); } }
        onRunningChanged: { if (!running) root.refreshAutomaticDisplays(); }
    }

    Process {
        id: displayDiscoverProcess
        command: Commands.settingsDisplayCommand("discover")
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseDisplays(this.text) }
        stderr: StdioCollector { onStreamFinished: { const error = this.text.trim(); if (error) { root.displayState = "failure"; root.displayMessage = error; } } }
        onRunningChanged: {
            if (!running && root.displayRefreshPending && root.visible) {
                Qt.callLater(function() {
                    if (root.visible && !displayDiscoverProcess.running)
                        root.refreshDisplays();
                });
            }
        }
    }

    Process {
        id: inputDiscoverProcess
        command: Commands.settingsInputCommand("discover")
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseInput(this.text) }
        stderr: StdioCollector { onStreamFinished: { const error = this.text.trim(); if (error) { root.inputState = "failure"; root.inputMessage = error; } } }
        onRunningChanged: {
            if (!running && root.inputRefreshPending && root.visible) {
                Qt.callLater(function() {
                    if (root.visible && !inputDiscoverProcess.running)
                        root.refreshInput();
                });
            }
        }
    }

    // Each runs while its section is open, and is now restarted 3 s after an
    // unexpected exit while it still is (Sync Sprint 12 S12-14: on
    // WatchedProcess). Each keeps its own handling of a line: the input and
    // notification watches keep their settle timers, whose conditions go beyond
    // a plain settle.
    WatchedProcess {
        id: displayWatch
        command: Commands.watchCommand(Commands.settingsDisplayCommand("watch", root.watchOwnerArguments()))
        active: root.visible && root.selectedSectionId === "displays"
        onLine: root.refreshDisplays()
    }

    WatchedProcess {
        id: inputWatch
        command: Commands.watchCommand(Commands.settingsInputCommand("watch", root.watchOwnerArguments()))
        active: root.visible && root.selectedSectionId === "input"
        onLine: inputSettleTimer.restart()
    }

    WatchedProcess {
        id: notificationOwnerWatch
        command: Commands.watchCommand(Commands.settingsProviderCommand("watch-notifications", []))
        active: root.visible && root.selectedSectionId === "appearance"
        onLine: notificationOwnerSettleTimer.restart()
    }

    Process {
        id: displayActionProcess
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
				const lines = this.text.trim().split("\n");
				for (const line of lines) {
					const fields = line.split("\t");
					if (fields[0] === "preview") {
						root.previewKind = "display"; root.previewToken = fields[1]; root.previewSeconds = Number(fields[2]);
						root.previewRollbackFailed = false;
						root.previewFailureMessage = "";
						root.displayPreviewStatusAttempts = 0;
						root.displayMessage = "Display preview active";
						} else if (fields[0] === "preview-active") {
							root.previewKind = "display"; root.previewToken = fields[1]; root.previewOperationLocked = true;
							root.previewRollbackFailed = false;
							root.requireRecoveredPreviewRollback();
						if (root.displayPreviewStatusAttempts >= root.maxDisplayPreviewStatusAttempts) {
							root.previewSeconds = 0; root.previewOperationLocked = true;
							root.displayMessage = "Automatic rollback status timed out; use Revert to retry the captured layout";
						} else {
							root.previewSeconds = 1;
							root.displayMessage = "Waiting for automatic rollback";
						}
						} else if (fields[0] === "preview-failed") {
							root.previewKind = "display"; root.previewToken = fields[1]; root.previewSeconds = 0;
							root.previewRollbackFailed = true;
							root.previewFailureMessage = fields.slice(2).join(" ");
							if (!root.visible) root.notifyUnresolvedDisplayPreview();
							root.requireRecoveredPreviewRollback();
						root.displayPreviewStatusAttempts = 0;
						root.previewOperationLocked = true; root.displayMessage = fields.slice(2).join("\t");
					} else if (fields[0] === "lid" && fields.length >= 2) {
						root.displayLidFollow = fields[1] === "true";
						root.displayMessage = !root.displayLidFollow
							? "The built-in display no longer follows the lid."
							: fields[2] === "deferred"
								? "The built-in display follows the lid once the display preview ends."
								: "The built-in display now follows the lid.";
						// The lid rules may have changed the layout; unapplied edits
						// on this page, or a saved layout open for editing, stay.
						if (!root.displayHasPendingChanges && root.displayEditingRole === "live")
							root.refreshDisplays();
					} else if (fields[0] === "result") {
						// stale: the preview belonged to an X session that ended, or its
						// watchdog is gone; the helper removed it without applying anything.
						const finalizesPreview = fields[1] === "kept" || fields[1] === "reverted" || fields[1] === "expired"
							|| fields[1] === "stale" || fields[1] === "discarded";
						if (finalizesPreview) {
							root.previewKind = ""; root.previewToken = ""; root.previewSeconds = 0; root.previewOperationLocked = false;
							root.previewRollbackFailed = false;
							root.previewFailureMessage = "";
							root.displayPreviewStatusAttempts = 0;
						}
						const outcomes = {
							"kept": "Display settings kept.",
							"reverted": "Previous display layout restored.",
							"expired": "The display preview ended; the previous layout was restored.",
							"stale": "An interrupted display preview was discarded; the current layout stays.",
							"discarded": "Display preview discarded; the current layout stays for this session."
						};
						root.displayMessage = outcomes[fields[1]] || fields.slice(1).join(" ");
						root.displayOutcomeSticky = outcomes[fields[1]] !== undefined;
						root.refreshDisplays();
					}
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = this.text.trim().replace(/^dwm-settings-display: /gm, "");
                if (error) root.displayMessage = error;
            }
        }
        onRunningChanged: {
            if (!running && !root.previewToken) root.previewOperationLocked = false;
			if (!running && !root.visible && root.previewKind === "display" && root.closeRollbackPending) {
				root.closeRollbackPending = false;
				root.revertPreview();
			} else if (!running && root.queuedDisplayAction) {
				// Only for the preview it was clicked on: the action that just
				// ended may have finished that preview.
				const queued = root.queuedDisplayAction;
				root.queuedDisplayAction = null;
				if (root.previewKind === "display" && queued.args[0] === root.previewToken)
					Qt.callLater(function() { root.runDisplay(queued.action, queued.args); });
			}
        }
    }

    Process {
        id: inputActionProcess
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
				const lines = this.text.trim().split("\n");
				for (const line of lines) {
					const fields = line.split("\t");
					if (fields[0] === "preview") {
						root.previewKind = "input"; root.previewToken = fields[1]; root.previewSeconds = Number(fields[2]);
						root.previewRollbackFailed = false;
						root.inputPreviewStatusAttempts = 0;
						root.inputMessage = "Input preview active";
						} else if (fields[0] === "preview-active") {
							root.previewKind = "input"; root.previewToken = fields[1]; root.previewOperationLocked = true;
							root.requireRecoveredPreviewRollback();
						if (root.inputPreviewStatusAttempts >= root.maxInputPreviewStatusAttempts) {
							root.previewSeconds = 0; root.previewOperationLocked = true;
							root.inputMessage = "Automatic rollback status timed out; use Revert to retry the captured value";
						} else {
							root.previewSeconds = 1;
							root.inputMessage = "Waiting for automatic input rollback";
						}
						} else if (fields[0] === "preview-failed") {
							root.previewKind = "input"; root.previewToken = fields[1]; root.previewSeconds = 0;
							root.requireRecoveredPreviewRollback();
						root.inputPreviewStatusAttempts = 0;
						root.previewOperationLocked = true; root.inputMessage = fields.slice(2).join("\t");
					} else if (fields[0] === "result") {
						// stale: the preview belonged to an X session that ended; the
						// helper removed it without applying anything (#371).
						if (fields[1] === "keep" || fields[1] === "revert" || fields[1] === "expired" || fields[1] === "stale") {
							root.previewKind = ""; root.previewToken = ""; root.previewSeconds = 0; root.previewOperationLocked = false;
							root.previewRollbackFailed = false;
							root.inputPreviewStatusAttempts = 0;
						}
						root.inputMessage = fields[1] === "stale"
							? "An interrupted input preview was discarded; the current settings stay."
							: fields.slice(1).join(" ");
						root.refreshInput();
					}
					}
            }
        }
        stderr: StdioCollector { onStreamFinished: { const error = this.text.trim(); if (error) root.inputMessage = error; } }
        onRunningChanged: {
            if (!running && !root.previewToken) root.previewOperationLocked = false;
			if (!running && !root.visible && root.previewKind === "input" && root.closeRollbackPending) {
				root.closeRollbackPending = false;
				root.revertPreview();
			}
        }
    }

    // The display and input previews share one countdown: only one runs at a
    // time, and previewKind says which.
    PreviewCountdown {
        id: previewCountdown
        active: true
        onExpired: {
            if (root.previewKind === "display") root.pollDisplayPreviewStatus();
            else root.pollInputPreviewStatus();
        }
    }

    Timer {
        id: inputSettleTimer
        interval: 1200
			onTriggered: {
				if (!root.visible || root.selectedSectionId !== "input") return;
				if (inputDiscoverProcess.running) {
					inputSettleTimer.restart();
					return;
				}
				root.refreshInput();
			}
    }

    Timer {
        id: notificationOwnerSettleTimer
        interval: 100
        onTriggered: {
            if (root.visible && root.selectedSectionId === "appearance")
                root.refresh();
        }
    }
}
