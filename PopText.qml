import QtQuick

// Text in a popout, a modal, a tip or a menu. `role` sets its size: title,
// body, meta, note, and the modal's row, head and input (Theme.type). Its
// color is Theme.text unless set: Theme.neutral for a key or a subtitle,
// Theme.textMuted for what is off, Theme.subdued for small print.
ShellText {
    property string role: "body"
    size: Theme.type[role] ?? 13
    font.bold: role === "title" || role === "head"
}
