import QtQuick

// A slice of a card's own rounded shape, in a tone: an edge rule or a
// progress line that follows the card's corners instead of poking past
// them. Position and size it like a plain rectangle inside the card.
Item {
    id: slice
    required property Item card
    property color tone
    clip: true
    Rectangle {
        x: -slice.x; y: -slice.y
        width: slice.card.width; height: slice.card.height
        radius: slice.card.radius
        color: slice.tone
    }
}
