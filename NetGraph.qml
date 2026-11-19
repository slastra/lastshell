import QtQuick

// Throughput sparkline over Net.history: rx foam, tx iris. Peak-relative
// sqrt scale rather than the fixed one the base offers, so a quiet link
// still shows its shape.
Sparkline {
    id: canvas

    Connections { target: Net; function onHistoryChanged() { canvas.repaint() } }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ground(ctx)
        const h = Net.history
        if (h.length < 2) return
        const peak = Math.max(1e4, ...h.map(s => Math.max(s[0], s[1])))
        // through the base's trace, so it is filled and stroked like the others
        lo = 0; hi = 1
        for (const [ch, color] of [[0, Theme.ok], [1, Theme.agent]])
            trace(ctx, h.map(s => Math.pow(s[ch] / peak, 0.5)), color, height)
    }
}
