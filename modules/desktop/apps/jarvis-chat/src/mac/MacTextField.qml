import QtQuick
import ".."
import "."

// A Mac text field: 28 tall, radius 7, a hairline border, and the accent ring
// when focused. An optional leading symbol and a trailing clear button.
//     MacTextField { placeholderText: "Add a task for tonight…"; onAccepted: kit.addToNight(text) }
FocusScope {
    id: root
    property alias text: input.text
    property alias input: input
    property string placeholderText: ""
    property string icon: ""             // a leading symbol ("search")
    property bool clearButton: false     // an ⓧ when there is text
    property bool small: false
    property alias echoMode: input.echoMode
    property alias readOnly: input.readOnly
    property alias validator: input.validator
    property font font: small ? Mac.font.callout : Mac.font.body
    signal accepted()
    signal escapePressed()

    function selectAll() { input.selectAll() }
    function clear() { input.text = "" }

    implicitWidth: 200
    implicitHeight: small ? 24 : Mac.size.field
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.5

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: Mac.radius.field + 3
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: input.activeFocus
    }
    Rectangle {
        anchors.fill: parent
        radius: root.small ? Mac.radius.row : Mac.radius.field
        color: theme.dark ? Qt.rgba(1, 1, 1, 0.06) : theme.surface
        border.width: 1
        border.color: input.activeFocus ? theme.accent : theme.borderStrong
    }
    Row {
        id: lead
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        visible: root.icon.length > 0
        IconGlyph { name: root.icon; size: 14; color: theme.text3 }
    }
    TextInput {
        id: input
        anchors.left: lead.visible ? lead.right : parent.left
        anchors.leftMargin: lead.visible ? 6 : 8
        anchors.right: clear.visible ? clear.left : parent.right
        anchors.rightMargin: clear.visible ? 4 : 8
        anchors.verticalCenter: parent.verticalCenter
        focus: true
        Accessible.role: Accessible.EditableText
        Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
        Accessible.name: root.placeholderText
        Accessible.searchEdit: root.icon === "search"
        Accessible.passwordEdit: echoMode === TextInput.Password
        color: theme.text
        selectionColor: theme.accentSubtle
        selectedTextColor: theme.text
        font: root.font
        clip: true
        onAccepted: root.accepted()
        Keys.onEscapePressed: (event) => { event.accepted = false; root.escapePressed() }
        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text.length === 0 && !input.preeditText
            text: root.placeholderText
            color: theme.text3
            font: root.font
            elide: Text.ElideRight
        }
    }
    Item {
        id: clear
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        visible: root.clearButton && input.text.length > 0
        Accessible.role: Accessible.Button
        Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
        Accessible.name: qsTr("Clear")
        Accessible.onPressAction: { input.text = ""; input.forceActiveFocus() }
        Rectangle { anchors.fill: parent; radius: 8; color: theme.text3 }
        IconGlyph { anchors.centerIn: parent; name: "x"; size: 10; lineWidth: 2.4; color: theme.dark ? "#1E1E1E" : "#FFFFFF" }
        TapHandler { onTapped: { input.text = ""; input.forceActiveFocus() } }
    }
}
