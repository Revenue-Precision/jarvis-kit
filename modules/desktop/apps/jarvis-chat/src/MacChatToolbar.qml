import QtQuick
import "mac"

// The chat's toolbar items on a Mac (SPEC 4.1): the working-folder pop-up,
// Continue in Terminal and Read Replies Aloud. (On Linux ChatHeader holds them.)
Row {
    id: root
    spacing: 6

    MacToolbarButton {
        id: folder
        anchors.verticalCenter: parent.verticalCenter
        icon: "folder"
        text: backend.currentFolder.split("/").filter(p => p.length > 0).pop() || backend.displayFolder
        menu: true
        toolTip: qsTr("Jarvis works in %1").arg(backend.displayFolder)
        onClicked: folderMenu.popupBelow(folder)
    }
    MacIconButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: backend.canOpenTerminal && backend.currentId.length > 0
        enabled: !backend.busy
        icon: "terminal"
        toolTip: qsTr("Continue in Terminal")
        onClicked: backend.openInTerminal()
    }
    MacIconButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: backend.canReadAloud
        icon: backend.readAloud ? "speaker" : "mute"
        active: backend.readAloud
        toolTip: backend.readAloud ? qsTr("Stop Reading Replies Aloud") : qsTr("Read Replies Aloud")
        onClicked: backend.readAloud = !backend.readAloud
    }

    MacMenu {
        id: folderMenu
        minimumWidth: 240
        model: [
            { text: backend.displayFolder, enabled: false },
            { separator: true },
            { text: qsTr("Change Working Folder…") },
        ]
        onTriggered: (index) => { if (index === 2) backend.pickFolder() }
    }
}
