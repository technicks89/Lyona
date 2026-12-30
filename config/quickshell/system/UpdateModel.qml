import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "../core/Protocol.js" as Protocol

Scope {
    id: root

    // The local reads the update card shows (installed version, backups). Not the
    // network `check`, which can be slow and is not needed for a first paint.
    readonly property bool initialLoading: versionProcess.running || backupsProcess.running

    // Provider: can lyona-update/lyona-version be reached and trusted at all.
    property string providerState: "idle" // idle | available | offline | unknown | unavailable
    property string providerDetail: "Loading update status"

    // Installed, from lyona-version (a separate helper from lyona-update,
    // per 92ec6e2:docs/P6-UPDATE-SURFACE.md -- consistent especially must come from
    // there, since it is the one signal that an install is damaged).
    property string installedVersion: ""
    property string installedCommit: ""
    property string installedSource: ""
    property bool consistent: true
    property string installedMismatchDetail: ""

    // Available, from the configured channel.
    property string availableVersion: ""
    property string availableCommit: ""
    property string availableDate: ""
    property string availableChecksum: ""
    property string availableSize: ""

    property string updateState: "unknown" // current | behind | ahead | downgrade-offered | unknown | offline | unavailable
    property string channel: "stable"
    property bool checkOnLogin: true

    // Action / long-running progress.
    property bool busy: false
    property string phase: "idle" // idle|checking|downloading|verifying|building|installing|verifying-install|restarting
    property string progressDetail: ""
    property string message: ""
    // How the last apply or rollback ended, for the progress popup. Kept apart
    // from message, which the channel check rewrites: a refresh while a failure
    // was shown replaced its reason with "The installed release matches the
    // channel." (#280 VM).
    property string outcomeMessage: ""
    // What a successful update still asks of the user, from its status (#399:
    // desktop packages the release needs that are not installed). Empty
    // otherwise.
    property string outcomeNote: ""
    property bool actionSucceeded: false
    // The authorization prompt was dismissed or refused: nothing changed, and
    // it is no failure (#326). lyona-update records "cancelled" and exits 4.
    property bool actionCancelled: false
    // Which action the outcome is about, "apply" or "rollback", so a failed
    // rollback is not called a failed update.
    property string lastOperation: "apply"
    // Whether the outcome is recent enough to show in Settings: an old
    // "Update complete" is no news (#326).
    property bool outcomeRecent: false
    readonly property int settingsOutcomeMs: 24 * 60 * 60 * 1000

    // An outcome AGE_MS old is recent until it is a day old: outcomeExpiry
    // clears the flag then, in a shell left open, with no status read needed.
    function markOutcome(ageMs) {
        const remaining = root.settingsOutcomeMs - ageMs;
        root.outcomeRecent = remaining > 0;
        if (remaining > 0) {
            outcomeExpiry.interval = Math.max(1, Math.ceil(remaining));
            outcomeExpiry.restart();
        } else {
            outcomeExpiry.stop();
        }
    }

    property var backups: []
    property bool backupsLoaded: false

    // The panel's updates-available indicator (UpdateIndicatorModel, Sync Sprint
    // 15 S15-02). The shell sets it; a harness without one leaves it null.
    property var indicator: null

    // Whether the progress surfaces (the popup and the panel indicator) should
    // be showing. Unlike `busy` this is age-aware: the status file keeps its
    // last outcome forever, and a "pending" one can be left behind by a crash,
    // and neither should greet the user again at every login.
    property bool progressShown: false
    // The popup can be hidden while an update keeps running; the panel
    // indicator (progressShown) stays as the way back to it. A new outcome
    // always reopens it, because that is worth seeing.
    property bool popupClosed: false
    readonly property int recentOutcomeMs: 10 * 60 * 1000
    readonly property int stalePendingMs: 60 * 60 * 1000
    // An update or rollback this shell started is still running, however old
    // its last status is (a password prompt nobody answered).
    readonly property bool actionRunning: applyProcess.running || rollbackProcess.running

    // The last 64 KiB of the log lyona-update writes for apply and rollback.
    // Bounded on the reading side so a huge build log cannot balloon the shell.
    property string logText: ""
    property string logState: "idle" // idle | loading | ready | empty | unavailable
    property bool logTruncated: false
    readonly property int logTailBytes: 64 * 1024

    // The developer override (Sync Sprint 12 S12-13): set, the shell runs its
    // helpers from a checkout instead of the installed commands. The shell's own
    // environment is what its helpers inherit, so it is read here, directly.
    readonly property string devScripts: Quickshell.env("LYONA_DEV_SCRIPTS") || ""
    readonly property string configHome: Xdg.configHome
    readonly property string stateHome: Xdg.stateHome
    readonly property string updateConfPath: root.configHome + "/lyona/update.conf"
    readonly property string statusPath: root.stateHome + "/lyona/update.status"
    readonly property string logPath: root.stateHome + "/lyona/update.log"
    // When this login began, written by autostart.sh before Quickshell starts
    // (#611). Empty without a runtime directory.
    readonly property string runtimeDir: Xdg.runtimeDir
    readonly property string sessionStartPath: root.runtimeDir.length > 0
        ? root.runtimeDir + "/lyona-session-start" : ""

    readonly property var validUpdateStates: ["current", "behind", "ahead",
        "downgrade-offered", "unknown", "offline", "unavailable"]
    readonly property bool updateAvailable: root.updateState === "behind"
        || root.updateState === "downgrade-offered"
    // The channel's release is older than the installed one: Settings says so
    // before the password prompt does, and only then is --allow-downgrade
    // passed (#334).
    readonly property bool downgradeOffered: root.updateState === "downgrade-offered"

    function refresh() {
        root.refreshCheck();
        root.refreshInstalled();
    }

    function refreshCheck() {
        if (checkProcess.running) return;
        checkProcess.command = Commands.updateCommand("check", []);
        checkProcess.running = true;
    }

    function refreshInstalled() {
        if (versionProcess.running) return;
        versionProcess.running = true;
    }

    function refreshBackups() {
        if (backupsProcess.running) return;
        backupsProcess.running = true;
    }

    function parseCheck(text) {
        const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
        let validProtocol = false;
        let validComplete = false;
        let state = "", stateMessage = "";
        let iVersion = "", iCommit = "";
        let aVersion = "", aCommit = "", aDate = "";
        let assetChecksum = "", assetSize = "";
        let reportedChannel = root.channel;

        for (const line of lines) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "lyona-update-protocol", 1)) {
                validProtocol = true;
            } else if (fields[0] === "state" && fields.length >= 3) {
                state = fields[1];
                stateMessage = fields[2];
            } else if (fields[0] === "installed" && fields.length >= 3) {
                iVersion = fields[1];
                iCommit = fields[2];
            } else if (fields[0] === "available" && fields.length >= 4) {
                aVersion = fields[1];
                aCommit = fields[2];
                aDate = fields[3];
            } else if (fields[0] === "channel" && fields.length >= 2) {
                reportedChannel = fields[1];
            } else if (fields[0] === "asset" && fields.length >= 4) {
                assetChecksum = fields[2];
                assetSize = fields[3];
            } else if (fields[0] === "complete" && fields[1] === "check") {
                validComplete = true;
            }
        }

        if (!validProtocol || !validComplete || root.validUpdateStates.indexOf(state) < 0) {
            root.providerState = "unavailable";
            root.providerDetail = "Update provider returned an unsupported response";
            return;
        }

        root.updateState = state;
        root.message = stateMessage;
        root.channel = reportedChannel;
        if (iVersion.length > 0) root.installedVersion = iVersion;
        if (iCommit.length > 0) root.installedCommit = iCommit;
        root.availableVersion = aVersion;
        root.availableCommit = aCommit;
        root.availableDate = aDate;
        root.availableChecksum = assetChecksum;
        root.availableSize = assetSize;

        if (state === "unavailable") {
            root.providerState = "unavailable";
            root.providerDetail = stateMessage;
        } else if (state === "unknown") {
            root.providerState = "unknown";
            root.providerDetail = stateMessage;
        } else if (state === "offline") {
            root.providerState = "offline";
            root.providerDetail = stateMessage;
        } else {
            root.providerState = "available";
            root.providerDetail = stateMessage;
        }
    }

    function parseInstalled(text) {
        const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
        let validProtocol = false;
        let systemVersion = "none", userVersion = "none", binaryVersion = "";
        let userCommit = "", userSource = "", systemCommit = "", systemSource = "";
        let consistentValue = true;
        for (const line of lines) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "lyona-version-protocol", 1)) {
                validProtocol = true;
            } else if (fields[0] === "system" && fields.length >= 4) {
                systemVersion = fields[1];
                systemCommit = fields[2];
                systemSource = fields[3];
            } else if (fields[0] === "user" && fields.length >= 4) {
                userVersion = fields[1];
                userCommit = fields[2];
                userSource = fields[3];
            } else if (fields[0] === "binary" && fields.length >= 2) {
                binaryVersion = fields[1];
            } else if (fields[0] === "consistent" && fields.length >= 2) {
                consistentValue = fields[1] === "yes";
            }
        }
        if (!validProtocol) {
            root.consistent = true;
            return;
        }
        if (userVersion !== "none") {
            root.installedVersion = userVersion;
            root.installedCommit = userCommit;
            root.installedSource = userSource;
        } else if (systemVersion !== "none") {
            root.installedVersion = systemVersion;
            root.installedCommit = systemCommit;
            root.installedSource = systemSource;
        }
        root.consistent = consistentValue;
        root.installedMismatchDetail = consistentValue ? "" :
            "system " + systemVersion + ", user " + userVersion + ", binary " + binaryVersion;
    }

    function parseBackups(text) {
        const list = [];
        const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
        let validProtocol = false;
        for (const line of lines) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "lyona-update-protocol", 1)) {
                validProtocol = true;
            } else if (fields[0] === "backup" && fields.length >= 3) {
                list.push({ "id": fields[1], "version": fields[2], "date": fields[1].split("-")[0] });
            }
        }
        if (!validProtocol) return;
        root.backups = list;
        root.backupsLoaded = true;
    }

    // update.conf is read directly (not through lyona-update) because the
    // login-time check needs check_on_login before it can decide whether to
    // call the helper at all, and lyona-update's own "check" protocol never
    // echoes that field back.
    function parseConf(text) {
        for (const line of text.split("\n")) {
            const pair = line.split("=");
            if (pair.length !== 2) continue;
            if (pair[0] === "channel" && (pair[1] === "stable" || pair[1] === "preview")) {
                root.channel = pair[1];
            } else if (pair[0] === "check_on_login") {
                root.checkOnLogin = pair[1] === "true";
            }
        }
    }

    function setChannel(value) {
        if (root.busy || (value !== "stable" && value !== "preview")) return;
        root.busy = true;
        channelProcess.command = Commands.updateCommand("set-channel", [value]);
        channelProcess.running = true;
    }

    // VERSION as confirmed in Settings, and whether it was confirmed as the
    // older release: the pane captures both at the confirmation, so a check
    // that lands between it and the click cannot change what was approved
    // (#334).
    function apply(version, downgrade) {
        if (root.busy || !version || version.length === 0) return;
        const older = downgrade === true;
        root.busy = true;
        root.progressShown = true;
        root.popupClosed = false;
        root.actionSucceeded = false;
        root.actionCancelled = false;
        root.lastOperation = "apply";
        root.markOutcome(0);
        root.phase = "downloading";
        root.progressDetail = (older ? "Going back to " : "Starting update to ") + version;
        root.outcomeMessage = "";
        root.outcomeNote = "";
        const args = ["--version", version];
        if (older) args.push("--allow-downgrade");
        args.push("--yes");
        applyProcess.command = Commands.updateCommand("apply", args);
        applyProcess.running = true;

    }

    function rollback(backupId) {
        if (root.busy || !backupId || backupId.length === 0) return;
        root.busy = true;
        root.progressShown = true;
        root.popupClosed = false;
        root.actionSucceeded = false;
        root.actionCancelled = false;
        root.lastOperation = "rollback";
        root.markOutcome(0);
        root.phase = "restarting";
        root.progressDetail = "Starting rollback";
        root.outcomeMessage = "";
        root.outcomeNote = "";
        rollbackProcess.command = Commands.updateCommand("rollback", ["--backup", backupId, "--yes"]);
        rollbackProcess.running = true;
    }

    // Written by lyona-update at every phase transition of apply/rollback,
    // both of which can restart Quickshell (destroying this model instance
    // mid-action by design -- see 92ec6e2:docs/P6-UPDATE-SURFACE.md). Watching this
    // file, rather than only the launching Process, is what lets a fresh
    // model instance report the outcome of an update that completed across
    // its own restart instead of that success looking like a crash.
    function parseStatusFile(text) {
        const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
        let validProtocol = false;
        let phaseValue = "", phaseDetail = "", outcome = "", outcomeMessage = "", timestamp = "";
        let operation = "apply";
        for (const line of lines) {
            const fields = line.split("\t");
            if (Protocol.isHeader(fields, "lyona-update-status-protocol", 1)) {
                validProtocol = true;
            } else if (fields[0] === "operation" && fields.length >= 2) {
                operation = fields[1] === "rollback" ? "rollback" : "apply";
            } else if (fields[0] === "phase" && fields.length >= 3) {
                phaseValue = fields[1];
                phaseDetail = fields[2];
            } else if (fields[0] === "outcome" && fields.length >= 2) {
                outcome = fields[1];
                outcomeMessage = fields.length >= 3 ? fields[2] : "";
            } else if (fields[0] === "timestamp" && fields.length >= 2) {
                timestamp = fields[1];
            }
        }
        if (!validProtocol) return;
        const ageMs = root.statusAgeMs(timestamp);

        pendingExpiry.stop();
        if (outcome === "pending" && ageMs > root.stalePendingMs && !root.actionRunning) {
            // Left behind by a crash or a power loss: nothing is running, and
            // busy would refuse every update and rollback for good (#627). If
            // one does run, lyona-update refuses the second.
            root.busy = false;
            root.actionSucceeded = false;
            root.actionCancelled = false;
            root.lastOperation = operation;
            root.markOutcome(ageMs);
            root.phase = "idle";
            root.progressDetail = "";
            root.outcomeNote = "";
            root.outcomeMessage = operation === "rollback"
                ? "The last rollback did not finish" : "The last update did not finish";
            root.progressShown = false;
            return;
        }

        if (outcome === "pending") {
            root.busy = true;
            // The running operation's own, not the last one's: an update
            // started after a rollback was titled "Rolling back" (#326 VM).
            root.lastOperation = operation;
            root.phase = phaseValue.length > 0 ? phaseValue : "idle";
            root.progressDetail = phaseDetail;
            root.progressShown = true;
            // Judged again once it would be too old, in a shell left open.
            pendingExpiry.interval = Math.max(1000, root.stalePendingMs - ageMs + 1000);
            pendingExpiry.restart();
            return;
        }

        // Terminal: the operation this file describes has already finished,
        // whether that was moments ago in this same session or across a
        // restart this model instance never saw happen.
        root.busy = false;
        root.actionSucceeded = outcome === "succeeded";
        root.actionCancelled = outcome === "cancelled";
        root.lastOperation = operation;
        root.markOutcome(ageMs);
        root.phase = "idle";
        root.progressDetail = "";
        root.outcomeNote = outcome === "succeeded" ? outcomeMessage : "";
        root.outcomeMessage = outcome === "succeeded"
            ? (operation === "rollback" ? "Rollback complete" : "Update complete")
            : (outcomeMessage.length > 0 ? outcomeMessage
                : (operation === "rollback" ? "The last rollback failed" : "The last update attempt failed"));
        // Show how it ended only while that is news: right after an update
        // that restarted this shell, not for one that finished days ago, nor
        // for one that finished before this login (#611). A success with a
        // note stays until dismissed, and the dismissal is not kept, so each
        // login in the ten minutes showed it again, its "log out and back in"
        // already done.
        root.progressShown = ageMs <= root.recentOutcomeMs && !root.beforeThisSession(timestamp);
        root.popupClosed = false;
        // The channel is asked again only right after an update: the file keeps
        // its last success, and at login check_on_login decides (#627).
        if (outcome === "succeeded")
            Qt.callLater(ageMs <= root.recentOutcomeMs ? root.refresh : root.refreshInstalled);
    }

    // Whether TIMESTAMP is earlier than this login's start. Both are UTC whole
    // seconds; one written in the login's first second counts as this
    // login's. Unknown (no runtime directory, no file, unreadable) is false,
    // which keeps the age alone deciding, as before #611.
    function beforeThisSession(timestamp) {
        if (root.sessionStartPath.length === 0) return false;
        const started = Date.parse(sessionStartFile.text().trim());
        const written = Date.parse(timestamp);
        return isFinite(started) && isFinite(written) && written < started;
    }

    // Milliseconds since the status file's UTC timestamp, or Infinity when it
    // is missing or unreadable (so an unknown age never counts as recent).
    function statusAgeMs(timestamp) {
        const written = Date.parse(timestamp);
        return isFinite(written) ? Date.now() - written : Infinity;
    }

    function showProgress() {
        root.progressShown = true;
        root.popupClosed = false;
    }

    function closePopup() {
        root.popupClosed = true;
    }

    function dismissProgress() {
        root.progressShown = false;
    }

    function refreshLog() {
        if (logProcess.running) return;
        root.logState = "loading";
        logProcess.running = true;
    }

    function parseLog(text) {
        // tail limits bytes, this counts characters: leave room for multibyte text.
        root.logTruncated = text.length > root.logTailBytes - 1024;
        // A tail can start mid-line; drop that fragment rather than show half of it.
        const body = root.logTruncated && text.indexOf("\n") >= 0
            ? text.slice(text.indexOf("\n") + 1) : text;
        root.logText = body;
        root.logState = body.trim().length > 0 ? "ready" : "empty";
    }

    Component.onCompleted: {
        confFile.reload();
        statusFile.reload();
        // Not the channel check, which loginCheckJitter makes, and only with
        // check_on_login (#627).
        root.refreshInstalled();
        loginCheckJitter.restart();
    }

    Process {
        id: logProcess
        command: ["tail", "-c", String(root.logTailBytes), root.logPath]
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseLog(this.text) }
        stderr: StdioCollector {}
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.logText = "";
                root.logTruncated = false;
                root.logState = "unavailable";
            }
        }
    }

    // A finished update is good news that needs no click; a failed one stays
    // until it is dismissed, because that is the one worth reading, and so does
    // a success with a note: a logout still to do, or packages to install (#521).
    Timer {
        interval: 20000
        running: root.progressShown && !root.busy && root.actionSucceeded && root.outcomeNote.length === 0
        repeat: false
        onTriggered: root.dismissProgress()
    }

    Timer {
        id: outcomeExpiry
        repeat: false
        onTriggered: root.outcomeRecent = false
    }

    Timer {
        id: pendingExpiry
        repeat: false
        onTriggered: statusFile.reload()
    }

    FileView {
        id: confFile
        path: root.updateConfPath
        watchChanges: true
        printErrors: false
        onLoaded: root.parseConf(this.text())
        onFileChanged: reload()
    }

    // Read once, synchronously, when an outcome is first judged: autostart.sh
    // writes it before Quickshell starts and not again in this login.
    FileView {
        id: sessionStartFile
        path: root.sessionStartPath
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: statusFile
        path: root.statusPath
        watchChanges: true
        printErrors: false
        onLoaded: root.parseStatusFile(this.text())
        onFileChanged: reload()
    }

    // check_on_login=true (the update.conf default) runs one check shortly
    // after session start, jittered so every session on a machine does not
    // hit the update server at the same instant, and never more than once.
    property bool loginCheckDone: false
    Timer {
        id: loginCheckJitter
        interval: 15000 + Math.floor(Math.random() * 45000)
        repeat: false
        onTriggered: {
            if (root.loginCheckDone || !root.checkOnLogin) return;
            root.loginCheckDone = true;
            root.refreshCheck();
        }
    }

    Process {
        id: checkProcess
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseCheck(this.text) }
        stderr: StdioCollector { id: checkError }
        onRunningChanged: if (!running) {
            if (checkError.text.trim().length > 0 && root.providerState !== "unavailable")
                root.providerDetail = checkError.text.trim();
        }
    }

    Process {
        id: versionProcess
        command: Commands.versionCommand("status", [])
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseInstalled(this.text) }
        stderr: StdioCollector {}
    }

    Process {
        id: backupsProcess
        command: Commands.updateCommand("backups", [])
        running: false
        stdout: StdioCollector { onStreamFinished: root.parseBackups(this.text) }
        stderr: StdioCollector {}
    }

    Process {
        id: channelProcess
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: channelError }
        onRunningChanged: if (!running) {
            root.busy = false;
            if (channelError.text.trim().length > 0) root.message = channelError.text.trim();
            Qt.callLater(root.refresh);
        }
    }

    // apply/rollback: the Process only reliably reports a failure that
    // happens before the privileged step (before any restart can occur);
    // a successful run's completion is observed through statusFile instead,
    // since a successful apply destroys this Process along with the rest of
    // this model instance when Quickshell restarts.
    // The reason lyona-update gave: its last line, the die() message, not the
    // whole stream of progress lines before it.
    function lastLine(text) {
        const lines = text.trim().split("\n").filter(line => line.trim().length > 0);
        return lines.length > 0 ? lines[lines.length - 1].replace(/^lyona-update: /, "") : "";
    }

    function processEnded(exitCode, errorText) {
        if (!root.busy || exitCode === 0) return;
        // One that ended without a word (killed) must not keep busy (#627).
        const reason = root.lastLine(errorText) || (exitCode === 4 ? ""
            : (root.lastOperation === "rollback" ? "The rollback stopped before it finished"
                : "The update stopped before it finished"));
        root.busy = false;
        root.actionSucceeded = false;
        root.actionCancelled = exitCode === 4;
        root.markOutcome(0);
        root.outcomeMessage = reason;
    }

    Process {
        id: applyProcess
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: applyError }
        onExited: (exitCode, exitStatus) => root.processEnded(exitCode, applyError.text)
    }

    Process {
        id: rollbackProcess
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: rollbackError }
        onExited: (exitCode, exitStatus) => root.processEnded(exitCode, rollbackError.text)
    }
}
