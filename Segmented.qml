import QtQuick

// One-of-n picker: equal segments, the current one selected (Eco's CPU
// profile, the reader's tidy mode, a graph's span). `options` is
// [{value, label}]; a click emits picked(value) and the owner decides what
// `current` becomes. Each segment is a PopAction, so a segment and a button
// are the same plate.
Row {
    id: root
    property var options: []
    property var current
    signal picked(var value)

    width: parent ? parent.width : 0
    spacing: Theme.gapTight + 2
    opacity: enabled ? 1 : 0.45

    Repeater {
        model: root.options
        PopAction {
            required property var modelData
            width: (root.width - root.spacing * (root.options.length - 1)) / root.options.length
            text: modelData.label
            tone: Theme.neutral
            selected: root.current === modelData.value
            onClicked: root.picked(modelData.value)
        }
    }
}
