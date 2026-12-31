#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
shell_qml=$repo/config/quickshell/shell.qml
# The settings target's test getters (Sync Sprint 12 S12-16).
settings_test_ipc=$repo/config/quickshell/settings/SettingsTestIpc.qml
settings_model=$repo/config/quickshell/settings/SettingsModel.qml
settings_window=$repo/config/quickshell/settings/SettingsWindow.qml
system_pane=$repo/config/quickshell/settings/SystemSettingsPane.qml
system_model=$repo/config/quickshell/systemmanagement/SystemManagementModel.qml
discovery_cycle=$repo/config/quickshell/systemmanagement/SystemDiscoveryCycle.js
provider_discovery=$repo/config/quickshell/systemmanagement/SystemProviderDiscovery.qml
update_discovery=$repo/config/quickshell/systemmanagement/SystemUpdateDiscovery.qml
provider_package=$repo/scripts/lyona_system_management
commands=$repo/config/quickshell/core/Commands.qml
provider=$repo/scripts/dwm-settings-provider

test "$(grep -c 'SystemManagementModel {' "$shell_qml")" -eq 1
grep -Fq 'systemManagementModel: systemManagementModel' "$shell_qml"
grep -Fq 'import qs.systemmanagement' "$shell_qml"
grep -Fq 'systemManagementModel: root.systemManagementModel' "$settings_window"
grep -Fq 'required property var systemManagementModel' "$settings_window"
grep -Fq 'required property var systemManagementModel' "$system_pane"

grep -Fq 'function systemManagementCommand(action, args)' "$commands"

# #579: a host name change adds the X cookie under the new name, from the
# hostname watch (Settings' own change and outside ones) and at the start.
grep -Fq 'command: Commands.settingsDisplayCommand("xauth-hostname")' "$system_model"
test "$(grep -c 'root.syncXauthHostname();' "$system_model")" -eq 2
awk '/id: hostnameDiscoveryModel/ { found = 1 } found && /root.syncXauthHostname\(\);/ { ok = 1; exit } found && /^    }/ { exit } END { exit !ok }' \
	"$system_model"

# Lifecycle: open/close pairing follows the same shape every other
# Settings-only model in this shell already uses (network/bluetooth/audio/
# power/defaults/autostart/appearance) -- never polled, gated on
# settingsVisible, and closing the section stops any in-flight fetch.
grep -Fq 'property var systemManagementModel: null' "$settings_model"
grep -Fq 'root.systemManagementModel.openSettings()' "$settings_model"
grep -Fq 'root.systemManagementModel.closeSettings()' "$settings_model"
grep -Fq 'root.selectedSectionId === "system" && root.systemManagementModel' "$settings_model"
grep -Fq 'function openSettings()' "$system_model"
grep -Fq 'function closeSettings()' "$system_model"
# Sync Phase 7: a required (recovery) fetch is not this pane's to kill --
# closeSettings must leave it running so operationModel can still reattach.
grep -Fq 'if (!root.snapshotRequired && snapshotProcess.running) snapshotProcess.running = false;' "$system_model"

