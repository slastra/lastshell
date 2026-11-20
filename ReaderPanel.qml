import QtQuick

// The reader's player (Super+T reads; services/Reader.qml): the passage being
// read, progress, transport, speed and tidy. It sits in the Voice popout;
// `live` gates the progress sweep to when it is on screen. The reader's
// voice is picked on its lane above, with the other two.
Column {
    id: root
    property bool live: true
    readonly property var s: Reader.state

    width: parent ? parent.width : 0
    spacing: Theme.gap

    PopText { // the passage being read
        width: parent.width
        wrapMode: Text.Wrap
        maximumLineCount: 8
        elide: Text.ElideRight
        color: Reader.starting ? Theme.neutral : Theme.text
        text: root.s.passage || "Preparing…"
    }
    PopLevel {
        name: Reader.clock(root.s.elapsed)
        value: (root.s.settled ? "of " : "of ~") + Reader.clock(root.s.total)
        tone: Theme.neutral
        frac: root.live ? Reader.progress : 0
        sweep: Theme.dragDuration
    }
    Row { // transport
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.gapWide
        PopAction { flat: true; icon: "skip-back"; onClicked: Reader.prev() }
        PopAction { flat: true; icon: Reader.playing ? "pause" : "play"; tone: Theme.accent; onClicked: Reader.toggle() }
        PopAction { flat: true; icon: "skip-forward"; onClicked: Reader.next() }
        PopAction { flat: true; icon: "square"; onClicked: Reader.stop() }
    }
    // speed: 0.5x .. 3x in 0.05 steps; marks at 1, 1.5, 2, 2.5; the wheel
    // nudges a step
    PopLevel {
        name: "Speed"
        value: `${Reader.speed.toFixed(2)}×`
        frac: (Reader.speed - 0.5) / 2.5
        ticks: [1, 1.5, 2, 2.5].map(v => (v - 0.5) / 2.5)
        interactive: true
        wheel: true
        onSeek: f => Reader.setSpeed(0.5 + f * 2.5)
        onStep: d => Reader.nudgeSpeed(d)
    }
    PopReading { // tidy: rewrite terminal-looking text for speech first
        name: "Tidy"
        caption: Reader.config.tidy_available ? "rewrites terminal output for speech" : "no OpenRouter key"
        Segmented {
            enabled: Reader.config.tidy_available === true
            options: Reader.tidyModes.map(m => ({ value: m, label: m.charAt(0).toUpperCase() + m.slice(1).toLowerCase() }))
            current: Reader.config.tidy
            onPicked: v => Reader.setTidy(v)
        }
    }
}
