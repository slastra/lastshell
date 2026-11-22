import QtQuick

// The desk's voice, in one chip (services/Voice.qml for deskvoice,
// services/Reader.qml for the narrator). It replaces the reader chip.
//
// One mouth, many voices: the chip's rule lights in the color of whoever
// has the floor, and the mark beside it steps while they talk (Voice.tone:
// deskdoc the accent, Claude the agent role, the reader ok, the open mic
// warn, dictation crit). Idle it is just the mark, muted; with the wake
// word off, a struck mic.
//
// Click: stop deskdoc or Claude mid-sentence, else play-pause the reader.
// Right-click: the wake word on or off. Wheel: skip passages while reading.
// The popout holds the rest, in the popout order: what is being said or
// heard and the reader's player, then the three voices (a click picks each
// one's voice), the last few exchanges, and the controls.
Chip {
    id: root
    edge: "bottom"
    present: Voice.up || Reader.active

    readonly property string who: Voice.who
    readonly property color tone: Voice.tone(who)
    readonly property bool talking: who === "deskdoc" || who === "claude"
    active: who !== "idle" && who !== "down"
    accent: tone

    onClicked: {
        if (talking) Voice.stopSpeaking()
        else if (Reader.active) Reader.toggle()
    }
    onRightClicked: if (Voice.up) Voice.setMic(!Voice.micOn)
    onWheelUp: if (Reader.active) Reader.prev()
    onWheelDown: if (Reader.active) Reader.next()

    // the voices popout's open picker: "deskdoc", "claude", "reader" or none
    property string pickingLane: ""

    // deskdoc and Claude pick from deskvoice's English Kokoro voices, the
    // reader from its own list (its config's shortlist, else every voice)
    function laneVoices(id) {
        if (id === "reader") return Reader.voices
        return Voice.voiceList
            .filter(v => v.engine === "kokoro" && /^[ab][fm]_/.test(v.name))
            .map(v => ({ key: v.name, label: v.label }))
    }
    function laneCurrent(id) {
        if (id === "reader") return Reader.config.voice ?? ""
        return Voice.voices[id === "deskdoc" ? "assistant" : "cue"] ?? ""
    }
    function lanePick(id, key) {
        if (id === "reader") Reader.pickVoice(key)
        else Voice.pickVoice(id === "deskdoc" ? "assistant" : "cue", key)
        pickingLane = ""     // a pick closes the drawer: its header has moved up out from under the hand
    }

    readonly property string markMode: who === "dictating" ? "dictating"
        : who === "listening" ? "listening"
        : who === "thinking" ? "thinking"
        : talking || Reader.playing ? "speaking" : "idle"

    readonly property string label: {
        const d = Voice.dictation
        if (who === "dictating") return `${Math.floor((d?.secs ?? 0) / 60)}:${String((d?.secs ?? 0) % 60).padStart(2, "0")}`
        if (who === "listening") return "listening"
        if (who === "thinking") return Voice.thinking === "dictation" ? "typing" : "thinking"
        if (who === "deskdoc") return "doc"
        if (who === "claude") return "claude"
        if (who === "reader") {
            const s = Reader.state
            if (Reader.starting) return "reading…"
            if (Reader.finished) return "done"
            return `${s.position}/${s.passages}${s.complete ? "" : "+"}`
        }
        return ""
    }

    ChipBody {
        Item { // one fixed slot for the mark or the struck mic, so the chip
               // keeps its width when the wake word goes on or off
            width: 14
            height: parent.height
            VoiceMark {
                anchors.centerIn: parent
                visible: !(root.who === "idle" && !Voice.micOn)
                mode: root.markMode
                tone: root.active ? root.tone : Theme.textMuted
            }
            LucideIcon { // the wake word is off: no capture
                anchors.centerIn: parent
                visible: root.who === "idle" && !Voice.micOn
                name: "mic-off"
                font.pixelSize: 13
                color: Theme.textFaint
            }
        }
        ValueText {
            visible: root.label !== ""
            text: root.label
            color: root.tone
            font.italic: root.who === "reader" && !Reader.playing
        }
    }

    // --- popout ----------------------------------------------------------------
    // The popout's verdict: what the voice is doing, in that voice's color.
    // Which voice it is shows on its lane, where the mark moves.
    readonly property string verdict: {
        if (!Voice.up) return "Not running"
        switch (who) {
        case "dictating": return "Dictating"
        case "listening": return "Listening"
        case "thinking": return Voice.thinking === "dictation" ? "Typing" : "Thinking"
        case "deskdoc": case "claude": return "Speaking"
        case "reader": return Reader.starting ? "Starting" : Reader.finished ? "Done" : Reader.playing ? "Reading" : "Paused"
        }
        return Voice.readerHeld ? "Reader held" : ""
    }
    // a voice's name, as its list labels it, without the "(American female)"
    // "onyx (American male)", "george (kokoro, British male)": the name
    // to show, and the rest to show dim and search by
    function voiceOption(v) {
        const m = v.label.match(/^(.*?)\s*\((.*)\)$/)
        const name = m ? m[1] : v.label
        return { key: v.key, label: name.charAt(0).toUpperCase() + name.slice(1), detail: m ? m[2] : "" }
    }
    function voiceName(lane, key) {
        const list = lane === "reader" ? Reader.voices : root.laneVoices(lane)
        const label = list.find(v => v.key === key)?.label ?? key.replace(/^kokoro-/, "").replace(/^[a-z]{2}_/, "")
        const name = label.replace(/\s*\(.*\)$/, "")
        return name.charAt(0).toUpperCase() + name.slice(1)
    }
    readonly property var lanes: [
        { id: "deskdoc", name: "Deskdoc" },
        { id: "claude", name: "Claude" },
        { id: "reader", name: "Reader" },
    ].filter(l => Voice.up || l.id === "reader")

    Popout {
        id: pop
        owner: root
        onShowingChanged: if (showing) Reader.wake(); else root.pickingLane = ""

        sheetWidth: Theme.popL
        title: "Voice"
        status: root.verdict
        tone: !Voice.up ? Theme.crit : root.active ? root.tone : Theme.neutral
        click: root.talking ? "stop speech" : Reader.active ? "pause the reader" : ""
        rightClick: Voice.up ? "wake word" : ""
        scroll: Reader.active ? "reader passage" : ""

        // what is being said or heard right now; the reader shows its own
        VoiceNow {
            visible: ["deskdoc", "claude", "listening", "thinking", "dictating"].includes(root.who)
            who: root.who; markMode: root.markMode; tone: root.tone
        }
        Loader {
            active: Reader.active
            visible: active
            width: parent.width
            sourceComponent: ReaderPanel { live: pop.showing }
        }
        Divider { width: parent.width; visible: root.active || Reader.active }

        // the voices: each lane's mark in its color, moving while it has the
        // floor; a click opens its voice list under it
        Repeater {
            model: root.lanes
            PopItem {
                id: lane
                required property var modelData
                readonly property bool on: root.who === modelData.id
                    || (modelData.id === "deskdoc" && root.who === "thinking" && Voice.thinking === "reply")
                readonly property bool picking: root.pickingLane === modelData.id
                readonly property int waiting: modelData.id === "reader" ? 0
                    : Voice.status.queued?.[modelData.id === "deskdoc" ? "assistant" : "cue"] ?? 0
                interactive: true
                selected: picking
                leading: VoiceMark {
                    mode: !lane.on ? "idle" : root.who === "thinking" ? "thinking"
                        : lane.modelData.id !== "reader" || Reader.playing ? "speaking" : "idle"
                    tone: Voice.tone(lane.modelData.id)
                }
                tone: lane.on ? Voice.tone(modelData.id) : Theme.text
                title: modelData.name
                subtitle: waiting > 0 ? `${waiting} waiting` : ""
                trailing: root.voiceName(modelData.id, root.laneCurrent(modelData.id))
                trailingItem: LucideIcon {
                    name: lane.picking ? "chevron-up" : "chevron-down"
                    size: Theme.iconS
                    color: Theme.neutral
                }
                onClicked: root.pickingLane = picking ? "" : modelData.id
                // a click opens a search for its voice under it
                Drawer {
                    open: lane.picking
                    content: PopSelect {
                        active: lane.picking
                        noun: "voices"
                        options: root.laneVoices(lane.modelData.id).map(v => root.voiceOption(v))
                        current: root.laneCurrent(lane.modelData.id)
                        onPicked: key => root.lanePick(lane.modelData.id, key)
                        onDismissed: root.pickingLane = ""
                    }
                }
            }
        }

        // recent: what you said, what was said back, what got typed
        Divider { width: parent.width; visible: Voice.recent.length > 0 }
        Repeater {
            model: Voice.recent.slice(-3).reverse()
            PopItem {
                id: said
                required property var modelData
                leading: PopText {
                    width: 48
                    role: "meta"
                    color: Voice.kindTone(said.modelData)
                    text: Voice.kindLabel(said.modelData)
                }
                title: modelData.text
                titleLines: 2
                tone: Theme.neutral
                trailing: Voice.clockOf(modelData.ts)
            }
        }

        // the controls: the two ways to dictate, then reading, then the switches
        Divider { width: parent.width }
        Row {
            spacing: Theme.gap
            PopAction { icon: "mic"; text: "Dictate"; onClicked: Voice.dictate(false) }
            PopAction { icon: "corner-down-left"; text: "Dictate and send"; onClicked: Voice.dictate(true) }
        }
        Row {
            visible: !Reader.active || !Voice.up
            spacing: Theme.gap
            PopAction {
                visible: !Reader.active
                icon: "audio-lines"; text: "Read selection"
                onClicked: Reader.read()
            }
            PopAction {
                visible: !Voice.up
                icon: "power"; text: "Start deskvoice"
                onClicked: Voice.start()
            }
        }
        PopSwitch {
            visible: Voice.up
            label: "Wake word"
            on: Voice.micOn
            onClicked: Voice.setMic(!on)
        }
        PopSwitch {
            visible: Voice.up
            label: "Claude speaks"
            on: !Voice.claudeQuiet
            onClicked: Voice.setClaudeQuiet(on)
        }
    }
}
