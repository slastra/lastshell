import QtQuick

// One row of a list: a leading mark, a title, an optional subtitle under
// it, something trailing, and an optional detail under all of that. Every
// list in a popout or modal is made of these.
//
//   icon / iconTone   the usual leading mark; `leading` takes any item
//                     instead (a RingIcon, a StateDot, an image)
//   title / tone      one line unless titleLines says otherwise (0 = wrap)
//   subtitle          subtitleLines: 1 elides, n caps at n lines, 0 wraps
//   trailing          text at the right of the title line; `trailingItem`
//                     takes any item there (a sparkline, a switch, a check)
//   detail            the default slot: what hangs under the text (a
//                     command, a picker). Taps and hover stop above it.
//   interactive       the row takes hover and emits clicked(); a row that
//                     does nothing must not light up under the pointer
//   selected          the one selection look (RowPlate)
Item {
    id: root
    property string icon: ""
    property color iconTone: Theme.neutral
    property alias leading: leadSlot.data
    property string title: ""
    property color tone: Theme.text
    property int titleLines: 1
    property int titleElide: Text.ElideRight
    property bool italic: false
    property int titleFormat: Text.PlainText   // StyledText for a title with marked letters
    property string subtitle: ""
    property int subtitleLines: 1
    property string trailing: ""
    property color trailingTone: Theme.neutral
    property alias trailingItem: trail.data
    default property alias detail: under.data
    property bool interactive: false
    property bool selected: false
    // false in a list that draws the plate itself, as one highlight that
    // glides from row to row: the row then only reports hover and clicks
    property bool plated: true
    // how far the plate reaches past the text on each side, so the text
    // itself stays on the sheet's edge; 0 inside a clipped list
    property int bleed: Theme.rowPad
    readonly property int pad: bleed > 0 ? 0 : Theme.gap
    property bool roomy: Theme.roomyOf(root)
    readonly property bool hovered: hover.hovered
    signal clicked()

    width: parent ? parent.width : 0
    // what the row would need on one line: a menu sizes its card by this
    implicitWidth: 2 * pad + (lead.width > 0 ? lead.width + Theme.gap : 0) + name.implicitWidth
        + (tail.width > 0 ? tail.width + Theme.gap : 0)
    // A detail that brings its own lead-in (Drawer: the gap is inside the
    // height it animates) gets none here. A fixed gap that came and went
    // with it made a fold jump by the gap at each end, and two folds
    // trading places grow by it midway.
    // It also runs the plate's full width, edge to edge with the row's
    // plate above it, where any other detail hangs under the text.
    readonly property bool folds: under.children.length > 0 && under.children[0].leadIn !== undefined
    readonly property int detailGap: folds ? 0 : Theme.gapTight
    implicitHeight: head.height + (under.height > 0 ? detailGap + under.height : 0)

    Item {
        id: head
        width: parent.width
        // A row the pointer can hit has a floor, and keeps the plate's
        // padding above and below whatever is tallest on it, the mark
        // included (a ring beside two lines). A row of plain facts is as
        // tall as its text.
        height: root.interactive
            ? Math.max(Theme.rowH(root.roomy), Math.max(words.height, lead.height) + 2 * Theme.rowPad)
            : Math.max(words.height, lead.height)

        RowPlate {
            visible: root.plated
            anchors.fill: parent
            anchors.leftMargin: -root.bleed
            anchors.rightMargin: -root.bleed
            hovered: root.interactive && hover.hovered
            selected: root.selected
        }

        Item {
            id: lead
            x: root.pad
            // a mark no taller than the title sits on the title's line; a
            // taller one (a ring beside two lines) centers on the text
            y: Math.round(words.y + (height <= name.height * 1.5 ? (name.height - height) / 2 : (words.height - height) / 2))
            // the icon when one is named, else whatever `leading` holds
            width: root.icon !== "" ? glyph.implicitWidth : leadSlot.childrenRect.width
            height: root.icon !== "" ? glyph.implicitHeight : leadSlot.childrenRect.height
            Item { id: leadSlot }
            LucideIcon {
                id: glyph
                visible: root.icon !== ""
                name: root.icon
                size: root.roomy ? Theme.type.row : Theme.iconS
                color: root.selected ? Theme.accent : root.iconTone
            }
        }
        Column {
            id: words
            x: root.pad + (lead.width > 0 ? lead.width + Theme.gap : 0)
            width: head.width - x - root.pad - (tail.width > 0 ? tail.width + Theme.gap : 0)
            anchors.verticalCenter: parent.verticalCenter
            PopText {
                id: name
                width: parent.width
                role: root.roomy ? "row" : "body"
                text: root.title
                color: root.selected ? Theme.accent : root.tone
                font.italic: root.italic
                elide: root.titleLines === 0 ? Text.ElideNone : root.titleElide
                wrapMode: root.titleLines === 1 ? Text.NoWrap : Text.Wrap
                maximumLineCount: root.titleLines > 0 ? root.titleLines : 9999
                textFormat: root.titleFormat
            }
            PopText {
                visible: root.subtitle !== ""
                width: parent.width
                role: root.roomy ? "body" : "meta"
                color: Theme.neutral
                text: root.subtitle
                elide: root.subtitleLines === 0 ? Text.ElideNone : Text.ElideRight
                wrapMode: root.subtitleLines === 1 ? Text.NoWrap : Text.Wrap
                maximumLineCount: root.subtitleLines > 0 ? root.subtitleLines : 9999
                textFormat: Text.PlainText
            }
        }
        Row {
            id: tail
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            // on the title's line, whatever hangs under it
            y: Math.round(words.y + (name.height - height) / 2)
            spacing: Theme.gap
            PopText {
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                role: "meta"
                color: root.trailingTone
                text: root.trailing
            }
            Item {
                id: trail
                anchors.verticalCenter: parent.verticalCenter
                visible: width > 0
                width: childrenRect.width
                height: childrenRect.height
            }
        }

        HoverHandler {
            id: hover
            enabled: root.interactive
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: root.interactive
            gesturePolicy: TapHandler.WithinBounds   // a control inside the row keeps its own taps
            onTapped: root.clicked()
        }
    }
    Item {
        id: under
        y: head.height + root.detailGap
        x: root.folds ? -root.bleed : words.x
        width: root.folds ? root.width + 2 * root.bleed : root.width - x
        height: childrenRect.height
    }
}
