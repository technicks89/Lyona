#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
overview=$repo/config/quickshell/overview
state=$repo/config/quickshell/state

# Sync Sprint 7 S7-03 (docs/sprints/completed/SYNC-SPRINT-7-OVERVIEW-FOUNDATION.md, part of the
# cross-tag window overview, issue #350): structural pins for the popup's own
# files, matching test-quickshell-panel-menus.sh's convention of literal
# `grep -Fq` checks against the other ClickAwayPopup-based windows
# (ControlsWindow, NetworkWindow, PowerMenuWindow) rather than re-rendering
# the popup here. The grouping/resolution logic itself is covered directly by
# tests/qml/tst_dwm_state_windows.qml under qmltestrunner (Sprint 7 S7-02's
# convention, grown one function for groupByTag()).

for component in OverviewModel OverviewCard WindowOverview; do
	test -f "$overview/$component.qml"
done
for library in OverviewSelection OverviewFilter; do
	test -f "$overview/$library.js"
done

# ClickAwayPopup-based, the same base ControlsWindow/NetworkWindow/
# PowerMenuWindow use -- inherits the click-away dismiss for free.
grep -Fq 'ClickAwayPopup {' "$overview/WindowOverview.qml"
grep -Fq 'onDismissed: overviewModel.close()' "$overview/WindowOverview.qml"
grep -Fq 'event.key === Qt.Key_Escape' "$overview/WindowOverview.qml"

# Cards grouped by tag via SectionLabel, the launcher's own "Categories"
# component reused, not reinvented.
grep -Fq 'SectionLabel {' "$overview/WindowOverview.qml"
grep -Fq 'model: root.visible ? root.overviewModel.groups : []' "$overview/WindowOverview.qml"

# Card click calls DwmState.focusWindow(windowId) directly -- the exact
# function RunningAppsArea.qml's own click handler already calls -- and then
# closes the popup; no new dwm-side behaviour.
grep -Fq 'root.overviewModel.dwmState.focusWindow(windowId)' "$overview/WindowOverview.qml"
grep -Fq 'root.overviewModel.close()' "$overview/WindowOverview.qml"
grep -Fq 'signal focusRequested(string windowId)' "$overview/OverviewCard.qml"
grep -Fq 'onFocusRequested: windowId =>' "$overview/WindowOverview.qml"
# A card's icon is the window's: its class, else its desktop entry's (#498).
grep -Fq 'source: Icons.windowIcon(root.window.appClass)' "$overview/OverviewCard.qml"

