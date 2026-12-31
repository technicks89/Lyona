import QtQuick
import "MenuFocus.js" as MenuFocus

// A list whose rows have buttons the keyboard goes through (MenuFocus.js): the
// row with the keyboard is kept in view, and keeps the keyboard when the list is
// read again, wherever it is then.
ListView {
    id: root

    // What names a row in every reading of the list.
    required property string rowKey

    property string heldKey: ""
    // Which button of the row it was, and whether the one the arrows go to.
    property var heldPath: []
    property bool heldMenuItem: true
    readonly property Item focusedItem: root.Window.activeFocusItem

    clip: true
    // No current row of the list's own, which would take the keyboard and the
    // arrows from the buttons. ListView makes the first one so with every model.
    currentIndex: -1
    onCurrentIndexChanged: if (currentIndex !== -1) currentIndex = -1
    keyNavigationEnabled: false

    onFocusedItemChanged: {
        // The list's own doing, for a new model: restore() moves it on.
        if (root.currentIndex !== -1) return;
        const at = root.focusedItem ? MenuFocus.rowIn(root, root.focusedItem) : -1;
        if (at >= 0) {
            root.heldKey = root.keyAt(at);
            root.heldPath = MenuFocus.pathIn(root.itemAtIndex(at), root.focusedItem);
            root.heldMenuItem = root.focusedItem.menuItem === true;
            root.positionViewAtIndex(at, ListView.Contain);
        } else if (root.focusedItem && root.focusedItem.activeFocusOnTab) {
            root.heldKey = "";
        }
    }
    onModelChanged: Qt.callLater(root.restore)
    onVisibleChanged: if (!visible) heldKey = ""

    function keyAt(index) {
        const row = root.model[index];
        return row ? String(row[root.rowKey]) : "";
    }

    function restore() {
        if (root.heldKey.length === 0 || !root.visible) return;
        // Rows can be kept and given another place's data, the keyboard on them.
        const at = root.focusedItem ? MenuFocus.rowIn(root, root.focusedItem) : -1;
        if (at >= 0 ? root.focusedItem.visible && root.keyAt(at) === root.heldKey
                : !MenuFocus.isLost(root.focusedItem, root)) return;
        for (let index = 0; index < root.count; index++) {
            if (root.keyAt(index) !== root.heldKey) continue;
            root.positionViewAtIndex(index, ListView.Contain);
            const row = root.itemAtIndex(index);
            const same = MenuFocus.itemAt(row, root.heldPath);
            const item = root.heldMenuItem ? MenuFocus.itemIn(row) : same && same.visible ? same : null;
            if (item && item.enabled) {
                item.forceActiveFocus(Qt.OtherFocusReason);
            } else {
                // Never another button of the row, nor this one in another row.
                if (!item && !root.heldMenuItem) root.heldKey = "";
                if (at >= 0) root.focus = false;
            }
            return;
        }
        // Its row is gone: the one in its place has the keyboard, if any, but
        // not on a button such as Confirm Remove.
        if (at < 0) return;
        root.heldKey = root.heldMenuItem ? root.keyAt(at) : "";
        if (!root.heldMenuItem) root.focus = false;
    }
}
