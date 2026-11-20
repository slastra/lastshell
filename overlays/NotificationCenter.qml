import Quickshell
import QtQuick
import ".."  // root module
import "Hints.js" as Hints

// Notification history (SUPER+N, replaces the broken rofi mako-history
// bind). Reads the popup stack's history model: everything not yet
// dismissed, newest first, capped at 50. Per-row dismiss, clear-all,
// Esc / click-outside to leave.
Overlay {
    id: root

    required property ListModel history
    cardWidth: 460
    contentPadding: 2

    Column {
        width: parent.width
        focus: true
        Keys.onEscapePressed: root.dismiss()

        ModalHeader {
            icon: "bell"; title: "Notifications"; showQuery: false

            PopAction { // clear all
                visible: root.history.count > 0
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                roomy: false
                icon: "trash-2"; text: "Clear"; tone: Theme.crit
                onClicked: {
                    for (let i = root.history.count - 1; i >= 0; i--)
                        root.history.get(i).notif.dismiss()
                }
            }
        }

        ListView { // body
            id: list
            width: parent.width
            height: Math.min(contentHeight, 560)
            clip: true
            interactive: contentHeight > height
            model: root.history
            spacing: 0

            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 150 }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic }
            }

            delegate: Item {
                id: row
                required property var notif
                required property string time
                width: list.width
                implicitHeight: rowCol.implicitHeight + 20

                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(Theme.overlay, 0.6)
                    opacity: rowHover.hovered ? 1 : 0
                    // opacity, not color: fading a fixed fill moves smoothly
                    // between rows where restarting color animations stuttered
                    Behavior on opacity { NumberAnimation { duration: Theme.animDuration } }
                }
                HoverHandler { id: rowHover }

                NotifBody {
                    id: rowCol
                    x: 18; y: 10
                    width: parent.width - 60
                    notif: row.notif
                    time: row.time
                    compact: true
                }

                PopAction { // per-row dismiss: fades rather than popping
                    opacity: rowHover.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animDuration } }
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    flat: true; icon: "x"
                    enabled: rowHover.hovered
                    onClicked: row.notif.dismiss()
                }

                Rectangle { // row divider
                    anchors.bottom: parent.bottom
                    width: parent.width; height: 1
                    color: Qt.alpha(Theme.overlay, 0.6)
                }
            }
        }

        Item { // empty state
            visible: root.history.count === 0
            width: parent.width; height: 110
            EmptyState { anchors.centerIn: parent; icon: "inbox"; text: "all clear" }
        }

        ModalFooter { hints: [Hints.esc()]; count: root.history.count === 1 ? "1 notification" : `${root.history.count} notifications` }
    }
}
