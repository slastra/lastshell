import Quickshell
import QtQuick

// Hover popout for a chip: a card floating just clear of the bar. It fades in
// while it settles away from the bar across that gap, and leaves the same
// way, quicker.
// Shows while the chip OR the card is hovered, with a grace timer so the
// pointer can travel between them. Never QtQuick ToolTip — that renders
// inside the bar window and clips.
//
// Every popout is the same sheet, top to bottom:
//
//   title ......... status     what this is, and its reading right now
//   ──────────────────────
//   body                       rows (KeyValueRow), meters, graphs, lists;
//                              a Divider between unrelated groups
//   ──────────────────────
//   note                       how to act on it, or where the data is from
//
// What goes where, the same in every popout:
//
//   title    what the chip is: a fixed lowercase noun, never a reading
//   status   its reading or verdict right now, in a tone
//   body     the picture of that reading first (a meter, a slider, a graph
//            with a PopNote caption under it saying what it plots and over
//            how long), then the rows, then a Divider and the controls
//   note     what the chip itself does, always in this form and order:
//            "click: …  ·  right-click: …  ·  scroll: …", then where the
//            data is from. Every chip that acts on a click says so here.
//
// Type: title 14 bold, body 13, secondary 12 dimmed, note 11 faint. Width is
// one of Theme.popS / popM / popL. Children are the body and can size
// themselves with `width: parent.width`. A body that runs a timer or draws
// a live graph keys it on `showing`.
PopupWindow {
    id: root

    required property Chip owner          // the chip; edge and hover follow it
    property string edge: owner.edge
    property bool ownerHovered: owner.hovered

    property string title: ""
    property string status: ""
    property color tone: Theme.text      // the status word's color
    // what the chip does, said in one fixed form: "click: …  ·  right-click:
    // …  ·  scroll: …". Only a gesture the chip gives no cue for goes here.
    property string click: ""
    property string rightClick: ""
    property string scroll: ""
    property string note: ""
    readonly property string gestures: [
        click ? `click: ${click}` : "",
        rightClick ? `right-click: ${rightClick}` : "",
        scroll ? `scroll: ${scroll}` : "",
        note,
    ].filter(s => s).join("  ·  ")
    property int sheetWidth: Theme.popS
    property int spacing: 8
    default property alias content: body.data

    // The gallery overlay borrows the card: while `slot` is set the card
    // sits in that item, in the gallery's window, and hover opens nothing.
    property Item slot: null
    readonly property bool pinned: slot !== null
    // the content is on a screen, here or in the gallery: what a body's
    // timers and live graphs run by, never `visible`
    readonly property bool showing: visible || pinned
    // what the gallery calls it: the chip's type and the title
    readonly property string label: {
        const type = (String(owner).match(/^[A-Za-z]+/) ?? ["Popout"])[0]
        return title !== "" ? `${type} · ${title}` : type
    }
    readonly property real cardWidth: card.implicitWidth
    readonly property real cardHeight: card.implicitHeight
    onSlotChanged: {
        if (pinned) { hideTimer.stop(); card.open = false; visible = false }
        card.parent = slot ?? contentItem
    }
    Component.onCompleted: PopoutRegistry.add(root)
    Component.onDestruction: PopoutRegistry.remove(root)

    readonly property bool shouldShow: !pinned && (ownerHovered || cardHover.hovered)

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight + Theme.popoutGap
    color: "transparent"
    visible: false

    anchor {
        item: owner
        edges: edge === "top" ? Edges.Bottom : Edges.Top
        gravity: edge === "top" ? Edges.Bottom : Edges.Top
    }

    onShouldShowChanged: {
        if (shouldShow) {
            PopoutRegistry.current = root
            hideTimer.stop(); visible = true; if (backingWindowVisible) card.open = true
        }
        else hideTimer.restart()
    }
    Connections {
        target: PopoutRegistry
        function onCurrentChanged() {
            if (PopoutRegistry.current === root || root.shouldShow || !card.open) return
            hideTimer.stop()
            card.open = false
        }
    }
    // animate only once the surface is mapped, or the start of it is never seen
    onBackingWindowVisibleChanged: if (backingWindowVisible && shouldShow) card.open = true
    Timer {
        id: hideTimer
        interval: Theme.popoutGrace
        onTriggered: if (!root.shouldShow) {
            card.open = false
            if (card.reveal === 0) root.visible = false
        }
    }

    Card {
        id: card
        property bool open: false
        // the window spans chip edge to card; the gap is its transparent end
        anchors.horizontalCenter: parent.horizontalCenter
        // 0 = hidden, against the bar; 1 = shown, the gap away from it
        property real reveal: open ? 1 : 0
        Behavior on reveal { NumberAnimation {
            duration: card.open ? Theme.slideDuration : Theme.animDuration
            easing.type: card.open ? Easing.OutCubic : Easing.InCubic
        } }
        onRevealChanged: if (reveal === 0 && !open) root.visible = false
        opacity: root.pinned ? 1 : reveal
        y: root.pinned ? 0 : (root.edge === "top" ? reveal : 1 - reveal) * Theme.popoutGap
        implicitWidth: sheet.width + 2 * Theme.popPad
        implicitHeight: sheet.height + 2 * Theme.popPad

        Column {
            id: sheet
            x: Theme.popPad; y: Theme.popPad
            width: root.sheetWidth
            spacing: root.spacing

            PopoutHeader {
                visible: root.title !== ""
                width: parent.width
                title: root.title
                status: root.status
                tone: root.tone
            }
            Divider { visible: root.title !== "" && body.height > 0; width: parent.width }
            Column {
                id: body
                visible: height > 0
                width: parent.width
                spacing: root.spacing
            }
            Divider { visible: root.gestures !== ""; width: parent.width }
            PopNote { visible: root.gestures !== ""; width: parent.width; text: root.gestures }
        }

        HoverHandler { id: cardHover }
    }
}
