pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// chit notes (~/Projects/Go/chit), through chitd's socket: the pinned notes
// for the bar chip, and checking items off from its popout. chitd keeps the
// replica and the outbox, so this works offline, and it raises the reminder
// and activity toasts itself. Writing and editing notes is the chit app's
// job. One subscription; chitd pushes the whole state after every change.
// LASTSHELL_CHIT_SOCKET points it elsewhere (the harness).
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

    property string _notesKey: ""

    function send(msg) {
        if (!sock.connected) return false
        sock.write(JSON.stringify(msg) + "\n")
        sock.flush()
        return true
    }

    function check(item, on) { send({ op: "check", item: item, on: on }) }
    // hold activity toasts back while the popout is open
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
                if (m.event === "state") root.apply(m)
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
