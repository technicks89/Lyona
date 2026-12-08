import QtQuick
import QtTest
import "../../config/quickshell/settings"

// RevealFollow (#546): Settings > System kept scrolling back to the last
// button used, because a status refresh re-enables it (which gives it active
// focus again) and changes the layout, and both asked for a reveal. Reveals now
// move the view only while the user follows focus.
Item {
    id: top
    width: 200
    height: 100

    Flickable {
        id: pane
        width: 200
        height: 100
        contentWidth: width
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            // Three buttons 300 px apart, in a 100 px view.
            Probe { id: first; objectName: "first" }
            Item { width: 1; height: 280 }
            Probe { id: second; objectName: "second" }
            Item { width: 1; height: 280 }
            Probe { id: third; objectName: "third" }
            // A control that never asks for a reveal, as a reload button.
            Rectangle { id: silent; width: 100; height: 20; activeFocusOnTab: true }
            Item { width: 1; height: 280 }
            Rectangle { id: card; width: 100; height: 20 }
        }

        RevealFollow {
            id: follow
            flickable: pane
        }
    }

    // As the Settings sections do: a control asks for a reveal when it gains
    // focus.
    component Probe: Rectangle {
        width: 100
        height: 20
        activeFocusOnTab: enabled
        onActiveFocusChanged: if (activeFocus) follow.reveal(this)
    }

    function inView(item) {
        const y = item.mapToItem(pane.contentItem, 0, 0).y;
        return y >= pane.contentY && y + item.height <= pane.contentY + pane.height;
    }

    TestCase {
        name: "RevealFollow"
        when: windowShown

        function init() {
            pane.contentY = 0;
            follow.following = true;
            follow.lastFocusedItem = null;
            top.forceActiveFocus();
        }

        function test_focus_reveals_the_control() {
            second.forceActiveFocus();
            verify(top.inView(second), "a control that gains focus is scrolled into view");
            verify(follow.following);
        }

        function test_a_refresh_does_not_take_the_view_back_after_the_user_scrolled() {
            second.forceActiveFocus();
            verify(top.inView(second));
            pane.contentY = 0; // the user scrolls away
            verify(!follow.following, "scrolling by hand stops following");
            // A status refresh: the focused button is disabled and re-enabled,
            // which gives it active focus again, and the layout moves.
            second.enabled = false;
            second.enabled = true;
            verify(second.activeFocus, "the re-enabled button has focus again");
            follow.reveal(second);
            compare(pane.contentY, 0, "the view stays where the user scrolled");
        }

        function test_layout_changes_follow_focus_until_the_user_scrolls() {
            second.forceActiveFocus();
            const shown = pane.contentY;
            pane.contentY = shown; // no change: still following
            verify(follow.following);
            follow.reveal(second);
            compare(pane.contentY, shown);
        }

        function test_tab_to_another_control_follows_again() {
            second.forceActiveFocus();
            pane.contentY = 0;
            verify(!follow.following);
            keyClick(Qt.Key_Tab);
            verify(third.activeFocus, "Tab moved focus on");
            verify(follow.following, "focus moving to a different item follows again");
            verify(top.inView(third));
        }

        function test_coming_back_from_a_control_that_asks_no_reveal_follows() {
            second.forceActiveFocus();
            silent.forceActiveFocus(); // records the move, asks for no reveal
            pane.contentY = 0; // the user scrolls away
            verify(!follow.following);
            second.forceActiveFocus();
            verify(follow.following, "coming back to the first control is a move");
            verify(top.inView(second), "the off-screen control is revealed");
        }

        function test_focus_falling_back_while_disabled_is_not_a_move() {
            second.forceActiveFocus();
            pane.contentY = 0;
            verify(!follow.following);
            second.enabled = false;
            verify(!second.activeFocus, "the disabled control lost active focus");
            verify(!follow.following, "focus falling back to an ancestor does not follow");
            second.enabled = true;
            verify(second.activeFocus);
            verify(!follow.following, "nor does the same control getting it back");
            compare(pane.contentY, 0, "the view stays where the user scrolled");
        }

        function test_a_card_the_user_opened_is_always_shown() {
            second.forceActiveFocus();
            pane.contentY = 0;
            verify(!follow.following);
            follow.revealOpened(card);
            verify(top.inView(card));
            verify(follow.following);
        }

        function test_its_own_scrolling_is_not_taken_for_the_user() {
            first.forceActiveFocus();
            third.forceActiveFocus();
            verify(top.inView(third));
            verify(follow.following, "a reveal's own scroll keeps following");
        }
    }
}
