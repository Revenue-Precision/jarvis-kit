import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// A line across the window saying what's wrong, with a button to fix it.
Rectangle {
    id: banner
    property alias text: label.text
    property string action: ""
    property bool warning: false
    signal triggered()

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 20
    radius: theme.radius
    color: warning ? Qt.rgba(1, 0.3, 0.25, 0.14) : Qt.rgba(1, 1, 1, 0.06)
    border.color: warning ? "#ff8a80" : theme.accent
    border.width: 1

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 8
        spacing: 12

        Label {
            id: label
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }
        Pill {
            visible: banner.action !== ""
            text: banner.action
            selected: true
            onClicked: banner.triggered()
        }
    }
}
