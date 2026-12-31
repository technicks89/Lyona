import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "NotificationActions.js" as NotificationActions

pragma ComponentBehavior: Bound

FloatingWindow {
    id: root

    required property var notificationModel

    title: "dwm notification history"
    visible: notificationModel.historyVisible
    implicitWidth: 560
    implicitHeight: 600
    color: Theme.transparent

    // Opened again while open (#413): mapped already, so dwm is asked to view
    // its tag and focus it, found by this process and title.
    Connections {
        target: root.notificationModel

        function onHistoryBringForwardRequested() {
            Quickshell.execDetached(Commands.stateHelperCommand("focus-shell",
                [Quickshell.processId.toString(), root.title]));
        }
    }

    // Left open past midnight, the entries of the day before get their date.
    SystemClock {
        id: today
        enabled: root.visible
        precision: SystemClock.Hours
    }

    onVisibleChanged: {
        if (visible) Qt.callLater(historySurface.forceActiveFocus);
        // Closed from outside, as by dwm's kill-window key: the model must not
        // go on reading visible, or it could not be opened again (#629).
        else if (root.notificationModel.historyVisible) root.notificationModel.closeHistory();
    }

    ShellSurface {
        id: historySurface

        anchors.fill: parent
        margin: Theme.largeSurfaceMargin
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.notificationModel.closeHistory();
                event.accepted = true;
                return;
            }
            const steps = {};
            steps[Qt.Key_Down] = Theme.dp(60);
            steps[Qt.Key_Up] = -Theme.dp(60);
            steps[Qt.Key_PageDown] = historyFlick.height;
            steps[Qt.Key_PageUp] = -historyFlick.height;
            if (steps[event.key] === undefined) return;
            historyFlick.contentY = Math.max(0, Math.min(Math.max(0, historyFlick.contentHeight - historyFlick.height),
                historyFlick.contentY + steps[event.key]));
            event.accepted = true;
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            LargeSurfaceHeader {
                Layout.fillWidth: true
                eyebrow: "Recent desktop activity"
                title: "Notifications"
                subtitle: root.notificationModel.history.length + " saved / newest first"
                status: root.notificationModel.history.length > 0 ? "history" : "empty"
                statusColor: root.notificationModel.history.length > 0 ? Theme.accent : Theme.menuMutedText

                ShellButton {
                    label: "Clear"
                    enabled: root.notificationModel.history.length > 0
                    onActivated: root.notificationModel.clearHistory()
                }

                ShellButton {
                    label: "Close"
                    onActivated: root.notificationModel.closeHistory()
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.notificationModel.history.length === 0
                text: "No notifications"
                color: Theme.menuMutedText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
                horizontalAlignment: Text.AlignHCenter
            }

            Flickable {
                id: historyFlick

                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: historyColumn.implicitHeight
                clip: true

                ColumnLayout {
                    id: historyColumn

                    width: parent.width
                    spacing: Theme.spacingLg

                    Repeater {
                        model: root.visible ? root.notificationModel.history : []

                        delegate: Rectangle {
                            id: historyEntry

                            required property var modelData

                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(82, historyContent.implicitHeight + 26)
                            radius: Theme.popupRadius
                            color: historyEntry.modelData.urgencyName === "critical" ? Theme.dangerSurface : Theme.surface
                            border.color: historyEntry.modelData.urgencyName === "critical" ? Theme.danger : Theme.popupBorder
                            border.width: Theme.controlBorderWidth

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Theme.notificationAccentWidth
                                color: historyEntry.modelData.urgencyName === "critical" ? Theme.danger : Theme.accent
                                radius: Theme.notificationAccentRadius
                            }

                            ColumnLayout {
                                id: historyContent

                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 12
                                anchors.topMargin: 12
                                anchors.bottomMargin: 12
                                spacing: Theme.tightSpacing

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.listSpacing * 2

                                    Text {
                                        textFormat: Text.PlainText
                                        Layout.fillWidth: true
                                        text: historyEntry.modelData.appName || "Notification"
                                        color: historyEntry.modelData.urgencyName === "critical" ? Theme.danger : Theme.menuActionText
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontCaptionSize
                                        font.bold: true
                                        font.letterSpacing: 0.5
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: NotificationActions.whenShown(historyEntry.modelData.timestamp || Date.now(), today.date)
                                        color: Theme.menuMutedText
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.smallFontSize
                                    }
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    text: historyEntry.modelData.summary || historyEntry.modelData.urgencyName || ""
                                    color: Theme.popupText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyFontSize
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: historyEntry.modelData.body || ""
                                    color: Theme.menuText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.smallFontSize
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
