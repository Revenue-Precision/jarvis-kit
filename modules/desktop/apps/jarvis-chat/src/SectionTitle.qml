import QtQuick
import QtQuick.Layouts
import "mac"

// A small heading inside a Jarvis view: quiet, so the content leads. On a Mac
// (theme.mac) it is a title3 heading in sentence case, without capitals or
// tracking (SPEC 4.8).
Text {
    readonly property bool mac: theme.mac === true
    Layout.fillWidth: true
    Layout.topMargin: mac ? 16 : theme.sp(12)
    Layout.bottomMargin: mac ? 0 : 2
    leftPadding: mac ? 0 : 2
    color: mac ? theme.text : theme.muted
    font.pixelSize: mac ? 15 : theme.textSm
    font.weight: Font.DemiBold
    font.letterSpacing: mac ? -0.18 : 0.1
    elide: Text.ElideRight
}
