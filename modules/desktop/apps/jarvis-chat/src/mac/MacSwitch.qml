import QtQuick
import "."

// The small Mac switch: 26 × 15, the accent when on, a white knob.
//     MacSwitch { checked: backend.readAloud; onToggled: (on) => backend.readAloud = on }
Item {
    id: root
    property bool checked: false
    // What it switches, for VoiceOver; in a SettingsRow the row's title.
    property string accessibleName: ""
    signal toggled(bool checked)

    function toggle() {
        if (!enabled) return
        checked = !checked
        toggled(checked)
    }

    implicitWidth: 26
    implicitHeight: 15
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.CheckBox
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: accessibleName.length > 0 ? accessibleName
                   : parent && parent.parent && typeof parent.parent.title === "string" ? parent.parent.title : ""
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.focusable: true
    Accessible.onToggleAction: toggle()
    Accessible.onPressAction: toggle()
    Keys.onSpacePressed: toggle()

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: height / 2
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: root.activeFocus
    }
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? theme.accent : theme.switchOff
        Behavior on color { ColorAnimation { duration: Mac.motion.fast } }
    }
    Rectangle {
        id: knob
        width: 12
        height: 12
        radius: 6
        y: 1.5
        x: root.checked ? root.width - width - 1.5 : 1.5
        color: "#FFFFFF"
        border.width: 0.5
        border.color: Qt.rgba(0, 0, 0, 0.12)
        Behavior on x { NumberAnimation { duration: Mac.motion.move > 0 ? Mac.motion.fast * 1.5 : 0; easing.type: Easing.OutCubic } }
    }
    TapHandler { enabled: root.enabled; onTapped: root.toggle() }
}
