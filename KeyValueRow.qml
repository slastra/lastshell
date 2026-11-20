import QtQuick

// One "key ........ value" line: the key in the neutral gray at the left
// edge, the value at the right one. `tone` colors a value that is a
// reading. The value keeps its width up to most of the row and the key
// takes what is left, so a long key elides before a number does.
Item {
    id: root
    property string key
    property string value
    property color tone: Theme.text
    property bool roomy: Theme.roomyOf(root)
    width: parent ? parent.width : 0
    implicitHeight: Math.max(k.implicitHeight, v.implicitHeight)
    PopText {
        id: k
        width: Math.min(implicitWidth, root.width - (v.visible ? v.width + Theme.gapLoose : 0))
        elide: Text.ElideRight
        role: root.roomy ? "row" : "body"
        color: Theme.neutral
        text: root.key
    }
    PopText {
        id: v
        visible: text !== ""
        anchors.right: parent.right
        width: Math.min(implicitWidth, root.width * 0.7)
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        role: root.roomy ? "row" : "body"
        color: root.tone
        text: root.value
    }
}
