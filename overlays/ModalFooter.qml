import QtQuick
import ".."  // root module
import "Hints.js" as Hints

// The seam and 32 px band at the bottom of a modal. Left: what the modal is
// doing right now, if anything (`status`: "scanning…"), then its keys
// (`hints`, from Hints.js). Right: a count with its noun. The key is in the
// text color and what it does in the small-print gray.
Item {
    id: root
    property var hints: []
    property string status: ""
    property string count: ""

    width: parent.width
    height: 33

    Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }
    Rectangle {
        y: 1
        width: parent.width
        height: 32
        bottomLeftRadius: Theme.bandRadius
        bottomRightRadius: Theme.bandRadius
        color: Qt.alpha(Theme.overlay, 0.55)

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.gapLoose + 2
            PopText {
                visible: root.status !== ""
                role: "meta"
                color: Theme.accent
                text: root.status
            }
            Repeater {
                model: Hints.ordered(root.hints)
                Row {
                    required property var modelData
                    spacing: 5
                    PopText { role: "meta"; color: Theme.text; text: parent.modelData.keys }
                    PopText { role: "meta"; color: Theme.subdued; text: parent.modelData.does }
                }
            }
        }
        PopText {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            role: "meta"
            color: Theme.subdued
            text: root.count
        }
    }
}
