import QtQuick
import ".."  // root module: Theme and friends
import "Fuzzy.js" as Fuzzy
import "Hints.js" as Hints

// Shared switcher/launcher chrome, cut into three sections:
//   header  identity icon + the query (fixed caret, no placeholder ghost)
//   body    the filtered list with its gliding rose-outline cursor
//   footer  key hints and the live result count
Overlay {
    id: root

    property var items: []
    property string query: ""
    property string typeIcon: "search"   // lucide name marking what this modal is
    property int visibleRows: 12         // viewport height; matches beyond it scroll
    // the footer: what moving, Enter and Esc do here, any keys beyond those
    // (Hints.js), and what the list is busy doing
    property string moveVerb: "select"
    property string enterVerb: "open"
    property string escVerb: "close"
    property var extraHints: []
    property string status: ""
    property string noun: "items"       // what the count counts
    // Optional scopes: named subsets of the list ([{ label, count }]), shown
    // in the header. With any, Tab steps through them instead of down the
    // list; the caller narrows `items` to the one at `scope`.
    property var scopes: []
    property int scope: 0
    onScopeChanged: cursor = 0
    signal activated(var item)
    // Delete on the row under the cursor. The overlay stays open, so a
    // caller that drops the row from `items` lets several go in a row;
    // one that ignores the signal makes the key a no-op.
    signal removeRequested(var item)

    cardWidth: 560
    contentPadding: 2  // sections run full-bleed inside the card border
    readonly property int rowH: 40

    // Order: tier, then match band (Fuzzy.band), then the caller's weight
    // (usage/recency), then fuzzy score, then label for a stable list.
    // An item's optional `tier` lifts it above every lower tier, but only
    // while a word in its text starts with the query (band 3+): a loose
    // hit in a long title ("fire" across "linkify-…-firmware", any lone
    // letter mid-word) is noise and has to compete like everything else.
    readonly property var filtered: {
        const out = []
        for (const it of items) {
            const m = Fuzzy.match(query, it.label + " " + (it.sublabel ?? ""))
            if (m.score > 0) {
                const band = Fuzzy.band(query, it.label, it.sublabel)
                out.push(Object.assign({
                    _score: m.score, _idx: m.idx, _band: band,
                    _tier: it.tier && band >= 3 ? it.tier : 0,
                }, it))
            }
        }
        out.sort((a, b) => b._tier - a._tier || b._band - a._band
            || (b.weight ?? 0) - (a.weight ?? 0) || b._score - a._score
            || a.label.localeCompare(b.label))
        return out   // no truncation — the list scrolls
    }
    property int cursor: 0
    onQueryChanged: { cursor = 0; stillPointer() }
    // One cursor for keys and pointer. The pointer takes it only after it
    // has really moved: every keystroke rebuilds the rows, and one landing
    // under a pointer at rest must not steal the cursor from the keys.
    property bool pointerLive: false
    property bool pointerSeen: false
    property point pointerAt
    function stillPointer() { pointerLive = false; pointerSeen = false }
    // a row removed from under the cursor: stay on the last one left
    onFilteredChanged: if (cursor >= filtered.length) cursor = Math.max(0, filtered.length - 1)
    onOpenChanged: if (open) { query = ""; cursor = 0; stillPointer() }

    function activate() {
        if (filtered[cursor]) { activated(filtered[cursor]); dismiss() }
    }

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape)
                root.query !== "" ? root.query = "" : root.dismiss()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.activate()
            else if (root.scopes.length > 0 && event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))
                root.scope = (root.scope + 1) % root.scopes.length
            else if (root.scopes.length > 0 && event.key === Qt.Key_Backtab)
                root.scope = (root.scope + root.scopes.length - 1) % root.scopes.length
            else if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                root.stillPointer()
                root.cursor = Math.min(root.filtered.length - 1, root.cursor + 1)
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                root.stillPointer()
                root.cursor = Math.max(0, root.cursor - 1)
            }
            else if (event.key === Qt.Key_Backspace)
                root.query = root.query.slice(0, -1)
            else if (event.key === Qt.Key_Delete) { // its text is 0x7f: keep it out of the query
                if (root.filtered[root.cursor]) {
                    list.keepY = list.contentY
                    root.removeRequested(root.filtered[root.cursor])
                    Qt.callLater(list.forgetY)   // a caller that kept the row: nothing to restore
                }
            }
            else if (event.text && event.text >= " ")
                root.query += event.text
            else
                return
            event.accepted = true
        }

        ModalHeader {
            icon: root.typeIcon; query: root.query; active: root.open

            Segmented { // the scopes; Tab steps through them
                visible: root.scopes.length > 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 18
                width: root.scopes.length * 92
                roomy: false
                options: root.scopes.map((sc, i) => ({ value: i, label: sc.count !== undefined ? `${sc.label} ${sc.count}` : sc.label }))
                current: root.scope
                onPicked: v => root.scope = v
            }
        }

        Item { // ── body: a real ListView — wheel scrolls, cursor follows,
               //    the rose outline is the view's own gliding highlight
            width: parent.width
            height: (Math.max(1, Math.min(root.filtered.length, root.visibleRows)) * (root.rowH + 2)) + 18

            ListView {
                id: list
                x: 10; y: 10
                width: parent.width - 20
                height: parent.height - 20
                clip: true
                spacing: 2
                model: root.filtered
                currentIndex: root.cursor
                keyNavigationEnabled: false
                boundsBehavior: Flickable.StopAtBounds

                // A JS-array model changes by full reset, which sends the
                // view back to its first row and the top of the list. After
                // one, put the cursor row back (the currentIndex binding does
                // not re-fire for a cursor that did not move). After a Delete
                // put the scroll offset back too, and skip the glide so the
                // outline does not fly down from row one.
                property real keepY: -1
                property bool settling: false
                function forgetY() { keepY = -1 }
                function resync() {
                    settling = true
                    if (keepY >= 0)
                        contentY = Math.max(0, Math.min(keepY, contentHeight - height))
                    currentIndex = Qt.binding(() => root.cursor)
                    settling = false
                }
                onModelChanged: Qt.callLater(resync)

                HoverHandler { // has the pointer moved since the rows last changed?
                    onPointChanged: {
                        // in the window, not in the list: the card slides a
                        // few pixels as it opens, under a pointer that has not moved
                        const p = point.scenePosition
                        if (!root.pointerSeen) { root.pointerSeen = true; root.pointerAt = p; return }
                        if (Math.abs(p.x - root.pointerAt.x) + Math.abs(p.y - root.pointerAt.y) > 3) root.pointerLive = true
                    }
                }

                highlight: RowPlate { selected: true }
                highlightMoveDuration: settling ? 0 : 110
                highlightResizeDuration: 0
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: root.rowH
                preferredHighlightEnd: height - root.rowH

                delegate: PopItem {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    bleed: 0            // the list clips at its edge
                    plated: false       // the view's highlight is the plate
                    interactive: true
                    selected: index === root.cursor
                    icon: modelData.lucideIcon ?? ""
                    leading: Image {
                        visible: source != ""
                        width: visible ? 20 : 0
                        height: width
                        source: row.modelData.iconSource ?? ""
                        sourceSize: Qt.size(40, 40)
                    }
                    titleFormat: Text.StyledText
                    title: Fuzzy.highlight(modelData.label, modelData._idx, Theme.warn.toString())
                    trailingItem: Row {
                        spacing: Theme.gap
                        Row { // a scheme's own colors, drawn in them (not the theme's)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Repeater {
                                model: row.modelData.swatches ?? []
                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: index === 0 ? 22 : 12; height: 12
                                    color: modelData
                                    // the background swatch may be the card's own color: outline it
                                    border.width: index === 0 ? 1 : 0
                                    border.color: Theme.border
                                }
                            }
                        }
                        LucideIcon { // what is in use now, else the item's own trailing glyph
                            visible: (row.modelData.current ?? false) || (row.modelData.trailIcon ?? "") !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            name: row.modelData.current ? "check" : row.modelData.trailIcon ?? ""
                            size: 14
                            color: row.modelData.current ? Theme.accent : Theme.textFaint
                        }
                    }
                    onClicked: { root.cursor = index; root.activate() }
                    // the pointer takes the cursor, once it has really moved
                    function point() { if (hovered && root.pointerLive) root.cursor = index }
                    onHoveredChanged: point()
                    Connections { target: root; function onPointerLiveChanged() { row.point() } }
                }
            }

            Rectangle { // top fade: content continues above
                visible: !list.atYBeginning && list.contentHeight > list.height
                anchors.top: list.top
                x: list.x; width: list.width; height: 18
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.surface }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Rectangle { // bottom fade: content continues below
                visible: !list.atYEnd && list.contentHeight > list.height
                anchors.bottom: list.bottom
                x: list.x; width: list.width; height: 18
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: Theme.surface }
                }
            }

            EmptyState {
                visible: root.filtered.length === 0
                anchors.centerIn: parent
                text: "no matches"
            }
        }

        ModalFooter {
            status: root.status
            hints: [Hints.move(root.moveVerb), Hints.enter(root.enterVerb)].concat(root.extraHints, [Hints.esc(root.escVerb)])
            count: (root.query === "" ? `${root.items.length}` : `${root.filtered.length} of ${root.items.length}`) + " " + root.noun
        }
    }
}
