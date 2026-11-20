import QtQuick

// Body text for popouts, tips and menus: shell text at a given size,
// Theme.text or a dimmed alpha of it. Toned text overrides `color`.
// `role` is how a body sets a size: title, body, meta (Theme.type).
ShellText {
    property string role: "body"
    size: Theme.type[role] ?? 13
    font.bold: role === "title" || role === "head"
    property real dim: 1     // 1 = full Theme.text; < 1 = Qt.alpha(Theme.text, dim)
    color: dim < 1 ? Qt.alpha(Theme.text, dim) : Theme.text
}
