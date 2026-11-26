import QtQuick
import ".."  // root module: Theme

// The caret for a real text field (TextInput, TextEdit): the same accent bar
// QueryInput draws, blinking while the field has focus.
Rectangle {
    property bool active: true
    width: 2
    color: Theme.accent
    visible: active
    SequentialAnimation on opacity {
        running: parent ? true : false
        loops: Animation.Infinite
        NumberAnimation { to: 0; duration: Theme.blinkDuration }
        NumberAnimation { to: 1; duration: Theme.blinkDuration }
    }
}
