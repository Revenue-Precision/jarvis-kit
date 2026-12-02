import QtQuick

// The hairline between the view's toolbar items and the palette button.
Rectangle {
    implicitWidth: 9
    implicitHeight: 18
    color: "transparent"
    Rectangle {
        anchors.centerIn: parent
        width: 1
        height: 18
        color: theme.separator
    }
}
