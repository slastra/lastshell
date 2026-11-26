import QtQuick
import ".."  // root module: Chit

// Super+I: a new chit note. The surface is NotePanel, the same one the
// board opens notes in; this is only its window. Esc keeps the draft.
Overlay {
    id: root

    cardWidth: 640
    contentPadding: 2

    // the file picker: the card steps aside (and gives up the keyboard)
    // while the picker is up, then comes back with the draft intact
    property bool picking: false
    function stepAside(on) { picking = on; open = !on }

    onOpenChanged: {
        if (open) { Chit.quiet(60); panel.begin() }
        else if (!picking) Chit.quiet(0)
    }
    Timer { interval: 45000; repeat: true; running: root.open; onTriggered: Chit.quiet(60) }

    NotePanel {
        id: panel
        width: parent.width
        mode: "new"
        host: root
        maxHeight: root.height - 200
        onFinished: if (!root.picking) root.dismiss()
    }
}
