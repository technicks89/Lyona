// Up and Down in a menu (#629): the next or previous row, past anything that is
// not one, such as the header's buttons, which Tab reaches. A row says so with
// "readonly property bool menuItem: true", itself or on a button inside it.
//
// A ListView makes its rows as they scroll into view, and not in their order, so
// inside one the next row is asked of the list, by number.
function step(from, forward) {
    const list = listOf(from);
    if (list) {
        const at = rowIn(list, from);
        if (at >= 0 && enterList(list, forward ? at + 1 : at - 1, forward)) return true;
    }
    let next = from;
    for (let count = 0; next && count < 500; count++) {
        next = next.nextItemInFocusChain(forward);
        if (!next || next === from) return false;
        if (next.menuItem !== true) continue;
        const other = listOf(next);
        if (other && other === list) continue;
        if (other) {
            if (enterList(other, forward ? 0 : other.count - 1, forward)) return true;
            continue;
        }
        focusItem(next, forward);
        return true;
    }
    return false;
}

function focusItem(item, forward) {
    item.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
}

// The ListView an item is in, or null.
function listOf(item) {
    for (let above = item ? item.parent : null; above; above = above.parent)
        if (typeof above.itemAtIndex === "function" && above.contentItem) return above;
    return null;
}

// The number of the list's row an item is in, or -1.
function rowIn(list, item) {
    let row = item;
    while (row && row.parent !== list.contentItem) row = row.parent;
    if (!row) return -1;
    for (let index = 0; index < list.count; index++)
        if (list.itemAtIndex(index) === row) return index;
    return -1;
}

// The menu item in a row: the row, or the first one inside it that can be used.
function itemIn(row) {
    if (!row || !row.visible) return null;
    if (row.menuItem === true) return row.enabled ? row : null;
    for (const child of row.children) {
        const found = itemIn(child);
        if (found) return found;
    }
    return null;
}

// Where an item is in its row, and what is there in another making of the row.
function pathIn(row, item) {
    const path = [];
    for (let at = item; at && at !== row; at = at.parent) {
        // Not an array: it has no indexOf.
        const siblings = at.parent.children;
        let index = 0;
        while (index < siblings.length && siblings[index] !== at) index++;
        path.unshift(index);
    }
    return path;
}

function itemAt(row, path) {
    let item = row;
    for (const index of path) item = item ? item.children[index] : null;
    return item || null;
}

// Whether what has the keyboard is no choice of the user's: nothing, something
// hidden, or only what is around ITEM, which has it once a button is disabled.
function isLost(focused, item) {
    if (!focused || !focused.visible) return true;
    for (let above = item; above; above = above.parent)
        if (above === focused) return true;
    return false;
}

// Focuses the first row from number INDEX on that can be used, scrolled to.
function enterList(list, index, forward) {
    for (let at = index; at >= 0 && at < list.count; at += forward ? 1 : -1) {
        list.positionViewAtIndex(at, 4); // ListView.Contain
        const item = itemIn(list.itemAtIndex(at));
        if (item) {
            focusItem(item, forward);
            return true;
        }
    }
    return false;
}

// What has the keyboard can go away: a button that is disabled, a list that is
// read again. The window then has it, and no key works; ITEM takes it. A window
// without the keyboard has nothing focused either, but gives it back to the same
// item once it is used again.
function keep(item) {
    if (!item.Window.active) return;
    const focused = item.Window.activeFocusItem;
    if (item.visible && (!focused || focused === item.Window.contentItem)) item.forceActiveFocus();
}
