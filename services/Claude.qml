pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// Claude Code session state, from scripts/claude-status.py's
// snapshot. The daemon owns liveness, MQTT face state, quota parsing and
// the /proc ppid walk that maps sessions to windows; this just watches.
Singleton {
    id: root

    // keyed so a changed snapshot only touches the sessions that came or went
    readonly property SyncedList sessions: SyncedList {}
    property var quota: ({ frames: [], worstPct: 0, stale: false })

    FileView {
        // LASTSHELL_CLAUDE_SNAPSHOT: a test harness's own file
        path: Quickshell.env("LASTSHELL_CLAUDE_SNAPSHOT")
            || Quickshell.env("XDG_RUNTIME_DIR") + "/lastshell-claude.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: parse()
        function parse() {
            try {
                const j = JSON.parse(text())
                root.sessions.sync(j.sessions ?? [], "pid")
                root.quota = j.quota ?? { frames: [], worstPct: 0, stale: false }
            } catch (e) { /* mid-write */ }
        }
    }
}
