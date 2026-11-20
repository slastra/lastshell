import QtQuick

// Panel backlight chip, the laptop's counterpart to HdrChip. Wheel steps
// 5% of perceived brightness (Backlight.level), popout drags the full range, click toggles auto brightness (foam
// while it follows the light sensor). Absent wherever there is no backlight.
StatChip {
    id: root
    edge: "top"
    present: Backlight.present

    readonly property real b: Backlight.level
    value: `${Theme.pad(Math.round(b * 100), 3)}%`
    icon: "sun"
    tone: Backlight.autoActive ? Theme.ok : Theme.text

    onClicked: Backlight.toggleAuto()

    onWheelUp: Backlight.nudge(Backlight.step)
    onWheelDown: Backlight.nudge(-Backlight.step)

    Popout {
        owner: root
        title: "Brightness"
        click: Backlight.hasSensor ? (Backlight.auto ? "manual" : "auto") : ""
        scroll: `±${Math.round(Backlight.step * 100)}%`

        PopLevel {
            // the name is the mode, and in auto what the sensor reads; adjusting
            // in auto sets the offset the caption shows
            name: !Backlight.hasSensor ? "Backlight"
                : Backlight.auto ? `Auto  ·  ${Math.round(Math.max(0, Backlight.lux))} lux` : "Manual"
            value: `${Math.round(root.b * 100)}%`
            caption: Backlight.hasSensor && Backlight.auto
                ? `offset ${Backlight.offset >= 0 ? "+" : ""}${Math.round(Backlight.offset * 100)}%` : ""
            frac: root.b
            interactive: true
            onSeek: f => Backlight.setLevel(f)
        }
    }
}
