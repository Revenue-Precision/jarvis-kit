import QtQuick

// A hairline between rows (inset it to the text: x 46 in lists, 12 in settings
// groups). Vertical with `vertical: true`.
Rectangle {
    property bool vertical: false
    implicitWidth: vertical ? 1 : 100
    implicitHeight: vertical ? 100 : 1
    color: theme.separator
}
