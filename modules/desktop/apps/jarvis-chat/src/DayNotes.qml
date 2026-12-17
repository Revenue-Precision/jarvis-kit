import QtQuick
import QtQuick.Layouts

// What people said about one day, and how they say it: a note that judges
// nothing, or (judge) whether it worked. "Not fixed" asks what is still wrong.
Column {
    id: root
    property string project
    property var day: ({})
    property bool judge: false
    property bool quiet: false   // the "Add a note" button is drawn by whoever holds this
    property string saying: ""   // "", "note" or "notfixed"
    spacing: theme.sp(4)
    topPadding: theme.sp(2)

    function save() {
        const ok = saying === "note" ? kit.noteBetter(project, day.date, field.text)
                                     : kit.answerBetter(project, day.date, false, field.text)
        if (ok) { saying = ""; field.clear() }
    }
    function say(what) { saying = what; field.forceActiveFocus() }

    Repeater {
        model: root.day.notes || []
        Text {
            required property var modelData
            width: root.width
            text: "“" + modelData.text + "”  " + modelData.by + ", " + new Date(modelData.at.replace(" ", "T")).toLocaleString(Qt.locale(translator.language), "d MMM, HH:mm")
            color: theme.text
            font.pixelSize: theme.textMd
            wrapMode: Text.Wrap
        }
    }
    RowLayout {
        visible: !root.quiet || root.saying.length > 0
        width: parent.width
        spacing: theme.sp(6)
        ActionButton {
            visible: root.judge && !root.saying
            small: true; primary: false
            enabled: !kit.betterBusy
            text: qsTr("It worked")
            onClicked: kit.answerBetter(root.project, root.day.date, true)
        }
        ActionButton {
            visible: root.judge && !root.saying
            small: true; primary: false
            enabled: !kit.betterBusy
            text: qsTr("Not fixed")
            onClicked: root.say("notfixed")
        }
        ActionButton {
            visible: !root.saying
            small: true; primary: false
            enabled: !kit.betterBusy
            text: qsTr("Add a note")
            onClicked: root.say("note")
        }
        Field {
            id: field
            visible: root.saying.length > 0
            Layout.fillWidth: true
            maximumLength: 390
            placeholderText: root.saying === "note" ? qsTr("What should change, or what did you see?") : qsTr("What's still wrong?")
            onAccepted: send.clicked()
            Keys.onEscapePressed: root.saying = ""
        }
        ActionButton {
            id: send
            visible: root.saying.length > 0
            small: true
            enabled: !kit.betterBusy && (root.saying !== "note" || field.text.trim().length > 0)
            text: qsTr("Save")
            onClicked: if (enabled) root.save()
        }
        Item { visible: !root.saying; Layout.fillWidth: true }
    }
}
