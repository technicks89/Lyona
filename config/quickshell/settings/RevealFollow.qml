import QtQuick

// Keeps a Settings pane's focused control on screen (#267/S1-05, #269) without
// taking the pane back from the user (#546). The pane's sections ask for a
// reveal whenever their focused control gains focus or their layout moves, and
// a status refresh does both: it changes text heights, and it re-enables a
// focused button, which gives it active focus again. Followed blindly, every
// refresh scrolled back to the last button used.
//
// So reveals move the view only while the user is following focus:
// - scrolling the pane by hand (wheel, drag, keys) stops following;
// - focus moving to a different item (Tab, a prompt's button taking focus, a
//   control taking focus back after a confirmation) follows again;
// - focus returning to the same item (re-enabled or rebuilt by a refresh)
//   and layout changes follow only if the user had not scrolled away;
// - a card the user just opened (revealOpened) is always shown.
QtObject {
    id: root

    required property Flickable flickable

    property bool following: true
    property Item lastFocusedItem: null
    // Set while this object moves the view, so that its own scrolling is not
    // taken for the user's.
    property bool scrolling: false

    function reveal(target) {
        const focused = root.flickable.Window.activeFocusItem;
        if (focused !== null && focused !== root.lastFocusedItem) {
            root.lastFocusedItem = focused;
            root.following = true;
        }
        if (root.following) root.scrollTo(target);
    }

    function revealOpened(target) {
        root.following = true;
        root.scrollTo(target);
    }

    function scrollTo(target) {
        if (target === null || target === undefined) return;
        const view = root.flickable;
        const position = target.mapToItem(view.contentItem, 0, 0);
        let contentY = view.contentY;
        if (position.y < contentY)
            contentY = Math.max(0, position.y);
        else if (position.y + target.height > contentY + view.height)
            contentY = Math.min(Math.max(0, view.contentHeight - view.height),
                position.y + target.height - view.height);
        if (contentY === view.contentY) return;
        root.scrolling = true;
        view.contentY = contentY;
        root.scrolling = false;
    }

    readonly property Connections userScroll: Connections {
        target: root.flickable
        function onContentYChanged() {
            if (!root.scrolling) root.following = false;
        }
    }
}
