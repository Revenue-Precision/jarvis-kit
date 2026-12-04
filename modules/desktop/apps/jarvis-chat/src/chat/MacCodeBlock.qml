import QtQuick
import QtQuick.Controls
import ".."
import "../mac"
import "."
import "ChatText.js" as ChatText

// A fenced code block on a Mac (SPEC 4.2): codeBackground, radius 8, a hairline
// inside; a 32 pt header with the language in Title Case and a quiet Copy
// ("Copied ✓" for 1.5 s); muted syntax colours in SF Mono 12.5 / 19. Long
// lines scroll sideways and never wrap.
Rectangle {
    id: root
    property string code
    property string language
    property bool copied: false

    implicitHeight: 32 + 2 + Math.max(19, codeText.contentHeight) + 12
    radius: Mac.radius.code
    color: theme.codeBackground
    border.width: 1
    border.color: theme.codeBorder

    readonly property var syntax: ({
        keyword: Qt.color(theme.synKeyword).toString(), property: Qt.color(theme.synProperty).toString(),
        number: Qt.color(theme.synNumber).toString(), string: Qt.color(theme.synString).toString(),
        selector: Qt.color(theme.synSelector).toString(), comment: Qt.color(theme.synComment).toString()
    })

    Text {
        x: 12
        height: 32
        verticalAlignment: Text.AlignVCenter
        text: ChatText.languageName(root.language, qsTr("Code"))
        color: theme.text2
        font: Mac.font.calloutMedium
    }
    ChatQuietButton {
        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 4
        icon: root.copied ? "check" : "copy"
        text: root.copied ? qsTr("Copied") : qsTr("Copy")
        font: Mac.font.callout
        textColor: theme.text2
        onClicked: {
            backend.copyText(root.code)
            root.copied = true
            copiedTimer.restart()
        }
        Timer { id: copiedTimer; interval: 1500; onTriggered: root.copied = false }
    }

    Flickable {
        id: scroller
        x: 1
        y: 34
        width: parent.width - 2
        height: codeText.contentHeight + 12
        contentWidth: codeText.contentWidth + 28
        contentHeight: height
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        ScrollBar.horizontal: ScrollBar { policy: scroller.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        TextEdit {
            id: codeText
            x: 13
            width: Math.max(scroller.width - 28, contentWidth)
            text: "<pre style=\"margin:0; line-height:19px; font-family:'" + Mac.font.code.family + "'\">"
                  + ChatText.highlight(root.code, root.language, root.syntax) + "</pre>"
            textFormat: TextEdit.RichText
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.NoWrap
            color: theme.text
            selectionColor: Qt.alpha(theme.accent, 0.3)
            selectedTextColor: theme.text
            font: Mac.font.code
        }
    }
}
