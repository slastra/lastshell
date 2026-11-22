import QtQuick

// What is being said or heard right now, in the voice popout: the voice mark
// beside the words. Who is speaking is said once, on that voice's lane, and
// what it is doing is the popout's status; this is only the words. The chip
// hands it its state. Shown while deskdoc or Claude speak, the mic is open,
// deskdoc thinks or you dictate; the reader shows its own passage.
Row {
    id: root
    property string who: "idle"       // VoiceChip.who
    property string markMode: "idle"
    property color tone: Theme.text

    width: parent ? parent.width : 0
    spacing: Theme.gapLoose

    Item {
        id: mark
        width: Theme.rowH(false); height: width
        VoiceMark {
            anchors.centerIn: parent
            unit: 2
            mode: root.markMode
            tone: root.tone
        }
    }
    PopText {
        anchors.verticalCenter: lines > 1 ? undefined : mark.verticalCenter
        readonly property int lines: lineCount
        width: parent.width - mark.width - parent.spacing
        wrapMode: Text.Wrap
        maximumLineCount: 4
        elide: Text.ElideRight
        text: {
            const w = root.who
            if (w === "dictating") return Voice.dictation?.partial || "Go ahead…"
            if (w === "listening") return "Speak now."
            if (w === "thinking") return ({ dictation: "Cleaning up your words for the window you're in…",
                                            transcribing: "Working out what you said…" })[Voice.thinking]
                                         ?? (Voice.recent.slice().reverse().find(e => e.kind === "heard")?.text ?? "Working on it…")
            if (w === "deskdoc" || w === "claude") return Voice.speaking?.text ?? ""
            return ""
        }
    }
}
