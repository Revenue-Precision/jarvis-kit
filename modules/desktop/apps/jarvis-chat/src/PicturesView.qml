import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// Pictures — Nano Banana picture studio inside Jarvis Chat (Mac & Linux).
// Borderless justified contact sheet + floating drafting bar + full-canvas
// viewer with mask editing and non-destructive editOf version chains.
FocusScope {
    id: root
    objectName: "picturesView"
    focus: true

    // Mac shell integration (read by Main.qml's toolbar & background)
    readonly property string macTitle: qsTr("Pictures")
    readonly property color macBackground: isMac ? theme.canvas : theme.background
    readonly property bool macScrolled: galleryFlick.contentY > 2
    property Component macToolbar: Component {
        Row {
            spacing: 4
            MacToolbarButton {
                icon: "folder"
                toolTip: Mac.macOS ? qsTr("Open ~/Pictures/Jarvis in Finder") : qsTr("Open Pictures Folder")
                onClicked: pictures.revealInFolder(pictures.picturesPath)
            }
            MacToolbarButton {
                icon: "refresh"
                toolTip: qsTr("Refresh")
                shortcut: "⌘R"
                onClicked: pictures.refresh()
            }
        }
    }
    signal refreshRequested()
    onRefreshRequested: pictures.refresh()

    function closeTop() {
        if (viewer.visible) {
            if (viewer.editMode) { viewer.editMode = false; return true }
            viewer.visible = false
            return true
        }
        if (composer.modelOpen || composer.historyOpen) {
            composer.closePopovers()
            return true
        }
        return false
    }
    function focusList() {
        if (pictures.hasKey && !viewer.visible) composer.focusInput()
        else if (!pictures.hasKey) keyField.forceActiveFocus()
    }
    // Helpers for deterministic UI state verification
    function openViewerAt(index) {
        if (index >= 0 && index < pictures.gallery.length) viewer.openImage(pictures.gallery[index])
    }
    function openEditViewerAt(index, strokes) {
        if (index >= 0 && index < pictures.gallery.length) viewer.openForEdit(pictures.gallery[index], strokes || [])
    }
    function setPromptDemo(text) { composer.setPrompt(text, "") }
    function openModelPopover() { composer.modelOpen = true }
    function setSplitCompare(on) { viewer.splitCompare = !!on }

    Component.onCompleted: pictures.ensureStarted()

    readonly property color pText: isMac ? theme.text : theme.strong
    readonly property color pText2: isMac ? theme.text2 : theme.muted
    readonly property color pText3: isMac ? theme.text3 : theme.subtle
    readonly property color pSep: isMac ? theme.separator : theme.border
    readonly property color pHover: isMac ? theme.fillHover : theme.hover
    readonly property color pSurface: isMac ? theme.surfaceRaised : theme.surface
    readonly property color pDanger: isMac ? theme.dangerText : theme.danger
    readonly property color pDangerBg: isMac ? theme.dangerBg : Qt.alpha(theme.danger, theme.dark ? 0.16 : 0.10)
    readonly property color pAccentFg: isMac ? theme.onAccent : theme.accentForeground

    readonly property var starterPrompts: [
        {
            prompt: qsTr("Architectural concrete pavilion overlooking the Atlantic at dusk, warm interior tungsten light reflecting in a shallow pool, quiet editorial photograph"),
            aspect: "16:9", w: 16, h: 9
        },
        {
            prompt: qsTr("Matte stoneware espresso cup on brushed aluminium beside a single lemon, soft north-window studio lighting, tactile minimal still life"),
            aspect: "4:5", w: 10, h: 13
        },
        {
            prompt: qsTr("Morning fog drifting down a cobbled Lisbon street, pale yellow tram turning the corner, 35mm film grain, muted tones"),
            aspect: "3:2", w: 15, h: 10
        },
        {
            prompt: qsTr("Minimalist industrial desk radio inspired by 1960s Dieter Rams hardware, anodised aluminium and warm off-white dial, overhead studio light"),
            aspect: "1:1", w: 12, h: 12
        }
    ]

    readonly property var ratioMap: ({ "1:1": 1.0, "16:9": 16 / 9, "9:16": 9 / 16, "4:5": 4 / 5, "3:2": 3 / 2 })
    function itemRatio(it) {
        if (it.width > 0 && it.height > 0) return Math.max(0.45, Math.min(2.6, it.width / it.height))
        if (it.aspect && ratioMap[it.aspect]) return ratioMap[it.aspect]
        return 16 / 9
    }

    // Justified contact-sheet row computation: every row fills containerWidth cleanly
    // while keeping each photo's true aspect ratio with tight 8px gutters.
    readonly property var combinedItems: {
        const out = []
        for (let i = 0; i < pictures.pending.length; ++i) out.push(pictures.pending[i])
        for (let j = 0; j < pictures.gallery.length; ++j) out.push(pictures.gallery[j])
        return out
    }
    readonly property int sheetPad: width < 680 ? 18 : 28
    readonly property real sheetWidth: Math.max(280, width - sheetPad * 2)
    readonly property var justifiedRows: {
        const items = root.combinedItems
        const maxW = root.sheetWidth
        if (items.length === 0 || maxW <= 0) return []
        const gap = 8
        const targetH = maxW < 640 ? 190 : 256
        const rows = []
        let row = []
        let ratioSum = 0

        for (let i = 0; i < items.length; ++i) {
            const it = items[i]
            const r = root.itemRatio(it)
            row.push({ item: it, ratio: r })
            ratioSum += r
            const projected = ratioSum * targetH + gap * (row.length - 1)
            if (projected >= maxW) {
                const h = Math.max(150, Math.min(390, (maxW - gap * (row.length - 1)) / ratioSum))
                const rh = Math.round(h)
                let used = gap * (row.length - 1)
                const sized = row.map((c, idx) => {
                    const cw = idx === row.length - 1 ? Math.max(60, Math.round(maxW - used)) : Math.max(60, Math.floor(rh * c.ratio))
                    used += cw
                    return { item: c.item, ratio: c.ratio, w: cw }
                })
                rows.push({ height: rh, cells: sized })
                row = []
                ratioSum = 0
            }
        }
        if (row.length > 0) {
            // An unfilled last row keeps the height of the row above it (or the target height when it is the only
            // row), so one leftover picture never shows bigger than the full rows.
            const fit = (maxW - gap * (row.length - 1)) / ratioSum
            const h = Math.min(rows.length > 0 ? rows[rows.length - 1].height : targetH, fit)
            const rh = Math.round(Math.max(120, h))
            const sized = row.map(c => ({ item: c.item, ratio: c.ratio, w: Math.max(60, Math.floor(rh * c.ratio)) }))
            rows.push({ height: rh, cells: sized })
        }
        return rows
    }

    // Main layout
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Linux header (Mac uses Main.qml's unified toolbar)
        ViewHeader {
            visible: !isMac
            icon: "image"
            title: qsTr("Pictures")
            loading: pictures.loadingGallery || pictures.status === "starting"
            scrolled: galleryFlick.contentY > 2
            IconButton {
                implicitWidth: theme.controlHeight
                implicitHeight: theme.controlHeight
                icon: "folder"
                tip: qsTr("Open ~/Pictures/Jarvis")
                onClicked: pictures.revealInFolder(pictures.picturesPath)
            }
            IconButton {
                implicitWidth: theme.controlHeight
                implicitHeight: theme.controlHeight
                icon: "refresh"
                tip: qsTr("Refresh")
                onClicked: pictures.refresh()
            }
        }

        // Content stage
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ---- 1. Starting / Missing / Server error ----
            Column {
                visible: pictures.status !== "ready"
                anchors.centerIn: parent
                width: Math.min(400, parent.width - 48)
                spacing: 10

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: pictures.status === "starting" ? qsTr("Starting picture studio…")
                        : pictures.status === "missing" ? qsTr("jarvis-image isn’t installed")
                        : qsTr("Picture studio couldn’t start")
                    color: root.pText
                    font: isMac ? Mac.font.title3 : Qt.font({ pixelSize: theme.textLg, weight: Font.DemiBold })
                }
                Text {
                    visible: pictures.error.length > 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: pictures.error
                    color: root.pText2
                    font.pixelSize: 13
                }
                Item {
                    visible: pictures.status === "error" || pictures.status === "idle"
                    width: parent.width
                    height: 36
                    Rectangle {
                        anchors.centerIn: parent
                        width: retrySrvText.implicitWidth + 24
                        height: 30
                        radius: 8
                        color: theme.accent
                        Text {
                            id: retrySrvText
                            anchors.centerIn: parent
                            text: qsTr("Try Again")
                            color: root.pAccentFg
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: pictures.ensureStarted() }
                    }
                }
            }

            // ---- 2. Calm API key setup card (no key configured) ----
            Item {
                objectName: "picturesSetupCard"
                visible: pictures.status === "ready" && !pictures.hasKey
                anchors.fill: parent

                MacShadow {
                    visible: isMac
                    x: setupBox.x
                    y: setupBox.y
                    width: setupBox.width
                    height: setupBox.height
                    radius: Mac.radius.sheet
                    shadow: Mac.shadow.composer
                }
                Rectangle {
                    id: setupBox
                    anchors.centerIn: parent
                    width: Math.min(440, parent.width - 48)
                    height: setupCol.implicitHeight + 52
                    radius: isMac ? Mac.radius.sheet : theme.radiusLg
                    color: root.pSurface
                    border.width: 1
                    border.color: root.pSep

                    Column {
                        id: setupCol
                        x: 26
                        y: 26
                        width: parent.width - 52
                        spacing: 12

                        Text {
                            width: parent.width
                            text: qsTr("Connect Gemini for Pictures")
                            color: root.pText
                            font: isMac ? Mac.font.title2 : Qt.font({ pixelSize: theme.textXl, weight: Font.DemiBold })
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            lineHeight: 1.35
                            text: qsTr("Pictures run locally with your own Gemini API key. Your key is stored with mode 600 in ~/.config/jarvis/gemini.env and never logged.")
                            color: root.pText2
                            font.pixelSize: 13
                        }
                        Row {
                            spacing: 6
                            Text {
                                text: qsTr("Get a key in")
                                color: root.pText2
                                font.pixelSize: 13
                            }
                            Text {
                                text: qsTr("Google AI Studio (aistudio.google.com/apikey)")
                                color: isMac ? theme.accentText : theme.accent
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                font.underline: linkHover.hovered
                                HoverHandler { id: linkHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: Qt.openUrlExternally("https://aistudio.google.com/apikey") }
                            }
                        }

                        Item { width: 1; height: 2 }

                        Rectangle {
                            width: parent.width
                            height: 36
                            radius: 8
                            color: isMac ? theme.canvas : theme.background
                            border.width: 1
                            border.color: keyField.activeFocus ? theme.accent : root.pSep

                            TextInput {
                                id: keyField
                                objectName: "picturesKeyField"
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                color: root.pText
                                font.family: monoFont
                                font.pixelSize: 13
                                selectByMouse: true
                                onAccepted: if (text.trim().length > 0 && !pictures.savingKey) {
                                    pictures.saveApiKey(text)
                                    text = ""
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: keyField.text.length === 0
                                    text: qsTr("Paste Gemini API key")
                                    color: root.pText3
                                    font: keyField.font
                                }
                            }
                        }

                        Text {
                            visible: pictures.keyError.length > 0
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: pictures.keyError
                            color: root.pDanger
                            font.pixelSize: 12
                        }

                        Rectangle {
                            readonly property bool keyReady: keyField.text.trim().length > 0 && !pictures.savingKey
                            width: parent.width
                            height: 34
                            radius: 8
                            color: keyReady ? theme.accent : (isMac ? theme.fillSubtle : theme.surface2)
                            border.width: keyReady ? 0 : 1
                            border.color: keyReady ? "transparent" : root.pSep
                            Text {
                                anchors.centerIn: parent
                                text: pictures.savingKey ? qsTr("Saving…") : qsTr("Save Key")
                                color: parent.keyReady ? root.pAccentFg : root.pText3
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            HoverHandler { cursorShape: parent.keyReady ? Qt.PointingHandCursor : Qt.ArrowCursor }
                            TapHandler {
                                onTapped: {
                                    if (parent.keyReady) {
                                        pictures.saveApiKey(keyField.text)
                                        keyField.text = ""
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- 3. Gallery Contact Sheet & Empty State ----
            Flickable {
                id: galleryFlick
                visible: pictures.status === "ready" && pictures.hasKey
                anchors.fill: parent
                contentWidth: width
                contentHeight: (root.combinedItems.length === 0 ? emptyCol.implicitHeight + 120 : sheetCol.implicitHeight + 32) + composer.cardHeight + 48
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.vertical: ScrollBar { policy: galleryFlick.contentHeight > galleryFlick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

                // Click outside popovers closes them
                TapHandler { onTapped: composer.closePopovers() }

                // Empty state: editorial starter prompts directly on the canvas (zero empty box)
                Column {
                    id: emptyCol
                    objectName: "picturesEmptyState"
                    visible: root.combinedItems.length === 0
                    x: Math.round((galleryFlick.width - width) / 2)
                    y: Math.max(36, Math.round((galleryFlick.height - composer.cardHeight - implicitHeight) * 0.36))
                    width: Math.min(600, galleryFlick.width - 48)
                    spacing: 0

                    Text {
                        width: parent.width
                        text: qsTr("Pictures")
                        color: root.pText
                        font: isMac ? Mac.font.pageTitle : Qt.font({ pixelSize: theme.textDisplay, weight: Font.Bold })
                    }
                    Item { width: 1; height: 6 }
                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: qsTr("Saved to %1. Pick a starting prompt or write your own below.").arg(pictures.picturesDir)
                        color: root.pText2
                        font.pixelSize: 13
                    }
                    Item { width: 1; height: 24 }
                    Rectangle { width: parent.width; height: 1; color: root.pSep }

                    Repeater {
                        model: root.starterPrompts
                        Item {
                            id: starter
                            required property var modelData
                            width: emptyCol.width
                            height: starterRow.implicitHeight + 24

                            Rectangle {
                                anchors.fill: parent
                                color: stHover.hovered ? root.pHover : "transparent"
                            }
                            RowLayout {
                                id: starterRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 14

                                // Aspect ratio miniature rectangle
                                Item {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: starter.modelData.w
                                        height: starter.modelData.h
                                        radius: 1.5
                                        color: "transparent"
                                        border.width: 1.35
                                        border.color: stHover.hovered ? root.pText : root.pText3
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    text: starter.modelData.prompt
                                    color: root.pText
                                    font.pixelSize: 13
                                    lineHeight: 1.35
                                }
                                Text {
                                    text: starter.modelData.aspect
                                    color: root.pText3
                                    font.family: monoFont
                                    font.pixelSize: 11
                                    font.features: { "tnum": 1 }
                                }
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: root.pSep
                            }
                            HoverHandler { id: stHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: composer.setPrompt(starter.modelData.prompt, starter.modelData.aspect)
                            }
                        }
                    }
                }

                // Justified Borderless Contact Sheet
                Column {
                    id: sheetCol
                    objectName: "picturesGallerySheet"
                    visible: root.combinedItems.length > 0
                    x: root.sheetPad
                    y: 16
                    width: root.sheetWidth
                    spacing: 8

                    Repeater {
                        model: root.justifiedRows
                        Row {
                            id: rowItem
                            required property var modelData
                            width: sheetCol.width
                            height: modelData.height
                            spacing: 8

                            Repeater {
                                model: rowItem.modelData.cells
                                Item {
                                    id: cell
                                    required property var modelData
                                    readonly property var it: modelData.item
                                    readonly property bool isLoading: it.kind === "loading"
                                    readonly property bool isError: it.kind === "error"
                                    width: modelData.w
                                    height: rowItem.height
                                    clip: true

                                    // --- A. Generating Shimmer Placeholder Tile ---
                                    Rectangle {
                                        visible: cell.isLoading
                                        anchors.fill: parent
                                        radius: 6
                                        color: theme.dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.045)
                                        clip: true

                                        // Luminous diagonal sweep (paused under reduceMotion)
                                        Rectangle {
                                            id: sweep
                                            visible: cell.isLoading && !theme.reduceMotion
                                            width: parent.width * 0.65
                                            height: parent.height * 1.6
                                            y: -parent.height * 0.3
                                            rotation: 18
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: "transparent" }
                                                GradientStop { position: 0.5; color: theme.dark ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(255, 255, 255, 0.65) }
                                                GradientStop { position: 1.0; color: "transparent" }
                                            }
                                            SequentialAnimation on x {
                                                running: cell.isLoading && !theme.reduceMotion
                                                loops: Animation.Infinite
                                                NumberAnimation { from: -cell.width * 0.8; to: cell.width * 1.25; duration: 1600; easing.type: Easing.InOutSine }
                                            }
                                        }

                                        Text {
                                            anchors.left: parent.left
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 12
                                            text: cell.it.status || qsTr("Generating…")
                                            color: root.pText2
                                            font.family: monoFont
                                            font.pixelSize: 11
                                            font.features: { "tnum": 1 }
                                        }
                                    }

                                    // --- B. Inline Error Tile with Retry ---
                                    Rectangle {
                                        visible: cell.isError
                                        anchors.fill: parent
                                        radius: 6
                                        color: root.pDangerBg
                                        border.width: 1
                                        border.color: Qt.alpha(root.pDanger, 0.35)

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 14
                                            spacing: 10

                                            Text {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                wrapMode: Text.Wrap
                                                elide: Text.ElideRight
                                                text: cell.it.error || qsTr("Generation failed.")
                                                color: root.pDanger
                                                font.pixelSize: 13
                                                lineHeight: 1.35
                                            }
                                            Row {
                                                spacing: 8
                                                Rectangle {
                                                    width: retryLbl.implicitWidth + 20
                                                    height: 26
                                                    radius: 6
                                                    color: root.pSurface
                                                    border.width: 1
                                                    border.color: root.pSep
                                                    Text {
                                                        id: retryLbl
                                                        anchors.centerIn: parent
                                                        text: qsTr("Retry")
                                                        color: root.pText
                                                        font.pixelSize: 12
                                                        font.weight: Font.Medium
                                                    }
                                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                                    TapHandler { onTapped: pictures.retryPending(cell.it.id) }
                                                }
                                                Rectangle {
                                                    width: disLbl.implicitWidth + 16
                                                    height: 26
                                                    radius: 6
                                                    color: disHover.hovered ? root.pHover : "transparent"
                                                    Text {
                                                        id: disLbl
                                                        anchors.centerIn: parent
                                                        text: qsTr("Dismiss")
                                                        color: root.pText2
                                                        font.pixelSize: 12
                                                    }
                                                    HoverHandler { id: disHover; cursorShape: Qt.PointingHandCursor }
                                                    TapHandler { onTapped: pictures.dismissPending(cell.it.id) }
                                                }
                                            }
                                        }
                                    }

                                    // --- C. Borderless Photograph Tile ---
                                    Item {
                                        visible: !cell.isLoading && !cell.isError
                                        anchors.fill: parent

                                        Rectangle {
                                            anchors.fill: parent
                                            color: theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.04)
                                        }
                                        Image {
                                            anchors.fill: parent
                                            source: !cell.isLoading && !cell.isError ? (cell.it.url || "") : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                            sourceSize.width: Math.max(320, Math.round(cell.width * 2))
                                            sourceSize.height: Math.max(320, Math.round(cell.height * 2))
                                        }

                                        // Quiet hover scrim (prompt + plain mono version mark if edited)
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 54
                                            opacity: tileHover.hovered ? 1.0 : 0.0
                                            Behavior on opacity {
                                                enabled: !theme.reduceMotion
                                                NumberAnimation { duration: 120 }
                                            }
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: "transparent" }
                                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.72) }
                                            }
                                            RowLayout {
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 10
                                                spacing: 8
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: cell.it.prompt || cell.it.filename || ""
                                                    color: "#FFFFFF"
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    readonly property int verCount: cell.it.filename ? pictures.versionChain(cell.it.filename).length : 1
                                                    visible: verCount > 1
                                                    text: "v" + verCount
                                                    color: Qt.rgba(1, 1, 1, 0.85)
                                                    font.family: monoFont
                                                    font.pixelSize: 11
                                                    font.features: { "tnum": 1 }
                                                }
                                            }
                                        }

                                        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: {
                                                composer.closePopovers()
                                                viewer.openImage(cell.it)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- 4. Floating Drafting Bar ----
            PicturesComposer {
                id: composer
                visible: pictures.status === "ready" && pictures.hasKey
                hasGallery: root.combinedItems.length > 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                z: 15
            }

            // ---- 5. Drag & Drop Reference Images ----
            DropArea {
                id: refDrop
                anchors.fill: parent
                enabled: pictures.status === "ready" && pictures.hasKey && !viewer.visible
                keys: ["text/uri-list"]
                onDropped: (event) => {
                    pictures.addReferenceUrls(event.urls)
                    event.acceptProposedAction()
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 10
                visible: refDrop.containsDrag
                radius: 12
                color: isMac ? theme.accentSubtle : theme.accentSoft
                border.width: 1.5
                border.color: theme.accent
                z: 25
                Text {
                    anchors.centerIn: parent
                    text: qsTr("Drop picture to add as reference")
                    color: root.pText
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }
            }

            // ---- 6. Full-Canvas Viewer & Mask Editor Overlay ----
            PicturesViewer {
                id: viewer
                objectName: "picturesViewer"
                visible: false
                anchors.fill: parent
                z: 30
                onClosed: viewer.visible = false
                onUseAsReference: (item) => {
                    if (item && item.filePath) pictures.addReferencePath(item.filePath)
                    viewer.visible = false
                    composer.focusInput()
                }
                onMoreLikeThis: (item) => {
                    viewer.visible = false
                    pictures.generateMoreLike(item)
                }
            }
        }
    }
}
