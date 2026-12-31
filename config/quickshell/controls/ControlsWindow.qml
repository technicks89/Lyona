import QtQuick
import QtQuick.Layouts
import qs.core
import "../core/MenuFocus.js" as MenuFocus

pragma ComponentBehavior: Bound

ClickAwayPopup {
    id: root

    required property var controlsModel
    required property var panelWindow

    readonly property int cardWidth: Theme.dp(360)
    readonly property int cardHeight: Math.max(Theme.dp(560), audioColumn.implicitHeight + Theme.popupPadding * 2)
    readonly property int edgeMargin: Theme.rowSpacing
    readonly property int contentSpacing: Theme.popupSpacing
    readonly property int rowSpacing: Theme.rowSpacing
    readonly property int actionButtonHeight: Theme.compactButtonHeight
    readonly property int volumeControlHeight: Theme.dp(46)
    readonly property int volumePercentWidth: Theme.dp(42)
    readonly property int muteButtonWidth: Theme.dp(84)
    readonly property int outputDeviceRowHeight: Theme.dp(34)

    open: panelWindow !== null && panelWindow.screen !== null && controlsModel.visible
    targetWindow: panelWindow
    popupWidth: cardWidth
    popupHeight: cardHeight
    popupX: panelWindow ? Math.max(edgeMargin, panelWindow.width - cardWidth - edgeMargin) : edgeMargin
    popupY: Theme.panelHeight
    onDismissed: controlsModel.close()

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(function() {
                content.forceActiveFocus();
            });
        } else {
            root.controlsModel.close();
        }
    }

    ShellSurface {
        id: content

        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                root.controlsModel.close();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                MenuFocus.step(content.Window.activeFocusItem || content, event.key === Qt.Key_Down);
                event.accepted = true;
            }
        }

        // An action disables what it was started from while it runs, which then
        // gets the keyboard back.
        property Item heldItem: null
        Window.onActiveFocusItemChanged: {
            const focused = content.Window.activeFocusItem;
            if (focused && focused !== content && focused.activeFocusOnTab) content.heldItem = focused;
            Qt.callLater(MenuFocus.keep, content);
        }
        Connections {
            target: root.controlsModel

            function onBusyChanged() {
                if (!root.controlsModel.busy) Qt.callLater(content.restoreKeyboard);
            }
        }
        function restoreKeyboard() {
            if (content.activeFocus && content.Window.activeFocusItem === content && content.heldItem
                    && content.heldItem.enabled)
                content.heldItem.forceActiveFocus();
        }

        ColumnLayout {
            id: audioColumn
            anchors.fill: parent
            spacing: root.contentSpacing

            PanelHero {
                Layout.fillWidth: true
                iconText: root.controlsModel.volumeMuted ? "󰝟" : "󰕾"
                title: "Audio"
                subtitle: root.controlsModel.volumeDisplayText

                ShellButton {
                    label: "Refresh"
                    onActivated: root.controlsModel.refresh()
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.controlsModel.message.length > 0
                text: root.controlsModel.message
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
                elide: Text.ElideRight
            }

            PanelSeparator {}

            SectionLabel {
                label: "Volume"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: root.rowSpacing

                PanelSlider {
                    id: volumeSlider

                    // One of the rows Up and Down go through (MenuFocus.js).
                    readonly property bool menuItem: true
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.volumeControlHeight
                    value: root.controlsModel.volumePercent
                    muted: root.controlsModel.volumeMuted
                    enabled: !root.controlsModel.busy
                    onValueCommitted: value => root.controlsModel.volumeSet(Math.round(value))
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.preferredWidth: root.volumePercentWidth
                    text: Math.round(volumeSlider.dragging ? volumeSlider.liveValue : root.controlsModel.volumePercent) + "%"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.panelFontSize
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                    verticalAlignment: Text.AlignVCenter
                }

                ControlsActionButton {
                    readonly property bool menuItem: true
                    Layout.preferredWidth: root.muteButtonWidth
                    Layout.preferredHeight: root.volumeControlHeight
                    label: root.controlsModel.volumeMuted ? "Unmute" : "Mute"
                    enabled: !root.controlsModel.busy
                    onActivated: root.controlsModel.volumeToggleMute()
                }
            }

            SectionLabel {
                label: "Output"
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.controlsModel.outputDevices.length === 0
                text: "OUTPUT unavailable"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.panelFontSize
                font.bold: true
                elide: Text.ElideRight
            }

            MenuList {
                rowKey: "name"
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                spacing: Theme.compactSpacing
                visible: root.controlsModel.outputDevices.length > 0
                model: root.visible ? root.controlsModel.outputDevices : []

                delegate: Rectangle {
                    id: outputDeviceRow

                    required property var modelData
                    readonly property bool menuItem: true

                    function choose() {
                        if (!root.controlsModel.busy && !outputDeviceRow.modelData.isDefault)
                            root.controlsModel.outputSetDefault(outputDeviceRow.modelData.name);
                    }

                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: outputDeviceRow.modelData.description
                    Accessible.checked: outputDeviceRow.modelData.isDefault
                    Accessible.onPressAction: outputDeviceRow.choose()
                    Keys.onPressed: event => {
                        if (event.isAutoRepeat) return;
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            outputDeviceRow.choose();
                            event.accepted = true;
                        }
                    }

                    width: ListView.view.width
                    height: root.outputDeviceRowHeight
                    radius: Theme.radius
                    color: outputDeviceRow.modelData.isDefault ? Theme.controlSelectedFill
                        : outputMouse.containsMouse && !root.controlsModel.busy ? Theme.controlHoverFill : Theme.controlNormalFill
                    border.color: outputDeviceRow.activeFocus ? Theme.controlFocusBorder
                        : outputDeviceRow.modelData.isDefault ? Theme.controlSelectedBorder
                        : outputMouse.containsMouse ? Theme.controlHoverBorder : Theme.controlNormalBorder
                    border.width: outputDeviceRow.activeFocus ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: root.rowSpacing

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: outputDeviceRow.modelData.description
                            color: Theme.readableText(Theme.text, String(outputDeviceRow.color))
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.panelFontSize
                            font.bold: outputDeviceRow.modelData.isDefault
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.preferredWidth: Theme.dp(58)
                            text: outputDeviceRow.modelData.isDefault ? "Default" : "Set"
                            color: Theme.readableText(outputDeviceRow.modelData.isDefault ? Theme.controlSelectedText : Theme.textMuted, String(outputDeviceRow.color))
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.smallFontSize
                            font.bold: true
                            horizontalAlignment: Text.AlignRight
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: outputMouse

                        anchors.fill: parent
                        enabled: !root.controlsModel.busy && !outputDeviceRow.modelData.isDefault
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: outputDeviceRow.choose()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: root.rowSpacing

                SectionLabel {
                    label: "Microphone"
                }

                Text {
                    textFormat: Text.PlainText
                    text: root.controlsModel.micText
                    color: root.controlsModel.micText === "MIC muted" ? Theme.danger : Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.panelFontSize
                    font.bold: true
                }
            }

            PanelSeparator {}

            SectionLabel {
                label: "Media"
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.dp(54)
                color: Theme.controlNormalFill
                radius: Theme.radius
                border.color: Theme.controlNormalBorder
                border.width: Theme.controlBorderWidth

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: Theme.compactSpacing

                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: root.controlsModel.mediaText
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.panelFontSize
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        visible: root.controlsModel.mediaPlayer.length > 0
                        text: root.controlsModel.mediaPlayer
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.listSpacing * 2

                ControlsActionButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.actionButtonHeight
                    readonly property bool menuItem: true
                    label: "Previous"
                    enabled: !root.controlsModel.busy && root.controlsModel.mediaPlayer.length > 0
                    onActivated: root.controlsModel.mediaPrevious()
                }

                ControlsActionButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.actionButtonHeight
                    readonly property bool menuItem: true
                    label: "Play/Pause"
                    enabled: !root.controlsModel.busy && root.controlsModel.mediaPlayer.length > 0
                    onActivated: root.controlsModel.mediaPlayPause()
                }

                ControlsActionButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.actionButtonHeight
                    readonly property bool menuItem: true
                    label: "Next"
                    enabled: !root.controlsModel.busy && root.controlsModel.mediaPlayer.length > 0
                    onActivated: root.controlsModel.mediaNext()
                }
            }
        }
    }
}