# Sync Phase 4: reads are coalesced through the discovery cycle, not fired
# per call. A request that arrives while one is already in flight is
# recorded (snapshotPending) and replayed once, never launched as a second
# overlapping process. Sync Phase 7 adds a `required` parameter (operationModel
# recovering evidence) that is coalesced separately (requiredPending) and
# bypasses discoveryReady()'s settingsVisible tie. Sync Sprint 1 S1-03
# (#261) generalizes the single discoveryModel to five (discoveryModels()),
# each contributing its own cycle token via requestSnapshot()'s take() loop,
# and adds discoveryBatch so openSettings()/refresh() looping over all five
# results in at most one fetch, not up to five.
grep -Fq 'if (root.snapshotOwned || snapshotProcess.running || root.discoveryBatch) {' "$system_model"
grep -Fq 'root.snapshotPending = root.snapshotPending || !required;' "$system_model"
grep -Fq 'root.requiredPending = root.requiredPending || !!required;' "$system_model"
grep -Fq 'if (!required && (!ready || !root.discoveryModels().some(model => model.canTake()))) return;' "$system_model"
grep -Fq 'function discoveryModels() {' "$system_model"
grep -Fq 'function discoveryReady() {' "$system_model"
grep -Fq 'for (const model of root.discoveryModels()) model.open();' "$system_model"
grep -Fq 'for (const model of root.discoveryModels()) model.close();' "$system_model"
grep -Fq 'for (const model of root.discoveryModels()) model.refresh();' "$system_model"
grep -Fq 'const token = model.take();' "$system_model"
grep -Fq 'for (const item of tokens) item.model.beforePublish(item.token);' "$system_model"
grep -Fq 'for (const item of tokens) item.model.complete(item.token, successful);' "$system_model"
grep -Fq 'SystemUpdateDiscovery {' "$system_model"
grep -Fq 'readonly property alias discovery: discoveryModel' "$system_model"
grep -Fq 'readonly property alias timeDiscovery: timeDiscoveryModel' "$system_model"
grep -Fq 'readonly property alias localeDiscovery: localeDiscoveryModel' "$system_model"
grep -Fq 'readonly property alias accountDiscovery: accountDiscoveryModel' "$system_model"
grep -Fq 'readonly property alias printerDiscovery: printerDiscoveryModel' "$system_model"
grep -Fq 'readonly property string discoveryDetail: discoveryModel.detail' "$system_model"

# Relaunch-ordering fix: StdioCollector.onStreamFinished can run before
# Process.running actually flips to false, and Qt.callLater gives no
# ordering guarantee relative to that transition either. Ownership must
# therefore be freed -- and any pending relaunch scheduled -- only from the
# real onRunningChanged(!running) observation, never from finishSnapshot
# (which onStreamFinished can call while the old process is still running).
# finishSnapshot must be bookkeeping-only.
grep -Fq 'snapshotProcess.cycleTokens = [];' "$system_model"
finish_snapshot_body=$(awk '/^    function finishSnapshot\(successful\) \{/,/^    \}/' "$system_model")
if printf '%s\n' "$finish_snapshot_body" | grep -q 'snapshotOwned = false\|snapshotProcess.running = true'; then
	printf 'finishSnapshot must not touch ownership or relaunch directly; that belongs in onRunningChanged.\n' >&2
	exit 1
fi
# Sync Phase 7: the parsed operation state is handed to operationModel from
# this same bookkeeping step, on both the success and failure paths.
if ! printf '%s\n' "$finish_snapshot_body" | grep -Fq 'operationModel.acceptSnapshot(root.activeOperation, root.terminalHandoff);'; then
	printf 'finishSnapshot must hand a successful parse to operationModel.acceptSnapshot.\n' >&2
	exit 1
fi
if ! printf '%s\n' "$finish_snapshot_body" | grep -Fq 'operationModel.snapshotFailed();'; then
	printf 'finishSnapshot must tell operationModel when the snapshot failed.\n' >&2
	exit 1
fi
running_changed_body=$(awk '/^        onRunningChanged: if \(!running\) \{/,/^        \}$/' "$system_model")
if ! printf '%s\n' "$running_changed_body" | grep -q 'root.snapshotOwned = false;'; then
	printf 'onRunningChanged must clear snapshotOwned once the process is confirmed not running.\n' >&2
	exit 1
fi
if ! printf '%s\n' "$running_changed_body" | grep -q 'Qt.callLater(function() {'; then
	printf 'onRunningChanged must queue the pending relaunch, not call requestSnapshot synchronously.\n' >&2
	exit 1
fi