# The model is thin glue over DwmStateWindows.js's own groupByTag(): no
# per-window resolution math duplicated here. And it must read the property
# DwmState.qml actually exposes -- a property rename (windows -> windowStates)
# that OverviewModel.qml's own call site missed once made `groups` throw
# "undefined" on every evaluation, which no other check here would catch:
# nothing instantiates OverviewModel.qml live (it needs the real Quickshell
# plugin, unavailable to plain qmltestrunner), so a stale reference like this
# only surfaced at runtime, on the real desktop.
grep -Fq 'import "../state/DwmStateWindows.js" as WindowsLib' "$overview/OverviewModel.qml"
grep -Fq 'WindowsLib.groupByTag(root.visibleWindows,' "$overview/OverviewModel.qml"
# The filtered list must still start from windowStates (never the renamed-away
# `windows`), and every member WindowOverview.qml and OverviewCard.qml read off
# the model must actually be defined on it. A member used but never defined
# (query, setQuery, closeCard) shipped once already and only failed at runtime.
grep -Fq 'Filter.filterWindows(root.dwmState.windowStates, root.query)' "$overview/OverviewModel.qml"
grep -Fq 'import "OverviewFilter.js" as Filter' "$overview/OverviewModel.qml"
undefined_members=$(grep -ohE 'overviewModel\.[A-Za-z_]+' "$overview"/*.qml | sed 's/^overviewModel\.//' | sort -u |
	while IFS= read -r member; do
		case $member in dwmState) continue ;; esac
		grep -Eq "(property [a-z]+ $member\b|function $member\()" "$overview/OverviewModel.qml" || printf '%s\n' "$member"
	done)
if [ -n "$undefined_members" ]; then
	printf 'OverviewModel.qml does not define what the overview QML uses:\n%s\n' "$undefined_members" >&2
	exit 1
fi
if grep -Eq 'function (resolveWindowLocation|workspaceIndexesForMonitor)\(' "$overview/OverviewModel.qml"; then
	printf 'OverviewModel.qml must not duplicate DwmStateWindows.js resolution logic.\n' >&2
	exit 1
fi
if grep -Fq 'root.dwmState.windows,' "$overview/OverviewModel.qml" ||
	grep -Fq 'root.dwmState.windows)' "$overview/OverviewModel.qml"; then
	printf 'OverviewModel.qml references dwmState.windows -- the property is windowStates.\n' >&2
	exit 1
fi

# DwmState.qml itself must agree with its own property name everywhere: its
# storage, its own parser, and windowsByTag() (the other real caller of the
# same rename this file above guards on OverviewModel.qml's side).
grep -Fq 'property var windowStates: []' "$state/DwmState.qml"
grep -Fq 'root.windowStates = WindowsLib.parseWindows(value)' "$state/DwmState.qml"
grep -Fq 'WindowsLib.windowsByTag(root.windowStates,' "$state/DwmState.qml"

# A WM_CLASS is percent-encoded onto the wire (":" -> %3A, "|" -> %7C, "%" ->
# %25, so it can never collide with this format's own separators, unlike a
# title's own lossy space-replacement) and must be decoded back everywhere it
# is read, the same safe try/catch pattern Icons.qml's decodeIconPart() uses.
grep -Fq 'function decodeClass(value)' "$state/DwmStateWindows.js"
grep -Fq '"appClass": decodeClass(fields[2])' "$state/DwmStateWindows.js"
grep -Fq 'WindowsLib.decodeClass(app.slice(separator + 1))' "$state/DwmState.qml"
grep -Fq 'WindowsLib.decodeClass(value) : "application-x-executable"' "$state/DwmState.qml"

# dwm-quickshell-state's own sanitize_class() must be defined in the exact
# awk invocation that calls it: an awk function defined in one `awk '...'`
# script is not visible in another, unlike a shell function, so a call site
# added to client_snapshot() without also adding the function there is a
# fatal awk parse error the moment any client window exists -- checked
# against the client_snapshot_awk program that client_snapshot() and
# client_snapshot_one() run (#283), not the whole file, since window_class()
# also defines and calls its own copy correctly.
helper=$repo/scripts/dwm-quickshell-state
client_snapshot_awk=$(awk "/^client_snapshot_awk='\$/,/^'\$/" "$helper")
printf '%s\n' "$client_snapshot_awk" | grep -Fq 'function sanitize_class(value)' ||
	fail_reason='client_snapshot() calls sanitize_class() without defining it'
printf '%s\n' "$client_snapshot_awk" | grep -Fq 'class = sanitize_class(tolower(classes[2]))' ||
	fail_reason="${fail_reason:+$fail_reason; }client_snapshot() does not call sanitize_class() at its WM_CLASS site"
if [ -n "${fail_reason:-}" ]; then
	printf '%s\n' "$fail_reason" >&2
	exit 1
fi

# shell.qml wiring: model instantiated, popup instantiated bound to the
# active panel window (matching ControlsWindow's own binding), IpcHandler
# with open/close/toggle, and any other panel popup/the command menu/the
# launcher close when the overview becomes the selected popup or opens.
shell=$repo/config/quickshell/shell.qml
grep -Fq 'OverviewModel {' "$shell"
grep -Fq 'dwmState: dwmState' "$shell"
grep -Fq 'WindowOverview {' "$shell"
grep -Fq 'panelWindow: root.activePanelWindow' "$shell"
grep -Fq 'if (popupId !== "overview") overviewModel.close();' "$shell"
grep -Fq 'function openOverview(screen)' "$shell"
grep -Fq 'function toggleOverview(screen)' "$shell"
grep -Fq 'overviewModel.close();' "$shell"
grep -Fq 'target: "overview"' "$shell"

# hotkeys.toml: a real binding, calling the IPC target/action above through
# the installed wrapper (Sync Sprint 16 R16-47).
grep -Fq 'exec=["lyona-shell", "overview", "toggle"]' "$repo/config/hotkeys.toml"

if grep -REn 'Quickshell\.(Wayland|Hyprland)|WlrLayershell|hyprctl|uwsm-app|wl-copy|wl-paste' \
	"$overview"; then
	printf 'The overview popup must remain X11-safe.\n' >&2
	exit 1
fi

# The overview must not grow a second resident watcher alongside DwmState's own
# single "watch" Process (Sprint 7/8's own rule). Sprint 9 S9-01 added three
# on-demand, foreground ones for dwm-window-thumb (available/capture/purge, run
# only while the popup is open, never a resident timer): allowlisted by id so a
# new, unreviewed Process block -- a duplicate watcher, in particular -- still
# fails this check.
process_lines=$(grep -REn '(^|[[:space:]])Process[[:space:]]*\{' "$overview") || true
if [ -n "$process_lines" ]; then
	while IFS= read -r hit; do
		file=${hit%%:*}
		line=${hit#*:}
		line=${line%%:*}
		next_id=$(sed -n "1,$((line + 2))p" "$file" | awk -v process_line="$line" '
			{
				if (NR == process_line && comment) exit
				if (NR > process_line && !comment && match($0, /^[[:space:]]*id:[[:space:]]*[A-Za-z_][A-Za-z0-9_]*/)) {
					id = substr($0, RSTART, RLENGTH)
					sub(/^[[:space:]]*id:[[:space:]]*/, "", id)
					print id
					exit
				}
				remaining = $0
				while (match(remaining, /\/\*|\*\/|\/\//)) {
					marker = substr(remaining, RSTART, 2)
					if (!comment && marker == "//") break
					if (!comment && marker == "/*") comment = 1
					else if (comment && marker == "*/") comment = 0
					remaining = substr(remaining, RSTART + 2)
				}
			}
		')
		case $next_id in
		availableProcess | captureProcess | purgeProcess) ;;
		*)
			printf 'The overview popup must not own an unreviewed helper process (%s:%s): only DwmState owns the watch Process, plus S9-01'"'"'s allowlisted dwm-window-thumb ones.\n' \
				"$file" "$line" >&2
			exit 1
			;;
		esac
	done <<EOF
