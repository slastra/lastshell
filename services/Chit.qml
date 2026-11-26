pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// chit notes (~/Projects/Go/chit), through chitd's socket: chitd keeps the
// replica and the outbox, so everything here works offline and edits land
// instantly. One subscription; chitd pushes the whole (trimmed) state after
// every change. LASTSHELL_CHIT_SOCKET points it elsewhere (the harness).
//
// No Theme here: a singleton reaching Theme can resolve it undefined and
// paint black (see Deskwatch.qml). Colors belong to the chip.
Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("LASTSHELL_CHIT_SOCKET")
        || `${Quickshell.env("XDG_RUNTIME_DIR")}/chit.sock`

    readonly property bool up: sock.connected
    property bool online: false
    property bool signedIn: false
    property int pending: 0
    property string error: ""
    // [{id, title, kind, color, body, pinned, archived, shared, open, done,
    //   items: [{id, text, checked, indent}], attachments, reminder, updated}]
    property var notes: []
    readonly property var pinned: notes.filter(n => n.pinned && !n.archived)
    // open items across pinned lists: the chip's count
    readonly property int pinnedOpen: pinned.reduce((sum, n) => sum + (n.open ?? 0), 0)

    // the capture box asks chitd what a line would do before saving it
    property string previewText: ""
    property string previewSummary: ""
    property string previewError: ""

    signal captureRequested()
    // a capture finished: ok, the sentence it did, or why not
    signal captured(bool ok, string summary, string error)

    property string _notesKey: ""
    property int _req: 0

    function send(msg) {
        if (!sock.connected) return false
        sock.write(JSON.stringify(msg) + "\n")
        sock.flush()
        return true
    }

    function preview(text) {
        previewText = text
        if (text.trim() === "") { previewSummary = ""; previewError = ""; return }
        send({ op: "preview", text: text, req: `preview:${text}` })
    }
    function capture(text) {
        if (!send({ op: "capture", text: text, req: `capture:${++_req}` }))
            captured(false, "", "chitd isn't running")
    }
    function check(item, on) { send({ op: "check", item: item, on: on }) }
    function pin(note, on) { send({ op: "pin", note: note, on: on }) }
    // hold activity toasts back while a chit surface is open
    function quiet(seconds) { send({ op: "quiet", seconds: seconds }) }

    function apply(m) {
        online = m.online === true
        signedIn = m.signed_in === true
        pending = m.pending ?? 0
        error = m.error ?? ""
        // reassign only on a real change, so an unchanged push wakes no bindings
        const key = JSON.stringify(m.notes ?? [])
        if (key !== _notesKey) { _notesKey = key; notes = m.notes ?? [] }
    }

    Socket {
        id: sock
        path: root.socketPath
        connected: true
        onConnectionStateChanged: {
            if (connected) root.send({ op: "subscribe" })
            else { root.online = false; root.notes = []; root._notesKey = "" }
        }
        parser: SplitParser {
            onRead: line => {
                let m
                try { m = JSON.parse(line) } catch (e) { return }
                if (m.event === "state") { root.apply(m); return }
                const req = m.req ?? ""
                if (req.startsWith("preview:")) {
                    if (req.slice(8) !== root.previewText) return   // an older keystroke's answer
                    root.previewSummary = m.ok ? (m.plan?.summary ?? "") : ""
                    root.previewError = m.ok ? "" : (m.error ?? "")
                } else if (req.startsWith("capture:")) {
                    root.captured(m.ok === true, m.plan?.summary ?? "", m.error ?? "")
                }
            }
        }
    }
    // chitd restarts (or starts after the shell): try again every few seconds
    Timer {
        interval: 3000
        repeat: true
        running: !sock.connected
        onTriggered: sock.connected = true
    }
}
