import QtQuick

// chit chip: a sticky note, with the count of open items across your
// pinned lists. Hover shows the pinned notes; tap an item to check it off.
// Click opens the composer (the same as Super+I); a note's title opens
// that note on the board. Hidden while chitd
// is not running.
Chip {
    id: root
    edge: "top"
    present: Chit.up

    readonly property color tone: !Chit.online ? Qt.alpha(Theme.text, 0.45)
        : Chit.pinnedOpen > 0 ? Theme.text : Theme.neutral

    onClicked: Chit.captureRequested()

    // Popout rows, flattened so one PopItem delegate draws them all: a
    // header per pinned note, then its open items (or the start of its text).
    readonly property int itemsShown: 8
    readonly property var rows: {
        const out = []
        for (const n of Chit.pinned) {
            out.push({ kind: "note", note: n })
            if (n.kind === "list") {
                const open = n.items.filter(i => !i.checked)
                for (const it of open.slice(0, itemsShown)) out.push({ kind: "item", note: n, item: it })
                if (open.length > itemsShown) out.push({ kind: "more", note: n, count: open.length - itemsShown })
            } else if (n.body !== "") {
                out.push({ kind: "text", note: n })
            }
        }
        return out
    }

    function trailingOf(n) {
        if (n.kind !== "list") return n.files.length > 0 ? `${n.files.length} files` : ""
        if (n.open === 0) return n.done > 0 ? "all done" : "empty"
        return n.done > 0 ? `${n.open} open · ${n.done} done` : `${n.open} open`
    }

    ChipBody {
        LucideIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: "sticky-note"
            color: root.tone
        }
        ValueText {
            visible: Chit.pinnedOpen > 0
            text: String(Chit.pinnedOpen)
            color: root.tone
        }
    }

    Popout {
        owner: root
        sheetWidth: Theme.popM
        title: "Notes"
        status: !Chit.signedIn ? "Signed out"
            : !Chit.online ? "Offline"
            : Chit.pending > 0 ? "Sending" : ""
        tone: root.tone
        click: "new note"
        onShowingChanged: Chit.quiet(showing ? 60 : 0)

        Repeater {
            model: root.rows
            PopItem {
                required property var modelData
                readonly property var row: modelData
                icon: row.kind === "note" ? (row.note.kind === "list" ? "list-checks" : "sticky-note")
                    : row.kind === "item" ? "square" : ""
                iconTone: row.kind === "note" ? Theme.accent : Theme.neutral
                title: row.kind === "note" ? row.note.label
                    : row.kind === "item" ? row.item.text
                    : row.kind === "more" ? `${row.count} more`
                    : ""
                tone: row.kind === "more" ? Theme.neutral : Theme.text
                subtitle: row.kind === "text" ? row.note.body : ""
                subtitleLines: 3
                trailing: row.kind === "note" ? root.trailingOf(row.note) : ""
                interactive: row.kind === "item" || row.kind === "note"
                onClicked: row.kind === "note" ? Chit.openNote(row.note.id) : Chit.check(row.item.id, true)
            }
        }

        PopText {
            visible: Chit.pinned.length === 0
            width: parent.width
            color: Theme.neutral
            wrapMode: Text.WordWrap
            text: Chit.notes.filter(n => !n.trashed).length === 0 ? "No notes yet."
                : "Pin a note to keep it here: chit pin <note>"
        }

        Divider { width: parent.width }

        Row {
            spacing: Theme.gap
            PopAction { icon: "plus"; text: "New note"; onClicked: Chit.captureRequested() }
        }
    }
}
