import QtQuick

// A setting: its name on the left, a drawn switch on the right. The whole
// row is the hit target. It is a PopItem with a switch trailing, so it
// lines up, hovers and sizes like every other row.
// `word` is for a fact the switch does not already state ("30 min", "12 m
// left"), never for the switch's own state said again.
PopItem {
    id: row
    property bool on: false
    property string label
    property string word

    title: label
    trailing: word
    trailingTone: on ? Theme.accent : Theme.neutral
    interactive: true
    opacity: enabled ? 1 : 0.4

    trailingItem: Rectangle { // track and knob, in the accent when on
        width: 30; height: 16
        color: row.on ? Theme.selFill : Theme.clear(Theme.text)
        border.width: Theme.hairline
        border.color: row.on ? Theme.accent : Theme.border
        Behavior on color { ColorAnimation { duration: Theme.animDuration } }
        Behavior on border.color { ColorAnimation { duration: Theme.animDuration } }
        Rectangle {
            width: 10; height: 10
            y: 3
            x: row.on ? parent.width - width - 3 : 3
            color: row.on ? Theme.accent : Theme.textMuted
            Behavior on x { NumberAnimation { duration: Theme.animDuration; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.animDuration } }
        }
    }
}
