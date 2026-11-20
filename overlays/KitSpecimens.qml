import QtQuick
import ".."  // root module

// The kit on its own: every shared part once, in each of its states, on
// cards the width of a small popout. This is where a part is looked at and
// where its drag, click and wheel are tried: nothing here is wired to the
// machine, unlike the popouts below it, whose sliders and switches act.
Flow {
    id: root
    spacing: 20

    // what the specimens hold
    property real level: 0.5
    property real speed: 0.4
    property bool lamp: true
    property bool quiet: false
    property string span: "12"
    property string picked: "b"

    component Specimen: Column {
        id: spec
        property string label
        default property alias content: sheet.data
        spacing: 6
        PopText { role: "note"; color: Theme.subdued; text: spec.label }
        Card {
            implicitWidth: Theme.popS + 2 * Theme.popPad
            implicitHeight: sheet.height + 2 * Theme.popPad
            Column {
                id: sheet
                x: Theme.popPad; y: Theme.popPad
                width: Theme.popS
                spacing: Theme.gap
            }
        }
    }

    Specimen {
        label: "PopLevel"
        PopLevel { name: "Weekly"; value: "38%"; frac: 0.38; caption: "resets in 3d" }
        PopLevel { name: "600 of 915 GiB on /"; value: "92%"; tone: Theme.crit; fill: Theme.crit; frac: 0.92 }
        PopLevel {
            name: "Draggable"; value: `${Math.round(root.level * 100)}%`
            frac: root.level; interactive: true
            onSeek: f => root.level = f
        }
        PopLevel {
            name: "Ticks and wheel"; value: `${(0.5 + root.speed * 1.5).toFixed(2)}×`
            frac: root.speed; interactive: true; wheel: true
            ticks: [0, 0.25, 0.5, 0.75, 1]
            onSeek: f => root.speed = f
            onStep: d => root.speed = Math.max(0, Math.min(1, root.speed + d * 0.05))
        }
    }

    Specimen {
        label: "KeyValueRow  ·  PopReading"
        KeyValueRow { key: "Interface"; value: "enp3s0" }
        KeyValueRow { key: "Down"; value: "3 kB/s"; tone: Theme.ok }
        KeyValueRow { key: "A key far too long for its side of the row"; value: "and a long value too" }
        PopReading {
            name: "CPU package"; value: "52°C"; caption: "last 5 min  ·  48° to 55°"
            TempGraph { width: parent.width; height: Theme.graphH; live: true }
        }
        PopReading {
            name: "Span"
            Segmented {
                options: [{ value: "3", label: "3 h" }, { value: "12", label: "12 h" }, { value: "24", label: "24 h" }]
                current: root.span
                onPicked: v => root.span = v
            }
        }
    }

    Specimen {
        label: "PopItem"
        PopItem { icon: "info"; title: "Plain facts"; subtitle: "Not interactive: no hover, as tall as its text, and the subtitle wraps to two lines."; subtitleLines: 2 }
        PopItem { icon: "check"; title: "With something trailing"; trailing: "20:46" }
        PopItem {
            interactive: true
            title: "Interactive"; subtitle: "hover and click"
            leading: RingIcon { name: "play"; diameter: 30; color: Theme.neutral }
            onClicked: root.picked = "a"; selected: root.picked === "a"
        }
        PopItem {
            interactive: true
            icon: "audio-lines"; title: "Selected by a click"; trailing: "now"
            onClicked: root.picked = "b"; selected: root.picked === "b"
        }
        PopItem {
            icon: "siren"; iconTone: Theme.crit; tone: Theme.crit
            title: "With a detail under it"
            subtitle: "The detail hangs under the text."
            PopText { width: parent.width; role: "meta"; color: Theme.ok; wrapMode: Text.WrapAnywhere; text: "$ systemctl --user restart deskvoice" }
        }
    }

    Specimen {
        label: "PopSwitch  ·  PopAction  ·  Segmented"
        PopSwitch { label: "Light follows"; on: root.lamp; onClicked: root.lamp = !root.lamp }
        PopSwitch { label: "Keep awake"; word: "30 min"; on: root.quiet; onClicked: root.quiet = !root.quiet }
        PopSwitch { label: "Disabled"; on: false; enabled: false }
        Divider { width: parent.width }
        Row {
            spacing: Theme.gap
            PopAction { icon: "mic"; text: "Dictate"; hint: "super x" }
            PopAction { icon: "trash-2"; text: "Clear"; tone: Theme.crit }
        }
        Row {
            spacing: Theme.gapLoose
            PopAction { flat: true; icon: "chevron-left" }
            PopAction { flat: true; icon: "chevron-right" }
            PopAction { flat: true; text: "Flat word" }
            PopAction { flat: true; icon: "x"; enabled: false }
        }
        Segmented {
            options: [{ value: "1", label: "Saver" }, { value: "2", label: "Balanced" }, { value: "3", label: "Full" }]
            current: "2"
        }
    }
}
