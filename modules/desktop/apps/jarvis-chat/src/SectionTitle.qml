import QtQuick
import QtQuick.Layouts
import "mac"

// A small heading inside a Jarvis view. On a Mac (theme.mac) it is a title3
// heading in sentence case, without capitals or tracking (SPEC 4.8).
Text {
    readonly property bool mac: theme.mac === true
    Layout.fillWidth: true
    Layout.topMargin: mac ? 16 : 10
    color: mac ? theme.text : theme.muted
    font.family: mac ? Qt.application.font.family : theme.font || Qt.application.font.family
    font.pixelSize: mac ? 15 : 11
    font.weight: Font.DemiBold
    font.capitalization: mac ? Font.MixedCase : Font.AllUppercase
    font.letterSpacing: mac ? -0.18 : 0.6
    elide: Text.ElideRight
}
