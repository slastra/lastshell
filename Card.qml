import QtQuick

// The floating surface every popup shares: surface fill, a hairline border,
// the overlay radius. Popout, ChipTip and TrayMenu cards, the OSD.
Rectangle {
    radius: Theme.overlayRadius
    color: Theme.surface
    border.color: Theme.border
    border.width: Theme.hairline
}