$process_lines
EOF
fi

# groupByTag() itself is a pure function, covered directly (with mutation
# coverage) by tst_dwm_state_windows.qml under qmltestrunner -- confirm it
# actually exists where OverviewModel.qml expects it, with the signature that
# call site actually uses (grown a fallbackScreenCount 4th argument, matching
# windowsByTag()'s own).
grep -Fq 'function groupByTag(windows, monitorWorkspaceRows, workspaceNames, fallbackScreenCount, monitorTagMasks)' "$state/DwmStateWindows.js"

# Keyboard navigation (Sync Sprint 8 S8-01, docs/sprints/completed/SYNC-SPRINT-8-OVERVIEW-INTERACTION.md):
# the exact Keys.onPressed shape LauncherWindow.qml already has (arrows,
# Home/End, Enter), driving OverviewModel's own selection state rather than
# inventing separate keyboard-handling logic in the view.
grep -Fq 'root.overviewModel.selectRelative(1)' "$overview/WindowOverview.qml"
grep -Fq 'root.overviewModel.selectRelative(-1)' "$overview/WindowOverview.qml"
grep -Fq 'root.overviewModel.selectAbsolute(0)' "$overview/WindowOverview.qml"
grep -Fq 'root.overviewModel.selectAbsolute(root.overviewModel.flatCards.length - 1)' "$overview/WindowOverview.qml"
grep -Fq 'root.overviewModel.activateSelected()' "$overview/WindowOverview.qml"
grep -Fq 'function selectRelative(delta)' "$overview/OverviewModel.qml"
grep -Fq 'function selectAbsolute(index)' "$overview/OverviewModel.qml"
grep -Fq 'function activateSelected()' "$overview/OverviewModel.qml"
grep -Fq 'readonly property var flatCards:' "$overview/OverviewModel.qml"
grep -Fq 'property int selectedIndex: 0' "$overview/OverviewModel.qml"

