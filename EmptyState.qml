import QtQuick

// What a list shows when it has nothing: one quiet line, lowercase, with an
// optional glyph over it. Never in the critical color: an empty list is
// not an error.
Column {
    property string text
    property string icon: ""
    spacing: Theme.gap
    LucideIcon {
        visible: parent.icon !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        name: parent.icon
        size: 26
        color: Theme.textFaint
    }
    PopText {
        anchors.horizontalCenter: parent.horizontalCenter
        color: Theme.textMuted
        text: parent.text
    }
}
