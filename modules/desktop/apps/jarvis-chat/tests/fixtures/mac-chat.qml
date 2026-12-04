// The Mac chat's parts in one window, for macChatFoldsStepsAndFloatsTheComposer
// (jarvis-chat_tests.cpp); loaded as qrc:/ChatTest.qml so the imports resolve.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "qrc:/"
import "qrc:/chat"
import "qrc:/chat/ChatText.js" as ChatText
ApplicationWindow {
    id: win
    width: 1040; height: 748; visible: true
    readonly property real composerHeight: ChatLayout.composerHeight
    readonly property bool welcomeShown: ChatLayout.welcomeShown
    function showView(v) {}
    function rows() {
        const found = []
        const kids = messages.contentItem.children
        for (let i = 0; i < kids.length; ++i)
            if (kids[i].index !== undefined && kids[i].kind !== undefined) found.push(kids[i])
        return found.sort((a, b) => a.index - b.index)
    }
    // A row by its place in backend.entries; -1 when the list has no row for it (a
    // step of a folded run on a Mac isn't in the list at all).
    function entryRow(r) { return r.model && r.model.sourceRow !== undefined ? r.model.sourceRow : r.index }
    function rowHeight(i) { for (const r of rows()) if (entryRow(r) === i) return r.height; return -1 }
    function rowCount() { return rows().length }
    readonly property var helpers: [
        ChatText.languageName("css", "Code"), ChatText.languageName("py", "Code"), ChatText.languageName("", "Code"),
        ChatText.splitStep("Reading src/Pricing.css").join("|"), ChatText.splitStep("Searching files…").join("|"),
        ChatText.splitStep("Searching the web for “grid”").join("|"),
        ChatText.highlight(".plans { gap: 16px; }", "css", { keyword: "#k", property: "#p", number: "#n",
                           string: "#s", selector: "#e", comment: "#c" }),
        ChatText.blocks("Hi\n\n- a\n- b\n\n1. c").map(b => b.type + ":" + b.text).join(","),
        ChatText.inline("**b** `c` [l](example.com/a) end", { mono: "M", codeSize: 12, codeBackground: "#eee", link: "#00f" })
    ]
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            WelcomePane { objectName: "welcome"; anchors.fill: parent; visible: backend.entries.count === 0 }
            MessageList { id: messages; objectName: "messages"; anchors.fill: parent; visible: backend.entries.count > 0 }
        }
        Composer { id: composer; objectName: "composer"; Layout.fillWidth: true }
    }
}
