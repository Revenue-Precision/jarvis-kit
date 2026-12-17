import QtQuick

// One day of a project, as a square in its row of the chart: better (full
// green), shipped (pale green with a solid foot: out, but nobody has confirmed
// it), none (grey), open (an outline: today's aim, not marked yet) or "" (no
// record: barely there). The shapes differ too, not only the colours.
Rectangle {
    id: root
    property string status
    property int size: 14
    implicitWidth: size
    implicitHeight: size
    radius: 3
    clip: true
    color: status === "better" ? theme.good
         : status === "shipped" ? Qt.alpha(theme.good, 0.28)
         : status === "none" ? theme.borderStrong
         : status === "open" ? "transparent" : theme.surface2
    border.width: status === "open" ? 1.5 : 0
    border.color: theme.accent

    Rectangle {
        visible: root.status === "shipped"
        anchors.bottom: parent.bottom
        width: parent.width
        height: Math.round(root.size * 0.3)
        radius: 2
        color: theme.good
    }
}
