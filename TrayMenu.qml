import Quickshell
import Quickshell.Hyprland
import QtQuick

// DBus menu rendered in lastshell's own chrome (QsMenuAnchor hands menus
// to a native QtWidgets popup that ignores our design entirely).
// QsMenuOpener exposes the menu as a model; rows invoke entry.triggered().
// Submenus drill in: the opener's handle swaps and a back row appears.
// A PopupWindow has no native "click away" — the focus grab below closes
// it on any click outside the card.
PopupWindow {
    id: root

    required property Item owner
    property var handle: null   // the tray item's DBusMenuHandle

    // drill-in stack: [rootHandle, submenuEntry, ...]
    property var stack: []

    function show() {
        stack = [handle]
        visible = true
    }
    function hide() { visible = false; stack = [] }

    // Stay bound to the root menu while hidden so its layout is fetched
    // and the rows are built BEFORE show(): binding on open meant the popup
    // mapped empty and grew as the DBus reply landed (visible stutter).
    // show() then re-selects the same handle — no refetch, no resize.
    QsMenuOpener {
        id: opener
        menu: root.stack.length > 0 ? root.stack[root.stack.length - 1] : root.handle
    }

    // Dismiss on click-away: the grab holds while the menu is up and clears
    // the moment the pointer is pressed outside the popup. Keyed on
    // backingWindowVisible, not visible: `visible` flips before the popup's
    // surface is mapped, and a grab on an unmapped window silently no-ops.
    HyprlandFocusGrab {
        windows: [root]
        active: root.backingWindowVisible
        onCleared: root.hide()
    }

    anchor {
        item: owner
        edges: Edges.Bottom
        gravity: Edges.Bottom
    }

    visible: false
    color: "transparent"
    implicitWidth: card.width
    implicitHeight: card.height + Theme.popoutGap

    Card {
        id: card
        y: Theme.popoutGap
        width: Math.max(180, rows.implicitWidth + 2 * (Theme.popPad - Theme.gap))
        height: rows.implicitHeight + 2 * Theme.gap

        Column {
            id: rows
            x: Theme.popPad - Theme.gap; y: Theme.gap
            width: parent.width - 2 * x

            PopItem { // back, while inside a submenu
                visible: root.stack.length > 1
                bleed: 0
                interactive: true
                icon: "chevron-left"
                title: "Back"
                tone: Theme.neutral
                onClicked: root.stack = root.stack.slice(0, -1)
            }

            Repeater {
                model: opener.children

                Item {
                    id: row
                    required property var modelData
                    width: rows.width
                    // implicitHeight, not just height: the Column sizes the
                    // card from implicit sizes, and 0 clipped the first row
                    implicitHeight: modelData.isSeparator ? Theme.gap + Theme.hairline : entry.implicitHeight
                    height: implicitHeight
                    implicitWidth: entry.implicitWidth

                    Divider {
                        visible: row.modelData.isSeparator
                        anchors.centerIn: parent
                        width: parent.width
                    }
                    PopItem {
                        id: entry
                        visible: !row.modelData.isSeparator
                        width: parent.width
                        bleed: 0
                        interactive: row.modelData.enabled
                        tone: row.modelData.enabled ? Theme.text : Theme.textFaint
                        title: row.modelData.text
                        leading: Row {
                            spacing: Theme.gap
                            LucideIcon { // the check, with its room kept on every checkable entry
                                visible: row.modelData.buttonType !== 0
                                anchors.verticalCenter: parent.verticalCenter
                                name: "check"
                                size: Theme.iconS
                                color: Theme.accent
                                opacity: row.modelData.checkState === Qt.Checked ? 1 : 0
                            }
                            Image {
                                visible: source != ""
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16
                                source: row.modelData.icon ?? ""
                                sourceSize: Qt.size(32, 32)
                            }
                        }
                        trailingItem: LucideIcon { // a submenu
                            visible: row.modelData.hasChildren
                            width: visible ? implicitWidth : 0
                            name: "chevron-right"
                            size: Theme.iconS
                            color: Theme.neutral
                        }
                        onClicked: {
                            if (row.modelData.hasChildren) {
                                root.stack = root.stack.concat([row.modelData])
                            } else {
                                row.modelData.triggered()
                                root.hide()
                            }
                        }
                    }
                }
            }
        }
    }
}
