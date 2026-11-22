import QtQuick

// What a row opens under itself: an accordion fold. It slides open to its
// content's height and slides shut to nothing, giving the space back, and
// builds the content only while open or closing.
//
//   open      whether it is out
//   content   a Component, built on opening, destroyed once shut
//
// The fold owns the height. A Loader left to size itself keeps its last
// size after it unloads (the hide-but-not-close bug), and one given a
// height forces it on its item before the item has one of its own.
Item {
    id: root
    property bool open: false
    property Component content
    readonly property Item item: built.item

    width: parent ? parent.width : 0
    height: open && built.item ? built.item.height : 0
    clip: true
    Behavior on height { NumberAnimation { duration: Theme.slideDuration; easing.type: Easing.OutCubic } }

    Loader {
        id: built
        active: root.open || root.height > 0
        width: parent.width
        sourceComponent: root.content
    }
}