# The fetch goes through the plain checkedCommand gate, not
# terminatingCheckedCommand -- this is a one-shot bounded read, not the
# long-running watch-* child terminatingCheckedCommand exists for
# (Sync Phase 4). Sync Sprint 2 S2-05 (#286): the subcommand itself now
# selects among snapshot/snapshot-core/snapshot-without-storage.
# #310: the snapshot is bound to the shell, so one still reading when
# Quickshell dies is stopped with it.
grep -Fq 'snapshotProcess.command = Commands.boundCheckedCommand(Commands.systemManagementCommand(' "$system_model"
grep -Fq 'return watchCommand(["sh", "-c", script, "dwm-checked-command"].concat(command));' "$repo/config/quickshell/core/Commands.qml"
grep -Fq 'required ? "snapshot-core" : snapshotProcess.storageOmitted ? "snapshot-without-storage" : "snapshot"' "$system_model"
if grep -q 'terminatingCheckedCommand' "$system_model"; then
	printf 'SystemManagementModel must use checkedCommand for the one-shot snapshot fetch.\n' >&2
	exit 1
fi

# Protocol parsing is all-or-nothing, matching every other helper protocol
# parser in this shell: a record that fails validation discards the whole
# snapshot rather than rendering a partial one, and a snapshot without a
# trailing complete\tsnapshot is never accepted.
grep -Fq 'system-management-protocol' "$system_model"
grep -Fq 'lines[lines.length - 1] !== "complete\tsnapshot"' "$system_model"
grep -Fq 'omitted a mandatory record' "$system_model"
grep -Fq 'omitted a mandatory action' "$system_model"
grep -Fq 'validStatus.indexOf' "$system_model"
grep -Fq 'validSeverity.indexOf' "$system_model"
grep -Fq 'validInstallability.indexOf' "$system_model"
grep -Fq 'validRestart.indexOf' "$system_model"
grep -Fq 'validPlanAction.indexOf' "$system_model"
grep -Fq 'validErrorCode.indexOf' "$system_model"
grep -Fq 'seenUpdateIds[fields[1]]' "$system_model"
grep -Fq 'maxListRecords' "$system_model"

# The restart-guidance heuristic (92ec6e2:docs/SYNC-P2-UPDATE-SNAPSHOT.md section 5)
# must never be collapsed to a boolean here -- "unknown" is a distinct,
# legitimate value from "none", not an error state.
grep -Fq '"unknown"' "$system_model"
grep -Fq '"system"' "$system_model"

# Sync Phase 7: confirmation is a captured snapshot the model owns
# (generation, requestGeneration and the discovery cycle epoch must all
# still match at confirm time), never a bare flag the pane could set.
grep -Fq 'signal confirmationInvalidated()' "$system_model"
grep -Fq 'property var updateConfirmation: null' "$system_model"
grep -Fq 'function updateActionReason(actionId) {' "$system_model"
grep -Fq 'function prepareUpdate(actionId) {' "$system_model"
grep -Fq 'function discardUpdate() {' "$system_model"
grep -Fq 'function confirmUpdate() {' "$system_model"
confirm_update_body=$(awk '/^    function confirmUpdate\(\) \{/,/^    \}/' "$system_model")
if ! printf '%s\n' "$confirm_update_body" | grep -Fq 'pending.epoch !== discoveryModel.cycle.epoch'; then
	printf 'confirmUpdate must invalidate a stale prompt rather than dispatch it.\n' >&2
	exit 1
fi

# Confirmed dispatch and the actual process/journal-control lifecycle belong
# to operationModel (SystemOperationModel), not this model or the pane.
grep -Fq 'readonly property alias operation: operationModel' "$system_model"
grep -Fq 'SystemOperationModel {' "$system_model"
grep -Fq 'operationModel.startUpdate(' "$system_model"
if grep -qE '\.installAll\(|\.cancelUpdate\(|\.refreshMetadata\(' "$system_model" "$system_pane"; then
	printf 'No mutation entry point may bypass operationModel.startUpdate/requestCancel.\n' >&2
	exit 1
fi
grep -Fq 'update installation require visible confirmation above. Delegated launches' "$system_pane"
grep -Fq 'authorization and safe cancellation.' "$system_pane"
grep -Fq 'SystemUpdateControls {' "$system_pane"
grep -Fq 'onRevealRequested: target => root.reveal(target)' "$system_pane"
grep -Fq 'function reveal(target) {' "$system_pane"

