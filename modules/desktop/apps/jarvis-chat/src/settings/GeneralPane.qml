import QtQuick
import ".."
import "../mac"

// Settings › General (SPEC 4.10, the `settings` picture): the chat's own
// settings (working folder, language, reading aloud) and whether everything
// Jarvis needs is there. Linux keeps these in SettingsPanel.qml.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm

    readonly property var languages: [
        { text: qsTr("Automatic"), value: "auto" },
        { text: "English", value: "en" },
        { text: "Português", value: "pt" },
    ]
    // Show in Finder needs the home folder as a URL; QtCore (Qt 6.5) has it.
    // An older Qt simply has no Show in Finder button.
    readonly property string homeUrl: {
        try {
            const o = Qt.createQmlObject('import QtCore; import QtQml; QtObject { readonly property url home: StandardPaths.writableLocation(StandardPaths.HomeLocation) }', pane)
            const url = o.home.toString()
            o.destroy()
            return url
        } catch (e) {
            return ""
        }
    }
    readonly property string dataUrl: {
        const path = backend.displayDataDirectory
        if (path.startsWith("~/")) return homeUrl.length > 0 ? homeUrl + path.slice(1) : ""
        return path.startsWith("/") ? "file://" + path : ""
    }
    // ~/Work/site rather than /Users/you/Work/site
    function tilde(path) {
        const home = homeUrl.startsWith("file://") ? decodeURIComponent(homeUrl.slice(7)) : ""
        return home.length > 1 && (path === home || path.startsWith(home + "/")) ? "~" + path.slice(home.length) : path
    }

    SettingsGroup {
        title: qsTr("Chat")
        SettingsRow {
            title: qsTr("Working folder")
            description: qsTr("Jarvis reads and writes files here. New chats start in this folder.")
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "folder"; size: 14; color: theme.text2 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 190)
                    text: pane.tilde(backend.workingFolder)
                    color: theme.text2
                    font: Mac.font.body
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                }
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Change…")
                onClicked: backend.pickFolder()
            }
        }
        SettingsRow {
            title: qsTr("Language")
            MacPopUpButton {
                objectName: "languagePopUp"
                anchors.verticalCenter: parent.verticalCenter
                model: pane.languages
                currentIndex: Math.max(0, pane.languages.findIndex(l => l.value === translator.choice))
                onActivated: (i) => translator.choose(pane.languages[i].value)
            }
        }
        SettingsSwitchRow {
            title: qsTr("Read replies aloud")
            description: backend.canReadAloud ? qsTr("Jarvis speaks each reply when it’s done.")
                                              : qsTr("Needs the say command in ~/.local/bin (part of the Jarvis kit).")
            switchEnabled: backend.canReadAloud
            value: backend.readAloud
            onToggled: (on) => backend.readAloud = on
        }
        SettingsSwitchRow {
            objectName: "showPicturesSwitch"
            title: qsTr("Show Pictures")
            description: qsTr("Shows the Nano Banana picture studio in the sidebar.")
            value: backend.showPictures
            onToggled: (on) => backend.showPictures = on
        }
        SettingsRow {
            title: qsTr("Density and Text Size")
            description: qsTr("Compact has smaller text and fits more rows in lists and the sidebar.")
            MacSegmentedControl {
                objectName: "densityControl"
                anchors.verticalCenter: parent.verticalCenter
                Accessible.name: qsTr("Density")
                model: [qsTr("Comfortable"), qsTr("Compact")]
                currentIndex: theme.compact ? 1 : 0
                onActivated: (i) => {
                    theme.compact = i === 1
                    currentIndex = Qt.binding(() => theme.compact ? 1 : 0)
                }
            }
        }
    }

    SettingsGroup {
        title: qsTr("Status")
        SettingsRow {
            icon: "sparkle"
            title: qsTr("Claude Code")
            description: !backend.claudeFound ? qsTr("Not installed. Start a new chat to install it.")
                       : backend.authState === "signedOut" ? qsTr("Installed, not signed in")
                       : backend.account.length > 0 ? qsTr("Signed in as %1").arg(backend.account)
                       : qsTr("Signed in")
            descriptionColor: backend.claudeFound ? theme.text2 : theme.dangerText
            SettingsStatus {
                anchors.verticalCenter: parent.verticalCenter
                visible: !(backend.claudeFound && backend.authState === "signedOut")
                status: !backend.claudeFound ? "failed" : backend.authState === "checking" ? "busy" : "done"
                text: !backend.claudeFound ? qsTr("Missing") : backend.authState === "checking" ? qsTr("Checking…") : qsTr("Ready")
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: backend.claudeFound && backend.authState === "signedOut"
                enabled: !backend.signingIn
                size: "small"
                text: backend.signingIn ? qsTr("Waiting for the Browser…") : qsTr("Sign In…")
                onClicked: backend.signIn()
            }
        }
        SettingsRow {
            icon: "grid"
            title: qsTr("Jarvis kit")
            description: backend.kitInstalled ? qsTr("Calendar, email and agents")
                       : isWindows ? qsTr("Not on this PC yet. It adds calendar, email, agents and the voice keys: run install-windows.ps1 in the jarvis-kit folder.")
                       : Mac.macOS ? qsTr("Not on this Mac yet. It adds calendar, email, agents and the voice keys: run ./install-mac.sh in the jarvis-kit folder.")
                       : qsTr("Not installed (optional: it adds calendar, email, agents and the voice keys). To add it, run ./install.sh in the jarvis-kit folder.")
            SettingsStatus {
                anchors.verticalCenter: parent.verticalCenter
                status: backend.kitInstalled ? "done" : "off"
                text: backend.kitInstalled ? qsTr("Installed") : qsTr("Optional")
            }
        }
        SettingsRow {
            icon: "mic"
            title: qsTr("Dictation")
            description: backend.canDictate ? qsTr("Superwhisper: press %1 in the message box.").arg(mod + "D")
                       : Mac.macOS || isWindows ? "" : qsTr("Install Superwhisper to talk instead of type.")
            extra: Flow {
                visible: !backend.canDictate && (Mac.macOS || isWindows)
                width: parent ? parent.width : 300
                spacing: 4
                Text { text: qsTr("In the message box, press"); color: theme.text2; font: Mac.font.callout; height: 18; verticalAlignment: Text.AlignVCenter }
                // The system's own dictation: Fn twice on a Mac, Win+H on Windows.
                MacKeycap { visible: !isWindows; text: "fn"; small: true }
                Text { visible: !isWindows; text: qsTr("twice to talk instead of type."); color: theme.text2; font: Mac.font.callout; height: 18; verticalAlignment: Text.AlignVCenter }
                MacKeycap { visible: isWindows; text: "Win"; small: true }
                MacKeycap { visible: isWindows; text: "H"; small: true }
                Text { visible: isWindows; text: qsTr("to talk instead of type."); color: theme.text2; font: Mac.font.callout; height: 18; verticalAlignment: Text.AlignVCenter }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: backend.canDictate ? "Superwhisper" : isWindows ? qsTr("Windows dictation") : Mac.macOS ? qsTr("Mac dictation") : qsTr("Not set up")
                color: theme.text2
                font: Mac.font.callout
            }
        }
        SettingsRow {
            icon: "folder"
            title: qsTr("Chats are kept in")
            description: backend.displayDataDirectory
            monoDescription: true
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: pane.dataUrl.length > 0
                size: "small"
                text: isWindows ? qsTr("Show in File Explorer") : Mac.macOS ? qsTr("Show in Finder") : qsTr("Open Folder")
                onClicked: Qt.openUrlExternally(pane.dataUrl)
            }
        }
    }
}
