import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../mac"

// Floating drafting bar for Pictures: reference chips, prompt field (Up/Down
// recalls last 30 prompts), inline model popover with tabular prices, 5 geometric
// aspect-ratio glyphs, size selector, variations 1-4, history popover, and the
// Generate button showing live total cost (warning colour above $0.20/picture).
Item {
    id: root
    property bool hasGallery: false
    readonly property real cardHeight: card.height

    property int historyIndex: -1
    property string draftBeforeHistory: ""
    property bool modelOpen: false
    property bool historyOpen: false

    readonly property var shapeDims: ({
        "1:1":  [12, 12],
        "16:9": [16, 9],
        "9:16": [9, 16],
        "4:5":  [10, 13],
        "3:2":  [15, 10]
    })

    function focusInput() { input.forceActiveFocus() }
    function setPrompt(text, aspect) {
        if (aspect && aspect.length > 0) pictures.selectedAspect = aspect
        historyIndex = -1
        input.text = text
        input.cursorPosition = text.length
        input.forceActiveFocus()
    }
    function closePopovers() {
        modelOpen = false
        historyOpen = false
    }
    function submit() {
        const t = input.text.trim()
        if (t.length === 0) return
        closePopovers()
        pictures.generate(t)
        input.text = ""
        historyIndex = -1
        draftBeforeHistory = ""
    }

    readonly property bool canGenerate: input.text.trim().length > 0 && pictures.status === "ready" && pictures.hasKey
    readonly property string generateText: {
        const base = pictures.variations > 1 ? qsTr("Generate %1").arg(pictures.variations) : qsTr("Generate")
        const cost = pictures.formatUsd(pictures.totalPrice)
        return cost.length > 0 ? base + " · " + cost : base
    }
    readonly property real barWidth: Math.min(820, width - 32)
    readonly property color barSurface: isMac ? theme.composerSurface : theme.surface
    readonly property color barBorder: isMac ? theme.borderStrong : theme.border
    readonly property color barText: isMac ? theme.text : theme.strong
    readonly property color barText2: isMac ? theme.text2 : theme.muted
    readonly property color barText3: isMac ? theme.text3 : theme.subtle
    readonly property color barSep: isMac ? theme.separator : theme.border
    readonly property color barHover: isMac ? theme.fillHover : theme.hover
    readonly property color barSelected: isMac ? theme.fillSelected : theme.selection
    readonly property color barWarn: isMac ? theme.warningText : theme.warn
    readonly property color barAccentFg: isMac ? theme.onAccent : theme.accentForeground
    readonly property color barBgFade: isMac ? theme.canvas : theme.background

    implicitHeight: card.height + 24

    // Soft top fade scrim so scrolled photos pass behind the floating bar cleanly.
    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: card.height + 40
        visible: root.hasGallery
        Rectangle {
            width: parent.width
            height: 24
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Qt.color(root.barBgFade).r, Qt.color(root.barBgFade).g, Qt.color(root.barBgFade).b, 0) }
                GradientStop { position: 1; color: root.barBgFade }
            }
        }
        Rectangle {
            width: parent.width
            height: card.height + 16
            color: root.barBgFade
        }
    }

    // Popover: Model picker with tabular unit prices
    Item {
        id: modelPopover
        visible: root.modelOpen
        z: 40
        x: card.x
        y: card.y - height - 8
        width: Math.min(340, card.width)
        height: Math.min(280, modelCol.implicitHeight + 12)

        MacShadow {
            visible: isMac
            anchors.fill: parent
            radius: 10
            shadow: Mac.shadow.popover
        }
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: isMac ? theme.popover : theme.elevated
            border.width: isMac ? 0.5 : 1
            border.color: isMac ? Mac.shadow.hairline : theme.borderStrong

            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentHeight: modelCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: modelCol
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: pictures.models
                        Item {
                            id: mRow
                            required property var modelData
                            readonly property bool chosen: modelData.id === pictures.selectedModel
                            readonly property string effSize: {
                                const sz = modelData.sizes || []
                                if (sz.length === 0) return ""
                                return sz.indexOf(pictures.selectedSize) >= 0 ? pictures.selectedSize : (modelData.defaultSize || sz[0])
                            }
                            readonly property real priceVal: pictures.priceFor(modelData.id, effSize)
                            readonly property bool isPricey: priceVal > 0.20
                            width: modelCol.width
                            height: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: mRow.chosen ? root.barSelected : mHover.hovered ? root.barHover : "transparent"
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10
                                Text {
                                    Layout.fillWidth: true
                                    text: mRow.modelData.label || mRow.modelData.id
                                    color: root.barText
                                    font.pixelSize: 13
                                    font.weight: mRow.chosen ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: {
                                        const p = pictures.formatUsd(mRow.priceVal, true)
                                        if (p.length === 0) return ""
                                        return mRow.effSize.length > 0 ? p + " / " + mRow.effSize : p
                                    }
                                    color: mRow.isPricey ? root.barWarn : root.barText2
                                    font.family: monoFont
                                    font.pixelSize: 11
                                    font.weight: mRow.isPricey ? Font.DemiBold : Font.Normal
                                    font.features: { "tnum": 1 }
                                }
                            }
                            HoverHandler { id: mHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    pictures.selectedModel = mRow.modelData.id
                                    root.modelOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Popover: Prompt history (last 30)
    Item {
        id: historyPopover
        visible: root.historyOpen
        z: 40
        x: Math.min(card.x + card.width - width, Math.max(card.x, card.x + card.width - width - 110))
        y: card.y - height - 8
        width: Math.min(440, card.width)
        height: Math.min(280, Math.max(48, histCol.implicitHeight + 12))

        MacShadow {
            visible: isMac
            anchors.fill: parent
            radius: 10
            shadow: Mac.shadow.popover
        }
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: isMac ? theme.popover : theme.elevated
            border.width: isMac ? 0.5 : 1
            border.color: isMac ? Mac.shadow.hairline : theme.borderStrong

            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentHeight: histCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: histCol
                    width: parent.width
                    spacing: 2

                    Text {
                        visible: pictures.history.length === 0
                        width: parent.width
                        padding: 10
                        text: qsTr("No prompt history yet.")
                        color: root.barText3
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: pictures.history
                        Item {
                            id: hRow
                            required property string modelData
                            width: histCol.width
                            height: 30
                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: hHover.hovered ? root.barHover : "transparent"
                            }
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                text: hRow.modelData
                                color: root.barText
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            HoverHandler { id: hHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    root.setPrompt(hRow.modelData, "")
                                    root.historyOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Shadow behind composer card
    MacShadow {
        visible: isMac
        x: card.x
        y: card.y
        width: card.width
        height: card.height
        radius: Mac.radius.composer
        shadow: Mac.shadow.composer
    }

    // Main floating composer surface
    Rectangle {
        id: card
        x: Math.round((root.width - width) / 2)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        width: root.barWidth
        height: cardCol.implicitHeight
        radius: isMac ? Mac.radius.composer : theme.radiusLg + 2
        color: root.barSurface
        border.width: 1
        border.color: input.activeFocus ? theme.borderStrong : root.barBorder

        Column {
            id: cardCol
            width: parent.width

            // Reference image chips (thumbnails)
            Item {
                visible: pictures.references.length > 0
                width: parent.width
                height: visible ? refFlow.implicitHeight + 12 : 0
                Flow {
                    id: refFlow
                    x: 12
                    y: 10
                    width: parent.width - 24
                    spacing: 6
                    Repeater {
                        model: pictures.references
                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            height: 34
                            width: chipRow.implicitWidth + 12
                            radius: 7
                            color: root.barHover
                            border.width: 1
                            border.color: root.barSep

                            Row {
                                id: chipRow
                                x: 3
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 7
                                Image {
                                    width: 28
                                    height: 28
                                    source: chip.modelData.previewUrl
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    sourceSize.width: 64
                                    sourceSize.height: 64
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 120)
                                    text: chip.modelData.name
                                    color: root.barText2
                                    font.pixelSize: 11
                                    elide: Text.ElideMiddle
                                }
                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    IconGlyph {
                                        anchors.centerIn: parent
                                        name: isMac ? "x" : "close"
                                        size: 11
                                        color: rmHover.hovered ? root.barText : root.barText3
                                    }
                                    HoverHandler { id: rmHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: pictures.removeReference(chip.index) }
                                }
                            }
                        }
                    }
                }
            }

            // Prompt TextArea
            ScrollView {
                id: promptScroll
                width: parent.width
                height: Math.min(Math.max(input.implicitHeight, 40), 140)
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                TextArea {
                    id: input
                    objectName: "picturesPromptInput"
                    background: Item {}
                    wrapMode: TextEdit.Wrap
                    color: root.barText
                    selectionColor: Qt.alpha(theme.accent, 0.3)
                    selectedTextColor: root.barText
                    font: isMac ? Mac.font.message : Qt.font({ pixelSize: theme.textReading })
                    leftPadding: 14
                    rightPadding: 14
                    topPadding: 11
                    bottomPadding: 4

                    Text {
                        x: input.leftPadding
                        y: input.topPadding
                        visible: input.text.length === 0 && !input.preeditText
                        text: qsTr("Describe a picture…")
                        color: root.barText3
                        font: input.font
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (event.modifiers & Qt.ShiftModifier) {
                                input.insert(input.cursorPosition, "\n")
                            } else {
                                root.submit()
                            }
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up && pictures.history.length > 0) {
                            const emptyOrStepping = input.text.trim().length === 0 || root.historyIndex >= 0
                            if (emptyOrStepping && input.cursorPosition === 0) {
                                if (root.historyIndex < 0) root.draftBeforeHistory = input.text
                                root.historyIndex = Math.min(pictures.history.length - 1, root.historyIndex + 1)
                                input.text = pictures.history[root.historyIndex]
                                input.cursorPosition = 0
                                event.accepted = true
                            }
                        } else if (event.key === Qt.Key_Down && root.historyIndex >= 0) {
                            root.historyIndex -= 1
                            input.text = root.historyIndex >= 0 ? pictures.history[root.historyIndex] : root.draftBeforeHistory
                            input.cursorPosition = input.text.length
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape) {
                            if (root.modelOpen || root.historyOpen) {
                                root.closePopovers()
                                event.accepted = true
                            }
                        }
                    }
                    onTextChanged: {
                        if (root.historyIndex >= 0 && text !== pictures.history[root.historyIndex])
                            root.historyIndex = -1
                    }
                }
            }

            // Inline controls strip
            Item {
                width: parent.width
                height: 40

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 4

                    // Model picker trigger
                    Item {
                        id: modelTrigger
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: modelTrigRow.implicitWidth + 14
                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: root.modelOpen ? root.barSelected : mTrigHover.hovered ? root.barHover : "transparent"
                        }
                        Row {
                            id: modelTrigRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: pictures.selectedModelLabel
                                color: root.barText
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                            IconGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "down"
                                size: 11
                                color: root.barText3
                            }
                        }
                        HoverHandler { id: mTrigHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.historyOpen = false
                                root.modelOpen = !root.modelOpen
                            }
                        }
                    }

                    // Divider
                    Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 15; color: root.barSep }

                    // 5 geometric aspect ratio glyphs
                    Row {
                        spacing: 2
                        Repeater {
                            model: pictures.aspects
                            Item {
                                id: shp
                                required property string modelData
                                readonly property bool active: pictures.selectedAspect === modelData
                                readonly property var dims: root.shapeDims[modelData] || [12, 12]
                                width: 26
                                height: 26
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: shp.active ? root.barSelected : shpHover.hovered ? root.barHover : "transparent"
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: shp.dims[0]
                                    height: shp.dims[1]
                                    radius: 1.5
                                    color: shp.active ? root.barText : "transparent"
                                    border.width: 1.35
                                    border.color: shp.active ? root.barText : shpHover.hovered ? root.barText : root.barText3
                                }
                                HoverHandler { id: shpHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: pictures.selectedAspect = shp.modelData }
                                ToolTip.visible: shpHover.hovered
                                ToolTip.delay: 450
                                ToolTip.text: shp.modelData
                            }
                        }
                    }

                    // Size selector (models with sizes)
                    Rectangle {
                        visible: pictures.availableSizes.length > 0
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 15
                        color: root.barSep
                    }
                    Row {
                        visible: pictures.availableSizes.length > 0
                        spacing: 1
                        Repeater {
                            model: pictures.availableSizes
                            Item {
                                id: szBtn
                                required property string modelData
                                readonly property bool active: pictures.selectedSize === modelData
                                readonly property real szPrice: pictures.priceFor(pictures.selectedModel, modelData)
                                readonly property bool pricey: szPrice > 0.20
                                width: Math.max(26, szLabel.implicitWidth + 10)
                                height: 26
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: szBtn.active ? root.barSelected : szHover.hovered ? root.barHover : "transparent"
                                }
                                Text {
                                    id: szLabel
                                    anchors.centerIn: parent
                                    text: szBtn.modelData
                                    color: szBtn.pricey ? root.barWarn : szBtn.active ? root.barText : root.barText2
                                    font.family: monoFont
                                    font.pixelSize: 11
                                    font.weight: szBtn.active || szBtn.pricey ? Font.DemiBold : Font.Normal
                                    font.features: { "tnum": 1 }
                                }
                                HoverHandler { id: szHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: pictures.selectedSize = szBtn.modelData }
                                ToolTip.visible: szHover.hovered
                                ToolTip.delay: 450
                                ToolTip.text: szBtn.modelData + " · " + pictures.formatUsd(szBtn.szPrice, true)
                            }
                        }
                    }

                    // Divider
                    Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 15; color: root.barSep }

                    // Variations 1..4
                    Row {
                        spacing: 1
                        Repeater {
                            model: [1, 2, 3, 4]
                            Item {
                                id: varBtn
                                required property int modelData
                                readonly property bool active: pictures.variations === modelData
                                width: 24
                                height: 26
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: varBtn.active ? root.barSelected : varHover.hovered ? root.barHover : "transparent"
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "×" + varBtn.modelData
                                    color: varBtn.active ? root.barText : root.barText2
                                    font.family: monoFont
                                    font.pixelSize: 11
                                    font.weight: varBtn.active ? Font.DemiBold : Font.Normal
                                    font.features: { "tnum": 1 }
                                }
                                HoverHandler { id: varHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: pictures.variations = varBtn.modelData }
                                ToolTip.visible: varHover.hovered
                                ToolTip.delay: 450
                                ToolTip.text: varBtn.modelData === 1 ? qsTr("1 variation") : qsTr("%1 variations").arg(varBtn.modelData)
                            }
                        }
                    }

                    // Divider
                    Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 15; color: root.barSep }

                    // Reference attach button
                    Item {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: refHover.hovered ? root.barHover : "transparent"
                        }
                        IconGlyph {
                            anchors.centerIn: parent
                            name: "clip"
                            size: 14
                            color: refHover.hovered ? root.barText : root.barText2
                        }
                        HoverHandler { id: refHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: pictures.pickReferences() }
                        ToolTip.visible: refHover.hovered
                        ToolTip.delay: 450
                        ToolTip.text: qsTr("Add reference picture")
                    }

                    // Prompt history popover button
                    Item {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: root.historyOpen ? root.barSelected : histHover.hovered ? root.barHover : "transparent"
                        }
                        IconGlyph {
                            anchors.centerIn: parent
                            name: "clock"
                            size: 14
                            color: root.historyOpen || histHover.hovered ? root.barText : root.barText2
                        }
                        HoverHandler { id: histHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.modelOpen = false
                                root.historyOpen = !root.historyOpen
                            }
                        }
                        ToolTip.visible: histHover.hovered
                        ToolTip.delay: 450
                        ToolTip.text: qsTr("Prompt history (↑ in empty box)")
                    }

                    Item { Layout.fillWidth: true }

                    // Generate button with total cost (warning styling when unit price > $0.20)
                    Item {
                        id: genBtn
                        objectName: "picturesGenerateButton"
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: genRow.implicitWidth + 22

                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: pictures.expensive
                                   ? (isMac ? theme.warningBg : Qt.alpha(theme.warn, theme.dark ? 0.22 : 0.14))
                                   : root.canGenerate ? theme.accent
                                   : (isMac ? theme.fillSubtle : theme.surface2)
                            border.width: pictures.expensive ? 1 : (root.canGenerate ? 0 : 1)
                            border.color: pictures.expensive ? root.barWarn
                                        : root.canGenerate ? "transparent" : root.barSep
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            visible: root.canGenerate && (genHover.hovered || genTap.pressed)
                            color: Qt.rgba(0, 0, 0, genTap.pressed ? 0.16 : 0.08)
                        }
                        Row {
                            id: genRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: pictures.variations > 1 ? qsTr("Generate %1").arg(pictures.variations) : qsTr("Generate")
                                color: pictures.expensive ? (root.canGenerate ? root.barText : root.barText2)
                                     : root.canGenerate ? root.barAccentFg : root.barText3
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                visible: pictures.totalPrice > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "· " + pictures.formatUsd(pictures.totalPrice)
                                color: pictures.expensive ? root.barWarn
                                     : root.canGenerate ? root.barAccentFg : root.barText3
                                opacity: pictures.expensive ? 1.0 : (root.canGenerate ? 0.92 : 0.9)
                                font.family: monoFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                        }
                        HoverHandler { id: genHover; cursorShape: root.canGenerate ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler { onTapped: if (root.canGenerate) root.submit() }
                    }
                }
            }
        }
    }
}