# The privileged step is still lyona-update's alone; this pane never invokes
# privilege escalation directly.
if grep -q 'pkexec\|sudo' "$system_pane" "$system_model"; then
	printf 'System management pane/model must not invoke privilege escalation directly.\n' >&2
	exit 1
fi

# additionalCapabilities must exclude both the lyona-update "updates"
# capability (Sync Phase 1's coexistence rule) and the new "package-updates"
# capability this boundary gives its own dedicated section to -- otherwise
# the same status would render twice.
grep -Fq 'capability.id !== "updates" && capability.id !== "package-updates"' "$system_pane"
grep -Fq 'emit_capability system package-updates' "$provider"
grep -Fq 'emit_capability system health' "$provider"
grep -Fq 'emit_capability system authorization' "$provider"
# #293: no developer status cards. Rows that work, and rows unsupported by
# design, are not shown; a missing helper says how to get it back.
grep -Fq '&& capability.status !== "available" && capability.status !== "unsupported";' "$system_pane"
grep -Fq "'Reinstall lyona to restore system health'" "$provider"
if grep -Eq "emit_capability system .*'Install the" "$provider" ||
	grep -A1 'emit_capability system' "$provider" | grep -Fq "'Install the"; then
	printf 'A System row still names an internal helper to install.\n' >&2
	exit 1
fi

# Settings section wiring: one System pane, not a duplicate mount.
test "$(grep -c 'SystemSettingsPane {' "$settings_window")" -eq 1

# Sync Phase 4 (92ec6e2:docs/SYNC-P4-DISCOVERY-EVENTS.md): live discovery monitoring.
grep -Fq 'function create()' "$discovery_cycle"
grep -Fq 'function owns(cycle, token)' "$discovery_cycle"
grep -Fq 'unresolved: false' "$discovery_cycle"

grep -Fq 'domain: "updates"' "$update_discovery"

# The refactored, generic-from-the-start form is ported directly (upstream's
# a6d65c08/#260) -- five domains selectable, only "updates" has a helper
# behind it yet; the other four are Sync Phase 9.
grep -Fq 'function domainDefinition(value)' "$provider_discovery"
grep -Fq '"watch-updates"' "$provider_discovery"
grep -Fq '"watch-regional"' "$provider_discovery"
grep -Fq '"watch-accounts"' "$provider_discovery"
grep -Fq '"watch-units"' "$provider_discovery"

# Deliberately unwrapped: both checkedCommand and terminatingCheckedCommand
# buffer the wrapped command's stdout to a temp file and only `cat` it once
# the child exits -- correct for a bounded one-shot read, but it defeats
# live event streaming entirely (ready/changed would only ever arrive as one
# batch at shutdown). helperCommand's own script already execs the real
# helper, so this Process's PID already *is* the helper and monitor.signal()
# reaches it directly -- no orphaning risk to guard against here. This
# corrects 92ec6e2:docs/SYNC-P4-DISCOVERY-EVENTS.md's own terminatingCheckedCommand
# instruction, found wrong when the xvfb test's snapshot never left "idle"
# with a real (non-instantly-exiting) watch-updates stub.
# Sync Sprint 2 S2-05 (#286): each launch now gets its own dynamically
# created monitor object (a generation/serial-stamped identity), so a stale
# timer, parser line, or exit signal from a retired Process can never be
# mistaken for a replacement one's -- the command assignment and deadline
# Timers moved from the single static Process into that per-launch Component.
# #286: the per-launch monitor object stays, but attaches to the one shared
# watch-domains process (SystemWatchHub) instead of running a watch-* process.
watch_hub=$repo/config/quickshell/systemmanagement/SystemWatchHub.qml
grep -Fq 'callbacks: root.monitorCallbacks(identity), domain: root.domain, hub: root.hub });' "$provider_discovery"
grep -Fq 'interval: owner.identity.storage ? 3000 : 12000' "$provider_discovery"
grep -Fq 'interval: owner.identity.storage ? 2000 : 1500' "$provider_discovery"
grep -Fq 'owner.hub.detach(owner, retire);' "$provider_discovery"
# A failed domain's subscription is retired, so the retry starts it afresh.
grep -Fq 'root.monitor.stop(root.failed);' "$provider_discovery"
grep -Fq 'process.write("stop " + domain + "\n");' "$watch_hub"
grep -Fq 'root.monitor.signal(9);' "$provider_discovery"
grep -Fq 'command: Commands.watchCommand(Commands.systemManagementCommand("watch-domains", []))' "$watch_hub"
grep -Fq 'process.write("start " + domain + "\n");' "$watch_hub"
if grep -Fq 'Commands.systemManagementCommand(selected.action' "$provider_discovery"; then
	printf 'A Settings > System domain starts its own watcher process again.\n' >&2
	exit 1
