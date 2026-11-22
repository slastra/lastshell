import QtQuick
import "overlays/Fuzzy.js" as Fuzzy

// A searchable select: one of many, found by typing. It sits where a row
// opened it (in a Drawer, under the row) and while `active` it holds the
// keyboard: the popout takes a focus grab and stays up with the pointer
// gone, and a click anywhere outside lets go.
//
//   ┌─────────────────────────────────────────┐
//   │ ⌕ ons▏ .......................... 2 of 31 │
//   ├─────────────────────────────────────────┤
//   │ Onyx ................ American male  ✓ │
//   │ Sonnet .............. American female  │
//   └─────────────────────────────────────────┘
//
// Typing filters (matched letters marked, as in the modal pickers), ↑ ↓
// move, Enter picks, Esc clears the query and then closes. The current
// option carries the check; the cursor is the selection plate.
//
//   options   [{key, label, detail}]; detail is searched and shown dim
//   current   the key in use, where the cursor starts
//   noun      what the count counts
//   active    hold the keyboard; the Drawer's `open`, so a closing
//             select gives the keys back before it has slid shut
//   picked(key), dismissed()
Item {
    id: root
    property var options: []
    property string current: ""
    property string noun: "options"
    property bool active: true
    property int rows: 6
    signal picked(string key)
    signal dismissed()

    property string query: ""
    property int cursor: 0

    width: parent ? parent.width : 0
    // An outlined box: the search line, a seam, the list. The rows' plates
    // sit just inside the hairline.
    readonly property int inset: Theme.hairline + Theme.rowGap
    implicitHeight: inner.height + 2 * inset
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: Theme.innerRadius
        color: "transparent"
        border.width: Theme.hairline
        border.color: Theme.border
    }

    readonly property var filtered: {
        if (query === "") return options.map(o => Object.assign({ _idx: [] }, o))
        const out = []
        for (const o of options) {
            const m = Fuzzy.match(query, o.label + " " + (o.detail ?? ""))
            if (m.score > 0)
                out.push(Object.assign({ _score: m.score, _idx: m.idx,
                                         _band: Fuzzy.band(query, o.label, o.detail) }, o))
        }
        return out.sort((a, b) => b._band - a._band || b._score - a._score || a.label.localeCompare(b.label))
    }
    onQueryChanged: { cursor = 0; pointerLive = false }
    onCursorChanged: if (!pointerLive) list.keepInView()   // the pointer's row is already in view
    onFilteredChanged: if (cursor >= filtered.length) cursor = Math.max(0, filtered.length - 1)

    function pick() {
        const o = filtered[cursor]
        if (o) root.picked(o.key)
    }

    // The popout this sits in: the card names it. Looked up when the keys
    // are claimed, since a Loader parents its item after building it.
    function popout() {
        for (let p = parent; p; p = p.parent)
            if (p.popout !== undefined) return p.popout
        return null
    }
    property var holder: null
    function claim() {
        holder = popout()
        if (holder) holder.takeKeys(keys)
        keys.forceActiveFocus()
    }
    function release() {
        if (holder) holder.releaseKeys(keys)
        holder = null
    }
    onActiveChanged: active ? claim() : release()
    Component.onCompleted: {
        cursor = Math.max(0, options.findIndex(o => o.key === current))
        if (active) Qt.callLater(claim)
        // the current option a little above the middle, rows square to
        // the list's edges (centering it cut a row in half at each end)
        const top = Math.max(0, Math.min(cursor - Math.floor((rows - 1) / 2), options.length - rows))
        Qt.callLater(() => list.contentY = top * list.step)
    }
    Component.onDestruction: release()

    // One cursor for keys and pointer, as in the modal pickers: the pointer
    // takes it only once it has really moved, so a list rebuilt by a
    // keystroke under a resting pointer keeps the keys' row.
    property bool pointerLive: false
    property point pointerAt: Qt.point(-1, -1)

    Column {
        id: inner
        x: root.inset; y: root.inset
        width: root.width - 2 * root.inset
        spacing: Theme.gapTight

        Item { // the query line, which is also what holds the keys
            id: keys
            width: parent.width
            height: Theme.rowH(false)
            // the popout lost its grab to a click outside
            function keysLost() { root.dismissed() }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape)
                    root.query !== "" ? root.query = "" : root.dismissed()
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.pick()
                else if (event.key === Qt.Key_Down) { root.pointerLive = false; root.cursor = Math.min(root.filtered.length - 1, root.cursor + 1) }
                else if (event.key === Qt.Key_Up) { root.pointerLive = false; root.cursor = Math.max(0, root.cursor - 1) }
                else if (event.key === Qt.Key_Backspace)
                    root.query = root.query.slice(0, -1)
                else if (event.text && event.text >= " " && event.key !== Qt.Key_Delete)
                    root.query += event.text
                else
                    return
                event.accepted = true
            }

            Row { // lined up with the rows' text, which sits Theme.gap in
                x: Theme.gap
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.gap
                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: Theme.iconS
                    color: keys.activeFocus ? Theme.accent : Theme.neutral
                }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    PopText { id: typed; role: "body"; text: root.query }
                    Rectangle { // the caret, blinking while the keys are ours
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2 * Theme.hairline
                        height: typed.implicitHeight
                        color: Theme.accent
                        visible: keys.activeFocus
                        SequentialAnimation on opacity {
                            running: keys.activeFocus; loops: Animation.Infinite
                            NumberAnimation { to: 0; duration: Theme.blinkDuration }
                            NumberAnimation { to: 1; duration: Theme.blinkDuration }
                        }
                    }
                }
            }
            PopText {
                anchors.right: parent.right
                anchors.rightMargin: Theme.gap
                anchors.verticalCenter: parent.verticalCenter
                role: "meta"
                color: Theme.neutral
                text: root.query === "" ? `${root.options.length} ${root.noun}`
                                        : `${root.filtered.length} of ${root.options.length}`
            }
            Rectangle { // the seam, from outline to outline
                anchors.bottom: parent.bottom
                x: Theme.hairline - root.inset
                width: root.width - 2 * Theme.hairline
                height: Theme.hairline
                color: Theme.seam
            }
            TapHandler { onTapped: keys.forceActiveFocus() }
        }

        Item {
            width: parent.width
            // sized by the options, not the matches: typing must not move the
            // popout, which grows upward, under the hand
            height: Math.max(1, Math.min(root.options.length, root.rows)) * (Theme.rowH(false) + list.spacing)

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: Theme.rowGap
                boundsBehavior: Flickable.StopAtBounds
                snapMode: ListView.SnapToItem    // the wheel moves by whole rows
                model: root.filtered
                currentIndex: root.cursor
                keyNavigationEnabled: false
                highlight: RowPlate { selected: true }
                highlightMoveDuration: Theme.animDuration
                highlightResizeDuration: 0
                // Scrolled here, a whole row at a time, keeping a row of context
                // either side of the cursor; the view's own highlight range
                // scrolls by pixels and left rows cut at the edges.
                readonly property real step: Theme.rowH(false) + spacing
                function keepInView() {
                    const last = Math.max(0, count - root.rows)
                    let top = Math.round(contentY / step)
                    if (root.cursor < top + 1) top = root.cursor - 1
                    else if (root.cursor > top + root.rows - 2) top = root.cursor - root.rows + 2
                    contentY = Math.max(0, Math.min(last, top)) * step
                }
                Behavior on contentY { enabled: !list.moving; NumberAnimation { duration: Theme.animDuration; easing.type: Easing.OutCubic } }
                // a JS-array model resets the view: put the cursor back on it
                onModelChanged: Qt.callLater(() => currentIndex = Qt.binding(() => root.cursor))

                HoverHandler {
                    onPointChanged: {
                        const p = point.scenePosition
                        if (root.pointerAt.x < 0) { root.pointerAt = p; return }
                        if (Math.abs(p.x - root.pointerAt.x) + Math.abs(p.y - root.pointerAt.y) > 3) {
                            root.pointerLive = true
                            root.pointerAt = p
                        }
                    }
                }

                delegate: PopItem {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    bleed: 0                 // the list clips at its edge
                    plated: false            // the view's highlight is the plate
                    interactive: true
                    selected: index === root.cursor
                    titleFormat: Text.StyledText
                    title: Fuzzy.highlight(modelData.label, modelData._idx, Theme.warn.toString())
                    trailing: modelData.detail ?? ""
                    trailingItem: LucideIcon {
                        name: "check"
                        size: Theme.iconS
                        color: Theme.accent
                        opacity: row.modelData.key === root.current ? 1 : 0
                    }
                    onClicked: root.picked(modelData.key)
                    function point() { if (hovered && root.pointerLive) root.cursor = index }
                    onHoveredChanged: point()
                    Connections { target: root; function onPointerLiveChanged() { row.point() } }
                }
            }

            PopText {
                visible: root.filtered.length === 0
                anchors.centerIn: parent
                role: "meta"
                color: Theme.textMuted
                text: "no matches"
            }
        }
    }
}
