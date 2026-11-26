import QtQuick
import Quickshell
import Quickshell.Io
import ".."  // root module: Chit, Theme, SyncedList
import "Hints.js" as Hints
import "NoteColors.js" as NoteColors

// One note, new or open: the surface both the composer (Super+I) and the
// board (Super+Shift+I) show. Same look, same keys, two lifetimes:
//
//   mode "new"    a draft held here; nothing is saved until it is finished
//                 (Enter, Ctrl+Enter). Esc keeps the draft for next time.
//   mode "edit"   a live note; every change saves as you pause.
//
// Plate, top to bottom: the header band (kind glyph, title, toggles), the
// body (text, or checklist rows with the checked ones under their own
// label), files, a tool strip (attach, paste, color), the meta line (what
// Enter will do, or when it was edited, who shares it, what is sending),
// and the key hints.
//
// Keys: Enter finishes (in a checklist row it adds the next row);
// Shift+Enter breaks the line; Ctrl+Enter finishes from anywhere; Ctrl+L
// switches note and checklist; Ctrl+P pins; Ctrl+E archives (open notes);
// Ctrl+V pastes a screenshot or copied files; Ctrl+O attaches; Esc closes.
//
// The host gives `host` (its Overlay): the file picker asks it to step
// aside while the picker is up.
Item {
    id: panel

    property string mode: "new"
    property string noteId: ""
    property var host: null
    property real maxHeight: 640
    signal finished()

    readonly property bool editing: mode === "edit"
    readonly property var note: editing && noteId !== "" ? Chit.noteById(noteId) : null
    readonly property bool isList: editing ? note?.kind === "list" : draftList
    readonly property string color: editing ? (note?.color ?? "") : draftColor
    readonly property bool pinned: editing ? (note?.pinned ?? false) : draftPinned

    // the draft (mode "new"). Its title and body live here, not only in the
    // fields: the board shows an open note in the same fields between drafts.
    property string draftTitle: ""
    property string draftBody: ""
    property bool draftList: false
    property string draftColor: ""
    property bool draftPinned: false
    property var draftFiles: []      // [{path, name, size, type, image}]
    property var pasted: []          // temp files from Ctrl+V, removed once saved
    property int draftSeq: 0
    property bool saving: false

    property string status: ""       // a transient message for the meta line
    property bool statusBad: false
    property string focusKey: ""     // the checklist row that should take focus

    implicitWidth: 640
    height: Math.min(col.implicitHeight, maxHeight)

    function say(text, bad) { status = text; statusBad = bad === true; statusClear.restart() }
    Timer { id: statusClear; interval: 4000; onTriggered: panel.status = "" }

    function fill(name) { return name ? Qt.tint(Theme.surface, Qt.alpha(NoteColors.hue(name), 0.22)) : Theme.surface }
    function whenOf(s) {
        const d = new Date(String(s).replace(" ", "T"))
        return isNaN(d) ? "" : Qt.formatDateTime(d, "ddd MMM d hh:mm")
    }

    // ---- lifecycle -------------------------------------------------------
    // begin() each time the host shows the panel: load an open note, or pick
    // the draft back up, and put the cursor where typing makes sense.
    function begin() {
        status = ""
        saving = false
        if (editing) {
            titleIn.text = note?.title ?? ""
            bodyEdit.text = note?.body ?? ""
            syncItems()
        } else {
            titleIn.text = draftTitle
            bodyEdit.text = draftBody
        }
        refreshPreview()
        focusStart.restart()
    }
    Timer {
        id: focusStart; interval: 30
        onTriggered: {
            if (panel.editing && (panel.isList || titleIn.text !== "")) titleIn.forceActiveFocus()
            else if (panel.isList) panel.focusFirstRow()
            else bodyEdit.forceActiveFocus()
        }
    }
    // Esc and Ctrl+Enter both end here. A new note keeps its draft on Esc.
    function close() { flushAll(); finished() }
    function done() {
        if (editing) { close(); return }
        save()
    }
    function flushAll() {
        panel.forceActiveFocus()   // a focused row saves its text as focus leaves
        saveTitle.flush()
        saveBody.flush()
    }

    // ---- the open note (mode "edit") ---------------------------------------
    onNoteChanged: {
        if (!editing) return
        if (!note) { if (noteId !== "") finished(); return }
        if (!titleIn.activeFocus && !saveTitle.running) titleIn.text = note.title
        if (!bodyEdit.activeFocus && !saveBody.running) bodyEdit.text = note.body
        syncItems()
    }
    SyncedList { id: liveItems }
    function syncItems() {
        if (!note) return
        liveItems.sync(note.items.filter(i => !i.checked).concat(note.items.filter(i => i.checked)), "id")
    }
    Timer {
        id: saveTitle; interval: 600
        function flush() { if (running) { stop(); triggered() } }
        onTriggered: if (panel.note && titleIn.text !== panel.note.title) Chit.set("notes", panel.noteId, "title", titleIn.text)
    }
    Timer {
        id: saveBody; interval: 600
        function flush() { if (running) { stop(); triggered() } }
        onTriggered: if (panel.note && bodyEdit.text !== panel.note.body) Chit.set("notes", panel.noteId, "body", bodyEdit.text)
    }

    // ---- the draft (mode "new") ----------------------------------------------
    ListModel { id: draftItems }   // rows shaped like SyncedList's: {key, item, gone}
    function draftItemsList() {
        const out = []
        for (let i = 0; i < draftItems.count; i++) out.push(draftItems.get(i).item)
        return out
    }
    function draft() {
        const items = draftItemsList()
        return {
            title: titleIn.text,
            body: draftList ? items.filter(i => i.text.trim() !== "").map(i => i.text).join("\n") : bodyEdit.text,
            list: draftList, files: draftFiles.map(f => f.path), color: draftColor, pinned: draftPinned,
        }
    }
    readonly property bool draftEmpty: titleIn.text.trim() === "" && (draftList
        ? draftItemsList().every(i => i.text.trim() === "") : bodyEdit.text.trim() === "") && draftFiles.length === 0
    function refreshPreview() { if (!editing) previewDebounce.restart() }
    Timer { id: previewDebounce; interval: 150; onTriggered: if (!panel.draftEmpty) Chit.previewDraft(panel.draft()) }
    function save() {
        if (saving) return
        if (draftEmpty) { host?.jolt(); return }
        if (!Chit.up) { say("chitd isn't running", true); host?.jolt(); return }
        saving = true
        Chit.compose(draft())
    }
    function clearDraft() {
        draftTitle = ""
        draftBody = ""
        titleIn.text = ""
        bodyEdit.text = ""
        draftItems.clear()
        draftList = false
        draftColor = ""
        draftPinned = false
        draftFiles = []
        if (pasted.length > 0) {
            Quickshell.execDetached(["rm", "-rf"].concat(pasted.map(p => p.replace(/\/[^/]*$/, ""))))
            pasted = []
        }
    }
    Connections {
        target: Chit
        function onComposed(ok, summary, error) {
            if (!panel.saving) return
            panel.saving = false
            if (ok) { panel.clearDraft(); panel.finished() }
            else { panel.say(error, true); panel.host?.jolt() }
        }
        function onInspected(checked) {
            if (panel.editing || (!panel.visible && !(panel.host?.picking ?? false))) return
            const ok = checked.filter(f => !f.error)
            const bad = checked.filter(f => f.error)
            if (ok.length > 0) { panel.draftFiles = panel.draftFiles.concat(ok); panel.refreshPreview() }
            if (bad.length > 0) { panel.say(`${bad[0].name}: ${bad[0].error}`, true); panel.host?.jolt() }
        }
        function onItemAdded(id) { if (panel.editing) panel.focusKey = id }
        function onFailed(error) { if (panel.visible && error !== "") panel.say(error, true) }
    }

    // ---- what both modes do, each its own way --------------------------------
    function toggleList() {
        if (editing) { Chit.convert(noteId, isList ? "text" : "list"); return }
        if (draftList) {
            bodyEdit.text = draftItemsList().map(i => i.text).filter(t => t.trim() !== "").join("\n")
            draftItems.clear()
            draftList = false
            bodyEdit.forceActiveFocus()
        } else {
            const lines = bodyEdit.text.split("\n").map(l => l.trim()).filter(l => l !== "")
            draftItems.clear()
            for (const l of (lines.length ? lines : [""])) draftItems.append(newRow(l))
            bodyEdit.text = ""
            draftList = true
            focusFirstRow()
        }
        refreshPreview()
    }
    function togglePin() {
        if (editing) Chit.set("note_state", noteId, "pinned", !pinned)
        else { draftPinned = !draftPinned; refreshPreview() }
    }
    function toggleArchive() { if (editing) Chit.set("note_state", noteId, "archived", !(note?.archived ?? false)) }
    function setColor(name) {
        if (editing) Chit.set("notes", noteId, "color", name)
        else { draftColor = name; refreshPreview() }
    }
    function addPaths(paths) {
        const fresh = paths.filter(p => p !== "")
        if (fresh.length === 0) return
        if (editing) Chit.attach(noteId, fresh)
        else Chit.inspect(fresh.filter(p => !draftFiles.some(f => f.path === p)))
    }
    function removeFile(f) {
        if (editing) Chit.set("attachments", f.id, "deleted", true)
        else { draftFiles = draftFiles.filter(x => x.path !== f.path); refreshPreview() }
    }

    // checklist rows: the same delegate edits a draft or a live note
    function newRow(text) {
        const key = `draft${++draftSeq}`
        return { key: key, item: { id: key, text: text, checked: false, indent: 0 }, gone: false }
    }
    function draftIndex(key) {
        for (let i = 0; i < draftItems.count; i++) if (draftItems.get(i).key === key) return i
        return -1
    }
    function patchDraft(key, change) {
        const i = draftIndex(key)
        if (i < 0) return
        draftItems.setProperty(i, "item", Object.assign({}, draftItems.get(i).item, change))
        refreshPreview()
    }
    function setItemText(key, text) {
        if (editing) Chit.set("items", key, "text", text)
        else patchDraft(key, { text: text })
    }
    function toggleItem(key, checked) {
        if (editing) Chit.set("items", key, "checked", checked)
        else patchDraft(key, { checked: checked })
    }
    function indentItem(key, indent) {
        if (editing) Chit.set("items", key, "indent", indent)
        else patchDraft(key, { indent: indent })
    }
    function addRowAfter(key) {
        if (editing) { Chit.addItem(noteId, "", key); return }
        const row = newRow("")
        draftItems.insert(key === "" ? draftItems.count : draftIndex(key) + 1, row)
        focusKey = row.key
    }
    // a new row after the last open one, so it lands with the open items
    function addAtEnd() {
        const open = editing ? (note?.items ?? []).filter(i => !i.checked) : []
        addRowAfter(open.length ? open[open.length - 1].id : "")
    }
    function removeRow(key) {
        if (editing) Chit.set("items", key, "deleted", true)
        else { const i = draftIndex(key); if (i >= 0) draftItems.remove(i); refreshPreview() }
    }
    readonly property var rowsModel: editing ? liveItems.model : draftItems
    function liveKeys() {
        const out = []
        for (let i = 0; i < rowsModel.count; i++) if (!rowsModel.get(i).gone) out.push(rowsModel.get(i).key)
        return out
    }
    function focusFirstRow() {
        const keys = liveKeys()
        if (keys.length > 0) focusKey = keys[0]
        else addRowAfter("")
    }
    // the first checked row, which carries the "N checked" label above it
    readonly property string firstChecked: {
        const items = editing ? (note?.items ?? []) : []
        const open = items.filter(i => !i.checked).length
        return items.length > open ? (items.filter(i => i.checked)[0]?.id ?? "") : ""
    }
    readonly property int checkedCount: editing ? (note?.done ?? 0) : 0

    // ---- clipboard and picker ------------------------------------------------
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    property string pasteTarget: ""
    function paste(fallback) { pasteFallback = fallback; pasteTypes.running = true }
    property var pasteFallback: null
    Process {
        id: pasteTypes
        command: ["wl-paste", "--list-types"]
        stdout: StdioCollector {
            onStreamFinished: {
                const types = text.split("\n").map(t => t.trim())
                const image = types.find(t => /^image\/(png|jpeg|gif|webp)$/.test(t))
                if (types.includes("text/uri-list")) uriList.running = true
                else if (image) {
                    const ext = image.split("/")[1].replace("jpeg", "jpg")
                    const stamp = new Date()
                    panel.pasteTarget = `${panel.runDir}/chit-paste/${stamp.getTime()}/pasted-${Qt.formatDateTime(stamp, "yyyy-MM-dd-HHmmss")}.${ext}`
                    pasteImage.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && wl-paste --type "$1" > "$2"', "sh", image, panel.pasteTarget]
                    pasteImage.running = true
                } else if (panel.pasteFallback) panel.pasteFallback()
            }
        }
    }
    Process {
        id: pasteImage
        onExited: code => {
            if (code !== 0) { panel.say("couldn't read the clipboard image", true); return }
            panel.pasted = panel.pasted.concat([panel.pasteTarget])
            panel.addPaths([panel.pasteTarget])
        }
    }
    Process {
        id: uriList
        command: ["wl-paste", "--type", "text/uri-list"]
        stdout: StdioCollector {
            onStreamFinished: panel.addPaths(text.split(/\r?\n/).filter(u => u.startsWith("file://")).map(u => decodeURIComponent(u.slice(7))))
        }
    }
    // LASTSHELL_CHIT_PICKER replaces zenity (the harness prints paths)
    function pick() {
        host?.stepAside(true)
        const custom = Quickshell.env("LASTSHELL_CHIT_PICKER")
        picker.command = custom ? ["sh", "-c", custom]
            : ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Attach to note"]
        picker.running = true
    }
    Process {
        id: picker
        stdout: StdioCollector { id: picked }
        onExited: {
            panel.host?.stepAside(false)
            panel.addPaths(picked.text.split("\n").map(p => p.trim()))
            focusStart.restart()
        }
    }

    // ---- keys shared by every field -----------------------------------------
    function keys(event, fallbackPaste) {
        const ctrl = event.modifiers & Qt.ControlModifier
        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
        if (event.key === Qt.Key_Escape) { close(); return true }
        if (ctrl && enter) { done(); return true }
        if (ctrl && event.key === Qt.Key_L) { toggleList(); return true }
        if (ctrl && event.key === Qt.Key_P) { togglePin(); return true }
        if (ctrl && event.key === Qt.Key_E && editing) { toggleArchive(); return true }
        if (ctrl && event.key === Qt.Key_O) { pick(); return true }
        if (ctrl && event.key === Qt.Key_V) { paste(fallbackPaste); return true }
        return false
    }

    // ---- the meta line -----------------------------------------------------------
    readonly property string meta: {
        if (saving) return "saving…"
        if (status !== "") return status
        if (!Chit.up) return "chitd isn't running"
        if (editing) {
            if (!note) return ""
            const parts = []
            if (note.updated) parts.push(`edited ${whenOf(note.updated)}`)
            if (note.shared) parts.push(note.owned ? "shared" : "shared with you")
            if (note.reminder) parts.push(`reminder ${whenOf(note.reminder)}`)
            const sending = note.files.filter(f => f.pending).length
            if (sending) parts.push(`${sending} sending`)
            if (!Chit.online) parts.push("offline: changes send when back")
            return parts.join(" · ")
        }
        if (draftEmpty) return isList ? "a checklist: one item per row" : "a note, or list: items"
        if (Chit.draftError !== "") return Chit.draftError
        const s = Chit.draftSummary
        return Chit.online || s === "" ? s : `${s} · offline, sends when back`
    }
    readonly property bool metaBad: (status !== "" && statusBad) || !Chit.up || (!editing && !draftEmpty && Chit.draftError !== "")

    // ================================================================= view
    Rectangle {   // the note's wash, under everything but the header band
        anchors.fill: parent
        anchors.topMargin: header.height
        color: panel.fill(panel.color)
        Behavior on color { ColorAnimation { duration: Theme.animDuration } }
    }

    Column {
        id: col
        width: parent.width

        // header band: kind glyph, title, toggles
        Rectangle {
            id: header
            width: parent.width
            height: 54
            color: Theme.overlay
            topLeftRadius: Theme.bandRadius
            topRightRadius: Theme.bandRadius

            LucideIcon {
                id: kindMark
                anchors.verticalCenter: parent.verticalCenter
                x: 18
                name: panel.isList ? "list-checks" : "sticky-note"
                font.pixelSize: 18
                color: Theme.accent
            }
            TextInput {
                id: titleIn
                anchors.verticalCenter: parent.verticalCenter
                x: 48
                width: toggles.x - x - 12
                clip: true
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fs(17)
                font.bold: true
                color: Theme.text
                selectionColor: Theme.selFill
                selectedTextColor: Theme.text
                selectByMouse: true
                cursorDelegate: Caret { active: titleIn.activeFocus }
                onTextEdited: {
                    if (panel.editing) saveTitle.restart()
                    else { panel.draftTitle = text; panel.refreshPreview() }
                }
                Keys.onPressed: event => {
                    if (panel.keys(event, () => titleIn.paste())) { event.accepted = true; return }
                    const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                    if (enter || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                        if (panel.isList) panel.focusFirstRow(); else bodyEdit.forceActiveFocus()
                        event.accepted = true
                    }
                }
                PopText {
                    visible: titleIn.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    size: 17
                    color: Theme.textFaint
                    text: "Title"
                }
            }
            Row {
                id: toggles
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 12
                spacing: 4
                Toggle { icon: "list-checks"; on: panel.isList; tip: "checklist"; onClicked: panel.toggleList() }
                Toggle { icon: "pin"; on: panel.pinned; tip: "pin"; onClicked: panel.togglePin() }
                Toggle {
                    visible: panel.editing
                    icon: "archive"; on: panel.note?.archived ?? false; tip: "archive"
                    onClicked: panel.toggleArchive()
                }
            }
        }
        Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

        // body: text, or checklist rows
        Flickable {
            id: scroller
            width: parent.width
            readonly property real chrome: header.height + 2 * Theme.hairline + strip.height + metaRow.height + footer.height
            height: Math.min(bodyCol.height + 28, Math.max(120, panel.maxHeight - chrome))
            contentHeight: bodyCol.height + 28
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            function follow(item) {
                const r = item.mapToItem(bodyCol, 0, 0)
                if (r.y < contentY) contentY = Math.max(0, r.y - 6)
                else if (r.y + item.height > contentY + height - 14) contentY = Math.min(r.y + item.height - height + 20, contentHeight - height)
            }

            Column {
                id: bodyCol
                x: 18; y: 14
                width: scroller.width - 36
                spacing: 6

                TextEdit {
                    id: bodyEdit
                    visible: !panel.isList
                    width: parent.width
                    height: visible ? Math.max(contentHeight, font.pixelSize * 3) : 0
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fs(15)
                    color: Theme.text
                    selectionColor: Theme.selFill
                    selectedTextColor: Theme.text
                    selectByMouse: true
                    cursorDelegate: Caret { active: bodyEdit.activeFocus }
                    onTextChanged: {
                        if (!panel.editing) panel.draftBody = text
                        if (!activeFocus) return
                        if (panel.editing) saveBody.restart(); else panel.refreshPreview()
                    }
                    onCursorRectangleChanged: if (activeFocus) scroller.follow(cursorProbe)
                    Item { id: cursorProbe; x: 0; y: bodyEdit.cursorRectangle.y; width: 1; height: bodyEdit.cursorRectangle.height }
                    Keys.onPressed: event => {
                        if (panel.keys(event, () => bodyEdit.paste())) { event.accepted = true; return }
                        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                        if (enter && !(event.modifiers & Qt.ShiftModifier)) { panel.done(); event.accepted = true }
                        else if (event.key === Qt.Key_Up && cursorPosition === 0) { titleIn.forceActiveFocus(); event.accepted = true }
                    }
                    PopText {
                        visible: bodyEdit.text === ""
                        size: 15
                        color: Theme.textFaint
                        text: panel.editing ? "Note" : "Take a note…"
                    }
                }

                Repeater {
                    model: panel.isList ? panel.rowsModel : null
                    ItemRow {}
                }
                Row {   // "Add item"
                    visible: panel.isList && panel.checkedCount === 0
                    spacing: 8
                    LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "plus"; color: Theme.textFaint }
                    PopText {
                        size: 15; color: Theme.textFaint; text: "Add item"
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: panel.addAtEnd() }
                    }
                }

                // files: square tiles for images, chips for the rest
                Flow {
                    readonly property var files: panel.editing ? (panel.note?.files ?? []) : panel.draftFiles
                    visible: files.length > 0
                    width: parent.width
                    spacing: Theme.gap
                    topPadding: 6
                    Repeater {
                        model: parent.files
                        FileTile {}
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

        // tool strip: attach, paste, color
        Item {
            id: strip
            width: parent.width
            height: 44
            Row {
                anchors.verticalCenter: parent.verticalCenter
                x: 12
                spacing: 4
                Toggle { icon: "paperclip"; tip: "attach"; onClicked: panel.pick() }
                Toggle { icon: "clipboard-list"; tip: "paste"; onClicked: panel.paste(null) }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 18
                spacing: 6
                Repeater {
                    model: NoteColors.names
                    Rectangle {
                        required property string modelData
                        readonly property bool picked: panel.color === modelData
                        width: 18; height: 18
                        radius: Theme.innerRadius
                        color: modelData === "" ? Theme.surface : NoteColors.hue(modelData)
                        border.width: picked ? 2 : Theme.hairline
                        border.color: picked ? Theme.text : Theme.border
                        LucideIcon {   // "no color" reads as a crossed square
                            visible: modelData === ""
                            anchors.centerIn: parent
                            name: "x"; font.pixelSize: 11; color: Theme.textFaint
                        }
                        MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: panel.setColor(modelData) }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

        Item {
            id: metaRow
            width: parent.width
            height: 36
            PopText {
                anchors.verticalCenter: parent.verticalCenter
                x: 18
                width: parent.width - 36
                elide: Text.ElideRight
                size: 13
                color: panel.metaBad ? Theme.crit : Theme.neutral
                text: panel.meta
            }
        }

        ModalFooter {
            id: footer
            hints: panel.isList
                ? [Hints.enter("next item"), Hints.key("^↵", panel.editing ? "done" : "save"), Hints.key("^L", "note"),
                   Hints.key("^V", "paste"), Hints.key("^O", "attach"), Hints.esc(panel.editing ? "done" : "keep draft")]
                : [Hints.enter(panel.editing ? "done" : "save"), Hints.shiftEnter("new line"), Hints.key("^L", "checklist"),
                   Hints.key("^V", "paste"), Hints.key("^O", "attach"), Hints.esc(panel.editing ? "done" : "keep draft")]
        }
    }

    // ---- parts -------------------------------------------------------------------
    // a square icon button on a plate: on shows selected
    component Toggle: Item {
        id: tg
        property string icon
        property bool on: false
        property string tip: ""
        signal clicked()
        width: 30; height: 30
        RowPlate { anchors.fill: parent; hovered: tgHover.hovered; selected: tg.on }
        LucideIcon {
            anchors.centerIn: parent
            name: tg.icon
            color: tg.on ? Theme.accent : tgHover.hovered ? Theme.text : Theme.neutral
        }
        HoverHandler { id: tgHover }
        MouseArea { anchors.fill: parent; onClicked: tg.clicked() }
    }

    component ItemRow: Column {
        id: row
        required property string key
        required property var item
        required property bool gone
        visible: !gone
        width: bodyCol.width
        spacing: 6

        // new rows go with the open ones: above the checked group when there is one
        Row {   // "Add item"
            visible: row.key === panel.firstChecked && panel.checkedCount > 0
            spacing: 8
            LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "plus"; color: Theme.textFaint }
            PopText {
                size: 15; color: Theme.textFaint; text: "Add item"
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: panel.addAtEnd() }
            }
        }
        SectionLabel {   // over the first checked row
            visible: row.key === panel.firstChecked && panel.checkedCount > 0
            topPadding: 8
            text: `${panel.checkedCount} checked`
        }

        Row {
            width: parent.width
            spacing: 8
            x: (row.item.indent ?? 0) * 22

            Component.onCompleted: if (panel.focusKey === row.key) itemText.forceActiveFocus()
            Connections {
                target: panel
                function onFocusKeyChanged() { if (panel.focusKey === row.key) itemText.forceActiveFocus() }
            }

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: row.item.checked ? "square-check" : "square"
                color: row.item.checked ? Theme.textFaint : Theme.neutral
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: panel.toggleItem(row.key, !row.item.checked) }
            }
            TextInput {
                id: itemText
                width: parent.width - 60 - parent.x
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fs(15)
                font.strikeout: row.item.checked
                color: row.item.checked ? Theme.textFaint : Theme.text
                selectionColor: Theme.selFill
                selectedTextColor: Theme.text
                selectByMouse: true
                wrapMode: TextInput.Wrap
                cursorDelegate: Caret { active: itemText.activeFocus }
                Component.onCompleted: text = row.item.text
                Connections {
                    target: row
                    function onItemChanged() { if (!itemText.activeFocus && !saveItem.running) itemText.text = row.item.text }
                }
                onActiveFocusChanged: {
                    if (activeFocus) { panel.focusKey = row.key; scroller.follow(row) }
                    else saveItem.flush()
                }
                onTextEdited: { if (panel.editing) saveItem.restart(); else panel.setItemText(row.key, text) }
                Timer {
                    id: saveItem; interval: 600
                    function flush() { if (running) { stop(); triggered() } }
                    onTriggered: if (itemText.text !== row.item.text) panel.setItemText(row.key, itemText.text)
                }
                Keys.onPressed: event => {
                    if (panel.keys(event, () => itemText.paste())) { event.accepted = true; return }
                    const keys = panel.liveKeys()
                    const at = keys.indexOf(row.key)
                    const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                    if (enter) {
                        saveItem.flush()
                        panel.addRowAfter(row.key)
                    } else if (event.key === Qt.Key_Backspace && text === "") {
                        panel.removeRow(row.key)
                        if (at > 0) panel.focusKey = keys[at - 1]; else titleIn.forceActiveFocus()
                    } else if (event.key === Qt.Key_Up) {
                        if (at > 0) panel.focusKey = keys[at - 1]; else titleIn.forceActiveFocus()
                    } else if (event.key === Qt.Key_Down) {
                        if (at + 1 < keys.length) panel.focusKey = keys[at + 1]
                    } else if (event.key === Qt.Key_Tab) {
                        panel.indentItem(row.key, row.item.indent ? 0 : 1)
                    } else return
                    event.accepted = true
                }
            }
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: rowHover.hovered || itemText.activeFocus
                name: "x"
                color: Theme.textFaint
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: panel.removeRow(row.key) }
            }
            HoverHandler { id: rowHover }
        }
    }

    component FileTile: Rectangle {
        id: tile
        required property var modelData
        readonly property bool image: modelData.image === true
        // a draft's file is local; an open note's comes from chitd's cache
        readonly property string thumb: !image ? ""
            : panel.editing ? Chit.fileFor(modelData.id, "320x320") : modelData.path
        width: image ? 88 : chip.implicitWidth + 24
        height: image ? 88 : 34
        radius: Theme.innerRadius
        color: Theme.overlay
        border.width: Theme.hairline
        border.color: tileHover.hovered ? Theme.accent : Theme.border
        clip: true
        opacity: modelData.pending ? 0.6 : 1

        Image {
            visible: tile.image
            anchors.fill: parent
            anchors.margins: Theme.hairline
            source: tile.thumb ? "file://" + tile.thumb : ""
            sourceSize: Qt.size(176, 176)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Row {
            id: chip
            visible: !tile.image
            anchors.centerIn: parent
            spacing: 6
            LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "file"; color: Theme.neutral }
            PopText { anchors.verticalCenter: parent.verticalCenter; size: 13; text: tile.modelData.name }
        }
        HoverHandler { id: tileHover }
        MouseArea {
            anchors.fill: parent
            enabled: panel.editing
            onClicked: Chit.openFile(tile.modelData.id)
        }
        Rectangle {   // remove
            visible: tileHover.hovered
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 3
            width: 20; height: 20
            radius: Theme.innerRadius
            color: Theme.base
            border.width: Theme.hairline
            border.color: Theme.border
            LucideIcon { anchors.centerIn: parent; name: "x"; font.pixelSize: 12; color: Theme.text }
            MouseArea { anchors.fill: parent; onClicked: panel.removeFile(tile.modelData) }
        }
    }
}
