import QtQuick
import QtQuick.Templates as T

// Every tooltip in the app (the attached ToolTip.text/visible ones too): a
// small elevated label with a hairline edge, instead of Material's grey slab.
// The rest of the controls fall back to Material (see qmldir).
T.ToolTip {
    id: control
    readonly property real maxWidth: 320

    x: parent ? (parent.width - implicitWidth) / 2 : 0
    y: -implicitHeight - 6
    implicitWidth: Math.min(maxWidth, label.implicitWidth + leftPadding + rightPadding)
    implicitHeight: label.implicitHeight + topPadding + bottomPadding
    margins: 6
    topPadding: 5
    bottomPadding: 5
    leftPadding: 8
    rightPadding: 8
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent | T.Popup.CloseOnReleaseOutsideParent

    contentItem: Text {
        id: label
        text: control.text
        font.pixelSize: theme.textSm
        color: theme.strong
        wrapMode: Text.Wrap
        lineHeight: 1.15
    }
    background: Rectangle {
        color: theme.elevated
        radius: theme.radiusSm + 1
        border.color: theme.borderStrong
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 70 } }
}
