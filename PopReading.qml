import QtQuick

// A reading: its name and value on a line, its picture under that, a
// caption under the picture. Each of the three is optional. The picture is
// whatever the body puts inside: a graph, a Segmented; PopLevel puts a bar.
// The caption only adds what the line cannot hold: a span, a unit, a
// threshold. It never repeats the name or the popout's title.
Column {
    id: root
    property string name: ""
    property string value: ""
    property color tone: Theme.text      // the value's color
    property string caption: ""
    default property alias picture: slot.data

    width: parent ? parent.width : 0
    spacing: Theme.gapTight

    KeyValueRow {
        visible: root.name !== "" || root.value !== ""
        key: root.name
        value: root.value
        tone: root.tone
    }
    Item {
        id: slot
        visible: height > 0
        width: parent.width
        height: childrenRect.height
    }
    PopNote { visible: root.caption !== ""; text: root.caption }
}
