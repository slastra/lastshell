import QtQuick

// The plate behind anything the pointer or the cursor can be on: a list
// row, a segment, a button. One look for each state, everywhere:
//   hovered    the overlay fill
//   selected   the selection fill and a hairline in the accent
//   raised     a button: it shows at rest, and hover lifts it a step
// It fades by opacity, never by color: a color run from transparent passes
// through a dark fringe on the way.
Rectangle {
    property bool hovered: false
    property bool selected: false
    property bool raised: false
    radius: Theme.innerRadius
    color: selected ? Theme.selFill : raised && hovered ? Theme.border : Theme.overlay
    border.width: Theme.hairline
    border.color: selected ? Theme.accent : Theme.clear(Theme.accent)
    opacity: selected || hovered || raised ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.animDuration } }
}
