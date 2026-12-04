import QtQuick
import "../mac"

// What a settings pane says when it needs the Jarvis kit and the kit isn't here.
SettingsGroup {
    id: root
    property string what: qsTr("These settings")
    SettingsRow {
        icon: "grid"
        title: qsTr("Needs the Jarvis kit")
        description: qsTr("%1 come with the Jarvis kit. To add it, run ./install-mac.sh in the jarvis-kit folder.").arg(root.what)
    }
}
