pragma Singleton
import Quickshell
import QtQuick

// Every Popout the shell has built, so the gallery overlay can lay them
// out side by side. A popout adds itself when it is made and leaves when
// its chip goes.
Singleton {
    property var all: []
    // the one that is open; another opening sends it away at once, with no
    // grace, so two never overlap as the pointer runs along a bar
    property var current: null
    function add(p) { all = all.concat([p]) }
    function remove(p) { all = all.filter(x => x !== p) }
}