fi
# Every domain uses the one hub: updates, time, locale, host name (#544),
# accounts, printers, storage and security.
[ "$(grep -c 'hub: systemWatchHub' "$repo/config/quickshell/systemmanagement/SystemManagementModel.qml")" -eq 8 ]

# Any event line that is not exactly "<prefix>\tready" or "<prefix>\tchanged"
# fails the monitor -- unlike the snapshot protocol, unknown records here
# are never tolerated.
grep -Fq 'else root.failMonitor();' "$provider_discovery"

grep -Fq 'function systemManagementDiscoveryStatus(): string' "$settings_test_ipc"

# The Python side: a bounded, read-only event stream, not a transaction.
grep -Fq 'class UpdateEventMonitor:' "$provider_package/event_monitors.py"
grep -Fq 'def watch_update_events() -> int:' "$provider_package/watch_commands.py"
grep -Fq 'list(argv) == ["watch-updates"]' "$provider_package/cli.py"
# The class body alone: from its line to the next top-level definition.
if awk '/^class UpdateEventMonitor:/{body=1; next} body && /^(class|def) /{exit} body' "$provider_package/event_monitors.py" |
	grep -q 'PackageKitGlib'; then
	printf 'UpdateEventMonitor must not touch PackageKitGlib transaction machinery.\n' >&2
	exit 1
fi

# The pane surfaces the live-monitoring state as an advisory line, per the
# phase document's exact wording ("Reload status to retry/reconcile").
grep -Fq 'root.systemManagementModel.discoveryDetail' "$system_pane"

# Sync Phase 7 (92ec6e2:docs/SYNC-P7-OPERATION-SURFACE.md): confirmed dispatch and
# the process/journal-control lifecycle for one operation at a time.
operation_model=$repo/config/quickshell/systemmanagement/SystemOperationModel.qml
operation_protocol=$repo/config/quickshell/systemmanagement/SystemOperationProtocol.js
update_controls=$repo/config/quickshell/settings/SystemUpdateControls.qml

grep -Fq 'function startUpdate(action, generation) {' "$operation_model"
grep -Fq 'function requestCancel() {' "$operation_model"
grep -Fq 'function acceptSnapshot(active, terminal) {' "$operation_model"
grep -Fq 'function wasAcknowledged(operationId) {' "$operation_model"
grep -Fq 'readonly property bool canStart:' "$operation_model"
grep -Fq 'readonly property bool canCancel:' "$operation_model"
# Never exposed by IPC -- only the Settings caller (via updateActionReason/
# prepareUpdate/confirmUpdate) may reach startUpdate.
if grep -q 'startUpdate' "$shell_qml"; then
	printf 'shell.qml must not call operationModel.startUpdate directly; only the confirmed Settings surface may.\n' >&2
	exit 1
fi

grep -Fq '.pragma library' "$operation_protocol"
grep -Fq 'function actionKind(action) {' "$operation_protocol"
grep -Fq 'function consume(parser, buffer) {' "$operation_protocol"
grep -Fq 'function finish(parser, exitCode, normalExit, replay) {' "$operation_protocol"

