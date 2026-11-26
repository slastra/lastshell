import QtQuick
import Quickshell
import ".."  // root module: Chit, Theme, SyncedList
import "Hints.js" as Hints

// The chit board (Super+Shift+I): every note as a card, Keep-style. Type to
// filter; arrows move; Enter opens a note in the editor over the board.
// Ctrl+P pins, Ctrl+E archives, Ctrl+Delete moves to the trash, Ctrl+N
// starts a new note in the composer, Tab steps through Notes, Archive and
// Trash. Lists check off right on their cards.
//
// The editor saves as you go (a short pause after typing). Enter on a list
// item adds the next one; Backspace on an empty one removes it.
Overlay {
    id: root

    cardWidth: Math.min(1180, width - 80)
    contentPadding: 2

    property string query: ""
    property string scope: "notes"          // notes | archive | trash
    property string cursorId: ""            // the selected card's note
    property string editing: ""             // the note open in the editor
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
        Math.max(editing !== "" ? 640 : 280, masonry.height + 36))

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
        if (open) {
            cursorId = shown[0]?.id ?? ""
            Chit.quiet(60)
            focusSearch.restart()
        } else {
            editing = ""
            Chit.quiet(0)
        }
    }
    Timer { id: focusSearch; interval: 30; onTriggered: search.forceActiveFocus() }
    Timer { interval: 45000; repeat: true; running: root.open; onTriggered: Chit.quiet(60) }

    // ---- actions on a note
    function pin(n) { Chit.set("note_state", n.id, "pinned", !n.pinned) }
    function archive(n) { Chit.set("note_state", n.id, "archived", !n.archived) }
    function trash(n) {
        if (!n.owned) { jolt(); return }
        Chit.set("notes", n.id, "trashed", n.trashed ? "" : new Date().toISOString())
    }
    function openNote(n) { if (n) editing = n.id }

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

    // Note colors: fixed hues rather than scheme tones, so the ten stay
    // apart in every scheme; a card takes a light wash of its hue.
    readonly property var palette: ({
        red: "#e06c75", orange: "#e5965b", yellow: "#e5c07b", green: "#8fbf6f", teal: "#56b6c2",
        blue: "#61afef", purple: "#a98be0", pink: "#e88fc1", brown: "#b08a68", gray: "#8a9099",
    })
    function tone(name) { return palette[name] ?? "transparent" }
    function fill(name) { return name ? Qt.tint(Theme.surface, Qt.alpha(tone(name), 0.22)) : Theme.surface }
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
                    else if (ctrl && event.key === Qt.Key_N) { root.dismiss(); Chit.captureRequested() }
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

            // the editor, over a dimmed board
            Rectangle {
                anchors.fill: parent
                visible: root.editing !== ""
                color: Qt.alpha(Theme.base, 0.7)
                MouseArea { anchors.fill: parent; onClicked: editor.close() }
                NoteEditor {
                    id: editor
                    anchors.centerIn: parent
                    width: Math.min(680, parent.width - 80)
                    maxHeight: parent.height - 60
                    noteId: root.editing
                    onClosed: { root.editing = ""; search.forceActiveFocus() }
                }
            }
        }

        Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

        ModalFooter {
            status: root.editing !== "" ? (Chit.online ? "" : "offline: changes send when back")
                : `${root.shown.length} ${root.shown.length === 1 ? "note" : "notes"}`
            hints: root.editing !== ""
                ? [Hints.enter("next item"), Hints.key("^P", "pin"), Hints.key("^E", "archive"), Hints.esc("done")]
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

    // ---- the editor
    component NoteEditor: Rectangle {
        id: ed
        property string noteId: ""
        property real maxHeight: 600
        signal closed()

        readonly property var note: noteId !== "" ? Chit.noteById(noteId) : null
        property string focusItem: ""   // set by add-item; the new row takes focus

        visible: note !== null
        height: Math.min(edCol.height + 24, maxHeight)
        radius: Theme.innerRadius
        color: note ? root.fill(note.color) : Theme.surface
        border.width: Theme.hairline
        border.color: Theme.border
        MouseArea { anchors.fill: parent }   // clicks inside stay inside

        // Taking focus first makes a focused item row flush its pending
        // text (it saves on losing focus) before the rows go away.
        function close() { ed.forceActiveFocus(); saveTitle.flush(); saveBody.flush(); closed() }

        onNoteIdChanged: {
            if (noteId === "") return
            titleEdit.text = note?.title ?? ""
            bodyEdit.text = note?.body ?? ""
            syncItems()
            focusStart.restart()
        }
        onNoteChanged: {
            if (!note) { if (noteId !== "") closed(); return }
            if (!titleEdit.activeFocus && !saveTitle.running) titleEdit.text = note.title
            if (!bodyEdit.activeFocus && !saveBody.running) bodyEdit.text = note.body
            syncItems()
        }
        function syncItems() {
            if (!note) return
            const open = note.items.filter(i => !i.checked)
            const done = note.items.filter(i => i.checked)
            rows.sync(open.concat(done), "id")
        }
        Timer {
            id: focusStart; interval: 30
            onTriggered: (ed.note?.kind === "list" || ed.note?.title !== "" ? titleEdit : bodyEdit).forceActiveFocus()
        }
        SyncedList { id: rows }

        // saving: a short pause after typing, and on close
        Timer {
            id: saveTitle; interval: 600
            function flush() { if (running) { stop(); triggered() } }
            onTriggered: if (ed.note && titleEdit.text !== ed.note.title) Chit.set("notes", ed.noteId, "title", titleEdit.text)
        }
        Timer {
            id: saveBody; interval: 600
            function flush() { if (running) { stop(); triggered() } }
            onTriggered: if (ed.note && bodyEdit.text !== ed.note.body) Chit.set("notes", ed.noteId, "body", bodyEdit.text)
        }
        Connections {
            target: Chit
            function onItemAdded(id) { ed.focusItem = id }
        }

        function editorKeys(event) {
            const ctrl = event.modifiers & Qt.ControlModifier
            if (event.key === Qt.Key_Escape) { ed.close(); return true }
            if (ctrl && event.key === Qt.Key_P) { root.pin(ed.note); return true }
            if (ctrl && event.key === Qt.Key_E) { root.archive(ed.note); return true }
            return false
        }

        Flickable {
            id: edScroll
            anchors.fill: parent
            anchors.margins: 12
            contentHeight: edCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: edCol
                width: edScroll.width
                spacing: 8

                TextInput {
                    id: titleEdit
                    width: parent.width
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fs(18)
                    font.bold: true
                    color: Theme.text
                    selectionColor: Theme.selFill
                    selectedTextColor: Theme.text
                    selectByMouse: true
                    wrapMode: TextInput.Wrap
                    cursorDelegate: Caret { active: titleEdit.activeFocus }
                    onTextEdited: saveTitle.restart()
                    Keys.onPressed: event => {
                        if (ed.editorKeys(event)) { event.accepted = true; return }
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                            if (ed.note?.kind === "list") {
                                if (rows.count > 0) ed.focusItem = rows.model.get(0).key
                                else Chit.addItem(ed.noteId, "", "")
                            } else bodyEdit.forceActiveFocus()
                            event.accepted = true
                        }
                    }
                    PopText { visible: titleEdit.text === ""; size: 18; color: Theme.textFaint; text: "Title" }
                }

                TextEdit {
                    id: bodyEdit
                    visible: ed.note?.kind !== "list"
                    width: parent.width
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fs(15)
                    color: Theme.text
                    selectionColor: Theme.selFill
                    selectedTextColor: Theme.text
                    selectByMouse: true
                    cursorDelegate: Caret { active: bodyEdit.activeFocus }
                    onTextChanged: if (activeFocus) saveBody.restart()
                    Keys.onPressed: event => {
                        if (ed.editorKeys(event)) { event.accepted = true; return }
                        if (event.key === Qt.Key_Up && cursorPosition === 0) { titleEdit.forceActiveFocus(); event.accepted = true }
                    }
                    PopText { visible: bodyEdit.text === ""; size: 15; color: Theme.textFaint; text: "Note" }
                }

                // list items: open ones, then the checked ones
                Repeater {
                    model: ed.note?.kind === "list" ? rows.model : null
                    Row {
                        id: itemRow
                        required property string key
                        required property var item
                        required property bool gone
                        required property int index
                        visible: !gone
                        width: edCol.width
                        spacing: 8
                        x: item.indent * 22

                        Component.onCompleted: if (ed.focusItem === key) itemText.forceActiveFocus()
                        Connections {
                            target: ed
                            function onFocusItemChanged() { if (ed.focusItem === itemRow.key) itemText.forceActiveFocus() }
                        }

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: itemRow.item.checked ? "square-check" : "square"
                            color: itemRow.item.checked ? Theme.textFaint : Theme.neutral
                            TapHandler { onTapped: Chit.set("items", itemRow.key, "checked", !itemRow.item.checked) }
                        }
                        TextInput {
                            id: itemText
                            width: parent.width - 60
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(15)
                            font.strikeout: itemRow.item.checked
                            color: itemRow.item.checked ? Theme.textFaint : Theme.text
                            selectionColor: Theme.selFill
                            selectedTextColor: Theme.text
                            selectByMouse: true
                            wrapMode: TextInput.Wrap
                            cursorDelegate: Caret { active: itemText.activeFocus }
                            Component.onCompleted: text = itemRow.item.text
                            Connections {
                                target: itemRow
                                function onItemChanged() { if (!itemText.activeFocus && !saveItem.running) itemText.text = itemRow.item.text }
                            }
                            onTextEdited: saveItem.restart()
                            onActiveFocusChanged: if (!activeFocus) saveItem.flush()
                            Timer {
                                id: saveItem; interval: 600
                                function flush() { if (running) { stop(); triggered() } }
                                onTriggered: if (itemText.text !== itemRow.item.text) Chit.set("items", itemRow.key, "text", itemText.text)
                            }
                            Keys.onPressed: event => {
                                if (ed.editorKeys(event)) { event.accepted = true; return }
                                const live = []
                                for (let i = 0; i < rows.model.count; i++) if (!rows.model.get(i).gone) live.push(rows.model.get(i).key)
                                const at = live.indexOf(itemRow.key)
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    saveItem.flush()
                                    Chit.addItem(ed.noteId, "", itemRow.key)
                                } else if (event.key === Qt.Key_Backspace && text === "") {
                                    Chit.set("items", itemRow.key, "deleted", true)
                                    if (at > 0) ed.focusItem = live[at - 1]
                                    else titleEdit.forceActiveFocus()
                                } else if (event.key === Qt.Key_Up) {
                                    if (at > 0) ed.focusItem = live[at - 1]; else titleEdit.forceActiveFocus()
                                } else if (event.key === Qt.Key_Down) {
                                    if (at + 1 < live.length) ed.focusItem = live[at + 1]
                                } else if (event.key === Qt.Key_Tab) {
                                    Chit.set("items", itemRow.key, "indent", itemRow.item.indent ? 0 : 1)
                                } else return
                                event.accepted = true
                            }
                        }
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: itemHover.hovered || itemText.activeFocus
                            name: "x"
                            color: Theme.textFaint
                            TapHandler { onTapped: Chit.set("items", itemRow.key, "deleted", true) }
                        }
                        HoverHandler { id: itemHover }
                    }
                }
                Row {
                    visible: ed.note?.kind === "list"
                    spacing: 8
                    LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "plus"; color: Theme.textFaint }
                    PopText {
                        size: 15; color: Theme.textFaint; text: "Add item"
                        TapHandler { onTapped: Chit.addItem(ed.noteId, "", "") }
                    }
                }

                // attachments: thumbnails for images, chips for the rest
                Flow {
                    visible: (ed.note?.files.length ?? 0) > 0
                    width: parent.width
                    spacing: Theme.gap
                    Repeater {
                        model: ed.note?.files ?? []
                        Rectangle {
                            id: fileTile
                            required property var modelData
                            readonly property string thumb: modelData.image ? Chit.fileFor(modelData.id, "320x320") : ""
                            width: modelData.image ? 96 : chipRow.implicitWidth + 24
                            height: modelData.image ? 96 : 34
                            radius: Theme.innerRadius
                            color: Theme.overlay
                            border.width: Theme.hairline
                            border.color: Theme.border
                            clip: true
                            opacity: modelData.pending ? 0.6 : 1
                            Image {
                                visible: fileTile.modelData.image
                                anchors.fill: parent
                                anchors.margins: 1
                                source: fileTile.thumb ? "file://" + fileTile.thumb : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            Row {
                                id: chipRow
                                visible: !fileTile.modelData.image
                                anchors.centerIn: parent
                                spacing: 6
                                LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "file"; color: Theme.neutral }
                                PopText { anchors.verticalCenter: parent.verticalCenter; size: 13; text: fileTile.modelData.name }
                            }
                            TapHandler { onTapped: Chit.openFile(fileTile.modelData.id) }
                            HoverHandler { id: fileHover }
                            Rectangle {
                                visible: fileHover.hovered
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 3
                                width: 20; height: 20; radius: 10
                                color: Theme.base
                                LucideIcon { anchors.centerIn: parent; name: "x"; font.pixelSize: 12; color: Theme.text }
                                TapHandler { onTapped: Chit.set("attachments", fileTile.modelData.id, "deleted", true) }
                            }
                        }
                    }
                }

                PopText {
                    visible: (ed.note?.reminder ?? "") !== ""
                    size: 13
                    color: Theme.neutral
                    text: `Reminder ${root.whenOf(ed.note?.reminder ?? "")}`
                }

                // controls: pin, archive, color, trash
                Row {
                    spacing: Theme.gap
                    PopAction {
                        icon: ed.note?.pinned ? "pin-off" : "pin"
                        text: ed.note?.pinned ? "Unpin" : "Pin"
                        onClicked: root.pin(ed.note)
                    }
                    PopAction {
                        icon: ed.note?.archived ? "archive-restore" : "archive"
                        text: ed.note?.archived ? "Unarchive" : "Archive"
                        onClicked: root.archive(ed.note)
                    }
                    PopAction {
                        visible: ed.note?.owned ?? false
                        icon: ed.note?.trashed ? "rotate-ccw" : "trash-2"
                        text: ed.note?.trashed ? "Restore" : "Trash"
                        onClicked: { root.trash(ed.note); if (!ed.note.trashed) ed.close() }
                    }
                    PopAction {
                        visible: (ed.note?.trashed ?? false) && (ed.note?.owned ?? false)
                        icon: "x"
                        text: "Delete forever"
                        tone: Theme.crit
                        onClicked: { Chit.set("notes", ed.noteId, "deleted", true); ed.close() }
                    }
                }
                Row {
                    spacing: 6
                    Repeater {
                        model: ["", "red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "brown", "gray"]
                        Rectangle {
                            required property string modelData
                            width: 20; height: 20; radius: 10
                            color: modelData === "" ? Theme.surface : root.tone(modelData)
                            border.width: (ed.note?.color ?? "") === modelData ? 2 : Theme.hairline
                            border.color: (ed.note?.color ?? "") === modelData ? Theme.text : Theme.border
                            TapHandler { onTapped: Chit.set("notes", ed.noteId, "color", modelData) }
                        }
                    }
                }
            }
        }
    }
}
