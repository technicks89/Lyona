import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core

pragma ComponentBehavior: Bound

FloatingWindow {
    id: root

    required property var controlCenterModel

    visible: controlCenterModel.utilityVisible
    screen: controlCenterModel.utilityScreen
    implicitWidth: 680
    implicitHeight: 500
    color: Theme.transparent

    title: "dwm control center utility"

    function titleForPage() {
        if (controlCenterModel.utilityPage === "keybinds") return "Keybinds";
        return "System Info";
    }

    readonly property bool searchable: controlCenterModel.utilityPage === "keybinds"

    // The rows with every word typed, in the keys or in what they do; "super+x"
    // is found as "super x" is.
    function rowsForPage() {
        if (!root.searchable) return controlCenterModel.infoRows;
        const words = searchInput.text.toLowerCase().split(/[+\s]+/).filter(word => word.length > 0);
        return controlCenterModel.keybindRows.filter(row => {
            const text = (row.keys + " " + row.description + " " + row.alsoKeys).toLowerCase();
            return words.every(word => text.indexOf(word) >= 0);
        });
    }

    function scroll(event) {
        const last = Math.max(0, rowList.contentHeight - rowList.height);
        const steps = {};
        steps[Qt.Key_Down] = Theme.dp(48);
        steps[Qt.Key_Up] = -Theme.dp(48);
        steps[Qt.Key_PageDown] = rowList.height;
        steps[Qt.Key_PageUp] = -rowList.height;
        if (steps[event.key] === undefined) return false;
        rowList.contentY = Math.max(0, Math.min(last, rowList.contentY + steps[event.key]));
        return true;
    }

    // Closed from outside, as by dwm's kill-window key: the model must not go on
    // reading visible, or it could not be opened again (#629).
    onVisibleChanged: {
        if (visible) {
            searchInput.clear();
            rowList.contentY = 0;
            Qt.callLater(root.placeFocus);
        } else if (root.controlCenterModel.utilityVisible) {
            root.controlCenterModel.closeUtility();
        }
    }
    onSearchableChanged: if (visible) Qt.callLater(root.placeFocus)

    function placeFocus() {
        if (root.searchable) searchInput.forceActiveFocus();
        else surface.forceActiveFocus();
    }

    ShellSurface {
        id: surface

        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                root.controlCenterModel.closeUtility();
                event.accepted = true;
            } else if (root.scroll(event)) {
                event.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            RowLayout {
                Layout.fillWidth: true
                UiText {
                    Layout.fillWidth: true
                    text: root.titleForPage()
                    color: Theme.textStrong
                    font.pixelSize: Theme.titleFontSize
                    font.bold: true
                }
                ShellButton {
                    label: "Close"
                    onActivated: root.controlCenterModel.closeUtility()
                }
            }

            UiText {
                Layout.fillWidth: true
                visible: root.controlCenterModel.message.length > 0
                text: root.controlCenterModel.message
                color: Theme.textMuted
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(Theme.largeSurfaceSearchHeight,
                    searchInput.implicitHeight + 2 * Theme.spacingSm)
                visible: root.searchable
                color: Theme.controlNormalFill
                border.color: searchInput.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
                border.width: Theme.controlBorderWidth
                radius: Theme.controlRadius

                TextInput {
                    id: searchInput

                    anchors.fill: parent
                    anchors.margins: Theme.spacingSm
                    color: Theme.controlNormalText
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.inputFontSize
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Search keybinds"
                    onTextChanged: rowList.contentY = 0
                }

                UiText {
                    anchors.fill: searchInput
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInput.text.length === 0
                    text: "Search keys and actions"
                    color: Theme.placeholder
                }
            }

            UiText {
                Layout.fillWidth: true
                visible: root.searchable && searchInput.text.length > 0 && rowList.count === 0
                text: "No keybind matches"
                color: Theme.textMuted
            }

            ListView {
                id: rowList

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Theme.listSpacing
                model: root.rowsForPage()

                delegate: ControlCenterRow {
                    required property var modelData
                    width: ListView.view.width
                    title: root.controlCenterModel.utilityPage === "keybinds" ? modelData.keys : (modelData.label || "")
                    detail: root.controlCenterModel.utilityPage === "keybinds" ? modelData.description : (modelData.detail || modelData.value || "")
                    status: modelData.status || ""
                }
            }
        }
    }
}
