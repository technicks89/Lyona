import QtQuick
import QtQuick.Layouts
import qs.core
import "../core/MenuFocus.js" as MenuFocus

pragma ComponentBehavior: Bound

ClickAwayPopup {
    id: root

    required property var bluetoothModel
    required property var panelWindow

    readonly property int cardWidth: Theme.dp(360)
    readonly property int cardHeight: Theme.dp(420)

    open: panelWindow !== null && panelWindow.screen !== null && bluetoothModel.visible
    targetWindow: panelWindow
    popupWidth: cardWidth
    popupHeight: cardHeight
    popupX: panelWindow
        ? Math.max(Theme.rowSpacing, panelWindow.width - cardWidth - Theme.rowSpacing)
        : Theme.rowSpacing
    popupY: Theme.panelHeight
    onDismissed: bluetoothModel.close()

    onVisibleChanged: {
        if (visible) Qt.callLater(function() { content.forceActiveFocus(); });
        else root.bluetoothModel.close();
    }

    ShellSurface {
        id: content

        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                root.bluetoothModel.close();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                MenuFocus.step(content.Window.activeFocusItem || content, event.key === Qt.Key_Down);
                event.accepted = true;
            }
        }

        Window.onActiveFocusItemChanged: Qt.callLater(MenuFocus.keep, content)

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            PanelHero {
                Layout.fillWidth: true
                iconText: "󰂯"
                iconColor: root.bluetoothModel.powered ? Theme.popupText : Theme.menuMutedText
                title: "Bluetooth"
                subtitle: root.bluetoothModel.statusText

                ShellButton {
                    label: root.bluetoothModel.scanning ? "Scanning..." : "Scan"
                    enabled: !root.bluetoothModel.scanning && root.bluetoothModel.powered && root.bluetoothModel.actionsAvailable
                        && !root.bluetoothModel.busy
                    onActivated: root.bluetoothModel.refresh(true)
                }

                PanelToggleSwitch {
                    readonly property bool menuItem: true
                    checked: root.bluetoothModel.powered
                    busy: root.bluetoothModel.busy
                    enabled: root.bluetoothModel.available && root.bluetoothModel.actionsAvailable
                    accessibleName: "Bluetooth power"
                    accessibleDescription: "Turn the Bluetooth adapter on or off"
                    onToggled: root.bluetoothModel.action("bluetooth-power", [checked ? "off" : "on"])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.bluetoothModel.message.length > 0

                UiText {
                    Layout.fillWidth: true
                    text: root.bluetoothModel.message
                    color: root.bluetoothModel.actionFailed ? Theme.danger : Theme.menuMutedText
                    wrapMode: Text.WordWrap
                }

                ShellButton {
                    // One of the rows Up and Down go through (MenuFocus.js).
                    readonly property bool menuItem: true
                    visible: root.bluetoothModel.canCancel
                    label: "Cancel"
                    accessibleDescription: "Stop pairing with the device"
                    onActivated: root.bluetoothModel.cancelPairing()
                }
            }

            PanelSeparator {}

            SectionLabel { label: "Devices" }

            MenuList {
                rowKey: "address"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Theme.listSpacing
                model: root.visible ? root.bluetoothModel.devices : []

                delegate: Rectangle {
                    id: deviceRow

                    required property var modelData
                    width: ListView.view.width
                    height: Math.max(Theme.dp(58), deviceContent.implicitHeight + Theme.dp(20))
                    radius: Theme.smallRadius
                    color: deviceMouse.containsMouse ? Theme.controlHoverFill : Theme.controlNormalFill
                    border.color: deviceMouse.containsMouse ? Theme.controlHoverBorder : Theme.controlNormalBorder
                    border.width: Theme.controlBorderWidth

                    RowLayout {
                        id: deviceContent

                        anchors.fill: parent
                        anchors.margins: Theme.dp(10)
                        ColumnLayout {
                            Layout.fillWidth: true

                            UiText {
                                Layout.fillWidth: true
                                text: deviceRow.modelData.name.length > 0 ? deviceRow.modelData.name : deviceRow.modelData.address
                                color: Theme.readableText(Theme.textStrong, String(deviceRow.color))
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            UiText {
                                Layout.fillWidth: true
                                text: deviceRow.modelData.connected ? "Connected"
                                    : deviceRow.modelData.paired ? "Paired" : deviceRow.modelData.address
                                color: Theme.readableText(Theme.menuMutedText, String(deviceRow.color))
                                font.pixelSize: Theme.fontCaptionSize
                                elide: Text.ElideRight
                            }
                        }
                        ShellButton {
                            // One of the rows Up and Down go through (MenuFocus.js).
                            readonly property bool menuItem: true
                            label: deviceRow.modelData.connected ? "Disconnect" : (deviceRow.modelData.paired ? "Connect" : "Pair")
                            enabled: root.bluetoothModel.actionsAvailable && !root.bluetoothModel.busy
                            onActivated: root.bluetoothModel.action(deviceRow.modelData.connected ? "bluetooth-disconnect" : (deviceRow.modelData.paired ? "bluetooth-connect" : "bluetooth-pair"), [deviceRow.modelData.address])
                        }
                    }

                    MouseArea {
                        id: deviceMouse
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        hoverEnabled: true
                    }
                }
            }

            UiText {
                Layout.fillWidth: true
                visible: root.bluetoothModel.devices.length === 0
                text: root.bluetoothModel.scanning ? "Looking for devices..."
                    : root.bluetoothModel.powered ? "No Bluetooth devices found" : "Turn Bluetooth on to scan"
                color: Theme.menuMutedText
                wrapMode: Text.WordWrap
            }
        }
    }
}
