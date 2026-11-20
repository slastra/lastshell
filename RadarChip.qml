import Quickshell
import QtQuick

// Storm radar chip. Absent on quiet days; foam radar while storms are
// around but none is aimed at home; gold lightning under a watch or a
// storm tracking toward home; love tornado, pulsing, under a tornado
// warning or an urgent track. The badge counts down to the nearest
// threat. Hover summarises, click opens RadarView (SUPER+Shift+R).
Chip {
    id: root
    edge: "top"
    present: Radar.active

    readonly property color tone:
        Radar.level === "urgent" ? Theme.crit
        : Radar.level === "watch" ? Theme.warn
        : Theme.calm

    function tierTone(t) { return t === "urgent" ? Theme.crit : t === "high" ? Theme.warn : Theme.calm }

    onClicked: Quickshell.execDetached(["qs", "-c", "lastshell", "ipc", "call", "overlays", "toggleRadar"])

    ChipBody {
        Badge {
            visible: Radar.nearest !== null && Radar.nearest.eta_min >= 0
            anchors.verticalCenter: parent.verticalCenter
            tone: root.tone
            text: Radar.nearest ? `${Math.round(Radar.nearest.eta_min)}m` : ""
        }

        LucideIcon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            name: Radar.level === "urgent" ? "tornado"
                : Radar.level === "watch" ? "cloud-lightning" : "radar"
            color: root.tone

            // same pulse as the REC chip
            SequentialAnimation on opacity {
                running: Radar.level === "urgent"
                loops: Animation.Infinite
                NumberAnimation { to: 0.45; duration: Theme.blinkDuration }
                NumberAnimation { to: 1.0; duration: Theme.blinkDuration }
                onRunningChanged: if (!running) glyph.opacity = 1
            }
        }
    }

    Popout {
        id: pop
        owner: root
        sheetWidth: Theme.popL
        title: "Storms"
        status: Radar.tornadoWarning ? "Tornado warning"
            : Radar.severeWarning ? "Severe t-storm warning"
            : Radar.watch ? "Watch in effect"
            : Radar.threats.length > 0 ? "Headed this way" : "Nearby"
        tone: root.tone
        click: "open the map"

        ThreatRibbon { width: parent.width; compact: true }

        Repeater { // watches at home; the ribbon already carries a warning
            model: Radar.homeAlerts.filter(a => /Watch/.test(a.event))
            PopItem {
                required property var modelData
                icon: "eye"
                iconTone: /Tornado/.test(modelData.event) ? Theme.crit : Theme.warn
                title: modelData.event
                trailing: modelData.ends ? `until ${Radar.clock(modelData.ends)}` : ""
            }
        }

        Repeater { // other storms worth a row; the ribbon has the nearest
            model: Radar.notable.filter(s => s.id !== Radar.nearest?.id).slice(0, 3)
            PopItem {
                id: storm
                required property var modelData
                title: Radar.probs(modelData)
                subtitle: Radar.where(modelData)
                subtitleLines: 0
                trailing: modelData.tier !== "" ? Radar.tierLabel(modelData.tier) : ""
                trailingTone: root.tierTone(modelData.tier)
                trailingItem: TorSpark {
                    live: pop.showing
                    values: storm.modelData.tor_hist
                    tone: root.tierTone(storm.modelData.tier)
                }
            }
        }

        StormMap {}
    }
}
