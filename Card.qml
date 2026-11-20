import QtQuick

// The floating surface every popup shares: surface fill, a hairline border,
// the overlay radius. Popout, ChipTip and TrayMenu cards, the OSD.
// `roomy` is the density the kit's parts take inside it: false for a popout,
// true for a modal (Theme.roomyOf).
Rectangle {
    property bool roomy: false
    radius: Theme.overlayRadius
    color: Theme.surface
    border.color: Theme.border
    border.width: Theme.hairline
}
