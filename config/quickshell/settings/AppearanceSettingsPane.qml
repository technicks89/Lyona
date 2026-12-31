import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import qs.core

pragma ComponentBehavior: Bound

Flickable {
    id: root
    objectName: "appearanceSettingsPane"

    required property var appearanceModel
    required property var accessibilityModel
    required property var notificationModel
    required property var notificationCapability
    required property var panelSettingsModel
    required property var layoutModel
    // The panel weather's settings (Sync Sprint 12 S12-20); absent in harnesses.
    property var weatherModel: null
    required property var capabilities
    property string selectedThemeId: ""
    property string selectedWallpaperPath: ""
    property string selectedWallpaperFit: "fill"
    property string selectedFontFamily: "MesloLGS Nerd Font Mono"
    property real selectedFontScale: 1.0
    readonly property var selectedTheme: root.appearanceModel.themeById(root.selectedThemeId)
    // What the user has picked but not yet applied, per capability. Kept
    // separate from the saved selection so a half-made choice survives the
    // status refreshes that arrive while the pane is open.
    property var selectedToolkit: ({})
    property var syncedToolkit: ({})
    readonly property bool appearanceBusy: root.appearanceModel.busy
        || root.appearanceModel.wallpaper.busy || root.appearanceModel.font.busy
        || root.appearanceModel.toolkit.busy
    readonly property bool toolkitControlsBusy: root.appearanceBusy
        || root.appearanceModel.toolkit.statusBusy
    readonly property bool wallpaperControlsBusy: root.appearanceBusy
        || root.appearanceModel.wallpaper.statusBusy
    readonly property bool wallpaperPreviewControlsBusy: root.appearanceBusy
        || root.appearanceModel.wallpaper.previewActionBusy
    readonly property bool fontControlsBusy: root.appearanceBusy || root.appearanceModel.font.statusBusy
        || root.appearanceModel.wallpaper.statusBusy
    // accessibility-contrast, accessibility-reduced-motion, and
    // accessibility-notifications now have their own dedicated controls
    // above; showing them again as generic read-only cards would be
    // redundant.
    readonly property var additionalCapabilities: root.capabilities.filter(function(capability) {
        return capability.id !== "accessibility-contrast"
            && capability.id !== "accessibility-reduced-motion"
            && capability.id !== "accessibility-notifications";
    })
    contentWidth: width
    contentHeight: content.implicitHeight
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    Controls.ScrollBar.vertical: Controls.ScrollBar {}
    clip: true

    function displayName(value) {
        if (!value || value.length === 0) return "Unknown";
        return value.charAt(0).toUpperCase() + value.substring(1).replace(/-/g, " ");
    }

    function ensureSelection() {
        if (root.appearanceModel.themeById(root.selectedThemeId)) return;
        let preferred = root.appearanceModel.activeTheme;
        if (!root.appearanceModel.themeById(preferred))
            preferred = root.appearanceModel.resolvedTheme;
        if (root.appearanceModel.themeById(preferred)) root.selectedThemeId = preferred;
        else if (root.appearanceModel.themes.length > 0)
            root.selectedThemeId = root.appearanceModel.themes[0].id;
    }

    function ensureWallpaperSelection() {
        for (const candidate of root.appearanceModel.wallpaper.candidates) {
            if (candidate.token === root.selectedWallpaperPath) return;
        }
        const preferred = root.appearanceModel.wallpaper.path;
        for (const candidate of root.appearanceModel.wallpaper.candidates) {
            if (candidate.token === preferred) {
                root.selectedWallpaperPath = preferred;
                root.selectedWallpaperFit = root.appearanceModel.wallpaper.fit;
                return;
            }
        }
        if (root.appearanceModel.wallpaper.candidates.length > 0)
            root.selectedWallpaperPath = root.appearanceModel.wallpaper.candidates[0].token;
        else root.selectedWallpaperPath = "";
        if (root.appearanceModel.wallpaper.validWallpaperFit(root.appearanceModel.wallpaper.fit))
            root.selectedWallpaperFit = root.appearanceModel.wallpaper.fit;
    }

    function wallpaperSelectionAvailable() {
        for (const candidate of root.appearanceModel.wallpaper.candidates) {
            if (candidate.token === root.selectedWallpaperPath) return true;
        }
        return false;
    }

    function wallpaperEmptyDetail() {
        if (!root.appearanceModel.inventoryParsed
                || root.appearanceModel.inventoryProviderState === "unavailable")
            return root.appearanceModel.inventoryProviderDetail;
        const selection = root.appearanceModel.inventorySelections.wallpaper;
        if (!selection) return "Wallpaper inventory did not return a selection record";
        if (selection.state === "unavailable"
                || selection.detail === "Wallpaper candidate discovery did not complete")
            return selection.detail;
        let detail = "No supported images were found in ~/Pictures/backgrounds.";
        if (selection.state !== "available") detail += " " + selection.detail + ".";
        if (root.appearanceModel.inventoryWatchState === "available")
            return detail + " Add an AVIF, BMP, GIF, JPEG, PNG, SVG, or WebP image and this list will update while Appearance is open.";
        return detail + " " + root.appearanceModel.inventoryWatchDetail
            + ". Add an image, then use Refresh to update this list.";
    }

    function syncWallpaperSelection() {
        const preferred = root.appearanceModel.wallpaper.path;
        for (const candidate of root.appearanceModel.wallpaper.candidates) {
            if (candidate.token === preferred) {
                root.selectedWallpaperPath = preferred;
                if (root.appearanceModel.wallpaper.validWallpaperFit(root.appearanceModel.wallpaper.fit))
                    root.selectedWallpaperFit = root.appearanceModel.wallpaper.fit;
                return;
            }
        }
        root.ensureWallpaperSelection();
    }

    function syncFontSelection() {
        if (root.appearanceModel.font.family.length > 0)
            root.selectedFontFamily = root.appearanceModel.font.family;
        if (root.appearanceModel.font.scale >= 0.8 && root.appearanceModel.font.scale <= 1.5)
            root.selectedFontScale = root.appearanceModel.font.scale;
    }

    // Adopt the saved option only when it actually changed underneath, so a
    // pending choice is not discarded every time the status is re-read.
    function syncToolkitSelection() {
        const selected = ({});
        const synced = ({});
        for (const capability of root.appearanceModel.toolkit.capabilities) {
            const saved = root.appearanceModel.toolkit.selectionFor(capability).option;
            const previous = root.syncedToolkit[capability];
            const pending = root.selectedToolkit[capability];
            selected[capability] = (previous !== undefined && previous === saved
                && pending !== undefined) ? pending : saved;
            synced[capability] = saved;
        }
        root.selectedToolkit = selected;
        root.syncedToolkit = synced;
    }

    function toolkitChosen(capability) {
        const chosen = root.selectedToolkit[capability];
        return chosen === undefined
            ? root.appearanceModel.toolkit.selectionFor(capability).option : chosen;
    }

    function toolkitDirty(capability) {
        return root.toolkitChosen(capability)
            !== root.appearanceModel.toolkit.selectionFor(capability).option;
    }

    function chooseToolkit(capability, value) {
        const next = ({});
        for (const key in root.selectedToolkit) next[key] = root.selectedToolkit[key];
        next[capability] = value;
        root.selectedToolkit = next;
    }

    onVisibleChanged: if (visible) {
        root.ensureSelection();
        root.ensureWallpaperSelection();
        root.syncFontSelection();
        root.syncToolkitSelection();
    }
    Component.onCompleted: {
        root.ensureSelection();
        root.ensureWallpaperSelection();
        root.syncFontSelection();
        root.syncToolkitSelection();
    }

    Connections {
        target: root.appearanceModel
        function onThemesChanged() { root.ensureSelection(); }
    }

    // Each part's changes come from its own model (#282).
    Connections {
        target: root.appearanceModel.wallpaper
        function onCandidatesChanged() { root.ensureWallpaperSelection(); }
        function onPathChanged() { root.syncWallpaperSelection(); }
        function onFitChanged() {
            if (root.selectedWallpaperPath === root.appearanceModel.wallpaper.path
                    && root.appearanceModel.wallpaper.validWallpaperFit(root.appearanceModel.wallpaper.fit))
                root.selectedWallpaperFit = root.appearanceModel.wallpaper.fit;
        }
    }

    Connections {
        target: root.appearanceModel.font
        function onFamilyChanged() { root.syncFontSelection(); }
        function onScaleChanged() { root.syncFontSelection(); }
    }

    Connections {
        target: root.appearanceModel.toolkit
        function onSelectionsChanged() { root.syncToolkitSelection(); }
    }

    component AccessibilityToggle: Rectangle {
        id: accessibilityToggle
        required property string title
        required property string detail
        required property string setting
        required property string enabledValue
        required property string disabledValue
        required property bool checked

        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(64,
            accessibilityToggleContent.implicitHeight + Theme.spacingLg * 2)
        color: Theme.controlNormalFill
        border.color: Theme.controlNormalBorder
        border.width: Theme.controlBorderWidth
        radius: Theme.controlRadius

        RowLayout {
            id: accessibilityToggleContent
            anchors.fill: parent
            anchors.margins: Theme.spacingLg
            spacing: Theme.spacingLg

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingXs

                UiText {
                    Layout.fillWidth: true
                    text: accessibilityToggle.title
                    color: Theme.controlNormalText
                    font.bold: true
                    wrapMode: Text.WordWrap
                }

                UiText {
                    Layout.fillWidth: true
                    text: accessibilityToggle.detail
                    color: Theme.menuMutedText
                    wrapMode: Text.WordWrap
                }
            }

            PanelToggleSwitch {
                checked: accessibilityToggle.checked
                busy: root.accessibilityModel.busy
                enabled: root.accessibilityModel.mutationReady
                accessibleName: accessibilityToggle.title
                accessibleDescription: accessibilityToggle.detail
                onToggled: root.accessibilityModel.setSetting(
                    accessibilityToggle.setting,
                    accessibilityToggle.checked ? accessibilityToggle.disabledValue
                        : accessibilityToggle.enabledValue)
            }
        }
    }

    component NotificationTimeoutComboBox: Controls.ComboBox {
        id: notificationTimeoutCombo

        readonly property var timeoutValues: root.notificationModel.popupTimeoutOptions

        Layout.preferredWidth: 150
        implicitHeight: Theme.controlHeight
        activeFocusOnTab: enabled
        model: notificationTimeoutCombo.timeoutValues.map(function(value) {
            return (value / 1000) + " seconds";
        })
        currentIndex: notificationTimeoutCombo.timeoutValues.indexOf(
            root.notificationModel.popupTimeoutMs)
        font.family: Theme.fontFamily
        font.pixelSize: Theme.inputFontSize
        palette.button: Theme.controlNormalFill
        palette.buttonText: Theme.controlNormalText
        palette.base: Theme.popupBackground
        palette.window: Theme.popupBackground
        palette.text: Theme.popupText
        palette.highlight: Theme.controlSelectedFill
        palette.highlightedText: Theme.controlSelectedText
        Accessible.name: "Notification popup duration"
        Accessible.description: "Choose how long non-critical notification popups remain visible"
        onActivated: index => root.notificationModel.setPopupTimeout(
            notificationTimeoutCombo.timeoutValues[index])

        delegate: Controls.ItemDelegate {
            required property var modelData
            required property int index

            width: notificationTimeoutCombo.width
            text: modelData
            font: notificationTimeoutCombo.font
            highlighted: notificationTimeoutCombo.highlightedIndex === index
            hoverEnabled: notificationTimeoutCombo.hoverEnabled
        }
    }

    ColumnLayout {
        id: content
        width: root.width
        spacing: Theme.spacingLg

        RowLayout {
            Layout.fillWidth: true
            UiText {
                Layout.fillWidth: true
                text: root.appearanceModel.applicationState === "available"
                    ? "Selected appearance is fully applied"
                    : root.appearanceModel.applicationState === "partial"
                        ? "Selected appearance is only partially applied"
                        : root.appearanceModel.providerDetail
                color: Theme.statusColor(root.appearanceModel.applicationState)
                font.bold: true
                elide: Text.ElideRight
            }
            ShellButton {
                label: root.appearanceBusy ? "Working..." : "Refresh"
                enabled: !root.appearanceBusy
                onActivated: root.appearanceModel.refreshAll(true)
            }
        }

        UiText {
            Layout.fillWidth: true
            visible: root.appearanceModel.message.length > 0
            text: root.appearanceModel.message
            color: root.appearanceModel.messageSeverity === "success" ? Theme.success
                : root.appearanceModel.messageSeverity === "warning" ? Theme.warning
                    : root.appearanceModel.messageSeverity === "danger" ? Theme.danger
                        : Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        StatusCard {
            visible: !root.appearanceModel.mutationReady
            label: "Theme changes are read-only"
            statusState: "restricted"
            value: "Protected"
            detail: "Inventory and active colors remain available, but a theme source or integration path failed ownership, link, or atomic-update safety checks."
        }

        StatusCard {
            visible: root.appearanceModel.recoveryState === "available"
            label: "Interrupted theme transaction"
            statusState: "failed"
            value: root.appearanceModel.recoveryAction
            detail: "Recovery is available for " + root.appearanceModel.recoveryTheme
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.appearanceModel.recoveryState === "available"
            ShellButton {
                label: root.appearanceBusy ? "Recovering..." : "Restore previous state"
                enabled: !root.appearanceBusy
                onActivated: root.appearanceModel.recover()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.appearanceModel.previewState !== "none"
            Layout.preferredHeight: previewColumn.implicitHeight + Theme.spacingLg * 2
            color: Theme.controlNormalFill
            border.color: root.appearanceModel.previewState === "failed" ? Theme.danger : Theme.warning
            border.width: Theme.controlFocusBorderWidth
            radius: Theme.controlRadius

            ColumnLayout {
                id: previewColumn
                anchors.fill: parent
                anchors.margins: Theme.spacingLg
                spacing: Theme.spacingSm

                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.previewState === "failed"
                        ? "Preview rollback needs attention"
                        : "Previewing " + root.appearanceModel.previewTheme
                            + " / " + root.appearanceModel.previewRemaining + "s remaining"
                    color: root.appearanceModel.previewState === "failed" ? Theme.danger : Theme.warning
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.previewDetail
                    color: Theme.menuText
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    ShellButton {
                        visible: root.appearanceModel.previewState === "active"
                        label: "Keep theme"
                        enabled: !root.appearanceBusy
                        onActivated: root.appearanceModel.keepPreview()
                    }
                    ShellButton {
                        label: "Restore previous"
                        enabled: !root.appearanceBusy
                        onActivated: root.appearanceModel.revertPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.previewState === "failed"
                        label: "Accept external state"
                        danger: true
                        enabled: !root.appearanceBusy
                        onActivated: root.appearanceModel.abandonPreview()
                    }
                }
            }
        }

        SectionLabel { label: "Themes" }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacingSm

            Repeater {
                model: root.appearanceModel.themes
                delegate: ShellButton {
                    id: themeButton
                    required property var modelData
                    label: root.displayName(themeButton.modelData.id)
                        + (themeButton.modelData.id === root.selectedThemeId ? " / Selected" : "")
                        + (themeButton.modelData.id === root.appearanceModel.activeTheme ? " / Active" : "")
                    enabled: themeButton.modelData.valid && !root.appearanceBusy
                    onActivated: root.selectedThemeId = themeButton.modelData.id
                }
            }
        }

        StatusCard {
            visible: root.selectedTheme !== null
            label: root.selectedTheme ? root.displayName(root.selectedTheme.id) : "Theme"
            statusState: root.selectedTheme && root.selectedTheme.valid ? "available" : "unavailable"
            value: root.selectedTheme && root.selectedTheme.dark ? "Dark" : "Light"
            detail: root.selectedTheme ? root.selectedTheme.detail
                + " / GTK: " + root.selectedTheme.gtkTheme : "Select a theme"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingSm
            ShellButton {
                label: "Preview for 30 seconds"
                enabled: root.appearanceModel.mutationReady && root.selectedTheme !== null
                    && root.selectedTheme.valid && root.selectedTheme.mutable
                    && !root.appearanceBusy
                    && root.appearanceModel.previewState === "none"
                    && root.appearanceModel.recoveryState === "none"
                onActivated: root.appearanceModel.startPreview(root.selectedThemeId)
            }
            ShellButton {
                label: "Apply"
                enabled: root.appearanceModel.mutationReady && root.selectedTheme !== null
                    && root.selectedTheme.valid && root.selectedTheme.mutable
                    && !root.appearanceBusy
                    && root.appearanceModel.previewState === "none"
                    && root.appearanceModel.recoveryState === "none"
                onActivated: root.appearanceModel.applyTheme(root.selectedThemeId)
            }
            ShellButton {
                label: "Reset to managed default"
                enabled: root.appearanceModel.mutationReady && !root.appearanceBusy
                    && root.appearanceModel.previewState === "none"
                    && root.appearanceModel.recoveryState === "none"
                onActivated: root.appearanceModel.resetTheme()
            }
        }

        SectionLabel { label: "Wallpaper" }

        StatusCard {
            label: "Configured wallpaper"
            statusState: root.appearanceModel.wallpaper.selectionState
            value: root.appearanceModel.wallpaper.fit
            detail: root.appearanceModel.wallpaper.detail
                + (root.appearanceModel.wallpaper.path.length > 0
                    ? " / " + root.appearanceModel.wallpaper.path : "")
        }

        StatusCard {
            visible: root.appearanceModel.wallpaper.providerState !== "available"
            label: "Wallpaper provider"
            statusState: root.appearanceModel.wallpaper.providerState
            value: root.appearanceModel.wallpaper.providerState
            detail: root.appearanceModel.wallpaper.providerDetail
        }

        StatusCard {
            visible: !root.appearanceModel.wallpaper.mutationReady
            label: "Wallpaper apply and preview unavailable"
            statusState: "restricted"
            value: root.appearanceModel.wallpaper.resetReady ? "Reset available" : "Protected"
            detail: root.appearanceModel.wallpaper.mutationDetail
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.appearanceModel.wallpaper.previewState !== "none"
            Layout.preferredHeight: wallpaperPreviewColumn.implicitHeight + Theme.spacingLg * 2
            color: Theme.controlNormalFill
            border.color: root.appearanceModel.wallpaper.previewState === "failed"
                ? Theme.danger : Theme.warning
            border.width: Theme.controlFocusBorderWidth
            radius: Theme.controlRadius

            ColumnLayout {
                id: wallpaperPreviewColumn
                anchors.fill: parent
                anchors.margins: Theme.spacingLg
                spacing: Theme.spacingSm

                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.wallpaper.previewState === "failed"
                        ? "Wallpaper preview recovery needs attention"
                        : "Wallpaper preview / " + root.appearanceModel.wallpaper.previewRemaining
                            + "s remaining / " + root.appearanceModel.wallpaper.previewFit
                    color: root.appearanceModel.wallpaper.previewState === "failed"
                        ? Theme.danger : Theme.warning
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.wallpaper.previewDetail
                        + (root.appearanceModel.wallpaper.previewPath.length > 0
                            ? " / " + root.appearanceModel.wallpaper.previewPath : "")
                    color: Theme.menuText
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    ShellButton {
                        visible: root.appearanceModel.wallpaper.previewState === "active"
                        label: "Keep wallpaper"
                        enabled: !root.wallpaperPreviewControlsBusy
                        onActivated: root.appearanceModel.wallpaper.keepPreview()
                    }
                    ShellButton {
                        label: "Restore configured"
                        visible: root.appearanceModel.wallpaper.previewToken.length > 0
                        enabled: root.appearanceModel.wallpaper.previewState === "active"
                            ? !root.wallpaperPreviewControlsBusy : !root.wallpaperControlsBusy
                        onActivated: root.appearanceModel.wallpaper.revertPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.wallpaper.previewState === "failed"
                            && root.appearanceModel.wallpaper.previewToken.length > 0
                        label: "Use current configuration"
                        danger: true
                        enabled: !root.wallpaperControlsBusy
                        onActivated: root.appearanceModel.wallpaper.abandonPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.wallpaper.previewState === "failed"
                        label: "Repair wallpaper state"
                        enabled: !root.wallpaperControlsBusy
                        onActivated: root.appearanceModel.wallpaper.reconcilePreview()
                    }
                }
            }
        }

        UiText {
            Layout.fillWidth: true
            visible: root.appearanceModel.wallpaper.candidates.length === 0
            text: root.wallpaperEmptyDetail()
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacingSm

            Repeater {
                model: root.appearanceModel.wallpaper.candidates
                delegate: ShellButton {
                    id: wallpaperButton
                    required property var modelData
                    label: wallpaperButton.modelData.label
                        + (wallpaperButton.modelData.token === root.selectedWallpaperPath
                            ? " / Selected" : "")
                        + (wallpaperButton.modelData.token === root.appearanceModel.wallpaper.path
                            ? " / Saved" : "")
                    enabled: !root.wallpaperControlsBusy
                    onActivated: root.selectedWallpaperPath = wallpaperButton.modelData.token
                }
            }
        }

        SectionLabel { label: "Fit mode" }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacingSm

            Repeater {
                model: [
                    { "id": "fill", "label": "Fill" },
                    { "id": "max", "label": "Fit" },
                    { "id": "center", "label": "Center" },
                    { "id": "scale", "label": "Stretch" },
                    { "id": "tile", "label": "Tile" }
                ]
                delegate: ShellButton {
                    id: fitButton
                    required property var modelData
                    label: fitButton.modelData.label
                        + (fitButton.modelData.id === root.selectedWallpaperFit ? " / Selected" : "")
                    enabled: !root.wallpaperControlsBusy
                    onActivated: root.selectedWallpaperFit = fitButton.modelData.id
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingSm
            ShellButton {
                label: "Preview wallpaper for 30 seconds"
                enabled: root.appearanceModel.wallpaper.mutationReady
                    && root.wallpaperSelectionAvailable() && !root.wallpaperControlsBusy
                    && root.appearanceModel.wallpaper.previewState === "none"
                onActivated: root.appearanceModel.wallpaper.preview(
                    root.selectedWallpaperPath, root.selectedWallpaperFit)
            }
            ShellButton {
                label: "Apply wallpaper"
                enabled: root.appearanceModel.wallpaper.mutationReady
                    && root.wallpaperSelectionAvailable() && !root.wallpaperControlsBusy
                    && root.appearanceModel.wallpaper.previewState === "none"
                onActivated: root.appearanceModel.wallpaper.apply(
                    root.selectedWallpaperPath, root.selectedWallpaperFit)
            }
            ShellButton {
                label: "Reset wallpaper"
                enabled: root.appearanceModel.wallpaper.resetReady && !root.wallpaperControlsBusy
                    && root.appearanceModel.wallpaper.previewState === "none"
                onActivated: root.appearanceModel.wallpaper.reset()
            }
        }

        SectionLabel { label: "Font and text size" }

        StatusCard {
            label: "Managed shell font"
            statusState: root.appearanceModel.font.selectionState
            value: Math.round(root.appearanceModel.font.scale * 100) + "%"
            detail: root.appearanceModel.font.detail + " / " + root.appearanceModel.font.family
        }

        StatusCard {
            visible: root.appearanceModel.font.providerState !== "available"
                || !root.appearanceModel.font.mutationReady
            label: "Font changes unavailable"
            statusState: root.appearanceModel.font.providerState === "available"
                ? "restricted" : root.appearanceModel.font.providerState
            value: "Protected"
            detail: root.appearanceModel.font.providerState !== "available"
                ? root.appearanceModel.font.providerDetail
                : "The installed font helper cannot safely update user state"
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(Theme.controlHeight, fontInput.implicitHeight + 14)
            color: Theme.controlNormalFill
            border.color: fontInput.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
            border.width: fontInput.activeFocus ? Theme.controlFocusBorderWidth : Theme.controlBorderWidth
            radius: Theme.controlRadius

            TextInput {
                id: fontInput
                anchors.fill: parent
                anchors.margins: 7
                text: root.selectedFontFamily
                color: Theme.textStrong
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBodySize
                activeFocusOnTab: true
                selectByMouse: true
                verticalAlignment: TextInput.AlignVCenter
                onTextEdited: root.selectedFontFamily = text
            }
        }

        UiText {
            Layout.fillWidth: true
            text: "Enter an exact installed Fontconfig family. Suggestions are bounded to the first 24 discovered families."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacingSm

            Repeater {
                model: root.appearanceModel.font.candidates.slice(0, 24)
                delegate: ShellButton {
                    id: fontButton
                    required property var modelData
                    label: fontButton.modelData.label
                        + (fontButton.modelData.token === root.selectedFontFamily ? " / Selected" : "")
                    enabled: !root.fontControlsBusy && fontButton.modelData.state === "available"
                    onActivated: root.selectedFontFamily = fontButton.modelData.token
                }
            }
        }

        SectionLabel { label: "Text scale" }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacingSm

            Repeater {
                model: [0.8, 0.9, 1.0, 1.1, 1.25, 1.5]
                delegate: ShellButton {
                    id: scaleButton
                    required property real modelData
                    label: Math.round(scaleButton.modelData * 100) + "%"
                        + (Math.abs(scaleButton.modelData - root.selectedFontScale) < 0.001
                            ? " / Selected" : "")
                    enabled: !root.fontControlsBusy
                    onActivated: root.selectedFontScale = scaleButton.modelData
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.appearanceModel.font.previewState !== "none"
            Layout.preferredHeight: fontPreviewColumn.implicitHeight + Theme.spacingLg * 2
            color: Theme.controlNormalFill
            border.color: root.appearanceModel.font.previewState === "failed"
                ? Theme.danger : Theme.warning
            border.width: Theme.controlFocusBorderWidth
            radius: Theme.controlRadius

            ColumnLayout {
                id: fontPreviewColumn
                anchors.fill: parent
                anchors.margins: Theme.spacingLg
                spacing: Theme.spacingSm

                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.font.previewState === "failed"
                        ? "Font preview recovery needs attention"
                        : "Font preview / " + root.appearanceModel.font.previewRemaining
                            + "s remaining / " + root.appearanceModel.font.previewFamily
                            + " / " + Math.round(root.appearanceModel.font.previewScale * 100) + "%"
                    color: root.appearanceModel.font.previewState === "failed"
                        ? Theme.danger : Theme.warning
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.font.previewDetail
                    color: Theme.menuText
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    ShellButton {
                        visible: root.appearanceModel.font.previewState === "active"
                        label: "Keep font"
                        enabled: !root.fontControlsBusy
                        onActivated: root.appearanceModel.font.keepPreview()
                    }
                    ShellButton {
                        label: "Restore previous"
                        enabled: !root.fontControlsBusy
                        onActivated: root.appearanceModel.font.revertPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.font.previewState === "failed"
                        label: "Accept external state"
                        danger: true
                        enabled: !root.fontControlsBusy
                        onActivated: root.appearanceModel.font.abandonPreview()
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingSm
            ShellButton {
                label: "Preview font for 30 seconds"
                enabled: root.appearanceModel.font.mutationReady
                    && root.selectedFontFamily.trim().length > 0 && !root.fontControlsBusy
                    && root.appearanceModel.font.previewState === "none"
                onActivated: root.appearanceModel.font.preview(
                    root.selectedFontFamily.trim(), root.selectedFontScale)
            }
            ShellButton {
                label: "Apply font"
                enabled: root.appearanceModel.font.mutationReady
                    && root.selectedFontFamily.trim().length > 0 && !root.fontControlsBusy
                    && root.appearanceModel.font.previewState === "none"
                onActivated: root.appearanceModel.font.apply(
                    root.selectedFontFamily.trim(), root.selectedFontScale)
            }
            ShellButton {
                label: "Reset font"
                enabled: root.appearanceModel.font.mutationReady && !root.fontControlsBusy
                    && root.appearanceModel.font.previewState === "none"
                onActivated: root.appearanceModel.font.reset()
            }
        }

        SectionLabel { label: "Cursor, icons and toolkits" }

        UiText {
            Layout.fillWidth: true
            text: "Each of these follows the active theme until you override it. "
                + "An override survives a theme change; releasing one hands that "
                + "choice back to the theme without disturbing the others."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        StatusCard {
            visible: root.appearanceModel.toolkit.providerState !== "available"
                || !root.appearanceModel.toolkit.mutationReady
            label: "Toolkit changes unavailable"
            statusState: root.appearanceModel.toolkit.providerState === "available"
                ? "restricted" : root.appearanceModel.toolkit.providerState
            value: "Protected"
            detail: root.appearanceModel.toolkit.providerState !== "available"
                ? root.appearanceModel.toolkit.providerDetail
                : root.appearanceModel.toolkit.mutationDetail
        }

        Repeater {
            model: root.appearanceModel.toolkit.capabilities
            delegate: ColumnLayout {
                id: toolkitControl
                required property string modelData
                readonly property var selection:
                    root.appearanceModel.toolkit.selectionFor(toolkitControl.modelData)
                readonly property string sentinel:
                    root.appearanceModel.toolkit.sentinelFor(toolkitControl.modelData)
                readonly property string chosen: root.toolkitChosen(toolkitControl.modelData)
                readonly property bool releasing: toolkitControl.chosen === toolkitControl.sentinel
                Layout.fillWidth: true
                spacing: Theme.spacingSm

                StatusCard {
                    label: root.appearanceModel.toolkit.titles[toolkitControl.modelData]
                    statusState: toolkitControl.selection.state
                    // What the option currently resolves to, which is the only
                    // thing that tells the user what following the theme means.
                    value: toolkitControl.selection.option === toolkitControl.sentinel
                        ? (toolkitControl.selection.live.length > 0
                            ? toolkitControl.selection.live : "Theme default")
                        : toolkitControl.selection.option
                    detail: toolkitControl.selection.detail
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.spacingSm

                    Repeater {
                        model: root.appearanceModel.toolkit.candidatesFor(toolkitControl.modelData)
                        delegate: ShellButton {
                            id: toolkitCandidate
                            required property string modelData
                            readonly property bool isSentinel:
                                toolkitCandidate.modelData === toolkitControl.sentinel
                            label: (toolkitCandidate.isSentinel
                                    ? (toolkitControl.modelData === "icon"
                                        ? "Follow system icons" : "Follow the theme")
                                    : toolkitCandidate.modelData)
                                + (toolkitCandidate.modelData === toolkitControl.chosen
                                    ? " / Selected" : "")
                                + (toolkitCandidate.modelData === toolkitControl.selection.option
                                    ? " / Saved" : "")
                            enabled: !root.toolkitControlsBusy
                                && root.appearanceModel.toolkit.previewState === "none"
                            onActivated: root.chooseToolkit(toolkitControl.modelData,
                                toolkitCandidate.modelData)
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingSm

                    ShellButton {
                        // Releasing an override is convergent and instant, so
                        // there is nothing worth previewing about it.
                        visible: !toolkitControl.releasing
                        label: "Preview for 30 seconds"
                        enabled: root.appearanceModel.toolkit.mutationReady
                            && !root.toolkitControlsBusy && root.toolkitDirty(toolkitControl.modelData)
                            && root.appearanceModel.toolkit.previewState === "none"
                        onActivated: root.appearanceModel.toolkit.preview(
                            toolkitControl.modelData, toolkitControl.chosen)
                    }
                    ShellButton {
                        visible: !toolkitControl.releasing
                        label: "Apply"
                        enabled: root.appearanceModel.toolkit.mutationReady
                            && !root.toolkitControlsBusy && root.toolkitDirty(toolkitControl.modelData)
                            && root.appearanceModel.toolkit.previewState === "none"
                        onActivated: root.appearanceModel.toolkit.apply(
                            toolkitControl.modelData, toolkitControl.chosen)
                    }
                    ShellButton {
                        label: toolkitControl.modelData === "icon"
                            ? "Follow system icons" : "Follow the theme"
                        enabled: root.appearanceModel.toolkit.mutationReady
                            && !root.toolkitControlsBusy
                            && toolkitControl.selection.option !== toolkitControl.sentinel
                            && root.appearanceModel.toolkit.previewState === "none"
                        onActivated: root.appearanceModel.toolkit.reset(toolkitControl.modelData)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.appearanceModel.toolkit.previewState !== "none"
            Layout.preferredHeight: toolkitPreviewColumn.implicitHeight + Theme.spacingLg * 2
            color: Theme.controlNormalFill
            border.color: root.appearanceModel.toolkit.previewState === "failed"
                ? Theme.danger : Theme.warning
            border.width: Theme.controlFocusBorderWidth
            radius: Theme.controlRadius

            ColumnLayout {
                id: toolkitPreviewColumn
                anchors.fill: parent
                anchors.margins: Theme.spacingLg
                spacing: Theme.spacingSm

                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.toolkit.previewState === "failed"
                        ? "Toolkit preview recovery needs attention"
                        : "Toolkit preview / "
                            + root.appearanceModel.toolkit.previewRemaining
                            + "s remaining / "
                            + (root.appearanceModel.toolkit.titles[
                                root.appearanceModel.toolkit.previewCapability] || "Toolkit")
                            + " / " + root.appearanceModel.toolkit.previewValue
                    color: root.appearanceModel.toolkit.previewState === "failed"
                        ? Theme.danger : Theme.warning
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
                UiText {
                    Layout.fillWidth: true
                    text: root.appearanceModel.toolkit.previewDetail
                    color: Theme.menuText
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    ShellButton {
                        visible: root.appearanceModel.toolkit.previewState === "active"
                        label: "Keep"
                        enabled: !root.toolkitControlsBusy
                        onActivated: root.appearanceModel.toolkit.keepPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.toolkit.previewState === "active"
                        label: "Restore previous"
                        enabled: !root.toolkitControlsBusy
                        onActivated: root.appearanceModel.toolkit.revertPreview()
                    }
                    ShellButton {
                        visible: root.appearanceModel.toolkit.previewState === "failed"
                        label: "Accept external state"
                        danger: true
                        enabled: !root.toolkitControlsBusy
                        onActivated: root.appearanceModel.toolkit.abandonPreview()
                    }
                }
            }
        }

        SectionLabel { label: "Layout" }

        // The layout, master area and gap of the tag shown (#479).
        LayoutSettingsSection {
            Layout.fillWidth: true
            layoutModel: root.layoutModel
        }

        SectionLabel { label: "Panel widgets" }

        StatusCard {
            visible: root.panelSettingsModel.providerState !== "available"
                && root.panelSettingsModel.providerState !== "defaults"
            label: "Panel visibility"
            statusState: root.panelSettingsModel.providerState
            value: "Using safe defaults"
            detail: root.panelSettingsModel.providerDetail
        }

        UiText {
            Layout.fillWidth: true
            text: "These choices apply to every monitor and persist for future shell sessions."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: root.panelSettingsModel.widgets

            delegate: Rectangle {
                id: panelWidgetRow
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: 48
                color: Theme.controlNormalFill
                border.color: Theme.controlNormalBorder
                border.width: Theme.controlBorderWidth
                radius: Theme.controlRadius

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spacingLg
                    anchors.rightMargin: Theme.spacingLg

                    UiText {
                        Layout.fillWidth: true
                        text: panelWidgetRow.modelData.label
                        color: Theme.menuText
                    }

                    PanelToggleSwitch {
                        checked: root.panelSettingsModel.widgetEnabled(panelWidgetRow.modelData.id)
                        busy: root.panelSettingsModel.busy
                        enabled: root.panelSettingsModel.mutationReady
                        accessibleName: panelWidgetRow.modelData.label
                        accessibleDescription: "Show this widget in the managed panel"
                        onToggled: root.panelSettingsModel.toggleWidget(panelWidgetRow.modelData.id)
                    }
                }
            }
        }

        // Not a widget, but saved with them (#472): seconds in the panel clock.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            color: Theme.controlNormalFill
            border.color: Theme.controlNormalBorder
            border.width: Theme.controlBorderWidth
            radius: Theme.controlRadius

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spacingLg
                anchors.rightMargin: Theme.spacingLg

                UiText {
                    Layout.fillWidth: true
                    text: "Show seconds in the clock"
                    color: Theme.menuText
                }

                PanelToggleSwitch {
                    checked: root.panelSettingsModel.clockSeconds
                    busy: root.panelSettingsModel.busy
                    enabled: root.panelSettingsModel.mutationReady
                    accessibleName: "Show seconds in the clock"
                    accessibleDescription: "The panel clock shows seconds and updates every second"
                    onToggled: root.panelSettingsModel.setWidget("clock-seconds",
                        !root.panelSettingsModel.clockSeconds)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            UiText {
                Layout.fillWidth: true
                text: root.panelSettingsModel.message.length > 0
                        && !root.panelSettingsModel.actionSucceeded
                    ? root.panelSettingsModel.message
                    : root.panelSettingsModel.providerState !== "available"
                        && root.panelSettingsModel.providerState !== "defaults"
                        ? root.panelSettingsModel.providerDetail
                        : root.panelSettingsModel.message.length > 0
                            ? root.panelSettingsModel.message : root.panelSettingsModel.providerDetail
                color: root.panelSettingsModel.providerState === "unavailable"
                    ? Theme.danger : Theme.menuMutedText
                wrapMode: Text.WordWrap
            }

            ShellButton {
                label: "Restore defaults"
                enabled: root.panelSettingsModel.mutationReady && !root.panelSettingsModel.busy
                onActivated: root.panelSettingsModel.reset()
            }
        }

        // The weather's location and units (Sync Sprint 12 S12-20, D-19). The
        // location is sent to Open-Meteo only while the Weather widget is on.
        SectionLabel {
            visible: root.weatherModel !== null
            label: "Weather"
        }

        UiText {
            Layout.fillWidth: true
            visible: root.weatherModel !== null
            text: "The location is sent to Open-Meteo only while the Weather widget is on, at most every 30 minutes."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.weatherModel !== null

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(Theme.controlHeight, weatherLocationInput.implicitHeight + 12)
                color: Theme.controlNormalFill
                border.color: weatherLocationInput.activeFocus ? Theme.controlFocusBorder : Theme.controlNormalBorder
                border.width: Theme.controlBorderWidth
                radius: Theme.controlRadius

                TextInput {
                    id: weatherLocationInput

                    anchors.fill: parent
                    anchors.margins: 6
                    text: root.weatherModel ? root.weatherModel.location : ""
                    color: Theme.textStrong
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.inputFontSize
                    maximumLength: 100
                    clip: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Weather location"
                    onAccepted: root.weatherModel.setLocation(text)
                }

                UiText {
                    anchors.fill: parent
                    anchors.margins: 6
                    visible: weatherLocationInput.text.length === 0 && !weatherLocationInput.activeFocus
                    text: "City, for example Berlin"
                    color: Theme.menuMutedText
                }
            }

            ShellButton {
                label: "Save location"
                enabled: root.weatherModel !== null && !root.weatherModel.busy
                onActivated: root.weatherModel.setLocation(weatherLocationInput.text)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.weatherModel !== null

            UiText {
                Layout.fillWidth: true
                text: root.weatherModel && root.weatherModel.message.length > 0
                    ? root.weatherModel.message
                    : "Units: " + (root.weatherModel && root.weatherModel.units !== "auto"
                        ? root.weatherModel.units
                        : "from the locale (" + (root.weatherModel ? root.weatherModel.resolvedUnits : "") + ")")
                color: Theme.menuMutedText
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: [
                    { "id": "auto", "label": "From locale" },
                    { "id": "celsius", "label": "Celsius" },
                    { "id": "fahrenheit", "label": "Fahrenheit" }
                ]

                delegate: ShellButton {
                    required property var modelData

                    label: modelData.label
                    primary: root.weatherModel !== null && root.weatherModel.units === modelData.id
                    enabled: root.weatherModel !== null && !root.weatherModel.busy
                    onActivated: root.weatherModel.setUnits(modelData.id)
                }
            }
        }

        SectionLabel { label: "Accessibility" }

        UiText {
            Layout.fillWidth: true
            text: "Managed-shell contrast and motion choices apply immediately and persist for future sessions."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        StatusCard {
            visible: root.accessibilityModel.providerState === "partial"
                || root.accessibilityModel.providerState === "unavailable"
                || !root.accessibilityModel.mutationReady
            label: "Managed-shell accessibility policy"
            statusState: root.accessibilityModel.providerState === "partial"
                    || root.accessibilityModel.providerState === "unavailable"
                ? root.accessibilityModel.providerState
                : root.accessibilityModel.mutationState
            value: root.accessibilityModel.providerState === "partial"
                ? "Safe defaults" : "Unavailable"
            detail: root.accessibilityModel.providerState === "partial"
                    || root.accessibilityModel.providerState === "unavailable"
                ? root.accessibilityModel.providerDetail
                : root.accessibilityModel.mutationDetail
        }

        AccessibilityToggle {
            title: "High contrast"
            detail: "Strengthen semantic borders and keep muted text at full foreground contrast."
            setting: "contrast"
            enabledValue: "high"
            disabledValue: "standard"
            checked: root.accessibilityModel.highContrast
        }

        AccessibilityToggle {
            title: "Reduced motion"
            detail: "Remove managed-shell transition durations without changing compositor policy."
            setting: "motion"
            enabledValue: "reduced"
            disabledValue: "full"
            checked: root.accessibilityModel.reducedMotion
        }

        RowLayout {
            Layout.fillWidth: true

            UiText {
                Layout.fillWidth: true
                text: root.accessibilityModel.message.length > 0
                    ? root.accessibilityModel.message
                    : root.accessibilityModel.mutationReady
                        ? root.accessibilityModel.providerDetail
                        : root.accessibilityModel.mutationDetail
                color: root.accessibilityModel.providerState === "unavailable"
                    ? Theme.danger : Theme.menuMutedText
                wrapMode: Text.WordWrap
            }

            ShellButton {
                label: "Reset contrast and motion"
                enabled: root.accessibilityModel.mutationReady
                    && !root.accessibilityModel.busy
                onActivated: root.accessibilityModel.reset()
            }
        }

        SectionLabel { label: "Notifications" }

        UiText {
            Layout.fillWidth: true
            text: "Do Not Disturb suppresses low and normal urgency popups while retaining history. Critical notifications always remain visible for ten seconds."
            color: Theme.menuMutedText
            wrapMode: Text.WordWrap
        }

        StatusCard {
            visible: root.notificationCapability.status !== "available"
                || (root.notificationModel.policyState !== "available"
                    && root.notificationModel.policyState !== "defaults")
            label: "Managed notification policy"
            statusState: root.notificationCapability.status !== "available"
                ? root.notificationCapability.status : root.notificationModel.policyState
            value: root.notificationCapability.status === "available"
                ? root.notificationModel.policyState : root.notificationCapability.status
            detail: root.notificationCapability.status !== "available"
                ? root.notificationCapability.detail : root.notificationModel.policyDetail
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(64,
                notificationToggleContent.implicitHeight + Theme.spacingLg * 2)
            color: Theme.controlNormalFill
            border.color: Theme.controlNormalBorder
            border.width: Theme.controlBorderWidth
            radius: Theme.controlRadius

            RowLayout {
                id: notificationToggleContent
                anchors.fill: parent
                anchors.margins: Theme.spacingLg
                spacing: Theme.spacingLg

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXs

                    UiText {
                        Layout.fillWidth: true
                        text: "Do Not Disturb"
                        color: Theme.controlNormalText
                        font.bold: true
                    }

                    UiText {
                        Layout.fillWidth: true
                        text: "Keep non-critical notifications in history without showing popups."
                        color: Theme.menuMutedText
                        wrapMode: Text.WordWrap
                    }
                }

                ShellButton {
                    label: "Show history"
                    accessibleDescription: "Open the recent notifications"
                    onActivated: root.notificationModel.openHistory()
                }

                PanelToggleSwitch {
                    visible: root.notificationCapability.status === "available"
                    checked: root.notificationModel.doNotDisturb
                    enabled: root.notificationCapability.status === "available"
                        && root.notificationModel.policyMutationReady
                    accessibleName: "Do Not Disturb"
                    accessibleDescription: "Suppress non-critical notification popups while preserving history"
                    onToggled: root.notificationModel.setDoNotDisturb(
                        !root.notificationModel.doNotDisturb)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingXs

                UiText {
                    Layout.fillWidth: true
                    text: "Popup duration"
                    color: Theme.controlNormalText
                    font.bold: true
                }

                UiText {
                    Layout.fillWidth: true
                    text: "Applies to low and normal urgency notifications."
                    color: Theme.menuMutedText
                    wrapMode: Text.WordWrap
                }
            }

            NotificationTimeoutComboBox {
                visible: root.notificationCapability.status === "available"
                enabled: root.notificationCapability.status === "available"
                    && root.notificationModel.policyMutationReady
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.notificationCapability.status === "available"

            UiText {
                Layout.fillWidth: true
                text: root.notificationModel.policyDetail
                color: root.notificationModel.policyState === "unavailable"
                    ? Theme.danger : Theme.menuMutedText
                wrapMode: Text.WordWrap
            }

            ShellButton {
                visible: root.notificationCapability.status === "available"
                label: root.notificationModel.policyState === "unavailable"
                    ? "Retry notification reset" : "Reset notifications"
                enabled: root.notificationCapability.status === "available"
                    && root.notificationModel.policyResetReady
                onActivated: root.notificationModel.resetPolicy()
            }
        }

        PicomSettingsPane { model: root.appearanceModel.picom }

        SectionLabel { label: "Application status" }

        Repeater {
            model: root.appearanceModel.integrations
            delegate: StatusCard {
                id: integrationCard
                required property var modelData
                label: root.displayName(integrationCard.modelData.id)
                statusState: integrationCard.modelData.state
                value: integrationCard.modelData.state
                detail: integrationCard.modelData.detail
                    + (integrationCard.modelData.value.length > 0
                        ? " / " + integrationCard.modelData.value : "")
            }
        }

        SectionLabel {
            visible: root.additionalCapabilities.length > 0
            label: "Additional capabilities"
        }

        Repeater {
            model: root.additionalCapabilities
            delegate: StatusCard {
                id: capabilityCard
                required property var modelData
                label: capabilityCard.modelData.label
                statusState: capabilityCard.modelData.status
                value: capabilityCard.modelData.status
                detail: capabilityCard.modelData.detail
            }
        }

        SectionLabel {
            visible: root.appearanceModel.errors.length > 0
            label: "Unresolved details"
        }

        Repeater {
            model: root.appearanceModel.errors
            delegate: StatusCard {
                id: errorCard
                required property var modelData
                label: root.displayName(errorCard.modelData.scope)
                statusState: "failed"
                value: errorCard.modelData.code
                detail: errorCard.modelData.detail
            }
        }
    }
}
