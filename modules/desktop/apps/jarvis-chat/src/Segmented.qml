import QtQuick

// A segmented control: a recessed track with the chosen option raised.
// options: [{value, label}].
Rectangle {
    id: root
    property var options: []
    property string current
    signal picked(string value)

    implicitWidth: row.implicitWidth + theme.sp(4)
    implicitHeight: row.implicitHeight + theme.sp(4)
    radius: theme.radius + 1
    color: theme.hover
    border.color: theme.border

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: root.options
            Rectangle {
                id: option
                required property var modelData
                readonly property bool chosen: root.current === modelData.value
                width: label.implicitWidth + theme.sp(16)
                height: theme.controlHeightSm - 2
                radius: theme.radius - 2
                color: chosen ? theme.surface3 : optionHover.hovered ? theme.hover : "transparent"
                border.color: chosen ? theme.border : "transparent"
                activeFocusOnTab: true
                Keys.onReturnPressed: root.picked(modelData.value)
                Keys.onSpacePressed: root.picked(modelData.value)
                Behavior on color { ColorAnimation { duration: 90 } }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: option.modelData.label
                    color: option.chosen || optionHover.hovered ? theme.strong : theme.muted
                    font.pixelSize: theme.textSm
                    font.weight: Font.Medium
                }
                FocusRing {}
                HoverHandler { id: optionHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.picked(option.modelData.value) }
            }
        }
    }
}
