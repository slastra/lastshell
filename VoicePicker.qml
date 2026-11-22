import QtQuick

// A voice list for one of the voice popout's lanes (VoiceChip): five rows
// tall, scrolling, the current voice selected. Picking is the lane's
// business (deskvoice's voice op, or the reader's own).
ListView {
    id: root
    property var voices: []          // [{key, label}]
    property string current: ""
    signal picked(string key)

    width: parent ? parent.width : 0
    readonly property int rowH: Theme.rowH(false)
    height: Math.min(count, 5) * (rowH + spacing)
    clip: true
    spacing: Theme.rowGap
    boundsBehavior: Flickable.StopAtBounds
    model: voices
    currentIndex: voices.findIndex(v => v.key === current)
    Component.onCompleted: positionViewAtIndex(currentIndex, ListView.Center)

    delegate: PopItem {
        required property var modelData
        width: root.width
        bleed: 0                     // the list clips at its edge
        interactive: true
        title: modelData.label.charAt(0).toUpperCase() + modelData.label.slice(1)   // the reader's come lowercase
        selected: modelData.key === root.current
        onClicked: root.picked(modelData.key)
    }
}
