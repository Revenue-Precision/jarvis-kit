import QtQuick
import QtQuick.Controls.Basic

// A drop-down in the app's own style: the same box as a text field, and a
// floating list with soft elevation.
ComboBox {
    id: select
    // The open list can be wider than the box.
    property int menuWidth: width
    implicitHeight: theme.controlHeight
    font.pixelSize: theme.textMd

    function labelFor(m) {
        if (select.textRole.length > 0) {
            const value = m[select.textRole]
            return value !== undefined ? value : (m.modelData ? m.modelData[select.textRole] : "")
        }
        return m.modelData
    }

    contentItem: Text {
        leftPadding: theme.sp(8)
        rightPadding: theme.sp(20)
        text: select.displayText
        font: select.font
        color: theme.strong
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: IconGlyph {
        x: select.width - width - 10
        y: (select.height - height) / 2
        name: "down"
        size: 12
        color: theme.subtle
    }
    background: Rectangle {
        radius: theme.radius
        color: select.hovered || select.popup.visible ? theme.surface2 : theme.surface
        border.color: select.popup.visible ? theme.accentBorder : select.hovered ? theme.borderStrong : theme.border
        FocusRing { target: select; visible: select.visualFocus }
    }
    delegate: ItemDelegate {
        id: option
        required property var model
        required property int index
        width: select.menuWidth - 8
        height: theme.rowHeight - 2
        highlighted: select.highlightedIndex === index
        contentItem: Text {
            text: select.labelFor(option.model)
            color: option.highlighted || select.currentIndex === option.index ? theme.strong : theme.foreground
            font: select.font
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: theme.radiusSm + 1
            color: option.highlighted ? theme.selection : "transparent"
        }
    }
    popup: Popup {
        y: select.height + 4
        width: select.menuWidth
        implicitHeight: Math.min(contentItem.implicitHeight + theme.sp(6), 320)
        padding: theme.sp(4)
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: select.popup.visible ? select.delegateModel : null
            currentIndex: select.highlightedIndex
            ScrollIndicator.vertical: ScrollIndicator {}
        }
        background: Rectangle {
            color: theme.elevated
            radius: theme.radius + 2
            border.color: theme.borderStrong
            Shadow { radius: parent.radius }
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90 } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 70 } }
    }
}
