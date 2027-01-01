import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.dock

Item {
    id: root
    signal dismissed()
    property var dockMotion: null
    // Allows isolated visual tests to supply harmless storage rows instead of
    // scanning any mounted drives; normal use retains the existing discovery.
    property var fixturePlaces: null
    // Test fixtures never access real disks, even when simulated rows are selected.
    property var fixturePreviews: ({})
    readonly property bool artReady: ZzzStyle.liquid || backdrop.status === Image.Ready || backdrop.status === Image.Error
    readonly property real outerMargin: Math.min(100, Math.max(12, width * .07))
    readonly property real paneGap: Math.min(24, Math.max(10, width * .018))
    readonly property real usableWidth: Math.max(2, width - 2*outerMargin - paneGap)
    readonly property real paneWidth: Math.max(1, Math.min(420, usableWidth < 650 ? usableWidth*.39 : Math.max(240, usableWidth*.30)))
    readonly property real previewWidth: Math.max(1, Math.min(1180, usableWidth - paneWidth))
    property bool previewFocused: false
    property bool activationPending: false
    readonly property var selectedEntry: previewList.currentIndex >= 0 && previewList.currentIndex < previewEntries.length ? previewEntries[previewList.currentIndex] : null
    readonly property string selectedKey: selectedEntry?.thumbnailKey ?? selectedEntry?.textKey ?? ""
    property var thumbnailData: ({})
    property int thumbnailGeneration: 0

    function focusPreview() {
        if (!previewAllowed || previewLoading || previewError || !previewEntries.length) return
        if (previewList.currentIndex < 0) previewList.currentIndex = 0
        previewFocused = true
        previewList.forceActiveFocus()
    }
    function focusPlaces() {
        previewFocused = false
        places.forceActiveFocus()
    }
    function selectEntry(index, reveal) {
        if (!previewEntries.length) return
        previewList.currentIndex = Math.max(0, Math.min(index, previewEntries.length - 1))
        if (reveal) previewList.positionViewAtIndex(previewList.currentIndex, ListView.Contain)
    }
    function queueThumbnail() {
        thumbnailDelay.stop()
        ++thumbnailGeneration
        thumbnailData = ({})
        if (thumbnailProcess.running) thumbnailProcess.running = false
        if (previewAllowed && !previewLoading && selectedKey && fixturePlaces === null)
            thumbnailDelay.restart()
    }
    onSelectedEntryChanged: Qt.callLater(queueThumbnail)
    onSelectedKeyChanged: Qt.callLater(queueThumbnail)
    function iconFor(kind) {
        return ({folder:"folder",link:"link",image:"image",music:"music_note",video:"movie",archive:"inventory_2", text:"description", document:"article", pdf:"picture_as_pdf"})[kind] ?? "description"
    }
    function sizeText(bytes) {
        if (bytes === undefined || bytes === null) return ""
        if (bytes < 1024) return bytes + " B"
        if (bytes < 1048576) return (bytes/1024).toFixed(1) + " KiB"
        if (bytes < 1073741824) return (bytes/1048576).toFixed(1) + " MiB"
        return (bytes/1073741824).toFixed(1) + " GiB"
    }
    Timer {
        id: thumbnailDelay
        interval: 130
        repeat: false
        onTriggered: {
            if (!root.previewAllowed || root.previewLoading || !root.selectedKey) return
            if (thumbnailProcess.running) { restart(); return }
            thumbnailProcess.command = ["timeout", "--kill-after=0.25s", "2s", "python3", Quickshell.shellPath("scripts/storage-preview.py"),
                root.selectedEntry?.textKey ? "--text" : "--thumbnail", root.previewPath, root.selectedKey, String(root.thumbnailGeneration)]
            thumbnailProcess.running = true
        }
    }
    Process {
        id: thumbnailProcess
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (root.previewAllowed && data.token === root.thumbnailGeneration)
                        root.thumbnailData = data
                } catch (_) {}
            }
        }
    }
    readonly property var selectedPlace: places.currentIndex >= 0 && places.currentIndex < places.count ? places.model[places.currentIndex] : null
    readonly property string selectedPath: selectedPlace?.path ?? ""
    readonly property bool previewAllowed: visible && (dockMotion === null || (dockMotion.requested && !dockMotion.suspended))
    property string previewPath: ""
    property var previewEntries: []
    property bool previewLoading: false
    property bool previewError: false
    property bool previewTruncated: false
    property int previewGeneration: 0

    function queuePreview() {
        if (!previewAllowed || !selectedPath) return
        if (selectedPath === previewPath && !previewLoading) return
        ++previewGeneration
        previewPath = selectedPath
        previewEntries = []
        previewList.currentIndex = -1
        queueThumbnail()
        previewTruncated = false
        previewError = false
        previewLoading = true
        if (previewProcess.running) previewProcess.running = false
        previewDelay.restart()
    }
    onSelectedPathChanged: Qt.callLater(queuePreview)
    onPreviewAllowedChanged: {
        if (!previewAllowed) {
            previewDelay.stop()
            ++previewGeneration
            if (previewProcess.running) previewProcess.running = false
            queueThumbnail()
            if (!dockMotion || !dockMotion.requested) {
                previewFocused = false
                activationPending = false
            }
        } else { Qt.callLater(queuePreview); Qt.callLater(queueThumbnail) }
    }
    Component.onCompleted: Qt.callLater(queuePreview)

    Timer {
        id: previewDelay
        interval: 115; repeat: false
        onTriggered: {
            if (!root.previewAllowed || !root.previewLoading) return
            if (root.fixturePlaces !== null) {
                root.previewEntries = root.fixturePreviews[root.previewPath] ?? []
                root.previewLoading = false
                if (root.previewEntries.length) {
                    root.selectEntry(0, true)
                    if (root.previewFocused) root.focusPreview()
                } else if (root.previewFocused) root.focusPlaces()
                return
            }
            if (previewProcess.running) { restart(); return }
            previewProcess.requestToken = root.previewGeneration
            previewProcess.command = ["timeout", "--kill-after=0.25s", "2s", "python3",
                Quickshell.shellPath("scripts/storage-preview.py"), root.previewPath, String(root.previewGeneration)]
            previewProcess.running = true
        }
    }
    Process {
        id: previewProcess
        property int requestToken: -1
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return
                try {
                    const data = JSON.parse(text)
                    if (!root.previewAllowed || data.token !== root.previewGeneration) return
                    root.previewEntries = data.entries ?? []
                    root.previewError = !!data.error
                    root.previewTruncated = !!data.truncated
                    root.previewLoading = false
                    if (root.previewEntries.length) {
                        root.selectEntry(0, true)
                        if (root.previewFocused) root.focusPreview()
                    } else if (root.previewFocused) root.focusPlaces()
                } catch (_) {}
            }
        }
        onExited: {
            const finishedToken = requestToken
            Qt.callLater(() => {
                if (!root.previewAllowed || !root.previewLoading || finishedToken !== root.previewGeneration) return
                root.previewLoading = false
                root.previewError = true
                if (root.previewFocused) root.focusPlaces()
            })
        }
    }

    function launchStorage(args) {
        if (!previewAllowed || activationPending) return
        activationPending = true
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/storage-preview.py")].concat(args))
        dismissed()
    }

    function openPlace(place) {
        if (!place || !place.path) return
        launchStorage(["--open-place", place.path])
    }

    function openEntry(entry) {
        if (!entry || !entry.openKey || previewLoading || previewError || previewPath !== selectedPath) return
        launchStorage(["--open-entry", previewPath, entry.openKey])
    }

    Process {
        running: root.fixturePlaces === null
        command: ["python3", Quickshell.shellPath("scripts/storage-places.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return
                places.model = JSON.parse(text)
                places.currentIndex = 0
            }
        }
    }

    Image {
        id: backdrop
        anchors.fill: parent
        source: ZzzStyle.liquid ? "" : Qt.resolvedUrl("../../../assets/images/storage-menu-print.svg")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 2560
        smooth: true
        opacity: root.dockMotion ? root.dockMotion.backdropOpacity : 1
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.dockMotion ? root.dockMotion.backdropOpacity : 1
        visible: !ZzzStyle.liquid
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#80080a0c" }
            GradientStop { position: 0.53; color: "#48080a0c" }
            GradientStop { position: 1; color: "#45080a0c" }
        }
    }

    Rectangle {
        id: pane
        opacity: root.dockMotion ? root.dockMotion.surfaceOpacity : 1
        transform: Translate {
            x: root.dockMotion ? root.dockMotion.offsetX : 0
            y: root.dockMotion ? root.dockMotion.offsetY : 0
        }
        anchors.left: parent.left
        anchors.leftMargin: root.outerMargin
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 26
        width: root.paneWidth
        height: Math.max(1, Math.min(680, parent.height - 132, Math.max(Math.min(560,parent.height*.62), 89 + places.count * 61 + places.model.filter(p => p.total).length * 22)))
        // A discovered drive can arrive during entry; resize smoothly instead
        // of jumping the whole pane or blocking opening on a slow filesystem.
        Behavior on height {
            enabled: root.dockMotion !== null && !root.dockMotion.reducedMotion && root.dockMotion.progress > 0
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
        radius: ZzzStyle.windowRadius
        color: ZzzStyle.menuGlass
        border.width: 1
        border.color: ZzzStyle.windowEdge
        MouseArea { anchors.fill: parent }

        MenuHeading {
            x: 26; y: 16; height: 44; width: Math.max(1, parent.width - Math.min(106, parent.width * .35) - 62)
            text: "STORAGE"
            elide: Text.ElideRight
            color: ZzzStyle.paper
            font.pixelSize: parent.width >= 380 ? ZzzStyle.menuTitleSize : 28
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 23
            width: Math.min(106, parent.width * .35); height: 30; radius: 15
            color: "transparent"
            MenuHeading {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "FILES"
                secondary: true
                minimumPixelSize: 11
            }
        }

        ListView {
            id: places
            TouchpadScroll { view: places }
            objectName: "storagePlaces"
            anchors.fill: parent
            anchors.margins: 18
            anchors.topMargin: 76
            spacing: 5
            clip: true
            focus: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.fixturePlaces ?? [{title: "Home", icon: "home", path: Quickshell.env("HOME")}]
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.openPlace(model[currentIndex]); event.accepted = true }
            Keys.onEnterPressed: event => { if (!event.isAutoRepeat) root.openPlace(model[currentIndex]); event.accepted = true }
            Keys.onSpacePressed: event => { if (!event.isAutoRepeat) root.openPlace(model[currentIndex]); event.accepted = true }
            Keys.onRightPressed: event => { root.focusPreview(); event.accepted = true }
            Keys.onUpPressed: event => { currentIndex = Math.max(0,currentIndex-1); positionViewAtIndex(currentIndex,ListView.Contain); event.accepted=true }
            Keys.onDownPressed: event => { currentIndex = Math.min(count-1,currentIndex+1); positionViewAtIndex(currentIndex,ListView.Contain); event.accepted=true }
            delegate: StorageChoiceSurface {
                id: row
                selected: chosen
                required property var modelData
                required property int index
                readonly property bool chosen: ListView.isCurrentItem
                width: places.width
                height: modelData.total ? 78 : 56

                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 18
                    text: row.modelData.icon
                    iconSize: 26
                    color: row.foreground
                }
                Text {
                    x: 58; y: 6
                    width: parent.width - 105
                    text: row.modelData.title
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 14
                    elide: Text.ElideRight
                    font { family: ZzzStyle.body; pixelSize: 19; weight: Font.Black; italic: true }
                    color: row.foreground
                }
                Text {
                    x: 58; y: 30
                    width: parent.width - 105
                    text: row.modelData.total
                        ? row.modelData.path + "    " + (row.modelData.free / 1073741824).toFixed(1)
                          + " GiB free of " + (row.modelData.total / 1073741824).toFixed(1) + " GiB"
                        : row.modelData.path
                    elide: Text.ElideMiddle
                    color: row.secondaryForeground
                    font { family: ZzzStyle.body; pixelSize: 13; weight: Font.DemiBold }
                }
                Rectangle {
                    visible: !!row.modelData.total
                    x: 58; y: 55
                    width: parent.width - 105; height: 8; radius: 4
                    color: "#66000000"
                    Rectangle {
                        width: parent.width * (row.modelData.total ? row.modelData.used / row.modelData.total : 0)
                        height: parent.height; radius: 4
                        color: ZzzStyle.accent
                    }
                }
                MaterialSymbol {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "chevron_right"
                    iconSize: 28
                    color: row.foreground
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: places.currentIndex = row.index
                    onPositionChanged: places.currentIndex = row.index
                    onClicked: root.openPlace(row.modelData)
                }
            }
        }
    }
    // Second panel uses the original Storage surface geometry and colors.
    // Hover never launches applications; opening a location remains explicit.
    Rectangle {
        id: previewPane
        objectName: "storagePreviewPane"
        anchors.left: pane.right
        anchors.leftMargin: root.paneGap
        anchors.verticalCenter: pane.verticalCenter
        width: root.previewWidth
        height: pane.height
        opacity: pane.opacity
        transform: Translate { x: root.dockMotion ? root.dockMotion.offsetX : 0; y: root.dockMotion ? root.dockMotion.offsetY : 0 }
        radius: pane.radius
        color: pane.color
        border.width: pane.border.width
        border.color: pane.border.color
        MouseArea { anchors.fill: parent }
        MenuHeading {
            x: 26; y: 16; height: 44; width: Math.max(1, parent.width - Math.min(106, parent.width * .35) - 62)
            text: "PREVIEW"
            color: ZzzStyle.paper
            elide: Text.ElideRight
            font.pixelSize: parent.width >= 380 ? ZzzStyle.menuTitleSize : 28
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 24
            y: 23; width: Math.min(106, parent.width * .35); height: 30; radius: 15
            color: "transparent"
            MenuHeading {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.previewLoading ? "…" : root.previewError ? "—" : root.previewTruncated ? "40+" : String(root.previewEntries.length) + (root.previewEntries.length === 1 ? " ITEM" : " ITEMS")
                secondary: true
                minimumPixelSize: 11
            }
        }
        Text {
            x: 24; y: 57; width: Math.max(1,parent.width-48)
            text: (root.previewFocused ? "← Back · " : "→ Preview · ") + (root.selectedPlace?.title ?? "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: ZzzStyle.muted
            font { family: ZzzStyle.body; pixelSize: 14; weight: Font.DemiBold }
        }
        readonly property bool sideDetails: width >= 420
        ListView {
            id: previewList
            TouchpadScroll { view: previewList }
            objectName: "storagePreviewList"
            anchors.left: parent.left; anchors.leftMargin: 18
            anchors.top: parent.top; anchors.topMargin: 84
            anchors.right: previewPane.sideDetails ? detailCard.left : parent.right
            anchors.rightMargin: 12
            anchors.bottom: previewPane.sideDetails ? parent.bottom : detailCard.top
            anchors.bottomMargin: 18
            clip: true; spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            focus: false
            model: root.previewEntries
            Keys.onLeftPressed: event => { root.focusPlaces(); event.accepted = true }
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.openEntry(root.selectedEntry); event.accepted = true }
            Keys.onEnterPressed: event => { if (!event.isAutoRepeat) root.openEntry(root.selectedEntry); event.accepted = true }
            Keys.onSpacePressed: event => { if (!event.isAutoRepeat) root.openEntry(root.selectedEntry); event.accepted = true }
            Keys.onPressed: event => {
                if (!textFlick.visible) return
                if (event.key === Qt.Key_PageUp) {
                    textFlick.contentY = Math.max(0, textFlick.contentY - textFlick.height*.8)
                    event.accepted = true
                } else if (event.key === Qt.Key_PageDown) {
                    textFlick.contentY = Math.min(Math.max(0,textFlick.contentHeight-textFlick.height),textFlick.contentY+textFlick.height*.8)
                    event.accepted = true
                }
            }
            Keys.onUpPressed: event => { root.selectEntry(currentIndex-1,true); event.accepted=true }
            Keys.onDownPressed: event => { root.selectEntry(currentIndex+1,true); event.accepted=true }
            onMovementEnded: {
                if (!count) return
                const y = contentY + Math.min(height/2, Math.max(1,contentHeight-contentY-1))
                let at = indexAt(width/2,y)
                if (at < 0) at = indexAt(width/2,y+7)
                if (at < 0) at = indexAt(width/2,y-7)
                if (at >= 0) root.selectEntry(at,false)
            }
            visible: !root.previewLoading && !root.previewError
            delegate: Rectangle {
                id: previewRow
                required property var modelData
                required property int index
                readonly property bool chosen: ListView.isCurrentItem
                width: previewList.width; height: 47; radius: 12
                color: chosen && root.previewFocused ? ZzzStyle.menuSelection : ZzzStyle.menuCard
                border.width: chosen ? 1 : 0
                border.color: ZzzStyle.accent
                MaterialSymbol {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    text: root.iconFor(modelData.kind)
                    iconSize: 22; color: previewRow.chosen && root.previewFocused ? ZzzStyle.accent : modelData.kind === "folder" ? ZzzStyle.accent : ZzzStyle.muted
                }
                Text {
                    x: 48; anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(1,parent.width-62)
                    text: modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
                    color: previewRow.chosen && root.previewFocused ? ZzzStyle.accent : ZzzStyle.paper
                    font { family: ZzzStyle.body; pixelSize: 16; weight: Font.DemiBold }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: previewRow.modelData.openKey ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onEntered: if (!previewList.moving) root.selectEntry(previewRow.index,false)
                    onPositionChanged: if (!previewList.moving) root.selectEntry(previewRow.index,false)
                    onClicked: { root.selectEntry(previewRow.index,false); root.focusPreview(); root.openEntry(previewRow.modelData) }
                }
            }
            footer: Text {
                visible: root.previewTruncated
                width: previewList.width; height: visible ? 32 : 0
                text: "Open the folder for all files"
                color: ZzzStyle.muted; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                font { family: ZzzStyle.body; pixelSize: 12 }
            }
        }
        Rectangle {
            id: detailCard
            objectName: "storageFileDetail"
            anchors.right: parent.right; anchors.rightMargin: 18
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: previewPane.sideDetails ? Math.max(190, Math.min(630, parent.width * .56)) : parent.width - 36
            height: previewPane.sideDetails ? Math.max(1,parent.height-102) : Math.max(80, Math.min(176,(parent.height-102)*.40))
            radius: 12
            color: ZzzStyle.menuCard
            clip: true
            visible: !root.previewLoading && !root.previewError && !!root.selectedEntry
            readonly property bool textActive: typeof root.thumbnailData.text === "string"
            Column {
                id: centeredDetail
                objectName: "storageCenteredDetail"
                anchors.centerIn: parent
                width: Math.max(1,parent.width-24)
                spacing: 8
                visible: !detailCard.textActive
                Item {
                    width: parent.width
                    height: Math.max(26, Math.min(420, detailCard.height - 88, detailCard.height * .76))
                    Image {
                        id: thumb
                        objectName: "storageThumbnail"
                        anchors.fill: parent
                        source: detailCard.visible ? root.thumbnailData.source ?? "" : ""
                        asynchronous: true; cache: false
                        fillMode: Image.PreserveAspectFit
                        visible: status === Image.Ready
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !thumb.visible
                        text: root.iconFor(root.selectedEntry?.kind)
                        iconSize: Math.min(52, parent.height*.8)
                        color: ZzzStyle.accent
                    }
                }
                Text {
                    objectName: "storageSelectedFileName"
                    width: parent.width
                    text: root.selectedEntry?.name ?? ""
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    color: ZzzStyle.paper
                    elide: Text.ElideRight
                    font { family: ZzzStyle.body; pixelSize: 15; weight: Font.DemiBold }
                }
                Text {
                    width: parent.width
                    text: (root.selectedEntry?.kind ?? "").toUpperCase() + (root.sizeText(root.selectedEntry?.size) ? " · " + root.sizeText(root.selectedEntry?.size) : "")
                        + (root.thumbnailData.page ? "\nPage " + root.thumbnailData.page : root.thumbnailData.width ? "\n" + root.thumbnailData.width + " × " + root.thumbnailData.height : "")
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: ZzzStyle.muted
                    font { family: ZzzStyle.body; pixelSize: 12 }
                }
            }
            Item {
                anchors.fill: parent; anchors.margins: 12
                visible: detailCard.textActive
                Text {
                    id: textFileTitle
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    text: root.selectedEntry?.name ?? ""
                    font { family: ZzzStyle.body; pixelSize: 15; weight: Font.DemiBold }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: ZzzStyle.paper
                }
                Text {
                    id: textFileFooter
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    text: (root.thumbnailData.truncated ? "Preview excerpt" : "Plain text") + (textFlick.contentHeight > textFlick.height ? " · PgUp/PgDn" : "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: ZzzStyle.muted
                    font { family: ZzzStyle.body; pixelSize: 10 }
                }
                Flickable {
                    id: textFlick
                    TouchpadScroll { view: textFlick }
                    objectName: "storageTextFlick"
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: textFileTitle.bottom; anchors.topMargin: 8
                    anchors.bottom: textFileFooter.top; anchors.bottomMargin: 5
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    contentWidth: width
                    contentHeight: fileText.implicitHeight
                    Text {
                        id: fileText
                        objectName: "storagePlainText"
                        width: Math.max(1,textFlick.width-6)
                        text: root.thumbnailData.text === "" ? "Empty file" : root.thumbnailData.text ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        color: ZzzStyle.paper
                        font { family: "monospace"; pixelSize: 12 }
                        onTextChanged: textFlick.contentY = 0
                    }
                    Rectangle {
                        parent: textFlick
                        anchors.right: parent.right
                        width: 3
                        radius: 2
                        height: Math.max(10, textFlick.height * textFlick.visibleArea.heightRatio)
                        y: textFlick.visibleArea.yPosition * textFlick.height
                        color: ZzzStyle.muted
                        opacity: .7
                        visible: textFlick.contentHeight > textFlick.height
                    }
                }
            }
        }
        Text {
            anchors.centerIn: previewList
            width: Math.max(1,previewList.width-24)
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            visible: root.previewLoading || root.previewError || root.previewEntries.length === 0
            text: root.previewLoading ? "Loading…" : root.previewError ? "Preview unavailable" : root.selectedPath ? "No visible files in preview" : "Select a location"
            color: ZzzStyle.muted
            font { family: ZzzStyle.body; pixelSize: 16; weight: Font.DemiBold }
        }
    }
    function prepareFocus() {
        if (previewFocused && previewEntries.length) focusPreview()
        else if (previewFocused && previewLoading) places.forceActiveFocus()
        else focusPlaces()
        queuePreview()
    }
}
