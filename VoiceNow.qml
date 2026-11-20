import QtQuick

// Who has the floor in the voice popout, and what they are saying or
// hearing: the voice mark beside a line naming the speaker and the words
// under it. An instrument of the Voice popout; the chip hands it its state.
Row {
    id: root
    property string who: "idle"       // VoiceChip.who
    property string markMode: "idle"
    property bool active: false
    property color tone: Theme.text

    width: parent ? parent.width : 0
    spacing: Theme.gapLoose

    Item {
        id: mark
        width: Theme.rowH(false); height: width
        VoiceMark {
            anchors.centerIn: parent
            unit: 2
            visible: !(root.who === "idle" && !Voice.micOn)
            mode: root.markMode
            tone: root.active ? root.tone : Theme.textMuted
        }
        LucideIcon {
            anchors.centerIn: parent
            visible: root.who === "idle" && !Voice.micOn
            name: "mic-off"; size: Theme.iconL; color: Theme.textMuted
        }
    }
    Column {
        width: parent.width - mark.width - parent.spacing
        spacing: Theme.gapTight
        PopText {
            role: "meta"
            color: root.active ? root.tone : Theme.neutral
            text: ({
                deskdoc: "Deskdoc",
                claude: "Claude",
                reader: "Reader",
                listening: "Listening",
                thinking: Voice.thinking === "dictation" ? "Dictation  ·  tidying up" : "Deskdoc  ·  thinking",
                dictating: Voice.dictation?.voice ? "Dictating  ·  by voice" : "Dictating",
                down: "Deskvoice",
            })[root.who] ?? "Quiet"
        }
        PopText {
            visible: text !== ""
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
            color: root.active ? Theme.text : Theme.neutral
            text: {
                const w = root.who
                if (w === "dictating") return Voice.dictation?.partial || "Go ahead…"
                if (w === "listening") return "Speak now."
                if (w === "thinking") return ({ dictation: "Cleaning up your words for the window you're in…",
                                                transcribing: "Working out what you said…" })[Voice.thinking]
                                             ?? (Voice.recent.slice().reverse().find(e => e.kind === "heard")?.text ?? "Working on it…")
                if (w === "deskdoc" || w === "claude") return Voice.speaking?.text ?? ""
                if (w === "reader") return Reader.starting ? "Preparing…" : Reader.playing ? "Reading." : "Paused."
                if (w === "down") return "systemctl --user start deskvoice"
                return Voice.micOn ? "Say “ok computer”." : ""
            }
        }
    }
}