grep -Fq 'required property var model' "$update_controls"
grep -Fq 'signal revealRequested(var target)' "$update_controls"
grep -Fq 'root.model.prepareUpdate("updates-refresh")' "$update_controls"
grep -Fq 'root.model.prepareUpdate("updates-install-all")' "$update_controls"
grep -Fq 'root.model.confirmUpdate()' "$update_controls"
grep -Fq 'root.model.discardUpdate()' "$update_controls"
grep -Fq 'root.model.operation.requestCancel()' "$update_controls"

grep -Fq 'function systemManagementOperationState(): string' "$settings_test_ipc"
grep -Fq 'function systemManagementOperationResult(): string' "$settings_test_ipc"

# Sync Sprint 1 S1-04 (#266, #267): delegated actions (accounts-open/
# password-open/printers-open/sources-open) get the same visible
# confirmation step regional mutations already have, instead of dispatching
# immediately on click.
delegate_controls=$repo/config/quickshell/settings/SystemDelegateControls.qml

grep -Fq 'function delegateDiscovery(actionId) {' "$system_model"
grep -Fq 'function delegateContextReason(actionId) {' "$system_model"
grep -Fq 'function delegateActionReason(actionId) {' "$system_model"
grep -Fq 'function prepareDelegate(actionId) {' "$system_model"
grep -Fq 'function discardDelegate() {' "$system_model"
grep -Fq 'function invalidateNativeConfirmation(domain) {' "$system_model"
grep -Fq 'function confirmDelegate() {' "$system_model"
grep -Fq 'property var nativeConfirmation: null' "$system_model"
grep -Fq 'property string nativeConfirmationMessage: ""' "$system_model"
grep -Fq 'property bool dispatchingNative: false' "$system_model"
# launchDelegated() dispatched immediately with no confirmation step -- it
# must be gone, not just unused, so nothing can regress to calling it.
if grep -q 'function launchDelegated' "$system_model"; then
	printf 'launchDelegated() must not exist -- delegated actions require prepareDelegate()/confirmDelegate().\n' >&2
	exit 1
fi

test -f "$delegate_controls"
grep -Fq 'required property var model' "$delegate_controls"
grep -Fq 'signal revealRequested(var target)' "$delegate_controls"
grep -Fq 'root.model.prepareDelegate(toolCard.modelData.id)' "$delegate_controls"
grep -Fq 'root.model.confirmDelegate()' "$delegate_controls"
grep -Fq 'root.model.discardDelegate()' "$delegate_controls"
grep -Fq 'SystemDelegateControls {' "$system_pane"

# Mutual exclusion with the update cancel control: a regional or delegated
# operation's progress must not enable "Request cancellation" -- only
# cancel_journal_operation()'s own update/refresh restriction ever permits it.
grep -Fq 'readonly property bool updateOperation:' "$update_controls"
grep -Fq 'visible: root.model.operation.streamOwned && root.updateOperation' "$update_controls"

# Never exposed by IPC directly -- only the confirmed Settings surface
# (prepareDelegate/confirmDelegate) may reach operationModel.startNative.
if grep -q 'systemManagementModel.startNative' "$shell_qml"; then
	printf 'shell.qml must not call operationModel.startNative directly; only the confirmed Settings surface may.\n' >&2
	exit 1
fi

grep -Fq 'function systemManagementPrepareDelegate(action: string): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementConfirmDelegate(): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementDiscardDelegate(): void' "$settings_test_ipc"
grep -Fq 'function systemManagementNativeConfirmationPending(): bool' "$settings_test_ipc"

# Sync Sprint 1 S1-05 (#268, #269): regional preview/confirm state moved off
# SystemManagementModel into its own SystemRegionalSettingsModel
# (systemManagementModel.regional), the same split S1-04 already gave
# delegated actions.
regional_settings_model=$repo/config/quickshell/systemmanagement/SystemRegionalSettingsModel.qml
regional_controls=$repo/config/quickshell/settings/SystemRegionalControls.qml

