import Quickshell
import Quickshell.Services.Mpris
import QtQuick

// Now-playing chip (waybar mpris): one chip, one player at a time. Wheel
// cycles which player it shows when there are several (the text swaps
// with a slide from the bar edge, border and text in the accent for the
// beat) and skips tracks when there's one; click play-pauses. Which
// player shows is Media's call (follows the latest to start playing).
// Hover lists every registered player; clicking a row shows that one.
Chip {
    id: root
    edge: "bottom"
    clip: true
    active: swap.running

    readonly property var player: Media.player
    readonly property bool paused: player?.playbackState === MprisPlaybackState.Paused
    present: Media.players.length > 0

    onWheelUp: Media.cycle(1)
    onWheelDown: Media.cycle(-1)
    onClicked: player?.togglePlaying()

    function stateIcon(p) {
        return p.isPlaying ? "play"
            : p.playbackState === MprisPlaybackState.Paused ? "pause" : "square"
    }

    readonly property string liveText: {
        if (!player) return ""
        const dyn = Media.describe(player)
        return dyn.length > 40 ? dyn.slice(0, 39) + "…" : dyn
    }
    property string text: ""
    onLiveTextChanged: if (!swap.running) text = liveText
    onPlayerChanged: if (text !== "") swap.restart(); else text = liveText

    SequentialAnimation {
        id: swap
        readonly property int half: Theme.slideDuration / 2
        ParallelAnimation {
            NumberAnimation { target: slide; property: "y"; to: -root.height; duration: swap.half; easing.type: Easing.InCubic }
            NumberAnimation { target: content; property: "opacity"; to: 0; duration: swap.half; easing.type: Easing.InCubic }
        }
        ScriptAction { script: { root.text = root.liveText; slide.y = root.height } }
        ParallelAnimation {
            NumberAnimation { target: slide; property: "y"; to: 0; duration: swap.half; easing.type: Easing.OutCubic }
            NumberAnimation { target: content; property: "opacity"; to: 1; duration: swap.half; easing.type: Easing.OutCubic }
        }
        PauseAnimation { duration: Theme.slideDuration }
        // metadata usually trickles in right after a switch (title, then
        // artist); a change during the tail must not be dropped
        onRunningChanged: if (!running) root.text = root.liveText
    }

    Popout {
        owner: root
        sheetWidth: Theme.popM
        title: "Media"
        scroll: Media.players.length > 1 ? "next player" : ""

        Repeater {
            model: Media.players
            PopItem {
                id: row
                required property var modelData
                interactive: true
                // the one the bar follows, when there is a choice
                selected: Media.players.length > 1 && modelData === root.player
                leading: RingIcon {
                    diameter: 30
                    name: root.stateIcon(row.modelData)
                    color: row.modelData.isPlaying ? Theme.accent : Theme.neutral
                }
                title: modelData.trackTitle || modelData.identity || "Unknown"
                italic: !modelData.isPlaying
                subtitle: [modelData.trackTitle ? modelData.trackArtist : "",
                           modelData.identity].filter(x => x).join("  ·  ")
                onClicked: Media.pick(modelData)
            }
        }
    }

    ChipBody {
        id: content
        transform: Translate { id: slide }

        RingIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.player ? root.stateIcon(root.player) : "play"
            // the accent while something plays; paused or stopped it recedes
            color: root.player?.isPlaying ? Theme.accent : Qt.alpha(Theme.text, 0.7)
        }
        ValueText {
            font.italic: root.paused
            color: root.active ? Theme.accent : Theme.text
            text: root.text
            Behavior on width { NumberAnimation { duration: Theme.slideDuration; easing.type: Easing.OutCubic } }
        }
    }
}
