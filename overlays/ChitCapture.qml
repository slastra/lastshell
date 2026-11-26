import QtQuick
import Quickshell
import Quickshell.Io
import ".."  // root module: Chit, Theme
import "Hints.js" as Hints

// The chit composer (Super+I): an optional title, a body that grows, and
// files. Enter saves, Shift+Enter starts a new line; Ctrl+L makes the body
// a checklist (one item per line). Files come from the clipboard (Ctrl+V:
// a screenshot, or files copied in a file manager), a picker (Ctrl+O), or a
// drop on the card.
//
// With no title, a one-line body keeps quick capture's grammar:
// "groceries: milk" adds to that list, and "groceries:" with files attaches
// them there. chitd parses it, and the line above the footer says what
// Enter will do before you press it.
//
// Esc closes and keeps the draft: reopening brings it back. Saving clears
// it. chitd saves offline and uploads the files once the note is on the
// server, from its own copies, so the originals can go.
Overlay {
    id: root

    cardWidth: 640
    contentPadding: 2

    property bool list: false
    property var files: []      // [{path, name, size, type, image}]
    property var pasted: []     // temp files made by Ctrl+V, removed once saved
    property string status: ""
    property bool statusBad: false
    property bool saving: false
    property bool picking: false   // the card stepped aside for the file picker

    readonly property bool empty: titleIn.text.trim() === "" && body.text.trim() === "" && files.length === 0
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")

    onOpenChanged: {
        if (open) {
            saving = false
            Chit.quiet(60)
            refreshPreview()
            focusTimer.restart()
        } else if (!picking) {
            Chit.quiet(0)
        }
    }

    function draft() {
        return { title: titleIn.text, body: body.text, list: root.list, files: root.files.map(f => f.path) }
    }
    function refreshPreview() { status = ""; previewDebounce.restart() }
    function say(text, bad) { status = text; statusBad = bad === true }

    function clear() {
        titleIn.text = ""
        body.text = ""
        list = false
        files = []
        if (pasted.length > 0) {
            Quickshell.execDetached(["rm", "-rf"].concat(pasted.map(p => p.replace(/\/[^/]*$/, ""))))
            pasted = []
        }
    }

    function submit() {
        if (saving) return
        if (empty) { jolt(); return }
        if (!Chit.up) { say("chitd isn't running", true); jolt(); return }
        saving = true
        Chit.compose(draft())
    }

    function addPaths(paths) {
        const fresh = paths.filter(p => p !== "" && !root.files.some(f => f.path === p))
        if (fresh.length > 0) Chit.inspect(fresh)
    }
    function removeFile(path) {
        files = files.filter(f => f.path !== path)
        refreshPreview()
    }

    Connections {
        target: Chit
        function onInspected(checked) {
            if (!root.open && !root.picking) return
            const ok = checked.filter(f => !f.error)
            const bad = checked.filter(f => f.error)
            if (ok.length > 0) { root.files = root.files.concat(ok); root.refreshPreview() }
            if (bad.length > 0) { root.say(`${bad[0].name}: ${bad[0].error}`, true); root.jolt() }
        }
        function onComposed(ok, summary, error) {
            if (!root.saving) return
            root.saving = false
            if (ok) { root.clear(); root.dismiss() }
            else { root.say(error, true); root.jolt() }
        }
    }

    Timer { id: previewDebounce; interval: 150; onTriggered: if (!root.empty) Chit.previewDraft(root.draft()) }
    Timer { interval: 45000; repeat: true; running: root.open; onTriggered: Chit.quiet(60) }
    Timer { id: focusTimer; interval: 30; onTriggered: (titleIn.text !== "" && body.text === "" ? titleIn : body).forceActiveFocus() }

    // ---- clipboard: an image becomes a file; copied files attach; text pastes
    property string pasteTarget: ""
    function paste() {
        pasteTypes.running = true
    }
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
                    const name = `pasted-${Qt.formatDateTime(stamp, "yyyy-MM-dd-HHmmss")}.${ext}`
                    const dir = `${root.runDir}/chit-paste/${stamp.getTime()}`
                    root.pasteTarget = `${dir}/${name}`
                    pasteImage.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && wl-paste --type "$1" > "$2"',
                                          "sh", image, root.pasteTarget]
                    pasteImage.running = true
                } else body.paste()
            }
        }
    }
    Process {
        id: pasteImage
        onExited: code => {
            if (code !== 0) { root.say("couldn't read the clipboard image", true); return }
            root.pasted = root.pasted.concat([root.pasteTarget])
            root.addPaths([root.pasteTarget])
        }
    }
    Process {
        id: uriList
        command: ["wl-paste", "--type", "text/uri-list"]
        stdout: StdioCollector {
            onStreamFinished: root.addPaths(text.split(/\r?\n/)
                .filter(u => u.startsWith("file://"))
                .map(u => decodeURIComponent(u.slice(7))))
        }
    }

    // ---- file picker: the card steps aside (and gives up the keyboard)
    // while it is open, then comes back with the draft intact.
    // LASTSHELL_CHIT_PICKER replaces zenity (the harness prints paths).
    function pick() {
        picking = true
        open = false
        const custom = Quickshell.env("LASTSHELL_CHIT_PICKER")
        picker.command = custom ? ["sh", "-c", custom]
            : ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Attach to note"]
        picker.running = true
    }
    Process {
        id: picker
        stdout: StdioCollector { id: picked }
        onExited: {
            root.open = true
            root.picking = false
            root.addPaths(picked.text.split("\n").map(p => p.trim()))
        }
    }

    // Keys shared by the title and the body.
    function common(event) {
        const ctrl = event.modifiers & Qt.ControlModifier
        if (event.key === Qt.Key_Escape) { root.dismiss(); return true }
        if (ctrl && event.key === Qt.Key_L) { root.list = !root.list; root.refreshPreview(); return true }
        if (ctrl && event.key === Qt.Key_O) { root.pick(); return true }
        if (ctrl && event.key === Qt.Key_V) { root.paste(); return true }
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
            root.submit(); return true
        }
        return false
    }

    readonly property string line: {
        if (saving) return "saving…"
        if (status !== "") return status
        if (!Chit.up) return "chitd isn't running"
        if (empty) return list ? "a list: one item per line" : "a note, or list: items"
        if (Chit.draftError !== "") return Chit.draftError
        const s = Chit.draftSummary
        return Chit.online || s === "" ? s : `${s} · offline, sends when back`
    }
    readonly property bool lineBad: (status !== "" && statusBad) || !Chit.up || (!empty && Chit.draftError !== "")

    Column {
        width: parent.width

        DropArea {
            width: parent.width
            height: content.height
            onDropped: drop => {
                if (drop.hasUrls) root.addPaths(drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))))
            }

            Column {
                id: content
                width: parent.width

                ModalHeader {
                    icon: root.list ? "list-checks" : "sticky-note"
                    showQuery: false

                    TextInput {
                        id: titleIn
                        anchors.verticalCenter: parent.verticalCenter
                        x: 48
                        width: parent.width - x - 18
                        clip: true
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(17)
                        font.bold: true
                        color: Theme.text
                        selectionColor: Theme.selFill
                        selectedTextColor: Theme.text
                        selectByMouse: true
                        cursorDelegate: Caret { active: titleIn.activeFocus && root.open }
                        onTextChanged: root.refreshPreview()
                        KeyNavigation.tab: body
                        Keys.onPressed: event => {
                            if (root.common(event)) { event.accepted = true; return }
                            if (event.key === Qt.Key_Down) { body.forceActiveFocus(); event.accepted = true }
                        }
                        PopText {
                            visible: titleIn.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            size: 17
                            color: Theme.textFaint
                            text: "Title"
                        }
                    }
                }

                Flickable {
                    id: scroller
                    x: 18
                    width: parent.width - 36
                    height: Math.min(Math.max(body.contentHeight, body.font.pixelSize * 3.2), 320) + 28
                    contentHeight: body.contentHeight + 28
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    function follow(r) {
                        if (r.y + 14 < contentY) contentY = Math.max(0, r.y)
                        else if (r.y + r.height + 14 > contentY + height) contentY = r.y + r.height + 28 - height
                    }

                    TextEdit {
                        id: body
                        y: 14
                        width: scroller.width
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(15)
                        color: Theme.text
                        selectionColor: Theme.selFill
                        selectedTextColor: Theme.text
                        selectByMouse: true
                        persistentSelection: false
                        cursorDelegate: Caret { active: body.activeFocus && root.open }
                        onTextChanged: root.refreshPreview()
                        onCursorRectangleChanged: scroller.follow(cursorRectangle)
                        KeyNavigation.backtab: titleIn
                        Keys.onPressed: event => {
                            if (root.common(event)) { event.accepted = true; return }
                            if (event.key === Qt.Key_Tab) { titleIn.forceActiveFocus(); event.accepted = true }
                            else if (event.key === Qt.Key_Up && body.cursorPosition === 0) { titleIn.forceActiveFocus(); event.accepted = true }
                        }
                        PopText {
                            visible: body.text === ""
                            size: 15
                            color: Theme.textFaint
                            text: root.list ? "One item per line" : "Take a note…"
                        }
                    }
                }

                // attached files: images as thumbnails, the rest as chips
                Flow {
                    visible: root.files.length > 0
                    x: 18
                    width: parent.width - 36
                    spacing: Theme.gap
                    bottomPadding: 14

                    Repeater {
                        model: root.files
                        Rectangle {
                            id: tile
                            required property var modelData
                            readonly property bool image: modelData.image === true
                            width: image ? 76 : fileRow.implicitWidth + 24
                            height: image ? 76 : 34
                            radius: Theme.innerRadius
                            color: Theme.overlay
                            border.width: Theme.hairline
                            border.color: Theme.border
                            clip: true

                            Image {
                                visible: tile.image
                                anchors.fill: parent
                                anchors.margins: 1
                                source: tile.image ? "file://" + tile.modelData.path : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(152, 152)
                                asynchronous: true
                            }
                            Row {
                                id: fileRow
                                visible: !tile.image
                                anchors.centerIn: parent
                                spacing: 6
                                LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "file"; color: Theme.neutral }
                                PopText { anchors.verticalCenter: parent.verticalCenter; size: 13; text: tile.modelData.name }
                                PopText { anchors.verticalCenter: parent.verticalCenter; size: 12; color: Theme.textFaint; text: root.sizeOf(tile.modelData.size) }
                            }
                            // remove: shown while the pointer is on the tile
                            Rectangle {
                                visible: hover.hovered
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 3
                                width: 20; height: 20; radius: 10
                                color: Theme.base
                                LucideIcon { anchors.centerIn: parent; name: "x"; font.pixelSize: 12; color: Theme.text }
                                TapHandler { onTapped: root.removeFile(tile.modelData.path) }
                            }
                            HoverHandler { id: hover }
                        }
                    }
                }

                Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

                Item {
                    width: parent.width
                    height: 40
                    PopText {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 18
                        width: parent.width - 36
                        elide: Text.ElideRight
                        size: 14
                        color: root.lineBad ? Theme.crit : Theme.neutral
                        text: root.line
                    }
                }
            }
        }

        ModalFooter {
            hints: [
                Hints.enter("save"), Hints.shiftEnter("new line"), Hints.key("^L", root.list ? "note" : "list"),
                Hints.key("^V", "paste"), Hints.key("^O", "attach"), Hints.esc("keep draft"),
            ]
        }
    }

    function sizeOf(n) {
        if (n >= 1048576) return `${(n / 1048576).toFixed(1)} MB`
        if (n >= 1024) return `${Math.round(n / 1024)} KB`
        return `${n} B`
    }
}