test -f "$regional_settings_model"
grep -Fq 'function prepare(action, argument) {' "$regional_settings_model"
grep -Fq 'function discard() {' "$regional_settings_model"
grep -Fq 'function confirm() {' "$regional_settings_model"
grep -Fq 'function ownsPreparation() {' "$regional_settings_model"
grep -Fq 'function invalidate(domain) {' "$regional_settings_model"
grep -Fq 'model.operation.startNative(pending.ticket.action,' "$regional_settings_model"
grep -Fq 'readonly property alias regional: regionalModel' "$system_model"
grep -Fq 'SystemRegionalSettingsModel {' "$system_model"
# S1-08 (#275) wrapped this in a block (also reconciling time-status before
# invalidating); this checks for the call, not the single-line form it
# replaced.
grep -Fq 'regionalModel.invalidate("time");' "$system_model"
grep -Fq 'onInvalidated: regionalModel.invalidate("locale")' "$system_model"
grep -Fq 'regionalModel.invalidate("");' "$system_model"
# The old PR #33 regional state/functions lived directly on this model --
# they must be gone, not just superseded, so nothing can regress to reading
# stale properties SystemRegionalSettingsModel now owns.
for stale in 'property var regionalPreview' 'function prepareRegional' \
	'function confirmRegional' 'function discardRegional' 'function nativeActionReason'; do
	if grep -q "$stale" "$system_model"; then
		printf '%s must not exist on SystemManagementModel -- regional state moved to SystemRegionalSettingsModel.\n' "$stale" >&2
		exit 1
	fi
done
# startRegional()/startDelegated() were thin wrappers kept only until both
# callers converged onto startNative() directly in this item.
operation_model_source=$(cat "$operation_model")
if printf '%s' "$operation_model_source" | grep -q 'function startRegional\|function startDelegated'; then
	printf 'startRegional()/startDelegated() must not exist -- both callers use startNative() directly.\n' >&2
	exit 1
fi

test -f "$regional_controls"
grep -Fq 'required property real viewportHeight' "$regional_controls"
grep -Fq 'readonly property var regional: model.regional' "$regional_controls"
grep -Fq 'root.regional.prepare(' "$regional_controls"
grep -Fq 'root.regional.discard()' "$regional_controls"
grep -Fq 'root.regional.confirm()' "$regional_controls"
grep -Fq 'SystemRegionalControls {' "$system_pane"
grep -Fq 'viewportHeight: root.height' "$system_pane"

grep -Fq 'function systemManagementRegionalPreview(action: string, argument: string): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementRegionalConfirm(): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementRegionalDiscard(): void' "$settings_test_ipc"
grep -Fq 'function systemManagementRegionalRequestChoices(kind: string): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementRegionalChoicesCount(kind: string): int' "$settings_test_ipc"

# Sync Sprint 1 S1-06 (#270): one shared, timezone-aware minute clock for the
# panel and Settings, replacing a bare SystemClock neither of which noticed
# a live timezone-set mutation.
clock_model=$repo/config/quickshell/core/ClockModel.qml
panel=$repo/config/quickshell/panel/DwmPanel.qml
settings_window=$repo/config/quickshell/settings/SettingsWindow.qml

test -f "$clock_model"
grep -Fq 'property var timezoneState: null' "$clock_model"
grep -Fq 'Date.timeZoneUpdated();' "$clock_model"
grep -Fq 'SystemClock {' "$clock_model"
grep -Fq 'ClockModel {' "$shell_qml"
grep -Fq 'timezoneState: systemManagementModel.nativeStates.timezone || null' "$shell_qml"
if grep -q 'SystemClock {' "$shell_qml"; then
	printf 'shell.qml must not own a bare SystemClock directly -- ClockModel wraps it.\n' >&2
	exit 1
