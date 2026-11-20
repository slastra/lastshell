import QtQuick

// A level: a reading whose picture is a bar. Every bar in the shell is this
// one, the same height whether it only shows (cpu, a quota) or can be
// dragged (volume, brightness). A draggable one carries an end mark, and
// takes the pointer anywhere in its slot, which is taller than the bar.
//
//   tone   the value's color     fill   the bar's color
//   seek   the pointer's fraction along the bar, while pressed
//   step   one wheel notch (+1 / -1), only with `wheel` set: a bar that
//          took every scroll would stop the list it sits in
PopReading {
    id: root
    property real frac: 0
    property color fill: Theme.info
    property bool interactive: false
    property bool wheel: false
    property var ticks: []               // fractions that get a mark
    // a reading sweeps to its new value; a dragged bar keeps up with the hand
    property int sweep: interactive ? Theme.dragDuration : Theme.sweepDuration
    signal seek(real frac)
    signal step(int dir)

    Item {
        id: bar
        width: parent ? parent.width : 0
        height: Theme.barSlot
        readonly property real at: Math.max(0, Math.min(1, root.frac))

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Theme.barH
            color: Theme.track
            Rectangle {
                id: fill
                width: parent.width * bar.at
                height: parent.height
                color: root.fill
                Behavior on width { NumberAnimation { duration: root.sweep; easing.type: Easing.OutCubic } }
            }
        }
        Repeater {
            model: root.ticks
            Rectangle {
                required property real modelData
                x: Math.round(modelData * (bar.width - width))
                width: 2
                height: bar.height
                color: Theme.track
            }
        }
        Rectangle { // the end mark: this one can be dragged
            visible: root.interactive
            x: Math.max(0, Math.min(bar.width - width, fill.width - 1))
            width: 2
            height: bar.height
            color: Theme.text
        }
        MouseArea {
            anchors.fill: parent
            // gone, not just disabled, on a bar that only shows: a disabled
            // area still turns the pointer into a hand
            visible: root.interactive
            preventStealing: true        // a list under it must not take the drag
            cursorShape: Qt.PointingHandCursor
            function at(x) { root.seek(Math.max(0, Math.min(1, x / width))) }
            onPressed: mouse => at(mouse.x)
            onPositionChanged: mouse => { if (pressed) at(mouse.x) }
            onWheel: w => {
                if (!root.wheel) { w.accepted = false; return }
                root.step(w.angleDelta.y > 0 ? 1 : -1)
            }
        }
    }
}
