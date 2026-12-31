// Up and Down in a menu (#629): the next or previous row, past anything that is
// not one, such as the header's buttons, which Tab reaches. A row says so with
// "readonly property bool menuItem: true".
function step(from, forward) {
    let next = from;
    for (let count = 0; next && count < 500; count++) {
        next = next.nextItemInFocusChain(forward);
        if (!next || next === from) return false;
        if (next.menuItem === true) {
            next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
            return true;
        }
    }
    return false;
}