fi
grep -Fq 'text: root.clock.panelText' "$panel"
grep -Fq 'required property var clock' "$settings_window"
grep -Fq 'clockText: root.clock.settingsText' "$settings_window"
grep -Fq 'clock: clock' "$shell_qml"
grep -Fq 'property string clockText: ""' "$system_pane"
grep -Fq 'objectName: "systemLocalTime"' "$system_pane"
grep -Fq 'function clockPanelText(): string' "$settings_test_ipc"
grep -Fq 'function clockSettingsText(): string' "$settings_test_ipc"

# Sync Sprint 2 S2-06 (docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md#s2-06-settings-information-card-and-health-navigation):
# the information/storage/security/diagnostics card and Health navigation.
information_controls=$repo/config/quickshell/settings/SystemInformationControls.qml
test -f "$information_controls"
grep -Fq 'required property var model' "$information_controls"
grep -Fq 'signal revealRequested(var target)' "$information_controls"
grep -Fq 'onActivated: root.model.openHealth()' "$information_controls"
grep -Fq 'SystemInformationControls {' "$system_pane"
grep -Fq 'informationControls.revealFocusedControl();' "$system_pane"
# D-5 (docs/sprints/completed/SYNC-SPRINT-2-SYSTEM-INFORMATION.md#s2-02-security-status-readers):
# firewalld/ufw/nftables are three distinct rows here, not upstream's single
# "Firewall service" row -- read_firewall_status(kind) reports each
# independently.
for identifier in firewalld ufw nftables; do
	grep -Fq "{id: \"$identifier\"," "$information_controls"
done
# health-open availability gating reads action.status, matching
# parseSnapshot()'s actual field name for every action record (native or
# information) -- not upstream's own action.availability.
grep -Fq 'root.healthAction.status === "available"' "$information_controls"
grep -Fq 'healthModel: systemHealthModel' "$shell_qml"
grep -Fq 'targetScreen: settingsWindow.screen || settingsModel.targetScreen || root.activePanelScreen' "$shell_qml"
grep -Fq 'onHealthOpened: settingsModel.close()' "$shell_qml"
grep -Fq 'function systemManagementOpenHealth(): bool' "$settings_test_ipc"
grep -Fq 'function systemManagementFilesystemsCount(): int' "$settings_test_ipc"
# Recovery guidance must name Arch/Lyona tooling, never upstream's own
# Fedora-specific package/rescue tools.
if grep -qE 'dnf|rpm |Fedora|Anaconda' "$information_controls"; then
	printf 'SystemInformationControls.qml must not reference Fedora tooling.\n' >&2
	exit 1
fi
grep -Fq 'pacman -Qkk' "$information_controls"
grep -Fq 'arch-chroot' "$information_controls"
grep -Fq 'lyona-update rollback' "$information_controls"

# The tests' watch-domains leaves no monitor behind when its reader goes away.
adapter_work=$(mktemp -d)
# shellcheck disable=SC2016 # expanded when it runs
cleanup_add 'rm -rf "$adapter_work"'
cat >"$adapter_work/stub" <<SH
#!/bin/sh
echo \$\$ >>"$adapter_work/pids"
# One of them has nothing to say, so no closed pipe would end it.
[ "\$1" != watch-time ] || exec sleep 60
# Not before the other one is there too: the first lines end them both.
while [ "\$(grep -c . "$adapter_work/pids")" -lt 2 ]; do sleep 0.01; done
# Not a loop with a sleep: the last one could outlive it.
exec yes changed
SH
chmod +x "$adapter_work/stub"
mkfifo "$adapter_work/in"
exec 8<>"$adapter_work/in"
printf 'start updates\nstart time\n' >&8
timeout 20 python3 "$repo/tests/fixtures/watch-domains-adapter.py" "$adapter_work/stub" <&8 8>&- | head -n 4 >/dev/null
exec 8>&-
[ "$(grep -c . "$adapter_work/pids")" = 2 ]
while read -r pid; do
	if kill -0 "$pid" 2>/dev/null; then
		printf 'the watch-domains adapter left its child %s behind\n' "$pid" >&2
		kill "$pid"
		exit 1
	fi
done <"$adapter_work/pids"

printf 'Quickshell system-management model contract: PASS\n'
