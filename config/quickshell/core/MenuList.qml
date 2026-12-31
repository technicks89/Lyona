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
        if (at >= 0 ? root.keyAt(at) === root.heldKey
                : root.focusedItem && root.focusedItem.activeFocusOnTab) return;
        for (let index = 0; index < root.count; index++) {
            if (root.keyAt(index) !== root.heldKey) continue;
            root.positionViewAtIndex(index, ListView.Contain);
            const item = MenuFocus.itemIn(root.itemAtIndex(index));
            if (item) item.forceActiveFocus(Qt.OtherFocusReason);
            return;
        }
        // Its row is gone: the one in its place has the keyboard, if any.
        if (at >= 0) root.heldKey = root.keyAt(at);
    }
}
