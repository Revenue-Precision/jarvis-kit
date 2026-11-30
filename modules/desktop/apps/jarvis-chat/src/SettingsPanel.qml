import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The few things worth setting: where Jarvis works, the language, reading
// aloud; and whether everything Jarvis needs is there.
Popup {
    id: root
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(520, parent.width - 48)
    modal: true
    focus: true
    padding: 24
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
    background: Rectangle {
        color: theme.surface
        radius: theme.radius
        border.color: theme.selection
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 18

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: qsTr("Settings")
                color: theme.strong
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            IconGlyph {
                name: "close"; size: 16
                color: closeHover.hovered ? theme.strong : theme.muted
                HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.close() }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { text: qsTr("Working folder"); color: theme.strong; font.pixelSize: 14; font.weight: Font.Medium }
            Text {
                Layout.fillWidth: true
                text: qsTr("Jarvis reads and writes files here. New chats start in this folder.")
                color: theme.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: Math.min(6, theme.radius)
                    color: theme.background
                    border.color: theme.selection
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        IconGlyph { name: "folder"; size: 14; color: theme.muted }
                        Text {
                            Layout.fillWidth: true
                            text: backend.workingFolder
                            color: theme.foreground
                            font.pixelSize: 13
                            elide: Text.ElideMiddle
                        }
                    }
                }
                Button {
                    text: qsTr("Change…")
                    onClicked: backend.pickFolder()
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.selection }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Text {
                Layout.fillWidth: true
                text: qsTr("Language")
                color: theme.strong
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            ComboBox {
                id: language
                Layout.preferredWidth: 200
                font.pixelSize: 13
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: qsTr("Automatic"), value: "auto" },
                    { text: "English", value: "en" },
                    { text: "Português", value: "pt" },
                ]
                currentIndex: Math.max(0, indexOfValue(translator.choice))
                onActivated: translator.choose(currentValue)
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.selection }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: qsTr("Read replies aloud"); color: theme.strong; font.pixelSize: 14; font.weight: Font.Medium }
                Text {
                    Layout.fillWidth: true
                    text: backend.canReadAloud ? qsTr("Jarvis speaks each reply when it's done.")
                                               : qsTr("Needs the say command in ~/.local/bin (part of the Jarvis kit).")
                    color: theme.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
            Switch {
                enabled: backend.canReadAloud
                checked: backend.readAloud
                onToggled: backend.readAloud = checked
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.selection }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 8
            Text { Layout.alignment: Qt.AlignTop; text: qsTr("Claude Code"); color: theme.muted; font.pixelSize: 12 }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: !backend.claudeFound ? qsTr("Not installed (start a new chat to install it)")
                        : backend.authState === "signedOut" ? qsTr("Installed, not signed in")
                        : backend.authState === "checking" ? qsTr("Checking…")
                        : backend.account.length > 0 ? qsTr("Ready, signed in as %1").arg(backend.account)
                        : qsTr("Ready")
                    color: backend.ready ? theme.foreground : theme.danger
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                ActionButton {
                    visible: backend.claudeFound && backend.authState === "signedOut"
                    enabled: !backend.signingIn
                    text: backend.signingIn ? qsTr("Waiting for the browser…") : qsTr("Sign in")
                    onClicked: backend.signIn()
                }
            }
            Text { Layout.alignment: Qt.AlignTop; text: qsTr("Jarvis kit"); color: theme.muted; font.pixelSize: 12 }
            Text {
                Layout.fillWidth: true
                text: backend.kitInstalled ? qsTr("Installed: calendar, email and agents")
                    : isMac ? qsTr("Not on this Mac yet (optional: it adds calendar, email, agents and the voice keys). To add it, run ./install-mac.sh in the jarvis-kit folder.")
                    : qsTr("Not installed (optional: it adds calendar, email and agents)")
                color: theme.foreground
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Text { Layout.alignment: Qt.AlignTop; text: qsTr("Dictation"); color: theme.muted; font.pixelSize: 12 }
            Text {
                Layout.fillWidth: true
                text: backend.canDictate ? qsTr("Superwhisper (%1)").arg(mod + "D")
                    : isMac ? qsTr("Use the Mac's own dictation: in the message box, press the Fn (globe) key twice.")
                    : qsTr("Install Superwhisper to talk instead of type")
                color: theme.foreground
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Text { Layout.alignment: Qt.AlignTop; text: qsTr("Chats are kept in"); color: theme.muted; font.pixelSize: 12 }
            Text {
                Layout.fillWidth: true
                text: backend.displayDataDirectory
                color: theme.foreground
                font.pixelSize: 12
                elide: Text.ElideMiddle
            }
        }
    }
}
