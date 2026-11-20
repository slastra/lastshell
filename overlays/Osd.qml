import Quickshell
import Quickshell.Wayland
import QtQuick
import ".."  // root module: Theme and friends

// A transient level pill, bottom-center above the bar: a glyph, the bar,
// the number. The volume and brightness pills are this one. `ping()` shows
// it for a moment. Never takes keyboard, never eats clicks.
PanelWindow {
    id: root

    property string icon
    property color tone: Theme.text     // the glyph's color
    property real frac: 0
    property color fill: Theme.info
    property string value: ""
    property bool shown: false
    property bool armed: false          // suppress the startup ghost while props populate
    property bool arming: true          // false holds the arming off (no such hardware)

    function ping() {
        if (!armed) return
        shown = true
        hideTimer.restart()
    }
    Timer { interval: 1000; running: root.arming; onTriggered: root.armed = true }
    Timer { id: hideTimer; interval: 1200; onTriggered: root.shown = false }

    visible: shown || pill.opacity > 0
    color: "transparent"
    anchors.bottom: true
    margins.bottom: Theme.barHeight + 14
    implicitWidth: pill.width
    implicitHeight: pill.height
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {} // click-through, always

    Card {
        id: pill
        width: 280; height: 44
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animDuration } }

        Row {
            anchors.centerIn: parent
            spacing: Theme.gapLoose
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.icon
                size: 17
                color: root.tone
            }
            PopLevel { // the bar alone: the number sits beside it
                anchors.verticalCenter: parent.verticalCenter
                width: 170
                frac: root.frac
                fill: root.fill
                sweep: Theme.dragDuration
            }
            PopText {
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                horizontalAlignment: Text.AlignRight
                text: root.value
            }
        }
    }
}
