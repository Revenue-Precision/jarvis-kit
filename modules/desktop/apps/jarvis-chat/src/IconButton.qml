import QtQuick
import QtQuick.Controls

// A small square button with just an icon and a tooltip: message actions,
// the inspector's close. `done` flips the icon to a check for a moment
// (after Copy).
Rectangle {
    id: button
    property string icon
    property string tip
    property bool flash: false
    signal clicked()
    function confirm() { flash = true; flashTimer.restart() }

    implicitWidth: theme.controlHeightSm
    implicitHeight: theme.controlHeightSm
    radius: theme.radiusSm + 1
    color: hover.hovered ? theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: 90 } }
    IconGlyph {
        anchors.centerIn: parent
        name: button.flash ? "check" : button.icon
        size: 13
        color: button.flash ? theme.good : hover.hovered ? theme.strong : theme.subtle
    }
    Timer { id: flashTimer; interval: 1200; onTriggered: button.flash = false }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: button.clicked() }
    ToolTip.visible: hover.hovered
    ToolTip.delay: 500
    ToolTip.text: button.flash ? qsTr("Copied") : tip
}
