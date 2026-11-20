import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The empty chat: a hello and four things to try.
Item {
    id: root
    signal promptChosen(string text, bool sendNow)

    readonly property var examples: [
        { icon: "chat", title: qsTr("What's on my calendar today?"), send: true },
        { icon: "chat", title: qsTr("Summarise my unread emails"), send: true },
        { icon: "chat", title: qsTr("What are my agents working on?"), send: true },
        { icon: "chat", title: qsTr("Help me write a reply to…"), send: false },
    ]

    Flickable {
        anchors.fill: parent
        contentHeight: Math.max(height, column.implicitHeight + 48)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
            id: column
            width: Math.min(680, root.width - 48)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(24, (parent.height - implicitHeight) / 2 - 20)
            spacing: 14

            JarvisMark { size: 56; Layout.alignment: Qt.AlignHCenter }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                text: qsTr("Hi, I'm Jarvis")
                color: theme.strong
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Ask me anything. I can check your calendar and email, keep an eye on your agents, and work with the files in %1.").arg(backend.displayFolder)
                color: theme.foreground
                font.pixelSize: 14
                wrapMode: Text.Wrap
                lineHeight: 1.25
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 8
                visible: !backend.claudeFound
                implicitHeight: missing.implicitHeight + 24
                radius: theme.radius
                color: Qt.alpha(theme.danger, 0.12)
                border.color: Qt.alpha(theme.danger, 0.5)
                Text {
                    id: missing
                    anchors.centerIn: parent
                    width: parent.width - 28
                    text: qsTr("Claude Code isn't installed, so Jarvis can't answer yet. Install it (the claude command), sign in once in a terminal, then open this app again.")
                    color: theme.strong
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 18
                columns: root.width > 620 ? 2 : 1
                rowSpacing: 10
                columnSpacing: 10

                Repeater {
                    model: root.examples
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        radius: theme.radius
                        color: cardHover.hovered ? theme.selection : theme.surface
                        border.color: cardHover.hovered ? Qt.alpha(theme.accent, 0.5) : Qt.alpha(theme.selection, 0.9)
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12
                            Text {
                                Layout.fillWidth: true
                                text: card.modelData.title
                                color: theme.strong
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            IconGlyph { name: "right"; color: cardHover.hovered ? theme.accent : theme.muted; size: 16 }
                        }
                        HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            enabled: backend.claudeFound && !backend.busy
                            onTapped: root.promptChosen(card.modelData.title.replace(/…$/, " "), card.modelData.send)
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 14
                text: qsTr("Press ? for keyboard shortcuts when you're not typing, or F1 any time.")
                color: theme.muted
                font.pixelSize: 12
            }
        }
    }
}
