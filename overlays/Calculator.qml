import Quickshell
import Quickshell.Io
import QtQuick
import ".."  // root module: Theme and friends
import "Calc.js" as Calc
import "Hints.js" as Hints

// Calculator (SUPER+=): type an expression, the answer follows as you type.
// No keypad. Enter puts the line on the tape and copies the answer; the
// last answer is `ans`, and an expression that starts with an operator
// continues from it (type "*2" after a result). ↑↓ walk the tape back into
// the input. Math is Calc.js, a parser, never eval(). The tape and `ans`
// survive restarts in ~/.local/state/lastshell/calc.json.
Overlay {
    id: root

    cardWidth: 560
    contentPadding: 2

    property string expr: ""
    property var tape: []        // [{ e, v }], oldest first
    property real ans: 0
    property int recall: -1      // tape index shown in the input while walking, -1 = the draft
    property string draft: ""
    property string status: ""
    readonly property int tapeRows: 8
    readonly property int tapeMax: 50

    readonly property var result: Calc.evaluate(expr, ans)
    // while a line is unfinished ("2 +"), the last answer it had stays up, dimmed
    property var lastGood: null
    onResultChanged: if (result.ok) lastGood = result
    onExprChanged: if (expr === "") lastGood = null

    onOpenChanged: if (open) { expr = ""; recall = -1; status = "" }

    function commit() {
        if (!result.ok) { if (expr !== "") root.jolt(); return }
        const v = result.value
        const t = tape.slice()
        // the same line again (Enter twice) only copies
        if (!(t.length && t[t.length - 1].e === expr.trim()))
            t.push({ e: expr.trim(), v: v })
        tape = t.slice(-tapeMax)
        ans = v
        copy(v)
        expr = ""
        recall = -1
        save()
    }

    function copy(v) {
        Quickshell.execDetached(["wl-copy", "--", Calc.plain(v)])
        status = "copied " + Calc.pretty(v)
        flash.restart()
    }
    Timer { id: flash; interval: 1600; onTriggered: root.status = "" }

    function walk(step) {
        if (tape.length === 0) return
        if (recall === -1) {
            if (step > 0) return
            draft = expr
            recall = tape.length - 1
        } else {
            const n = recall + step
            if (n >= tape.length) { recall = -1; expr = draft; return }
            recall = Math.max(0, n)
        }
        expr = tape[recall].e
    }

    function type(text) {
        recall = -1
        // an operator first continues from the last answer
        if (expr === "" && tape.length && /^[+*\/^×÷%]/.test(text)) expr = "ans"
        expr += text
    }

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier
            if (event.key === Qt.Key_Escape)
                root.expr !== "" ? (root.expr = "", root.recall = -1) : root.dismiss()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.commit()
            else if (event.key === Qt.Key_Up) root.walk(-1)
            else if (event.key === Qt.Key_Down) root.walk(1)
            else if (event.key === Qt.Key_Backspace) {
                root.recall = -1
                if (ctrl) root.expr = root.expr.replace(/\s*(\w+|.)\s*$/, "")
                else root.expr = root.expr.slice(0, -1)
            }
            else if (ctrl && event.key === Qt.Key_U) { root.expr = ""; root.recall = -1 }
            else if (ctrl && event.key === Qt.Key_C) {
                if (root.result.ok) root.copy(root.result.value)
                else if (root.expr === "" && root.tape.length) root.copy(root.ans)
            }
            else if (event.text && event.text >= " " && !ctrl)
                root.type(event.text)
            else
                return
            event.accepted = true
        }

        ModalHeader { icon: "calculator"; query: root.expr; active: root.open }

        Item { // ── body: the tape, then the answer
            width: parent.width
            height: body.height + 20

            Column {
                id: body
                x: 10; y: 10
                width: parent.width - 20
                spacing: 2

                Repeater { // the tape, newest at the bottom, nearest the answer
                    model: root.tape.length > root.tapeRows
                        ? root.tape.slice(-root.tapeRows) : root.tape
                    Item {
                        id: line
                        required property var modelData
                        required property int index
                        readonly property int at: root.tape.length - Math.min(root.tape.length, root.tapeRows) + index
                        width: body.width
                        height: 32

                        RowPlate {
                            anchors.fill: parent
                            selected: line.at === root.recall
                            hovered: hover.hovered
                        }
                        HoverHandler { id: hover }
                        TapHandler { onTapped: root.copy(line.modelData.v) }

                        PopText {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 12
                            width: parent.width * 0.55
                            elide: Text.ElideRight
                            role: "row"
                            color: Theme.subdued
                            text: line.modelData.e
                        }
                        PopText {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            role: "row"
                            text: "= " + Calc.pretty(line.modelData.v)
                        }
                    }
                }

                Rectangle { // seam between the tape and the live answer
                    visible: root.tape.length > 0
                    width: body.width; height: Theme.hairline
                    color: Theme.seam
                }

                Item {
                    id: answer
                    width: body.width
                    height: 64

                    readonly property var shown: root.result.ok ? root.result
                        : root.result.incomplete ? root.lastGood : null

                    PopText { // what is wrong, or a hint while empty
                        anchors.verticalCenter: parent.verticalCenter
                        x: 12
                        color: Theme.textMuted
                        text: root.result.error ? root.result.error
                            : root.expr === "" && root.tape.length === 0 ? "2(3 + 4)^2   sqrt 2   80 * 15%   0xff"
                            : root.expr === "" ? "ans"
                            : ""
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        PopText {
                            anchors.right: parent.right
                            size: 30
                            font.bold: true
                            readonly property var r: answer.shown
                            color: root.result.ok ? Theme.accent : Theme.textFaint
                            text: r ? "= " + Calc.pretty(r.value)
                                : root.expr === "" && root.tape.length ? "= " + Calc.pretty(root.ans)
                                : ""
                            opacity: root.expr === "" ? 0.45 : 1
                        }
                        PopText {
                            anchors.right: parent.right
                            visible: text !== ""
                            role: "meta"
                            color: Theme.subdued
                            readonly property var r: answer.shown
                            text: r && r.based ? Calc.bases(r.value) : ""
                        }
                    }
                }
            }
        }

        ModalFooter {
            status: root.status
            hints: [Hints.move("recall"), Hints.enter("copy"),
                    Hints.esc(root.expr !== "" ? "clear" : "close")]
            count: root.tape.length ? `${root.tape.length} on the tape` : ""
        }
    }

    // ── state: best effort, corruption starts a fresh tape
    readonly property string path: Quickshell.env("HOME") + "/.local/state/lastshell/calc.json"
    FileView {
        path: root.path
        blockLoading: true
        onLoaded: {
            try {
                const d = JSON.parse(text())
                root.tape = Array.isArray(d.tape) ? d.tape.filter(x => typeof x.v === "number") : []
                root.ans = typeof d.ans === "number" ? d.ans : 0
            } catch (e) { root.tape = []; root.ans = 0 }
        }
    }
    property bool dirty: false
    function save() { dirty = true; if (!write.running) write.running = true }
    Process {
        id: write
        command: ["sh", "-c",
            `mkdir -p "$(dirname '${root.path}')" && cat > '${root.path}.tmp' && mv '${root.path}.tmp' '${root.path}'`]
        stdinEnabled: true
        onStarted: {
            root.dirty = false
            write.write(JSON.stringify({ tape: root.tape, ans: root.ans }))
            write.stdinEnabled = false
        }
        onExited: { write.stdinEnabled = true; if (root.dirty) write.running = true }
    }
}
