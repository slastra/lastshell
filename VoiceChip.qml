import QtQuick

// The desk's voice, in one chip (services/Voice.qml for deskvoice,
// services/Reader.qml for the narrator). It replaces the reader chip.
//
// One mouth, many voices: the chip's border lights in the colour of whoever
// has the floor, and the mark beside it steps while they talk. deskdoc is
// rose, Claude iris, the reader foam, the open mic gold, dictation love.
// Idle it is just the mark, muted; with the wake word off, a struck mic.
//
// Click: stop deskdoc or Claude mid-sentence, else play-pause the reader.
// Right-click: the wake word on or off. Wheel: skip passages while reading.
// The popout holds the rest: what's being said or heard right now, the three
// voices, the reader's player, dictation, recent exchanges, the switches.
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
    Popout {
        id: pop
        owner: root
        onShowingChanged: if (!showing) root.pickingLane = ""

        sheetWidth: Theme.popL
        title: "Voice"
        // only what is out of the ordinary; the switches below say the rest
        status: !Voice.up ? "Not running" : Voice.readerHeld ? "Reader held" : Voice.ducking ? "Ducking" : ""
        tone: !Voice.up ? Theme.crit : Theme.neutral
        click: root.talking ? "stop speech" : Reader.active ? "pause the reader" : ""
        rightClick: "wake word"
        scroll: Reader.active ? "reader passage" : ""

        VoiceNow { who: root.who; markMode: root.markMode; active: root.active; tone: root.tone }

        // the three voices, each in its color; a click opens its voice list
        SectionLabel { text: "voices" }
        Repeater {
            model: [
                { id: "deskdoc", name: "Deskdoc", voice: Voice.voices.assistant ?? "af_nicole" },
                { id: "claude", name: "Claude", voice: Voice.voices.cue ?? "ff_siwis" },
                { id: "reader", name: "Reader", voice: (Reader.config.voice || "kokoro-bm_george").replace(/^kokoro-/, "") },
            ]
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
                icon: on ? "circle-dot" : "circle"
                iconTone: Voice.tone(modelData.id)
                tone: on ? Voice.tone(modelData.id) : Theme.text
                title: modelData.name
                subtitle: waiting > 0 ? `${waiting} waiting` : ""
                trailing: modelData.voice
                onClicked: root.pickingLane = picking ? "" : modelData.id
                Loader {
                    active: lane.picking
                    width: parent.width
                    height: active && item ? item.height : 0
                    sourceComponent: VoicePicker {
                        voices: root.laneVoices(lane.modelData.id)
                        current: root.laneCurrent(lane.modelData.id)
                        onPicked: key => root.lanePick(lane.modelData.id, key)
                    }
                }
            }
        }

        // the reader's player while reading; a way to start one otherwise
        SectionLabel { text: "reader" }
        Loader {
            active: Reader.active
            visible: active
            width: parent.width
            sourceComponent: ReaderPanel { live: pop.showing }
        }
        PopAction {
            visible: !Reader.active
            icon: "audio-lines"; text: "Read selection"; hint: "super t"
            onClicked: Reader.read()
        }

        SectionLabel { text: "dictation" }
        PopReading {
            caption: "or say “ok computer, dictate …”; end with “enter” to send"
            Row {
                spacing: Theme.gap
                PopAction { icon: "mic"; text: "Dictate"; hint: "super x"; onClicked: Voice.dictate(false) }
                PopAction { icon: "corner-down-left"; text: "Dictate and send"; hint: "⇧ super x"; onClicked: Voice.dictate(true) }
            }
        }

        // recent: what you said, what was said back, what got typed
        SectionLabel { text: "recent"; visible: Voice.recent.length > 0 }
        Repeater {
            model: Voice.recent.slice(-5).reverse()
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

        Divider { width: parent.width }

        PopSwitch {
            label: "Wake word"
            on: Voice.micOn
            enabled: Voice.up
            onClicked: Voice.setMic(!on)
        }
        PopSwitch {
            label: "Claude speaks"
            on: !Voice.claudeQuiet
            onClicked: Voice.setClaudeQuiet(on)
        }
    }
}
