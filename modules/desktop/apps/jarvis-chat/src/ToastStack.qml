import QtQuick
import QtQuick.Layouts

// Toasts that slide in from the right and stack, newest on top, like a game's
// "quest complete" banners: a coloured kicker, a title, a line of detail.
// They go after a few seconds (failures stay longer), wait while the pointer
// is over them, and open what they're about when clicked.
Item {
    id: root
    signal opened(var action)
    readonly property int maxShown: 4

    // From Activity: {kicker, title, detail, tone, action, quiet}.
    function push(n) {
        if (n.quiet && !n.force) return
        model.insert(0, {
            kicker: n.kicker || "",
            title: n.title || "",
            detail: n.detail || "",
            tone: n.tone || "info",
            actionType: (n.action || {}).type || "none",
            actionTarget: (n.action || {}).target || "",
            life: n.tone === "bad" ? 10000 : 6000
        })
        while (model.count > maxShown) model.remove(model.count - 1)
    }
    // The app's own messages (an error, or that something worked).
    function message(text, good) {
        push({ kicker: good ? qsTr("Done") : qsTr("Problem"), title: text, tone: good ? "good" : "bad", force: true })
    }
    function toneColor(tone) {
        return tone === "good" ? theme.good : tone === "bad" ? theme.danger : tone === "warn" ? theme.warn
             : tone === "accent" ? theme.accent : theme.info
    }

    width: 320
    height: stack.contentHeight

    ListModel { id: model }

    ListView {
        id: stack
        anchors.fill: parent
        model: model
        spacing: theme.sp(6)
        interactive: false
        height: contentHeight

        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "x"; from: 380; to: 0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
            }
        }
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "x"; to: 380; duration: 140; easing.type: Easing.InCubic }
                NumberAnimation { property: "opacity"; to: 0; duration: 140 }
            }
        }
        displaced: Transition { NumberAnimation { property: "y"; duration: 140; easing.type: Easing.OutCubic } }

        delegate: Rectangle {
            id: toast
            required property int index
            required property string kicker
            required property string title
            required property string detail
            required property string tone
            required property string actionType
            required property string actionTarget
            required property int life
            readonly property color toneColor: root.toneColor(tone)

            width: root.width
            height: content.implicitHeight + theme.sp(20)
            radius: theme.radiusLg
            color: theme.elevated
            border.color: theme.borderStrong

            Shadow { radius: toast.radius }
            // Time left, as a hairline that runs out along the bottom edge.
            Rectangle {
                id: lifeBar
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 1
                x: toast.radius / 2
                height: 1
                width: toast.width - toast.radius
                color: Qt.alpha(toast.toneColor, 0.45)
                NumberAnimation on width {
                    id: drain
                    from: toast.width - toast.radius
                    to: 0
                    duration: toast.life
                    paused: hover.hovered
                    onFinished: if (toast.index >= 0) model.remove(toast.index)
                }
            }

            ColumnLayout {
                id: content
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: theme.sp(12)
                anchors.rightMargin: theme.sp(24)
                anchors.topMargin: theme.sp(8)
                spacing: 3
                RowLayout {
                    spacing: theme.sp(6)
                    Rectangle { width: 6; height: 6; radius: 3; color: toast.toneColor }
                    Text {
                        text: toast.kicker
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        font.weight: Font.DemiBold
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: toast.title
                    color: theme.strong
                    font.pixelSize: theme.textMd
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: toast.detail.length > 0
                    text: toast.detail
                    color: theme.muted
                    font.pixelSize: theme.textSm
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            IconGlyph {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: theme.sp(8)
                name: "x"
                size: 12
                color: closeHover.hovered ? theme.strong : theme.subtle
                HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: model.remove(toast.index) }
            }

            HoverHandler { id: hover; cursorShape: toast.actionType !== "none" ? Qt.PointingHandCursor : Qt.ArrowCursor }
            TapHandler {
                onTapped: {
                    if (toast.actionType !== "none")
                        root.opened({ type: toast.actionType, target: toast.actionTarget })
                    model.remove(toast.index)
                }
            }
        }
    }
}
