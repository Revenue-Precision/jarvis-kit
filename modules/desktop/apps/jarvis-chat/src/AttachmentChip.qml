import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A file going along with a message, shown by its name.
// Mac (SPEC 4.2): 28 tall, radius 6, fillSubtle, no border.
// In a message that was sent (`sent`), a click opens the file (a picture in
// Preview, anything else in what the system opens it with) and a picture shows
// small instead of by its name. A file that has since been moved or deleted is
// greyed, and clicking it says so.
Rectangle {
    id: chip
    property string path
    property bool removable: false
    property bool sent: false
    signal removed()

    readonly property string name: backend.fileName(path)
    // Looked at when the row is made; a click looks again.
    readonly property bool there: !sent || backend.fileExists(path)
    // A picture's own size; it is shown at most 240 by 180 and never enlarged.
    readonly property size natural: sent && there ? backend.imageSize(path) : Qt.size(0, 0)
    readonly property real fit: natural.width > 0 && natural.height > 0
                                ? Math.min(1, 240 / natural.width, 180 / natural.height) : 0
    readonly property bool picture: fit > 0 && thumb.status !== Image.Error
    function open() { if (sent) backend.openFile(path) }

    implicitWidth: picture ? thumb.width : chipRow.implicitWidth + (isMac ? 16 : theme.sp(12))
    implicitHeight: picture ? thumb.height : isMac ? 28 : theme.controlHeightSm
    radius: isMac ? 6 : theme.radiusSm
    color: picture && thumb.status === Image.Ready ? "transparent" : isMac ? theme.fillSubtle : theme.surface
    border.color: isMac ? "transparent" : theme.border
    border.width: isMac || picture ? 0 : 1
    opacity: there ? 1 : 0.55

    Accessible.role: sent ? Accessible.Button : Accessible.StaticText
    Accessible.name: name
    Accessible.description: !sent ? "" : there ? qsTr("Open the file") : qsTr("This file was moved or deleted")
    Accessible.onPressAction: chip.open()

    // The picture itself, decoded at twice the size it shows at (sharp on a Retina screen).
    Image {
        id: thumb
        visible: chip.picture
        source: chip.fit > 0 ? backend.fileUrl(chip.path) : ""
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectFit
        sourceSize.width: Math.round(chip.natural.width * Math.min(1, chip.fit * 2))
        sourceSize.height: Math.round(chip.natural.height * Math.min(1, chip.fit * 2))
        width: Math.max(1, Math.round(chip.natural.width * chip.fit))
        height: Math.max(1, Math.round(chip.natural.height * chip.fit))
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: isMac ? theme.separator : theme.border
        }
    }

    RowLayout {
        id: chipRow
        visible: !chip.picture
        anchors.centerIn: parent
        spacing: isMac ? 6 : theme.sp(4)
        IconGlyph { name: isMac ? "doc" : "file"; size: 13; color: isMac ? theme.text2 : theme.muted }
        Text {
            text: chip.name
            color: isMac ? theme.text : theme.foreground
            font.pixelSize: isMac ? 12 : theme.textSm
            font.strikeout: !chip.there
            elide: Text.ElideMiddle
            Layout.maximumWidth: 220
        }
        IconGlyph {
            visible: chip.removable
            name: isMac ? "x" : "close"; size: 12
            color: closeHover.hovered ? (isMac ? theme.text : theme.strong) : (isMac ? theme.text3 : theme.muted)
            HoverHandler { id: closeHover; cursorShape: isMac ? Qt.ArrowCursor : Qt.PointingHandCursor }
            TapHandler { onTapped: chip.removed() }
        }
    }

    HoverHandler { id: chipHover; enabled: chip.sent; cursorShape: isMac ? Qt.ArrowCursor : Qt.PointingHandCursor }
    TapHandler { enabled: chip.sent; onTapped: chip.open() }
    ToolTip.visible: chip.sent && chipHover.hovered
    ToolTip.delay: 600
    ToolTip.text: chip.there ? qsTr("Open %1").arg(chip.name) : qsTr("%1 was moved or deleted").arg(chip.name)
}
