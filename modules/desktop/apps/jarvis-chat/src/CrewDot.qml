import QtQuick

// An agent's status: cyan and pulsing while it runs, green when the last run
// went well, red when it failed, grey when it hasn't run or is switched off.
Rectangle {
    id: dot
    property string status: "idle"
    implicitWidth: 8
    implicitHeight: 8
    radius: 4
    color: crew.stateColor(status)
    border.width: status === "off" ? 1 : 0
    border.color: crew.idle
    SequentialAnimation on opacity {
        running: dot.status === "running" && crew.animate
        loops: Animation.Infinite
        onStopped: dot.opacity = 1
        NumberAnimation { to: 0.3; duration: 700 }
        NumberAnimation { to: 1; duration: 700 }
    }
}
