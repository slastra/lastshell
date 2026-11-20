import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import ".."  // root module
import "Hints.js" as Hints

// Eco mode control (laptop). eco.sh stays the engine — it saves and
// restores the prior profile, Bluetooth and keyboard light — so this only
// reads state and calls it. Space toggles eco; 1–3 or ←/→ set the CPU
// profile directly. State is polled while open: every source (ppd, rfkill,
// sysfs, systemd, hyprctl) would need its own watcher otherwise.
Overlay {
    id: root

    cardWidth: 460
    contentPadding: 2

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/eco.sh"
    readonly property var profiles: [
        ["power-saver", "saver"], ["balanced", "balanced"], ["performance", "performance"]
    ]

    property var st: ({})
    // eco itself is services/Eco.qml's (eco.sh's state file); the poll
    // below is only for what eco touches
    readonly property bool eco: Eco.active
    property bool scriptFound: true
    property bool busy: false

    readonly property var dev: UPower.displayDevice
    readonly property bool onBattery: dev?.state === UPowerDeviceState.Discharging

    onOpenChanged: if (open) poll.running = true

    function toggleEco() {
        if (busy) return
        busy = true
        run.command = ["bash", script, eco ? "off" : "on"]
        run.running = true
    }
    function setProfile(p) {
        if (busy || p === st.profile) return
        busy = true
        run.command = ["powerprofilesctl", "set", p]
        run.running = true
    }
    function stepProfile(d) {
        const i = profiles.findIndex(p => p[0] === st.profile)
        const j = Math.max(0, Math.min(profiles.length - 1, (i < 0 ? 1 : i) + d))
        setProfile(profiles[j][0])
    }

    Process {
        id: poll
        command: ["bash", "-c", `
            [ -x '${root.script}' ] && echo found=1 || echo found=0
            echo "profile=$(powerprofilesctl get 2>/dev/null)"
            rfkill list bluetooth 2>/dev/null | grep -q 'Soft blocked: yes' && echo bt=off || echo bt=on
            echo "kbd=$(cat /sys/class/leds/platform::kbd_backlight/brightness 2>/dev/null || echo 0)"
            echo "glaze=$(systemctl --user is-active hyprglaze.service 2>/dev/null)"
            echo "hz=$(hyprctl monitors -j 2>/dev/null | jq -r '.[0].refreshRate | round')"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = {}
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=")
                    if (i > 0) s[line.slice(0, i)] = line.slice(i + 1)
                }
                root.st = s
                root.scriptFound = s.found !== "0"
            }
        }
    }
    Process {
        id: run
        onExited: { root.busy = false; poll.running = true }
    }
    Timer {
        interval: 2000; repeat: true
        running: root.open && !root.busy
        onTriggered: poll.running = true
    }

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            const k = event.key
            if (k === Qt.Key_Escape) root.dismiss()
            else if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_E) root.toggleEco()
            else if (k === Qt.Key_Left || k === Qt.Key_H) root.stepProfile(-1)
            else if (k === Qt.Key_Right || k === Qt.Key_L) root.stepProfile(1)
            else if (k >= Qt.Key_1 && k <= Qt.Key_3) root.setProfile(root.profiles[k - Qt.Key_1][0])
            else return
            event.accepted = true
        }

        ModalHeader { icon: "leaf"; title: "Eco mode"; showQuery: false }

        Column {
            x: 18
            width: parent.width - 36
            topPadding: 16
            bottomPadding: 16
            spacing: Theme.gapLoose

            // the master switch: the whole row is the hit target
            PopSwitch {
                label: root.scriptFound ? "Power saver" : "eco.sh not found"
                subtitle: root.eco ? "60 Hz, no effects, Bluetooth off"
                                   : "Maximum battery life; everything comes back on exit"
                on: root.eco
                enabled: root.scriptFound && !root.busy
                onClicked: root.toggleEco()
            }

            Divider { width: parent.width }

            // CPU profile: independent of eco (eco just picks saver)
            PopReading {
                name: "CPU profile"
                Segmented {
                    options: root.profiles.map((p, i) => ({ value: p[0], label: `${i + 1}  ${p[1]}` }))
                    current: root.st.profile
                    onPicked: v => root.setProfile(v)
                }
            }

            Divider { width: parent.width }

            // what eco touches, as it stands right now
            Grid {
                id: stats
                columns: 2
                columnSpacing: Theme.gapWide
                rowSpacing: Theme.gap
                width: parent.width
                readonly property real cell: (width - columnSpacing) / 2

                KeyValueRow { width: stats.cell; key: "Refresh"; value: root.st.hz ? `${root.st.hz} Hz` : "–" }
                KeyValueRow {
                    width: stats.cell; key: "Draw"
                    value: root.onBattery && root.dev.changeRate > 0 ? `${root.dev.changeRate.toFixed(1)} W` : "on AC"
                    tone: root.onBattery ? Theme.level(root.dev.changeRate, 8, 12) : Theme.textMuted
                }
                KeyValueRow {
                    width: stats.cell; key: "Bluetooth"
                    value: root.st.bt ?? "–"
                    tone: root.st.bt === "on" ? Theme.text : Theme.textMuted
                }
                KeyValueRow {
                    width: stats.cell; key: "Keyboard light"
                    value: root.st.kbd > 0 ? `level ${root.st.kbd}` : "off"
                    tone: root.st.kbd > 0 ? Theme.text : Theme.textMuted
                }
                KeyValueRow {
                    width: stats.cell; key: "Hyprglaze"
                    value: root.st.glaze === "active" ? "running" : "stopped"
                    tone: root.st.glaze === "active" ? Theme.text : Theme.textMuted
                }
                KeyValueRow {
                    width: stats.cell; key: "Battery"
                    value: `${Math.round((root.dev?.percentage ?? 0) * 100)}%`
                    tone: Theme.level(100 - (root.dev?.percentage ?? 0) * 100, 80, 90)
                }
            }
        }

        ModalFooter {
            hints: [Hints.key("space", "toggle"), Hints.adjust("profile", Hints.digits(1, 3)), Hints.esc()]
            status: root.busy ? "applying…" : ""
        }
    }
}
