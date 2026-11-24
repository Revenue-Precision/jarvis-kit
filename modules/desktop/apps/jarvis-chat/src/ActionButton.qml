import QtQuick
import QtQuick.Layouts

// A plain button in the theme's colors: filled with the accent for the one
// thing to do next, or quiet for the rest.
Rectangle {
    id: root
    property string text
    property bool primary: true
    signal clicked()

    implicitWidth: label.implicitWidth + 28
    implicitHeight: 34
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    radius: Math.min(8, Math.max(theme.radius, 4))
    opacity: enabled ? 1 : 0.55
    color: primary ? (hover.hovered && enabled ? Qt.lighter(theme.accent, 1.08) : theme.accent)
                   : (hover.hovered && enabled ? theme.selection : "transparent")
    border.color: primary ? "transparent" : theme.selection

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.primary ? theme.accentForeground : theme.strong
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }
    HoverHandler { id: hover; cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: root.enabled; onTapped: root.clicked() }
}