# The wrap-around/clamp math itself lives in a pure library, directly
# unit-tested (tests/qml/tst_overview_selection.qml) since OverviewModel.qml
# cannot be instantiated live in plain qmltestrunner -- not duplicated inline.
test -f "$overview/OverviewSelection.js"
grep -Fq 'import "OverviewSelection.js" as Selection' "$overview/OverviewModel.qml"
grep -Fq 'Selection.selectRelative(root.selectedIndex, delta, root.flatCards.length)' "$overview/OverviewModel.qml"
grep -Fq 'Selection.selectAbsolute(index, root.flatCards.length)' "$overview/OverviewModel.qml"
grep -Fq 'function selectRelative(selectedIndex, delta, cardCount)' "$overview/OverviewSelection.js"
grep -Fq 'function selectAbsolute(index, cardCount)' "$overview/OverviewSelection.js"

# The selected card gets a visible focus ring, the same styling
# LauncherResultDelegate.qml's own `selected` state already uses -- not
# reinvented per component.
grep -Fq 'required property bool selected' "$overview/OverviewCard.qml"
grep -Fq 'Theme.menuSelectedBackground' "$overview/OverviewCard.qml"
grep -Fq 'Theme.controlSelectedBorder' "$overview/OverviewCard.qml"

# Sprint 9 S9-02: the card's colours are Theme tokens only (the text roles that
# check-quickshell-theme-contrast covers, so light palettes stay readable), and
# its transitions use the tokens that are 0 under reduced motion.
if grep -nE '"#[0-9A-Fa-f]{3,8}"' "$overview/OverviewCard.qml" "$overview/WindowOverview.qml"; then
	printf 'The overview uses a literal colour instead of a Theme token\n' >&2
	exit 1
fi
grep -Fq 'Theme.menuSelectedText' "$overview/OverviewCard.qml"
grep -Fq 'Theme.controlHoverText' "$overview/OverviewCard.qml"
grep -Fq 'Theme.controlNormalText' "$overview/OverviewCard.qml"
grep -Fq 'Behavior on color { ColorAnimation { duration: Theme.animationFast } }' "$overview/OverviewCard.qml"
grep -Fq 'Behavior on border.color { ColorAnimation { duration: Theme.animationFast } }' "$overview/OverviewCard.qml"
grep -Fq 'duration: Theme.animationNormal' "$overview/WindowOverview.qml"
if grep -nE 'duration: [0-9]+' "$overview/OverviewCard.qml" "$overview/WindowOverview.qml"; then
	printf 'The overview animates with a fixed duration instead of Theme.animationFast/Normal\n' >&2
	exit 1
fi

# Sprint 9 S9-03: the monitor label had no count to read (the card read an
# undefined property), Ctrl+W closes the selected card, and a keyboard selection
# scrolls into view.
grep -Fq 'readonly property int monitorCount: root.dwmState.monitorCount()' "$overview/OverviewModel.qml"
grep -Fq 'function closeSelected()' "$overview/OverviewModel.qml"
grep -Fq 'monitorCount: root.overviewModel.monitorCount' "$overview/WindowOverview.qml"
grep -Fq 'tagLabel: groupDelegate.modelData.tagLabel' "$overview/WindowOverview.qml"
grep -Fq 'function revealCard(card, above)' "$overview/WindowOverview.qml"
grep -Fq 'root.revealCard(cardDelegate, cardDelegate.index === 0 ? groupDelegate : null);' "$overview/WindowOverview.qml"
grep -Fq 'selected: cardDelegate.modelData.flatIndex === root.overviewModel.selectedIndex' "$overview/WindowOverview.qml"

# flatIndex is groupByTag()'s own render-order index, not re-derived in the
# view or the model -- confirm the one real place it is assigned still
# exists.
grep -Fq '"flatIndex": flatIndex++' "$state/DwmStateWindows.js"

printf 'Quickshell window overview: PASS\n'
