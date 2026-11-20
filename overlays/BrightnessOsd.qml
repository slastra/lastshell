import QtQuick
import ".."  // root module: Backlight

// The brightness pill, the volume pill's twin. Reacts to Backlight's
// userChanged (kernel uevents that auto brightness did not cause), so
// hardware keys, chip scrolls and brightnessctl all trigger it identically
// while auto's own gentle adjustments stay silent.
Osd {
    id: root
    Connections {
        target: Backlight
        function onUserChanged() { root.ping() }
    }
    arming: Backlight.present
    icon: "sun"
    frac: Backlight.level
    value: `${Math.round(Backlight.level * 100)}%`
}
