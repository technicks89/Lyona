import QtQuick
import Quickshell.Io

/**
 * A file watched for changes only (#629).
 *
 * A FileView also reports its first load, which is no change: whoever creates
 * the watch reads the state itself, and a read started by that first load only
 * repeated it. settled() is emitted once a changed file has been read again, or
 * is found to be gone.
 */
FileView {
    id: root

    property bool changePending: false

    signal settled()

    function settle() {
        if (!root.changePending) return;
        root.changePending = false;
        root.settled();
    }

    watchChanges: true
    printErrors: false
    onLoaded: root.settle()
    onLoadFailed: root.settle()
    onFileChanged: {
        root.changePending = true;
        root.reload();
    }
}
