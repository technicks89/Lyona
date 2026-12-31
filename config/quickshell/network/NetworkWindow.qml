import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "../core/MenuFocus.js" as MenuFocus

pragma ComponentBehavior: Bound

ClickAwayPopup {
    id: root

    required property var networkModel
    required property var panelWindow

    readonly property int cardWidth: Theme.dp(620)
    readonly property int cardHeight: Theme.dp(680)
    readonly property int edgeMargin: Theme.rowSpacing

    open: panelWindow !== null && panelWindow.screen !== null
        && networkModel.visible && !networkModel.promptVisible
    wantsKeyboard: !networkModel.promptVisible
    targetWindow: panelWindow
    popupWidth: cardWidth
    popupHeight: cardHeight
    popupX: panelWindow ? Math.max(edgeMargin, panelWindow.width - cardWidth - edgeMargin) : edgeMargin
    popupY: Theme.panelHeight
    onDismissed: networkModel.close()

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(function() {
                content.forceActiveFocus();
            });
        }
    }

    ShellSurface {
        id: content

        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                if (root.networkModel.hiddenPromptVisible) {
                    root.networkModel.cancelHiddenPrompt();
                } else if (root.networkModel.wifiPasswordPromptVisible) {
                    root.networkModel.cancelWifiPasswordPrompt();
                } else {
                    root.networkModel.close();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                MenuFocus.step(content.Window.activeFocusItem || content, event.key === Qt.Key_Down);
                event.accepted = true;
            }
        }

        Window.onActiveFocusItemChanged: Qt.callLater(MenuFocus.keep, content)

        ColumnLayout {
            anchors.fill: parent
            enabled: !root.networkModel.promptVisible
            spacing: Theme.popupSpacing

            PanelHero {
                Layout.fillWidth: true
                // Unavailable too when the text names the missing service (#292).
                iconText: root.networkModel.providerState === "unavailable"
                    || root.networkModel.linkState !== "connected" ? "󰤭" : "󰤨"
                iconColor: root.networkModel.providerState === "unavailable"
                    || root.networkModel.linkState === "unavailable"
                    ? Theme.menuMutedText : Theme.popupText
                title: "Network"
                subtitle: root.networkModel.statusText

                ShellButton {
                    label: root.networkModel.scanning ? "Scanning..." : "Scan"
                    enabled: !root.networkModel.busy && !root.networkModel.scanning
                    onActivated: root.networkModel.refresh(true)
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.networkModel.message.length > 0
                text: root.networkModel.message
                color: root.networkModel.actionFailed ? Theme.danger : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            PanelSeparator {}

            SectionLabel {
                label: "Active"
            }

            MenuList {
                rowKey: "uuid"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(150, Math.max(42, contentHeight))
                spacing: Theme.listSpacing
                model: root.visible ? root.networkModel.activeConnections : []

                delegate: NetworkProfileRow {
                    required property var modelData

                    width: ListView.view.width
                    profile: modelData
                    active: true
                    actionsEnabled: root.networkModel.actionsAvailable && !root.networkModel.busy
                    onDisconnectRequested: device => root.networkModel.disconnectDevice(device)
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.networkModel.activeConnections.length === 0
                text: "No active connections"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
            }

            SectionLabel {
                label: "Wi-Fi"
            }

            MenuList {
                rowKey: "bssid"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(220, Math.max(64, contentHeight))
                spacing: Theme.listSpacing
                model: root.visible ? root.networkModel.wifiNetworks : []

                delegate: NetworkWifiRow {
                    required property int index
                    required property var modelData

                    width: ListView.view.width
                    network: modelData
                    selected: index === root.networkModel.selectedWifiIndex
                    busy: root.networkModel.busy
                    actionsEnabled: root.networkModel.actionsAvailable
                    delegated: !root.networkModel.supportsFixedWifiSecurity(modelData.security)
                    onSelectedRequested: root.networkModel.selectWifi(index)
                    onConnectRequested: network => {
                        root.networkModel.selectWifi(index);
                        root.networkModel.connectWifi(network);
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.networkModel.wifiNetworks.length === 0
                text: root.networkModel.scanning ? "Looking for Wi-Fi networks..." : "No visible Wi-Fi networks"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
            }

            // A network that does not broadcast its name (#471).
            ShellButton {
                objectName: "joinHiddenButton"
                readonly property bool menuItem: true
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                label: "Join Hidden Network..."
                compact: false
                enabled: root.networkModel.actionsAvailable && !root.networkModel.busy
                onActivated: root.networkModel.openHiddenPrompt()
            }

            SectionLabel {
                label: "Saved"
            }

            MenuList {
                rowKey: "uuid"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Theme.listSpacing
                model: root.visible ? root.networkModel.savedProfiles : []

                delegate: NetworkProfileRow {
                    required property var modelData

                    width: ListView.view.width
                    profile: modelData
                    active: false
                    actionsEnabled: root.networkModel.actionsAvailable && !root.networkModel.busy
                    onConnectRequested: profile => root.networkModel.connectProfile(profile)
                }
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: root.networkModel.savedProfiles.length === 0
                text: "No saved Ethernet, Wi-Fi, or VPN profiles"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.smallFontSize
            }

            ShellButton {
                readonly property bool menuItem: true
                Layout.fillWidth: true
                Layout.preferredHeight: root.networkModel.editorAvailable ? 36 : 0
                visible: root.networkModel.editorAvailable
                label: "Edit Connections"
                compact: false
                onActivated: root.networkModel.openEditor()
            }
        }

        HiddenWifiPrompt {
            networkModel: root.networkModel
            screen: root.panelWindow ? root.panelWindow.screen : null
            onVisibleChanged: if (!visible && root.visible) Qt.callLater(function() { content.forceActiveFocus(); })
        }

        FloatingWindow {
            id: passwordPrompt

            property bool revealPassword: false

            title: "dwm network password"
            screen: root.panelWindow ? root.panelWindow.screen : null
            visible: root.networkModel.wifiPasswordPromptVisible
                && root.networkModel.wifiPasswordPromptOrigin === "panel"
            implicitWidth: Math.min(Theme.dp(440), screen ? screen.width : Theme.dp(440))
            implicitHeight: Math.min(Math.max(Theme.dp(210),
                passwordColumn.implicitHeight + Theme.sectionSpacing * 2),
                screen ? screen.height : Theme.dp(210))
            color: Theme.transparent

            onClosed: root.networkModel.cancelWifiPasswordPrompt()

            onVisibleChanged: {
                if (visible) {
                    revealPassword = false;
                    Qt.callLater(function() {
                        wifiPasswordInput.forceActiveFocus();
                    });
                } else if (root.visible) {
                    Qt.callLater(function() {
                        content.forceActiveFocus();
                    });
                }
            }

            Rectangle {
                anchors.fill: parent
                focus: true
                color: Theme.popupBackground
                border.color: Theme.popupBorder
                border.width: Theme.controlBorderWidth
                radius: Theme.radius

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                        root.networkModel.cancelWifiPasswordPrompt();
                        event.accepted = true;
                    }
                }

                Flickable {
                    id: passwordViewport
                    objectName: "passwordViewport"
                    anchors.fill: parent
                    anchors.margins: Theme.sectionSpacing
                    // A large desktop text scale can make the form taller than the
                    // screen; scroll rather than push the buttons off-screen.
                    contentWidth: Math.max(width, Theme.dp(440) - Theme.sectionSpacing * 2)
                    contentHeight: Math.max(height, passwordColumn.implicitHeight)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.AutoFlickIfNeeded

                    ColumnLayout {
                        id: passwordColumn

                        width: passwordViewport.contentWidth
                        height: passwordViewport.contentHeight
                        spacing: Theme.popupSpacing

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: {
                                const network = root.networkModel.wifiPromptNetwork;
                                return network ? "Connect to " + network.ssid : "Connect to Wi-Fi";
                            }
                            color: Theme.textStrong
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.titleFontSize
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: root.networkModel.wifiPromptMessage.length > 0
                                ? "Not connected: " + root.networkModel.wifiPromptMessage + "."
                                : "Enter the network password."
                            color: root.networkModel.wifiPromptMessage.length > 0 ? Theme.danger : Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.smallFontSize
                            wrapMode: Text.WordWrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(Theme.dp(44), Theme.inputFontSize + Theme.dp(20))
                            spacing: Theme.rowSpacing

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: Theme.controlNormalFill
                                border.color: wifiPasswordInput.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
                                border.width: wifiPasswordInput.activeFocus
                                    ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth
                                radius: Theme.radius

                                TextInput {
                                    id: wifiPasswordInput

                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.rowSpacing
                                    anchors.rightMargin: Theme.rowSpacing
                                    text: root.networkModel.wifiPassword
                                    echoMode: passwordPrompt.revealPassword ? TextInput.Normal : TextInput.Password
                                    color: Theme.textStrong
                                    selectionColor: Theme.accent
                                    selectedTextColor: Theme.accentText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.inputFontSize
                                    clip: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    enabled: !root.networkModel.busy

                                    onTextChanged: root.networkModel.wifiPassword = text
                                    Keys.onPressed: function(event) {
                                        if (event.key === Qt.Key_Escape) {
                                            root.networkModel.cancelWifiPasswordPrompt();
                                            event.accepted = true;
                                        }
                                    }
                                    onAccepted: {
                                        if (text.length > 0) {
                                            root.networkModel.connectSelectedWifi();
                                        }
                                    }
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    anchors.left: parent.left
                                    anchors.leftMargin: Theme.rowSpacing
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: wifiPasswordInput.text.length === 0
                                    text: "Password"
                                    color: Theme.placeholder
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.inputFontSize
                                }
                            }

                            ShellButton {
                                Layout.preferredWidth: Math.max(Theme.dp(62), implicitWidth)
                                Layout.fillHeight: true
                                label: passwordPrompt.revealPassword ? "Hide" : "Show"
                                enabled: !root.networkModel.busy
                                onActivated: {
                                    passwordPrompt.revealPassword = !passwordPrompt.revealPassword;
                                    wifiPasswordInput.forceActiveFocus();
                                }
                            }
                        }

                        Item {
                            Layout.fillHeight: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.rowSpacing

                            Item {
                                Layout.fillWidth: true
                            }

                            ShellButton {
                                Layout.preferredWidth: implicitWidth
                                Layout.preferredHeight: Theme.buttonHeight
                                label: "Cancel"
                                enabled: !root.networkModel.busy
                                onActivated: root.networkModel.cancelWifiPasswordPrompt()
                            }

                            ShellButton {
                                Layout.preferredWidth: implicitWidth
                                Layout.preferredHeight: Theme.buttonHeight
                                label: "Connect"
                                enabled: !root.networkModel.busy && wifiPasswordInput.text.length > 0
                                onActivated: root.networkModel.connectSelectedWifi()
                            }
                        }
                    }
                }
            }
        }
    }
}
