import QtQuick
import qs.core

Rectangle {
    id: root

    required property string label
    property string detail: ""
    property bool active: false
    property bool navigates: false

    // One of the rows Up and Down go through (MenuFocus.js).
    readonly property bool menuItem: true

    signal activated

    implicitHeight: Theme.controlRowHeight
    radius: Theme.controlRadius
    activeFocusOnTab: root.enabled
    border.color: Theme.controlFocusBorder
    border.width: root.activeFocus ? Theme.controlFocusBorderWidth : 0
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.description: root.detail
    Accessible.onPressAction: root.requestActivation()

    function requestActivation() {
        if (root.enabled) root.activated();
    }

    Keys.onPressed: event => {
        if (root.enabled && !event.isAutoRepeat
                && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
            root.requestActivation();
            event.accepted = true;
        }
    }

    color: root.active ? Theme.menuSelectedBackground
        : rowMouse.containsMouse ? Theme.menuHoverBackground : Theme.transparent

    UiText {
        anchors.left: parent.left
        anchors.leftMargin: Theme.controlPaddingX
        anchors.right: rowDetail.left
        anchors.rightMargin: Theme.spacingLg
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: root.active ? Theme.menuSelectedText
            : rowMouse.containsMouse ? Theme.menuHoverText : Theme.menuText
        elide: Text.ElideRight
    }

    UiText {
        id: rowDetail

        anchors.right: parent.right
        anchors.rightMargin: Theme.controlPaddingX
        anchors.verticalCenter: parent.verticalCenter
        text: root.detail.length > 0 ? root.detail : root.navigates ? ">" : ""
        color: root.active ? Theme.menuSelectedText : rowMouse.containsMouse ? Theme.menuHoverText : Theme.menuMutedText
    }

    MouseArea {
        id: rowMouse

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.requestActivation()
    }
}
