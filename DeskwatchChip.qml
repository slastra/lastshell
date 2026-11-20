import Quickshell
import QtQuick

// deskwatch chip: the desk's health at a glance. A quiet activity trace
// while everything is fine; a shield with a count when something needs
// you. Hover lists what is bad with the exact fix, plus the last verdicts
// the triager returned. Click opens the daemon's status in a terminal.
Chip {
    id: root
    edge: "top"
    present: Deskwatch.loaded

    readonly property bool bad: Deskwatch.bad.length > 0

    function levelTone(lvl) {
        switch (lvl) {
        case "crit": case "high": return Theme.crit
        case "watch": return Theme.warn
        case "low": return Theme.calm
        default: return Theme.text
        }
    }

    // The header's word for the worst level. "watch" is avoided: it is the
    // daemon's self-check key prefix and its LLM verdict word, and a third
    // meaning in the same card was one too many.
    function levelLabel(lvl) {
        switch (lvl) {
        case "crit": return "Critical"
        case "high": return "High"
        case "watch": return "Attention"
        default: return "Low"
        }
    }

    // One glyph per level so the rows read at a glance: siren for crit,
    // octagon for high, eye for watch (the daemon's "default": look, don't
    // jump), info for low.
    function levelIcon(lvl) {
        switch (lvl) {
        case "crit": return "siren"
        case "high": return "alert-octagon"
        case "watch": return "eye"
        default: return "info"
        }
    }

    readonly property color tone:
        Deskwatch.stale || !Deskwatch.tailUp ? Qt.alpha(Theme.text, 0.45)
        : bad ? levelTone(Deskwatch.level)
        : Theme.calm

    onClicked: Apps.launch(
        ["kitty", "--hold", "-e", Quickshell.env("HOME") + "/go/bin/deskwatch", "status"], "deskwatch-status")

    ChipBody {

        Badge { // attention count, only when crit/high is live
            visible: Deskwatch.attention > 0
            anchors.verticalCenter: parent.verticalCenter
            tone: Theme.crit
            text: String(Deskwatch.attention)
        }

        LucideIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: Deskwatch.stale || !Deskwatch.tailUp ? "radar"
                : root.bad ? "shield-alert" : "activity"
            color: root.tone
        }
    }

    Popout {
        owner: root
        sheetWidth: Theme.popL
        title: "Deskwatch"
        status: Deskwatch.stale ? "Stale"
            : !Deskwatch.tailUp ? "Gateway tail down"
            : root.bad ? root.levelLabel(Deskwatch.level) : "All clear"
        tone: root.tone
        click: "full status"

        Repeater {
            model: Deskwatch.bad
            PopItem {
                id: flag
                required property var modelData
                icon: root.levelIcon(modelData.level)
                iconTone: root.levelTone(modelData.level)
                tone: root.levelTone(modelData.level)
                title: modelData.key
                subtitle: modelData.detail
                subtitleLines: 0
                PopText { // the command that would fix it
                    visible: (flag.modelData.fix ?? "") !== ""
                    height: visible ? implicitHeight : 0
                    width: parent.width
                    role: "meta"
                    color: Theme.ok
                    wrapMode: Text.WrapAnywhere
                    text: `$ ${flag.modelData.fix}`
                }
            }
        }

        Divider { width: parent.width; visible: Deskwatch.verdicts.length > 0 && Deskwatch.bad.length > 0 }

        Repeater {
            model: Deskwatch.verdicts.slice(0, 3)
            // Verdicts use the same glyph language as the flags:
            // escalate is a siren, watch an eye, benign a check.
            PopItem {
                required property var modelData
                readonly property color vtone:
                    modelData.verdict === "benign" ? Theme.text
                  : modelData.verdict === "watch" ? Theme.warn : Theme.crit
                icon: modelData.verdict === "benign" ? "check"
                    : modelData.verdict === "watch" ? "eye" : "siren"
                iconTone: vtone
                tone: vtone
                title: modelData.gkey.split("|").slice(0, 2).join(" ")
                titleElide: Text.ElideMiddle
                subtitle: modelData.reason
                subtitleLines: 2
            }
        }
    }
}
