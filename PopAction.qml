import QtQuick

// A button: an icon, a word, a key hint, any of the three. The plate form
// is every button and every segment of a Segmented; `flat` is the bare
// glyph or word that acts (a month arrow, a close mark), with a hit area
// wider than its ink. `tone` colors a button that destroys or warns.
Item {
    id: root
    property string icon: ""
    property string text: ""
    property string hint: ""
    property bool flat: false
    property bool selected: false
    property color tone: Theme.text
    property bool roomy: Theme.roomyOf(root)
    readonly property bool hovered: hover.hovered
    signal clicked()

    implicitWidth: row.implicitWidth + (flat ? 0 : 24)
    implicitHeight: flat ? row.implicitHeight : Theme.rowH(roomy)
    opacity: enabled ? 1 : 0.45

    RowPlate {
        visible: !root.flat
        anchors.fill: parent
        raised: true
        hovered: hover.hovered
        selected: root.selected
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.gap
        // a flat one answers the pointer in its ink, having no plate to do it
        readonly property color ink: root.selected ? Theme.accent
            : !root.flat ? root.tone
            : hover.hovered ? root.tone : Qt.alpha(root.tone, 0.6)
        LucideIcon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: root.flat ? 15 : Theme.iconS
            color: row.ink
        }
        PopText {
            visible: root.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            role: root.roomy ? "row" : "body"
            color: row.ink
            text: root.text
        }
        PopText {
            visible: root.hint !== ""
            anchors.verticalCenter: parent.verticalCenter
            role: "note"
            color: Theme.subdued
            text: root.hint
        }
    }
    HoverHandler {
        id: hover
        margin: root.flat ? 6 : 0
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        margin: root.flat ? 6 : 0
        gesturePolicy: TapHandler.WithinBounds
        onTapped: root.clicked()
    }
}
