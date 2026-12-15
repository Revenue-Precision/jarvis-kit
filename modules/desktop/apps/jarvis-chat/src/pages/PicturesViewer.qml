import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../mac"

// Full-canvas picture viewer, non-destructive mask editor, and editOf version strip.
Item {
    id: root
    property var chain: []
    property int chainIndex: 0
    property bool editMode: false
    property bool eraser: false
    property real brushRadius: 24
    property bool holdOriginal: false
    property bool splitCompare: false
    property real splitPosition: 0.5

    // Recorded strokes in normalized [0..1] image coordinates so display and export match 1:1.
    // Each stroke: { eraser: bool, radiusNorm: real, points: [{x, y}, ...] }
    property var strokes: []
    property var activeStroke: null
    property real cursorX: -100
    property real cursorY: -100
    property bool pointerInCanvas: false

    signal closed()
    signal useAsReference(var item)
    signal moreLikeThis(var item)

    readonly property var current: chain.length > 0 && chainIndex >= 0 && chainIndex < chain.length ? chain[chainIndex] : null
    readonly property var original: chain.length > 0 ? chain[0] : null
    readonly property bool hasVersions: chain.length > 1
    readonly property bool canCompare: hasVersions && chainIndex > 0 && !editMode
    readonly property bool narrow: width < 820

    readonly property color vBg: isMac ? theme.background : theme.background
    readonly property color vSurface: isMac ? theme.surfaceRaised : theme.surface
    readonly property color vText: isMac ? theme.text : theme.strong
    readonly property color vText2: isMac ? theme.text2 : theme.muted
    readonly property color vText3: isMac ? theme.text3 : theme.subtle
    readonly property color vSep: isMac ? theme.separator : theme.border
    readonly property color vHover: isMac ? theme.fillHover : theme.hover
    readonly property color vSelected: isMac ? theme.fillSelected : theme.selection
    readonly property color vAccentFg: isMac ? theme.onAccent : theme.accentForeground
    readonly property color vDanger: isMac ? theme.dangerText : theme.danger

    function openImage(item) {
        if (!item) return
        const c = pictures.versionChain(item.filename)
        chain = c.length > 0 ? c : [item]
        const idx = chain.findIndex(v => v.filename === item.filename)
        chainIndex = idx >= 0 ? idx : chain.length - 1
        editMode = false
        splitCompare = false
        holdOriginal = false
        clearMask()
        editInput.text = ""
        visible = true
    }

    function openForEdit(item, demoStrokes) {
        openImage(item)
        editMode = true
        if (demoStrokes && demoStrokes.length > 0) {
            strokes = demoStrokes
            maskCanvas.requestPaint()
        }
    }

    function clearMask() {
        strokes = []
        activeStroke = null
        maskCanvas.requestPaint()
    }

    function applyEdit() {
        if (!current) return
        const instr = editInput.text.trim()
        if (instr.length === 0) return
        if (strokes.length === 0) {
            pictures.editImage(current.filename, instr, "")
            return
        }
        // Render clean white-on-black mask on exportCanvas and submit
        exportCanvas.pendingFilename = current.filename
        exportCanvas.pendingInstruction = instr
        exportCanvas.requestPaint()
    }

    Connections {
        target: pictures
        function onEditFinished(newImg) {
            if (!root.visible || !newImg) return
            const c = pictures.versionChain(newImg.filename)
            root.chain = c.length > 0 ? c : [newImg]
            const idx = root.chain.findIndex(v => v.filename === newImg.filename)
            root.chainIndex = idx >= 0 ? idx : root.chain.length - 1
            root.editMode = false
            root.clearMask()
            editInput.text = ""
        }
    }

    // Backdrop (opaque darkroom canvas so background thumbnails never ghost through)
    Rectangle {
        anchors.fill: parent
        color: root.vBg
    }
    TapHandler {}

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top bar
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 16
                spacing: 12

                Text {
                    text: {
                        if (!root.current) return ""
                        if (!root.hasVersions) return root.current.filename
                        const lbl = root.chainIndex === 0 ? qsTr("Original") : qsTr("Edit %1").arg(root.chainIndex)
                        return lbl + "  ·  " + qsTr("%1 versions").arg(root.chain.length)
                    }
                    color: root.vText2
                    font.family: monoFont
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                Item { Layout.fillWidth: true }

                // Close button
                Item {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: closeRow.implicitWidth + 16
                    Rectangle {
                        anchors.fill: parent
                        radius: 7
                        color: closeHover.hovered ? root.vHover : "transparent"
                    }
                    Row {
                        id: closeRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Close")
                            color: closeHover.hovered ? root.vText : root.vText2
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                        IconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            name: isMac ? "x" : "close"
                            size: 13
                            color: closeHover.hovered ? root.vText : root.vText2
                        }
                    }
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.closed() }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.vSep
            }
        }

        // Main stage + inspector
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: root.narrow ? 1 : 2
            columnSpacing: 0
            rowSpacing: 0

            // Photograph stage
            Item {
                id: stageArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // Exact aspect-fitted frame around the displayed image
                readonly property real pad: 24
                readonly property real availW: Math.max(120, width - pad * 2)
                readonly property real availH: Math.max(120, height - pad * 2)
                readonly property real imgRatio: {
                    if (mainImg.sourceSize.width > 0 && mainImg.sourceSize.height > 0)
                        return mainImg.sourceSize.width / mainImg.sourceSize.height
                    if (root.current && root.current.width > 0 && root.current.height > 0)
                        return root.current.width / root.current.height
                    return 16 / 9
                }
                readonly property real fittedW: availW / availH > imgRatio ? availH * imgRatio : availW
                readonly property real fittedH: availW / availH > imgRatio ? availH : availW / imgRatio

                Item {
                    id: frame
                    anchors.centerIn: parent
                    width: Math.max(1, Math.round(stageArea.fittedW))
                    height: Math.max(1, Math.round(stageArea.fittedH))

                    Image {
                        id: mainImg
                        anchors.fill: parent
                        source: root.current
                                ? (root.holdOriginal && root.canCompare && root.original ? root.original.url : root.current.url)
                                : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                    }

                    // Before/After split overlay (Original clipped to left of splitPosition)
                    Item {
                        visible: root.splitCompare && root.canCompare
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        width: Math.round(frame.width * root.splitPosition)
                        clip: true

                        Image {
                            x: 0
                            y: 0
                            width: frame.width
                            height: frame.height
                            source: root.original ? root.original.url : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                        }
                        Rectangle {
                            x: 10
                            y: 10
                            width: origLbl.implicitWidth + 12
                            height: 22
                            radius: 5
                            color: Qt.rgba(0, 0, 0, 0.62)
                            Text {
                                id: origLbl
                                anchors.centerIn: parent
                                text: qsTr("Original")
                                color: "#FFFFFF"
                                font.family: monoFont
                                font.pixelSize: 11
                            }
                        }
                    }

                    // Split divider & drag handle
                    Item {
                        visible: root.splitCompare && root.canCompare
                        x: Math.round(frame.width * root.splitPosition) - 14
                        y: 0
                        width: 28
                        height: frame.height
                        z: 6

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 2
                            height: parent.height
                            color: "#FFFFFF"
                            opacity: 0.92
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            radius: 13
                            color: "#FFFFFF"
                            border.width: 1
                            border.color: Qt.rgba(0, 0, 0, 0.25)
                            Text {
                                anchors.centerIn: parent
                                text: "↔"
                                color: "#1D1D1F"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.SplitHCursor
                            onPositionChanged: (mouse) => {
                                const pt = mapToItem(frame, mouse.x, mouse.y)
                                root.splitPosition = Math.max(0.05, Math.min(0.95, pt.x / Math.max(1, frame.width)))
                            }
                        }
                    }

                    // Interactive Mask Paint Canvas (Edit mode)
                    Canvas {
                        id: maskCanvas
                        objectName: "picturesMaskCanvas"
                        visible: root.editMode
                        anchors.fill: parent
                        z: 5
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            const list = root.activeStroke ? root.strokes.concat([root.activeStroke]) : root.strokes
                            if (list.length === 0) return
                            const c = Qt.color(theme.accent)
                            const strokeRgba = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.46)"
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            for (let i = 0; i < list.length; ++i) {
                                const st = list[i]
                                if (!st.points || st.points.length === 0) continue
                                ctx.save()
                                ctx.globalCompositeOperation = st.eraser ? "destination-out" : "source-over"
                                ctx.strokeStyle = strokeRgba
                                ctx.fillStyle = strokeRgba
                                ctx.lineWidth = Math.max(4, st.radiusNorm * width * 2)
                                if (st.points.length === 1) {
                                    ctx.beginPath()
                                    ctx.arc(st.points[0].x * width, st.points[0].y * height, ctx.lineWidth / 2, 0, Math.PI * 2)
                                    ctx.fill()
                                } else {
                                    ctx.beginPath()
                                    ctx.moveTo(st.points[0].x * width, st.points[0].y * height)
                                    for (let j = 1; j < st.points.length; ++j)
                                        ctx.lineTo(st.points[j].x * width, st.points[j].y * height)
                                    ctx.stroke()
                                }
                                ctx.restore()
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.CrossCursor
                            onEntered: root.pointerInCanvas = true
                            onExited: root.pointerInCanvas = false
                            onPressed: (mouse) => {
                                root.cursorX = mouse.x
                                root.cursorY = mouse.y
                                root.activeStroke = {
                                    eraser: root.eraser,
                                    radiusNorm: root.brushRadius / Math.max(1, maskCanvas.width),
                                    points: [{ x: mouse.x / Math.max(1, maskCanvas.width), y: mouse.y / Math.max(1, maskCanvas.height) }]
                                }
                                maskCanvas.requestPaint()
                            }
                            onPositionChanged: (mouse) => {
                                root.cursorX = mouse.x
                                root.cursorY = mouse.y
                                if (!pressed || !root.activeStroke) return
                                root.activeStroke.points.push({
                                    x: mouse.x / Math.max(1, maskCanvas.width),
                                    y: mouse.y / Math.max(1, maskCanvas.height)
                                })
                                maskCanvas.requestPaint()
                            }
                            onReleased: {
                                if (root.activeStroke) {
                                    root.strokes = root.strokes.concat([root.activeStroke])
                                    root.activeStroke = null
                                    maskCanvas.requestPaint()
                                }
                            }
                        }

                        // Live brush size ring cursor
                        Rectangle {
                            visible: root.editMode && root.pointerInCanvas
                            x: root.cursorX - root.brushRadius
                            y: root.cursorY - root.brushRadius
                            width: root.brushRadius * 2
                            height: root.brushRadius * 2
                            radius: root.brushRadius
                            color: "transparent"
                            border.width: 1.5
                            border.color: root.eraser ? "#FFFFFF" : theme.accent
                        }
                    }

                    // Hidden white-on-black mask exporter
                    Canvas {
                        id: exportCanvas
                        visible: false
                        width: 1024
                        height: Math.max(256, Math.round(1024 / Math.max(0.25, stageArea.imgRatio)))
                        property string pendingFilename: ""
                        property string pendingInstruction: ""
                        onPaint: {
                            if (pendingFilename.length === 0) return
                            const ctx = getContext("2d")
                            ctx.fillStyle = "#000000"
                            ctx.fillRect(0, 0, width, height)
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            for (let i = 0; i < root.strokes.length; ++i) {
                                const st = root.strokes[i]
                                if (!st.points || st.points.length === 0) continue
                                ctx.strokeStyle = st.eraser ? "#000000" : "#FFFFFF"
                                ctx.fillStyle = st.eraser ? "#000000" : "#FFFFFF"
                                ctx.lineWidth = Math.max(6, st.radiusNorm * width * 2)
                                if (st.points.length === 1) {
                                    ctx.beginPath()
                                    ctx.arc(st.points[0].x * width, st.points[0].y * height, ctx.lineWidth / 2, 0, Math.PI * 2)
                                    ctx.fill()
                                } else {
                                    ctx.beginPath()
                                    ctx.moveTo(st.points[0].x * width, st.points[0].y * height)
                                    for (let j = 1; j < st.points.length; ++j)
                                        ctx.lineTo(st.points[j].x * width, st.points[j].y * height)
                                    ctx.stroke()
                                }
                            }
                            const dataUrl = exportCanvas.toDataURL("image/png")
                            const fn = pendingFilename
                            const instr = pendingInstruction
                            pendingFilename = ""
                            pendingInstruction = ""
                            pictures.editImage(fn, instr, dataUrl)
                        }
                    }
                }
            }

            // Inspector & Edit panel
            Rectangle {
                Layout.preferredWidth: root.narrow ? root.width : 316
                Layout.fillWidth: root.narrow
                Layout.fillHeight: !root.narrow
                Layout.preferredHeight: root.narrow ? Math.min(300, sideCol.implicitHeight + 36) : -1
                color: "transparent"

                Rectangle {
                    visible: !root.narrow
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: root.vSep
                }
                Rectangle {
                    visible: root.narrow
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: root.vSep
                }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 20
                    contentHeight: sideCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: sideCol
                        width: parent.width
                        spacing: 16

                        // Prompt
                        TextEdit {
                            width: parent.width
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            text: root.current && root.current.prompt ? root.current.prompt : qsTr("(No prompt recorded)")
                            color: root.vText
                            font: isMac ? Mac.font.message : Qt.font({ pixelSize: theme.textReading })
                        }

                        // Tabular mono metadata (plain text, zero pills)
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: {
                                if (!root.current) return ""
                                const parts = []
                                if (root.current.modelLabel || root.current.model) parts.push(root.current.modelLabel || root.current.model)
                                if (root.current.aspect) parts.push(root.current.aspect)
                                if (root.current.size) parts.push(root.current.size)
                                if (root.current.price !== null && root.current.price !== undefined)
                                    parts.push(pictures.formatUsd(root.current.price, true))
                                return parts.join(" · ")
                            }
                            color: root.vText2
                            font.family: monoFont
                            font.pixelSize: 11
                            font.features: { "tnum": 1 }
                        }

                        // Action buttons
                        Flow {
                            width: parent.width
                            spacing: 7

                            ViewerAction {
                                text: qsTr("Edit")
                                active: root.editMode
                                onClicked: {
                                    root.editMode = !root.editMode
                                    if (root.editMode) root.splitCompare = false
                                }
                            }
                            ViewerAction {
                                text: qsTr("Use as reference")
                                onClicked: if (root.current) root.useAsReference(root.current)
                            }
                            ViewerAction {
                                text: qsTr("More like this")
                                onClicked: if (root.current) root.moreLikeThis(root.current)
                            }
                            ViewerAction {
                                text: qsTr("Copy")
                                onClicked: if (root.current && root.current.filePath) pictures.copyImageToClipboard(root.current.filePath)
                            }
                            ViewerAction {
                                text: Mac.macOS ? qsTr("Reveal in Finder") : qsTr("Reveal in folder")
                                onClicked: if (root.current) pictures.revealInFolder(root.current.filePath || "")
                            }
                        }

                        // Mask Edit Controls
                        Column {
                            visible: root.editMode
                            width: parent.width
                            spacing: 12

                            Rectangle { width: parent.width; height: 1; color: root.vSep }

                            Text {
                                text: qsTr("Paint the area to change, then describe the edit.")
                                width: parent.width
                                wrapMode: Text.Wrap
                                color: root.vText2
                                font.pixelSize: 12
                            }

                            // Brush / Eraser / Clear
                            Row {
                                spacing: 6
                                ViewerAction {
                                    text: qsTr("Brush")
                                    active: !root.eraser
                                    onClicked: root.eraser = false
                                }
                                ViewerAction {
                                    text: qsTr("Eraser")
                                    active: root.eraser
                                    onClicked: root.eraser = true
                                }
                                ViewerAction {
                                    text: qsTr("Clear")
                                    onClicked: root.clearMask()
                                }
                            }

                            // Brush size slider
                            RowLayout {
                                width: parent.width
                                spacing: 10
                                Text {
                                    text: qsTr("Size")
                                    color: root.vText2
                                    font.pixelSize: 12
                                }
                                Slider {
                                    id: brushSlider
                                    Layout.fillWidth: true
                                    from: 8
                                    to: 72
                                    value: root.brushRadius
                                    onMoved: root.brushRadius = value
                                }
                                Text {
                                    text: Math.round(root.brushRadius * 2) + "px"
                                    color: root.vText2
                                    font.family: monoFont
                                    font.pixelSize: 11
                                    font.features: { "tnum": 1 }
                                }
                            }

                            // Edit instruction box
                            Rectangle {
                                width: parent.width
                                height: Math.max(72, Math.min(132, editInput.implicitHeight + 16))
                                radius: 8
                                color: isMac ? theme.canvas : theme.surface2
                                border.width: 1
                                border.color: editInput.activeFocus ? theme.accent : root.vSep

                                TextArea {
                                    id: editInput
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    background: Item {}
                                    wrapMode: TextEdit.Wrap
                                    color: root.vText
                                    font.pixelSize: 13
                                    Text {
                                        x: editInput.leftPadding
                                        y: editInput.topPadding
                                        visible: editInput.text.length === 0
                                        text: qsTr("Describe the change…")
                                        color: root.vText3
                                        font: editInput.font
                                    }
                                    Keys.onPressed: (event) => {
                                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                            root.applyEdit()
                                            event.accepted = true
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: pictures.editError.length > 0
                                width: parent.width
                                wrapMode: Text.Wrap
                                text: pictures.editError
                                color: root.vDanger
                                font.pixelSize: 12
                            }

                            Row {
                                anchors.right: parent.right
                                spacing: 8
                                ViewerAction {
                                    text: qsTr("Cancel")
                                    onClicked: {
                                        root.editMode = false
                                        root.clearMask()
                                    }
                                }
                                Item {
                                    readonly property bool canApply: editInput.text.trim().length > 0 && !pictures.editing
                                    width: applyLbl.implicitWidth + 24
                                    height: 28
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: parent.canApply ? theme.accent : (isMac ? theme.fillSubtle : theme.surface2)
                                        border.width: parent.canApply ? 0 : 1
                                        border.color: parent.canApply ? "transparent" : root.vSep
                                    }
                                    Text {
                                        id: applyLbl
                                        anchors.centerIn: parent
                                        text: {
                                            if (pictures.editing) return qsTr("Applying…")
                                            const p = pictures.formatUsd(pictures.unitPrice, true)
                                            return p.length > 0 ? qsTr("Apply · %1").arg(p) : qsTr("Apply")
                                        }
                                        color: parent.canApply ? root.vAccentFg : root.vText3
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    HoverHandler { cursorShape: parent.canApply ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                    TapHandler { onTapped: if (parent.canApply) root.applyEdit() }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom version strip (Original -> Edit 1 -> Edit 2 + Undo/Redo + Before/After compare)
        Item {
            id: versionStrip
            objectName: "picturesVersionStrip"
            visible: root.hasVersions
            Layout.fillWidth: true
            Layout.preferredHeight: 54

            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: root.vSep
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 12

                // Undo / Redo + Hold Original / Split Compare
                Row {
                    spacing: 6
                    ViewerAction {
                        text: qsTr("Undo")
                        enabled: root.chainIndex > 0
                        onClicked: if (root.chainIndex > 0) root.chainIndex -= 1
                    }
                    ViewerAction {
                        text: qsTr("Redo")
                        enabled: root.chainIndex < root.chain.length - 1
                        onClicked: if (root.chainIndex < root.chain.length - 1) root.chainIndex += 1
                    }
                    // Press-and-hold compare
                    Item {
                        width: holdLbl.implicitWidth + 20
                        height: 28
                        opacity: root.canCompare ? 1.0 : 0.42
                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: root.holdOriginal ? root.vSelected : holdHover.hovered ? root.vHover : "transparent"
                            border.width: 1
                            border.color: root.holdOriginal ? theme.accent : root.vSep
                        }
                        Text {
                            id: holdLbl
                            anchors.centerIn: parent
                            text: qsTr("Hold: Original")
                            color: root.holdOriginal ? theme.accent : root.vText
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        HoverHandler { id: holdHover; cursorShape: root.canCompare ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.canCompare
                            onPressed: root.holdOriginal = true
                            onReleased: root.holdOriginal = false
                            onCanceled: root.holdOriginal = false
                        }
                    }
                    ViewerAction {
                        text: qsTr("Split")
                        enabled: root.canCompare
                        active: root.splitCompare && root.canCompare
                        onClicked: root.splitCompare = !root.splitCompare
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 22; color: root.vSep }

                // Filmstrip lineage
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: verRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: verRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Repeater {
                            model: root.chain
                            Row {
                                id: vWrap
                                required property var modelData
                                required property int index
                                spacing: 8
                                Text {
                                    visible: vWrap.index > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "→"
                                    color: root.vText3
                                    font.pixelSize: 12
                                }
                                Rectangle {
                                    readonly property bool active: vWrap.index === root.chainIndex
                                    height: 36
                                    width: vInner.implicitWidth + 14
                                    radius: 7
                                    color: active ? root.vSelected : vHover.hovered ? root.vHover : "transparent"
                                    border.width: active ? 1.5 : 1
                                    border.color: active ? theme.accent : root.vSep

                                    Row {
                                        id: vInner
                                        x: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 7
                                        Image {
                                            width: 28
                                            height: 28
                                            source: vWrap.modelData.url
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                            sourceSize.width: 64
                                            sourceSize.height: 64
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: vWrap.index === 0 ? qsTr("Original") : qsTr("Edit %1").arg(vWrap.index)
                                            color: active ? root.vText : root.vText2
                                            font.family: monoFont
                                            font.pixelSize: 11
                                            font.weight: active ? Font.DemiBold : Font.Normal
                                        }
                                    }
                                    HoverHandler { id: vHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.chainIndex = vWrap.index }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component ViewerAction: Item {
        id: va
        property string text
        property bool active: false
        signal clicked()
        implicitWidth: vaText.implicitWidth + 20
        implicitHeight: 28
        opacity: enabled ? 1.0 : 0.42
        Rectangle {
            anchors.fill: parent
            radius: 7
            color: va.active ? root.vSelected : vaHover.hovered ? root.vHover : "transparent"
            border.width: 1
            border.color: va.active ? theme.accent : root.vSep
        }
        Text {
            id: vaText
            anchors.centerIn: parent
            text: va.text
            color: va.active ? theme.accent : root.vText
            font.pixelSize: 12
            font.weight: Font.Medium
        }
        HoverHandler { id: vaHover; cursorShape: va.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { enabled: va.enabled; onTapped: va.clicked() }
    }
}
