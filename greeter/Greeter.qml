import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd
import QtQuick
import ".."             // lastshell root module: Theme, Chip, ChipRow, Card, PopText, RowPlate, …
import "../overlays"    // ModalFooter
import "../overlays/Hints.js" as Hints

// The login screen, built from the shell's own parts: the host and the
// clock as bar zones on the top edge, the power actions as a zone on the
// bottom, and a modal card in the middle (header band, the secret field,
// session rows, the footer's key hints). Colors, shape and font are the
// desktop's: the greeter user cannot read ~/.config, so tint's greeter hook
// copies the scheme and shape to /var/lib/lastshell-greeter/look on every
// `tint apply`, and hyprland-greeter.lua points LASTSHELL_SCHEME and
// LASTSHELL_SHAPE there. Without them Theme falls back to Vague on black.
//
// Speaks greetd through Quickshell.Services.Greetd; with no greetd socket
// it runs as a demo (password "pass" succeeds) so it can be previewed in a
// nested compositor. Entry point is ../greeter.qml so the root module is
// in scope.
Scope {
    id: root

    FontLoader { // bundled: the greeter user cannot see ~/.local/share/fonts
        source: Qt.resolvedUrl("assets/lucide.ttf")
        onStatusChanged: if (status !== FontLoader.Loading) console.info("lucide font:", status === FontLoader.Ready ? "ready as " + name : "FAILED " + source)
    }

    readonly property bool demo: !Greetd.available
    readonly property string stateFile:
        Quickshell.env("LASTSHELL_GREETER_STATE") || "/var/lib/lastshell-greeter/state.json"

    property var users: []
    property var sessions: []
    property int sessionIndex: 0
    property int userIndex: 0
    property string user: ""
    property string hostname: "desk"

    // phase: "user" editing the name · "password" typing · "busy" greetd is
    // thinking · "launch" handing over
    property string phase: "password"
    property string password: ""
    property string prompt: "password"
    property bool echo: false
    property string message: ""
    property bool messageIsError: false
    property bool capsLock: false   // inferred: a letter arriving in the wrong case for the Shift state
    // fingerprint: a reader with enrolled prints (fprintd keeps them in
    // /var/lib/fprint). Then the greetd session opens as soon as a user is
    // known, so pam_fprintd is already listening before anything is typed;
    // scanning is true while it waits, ahead of the password prompt.
    property bool fingerprint: false
    property bool scanning: false
    property int armFailures: 0
    signal failed()

    // ── data ─────────────────────────────────────────────────────────────
    FileView { id: hostView; path: "/etc/hostname"; blockLoading: true }
    FileView { id: stateView; path: root.stateFile; blockLoading: true; printErrors: false }
    property var saved: ({})
    Component.onCompleted: {
        const h = hostView.text().trim(); if (h) hostname = h
        try { saved = JSON.parse(stateView.text()) } catch (e) { saved = {} }
    }

    Process {
        command: ["test", "-d", "/var/lib/fprint"]
        running: true
        onExited: code => { root.fingerprint = code === 0; root.arm() }
    }
    Process {
        command: ["sh", "-c", "getent passwd | awk -F: '$3>=1000 && $3<65000 {print $3, $1}' | sort -n | cut -d' ' -f2"]
        running: true
        stdout: StdioCollector { onStreamFinished: {
            root.users = text.trim().split("\n").filter(u => u)
            root.applyState()
        } }
    }
    Process {
        command: [Qt.resolvedUrl("sessions.sh").toString().replace(/^file:\/\//, "")]
        running: true
        stdout: StdioCollector { onStreamFinished: {
            root.sessions = text.trim().split("\n").filter(l => l).map(l => {
                const p = l.split("\t")
                return { name: p[0], exec: p[1], desktop: p[2], id: p[3] }
            })
            if (!root.sessions.length)
                root.sessions = [{ name: "Hyprland", exec: "/usr/bin/start-hyprland", desktop: "Hyprland", id: "hyprland" }]
            root.applyState()
        } }
    }
    function applyState() {
        if (!user && users.length) {
            userIndex = Math.max(0, users.indexOf(saved.user ?? ""))
            user = users[userIndex]
            arm()
        }
        if (sessions.length) {
            let i = sessions.findIndex(s => s.id === saved.session)
            if (i < 0) i = sessions.findIndex(s => s.id === "hyprland")
            sessionIndex = Math.max(0, i)
        }
    }
    Process { id: saveProc }
    function saveState() {
        const json = JSON.stringify({ user: user, session: sessions[sessionIndex]?.id ?? "" })
        saveProc.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"', "save", stateFile, json]
        saveProc.running = true
    }

    // ── auth flow ────────────────────────────────────────────────────────
    // Open the session early so pam_fprintd starts scanning. Deferred a tick
    // so a fail() from inside a greetd signal doesn't re-enter the service;
    // gives up after a few sessions that die without saying anything.
    function arm() { if (fingerprint && !demo) armTimer.restart() }
    Timer {
        id: armTimer; interval: 250
        onTriggered: if (root.phase === "password" && root.user && root.armFailures < 3
                         && Greetd.state === GreetdState.Inactive) {
            root.armFailures++; root.scanning = false
            Greetd.createSession(root.user)
        }
    }
    function editUser() {
        if (!demo && Greetd.state !== GreetdState.Inactive) Greetd.cancelSession()
        scanning = false; phase = "user"; message = ""; password = ""
    }
    function submit() {
        if (phase === "user") {
            if (user) { phase = "password"; password = ""; message = ""; armFailures = 0; arm() }
            return
        }
        if (phase !== "password" || !password) return
        message = ""; phase = "busy"
        if (demo) { demoTimer.start(); return }
        // pam_fprintd still holds the stack: keep the password, it goes out
        // when the password prompt arrives
        if (scanning) { message = "finishing the fingerprint scan"; messageIsError = false; return }
        if (Greetd.state === GreetdState.Inactive) Greetd.createSession(user)
        else { Greetd.respond(password); password = "" }
    }
    Timer { id: demoTimer; interval: 900; onTriggered: root.password === "pass" ? root.launch() : root.fail("Authentication failed") }

    function fail(msg) {
        message = msg; messageIsError = true
        password = ""; prompt = "password"; echo = false; scanning = false
        phase = "password"; failed()
        arm()
    }
    function launch() {
        saveState()
        const s = sessions[sessionIndex]
        phase = "launch"; message = ""
        if (demo) { message = "demo · would start " + s.name; messageIsError = false; password = ""; phase = "password"; return }
        const env = [
            "XDG_SESSION_TYPE=wayland",
            "XDG_SESSION_DESKTOP=" + s.id,
            "XDG_CURRENT_DESKTOP=" + (s.desktop || s.name).split(";")[0],
        ]
        Greetd.launch(s.exec.split(" "), env, true)
    }
    function power(what) {
        if (demo) { message = "demo · " + what; messageIsError = false; return }
        Quickshell.execDetached(["systemctl", what])
    }
    Connections {
        target: Greetd
        function onAuthMessage(msg, error, responseRequired, echoResponse) {
            root.armFailures = 0
            if (!responseRequired) {
                if (/finger/i.test(msg)) root.scanning = true
                root.message = msg.trim(); root.messageIsError = error; return
            }
            root.scanning = false
            root.echo = echoResponse
            root.prompt = msg.replace(/:\s*$/, "").trim().toLowerCase() || "password"
            if (root.password) { Greetd.respond(root.password); root.password = "" }
            else root.phase = "password"   // a further factor: ask for it
        }
        function onAuthFailure(msg) { root.fail(msg || "Authentication failed") }
        function onReadyToLaunch() { root.launch() }
        function onError(err) { root.fail(err) }
    }

    // ── the screen ───────────────────────────────────────────────────────
    PanelWindow {
        id: win
        anchors { top: true; bottom: true; left: true; right: true }
        color: Theme.base
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "lastshell-greeter"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        // top-left: the host, a zone on the top edge as the bar has them
        ChipRow {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.leftMargin: 8
            plate: true
            Chip {
                edge: "top"
                ChipBody {
                    LucideIcon { anchors.verticalCenter: parent.verticalCenter; name: "terminal"; color: Theme.accent }
                    ValueText { text: root.hostname }
                }
            }
        }

        // top-right: the clock, the bar's hour-hand face and all
        ChipRow {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.rightMargin: 8
            plate: true
            Chip {
                edge: "top"
                SystemClock { id: clock; precision: SystemClock.Minutes }
                ChipBody {
                    ValueText { text: Qt.formatDateTime(clock.date, "ddd, dd MMM   hh:mm AP") }
                    Canvas {
                        id: face
                        Connections { target: Theme; function onSchemeChanged() { face.requestPaint() } }
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18; height: 18
                        readonly property real hour12: (clock.date.getHours() % 12) + clock.date.getMinutes() / 60
                        onHour12Changed: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d"); ctx.reset()
                            const c = width / 2, r = c - 1.5
                            ctx.lineWidth = 1.5; ctx.strokeStyle = Theme.textFaint
                            ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(c, c - r); ctx.lineTo(c, c - r + 2.5); ctx.stroke()
                            const a = hour12 / 12 * 2 * Math.PI - Math.PI / 2
                            ctx.lineWidth = 2; ctx.lineCap = "round"; ctx.strokeStyle = Theme.accent
                            ctx.beginPath(); ctx.moveTo(c, c)
                            ctx.lineTo(c + Math.cos(a) * r * 0.62, c + Math.sin(a) * r * 0.62); ctx.stroke()
                            ctx.fillStyle = Theme.accent
                            ctx.beginPath(); ctx.arc(c, c, 1.5, 0, 2 * Math.PI); ctx.fill()
                        }
                    }
                }
            }
        }

        // bottom: the actions, each a live button with its key
        ChipRow {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            plate: true
            edge: "bottom"
            ActionChip { icon: "user"; key: "F1"; label: "user"; onClicked: root.editUser() }
            ActionChip { icon: "rotate-ccw"; key: "F2"; label: "reboot"; role: Theme.warn; onClicked: root.power("reboot") }
            ActionChip { icon: "power"; key: "F3"; label: "power off"; role: Theme.crit; onClicked: root.power("poweroff") }
        }

        // ── the card ────────────────────────────────────────────────────
        Card {
            id: card
            roomy: true
            anchors.centerIn: parent
            width: 560
            implicitHeight: body.implicitHeight + 4
            focus: true

            // entrance, the same as a modal opening
            opacity: 0
            property real rise: 10
            anchors.verticalCenterOffset: -24 + rise
            Component.onCompleted: { opacity = 1; rise = 0 }
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on rise { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            // a bad password: the card flinches
            property real jolt: 0
            transform: Translate { x: card.jolt }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: card; property: "jolt"; to: -10; duration: 40 }
                NumberAnimation { target: card; property: "jolt"; to: 10; duration: 60 }
                NumberAnimation { target: card; property: "jolt"; to: -6; duration: 50 }
                NumberAnimation { target: card; property: "jolt"; to: 6; duration: 50 }
                NumberAnimation { target: card; property: "jolt"; to: 0; duration: 40 }
            }
            Connections { target: root; function onFailed() { shake.restart() } }

            Keys.onPressed: event => {
                const k = event.key, ctrl = event.modifiers & Qt.ControlModifier
                const n = root.sessions.length
                if (k === Qt.Key_F2) root.power("reboot")
                else if (k === Qt.Key_F3) root.power("poweroff")
                else if (k === Qt.Key_F1 || (ctrl && k === Qt.Key_L)) root.editUser()
                else if (k === Qt.Key_Escape) {
                    if (root.phase === "user") { root.phase = "password"; root.armFailures = 0; root.arm() }
                    else if (root.phase === "busy") { if (!root.demo) Greetd.cancelSession(); root.fail("cancelled") }
                    else { root.password = ""; root.message = "" }
                }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.submit()
                else if (k === Qt.Key_Down || k === Qt.Key_Tab) {
                    if (root.phase === "user" && root.users.length) {
                        root.userIndex = (root.userIndex + 1) % root.users.length; root.user = root.users[root.userIndex]
                    } else if (n) root.sessionIndex = (root.sessionIndex + 1) % n
                }
                else if (k === Qt.Key_Up || k === Qt.Key_Backtab) {
                    if (root.phase === "user" && root.users.length) {
                        root.userIndex = (root.userIndex - 1 + root.users.length) % root.users.length; root.user = root.users[root.userIndex]
                    } else if (n) root.sessionIndex = (root.sessionIndex - 1 + n) % n
                }
                else if (k === Qt.Key_Backspace) {
                    if (root.phase === "user") root.user = root.user.slice(0, -1)
                    else if (root.phase === "password") root.password = root.password.slice(0, -1)
                }
                else if (ctrl && k === Qt.Key_U) { if (root.phase === "user") root.user = ""; else root.password = "" }
                else if (event.text && event.text >= " " && !ctrl) {
                    if (/[a-z]/i.test(event.text))
                        root.capsLock = (event.text === event.text.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier)
                    if (root.phase === "user") root.user += event.text
                    else if (root.phase === "password") {
                        if (root.messageIsError) root.message = ""   // a new try: the last one's verdict goes
                        root.password += event.text
                    }
                    else return
                }
                else return
                event.accepted = true
            }

            Column {
                id: body
                x: 2; y: 2
                width: parent.width - 4

                // ── header: who, the modal header band
                Item {
                    width: parent.width
                    height: 54 + Theme.hairline
                    Rectangle {
                        width: parent.width; height: 54
                        topLeftRadius: Theme.bandRadius; topRightRadius: Theme.bandRadius
                        color: Theme.overlay
                        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: root.editUser() }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 18; spacing: 12
                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "user"; font.pixelSize: 18
                                color: root.phase === "user" ? Theme.accent : Theme.textMuted
                            }
                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron-right"; font.pixelSize: 14; color: Theme.textFaint
                            }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                PopText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "input"; font.bold: true
                                    color: root.phase === "user" || root.user ? Theme.text : Theme.textFaint
                                    text: root.user || (root.phase === "user" ? "" : "who?")
                                }
                                Caret { on: root.phase === "user" }
                            }
                        }
                        PopText { // the host, right-aligned and quiet
                            anchors.right: parent.right; anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            role: "body"; color: Theme.subdued
                            text: "@" + root.hostname
                        }
                    }
                    Rectangle { y: 54; width: parent.width; height: Theme.hairline; color: Theme.seam }
                }

                // ── the secret: the field the polkit prompt shares
                Rectangle {
                    width: parent.width; height: 54
                    color: Theme.overlay
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.IBeamCursor
                        onClicked: if (root.phase === "user") root.submit()
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 18; spacing: 12
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 18
                            name: root.phase === "busy" ? "shield-check" : root.phase === "launch" ? "log-in"
                                : root.scanning ? "fingerprint" : "key-round"
                            color: root.phase === "busy" || root.phase === "launch" ? Theme.ok
                                 : root.messageIsError && root.message ? Theme.crit
                                 : root.phase === "password" ? Theme.accent : Theme.textMuted
                        }
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "chevron-right"; font.pixelSize: 14; color: Theme.textFaint
                        }
                        Item { // typed value, caret at its end, ghost prompt after the caret
                            anchors.verticalCenter: parent.verticalCenter
                            height: 22
                            width: value.implicitWidth + (value.text ? 2 : 0) + 2
                                 + (ghost.visible ? ghost.implicitWidth + 8 : 0) + (pulse.visible ? 14 : 0)
                            PopText {
                                id: value
                                anchors.verticalCenter: parent.verticalCenter
                                role: "input"
                                color: root.phase === "password" ? Theme.text : Theme.textMuted
                                text: root.phase === "busy" ? "authenticating"
                                    : root.phase === "launch" ? "starting " + (root.sessions[root.sessionIndex]?.name ?? "")
                                    : root.echo ? root.password : "●".repeat(root.password.length)
                            }
                            Caret {
                                id: caret
                                x: value.implicitWidth + (value.text ? 2 : 0)
                                on: root.phase === "password"
                            }
                            PopText { // the prompt as a ghost: it never captures the caret
                                id: ghost
                                x: caret.x + 8
                                anchors.verticalCenter: parent.verticalCenter
                                visible: (root.phase === "password" || root.phase === "user") && !root.password
                                role: "input"; color: Qt.alpha(Theme.text, 0.3)
                                text: root.scanning ? "touch the sensor, or type a password" : root.prompt
                            }
                            Pulse { id: pulse; x: value.implicitWidth + 8; on: root.phase === "busy" || root.phase === "launch" }
                        }
                    }
                    PopText { // caps lock, right-aligned in the field
                        anchors.right: parent.right; anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.capsLock
                        role: "meta"; color: Theme.warn
                        text: "caps lock"
                    }
                }

                // ── what greetd and PAM say, under the field
                Item {
                    width: parent.width
                    height: root.message ? status.implicitHeight + 24 : 0
                    clip: true
                    Behavior on height { NumberAnimation { duration: Theme.animDuration; easing.type: Easing.OutCubic } }
                    PopText {
                        id: status
                        x: 18; y: 12
                        width: parent.width - 36
                        role: "body"
                        wrapMode: Text.Wrap
                        color: root.messageIsError ? Theme.crit : Theme.textMuted
                        text: root.message
                    }
                }
                Rectangle { width: parent.width; height: Theme.hairline; color: Theme.seam }

                // ── sessions: the modal's rows, the cursor on the chosen one
                Column {
                    x: Theme.gap
                    width: parent.width - 2 * Theme.gap
                    topPadding: Theme.gap; bottomPadding: Theme.gap
                    spacing: Theme.rowGap
                    Repeater {
                        model: root.sessions
                        delegate: Item {
                            id: srow
                            required property var modelData
                            required property int index
                            readonly property bool selected: index === root.sessionIndex
                            width: parent.width; height: Theme.rowH(true)
                            RowPlate { anchors.fill: parent; selected: srow.selected; hovered: hit.containsMouse }
                            MouseArea {
                                id: hit
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: root.sessionIndex = srow.index
                                onDoubleClicked: root.submit()
                            }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 14; spacing: 12
                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "app-window"; size: 15
                                    color: srow.selected ? Theme.accent : Theme.neutral
                                }
                                PopText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "row"
                                    color: srow.selected ? Theme.accent : Theme.text
                                    text: srow.modelData.name
                                }
                            }
                            PopText {
                                anchors.right: parent.right; anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                role: "meta"; color: Theme.subdued
                                text: srow.modelData.exec.split(" ")[0].replace(/^.*\//, "")
                            }
                        }
                    }
                }

                ModalFooter {
                    status: root.demo ? "demo · the password is pass" : ""
                    hints: root.phase === "user"
                        ? [Hints.move("user"), Hints.enter("done"), Hints.esc("back")]
                        : [Hints.move("session"), Hints.enter("log in"), Hints.esc("clear")]
                    count: root.sessions.length + (root.sessions.length === 1 ? " session" : " sessions")
                }
            }
        }
    }

    // ── small parts ──────────────────────────────────────────────────────
    component Caret: Rectangle {
        property bool on: false
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: 22; color: Theme.accent
        visible: on
        SequentialAnimation on opacity {
            running: on; loops: Animation.Infinite
            NumberAnimation { to: 0; duration: Theme.blinkDuration }
            NumberAnimation { to: 1; duration: Theme.blinkDuration }
        }
    }
    component Pulse: Rectangle { // a breathing dot while greetd works
        property bool on: false
        anchors.verticalCenter: parent.verticalCenter
        width: 8; height: 8; radius: 4; color: Theme.ok
        visible: on
        SequentialAnimation on scale {
            running: on; loops: Animation.Infinite
            NumberAnimation { to: 0.5; duration: 450; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InOutSine }
        }
    }
    // A bottom-zone item: glyph, key, verb. The glyph takes its role's color
    // on hover (warn for reboot, crit for power off), the key reads in the
    // text color and the verb in the small-print gray, as the footer has them.
    component ActionChip: Chip {
        id: act
        property string icon
        property string key
        property string label
        property color role: Theme.accent
        edge: "bottom"
        ChipBody {
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: act.icon; size: 14
                color: act.hovered ? act.role : Theme.neutral
            }
            ValueText { text: act.key; size: 14; color: Theme.text }
            ValueText { text: act.label; size: 14; color: Theme.subdued }
        }
    }
}
