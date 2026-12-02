import QtQuick
import QtQuick.Layouts

// A small heading inside a Jarvis view: quiet, so the content leads.
Text {
    Layout.fillWidth: true
    Layout.topMargin: theme.sp(12)
    Layout.bottomMargin: 2
    leftPadding: 2
    color: theme.muted
    font.pixelSize: theme.textSm
    font.weight: Font.DemiBold
    font.letterSpacing: 0.1
    elide: Text.ElideRight
}
