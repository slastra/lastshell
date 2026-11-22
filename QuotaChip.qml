import QtQuick

// Claude usage against the clock. A limit window is a budget spent over
// time, so the ring carries two things: the arc is how much is used, and a
// notch is how much of the window has gone by. An arc short of the notch
// is on pace; one past it is spending the window early, and turns warn.
//
// With several windows the bar shows the fullest one and marks which it
// is; with one (the weekly) it needs no marker. The hover card lists them all.
Chip {
    id: root
    edge: "bottom"
    present: Claude.quota.frames.length > 0

    // the clock pace is measured against, a minute at a time
    property double now: Date.now()
    Timer { interval: 60000; running: root.present; repeat: true; onTriggered: root.now = Date.now() }

    readonly property var spans: ({ "5h": 5 * 3600 })   // every other window is a week
    readonly property var names: ({ "5h": "5-hour", "wk": "Weekly",
                                    "opus": "Weekly · Opus", "sonnet": "Weekly · Sonnet" })

    // How far through its window a frame is, 0..1, or -1 without a reset time.
    function elapsed(f) {
        if (!f || !f.resets) return -1
        const span = (spans[f.id] ?? 7 * 86400) * 1000
        const end = typeof f.resets === "number" ? f.resets * 1000 : Date.parse(f.resets)
        return Math.max(0, Math.min(1, 1 - (end - now) / span))
    }
    // Used past the pace mark by more than a nudge: early-window noise
    // (a busy first hour) is not a verdict.
    function ahead(f) {
        const e = elapsed(f)
        return e >= 0 && (f.pct ?? 0) > e * 100 + 10
    }
    function tone(f, base) {
        return (f.pct ?? 0) >= 90 ? Theme.crit : ahead(f) ? Theme.warn : (base ?? Theme.calm)
    }
    function resetsIn(f) {
        const e = elapsed(f)
        if (e < 0 || e >= 1) return ""
        const s = (1 - e) * (spans[f.id] ?? 7 * 86400)
        if (s < 5400) return `resets in ${Math.round(s / 60)}m`
        if (s < 129600) return `resets in ${Math.round(s / 3600)}h`
        return `resets in ${Math.round(s / 86400)}d`
    }

    // the fullest window: the one that runs out first at this rate
    readonly property var shown: Claude.quota.frames.reduce(
        (a, f) => (f.pct ?? 0) > (a.pct ?? 0) ? f : a, Claude.quota.frames[0] ?? { id: "", pct: 0 })
    readonly property real pace: elapsed(shown)
    readonly property color accent: tone(shown)
    readonly property color arc: tone(shown, Theme.accent)

    // the value the arc draws, swept on every change
    property real drawnPct: shown.pct ?? 0
    Behavior on drawnPct { NumberAnimation { duration: Theme.sweepDuration; easing.type: Easing.OutCubic } }

    ChipBody {

        Canvas { // the ring
            id: ring
            Connections { target: Theme; function onSchemeChanged() { ring.requestPaint() } }
            Connections {
                target: root
                function onDrawnPctChanged() { ring.requestPaint() }
                function onPaceChanged() { ring.requestPaint() }
                function onArcChanged() { ring.requestPaint() }
            }
            anchors.verticalCenter: parent.verticalCenter
            width: 18; height: 18
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const c = width / 2, r = c - 2, top = -Math.PI / 2
                ctx.lineWidth = 3
                ctx.lineCap = "round"
                ctx.strokeStyle = Theme.track
                ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke()
                if (root.drawnPct > 0) {
                    ctx.strokeStyle = Qt.alpha(root.arc, Claude.quota.stale ? 0.5 : 1)
                    ctx.beginPath()
                    ctx.arc(c, c, r, top, top + 2 * Math.PI * Math.min(1, root.drawnPct / 100))
                    ctx.stroke()
                }
                if (root.pace >= 0) { // the notch: where an even pace would be
                    const a = top + 2 * Math.PI * root.pace
                    ctx.lineWidth = 2
                    ctx.lineCap = "butt"
                    ctx.strokeStyle = Theme.text
                    ctx.beginPath()
                    ctx.moveTo(c + (r - 3) * Math.cos(a), c + (r - 3) * Math.sin(a))
                    ctx.lineTo(c + (r + 2) * Math.cos(a), c + (r + 2) * Math.sin(a))
                    ctx.stroke()
                }
            }
        }

        ValueText {
            color: root.accent
            text: `${Theme.pad(Math.round(root.shown.pct ?? 0), 3)}%`
        }

        // which window, only when there is more than one to tell apart
        LucideIcon {
            visible: Claude.quota.frames.length > 1
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: 14
            color: root.accent
            name: root.shown.id === "5h" ? "hourglass" : "calendar-days"
        }
        PopText {
            visible: Claude.quota.frames.length > 1 && root.shown.id !== "5h" && root.shown.id !== "wk"
            anchors.verticalCenter: parent.verticalCenter
            size: 12
            color: Theme.neutral
            text: root.shown.id
        }
    }

    Popout {
        owner: root
        sheetWidth: Theme.popM
        title: "Claude usage"
        status: Claude.quota.stale ? "Stale"
              : (root.shown.pct ?? 0) >= 90 ? "Nearly out"
              : Claude.quota.frames.some(f => root.ahead(f)) ? "Ahead of pace" : ""
        tone: Claude.quota.stale ? Theme.neutral
            : (root.shown.pct ?? 0) >= 90 ? Theme.crit : Theme.warn

        Repeater {
            model: Claude.quota.frames
            PopLevel {
                required property var modelData
                readonly property real at: root.elapsed(modelData)
                name: root.names[modelData.id] ?? modelData.id
                value: `${modelData.pct.toFixed(0)}%`
                tone: root.tone(modelData)
                fill: root.tone(modelData, Theme.accent)
                frac: modelData.pct / 100
                ticks: at >= 0 ? [at] : []
                caption: [root.resetsIn(modelData), at >= 0 ? `even pace ${Math.round(at * 100)}%` : ""]
                         .filter(s => s).join(" · ")
            }
        }
    }
}
