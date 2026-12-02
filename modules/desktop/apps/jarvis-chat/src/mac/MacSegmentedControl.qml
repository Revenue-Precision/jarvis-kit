import QtQuick
import "."

// A Mac segmented control: 24 tall, a 20 pt thumb (radius 5 inside 7).
//     MacSegmentedControl { model: ["Map", "Cards", "List"]; currentIndex: 0
//                           onActivated: (i) => page.mode = ["map", "cards", "list"][i] }
Item {
    id: root
    property var model: []
    property int currentIndex: 0
    signal activated(int index)

    implicitHeight: Mac.size.segmented
    implicitWidth: row.implicitWidth + 4
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.PageTabList
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.focusable: true
    Keys.onLeftPressed: if (currentIndex > 0) { currentIndex--; activated(currentIndex) }
    Keys.onRightPressed: if (currentIndex < model.length - 1) { currentIndex++; activated(currentIndex) }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: 10
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: root.activeFocus
    }
    Rectangle {
        anchors.fill: parent
        radius: 7
        color: theme.fillSubtle
    }
    Row {
        id: row
        x: 2
        y: 2
        spacing: 2
        Repeater {
            model: root.model
            Item {
                id: segment
                required property var modelData
                required property int index
                readonly property bool selected: root.currentIndex === index
                width: label.implicitWidth + 20
                height: 20
                Accessible.role: Accessible.PageTab
                Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
                Accessible.name: label.text
                Accessible.selected: selected
                Accessible.onPressAction: {
                    root.currentIndex = segment.index
                    root.activated(segment.index)
                }
                // the thumb's shadow (light) and the thumb
                Rectangle {
                    visible: segment.selected && !theme.dark
                    anchors.fill: parent
                    anchors.topMargin: 1
                    anchors.bottomMargin: -1
                    radius: 5
                    color: Qt.rgba(0, 0, 0, 0.10)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: segment.selected ? theme.segmentThumb : hover.hovered ? theme.fillHover : "transparent"
                    border.width: segment.selected && !theme.dark ? 0.5 : 0
                    border.color: Qt.rgba(0, 0, 0, 0.06)
                }
                // a hairline between two unselected segments
                Rectangle {
                    visible: segment.index > 0 && !segment.selected && root.currentIndex !== segment.index - 1
                    x: -1.5
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 12
                    color: theme.separator
                }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: typeof segment.modelData === "string" ? segment.modelData : segment.modelData.text
                    color: theme.text
                    font: Mac.font.calloutMedium
                }
                HoverHandler { id: hover }
                TapHandler {
                    onTapped: {
                        root.currentIndex = segment.index
                        root.activated(segment.index)
                    }
                }
            }
        }
    }
}
