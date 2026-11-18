import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import ".."  // root module

// Workspace overview: every workspace as a miniature of its monitor, its
// windows drawn where they are. Click or Return goes to a workspace or a
// window. Hyprland has no such view of its own, and the plugins that add
// one are built against its internals and break with its updates; this
// only uses the window list and the window capture protocol.
//
// A window is drawn twice. First as a plate (icon and title), which costs
// nothing and is always there. Then its picture on top, once the compositor
// hands one over: live for a window on screen, the last frame it drew for
// one on a workspace that is not showing, since those are not asked to draw.
Overlay {
    id: root

    contentPadding: 2

    // ---- data
    // Where each window is: `hyprctl clients -j`, asked for on open. The
    // toplevel objects carry no geometry of their own, and their
    // lastIpcObject is a snapshot that goes stale (see Workspaces.qml).
    property var clients: []
    onOpenChanged: {
        if (!open) return
        clientsProc.running = true
        selWs = Math.max(0, spaces.findIndex(ws => ws.id === focusedId))
        selWin = -1
        pointerAt = null
    }
    JsonProcess {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        onResult: clients => root.clients = clients.filter(c => c.mapped && c.workspace.id > 0)
    }

    readonly property int focusedId: Hyprland.focusedWorkspace?.id ?? 1
    // the populated workspaces and the one you are on, as the bar shows them
    readonly property var spaces: [...Hyprland.workspaces.values]
        .filter(ws => ws.id > 0 && (ws.toplevels.values.length > 0 || ws.id === focusedId))
        .sort((a, b) => a.id - b.id)
    // a workspace's windows, bottom to top: tiled under floating, and the
    // most recently focused last
    function windowsOn(id) {
        return clients.filter(c => c.workspace.id === id)
            .sort((a, b) => (a.floating - b.floating) || (b.focusHistoryID - a.focusHistoryID))
    }
    // hyprctl says 0x55…, the toplevel object may not
    function bare(address) { return String(address).replace(/^0x/, "") }
    readonly property var toplevels: {
        const map = {}
        for (const t of Hyprland.toplevels.values) map[bare(t.address)] = t
        return map
    }

    // ---- selection: a workspace, and a window on it or -1 for the workspace itself
    property int selWs: 0
    property int selWin: -1
    readonly property var selWindows: spaces[selWs] ? windowsOn(spaces[selWs].id) : []

    // The pointer moves the selection too, but only once it has moved: a
    // cell that opens under a resting pointer reports a position at once,
    // and would take the cursor off the workspace you are on.
    property var pointerAt: null
    function point(item, mouse, ws, win) {
        const at = item.mapToItem(null, mouse.x, mouse.y)
        if (pointerAt === null) { pointerAt = at; return }
        if (Math.abs(at.x - pointerAt.x) < 2 && Math.abs(at.y - pointerAt.y) < 2) return
        pointerAt = Qt.point(-10, -10)   // moved: every position counts from here on
        selWs = ws
        selWin = win
    }

    function step(by) {
        if (spaces.length === 0) return
        selWs = (selWs + by + spaces.length) % spaces.length
        selWin = -1
    }
    function cycle(by) {   // -1 (the workspace), then each window, front first
        const n = selWindows.length
        if (n === 0) return
        selWin = (selWin + 1 + by + n + 1) % (n + 1) - 1
    }
    // The front window is drawn last, so Tab walks the list from its end.
    readonly property var selClient: selWin < 0 ? null : selWindows[selWindows.length - 1 - selWin]

    function go(wsId, address) {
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

    // ---- layout: one row up to four workspaces, then two rows, then rows of four
    readonly property real screenW: screen?.width ?? 1920
    readonly property real screenH: screen?.height ?? 1080
    readonly property int count: Math.max(1, spaces.length)
    readonly property int cols: count <= 4 ? count : count <= 8 ? Math.ceil(count / 2) : 4
    readonly property int rows: Math.ceil(count / cols)
    readonly property int gap: 18
    readonly property int labelH: 28
    readonly property real cellW: Math.floor(Math.min(
        (screenW * 0.9 - gap * (cols + 1)) / cols,
        ((screenH * 0.8 - 90) / rows - labelH - gap) * screenW / screenH,
        screenW * 0.44))
    readonly property real cellH: Math.round(cellW * screenH / screenW)
    cardWidth: cols * cellW + gap * (cols + 1) + contentPadding * 2

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            const k = event.key
            if (k === Qt.Key_Escape) root.dismiss()
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.activate()
            else if (k === Qt.Key_Right || k === Qt.Key_L) root.step(1)
            else if (k === Qt.Key_Left || k === Qt.Key_H) root.step(-1)
            else if ((k === Qt.Key_Down || k === Qt.Key_J) && root.rows > 1) root.step(root.cols)
            else if ((k === Qt.Key_Up || k === Qt.Key_K) && root.rows > 1) root.step(-root.cols)
            else if (k === Qt.Key_Tab) root.cycle(1)
            else if (k === Qt.Key_Backtab) root.cycle(-1)
            else if (k >= Qt.Key_1 && k <= Qt.Key_9) root.go(k - Qt.Key_0)
            else return
            event.accepted = true
        }

        ModalHeader { icon: "monitor"; title: "Overview"; showQuery: false; active: root.open }

        Grid {
            x: root.gap
            topPadding: root.gap - 4
            bottomPadding: root.gap
            columns: root.cols
            spacing: root.gap

            Repeater {
                model: root.spaces

                Column {
                    id: space
                    required property var modelData     // HyprlandWorkspace
                    required property int index
                    readonly property int wsId: modelData.id
                    readonly property bool selected: root.selWs === index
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
                        id: cell
                        width: root.cellW
                        height: root.cellH
                        radius: Theme.innerRadius
                        color: Theme.base
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: mouse => root.point(this, mouse, space.index, -1)
                            onClicked: root.go(space.wsId)
                        }

                        Item { // the monitor's area, centered in the cell
                            anchors.centerIn: parent
                            width: space.monW * space.k
                            height: space.monH * space.k

                            Repeater {
                                model: space.windows

                                Rectangle {
                                    id: win
                                    required property var modelData     // one client from hyprctl
                                    required property int index
                                    readonly property var toplevel: root.toplevels[root.bare(modelData.address)] ?? null
                                    readonly property bool selected: space.selected && root.selClient?.address === modelData.address
                                    readonly property var entry: DesktopEntries.heuristicLookup(modelData.class)

                                    x: Math.round((modelData.at[0] - (space.mon?.x ?? 0)) * space.k)
                                    y: Math.round((modelData.at[1] - (space.mon?.y ?? 0)) * space.k)
                                    width: Math.max(8, Math.round(modelData.size[0] * space.k))
                                    height: Math.max(8, Math.round(modelData.size[1] * space.k))
                                    color: Theme.surface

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
                                            text: win.modelData.title
                                        }
                                    }

                                    ScreencopyView { // its picture
                                        id: shot
                                        anchors.fill: parent
                                        captureSource: root.open ? (win.toplevel?.wayland ?? null) : null
                                        live: true
                                        paintCursor: false
                                        visible: hasContent
                                    }

                                    Rectangle { // the frame, over the picture
                                        anchors.fill: parent
                                        color: "transparent"
                                        border.width: win.selected ? Theme.hairline + 1 : Theme.hairline
                                        border.color: win.selected ? Theme.accent : Theme.border
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onPositionChanged: mouse => root.point(this, mouse, space.index, space.windows.length - 1 - win.index)
                                        onClicked: root.go(space.wsId, win.modelData.address)
                                    }
                                }
                            }
                        }

                        Rectangle { // the cell's own frame: the cursor when the workspace is selected
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: Theme.hairline
                            border.color: space.selected && root.selWin < 0 ? Qt.alpha(Theme.accent, 0.8) : Theme.border
                        }
                    }
                }
            }
        }

        ModalFooter {
            hint: "←→ workspace   tab window   ↵ go   1–9 jump   esc close"
            count: root.clients.length === 1 ? "1 window" : `${root.clients.length} windows`
        }
    }
}
