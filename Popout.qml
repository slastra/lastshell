import Quickshell
import Quickshell.Hyprland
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
//   Title ......... Verdict
//   ──────────────────────
//   body
//   ──────────────────────
//   click: …  ·  right-click: …  ·  scroll: …
//
// A body is assembled from the kit and from nothing else, and states no
// size, color or spacing of its own (scripts/lint-kit.py holds it to that):
//
//   PopLevel      a name and value on a line, the bar under it
//   PopReading    the same line over any other picture: a graph, a Segmented
//   KeyValueRow   a fact: key left, value right
//   PopItem       a row of a list;  Drawer  what a row opens under it
//   PopSelect     one of many, found by typing (it takes the keyboard)
//   PopSwitch     a setting
//   PopAction     a button;  Segmented  one of n
//   Divider       between groups;  SectionLabel  starts a named one
//   PopText       prose
//
// and from the instruments, which draw themselves from Theme's tokens: the
// graphs, Calendar, ThreatRibbon, StormMap, VoiceNow, VoiceMark, ReaderPanel.
//
// What goes where:
//
//   1. The title is a fixed noun in sentence case. The status is a verdict
//      word (Muted, Stale, Present), never a number the body shows. No
//      verdict, no status.
//   2. A fact is said once. A number lives on its level's line and the bar
//      is its picture; no row repeats the status, no caption the title.
//   3. Readings first, then facts, then lists, then the controls.
//   4. In a reading the name and value are above the picture and the
//      caption under it. A caption adds a span, a unit or a threshold.
//   5. The note is `click`, `rightClick` and `scroll`: only a gesture the
//      chip gives no cue for. Where data came from is not said; stale data
//      is a verdict.
//
// Width is one of Theme.popS / popM / popL. A body that runs a timer or
// draws a live graph keys it on `showing`.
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
    readonly property string gestures: [
        click ? `click: ${click}` : "",
        rightClick ? `right-click: ${rightClick}` : "",
        scroll ? `scroll: ${scroll}` : "",
    ].filter(s => s).join("  ·  ")
    property int sheetWidth: Theme.popS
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

    // The keyboard, for a part that takes typing (PopSelect). While one
    // holds it the popout takes a focus grab, so keys come here, and stays
    // up with the pointer gone; a click outside ends the grab and tells
    // the holder through keysLost().
    property Item keyHolder: null
    function takeKeys(item) { keyHolder = item }
    function releaseKeys(item) { if (keyHolder === item) keyHolder = null }
    HyprlandFocusGrab {
        windows: [root]
        // on the mapped surface: a grab on an unmapped one silently no-ops
        active: root.keyHolder !== null && !root.pinned && root.backingWindowVisible
        onCleared: {
            const held = root.keyHolder
            root.keyHolder = null
            if (held) held.keysLost()
        }
    }

    readonly property bool shouldShow: !pinned && (ownerHovered || cardHover.hovered || keyHolder !== null)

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
        readonly property var popout: root   // how a part inside finds its popout (PopSelect)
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
            spacing: Theme.gap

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
                spacing: Theme.gap
            }
            Divider { visible: root.gestures !== ""; width: parent.width }
            PopNote { visible: root.gestures !== ""; width: parent.width; text: root.gestures }
        }

        HoverHandler { id: cardHover }
    }
}
