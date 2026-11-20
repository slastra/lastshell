import QtQuick

// A key, drawn as one: the hotkey sheet's small caps and the screencast's
// large ones. `large` is the struck key shown to a viewer, with a lower lip
// so it reads as a key and not a tag.
Rectangle {
    id: root
    property string text
    property bool large: false
    height: large ? 30 : 21
    width: Math.max(height, label.implicitWidth + (large ? 18 : 14))
    radius: Theme.innerRadius
    color: Theme.overlay
    border.width: Theme.hairline
    border.color: Theme.border
    Rectangle {
        visible: root.large
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
        height: 3
        radius: Theme.innerRadius
        color: Qt.alpha("#000000", 0.28)
    }
    PopText {
        id: label
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.large ? -1 : 0
        role: root.large ? "head" : "note"
        text: root.text
    }
}
