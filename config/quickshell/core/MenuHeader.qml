import QtQuick
import QtQuick.Layouts
import qs.core

RowLayout {
    id: root

    required property string title
    property bool showBack: false
    property real titleLetterSpacing: 1

    signal backRequested
    signal closeRequested

    // Back and close: small text buttons, that Tab reaches too (#629).
    component HeaderButton: UiText {
        id: headerButton

        required property string name
        signal pressed

        color: headerMouse.containsMouse || headerButton.activeFocus ? Theme.menuActionText : Theme.menuMutedText
        font.underline: headerButton.activeFocus
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: headerButton.name
        Accessible.onPressAction: headerButton.pressed()

        Keys.onPressed: event => {
            if (!event.isAutoRepeat && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                    || event.key === Qt.Key_Space)) {
                headerButton.pressed();
                event.accepted = true;
            }
        }

        MouseArea {
            id: headerMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: headerButton.pressed()
        }
    }

    implicitHeight: Theme.menuHeaderHeight
    spacing: Theme.spacingLg

    HeaderButton {
        visible: root.showBack
        name: "Back"
        text: "< Back"
        onPressed: root.backRequested()
    }

    UiText {
        Layout.fillWidth: true
        text: root.title
        color: Theme.menuText
        font.letterSpacing: root.titleLetterSpacing
        elide: Text.ElideRight
    }

    HeaderButton {
        name: "Close"
        text: "x"
        onPressed: root.closeRequested()
    }
}
