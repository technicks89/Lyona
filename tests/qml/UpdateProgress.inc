    // Runs inside an isolated copy of the production ShellRoot. The status and
    // log files live in a private XDG_STATE_HOME; the model watches them exactly
    // as it does for a real lyona-update run.
    property int updateStage: 0
    property double updateStageStarted: Date.now()
    property var updatePillItem: null

    function updateCheck(ok, detail) {
        if (!ok) {
            console.error("Update progress FAILED: " + detail);
            Qt.quit();
            throw new Error(detail);
        }
    }
    function updateItems(item, predicate) {
        let result = predicate(item) ? [item] : [];
        for (const child of item.children || [])
            result = result.concat(updateItems(child, predicate));
        return result;
    }
    function updateFind(container, objectName) {
        return updateItems(container, item => item.objectName === objectName)[0];
    }
    // The timestamp is in whole seconds, as lyona-update writes it. Rounded
    // down, an outcome could be up to a second older than AGE_MS, and the
    // "a second short of a day" outcome already expired by the next check
    // (about 1 run in 20, #441). Rounded up, but not past the current second:
    // never older than asked, never in the future.
    function updateStatusText(phase, detail, outcome, message, ageMs, operation) {
        const now = Date.now();
        const written = Math.min(Math.ceil((now - ageMs) / 1000), Math.floor(now / 1000)) * 1000;
        const stamp = new Date(written).toISOString().replace(/\.\d+Z$/, "Z");
        return "lyona-update-status-protocol\t1\t1\noperation\t" + (operation || "apply")
            + "\nphase\t" + phase + "\t" + detail
            + "\ntarget\t2026.10.0\noutcome\t" + outcome + "\t" + message
            + "\ntimestamp\t" + stamp + "\ncomplete\tstatus\n";
    }
    // Same atomic replace lyona-update itself uses, so the model's file watch
    // sees what it sees in production.
    function updateWriteFile(path, text) {
        updateFileWriter.command = ["sh", "-c", 'printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"', "sh", text, path];
        updateFileWriter.running = true;
    }
    function updateNext() {
        root.updateStage++;
        root.updateStageStarted = Date.now();
    }
    function updatePanelItem(objectName) {
        return root.updateFind(root.defaultPanelWindow.contentItem, objectName);
    }
    Process { id: updateFileWriter; running: false }

    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: {
            const waited = Date.now() - root.updateStageStarted;
            if (waited > 8000)
                root.updateCheck(false, "stage " + root.updateStage + " timed out");
            const model = updateModel;
            const popup = updateProgressWindow;
            switch (root.updateStage) {
            case 0: {
                // The shell starts while an update is in flight (as after the
                // restart an apply causes): the progress surfaces are already up.
                if (!(model.busy && model.phase === "installing")) return;
                root.updateCheck(model.progressShown && !model.popupClosed,
                    "an update in flight is not shown at shell start");
                root.updateCheck(popup.visible, "the progress popup is not visible at shell start");
                root.updatePillItem = root.updatePanelItem("updatePill");
                root.updateCheck(root.updatePillItem !== undefined && root.updatePillItem.visible,
                    "the panel indicator is not visible while an update runs");
                model.refreshLog();
                root.updateNext();
                return;
            }
            case 1: {
                if (model.logState === "loading" || model.logState === "idle") return;
                root.updateCheck(model.logState === "ready" && model.logText.indexOf("fixture log line two") >= 0
                    && !model.logTruncated, "the update log was not read: " + model.logState);
                popup.showLog = true;
                root.updateNext();
                return;
            }
            case 2: {
                const body = root.updateFind(popup.contentItem, "updateLogBody");
                if (body === undefined || body.text.indexOf("fixture log line two") < 0) return;
                root.updateCheck(true, "");
                root.updateNext();
                return;
            }
            case 3: {
                // Hide it while the update keeps running: the indicator stays,
                // and clicking it brings the popup back.
                model.closePopup();
                root.updateCheck(!popup.visible, "closing the popup did not hide it");
                root.updateCheck(model.busy && model.progressShown && root.updatePillItem.visible,
                    "hiding the popup removed the indicator or ended the update");
                const area = root.updatePanelItem("updatePillArea");
                root.updateCheck(area !== undefined, "the indicator has no click area");
                area.clicked(null);
                root.updateCheck(popup.visible && !model.popupClosed, "clicking the indicator did not reopen the popup");
                popup.showLog = false;
                // #399: a success can still ask for desktop packages.
                root.updateWriteFile(model.statusPath, root.updateStatusText("restarting", "Update complete",
                    "succeeded", "Install them with: sudo pacman -S --needed iw", 0));
                root.updateNext();
                return;
            }
            case 4: {
                // The update finished: the outcome is shown, even if the popup had been hidden.
                if (model.busy) return;
                root.updateCheck(model.actionSucceeded && model.outcomeMessage === "Update complete",
                    "a finished update is not reported as complete");
                root.updateCheck(model.outcomeNote === "Install them with: sudo pacman -S --needed iw",
                    "a finished update dropped what it still asks for (#399)");
                root.updateCheck(model.progressShown && popup.visible && root.updatePillItem.visible,
                    "a finished update is not shown");
                model.dismissProgress();
                root.updateCheck(!model.progressShown && !popup.visible && !root.updatePillItem.visible,
                    "dismissing did not remove the popup and the indicator");
                // #611: an update that finished before this login, five minutes
                // ago, is not shown again at login, though its note asks for one.
                // The test wrote the login's start just before the shell started.
                root.updateWriteFile(model.statusPath, root.updateStatusText("restarting", "Update complete",
                    "succeeded", "pre-login note: log out and back in", 5 * 60 * 1000));
                root.updateNext();
                return;
            }
            case 5: {
                if (model.outcomeNote !== "pre-login note: log out and back in") return;
                root.updateCheck(model.actionSucceeded && model.outcomeRecent,
                    "an update from before this login is not still reported in Settings");
                root.updateCheck(!model.progressShown && !popup.visible && !root.updatePillItem.visible,
                    "an update that finished before this login was shown again at login (#611)");
                // An old failure (30 minutes) is news to nobody.
                root.updateWriteFile(model.statusPath, root.updateStatusText("installing", "Installing",
                    "failed", "old failure A", 30 * 60 * 1000));
                root.updateNext();
                return;
            }
            case 6: {
                if (model.outcomeMessage !== "old failure A") return;
                root.updateCheck(model.outcomeNote === "", "a failure kept the previous success's note");
                root.updateCheck(!model.progressShown && !popup.visible && !root.updatePillItem.visible,
                    "an outcome from 30 minutes ago was shown again");
                // A pending status left by a crash two hours ago must not spin forever.
                root.updateWriteFile(model.statusPath, root.updateStatusText("building", "Building",
                    "pending", "", 2 * 60 * 60 * 1000));
                root.updateNext();
                return;
            }
            case 7: {
                if (model.outcomeMessage !== "The last update did not finish") return;
                root.updateCheck(!model.progressShown && !popup.visible && !root.updatePillItem.visible,
                    "a stale pending status from a crashed update was shown");
                // #627: nor may it refuse the next update or rollback.
                root.updateCheck(!model.busy && !model.actionSucceeded,
                    "a stale pending status keeps Settings busy");
                // One that goes stale while the shell runs: busy until then.
                root.updateWriteFile(model.statusPath, root.updateStatusText("building", "Building",
                    "pending", "", model.stalePendingMs - 2000));
                root.updateStage = 17;
                root.updateNext();
                return;
            }
            case 18: {
                if (!model.busy) return;
                root.updateCheck(model.progressShown, "a pending status under an hour old is not shown");
                root.updateNext();
                return;
            }
            case 19: {
                if (model.busy) return;
                root.updateCheck(model.outcomeMessage === "The last update did not finish" && !model.progressShown,
                    "a pending status that went stale in an open shell is not reported");
                root.updateWriteFile(model.statusPath, root.updateStatusText("installing", "Installing",
                    "failed", "fresh failure B (exit 3)", 0));
                root.updateStage = 7;
                root.updateNext();
                return;
            }
            case 8: {
                if (model.outcomeMessage !== "fresh failure B (exit 3)") return;
                root.updateCheck(!model.busy && !model.actionSucceeded && model.progressShown && popup.visible
                    && root.updatePillItem.visible && popup.failed, "a fresh failure is not shown");
                // #280 VM: a channel check while the failure is shown rewrites
                // model.message; the popup must keep the failure's reason.
                model.message = "The installed release matches the channel.";
                root.updateCheck(root.updateItems(popup.contentItem,
                        item => item.visible && item.text === "fresh failure B (exit 3)").length === 1
                    && root.updateItems(popup.contentItem,
                        item => item.text === "The installed release matches the channel.").length === 0,
                    "a channel check replaced the failure shown in the update popup");
                // The log is bounded: 200 KB written, at most 64 KiB read, cut at a line.
                updateFileWriter.command = ["sh", "-c",
                    'yes "line of update log output" | head -c 200000 > "$1" && printf "\\nEND-OF-LOG\\n" >> "$1"',
                    "sh", model.logPath];
                updateFileWriter.running = true;
                root.updateNext();
                return;
            }
            case 9: {
                if (updateFileWriter.running) return;
                model.refreshLog();
                root.updateNext();
                return;
            }
            case 10: {
                if (model.logState === "loading") return;
                root.updateCheck(model.logState === "ready", "the large log was not read: " + model.logState);
                root.updateCheck(model.logTruncated, "a 200 KB log was not reported as truncated");
                root.updateCheck(model.logText.length <= 65536, "more than 64 KiB of log was loaded: " + model.logText.length);
                root.updateCheck(model.logText.indexOf("line of update log output\n") === 0,
                    "the log tail does not start at a line boundary");
                root.updateCheck(model.logText.indexOf("END-OF-LOG") > 0, "the newest output is missing from the tail");
                updateFileWriter.command = ["sh", "-c", 'rm -f "$1"', "sh", model.logPath];
                updateFileWriter.running = true;
                root.updateNext();
                return;
            }
            case 11: {
                if (updateFileWriter.running) return;
                model.refreshLog();
                root.updateNext();
                return;
            }
            case 12: {
                if (model.logState === "loading") return;
                root.updateCheck(model.logState === "unavailable" && model.logText === "",
                    "a missing log was not reported as unavailable: " + model.logState);
                // #326: a rollback whose password prompt was dismissed is a cancel,
                // named as a rollback, not a failure.
                root.updateWriteFile(model.statusPath, root.updateStatusText("restarting", "Restoring backup",
                    "cancelled", "Rollback cancelled: authorization was not given. Nothing was changed.", 0,
                    "rollback"));
                root.updateNext();
                return;
            }
            case 13: {
                if (!model.actionCancelled) return;
                root.updateCheck(model.lastOperation === "rollback" && !model.actionSucceeded && model.outcomeRecent,
                    "a cancelled rollback was not read as one");
                root.updateCheck(popup.visible && popup.cancelled && !popup.failed,
                    "a cancelled rollback is shown as a failure");
                root.updateCheck(root.updateItems(popup.contentItem,
                        item => item.visible && item.text === "Rollback cancelled").length === 1,
                    "the popup does not say the rollback was cancelled");
                // An update started after that rollback is called an update
                // while it runs, not "Rolling back" (#326 VM).
                root.updateWriteFile(model.statusPath, root.updateStatusText("installing", "Installing",
                    "pending", "", 0, "apply"));
                root.updateNext();
                return;
            }
            case 14: {
                if (!model.busy) return;
                root.updateCheck(model.lastOperation === "apply" && !popup.rollback,
                    "an update running after a rollback is shown as a rollback");
                // An outcome two days old is not shown in Settings.
                root.updateWriteFile(model.statusPath, root.updateStatusText("installing", "Installing",
                    "failed", "two-day-old failure", 2 * 24 * 60 * 60 * 1000));
                root.updateNext();
                return;
            }
            case 15: {
                if (model.outcomeMessage !== "two-day-old failure") return;
                root.updateCheck(!model.outcomeRecent, "an outcome two days old counts as recent");
                // One a second short of a day old: recent now, and no longer once
                // the day is up, with no further status read.
                root.updateWriteFile(model.statusPath, root.updateStatusText("installing", "Installing",
                    "failed", "expiring failure", model.settingsOutcomeMs - 1000));
                root.updateNext();
                return;
            }
            case 16: {
                if (model.outcomeMessage !== "expiring failure") return;
                root.updateCheck(model.outcomeRecent, "an outcome under a day old does not count as recent");
                root.updateNext();
                return;
            }
            case 17: {
                if (model.outcomeRecent) return;
                console.info("Update progress: PASS");
                Qt.quit();
                return;
            }
            }
        }
    }
