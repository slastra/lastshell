import QtQuick
import ".."  // root module: Audio

// The volume pill. Reacts to Pipewire state itself, so chip scrolls,
// hardware keys, and wpctl all trigger it identically.
Osd {
    readonly property real vol: Audio.vol
    readonly property bool muted: Audio.muted
    onVolChanged: ping()
    onMutedChanged: ping()

    icon: muted ? "volume-x" : "volume-2"
    tone: muted ? Theme.crit : Theme.text
    frac: vol
    fill: muted ? Theme.crit : Theme.info
    value: `${Math.round(vol * 100)}%`
}
