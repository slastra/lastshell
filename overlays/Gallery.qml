import Quickshell
import QtQuick
import ".."  // root module
import "Hints.js" as Hints

// The popout gallery: every popout the bars own, pinned open side by side
// on the black they float over, so a change to a shared part or a token
// shows on all of them at once. These are the real cards with their live
// data, borrowed from their chips while the gallery is up (Popout.slot),
// not copies: sliders and switches in them act.
//
// One band per sheet width (Theme.popS / popM / popL), each in bar order
// and laid out as rows with their tops level, so headers and first rows can
// be read across. A popout with a width of its own would show in no band:
// the three are the only ones there are.
Overlay {
    id: root

    contentPadding: 2
    cardWidth: Math.min(screen.width - 96, 3000)

    readonly property int gap: 20
    // tallest the body may be before it scrolls
    readonly property int room: screen.height - 2 * Theme.barHeight - 130

    // The list is taken when the gallery opens and whenever a popout comes
    // or goes (a Claude session starting), so a row never reshuffles under
    // the eye for any other reason.
    property var shown: []
    function collect() {
        const where = p => (p.edge === "top" ? 0 : 1e5) + (p.owner.mapToItem(null, 0, 0)?.x ?? 0)
        shown = PopoutRegistry.all.slice().sort((a, b) =>
            a.sheetWidth - b.sheetWidth || where(a) - where(b))
    }
    onOpenChanged: if (open) collect()
    Connections {
        target: PopoutRegistry
        enabled: root.open
        function onAllChanged() { root.collect() }
    }

    Column {
        width: parent.width
        focus: true

        Keys.onPressed: event => {
            const page = view.height - 60
            if (event.key === Qt.Key_Escape) root.dismiss()
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) view.scrollBy(80)
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) view.scrollBy(-80)
            else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Space) view.scrollBy(page)
            else if (event.key === Qt.Key_PageUp) view.scrollBy(-page)
            else if (event.key === Qt.Key_Home) view.scrollBy(-1e6)
            else if (event.key === Qt.Key_End) view.scrollBy(1e6)
            else return
            event.accepted = true
        }

        ModalHeader { icon: "layout-grid"; title: "Popouts"; showQuery: false }

        Rectangle { // the well: what the popouts float over on the desktop
            width: parent.width
            height: Math.min(root.room, flow.height)
            color: Theme.base

            Flickable {
                id: view
                anchors.fill: parent
                contentHeight: flow.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                function scrollBy(d) {
                    contentY = Math.max(0, Math.min(contentHeight - height, contentY + d))
                }
                Behavior on contentY {
                    enabled: !view.moving
                    NumberAnimation { duration: Theme.animDuration; easing.type: Easing.OutCubic }
                }

                Column {
                    id: flow
                    width: parent.width
                    padding: root.gap
                    spacing: root.gap + 4

                    Column { // the kit: the parts the popouts below are made of
                        width: flow.width - 2 * flow.padding
                        spacing: 10
                        SectionLabel { text: "kit" }
                        Loader {
                            active: root.open
                            width: parent.width
                            sourceComponent: KitSpecimens {}
                        }
                    }

                    Repeater { // one band per sheet width
                        model: [
                            { name: "small", width: Theme.popS },
                            { name: "medium", width: Theme.popM },
                            { name: "large", width: Theme.popL },
                        ]

                        Column {
                            id: band
                            required property var modelData
                            readonly property var members: root.open
                                ? root.shown.filter(p => p.sheetWidth === modelData.width) : []
                            visible: members.length > 0
                            width: flow.width - 2 * flow.padding
                            spacing: 10

                            SectionLabel { text: `${band.modelData.name}  ·  ${band.modelData.width}` }

                            Flow {
                                width: parent.width
                                spacing: root.gap

                                Repeater {
                                    model: ScriptModel { values: band.members }

                                    Column {
                                        id: exhibit
                                        required property var modelData
                                        spacing: 6

                                        PopText { // the caption: which chip this hangs off
                                            width: slot.width
                                            elide: Text.ElideRight
                                            size: 11
                                            color: Theme.subdued
                                            // a chip this host does not show (no battery, no backlight)
                                            text: exhibit.modelData.label
                                                + (exhibit.modelData.owner.visible ? "" : "  ·  hidden here")
                                        }
                                        Item { // the card sits here while the gallery is up
                                            id: slot
                                            width: exhibit.modelData.cardWidth
                                            height: exhibit.modelData.cardHeight
                                            Component.onCompleted: exhibit.modelData.slot = slot
                                            Component.onDestruction: if (exhibit.modelData?.slot === slot) exhibit.modelData.slot = null
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ModalFooter {
            hints: [Hints.move("scroll"), Hints.esc()]
            count: `${root.shown.length} popouts  ·  live`
        }
    }
}
