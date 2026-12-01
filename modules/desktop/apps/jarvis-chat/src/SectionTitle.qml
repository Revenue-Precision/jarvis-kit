import QtQuick
import QtQuick.Layouts

// A small heading inside a Jarvis view.
Text {
    Layout.fillWidth: true
    Layout.topMargin: 10
    color: theme.muted
    font.family: theme.font || Qt.application.font.family; font.pixelSize: 11
    font.weight: Font.DemiBold
    font.capitalization: Font.AllUppercase
    font.letterSpacing: 0.6
    elide: Text.ElideRight
}
