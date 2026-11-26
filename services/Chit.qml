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
    // [{id, title (own, may be ""), label (what to show), kind, color, body,
    //   pinned, archived, trashed, owned, shared, open, done,
    //   items: [{id, text, checked, indent}],
    //   files: [{id, name, size, type, image, pending}], reminder, updated}]
    property var notes: []
    readonly property var pinned: notes.filter(n => n.pinned && !n.archived && !n.trashed)
    // open items across pinned lists: the chip's count
    readonly property int pinnedOpen: pinned.reduce((sum, n) => sum + (n.open ?? 0), 0)

    // the chip's click and its New note action open the composer
    signal captureRequested()
    // open one note in the board's editor (the chip's note titles)
    signal openNoteRequested(string id)
    function openNote(id) { openNoteRequested(id) }
    // add-item answered with the new item's id (the editor focuses it)
    signal itemAdded(string id)
    signal failed(string error)

    // local files for attachments, fetched (and cached) by chitd:
    // "id|thumb" -> path, "" when it could not be had
    property var paths: ({})
    property var _asked: ({})
    // the composer's answers: files checked, a draft saved
    signal inspected(var files)
    signal composed(bool ok, string summary, string error)

    // composer preview: what saving the current draft would do
    property string draftSummary: ""
    property string draftError: ""
    property int _draftSeq: 0

    property string _notesKey: ""
    property int _req: 0

    function send(msg) {
        if (!sock.connected) return false
        sock.write(JSON.stringify(msg) + "\n")
        sock.flush()
        return true
    }

    // draft: {title, body, list, files: [paths]}
    function previewDraft(draft) {
        const n = ++_draftSeq
        if (!send({ op: "compose-preview", draft: draft, req: `cpreview:${n}` })) {
            draftSummary = ""; draftError = "chitd isn't running"
        }
    }
    function compose(draft) {
        if (!send({ op: "compose", draft: draft, req: `compose:${++_req}` }))
            composed(false, "", "chitd isn't running")
    }
    // check paths before they join a draft: [{path, name, size, type, image, error}]
    function inspect(paths) { send({ op: "files", paths: paths, req: `files:${++_req}` }) }

    // one field of one record, as chitd allows: notes title/body/color/
    // trashed/deleted, items text/checked/deleted/indent/order, note_state
    // pinned/archived/reminder/reminder_done, attachments deleted
    function set(collection, id, field, value) {
        send({ op: "set", collection: collection, id: id, field: field, value: value, req: `set:${++_req}` })
    }
    function addItem(note, text, after) {
        send({ op: "add-item", note: note, text: text, after: after ?? "", req: `add:${++_req}` })
    }
    // files onto an open note: chitd copies and uploads them
    function attach(note, paths) { send({ op: "attach", note: note, paths: paths, req: `set:${++_req}` }) }
    // a note becomes a checklist ("list") or text again ("text")
    function convert(note, kind) { send({ op: "convert", note: note, kind: kind, req: `set:${++_req}` }) }
    function noteById(id) { return notes.find(n => n.id === id) ?? null }
    // a local path for an attachment (a thumb size, or "" for the file);
    // asks chitd the first time and answers through `paths`
    function fileFor(id, thumb) {
        const key = `${id}|${thumb ?? ""}`
        if (paths[key] !== undefined) return paths[key]
        if (!_asked[key]) {
            _asked[key] = true
            send({ op: "fetch", id: id, thumb: thumb ?? "", req: `fetch:${key}` })
        }
        return ""
    }
    // fetch the original and hand it to the desktop's default app
    function openFile(id) {
        const key = `${id}|`
        if (paths[key]) { Quickshell.execDetached(["xdg-open", paths[key]]); return }
        send({ op: "fetch", id: id, thumb: "", req: `open:${key}` })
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
                if (req.startsWith("cpreview:")) {
                    if (Number(req.slice(9)) !== root._draftSeq) return   // an older edit's answer
                    root.draftSummary = m.ok ? (m.plan?.summary ?? "") : ""
                    root.draftError = m.ok ? "" : (m.error ?? "")
                } else if (req.startsWith("compose:")) {
                    root.composed(m.ok === true, m.plan?.summary ?? "", m.error ?? "")
                } else if (req.startsWith("files:")) {
                    root.inspected(m.files ?? [])
                } else if (req.startsWith("fetch:") || req.startsWith("open:")) {
                    const key = req.slice(req.indexOf(":") + 1)
                    const next = Object.assign({}, root.paths)
                    next[key] = m.ok ? m.path : ""
                    root.paths = next
                    if (req.startsWith("open:")) {
                        if (m.ok) Quickshell.execDetached(["xdg-open", m.path])
                        else root.failed(m.error ?? "couldn't open the file")
                    }
                } else if (req.startsWith("add:")) {
                    if (m.ok) root.itemAdded(m.id)
                    else root.failed(m.error ?? "")
                } else if (req.startsWith("set:")) {
                    if (!m.ok) root.failed(m.error ?? "")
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
