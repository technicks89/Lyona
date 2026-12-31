import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import "../core/MenuFocus.js" as MenuFocus

pragma ComponentBehavior: Bound

FloatingWindow {
    id: root

    required property var settingsModel
    required property var networkModel
    required property var bluetoothModel
    required property var controlsModel
    required property var powerModel
    required property var powerMenuModel
    required property var defaultsModel
    required property var autostartModel
    required property var appearanceModel
    required property var accessibilityModel
    required property var notificationModel
    required property var panelSettingsModel
    // Optional: a harness without the weather leaves its settings out (S12-20).
    property var weatherModel: null
    required property var updateModel
    required property var systemManagementModel
    // Sync Sprint 1 S1-06 (#270): the shared ClockModel instance, so
    // SystemSettingsPane can show local time beside the timezone row
    // without owning its own timer.
    required property var clock

    title: "dwm settings"
    visible: settingsModel.visible
    screen: settingsModel.targetScreen
    // The screen below the panel, which stays visible (#231): fullscreen put the
    // panel below it. dwm centers it in the area below the panel.
    implicitWidth: root.screen ? root.screen.width : 1180
    implicitHeight: root.screen ? root.screen.height - Theme.panelHeight : 760
    // Both limits at that size (#372): Quickshell applies the implicit size only
    // when the window is first shown, so after its screen rotated Settings kept
    // the old width, with the preview prompt's Keep and Revert off-screen. Qt
    // resizes a window to its limits when they change; dwm re-centers it below
    // the panel.
    minimumSize: Qt.size(implicitWidth, implicitHeight)
    maximumSize: Qt.size(implicitWidth, implicitHeight)
    color: Theme.transparent

    function focusSearch() {
        settingsSearch.forceActiveFocus();
        settingsSearch.cursorPosition = settingsSearch.text.length;
    }

    // Opened again while open (#413): mapped already, so dwm is asked to view
    // its tag and focus it, found by this process and title.
    Connections {
        target: root.settingsModel

        function onBringForwardRequested() {
            Quickshell.execDetached(Commands.stateHelperCommand("focus-shell",
                [Quickshell.processId.toString(), root.title]));
        }
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(root.focusSearch);
        } else if (root.settingsModel.visible) {
            root.settingsModel.close();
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
                    root.settingsModel.close();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    // The rows of the open section, where it has any.
                    event.accepted = MenuFocus.step(content.Window.activeFocusItem || content,
                        event.key === Qt.Key_Down);
                }
            }

            Window.onActiveFocusItemChanged: Qt.callLater(MenuFocus.keep, content)

            ColumnLayout {
                anchors.fill: parent
                spacing: Theme.spacingXl

                LargeSurfaceHeader {
                    Layout.fillWidth: true
                    eyebrow: "Desktop configuration"
                    title: "Settings"
                    subtitle: root.settingsModel.platformName + " / common desktop controls"
                    status: root.settingsModel.busy ? "discovering" : root.settingsModel.discoveryState
                    statusColor: root.settingsModel.discoveryState === "failure" ? Theme.danger : Theme.accent

                    ShellButton {
                        label: root.settingsModel.busy ? "Discovering..." : "Refresh"
                        enabled: !root.settingsModel.busy
                        onActivated: root.settingsModel.refresh()
                    }

                    ShellButton {
                        label: "Close"
                        onActivated: root.settingsModel.close()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.largeSurfaceSearchHeight
                    color: settingsSearch.activeFocus ? Theme.controlFocusFill : Theme.controlNormalFill
                    border.color: settingsSearch.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
                    border.width: settingsSearch.activeFocus ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth
                    radius: Theme.largeSurfaceCardRadius

                    UiText {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: "/"
                        color: settingsSearch.activeFocus ? Theme.menuActionText : Theme.menuMutedText
                        font.bold: true
                    }

                    TextInput {
                        id: settingsSearch

                        anchors.fill: parent
                        anchors.leftMargin: 38
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.controlFocusText
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentText
                        text: root.settingsModel.searchQuery
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.inputFontSize
                        clip: true

                        onTextChanged: root.settingsModel.setSearch(text)

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Down) {
                                root.settingsModel.selectRelative(1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up) {
                                root.settingsModel.selectRelative(-1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.settingsModel.activateSelected();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                root.settingsModel.close();
                                event.accepted = true;
                            }
                        }
                    }

                    UiText {
                        anchors.left: parent.left
                        anchors.leftMargin: 38
                        anchors.verticalCenter: parent.verticalCenter
                        visible: settingsSearch.text.length === 0
                        text: "Search settings sections"
                        color: Theme.menuMutedText
                        font.pixelSize: Theme.inputFontSize
                    }

                    UiText {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: settingsSearch.text.length === 0
                        text: "UP/DOWN NAVIGATE  ENTER SELECT"
                        color: Theme.menuMutedText
                        font.pixelSize: Theme.fontCaptionSize
                        font.bold: true
                        font.letterSpacing: 0.8
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Theme.spacingXl

                    Rectangle {
                        Layout.preferredWidth: Theme.settingsNavWidth
                        Layout.fillHeight: true
                        color: Theme.menuBackground
                        border.color: Theme.popupBorder
                        border.width: Theme.controlBorderWidth
                        radius: Theme.largeSurfaceCardRadius

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Theme.spacingLg
                            spacing: Theme.spacingMd

                            SectionLabel {
                                label: "Sections"
                            }

                            ListView {
                                id: sectionList

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: Theme.spacingXxs
                                model: root.settingsModel.filteredSections

                                delegate: Rectangle {
                                    id: sectionButton

                                    required property int index
                                    required property var modelData
                                    readonly property bool selected: root.settingsModel.selectedSectionId === modelData.id
                                        && !root.settingsModel.shortcutsSelected

                                    width: sectionList.width
                                    height: Math.max(Theme.dp(44),
                                        sectionRow.implicitHeight + Theme.spacingSm)
                                    color: selected ? Theme.menuSelectedBackground
                                        : sectionMouse.containsMouse ? Theme.menuHoverBackground : Theme.transparent
                                    border.color: selected ? Theme.controlSelectedBorder : Theme.transparent
                                    border.width: Theme.controlBorderWidth
                                    radius: Theme.controlRadius

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: parent.height - 14
                                        visible: sectionButton.selected
                                        color: Theme.accentSecondary
                                        radius: 2
                                    }

                                    RowLayout {
                                        id: sectionRow

                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: Theme.spacingMd

                                        UiText {
                                            text: String(sectionButton.index + 1).padStart(2, "0")
                                            color: sectionButton.selected ? Theme.menuSelectedText : sectionMouse.containsMouse ? Theme.menuHoverText : Theme.menuMutedText
                                            font.pixelSize: Theme.fontCaptionSize
                                            font.bold: true
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: Theme.spacingXxs

                                            UiText {
                                                Layout.fillWidth: true
                                                text: sectionButton.modelData.label
                                                color: sectionButton.selected ? Theme.menuSelectedText : sectionMouse.containsMouse ? Theme.menuHoverText : Theme.menuText
                                                font.pixelSize: Theme.fontBodySize
                                                font.bold: sectionButton.selected
                                                elide: Text.ElideRight
                                            }

                                            UiText {
                                                Layout.fillWidth: true
                                                text: sectionButton.modelData.description
                                                color: sectionButton.selected ? Theme.menuSelectedText : sectionMouse.containsMouse ? Theme.menuHoverText : Theme.menuMutedText
                                                font.pixelSize: Theme.fontCaptionSize
                                                elide: Text.ElideRight
                                            }
                                        }

                                        UiText {
                                            visible: sectionButton.selected
                                            text: ">"
                                            color: Theme.menuSelectedText
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: sectionMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.settingsModel.selectSection(sectionButton.modelData.id)
                                    }
                                }

                                UiText {
                                    parent: sectionList
                                    anchors.centerIn: parent
                                    visible: sectionList.count === 0 && !root.settingsModel.shortcutsMatch
                                    text: "No matching sections"
                                    color: Theme.menuMutedText
                                }
                            }

                            // Shortcuts live in the keybind viewer, not a section (#293).
                            Rectangle {
                                id: shortcutsButton

                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.max(Theme.dp(44),
                                    shortcutsColumn.implicitHeight + Theme.spacingSm)
                                readonly property bool selected: root.settingsModel.shortcutsSelected

                                visible: root.settingsModel.shortcutsMatch
                                color: selected ? Theme.menuSelectedBackground
                                    : shortcutsMouse.containsMouse ? Theme.menuHoverBackground : Theme.transparent
                                border.color: Theme.controlSelectedBorder
                                border.width: Theme.controlBorderWidth
                                radius: Theme.controlRadius

                                ColumnLayout {
                                    id: shortcutsColumn

                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: Theme.spacingXxs

                                    UiText {
                                        Layout.fillWidth: true
                                        text: "Keyboard shortcuts"
                                        color: shortcutsButton.selected ? Theme.menuSelectedText
                                            : shortcutsMouse.containsMouse ? Theme.menuHoverText : Theme.menuText
                                        font.pixelSize: Theme.fontBodySize
                                        elide: Text.ElideRight
                                    }

                                    UiText {
                                        Layout.fillWidth: true
                                        text: "Open the keybind viewer (Super+/)"
                                        color: shortcutsButton.selected ? Theme.menuSelectedText
                                            : shortcutsMouse.containsMouse ? Theme.menuHoverText : Theme.menuMutedText
                                        font.pixelSize: Theme.fontCaptionSize
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: shortcutsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.settingsModel.openShortcuts()
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.menuBackground
                        border.color: Theme.popupBorder
                        border.width: Theme.controlBorderWidth
                        radius: Theme.largeSurfaceCardRadius

                        ColumnLayout {
                            id: sectionContent

                            anchors.fill: parent
                            anchors.margins: Theme.spacingLg
                            spacing: Theme.spacingMd

                            RowLayout {
                                id: sectionHeader

                                Layout.fillWidth: true
                                spacing: Theme.spacingLg

                                UiText {
                                    text: root.settingsModel.selectedSection().label
                                    color: Theme.popupText
                                    font.pixelSize: Theme.fontTitleSize
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                UiText {
                                    Layout.fillWidth: true
                                    text: root.settingsModel.selectedSection().description
                                    color: Theme.menuMutedText
                                    font.pixelSize: Theme.fontBodySmallSize
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                color: Theme.popupBorder
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "displays"
                                dataLoading: root.settingsModel.displaysLoading
                                windowVisible: root.visible
                                sourceComponent: DisplaySettingsPane {
                                    settingsModel: root.settingsModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "input"
                                dataLoading: root.settingsModel.inputLoading
                                windowVisible: root.visible
                                sourceComponent: InputSettingsPane {
                                    settingsModel: root.settingsModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "network"
                                dataLoading: root.networkModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: NetworkSettingsPane {
                                    networkModel: root.networkModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "bluetooth"
                                dataLoading: root.bluetoothModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: BluetoothSettingsPane {
                                    bluetoothModel: root.bluetoothModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "audio"
                                dataLoading: root.controlsModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: AudioSettingsPane {
                                    controlsModel: root.controlsModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "power"
                                dataLoading: root.powerModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: PowerSettingsPane {
                                    powerModel: root.powerModel
                                    powerMenuModel: root.powerMenuModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "fingerprint"
                                dataLoading: root.settingsModel.fingerprintLoading
                                windowVisible: root.visible
                                sourceComponent: FingerprintSettingsPane {
                                    fingerprintModel: root.settingsModel.fingerprintModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "defaults"
                                dataLoading: root.defaultsModel.initialLoading || root.autostartModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: DefaultsSettingsPane {
                                    defaultsModel: root.defaultsModel
                                    autostartModel: root.autostartModel
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "appearance"
                                dataLoading: root.appearanceModel.initialLoading || root.accessibilityModel.initialLoading
                                    || root.panelSettingsModel.initialLoading || root.notificationModel.initialLoading
                                    || root.settingsModel.capabilitiesLoading
                                windowVisible: root.visible
                                sourceComponent: AppearanceSettingsPane {
                                    appearanceModel: root.appearanceModel
                                    accessibilityModel: root.accessibilityModel
                                    notificationModel: root.notificationModel
                                    notificationCapability: root.settingsModel.capabilityById(
                                        "accessibility-notifications")
                                    panelSettingsModel: root.panelSettingsModel
                                    layoutModel: root.settingsModel.layoutSettingsModel
                                    weatherModel: root.weatherModel
                                    capabilities: root.settingsModel.capabilitiesForSection("appearance")
                                        .filter(function(capability) {
                                            // These three are drawn by the pane itself;
                                            // leaving them here would list each twice.
                                            return capability.id !== "themes"
                                                && capability.id !== "wallpaper"
                                                && capability.id !== "toolkit";
                                        })
                                }
                            }

                            DeferredSettingsPane {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                selected: root.settingsModel.selectedSectionId === "system"
                                dataLoading: root.systemManagementModel.initialLoading || root.updateModel.initialLoading
                                windowVisible: root.visible
                                sourceComponent: SystemSettingsPane {
                                    clockText: root.clock.settingsText
                                    updateModel: root.updateModel
                                    systemManagementModel: root.systemManagementModel
                                    capabilities: root.settingsModel.capabilitiesForSection("system")
                                }
                            }

                            ListView {
                                id: capabilityList

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                visible: root.settingsModel.selectedSectionId !== "displays"
                                    && root.settingsModel.selectedSectionId !== "input"
                                    && root.settingsModel.selectedSectionId !== "network"
                                    && root.settingsModel.selectedSectionId !== "bluetooth"
                                    && root.settingsModel.selectedSectionId !== "audio"
                                    && root.settingsModel.selectedSectionId !== "power"
                                    && root.settingsModel.selectedSectionId !== "fingerprint"
                                    && root.settingsModel.selectedSectionId !== "defaults"
                                    && root.settingsModel.selectedSectionId !== "appearance"
                                    && root.settingsModel.selectedSectionId !== "system"
                                clip: true
                                spacing: Theme.spacingSm
                                model: root.settingsModel.capabilitiesForSection(root.settingsModel.selectedSectionId)

                                delegate: Rectangle {
                                    id: capabilityCard

                                    required property var modelData
                                    readonly property color stateColor: Theme.statusColor(modelData.status)

                                    width: capabilityList.width
                                    height: Math.max(68, cardColumn.implicitHeight + 12)
                                    color: Theme.controlNormalFill
                                    border.color: Theme.controlNormalBorder
                                    border.width: Theme.controlBorderWidth
                                    radius: Theme.largeSurfaceCardRadius

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: 4
                                        color: capabilityCard.stateColor
                                        radius: 2
                                    }

                                    ColumnLayout {
                                        id: cardColumn

                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        anchors.topMargin: 6
                                        anchors.bottomMargin: 6
                                        spacing: Theme.spacingXs

                                        RowLayout {
                                            Layout.fillWidth: true

                                            UiText {
                                                Layout.fillWidth: true
                                                text: capabilityCard.modelData.label
                                                color: Theme.controlNormalText
                                                font.pixelSize: Theme.fontBodySize
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }

                                            Rectangle {
                                                implicitWidth: capabilityStatus.implicitWidth + (Theme.controlPaddingX * 2)
                                                implicitHeight: Theme.pillHeight
                                                color: Theme.transparent
                                                border.color: capabilityCard.stateColor
                                                border.width: Theme.controlBorderWidth
                                                radius: Theme.pillRadius

                                                UiText {
                                                    id: capabilityStatus
                                                    anchors.centerIn: parent
                                                    text: capabilityCard.modelData.status.toUpperCase()
                                                    color: capabilityCard.stateColor
                                                    font.pixelSize: Theme.fontCaptionSize
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        UiText {
                                            Layout.fillWidth: true
                                            text: capabilityCard.modelData.detail
                                            color: Theme.menuText
                                            font.pixelSize: Theme.fontBodySmallSize
                                            wrapMode: Text.WordWrap
                                        }

                                        UiText {
                                            Layout.fillWidth: true
                                            text: capabilityCard.modelData.capabilityClass.toUpperCase()
                                                + " / " + capabilityCard.modelData.provider
                                            color: Theme.menuMutedText
                                            font.pixelSize: Theme.fontCaptionSize
                                            font.letterSpacing: 0.5
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                UiText {
                                    parent: capabilityList
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 20
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: capabilityList.count === 0
                                    text: root.settingsModel.discoveryState === "loading"
                                        ? "Discovering capabilities..."
                                        : root.settingsModel.discoveryState === "failure"
                                            ? root.settingsModel.message
                                            : "No capabilities reported for this section"
                                    color: root.settingsModel.discoveryState === "failure" ? Theme.danger : Theme.menuMutedText
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                            }

                            UiText {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.ceil(Theme.fontBodySmallSize * 1.5)
                                text: root.settingsModel.message
                                color: root.settingsModel.discoveryState === "failure" ? Theme.danger : Theme.menuMutedText
                                font.pixelSize: Theme.fontBodySmallSize
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                UiText {
                    Layout.fillWidth: true
                    text: "PREVIEWS REVERT AUTOMATICALLY UNLESS EXPLICITLY KEPT"
                    color: Theme.menuMutedText
                    font.pixelSize: Theme.fontCaptionSize
                    font.bold: true
                    font.letterSpacing: 0.7
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
