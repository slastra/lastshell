import QtQuick
import ".."  // root module: Chit, Theme
import "Hints.js" as Hints

// Quick capture into chit (SUPER+I): one line, Enter saves. "groceries: milk,
// eggs" adds to that list, "wifi: guest code" adds a line to that note,
// anything else is a new note. chitd parses it (the same grammar voice will
// use) and the line under the input says what Enter will do before you
// press it. Works offline: chitd queues the edit.
Overlay {
    id: root

    cardWidth: 520
    contentPadding: 2

    property string text: ""
    property string status: ""
    property bool saving: false

    onOpenChanged: {
        if (open) { text = ""; status = ""; saving = false; Chit.preview(""); Chit.quiet(60) }
        else Chit.quiet(0)
    }
    onTextChanged: { status = ""; previewDebounce.restart() }

    Timer { id: previewDebounce; interval: 120; onTriggered: Chit.preview(root.text) }
    // keep activity toasts held while the box stays open
    Timer { interval: 45000; repeat: true; running: root.open; onTriggered: Chit.quiet(60) }

    function submit() {
        if (text.trim() === "") { jolt(); return }
        if (!Chit.up) { status = "chitd isn't running"; jolt(); return }
        saving = true
        Chit.capture(text)
    }

    Connections {
        target: Chit
        function onCaptured(ok, summary, error) {
            if (!root.open || !root.saving) return
            root.saving = false
            if (ok) root.dismiss()
            else { root.status = error; root.jolt() }
        }
    }

    readonly property string line: {
        if (status !== "") return status
        if (!Chit.up) return "chitd isn't running"
        if (text.trim() === "") return "a note, or list: items"
        if (Chit.previewText !== text) return ""   // waiting on chitd
        if (Chit.previewError !== "") return Chit.previewError
        const s = Chit.previewSummary
        return Chit.online ? s : `${s} · offline, sends when back`
    }
    readonly property bool lineBad: status !== "" || !Chit.up
        || (text.trim() !== "" && Chit.previewText === text && Chit.previewError !== "")

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) root.dismiss()
            else if (root.saving) return
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.submit()
            else if (event.key === Qt.Key_Backspace) {
                root.text = (event.modifiers & Qt.ControlModifier)
                    ? root.text.replace(/\S+\s*$/, "") : root.text.slice(0, -1)
            }
            else if (event.key === Qt.Key_U && (event.modifiers & Qt.ControlModifier)) root.text = ""
            else if (event.text && event.text >= " ") root.text += event.text
            else return
            event.accepted = true
        }

        ModalHeader {
            icon: "sticky-note"
            query: root.text
            active: root.open && !root.saving
        }

        Item {
            width: parent.width
            height: 44
            PopText {
                anchors.verticalCenter: parent.verticalCenter
                x: 18
                width: parent.width - 36
                elide: Text.ElideRight
                size: 14
                color: root.lineBad ? Theme.crit : Theme.neutral
                text: root.saving ? "saving…" : root.line
            }
        }

        ModalFooter {
            hints: [Hints.enter("save"), Hints.esc("cancel")]
        }
    }
}
