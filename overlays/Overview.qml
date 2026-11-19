import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import ".."  // root module

// Workspace overview: every workspace as a miniature of its monitor, its
// windows drawn where they are. Click or Return goes to a workspace or a
// window; dragging a window onto another workspace sends it there.
// Hyprland has no such view of its own, and the plugins that add one are
// built against its internals and break with its updates; this only uses
// the window list and the window capture protocol.
//
// A window is drawn twice. First as a plate (icon and title), which costs
// nothing and is always there. Then its picture on top, once the compositor
// hands one over: live for a window on screen, the last frame it drew for
// one on a workspace that is not showing, since those are not asked to draw.
Overlay {
    id: root

    contentPadding: 2

    // ---- data
    // Where each window is: `hyprctl clients -j`, asked for on open and again
    // whenever a window opens, closes or changes workspace. The toplevel
    // objects carry no geometry of their own, and their lastIpcObject is a
    // snapshot that goes stale (see Workspaces.qml).
    property var clients: []
    onOpenChanged: {
        letGo()
        if (!open) { if (strayed) stay(); return }
        homeId = focusedId
        strayed = false
        clientsProc.running = true
        selId = focusedId
        selAddr = ""
        pointerAt = null
    }
    JsonProcess {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        onResult: clients => root.clients = clients.filter(c => c.mapped && c.workspace.id > 0)
    }
    Timer { id: refresh; interval: 120; onTriggered: clientsProc.running = true }
    Connections {
        target: Hyprland
        enabled: root.open
        function onRawEvent(event) {
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "fullscreen"].includes(event.name))
                refresh.restart()
        }
    }

    readonly property int focusedId: Hyprland.focusedWorkspace?.id ?? 1
    // the populated workspaces and the one you are on, as the bar shows them
    readonly property var spaces: [...Hyprland.workspaces.values]
        .filter(ws => ws.id > 0 && (ws.toplevels.values.length > 0 || ws.id === focusedId))
        .sort((a, b) => a.id - b.id)
    // the first workspace with nothing on it: where the rail at the end sends a window
    readonly property int freshId: {
        const taken = spaces.map(ws => ws.id)
        let id = 1
        while (taken.includes(id)) id++
        return id
    }
    // a workspace's windows, bottom to top: tiled under floating, and the
    // most recently focused last
    function windowsOn(id) {
        return clients.filter(c => c.workspace.id === id)
            .sort((a, b) => (a.floating - b.floating) || (b.focusHistoryID - a.focusHistoryID))
    }
    readonly property var byAddress: {
        const map = {}
        for (const c of clients) map[c.address] = c
        return map
    }
    // hyprctl says 0x55…, the toplevel object may not
    function bare(address) { return String(address).replace(/^0x/, "") }
    readonly property var toplevels: {
        const map = {}
        for (const t of Hyprland.toplevels.values) map[bare(t.address)] = t
        return map
    }

    // ---- selection: a workspace, and a window on it or "" for the workspace
    // itself. Kept by id and address, so it stays on the same thing when a
    // move reorders the grid.
    property int selId: 1
    property string selAddr: ""
    readonly property int selWs: Math.max(0, spaces.findIndex(ws => ws.id === selId))
    readonly property var selWindows: spaces[selWs] ? windowsOn(spaces[selWs].id) : []
    readonly property var selClient: selAddr === "" ? null : (selWindows.find(c => c.address === selAddr) ?? null)

    // The pointer moves the selection too, but only once it has moved: a
    // cell that opens under a resting pointer reports a position at once,
    // and would take the cursor off the workspace you are on.
    property var pointerAt: null
    function point(item, mouse, wsId, address) {
        const at = item.mapToItem(null, mouse.x, mouse.y)
        if (pointerAt === null) { pointerAt = at; return }
        if (Math.abs(at.x - pointerAt.x) < 2 && Math.abs(at.y - pointerAt.y) < 2) return
        pointerAt = Qt.point(-10, -10)   // moved: every position counts from here on
        selId = wsId
        selAddr = address
    }

    function step(by) {
        if (spaces.length === 0) return
        selId = spaces[(selWs + by + spaces.length) % spaces.length].id
        selAddr = ""
    }
    function cycle(by) {   // the workspace, then each window, front first
        const front = [...selWindows].reverse()   // the front window is drawn last
        const n = front.length
        if (n === 0) return
        const at = front.findIndex(c => c.address === selAddr)
        const next = (at + 1 + by + n + 1) % (n + 1) - 1
        selAddr = next < 0 ? "" : front[next].address
    }

    function go(wsId, address) {
        strayed = false
        later.wsId = wsId
        later.address = address ?? ""
        dismiss()
        later.restart()
    }
    function activate() {
        const ws = spaces[selWs]
        if (ws) go(ws.id, selClient?.address)
    }
    // The overlay holds the keyboard, and when it lets go Hyprland hands
    // focus back to the window that had it, undoing a dispatch made before
    // that. Let the release land first (as the launcher does).
    Timer {
        id: later
        property int wsId: 1
        property string address: ""
        interval: 80
        onTriggered: Hyprland.dispatch(address !== ""
            ? `hl.dsp.focus({ window = "address:${address}" })`
            : `hl.dsp.focus({ workspace = ${wsId} })`)
    }

    // ---- moving a window to another workspace
    // The view stays where it is (`follow = false`) and the overview stays
    // open, so several windows can be dealt out in one visit.
    function send(address, wsId) {
        const c = byAddress[address]
        if (!c || wsId < 1 || c.workspace.id === wsId) return
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${address}", workspace = ${wsId}, follow = false })`)
        if (c.focusHistoryID === 0 && c.workspace.id === homeId) strayed = true
        selId = wsId
        selAddr = address
        refresh.restart()
    }
    // The window that had focus before the overview opened gets it back on
    // close, wherever it is by then, and the view goes after it. If it was
    // sent away, closing returns to the workspace the overview opened on
    // (a dispatch made while the overlay holds the keyboard does not stick).
    property int homeId: 1
    property bool strayed: false
    function stay() {
        strayed = false
        later.wsId = homeId
        later.address = windowsOn(homeId).pop()?.address ?? ""
        later.restart()
    }
    function shove(by) {   // the selected window, by keyboard; past the last workspace is a new one
        if (!selClient) { jolt(); return }
        const to = selWs + by
        if (to < 0 || to > spaces.length || (to === spaces.length && Math.abs(by) !== 1)) { jolt(); return }
        send(selAddr, to === spaces.length ? freshId : spaces[to].id)
    }

    // A drag in progress: the window's miniature is carried under the
    // pointer as a copy (its cell clips the original), and the workspace
    // it is over lights up.
    property Item carried: null         // the window's miniature
    property string carriedAddr: ""
    property point carriedBy            // where on the miniature it was picked up
    property point carriedAt            // the pointer, in the overlay's coordinates
    readonly property int carriedFrom: byAddress[carriedAddr]?.workspace.id ?? -1
    readonly property int dropId: {     // the workspace a release would send it to, or -1
        if (!carried) return -1
        for (let i = 0; i < cells.count; i++) {
            const space = cells.itemAt(i)
            if (space?.contains(space.mapFromItem(null, carriedAt.x, carriedAt.y)))
                return space.wsId === carriedFrom ? -1 : space.wsId
        }
        return rail.contains(rail.mapFromItem(null, carriedAt.x, carriedAt.y)) ? freshId : -1
    }
    function carry(item, address, grab, mouse) {
        carriedAt = item.mapToItem(null, mouse.x, mouse.y)
        if (carried) return
        carriedBy = grab
        carriedAddr = address
        carried = item
        selId = carriedFrom
        selAddr = address
    }
    function drop() {
        const to = dropId, address = carriedAddr
        letGo()
        if (to > 0) send(address, to)
    }
    function letGo() { carried = null; carriedAddr = "" }

    // ---- layout: one row up to four workspaces, then two rows, then rows of four
    readonly property real screenW: screen?.width ?? 1920
    readonly property real screenH: screen?.height ?? 1080
    readonly property int count: Math.max(1, spaces.length)
    readonly property int cols: count <= 4 ? count : count <= 8 ? Math.ceil(count / 2) : 4
    readonly property int rows: Math.ceil(count / cols)
    readonly property int gap: 18
    readonly property int labelH: 28
    readonly property int railW: 56
    readonly property real cellW: Math.floor(Math.min(
        (screenW * 0.9 - gap * (cols + 2) - railW) / cols,
        ((screenH * 0.8 - 90) / rows - labelH - gap) * screenW / screenH,
        screenW * 0.44))
    readonly property real cellH: Math.round(cellW * screenH / screenW)
    cardWidth: cols * cellW + gap * (cols + 2) + railW + contentPadding * 2

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            const k = event.key
            const shift = event.modifiers & Qt.ShiftModifier
            const across = (k === Qt.Key_Right || k === Qt.Key_L) ? 1 : (k === Qt.Key_Left || k === Qt.Key_H) ? -1 : 0
            const down = root.rows < 2 ? 0 : (k === Qt.Key_Down || k === Qt.Key_J) ? 1 : (k === Qt.Key_Up || k === Qt.Key_K) ? -1 : 0
            if (k === Qt.Key_Escape) { if (root.carried) root.letGo(); else root.dismiss() }
            else if (root.carried) return   // mid-drag, the pointer has the floor
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.activate()
            else if (across || down) {
                const by = across + down * root.cols
                if (shift) root.shove(by); else root.step(by)
            }
            else if (k === Qt.Key_Tab) root.cycle(1)
            else if (k === Qt.Key_Backtab) root.cycle(-1)
            else if (k >= Qt.Key_1 && k <= Qt.Key_9) root.go(k - Qt.Key_0)
            else return
            event.accepted = true
        }

        ModalHeader { icon: "monitor"; title: "Overview"; showQuery: false; active: root.open }

        Row {
            x: root.gap
            topPadding: root.gap - 4
            bottomPadding: root.gap
            spacing: root.gap

            Grid {
                id: grid
                columns: root.cols
                spacing: root.gap

                Repeater {
                    id: cells
                    // ScriptModel diffs by identity: a workspace coming or
                    // going leaves the other cells, and their pictures, alone
                    model: ScriptModel { values: root.spaces }

                    Column {
                        id: space
                        required property var modelData     // HyprlandWorkspace
                        required property int index
                        readonly property int wsId: modelData.id
                        readonly property bool selected: root.selWs === index
                        readonly property bool target: root.dropId === wsId
                        readonly property var windows: root.windowsOn(wsId)
                        // logical size of the monitor this workspace is on
                        readonly property var mon: modelData.monitor
                        readonly property real monW: mon ? mon.width / mon.scale : root.screenW
                        readonly property real monH: mon ? mon.height / mon.scale : root.screenH
                        readonly property real k: Math.min(root.cellW / monW, root.cellH / monH)

                        Item { // the workspace's number, and how much is on it
                            width: root.cellW
                            height: root.labelH

                            PopText {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 2
                                size: 15; font.bold: true
                                text: space.wsId
                                color: space.wsId === root.focusedId ? Theme.accent : Theme.text
                            }
                            PopText {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                anchors.rightMargin: 2
                                size: 12
                                color: Theme.secondary
                                text: space.windows.length === 0 ? "empty"
                                    : space.windows.length === 1 ? "1 window" : `${space.windows.length} windows`
                            }
                        }

                        Rectangle { // the monitor, in miniature
                            width: root.cellW
                            height: root.cellH
                            radius: Theme.innerRadius
                            color: space.target ? Qt.tint(Theme.base, Qt.alpha(Theme.accent, 0.12)) : Theme.base
                            clip: true

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onPositionChanged: mouse => root.point(this, mouse, space.wsId, "")
                                onClicked: root.go(space.wsId)
                            }

                            Item { // the monitor's area, centered in the cell
                                anchors.centerIn: parent
                                width: space.monW * space.k
                                height: space.monH * space.k

                                Repeater {
                                    // by address, so a window that only moved keeps its picture
                                    model: ScriptModel { values: space.windows.map(c => c.address) }

                                    Rectangle {
                                        id: win
                                        required property string modelData      // a window's address
                                        readonly property var client: root.byAddress[modelData] ?? null   // from hyprctl
                                        readonly property var toplevel: root.toplevels[root.bare(modelData)] ?? null
                                        readonly property bool selected: space.selected && root.selAddr === modelData
                                        readonly property bool lifted: root.carriedAddr === modelData
                                        readonly property var entry: DesktopEntries.heuristicLookup(client?.class ?? "")

                                        x: Math.round(((client?.at[0] ?? 0) - (space.mon?.x ?? 0)) * space.k)
                                        y: Math.round(((client?.at[1] ?? 0) - (space.mon?.y ?? 0)) * space.k)
                                        width: Math.max(8, Math.round((client?.size[0] ?? 0) * space.k))
                                        height: Math.max(8, Math.round((client?.size[1] ?? 0) * space.k))
                                        color: Theme.surface
                                        opacity: lifted ? 0.3 : 1

                                        Column { // the plate: what the window is, when there is no picture of it
                                            anchors.centerIn: parent
                                            width: parent.width - 12
                                            spacing: 6
                                            visible: !shot.hasContent

                                            Image {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                readonly property int side: Math.max(12, Math.min(40, win.height - 30, win.width - 16))
                                                width: side; height: side
                                                sourceSize: Qt.size(80, 80)
                                                source: win.entry?.icon ? Quickshell.iconPath(win.entry.icon, "application-x-executable") : ""
                                                visible: source != ""
                                            }
                                            PopText {
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                                size: 11
                                                dim: 0.7
                                                visible: win.height > 70 && win.width > 90
                                                text: win.client?.title ?? ""
                                            }
                                        }

                                        ScreencopyView { // its picture
                                            id: shot
                                            anchors.fill: parent
                                            property bool armed: true
                                            captureSource: root.open && armed ? (win.toplevel?.wayland ?? null) : null
                                            live: true
                                            paintCursor: false
                                            visible: hasContent
                                        }
                                        // A capture does not survive its window changing size (a
                                        // move retiles both workspaces, and the resize is animated):
                                        // the picture goes and does not come back. Start it again
                                        // until one holds.
                                        Timer {
                                            interval: 250
                                            repeat: true
                                            running: root.open && win.toplevel !== null && !shot.hasContent
                                            onTriggered: { shot.armed = false; shot.armed = true }
                                        }

                                        Rectangle { // the frame, over the picture
                                            anchors.fill: parent
                                            color: "transparent"
                                            border.width: win.selected ? Theme.hairline + 1 : Theme.hairline
                                            border.color: win.selected ? Theme.accent : Theme.border
                                        }

                                        MouseArea { // click goes to the window; press and pull carries it
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            property point grab
                                            property bool pulled: false
                                            cursorShape: pulled ? Qt.ClosedHandCursor : Qt.ArrowCursor
                                            onPressed: mouse => { grab = Qt.point(mouse.x, mouse.y); pulled = false }
                                            onPositionChanged: mouse => {
                                                if (!pressed) { root.point(this, mouse, space.wsId, win.modelData); return }
                                                if (!pulled && Math.hypot(mouse.x - grab.x, mouse.y - grab.y) < 8) return
                                                // Esc lets go mid-drag: after that this press carries nothing
                                                if (pulled && root.carried !== win) return
                                                pulled = true
                                                root.carry(win, win.modelData, grab, mouse)
                                            }
                                            onReleased: {
                                                if (!pulled) { if (containsMouse) root.go(space.wsId, win.modelData) }
                                                else if (root.carried === win) root.drop()
                                                pulled = false
                                            }
                                            onCanceled: { pulled = false; root.letGo() }
                                        }
                                    }
                                }
                            }

                            Rectangle { // the cell's own frame: the cursor when the workspace is selected, lit under a drag
                                anchors.fill: parent
                                radius: parent.radius
                                color: "transparent"
                                border.width: space.target ? Theme.hairline + 1 : Theme.hairline
                                border.color: space.target ? Theme.accent
                                    : space.selected && root.selAddr === "" && !root.carried ? Qt.alpha(Theme.accent, 0.8) : Theme.border
                            }
                        }
                    }
                }
            }

            Item { // the rail: a workspace with nothing on it yet
                id: rail
                width: root.railW
                height: grid.height
                readonly property bool target: root.dropId === root.freshId

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: root.labelH
                    radius: Theme.innerRadius
                    color: rail.target ? Qt.tint(Theme.base, Qt.alpha(Theme.accent, 0.12)) : "transparent"
                    border.width: rail.target ? Theme.hairline + 1 : Theme.hairline
                    border.color: rail.target ? Theme.accent : Theme.border

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        opacity: rail.target || railArea.containsMouse ? 1 : 0.5
                        LucideIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: "plus"
                            color: rail.target ? Theme.accent : Theme.secondary
                        }
                        PopText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: 12
                            color: rail.target ? Theme.accent : Theme.secondary
                            text: root.freshId
                        }
                    }
                    MouseArea {
                        id: railArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.go(root.freshId)
                    }
                }
            }
        }

        ModalFooter {
            hint: "←→ workspace   tab window   ↵ go   1–9 jump   drag or shift ←→ move   esc close"
            count: root.clients.length === 1 ? "1 window" : `${root.clients.length} windows`
        }
    }

    // The stage: where the carried copy is drawn, above everything. Beside
    // the column, not in it: a positioner does not draw a child of no height.
    Item {
        id: stage
        z: 5
        ShaderEffectSource {
            visible: root.carried !== null
            sourceItem: root.carried
            width: root.carried?.width ?? 0
            height: root.carried?.height ?? 0
            readonly property point at: stage.mapFromItem(null, root.carriedAt.x, root.carriedAt.y)
            x: at.x - root.carriedBy.x
            y: at.y - root.carriedBy.y
            opacity: 0.9
        }
    }
}
