import QtQuick
import "../mac"

// "Thinking…" while Jarvis works (SPEC 4.2): callout text in text2 with a
// slow shimmer; still with Reduce Motion. Esc stops (the send button says so).
Text {
    id: root
    text: qsTr("Thinking…")
    color: theme.text2
    font: Mac.font.callout
    SequentialAnimation on opacity {
        running: root.visible && !Mac.motion.reduced
        loops: Animation.Infinite
        NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
    }
}
