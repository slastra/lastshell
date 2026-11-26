import QtQuick
import Quickshell
import ".."  // root module: Chit, Theme, SyncedList
import "Hints.js" as Hints
import "NoteColors.js" as NoteColors

// The chit board (Super+Shift+I): every note as a card, Keep-style. Type to
// filter; arrows move; Enter opens a note over the board in NotePanel, the
// same surface as the composer; Ctrl+N starts a new note there. Ctrl+P
// pins, Ctrl+E archives, Ctrl+Delete moves to the trash, Tab steps through
// Notes, Archive and Trash. Lists check off right on their cards.
Overlay {
    id: root

    cardWidth: Math.min(1180, width - 80)
    contentPadding: 2

    property string query: ""
    property string scope: "notes"          // notes | archive | trash
    property string cursorId: ""            // the selected card's note
    property string editing: ""             // the note open in the panel
    property bool composing: false          // a new note in the panel
    readonly property bool panelOpen: editing !== "" || composing

    // the file picker: the board steps aside while it is up
    property bool picking: false
    function stepAside(on) { picking = on; open = !on }
    readonly property var scopes: [
        { value: "notes", label: "Notes" },
        { value: "archive", label: "Archive" },
        { value: "trash", label: "Trash" },
    ]

    readonly property int colWidth: 260
    readonly property int cols: Math.max(2, Math.floor((cardWidth - 36 + Theme.gapLoose) / (colWidth + Theme.gapLoose)))
    onColsChanged: masonry.relayout()
    // as tall as the cards need, within the screen; an editor gets room too
    readonly property int boardHeight: Math.min(height - 160,
        Math.max(panelOpen ? 560 : 280, masonry.height + 36))

    readonly property var shown: {
        const q = query.trim().toLowerCase()
        const inScope = n => scope === "trash" ? n.trashed
            : scope === "archive" ? (n.archived && !n.trashed)
            : (!n.archived && !n.trashed)
        const hit = n => q === "" || n.label.toLowerCase().includes(q) || n.body.toLowerCase().includes(q)
            || n.items.some(i => i.text.toLowerCase().includes(q))
        return Chit.notes.filter(n => inScope(n) && hit(n))
    }
    readonly property var current: shown.find(n => n.id === cursorId) ?? shown[0] ?? null

    // Stable delegates keyed by note id, so a state push updates cards in
    // place (no flicker, no thumbnail reload) and moved cards can glide.
    SyncedList { id: cardRows }
    onShownChanged: {
        cardRows.sync(shown, "id")
        if (!shown.some(n => n.id === cursorId)) cursorId = shown[0]?.id ?? ""
        masonry.relayout()
    }
    onOpenChanged: {
        if (picking) return
        if (open) {
            if (!panelOpen) {
                cursorId = shown[0]?.id ?? ""
                focusSearch.restart()
            }
            Chit.quiet(60)
        } else {
            editing = ""
            composing = false
            Chit.quiet(0)
        }
    }
    // the chip's note titles open a note straight into the panel
    function editNote(id) { cursorId = id; openNote(Chit.noteById(id)) }
    function compose() { editing = ""; composing = true; panel.begin() }
    function closePanel() { editing = ""; composing = false; focusSearch.restart() }
    Timer { id: focusSearch; interval: 30; onTriggered: search.forceActiveFocus() }
    Timer { interval: 45000; repeat: true; running: root.open; onTriggered: Chit.quiet(60) }

    // ---- actions on a note
    function pin(n) { Chit.set("note_state", n.id, "pinned", !n.pinned) }
    function archive(n) { Chit.set("note_state", n.id, "archived", !n.archived) }
    function trash(n) {
        if (!n.owned) { jolt(); return }
        Chit.set("notes", n.id, "trashed", n.trashed ? "" : new Date().toISOString())
    }
    function openNote(n) { if (!n) return; composing = false; editing = n.id; panel.begin() }

    // Arrow keys move by position: left and right to the nearest card in
    // the next column, up and down within the column.
    function move(dx, dy) {
        const at = masonry.boxes.find(b => b.id === current?.id)
        if (!at) return
        const mid = b => b.y + b.h / 2
        let pick = null
        if (dx !== 0) {
            const col = masonry.boxes.filter(b => b.col === at.col + dx)
            col.forEach(b => { if (!pick || Math.abs(mid(b) - mid(at)) < Math.abs(mid(pick) - mid(at))) pick = b })
        } else {
            const col = masonry.boxes.filter(b => b.col === at.col).sort((a, b) => a.y - b.y)
            pick = col[col.indexOf(at) + dy] ?? null
        }
        if (pick) cursorId = pick.id
    }

    function fill(name) { return name ? Qt.tint(Theme.surface, Qt.alpha(NoteColors.hue(name), 0.22)) : Theme.surface }
    function tone(name) { return NoteColors.hue(name) }
    function whenOf(s) {
        const d = new Date(s.replace(" ", "T"))
        return isNaN(d) ? "" : Qt.formatDateTime(d, "ddd MMM d hh:mm")
    }

    Connections {
        target: Chit
        function onFailed(error) { if (root.open && error !== "") root.jolt() }
    }

    Column {
        width: parent.width

        ModalHeader {
            icon: "sticky-note"
            showQuery: false

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                x: 48
                name: "search"
                color: Theme.textFaint
            }
            TextInput {
                id: search
                anchors.verticalCenter: parent.verticalCenter
                x: 72
                width: parent.width - x - scopeRow.width - 36
                clip: true
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fs(17)
                color: Theme.text
                selectionColor: Theme.selFill
                selectedTextColor: Theme.text
                cursorDelegate: Caret { active: search.activeFocus && root.open }
                text: root.query
                onTextEdited: root.query = text
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    const n = root.current
                    if (event.key === Qt.Key_Escape) {
                        if (root.query !== "") { root.query = ""; text = "" } else root.dismiss()
                    } else if (event.key === Qt.Key_Left && (text === "" || ctrl)) root.move(-1, 0)
                    else if (event.key === Qt.Key_Right && (text === "" || ctrl)) root.move(1, 0)
                    else if (event.key === Qt.Key_Up) root.move(0, -1)
                    else if (event.key === Qt.Key_Down) root.move(0, 1)
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.openNote(n)
                    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        const i = root.scopes.findIndex(s => s.value === root.scope)
                        const step = event.key === Qt.Key_Backtab ? -1 : 1
                        root.scope = root.scopes[(i + step + root.scopes.length) % root.scopes.length].value
                    }
                    else if (ctrl && event.key === Qt.Key_P && n) root.pin(n)
                    else if (ctrl && event.key === Qt.Key_E && n) root.archive(n)
                    else if (ctrl && event.key === Qt.Key_Delete && n) root.trash(n)
                    else if (ctrl && event.key === Qt.Key_N) root.compose()
                    else return
                    event.accepted = true
                }
                PopText {
                    visible: search.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    size: 17
                    color: Theme.textFaint
                    text: "Search notes"
                }
            }
            Segmented {
                id: scopeRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 18
                width: 300
                roomy: false
                options: root.scopes
                current: root.scope
                onPicked: value => { root.scope = value; search.forceActiveFocus() }
            }
        }

        Item {
            width: parent.width
            height: root.boardHeight

            Flickable {
                id: grid
                anchors.fill: parent
                anchors.margins: 18
                contentHeight: masonry.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                function reveal(box) {
                    if (box.y < contentY) contentY = box.y
                    else if (box.y + box.h > contentY + height) contentY = Math.min(box.y + box.h - height, contentHeight - height)
                }

                // Masonry: every card goes into whichever column is shortest
                // so far, by its real height, in the list's order.
                Item {
                    id: masonry
                    width: grid.width
                    readonly property real colW: (width - Theme.gapLoose * (root.cols - 1)) / root.cols
                    property var boxes: []      // [{id, col, x, y, h}] as last laid out
                    property bool settled: false

                    function relayout() { Qt.callLater(place) }
                    function place() {
                        const tops = new Array(root.cols).fill(0)
                        const out = []
                        for (let i = 0; i < cards.count; i++) {
                            const card = cards.itemAt(i)
                            if (!card || card.gone) continue
                            let col = 0
                            for (let c = 1; c < root.cols; c++) if (tops[c] < tops[col] - 1) col = c
                            card.x = col * (colW + Theme.gapLoose)
                            card.y = tops[col]
                            out.push({ id: card.key, col: col, x: card.x, y: card.y, h: card.height })
                            tops[col] += card.height + Theme.gapLoose
                        }
                        height = Math.max(0, Math.max(...tops) - Theme.gapLoose)
                        boxes = out
                        // the first layout lands in place; later ones glide
                        if (!settled && out.length > 0) settleTimer.restart()
                        const sel = out.find(b => b.id === root.current?.id)
                        if (sel) grid.reveal(sel)
                    }
                    Timer { id: settleTimer; interval: 60; onTriggered: masonry.settled = true }
                    onColWChanged: relayout()
                    Connections {
                        target: root
                        function onOpenChanged() { if (!root.open) masonry.settled = false }
                        function onCurrentChanged() {
                            const sel = masonry.boxes.find(b => b.id === root.current?.id)
                            if (sel) grid.reveal(sel)
                        }
                    }

                    Repeater {
                        id: cards
                        model: cardRows.model
                        NoteCard {
                            required property string key
                            required property var item
                            required property bool gone
                            visible: !gone
                            width: masonry.colW
                            note: item
                            selected: key === root.current?.id
                            onHeightChanged: masonry.relayout()
                            onPicked: { root.cursorId = key; root.openNote(note) }
                            Behavior on x { enabled: masonry.settled; NumberAnimation { duration: Theme.slideDuration; easing.type: Easing.OutCubic } }
                            Behavior on y { enabled: masonry.settled; NumberAnimation { duration: Theme.slideDuration; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }

            PopText {
                anchors.centerIn: parent
                visible: root.shown.length === 0
                size: 15
                color: Theme.textFaint
                text: !Chit.up ? "chitd isn't running"
                    : root.query !== "" ? "No notes match."
                    : root.scope === "trash" ? "The trash is empty."
                    : root.scope === "archive" ? "Nothing archived."
                    : "No notes yet. Ctrl+N starts one."
            }

            // a note (open or new) over the dimmed board
            Rectangle {
                anchors.fill: parent
                visible: root.panelOpen
                color: Qt.alpha(Theme.base, 0.75)
                MouseArea { anchors.fill: parent; onClicked: panel.close() }
                Rectangle {   // the panel's card: Plate, a hairline round it
                    anchors.centerIn: parent
                    width: panel.width + 2 * Theme.hairline
                    height: panel.height + 2 * Theme.hairline
                    color: Theme.surface
                    border.width: Theme.hairline
                    border.color: Theme.border
                    radius: Theme.overlayRadius
                    MouseArea { anchors.fill: parent }   // clicks inside stay inside
                    NotePanel {
                        id: panel
                        x: Theme.hairline; y: Theme.hairline
                        width: Math.min(680, root.cardWidth - 80)
                        mode: root.composing ? "new" : "edit"
                        noteId: root.editing
                        host: root
                        maxHeight: root.boardHeight - 40
                        onFinished: root.closePanel()
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

        ModalFooter {
            status: root.panelOpen ? "" : `${root.shown.length} ${root.shown.length === 1 ? "note" : "notes"}`
            hints: root.panelOpen ? [Hints.esc("back to the board")]
                : [Hints.move("move"), Hints.enter("open"), Hints.key("^P", "pin"), Hints.key("^E", "archive"),
                   Hints.key("^⌫", root.scope === "trash" ? "restore" : "trash"), Hints.key("^N", "new"),
                   Hints.tab("archive · trash"), Hints.esc()]
        }
    }

    // ---- a card on the board
    component NoteCard: Rectangle {
        id: card
        property var note
        property bool selected: false
        signal picked()

        readonly property var firstImage: note.files.find(f => f.image) ?? null
        readonly property var openItems: note.items.filter(i => !i.checked)

        height: cardCol.height + 24
        radius: Theme.innerRadius
        color: root.fill(note.color)
        border.width: selected ? 2 : Theme.hairline
        border.color: selected ? Theme.accent : (note.color ? Qt.alpha(root.tone(note.color), 0.5) : Theme.border)

        MouseArea { anchors.fill: parent; onClicked: card.picked() }

        Column {
            id: cardCol
            x: 12; y: 12
            width: parent.width - 24
            spacing: 6

            Image {
                visible: card.firstImage !== null && status === Image.Ready
                width: parent.width
                height: visible ? Math.min(width * 0.62, implicitHeight * width / Math.max(1, implicitWidth)) : 0
                source: card.firstImage ? (Chit.fileFor(card.firstImage.id, "320x320") ? "file://" + Chit.fileFor(card.firstImage.id, "320x320") : "") : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Row {
                width: parent.width
                spacing: 6
                PopText {
                    width: parent.width - (pinMark.visible ? pinMark.width + 6 : 0)
                    visible: card.note.title !== "" || (card.note.body === "" && card.note.items.length === 0)
                    size: 15
                    font.bold: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: card.note.label
                }
                LucideIcon { id: pinMark; visible: card.note.pinned; name: "pin"; color: Theme.accent }
            }
            PopText {
                visible: card.note.kind !== "list" && card.note.body !== ""
                width: parent.width
                size: 13
                color: Theme.text
                wrapMode: Text.Wrap
                maximumLineCount: 9
                elide: Text.ElideRight
                text: card.note.body
            }
            Repeater {
                model: card.note.kind === "list" ? card.openItems.slice(0, 8) : []
                Row {
                    required property var modelData
                    width: cardCol.width
                    spacing: 8
                    LucideIcon {
                        name: "square"
                        color: Theme.neutral
                        // a MouseArea, not a TapHandler: it keeps the click
                        // from also opening the card
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            onClicked: Chit.set("items", modelData.id, "checked", true)
                        }
                    }
                    PopText {
                        width: parent.width - 24
                        size: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: modelData.text
                    }
                }
            }
            PopText {
                visible: card.note.kind === "list" && (card.openItems.length > 8 || card.note.done > 0)
                size: 12
                color: Theme.textFaint
                text: [card.openItems.length > 8 ? `${card.openItems.length - 8} more` : "",
                       card.note.done > 0 ? `${card.note.done} checked` : ""].filter(s => s).join(" · ")
            }
            Row {
                visible: card.note.reminder !== "" || card.note.shared || card.note.files.length > 0
                spacing: 10
                Row {
                    visible: card.note.reminder !== ""
                    spacing: 4
                    LucideIcon { name: "bell"; color: Theme.neutral; font.pixelSize: 12 }
                    PopText { size: 12; color: Theme.neutral; text: root.whenOf(card.note.reminder) }
                }
                LucideIcon { visible: card.note.shared; name: "users"; color: Theme.neutral; font.pixelSize: 12 }
                Row {
                    visible: card.note.files.length > 0
                    spacing: 4
                    LucideIcon { name: "paperclip"; color: Theme.neutral; font.pixelSize: 12 }
                    PopText { size: 12; color: Theme.neutral; text: String(card.note.files.length) }
                }
            }
        }
    }
}
