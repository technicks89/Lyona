import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "../core/MenuFocus.js" as MenuFocus

pragma ComponentBehavior: Bound

FloatingWindow {
    id: root

    required property var healthModel

    title: "dwm system health"
    visible: healthModel.visible
    // The screen below the panel, which stays visible (#231): fullscreen put the
    // panel below it. dwm centers it in the area below the panel.
    implicitWidth: root.screen ? root.screen.width : 1180
    implicitHeight: root.screen ? root.screen.height - Theme.panelHeight : 760
    color: Theme.transparent

    function stateColor(status) {
        if (status === "error") return Theme.danger;
        if (status === "warn") return Theme.warning;
        if (status === "restricted") return Theme.accentSecondary;
        if (status === "ok") return Theme.success;
        return Theme.accent;
    }

    // Opened again while open (#413): mapped already, so dwm is asked to view
    // its tag and focus it, found by this process and title.
    Connections {
        target: root.healthModel

        function onBringForwardRequested() {
            Quickshell.execDetached(Commands.stateHelperCommand("focus-shell",
                [Quickshell.processId.toString(), root.title]));
        }
    }

    // Closed from outside, as by dwm's kill-window key, the window hides while the
    // model still reads visible, and every later open sets visible to true again,
    // which changes nothing: System Health could not be opened again.
    onVisibleChanged: {
        if (visible) {
            Qt.callLater(content.forceActiveFocus);
        } else if (root.healthModel.visible) {
            root.healthModel.close();
        }
    }

    ShellSurface {
        anchors.fill: parent
        radius: 0
        margin: Theme.largeSurfaceMargin

        Item {
            id: content

            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    if (root.healthModel.confirming) {
                        root.healthModel.cancelRepair();
                    } else {
                        root.healthModel.close();
                    }
                } else if (root.healthModel.confirming) {
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) cancelRepairButton.forceActiveFocus();
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) runRepairButton.forceActiveFocus();
                    else return;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    MenuFocus.step(content.Window.activeFocusItem || content, event.key === Qt.Key_Down);
                } else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                    const page = event.key === Qt.Key_PageDown ? healthList.height : -healthList.height;
                    healthList.contentY = Math.max(healthList.originY, Math.min(healthList.originY
                        + Math.max(0, healthList.contentHeight - healthList.height), healthList.contentY + page));
                } else {
                    return;
                }
                event.accepted = true;
            }

            // A confirmation starts on Cancel, and nothing behind it takes a key.
            Connections {
                target: root.healthModel

                function onConfirmingChanged() {
                    Qt.callLater(function() {
                        if (root.healthModel.confirming) cancelRepairButton.forceActiveFocus();
                        else content.forceActiveFocus();
                    });
                }
            }

            ColumnLayout {
                anchors.fill: parent
                enabled: !root.healthModel.confirming
                spacing: Theme.sectionSpacing

                LargeSurfaceHeader {
                    Layout.fillWidth: true
                    eyebrow: "Arch Linux workstation diagnostics"
                    title: "System Health"
                    subtitle: root.healthModel.coverageMessage
                    status: root.healthModel.overallLabel()
                    statusColor: root.healthModel.countStatus("error") > 0 ? Theme.danger
                        : root.healthModel.countStatus("warn") > 0 ? Theme.warning
                        : root.healthModel.busy || root.healthModel.countStatus("restricted") > 0
                            ? Theme.accentSecondary : Theme.success

                    ShellButton {
                        label: root.healthModel.showIssuesOnly ? "Show All" : "Issues Only"
                        onActivated: root.healthModel.showIssuesOnly = !root.healthModel.showIssuesOnly
                    }

                    ShellButton {
                        label: root.healthModel.busy ? "Scanning..." : "Refresh"
                        enabled: !root.healthModel.busy
                        onActivated: root.healthModel.refresh()
                    }

                    ShellButton {
                        label: "Close"
                        onActivated: root.healthModel.close()
                    }
                }

                Flow {
                    id: summaryTiles
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    spacing: Theme.spacingLg

                    Repeater {
                        model: [
                            { "label": "Errors", "status": "error" },
                            { "label": "Warnings", "status": "warn" },
                            { "label": "Restricted", "status": "restricted" },
                            { "label": "Passing", "status": "ok" }
                        ]

                        Rectangle {
                            id: statusTile

                            required property var modelData
                            readonly property color accentColor: root.stateColor(modelData.status)

                            objectName: "healthSummaryTile"
                            width: Math.min(summaryTiles.width, Math.max(Theme.dp(145), summaryContent.implicitWidth + Theme.dp(26)))
                            height: Theme.dp(48)
                            color: Theme.controlNormalFill
                            border.color: Theme.controlNormalBorder
                            border.width: Theme.controlBorderWidth
                            radius: Theme.largeSurfaceCardRadius

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 4
                                color: statusTile.accentColor
                                radius: 2
                            }

                            RowLayout {
                                id: summaryContent
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12

                                UiText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: statusTile.modelData.label.toUpperCase()
                                    color: Theme.menuMutedText
                                    font.pixelSize: Theme.fontCaptionSize
                                    font.bold: true
                                    font.letterSpacing: 0.7
                                }

                                UiText {
                                    text: root.healthModel.countStatus(statusTile.modelData.status)
                                    color: statusTile.accentColor
                                    font.pixelSize: Theme.fontTitleSize
                                    font.bold: true
                                }
                            }
                        }
                    }

                    UiText {
                        width: parent.width
                        visible: root.healthModel.repairMessage.length > 0
                        text: root.healthModel.repairMessage
                        color: root.healthModel.repairError.length > 0 ? Theme.danger : Theme.menuMutedText
                        font.pixelSize: Theme.fontBodySmallSize
                        elide: Text.ElideRight
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Theme.sectionSpacing

                    Rectangle {
                        Layout.preferredWidth: Theme.largeSurfaceNavWidth
                        Layout.fillHeight: true
                        color: Theme.menuBackground
                        border.color: Theme.popupBorder
                        border.width: Theme.controlBorderWidth
                        radius: Theme.largeSurfaceCardRadius

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Theme.spacingXl
                            spacing: Theme.spacingLg

                            SectionLabel { label: "Check categories" }

                            Repeater {
                                model: root.healthModel.categories

                                Rectangle {
                                    id: categoryButton

                                    required property int index
                                    required property var modelData
                                    readonly property bool selected: root.healthModel.selectedCategory === modelData.id
                                    // One of the rows Up and Down go through (MenuFocus.js).
                                    readonly property bool menuItem: true

                                    function choose() {
                                        root.healthModel.selectedCategory = categoryButton.modelData.id;
                                    }

                                    objectName: "healthCategory-" + modelData.id
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.PageTab
                                    Accessible.name: categoryButton.modelData.label
                                    Accessible.selected: categoryButton.selected
                                    Accessible.onPressAction: categoryButton.choose()
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                                || event.key === Qt.Key_Space) {
                                            categoryButton.choose();
                                            event.accepted = true;
                                        }
                                    }

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Theme.dp(46)
                                    color: selected ? Theme.menuSelectedBackground
                                        : categoryMouse.containsMouse ? Theme.menuHoverBackground : Theme.transparent
                                    border.color: activeFocus ? Theme.controlFocusBorder
                                        : selected ? Theme.controlSelectedBorder : Theme.transparent
                                    border.width: activeFocus ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth
                                    radius: Theme.controlRadius

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: parent.height - 14
                                        visible: categoryButton.selected
                                        color: Theme.accentSecondary
                                        radius: 2
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: Theme.spacingLg

                                        UiText {
                                            text: String(categoryButton.index + 1).padStart(2, "0")
                                            color: categoryButton.selected ? Theme.menuSelectedText : categoryMouse.containsMouse ? Theme.menuHoverText : Theme.menuMutedText
                                            font.pixelSize: Theme.fontCaptionSize
                                            font.bold: true
                                        }

                                        UiText {
                                            Layout.fillWidth: true
                                            text: categoryButton.modelData.label
                                            color: categoryButton.selected ? Theme.menuSelectedText : categoryMouse.containsMouse ? Theme.menuHoverText : Theme.menuText
                                            font.bold: categoryButton.selected
                                            elide: Text.ElideRight
                                        }

                                        // Warnings, then errors, right-aligned (#500,
                                        // upstream dwm-titus #394); none, no badge.
                                        Repeater {
                                            model: [
                                                { "kind": "warning", "fill": Theme.warning, "text": Theme.warningBadgeText },
                                                { "kind": "error", "fill": Theme.danger, "text": Theme.dangerBadgeText }
                                            ]

                                            Rectangle {
                                                id: countBadge

                                                required property var modelData
                                                readonly property int count: root.healthModel.categoryCount(
                                                    categoryButton.modelData.id, countBadge.modelData.kind)

                                                objectName: "healthBadge-" + categoryButton.modelData.id + "-" + countBadge.modelData.kind
                                                visible: countBadge.count > 0
                                                implicitWidth: Math.max(implicitHeight, badgeLabel.implicitWidth + 12)
                                                // A large text size grows it, from 22 px.
                                                implicitHeight: Math.max(Theme.dp(22), badgeLabel.implicitHeight + Theme.dp(6))
                                                color: countBadge.modelData.fill
                                                radius: 6
                                                Accessible.name: countBadge.count + (countBadge.modelData.kind === "error"
                                                    ? (countBadge.count === 1 ? " error" : " errors")
                                                    : (countBadge.count === 1 ? " warning" : " warnings"))

                                                UiText {
                                                    id: badgeLabel
                                                    anchors.centerIn: parent
                                                    text: countBadge.count
                                                    color: countBadge.modelData.text
                                                    font.pixelSize: Theme.fontCaptionSize
                                                    font.bold: true
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: categoryMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: categoryButton.choose()
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: healthScope.implicitHeight + 20
                                color: Theme.controlNormalFill
                                border.color: Theme.controlNormalBorder
                                border.width: 1
                                radius: Theme.controlRadius

                                UiText {
                                    id: healthScope
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    text: "CURRENT BOOT ONLY\nNO EXTERNAL NETWORK PROBES"
                                    color: Theme.menuMutedText
                                    font.pixelSize: Theme.fontCaptionSize
                                    font.bold: true
                                    font.letterSpacing: 0.5
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    ListView {
                        id: healthList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Theme.spacingLg
                        model: root.healthModel.visibleRows

                        delegate: HealthCheckCard {
                            id: healthCard

                            required property var modelData
                            width: healthList.width
                            rowData: healthCard.modelData
                            healthModel: root.healthModel
                        }

                        UiText {
                            parent: healthList
                            anchors.centerIn: parent
                            visible: healthList.count === 0
                            text: root.healthModel.busy ? "Collecting system health..." : "No checks match this view"
                            color: Theme.menuMutedText
                        }
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: root.healthModel.confirming
                color: Theme.bg
                opacity: 0.96
                z: 10

                MouseArea {
                    anchors.fill: parent
                    enabled: root.healthModel.confirming
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                    onWheel: wheel => wheel.accepted = true
                }

                ShellSurface {
                    id: confirmationSurface

                    anchors.centerIn: parent
                    width: Math.min(620, parent.width - 80)
                    height: Math.min(parent.height - 80,
                                     Math.max(290, confirmationLayout.implicitHeight
                                              + (confirmationSurface.margin * 2)))
                    border.color: Theme.danger
                    margin: Theme.largeSurfaceMargin

                    ColumnLayout {
                        id: confirmationLayout

                        anchors.fill: parent
                        spacing: Theme.sectionSpacing

                        LargeSurfaceHeader {
                            Layout.fillWidth: true
                            eyebrow: "Explicit confirmation required"
                            title: "Confirm Repair"
                            subtitle: root.healthModel.pendingRepair ? root.healthModel.pendingRepair.repairLabel : ""
                            status: root.healthModel.pendingRepair && root.healthModel.pendingRepair.privilege === "system"
                                ? "administrator" : "user session"
                            statusColor: Theme.danger
                        }

                        UiText {
                            Layout.fillWidth: true
                            text: root.healthModel.pendingRepair
                                ? root.healthModel.repairImpact(root.healthModel.pendingRepair.repairId) : ""
                            color: Theme.menuText
                            font.pixelSize: Theme.fontBodySize
                            wrapMode: Text.WordWrap
                        }

                        UiText {
                            Layout.fillWidth: true
                            text: root.healthModel.pendingRepair && root.healthModel.pendingRepair.privilege === "system"
                                ? "Administrator authorization is required."
                                : "This action affects only the current user session."
                            color: root.healthModel.pendingRepair && root.healthModel.pendingRepair.privilege === "system"
                                ? Theme.warning : Theme.menuMutedText
                            font.pixelSize: Theme.fontBodySmallSize
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }

                            ShellButton {
                                id: cancelRepairButton
                                label: "Cancel"
                                onActivated: root.healthModel.cancelRepair()
                            }

                            ShellButton {
                                id: runRepairButton
                                label: "Run Repair"
                                danger: true
                                onActivated: root.healthModel.confirmRepair()
                            }
                        }
                    }
                }
            }
        }
    }
}
