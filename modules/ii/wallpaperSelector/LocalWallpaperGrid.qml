import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import "WallpaperTileGeometry.js" as Geometry

Item {
    id: root

    signal wallpaperSelected(string path)
    signal toggleFeature(string path)

    clip: false
    focus: true
    activeFocusOnTab: true

    property int columns: 3
    property real previewCellAspectRatio: 16 / 9
    property bool showFeaturedOnly: false
    property int featureVersion: 0

    // Match the angle of the lower edge of SELECT. The third column
    // stays a fixed distance from the wedge regardless of screen size.
    property real slope: 0.286
    property real titleRowOffset: 0
    property real rowGap: 6
    property real desiredGap: 7
    property real rowStep: height / 4
    property real cardHeight: Math.max(1, rowStep - rowGap)
    property real rowHeight: cardHeight
    property real cardSkew: cardHeight * slope
    property real cardRadius: Math.min(28, cardHeight * 0.11)
    property real selectedBorderWidth: Math.max(2.5, Math.min(4, cardHeight * 0.022))
    property real middleColumnLift: -rowStep * 0.54
    property real rowShiftX: rowStep * slope
    property real columnStep: Math.min(width * 0.115, rowStep * 0.76)
    property real cardWidth: columnStep + cardSkew - desiredGap
    property real gridStartX: width - 3 * columnStep - 2 * rowShiftX
    readonly property real bottomVisibleLeftX: gridStartX + 3 * rowShiftX

    readonly property bool motionEnabled: WM.compositor === "niri"
        ? (NiriConfig.options.animations?.enable ?? true) : (Config.options.hyprland.animations?.enable ?? true)
    readonly property int fullyVisibleRows: Math.max(1, Math.floor(height / Math.max(1,rowStep)))
    // Fixed ring of visible rows plus two buffer rows. Crossing row zero or
    // any row boundary never re-creates the whole repeater.
    readonly property int poolRows: Math.max(6, fullyVisibleRows + 3)
    readonly property int visibleSlotCount: poolRows * columns
    property real scrollPosition: 0 // rendered position in row units
    property real scrollTarget: 0  // logical accumulated destination
    readonly property int firstPoolRow: Math.max(0, Math.floor(scrollPosition)-1)
    readonly property int scrollOffset: rowStart(Math.floor(scrollTarget))
    readonly property bool scrolling: scrollAnimation.running || glideAnimation.running || hoverQuiet.running || gridDrag.active
    property bool scrollQueued: false
    property bool immediateScroll: false
    // Short, bounded release glide in logical row units. Velocity is sampled
    // only during a held drag; wheel/touchpad never enter this path.
    property bool dragSampling: false
    property real dragVelocity: 0
    property real dragLastRow: 0
    property double dragLastMs: 0

    function cancelGlide() {
        if (glideAnimation.running) {
            glideAnimation.stop()
            scrollTarget = scrollPosition
        }
    }
    function beginDragMotion() {
        cancelGlide()
        if (dragSampling) return
        dragSampling = true
        dragVelocity = 0
        dragLastRow = scrollPosition
        dragLastMs = Date.now()
    }
    function moveDragged(row) {
        requestScroll(row,true)
        if (!dragSampling) return
        const now = Date.now()
        const dt = now-dragLastMs
        const displacement = scrollPosition-dragLastRow
        // Duplicate translations from a handler takeover are not fresh
        // velocity samples; a held pointer naturally ages the last movement.
        if (dt < 1 || Math.abs(displacement)<.0001) return
        const v = displacement*1000/dt
        // Smooth a recent sample, but discard old motion after a pause.
        const alpha = dt > 85 ? 1 : Math.min(1,dt/32)
        dragVelocity = dragVelocity*(1-alpha)+v*alpha
        dragLastRow = scrollPosition
        dragLastMs = now
    }
    function endDragMotion(released) {
        if (!dragSampling) return
        dragSampling = false
        const age = Math.max(0,Date.now()-dragLastMs)
        const v = dragVelocity*Math.max(0,1-age/140)
        dragVelocity = 0
        if (!released || !motionEnabled || !enabled || !visible || age >= 115 || Math.abs(v)<1.8) return
        const delta = Math.max(-1.5,Math.min(1.5,v*.105))
        const end = Math.max(0,Math.min(maxScrollRow,scrollPosition+delta))
        const distance = Math.abs(end-scrollPosition)
        if (distance<.10) return
        scrollAnimation.stop()
        immediateScroll = true
        scrollTarget = end
        glideAnimation.from = scrollPosition
        glideAnimation.to = end
        glideAnimation.duration = Math.round(200+90*distance/1.5)
        glideAnimation.start()
        hoveredIndex = -1
    }
    NumberAnimation {
        id: glideAnimation
        target: root; property: "scrollPosition"; easing.type: Easing.OutCubic
    }

    property int modelCount: {
        if (root.showFeaturedOnly)
            return Wallpapers.featuredPaths ? Wallpapers.featuredPaths.length : 0
        return Wallpapers.folderModel ? Wallpapers.folderModel.count : 0
    }

    readonly property int maxScrollRow: modelCount <= 0 ? 0 : Math.max(0, cellOf(modelCount-1).r-fullyVisibleRows+1)
    readonly property int maxScrollOffset: rowStart(maxScrollRow)
    function rowStart(r) { return r <= 0 ? 0 : 2 + columns*(r-1) }

    property int selectedIndex: 0
    property int hoveredIndex: -1
    property int currentIndex: 0
    property string selectedPath: ""
    property string previewPath: "" // stable visual selection, debounced for key repeat

    function pathAt(index) {
        const data = makeModelData(index)
        return data && !data.fileIsDir ? (data.filePath || FileUtils.trimFileProtocol(data.fileURL || "")) : ""
    }
    onSelectedIndexChanged: {
        selectedPath = pathAt(selectedIndex)
        if (!selectedPath) { visualPreviewTimer.stop(); previewTimer.stop(); return }
        visualPreviewTimer.restart()
        previewTimer.restart()
    }

    onShowFeaturedOnlyChanged: {
        requestScroll(0, true)
        clampScroll()
        Qt.callLater(selectCurrentWallpaper)
    }

    function cellOf(index) {
        if (index === 0) return { r: 0, c: 0 }
        if (index === 1) return { r: 0, c: 2 }
        return { r: 1 + Math.floor((index - 2) / 3), c: (index - 2) % 3 }
    }

    function indexAtCell(r, c) {
        if (r < 0 || c < 0 || c > 2)
            return -1
        if (r === 0) {
            if (c === 0 && modelCount > 0) return 0
            if (c === 2 && modelCount > 1) return 1
            return -1
        }
        const idx = 2 + (r - 1) * 3 + c
        return (idx >= 0 && idx < modelCount) ? idx : -1
    }

    function fixedY(index) {
        if (index < 2)
            return 0
        const row = 1 + Math.floor((index - 2) / 3)
        return root.rowHeight + root.titleRowOffset + root.rowGap
             + (row - 1) * root.rowStep
    }

    function makeModelData(idx) {
        if (root.showFeaturedOnly) {
            if (!Wallpapers.featuredPaths || idx < 0 || idx >= Wallpapers.featuredPaths.length)
                return null
            const path = FileUtils.trimFileProtocol(Wallpapers.featuredPaths[idx] || "")
            if (!path)
                return null
            const name = path.split("/").pop() || path
            return {
                filePath: path,
                fileURL: path.startsWith("file://") ? path : ("file://" + path),
                fileIsDir: false,
                fileName: name
            }
        }
        const m = Wallpapers.folderModel
        if (!m || idx < 0 || idx >= m.count)
            return null
        return {
            filePath: m.get(idx, "filePath") || "",
            fileURL:  m.get(idx, "fileURL")  || "",
            fileIsDir: !!m.get(idx, "fileIsDir"),
            fileName: m.get(idx, "fileName") || ""
        }
    }

    function clampScroll() {
        cancelGlide()
        scrollAnimation.stop()
        const bounded = Math.max(0, Math.min(maxScrollRow, scrollPosition))
        scrollPosition = bounded
        scrollTarget = Math.max(0, Math.min(maxScrollRow, scrollTarget))
        if (Math.abs(scrollTarget-bounded) > 0.001) requestScroll(scrollTarget, !motionEnabled)
    }
    function requestScroll(row, direct) {
        cancelGlide()
        scrollTarget = Math.max(0, Math.min(maxScrollRow, row))
        hoverQuiet.restart()
        root.hoveredIndex = -1
        if (direct || !motionEnabled) {
            scrollAnimation.stop(); scrollPosition = scrollTarget
            immediateScroll = true
            return
        }
        immediateScroll = false
        if (scrollQueued) return
        scrollQueued = true
        Qt.callLater(() => {
            scrollQueued = false
            // Several hardware events can arrive before a frame. Accumulate
            // once against the previous target, then retarget from actual pixels.
            if (immediateScroll) return
            if (!motionEnabled) { scrollAnimation.stop(); scrollPosition = scrollTarget; return }
            if (Math.abs(scrollPosition-scrollTarget) < .001) return
            scrollAnimation.stop()
            scrollAnimation.from = scrollPosition
            scrollAnimation.to = scrollTarget
            scrollAnimation.duration = Math.max(65, Math.min(145, Math.round(90+Math.abs(scrollTarget-scrollPosition)*20)))
            scrollAnimation.start()
        })
    }
    function scrollBy(delta) { cancelGlide(); requestScroll(scrollTarget + (delta>0 ? 1 : -1), false) }
    function ensureVisible(absIndex) {
        if (height < 1 || absIndex < 0 || modelCount === 0) return
        const cell = root.cellOf(absIndex)
        const first = Math.ceil(scrollTarget-.0001)
        const last = Math.floor(scrollTarget+fullyVisibleRows-1+.0001)
        // The middle column is raised by half a row; leave clearance at top.
        if (cell.c === 1 && cell.r === first && first > 0) requestScroll(first-1, false)
        else if (cell.r < first) requestScroll(cell.r, false)
        else if (cell.r > last) requestScroll(cell.r-fullyVisibleRows+1, false)
    }
    onMotionEnabledChanged: if (!motionEnabled) {
        cancelGlide()
        endDragMotion(false)
        requestScroll(scrollTarget,true)
    }
    onEnabledChanged: if (!enabled) { cancelGlide(); endDragMotion(false) }
    onVisibleChanged: if (!visible) { cancelGlide(); endDragMotion(false) }
    NumberAnimation { id:scrollAnimation; target:root;property:"scrollPosition";easing.type:Easing.OutCubic }
    Timer { id:hoverQuiet;interval:120;repeat:false }

    function moveSelection(delta) {
        cancelGlide()
        if (modelCount <= 0)
            return
        const cur = root.selectedIndex >= 0 ? root.selectedIndex : 0
        const start = root.cellOf(cur)
        let result = cur
        if (delta === 1 || delta === -1) {
            for (let c = start.c + delta; c >= 0 && c <= 2; c += delta) {
                const idx = root.indexAtCell(start.r, c)
                if (idx >= 0) {
                    result = idx
                    break
                }
            }
        } else {
            const dir = delta > 0 ? 1 : -1
            const maxRow = root.cellOf(modelCount - 1).r
            for (let r = start.r + dir; r >= 0 && r <= maxRow; r += dir) {
                const idx = root.indexAtCell(r, start.c)
                if (idx >= 0) {
                    result = idx
                    break
                }
            }
        }
        if (result === cur) return
        root.selectedIndex = result
        root.currentIndex = result
        ensureVisible(result)
    }

    Keys.onPressed: (event) => {
        // Alt+arrows are the selector's Back/Forward shortcuts, not movement.
        if (event.modifiers & Qt.AltModifier) { event.accepted = false; return }
        if (event.key === Qt.Key_Left) {
            moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Right) {
            moveSelection(1)
            event.accepted = true
        } else if (event.key === Qt.Key_Up) {
            moveSelection(-3)
            event.accepted = true
        } else if (event.key === Qt.Key_Down) {
            moveSelection(3)
            event.accepted = true
        } else if (event.key === Qt.Key_PageUp) {
            scrollBy(-3)
            event.accepted = true
        } else if (event.key === Qt.Key_PageDown) {
            scrollBy(3)
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            // Do not reopen another folder if the physical key is held while
            // the asynchronous model switches to its new directory.
            if (!event.isAutoRepeat) activateCurrent()
            event.accepted = true
        }
    }

    function activateCurrent() {
        cancelGlide()
        if (modelCount <= 0)
            return
        const idx = root.selectedIndex >= 0 ? root.selectedIndex : root.currentIndex
        const data = makeModelData(idx)
        if (!data)
            return

        if (data.fileIsDir) {
            const path = data.filePath || FileUtils.trimFileProtocol(data.fileURL || "")
            if (path) Wallpapers.setDirectory(path)
            return
        }

        const filePath = data.filePath || FileUtils.trimFileProtocol(data.fileURL || "")
        if (filePath)
            root.wallpaperSelected(filePath)
    }

    function previewCurrent() {
        if (modelCount <= 0)
            return
        const idx = root.selectedIndex >= 0 ? root.selectedIndex : root.currentIndex
        const data = makeModelData(idx)
        if (!data || data.fileIsDir)
            return
        const filePath = data.filePath || FileUtils.trimFileProtocol(data.fileURL || "")
        if (!filePath)
            return
        root.selectedPath = filePath
        root.previewPath = filePath
        visualPreviewTimer.stop()
        if (Config.options.background.enableWallpaperPreview)
            Wallpapers.startPreview(filePath)
    }

    function selectCurrentWallpaper() {
        cancelGlide()
        if (modelCount <= 0)
            return
        let currentPath = ""
        if (typeof Config !== "undefined" && Config.options && Config.options.background) {
            currentPath = Config.options.background.wallpaperPath
                || Config.options.background.path
                || Config.options.background.image
                || ""
        }
        if (!currentPath && typeof Wallpapers !== "undefined") {
            currentPath = Wallpapers.current
                || Wallpapers.currentPath
                || Wallpapers.wallpaperPath
                || Wallpapers.actualCurrent
                || ""
        }
        currentPath = FileUtils.trimFileProtocol(currentPath)
        for (let i = 0; currentPath && i < modelCount; ++i) {
            const data = makeModelData(i)
            if (!data || data.fileIsDir)
                continue
            const path = data.filePath || FileUtils.trimFileProtocol(data.fileURL || "")
            if (path === currentPath) {
                root.selectedIndex = i
                root.currentIndex = i
                root.selectedPath = path
                ensureVisible(i)
                previewTimer.stop(); visualPreviewTimer.stop()
                Qt.callLater(previewCurrent)
                return
            }
        }
        // If a filter/folder no longer contains the old identity, choose an
        // actual valid index, never reuse the previous folder's path.
        const index = Math.max(0, Math.min(modelCount-1, selectedIndex))
        selectedIndex = index; currentIndex = index
        selectedPath = pathAt(index)
        previewPath = selectedPath
        visualPreviewTimer.stop(); previewTimer.stop()

    }

    function selectWallpaperByPath(filePath) {
        cancelGlide()
        if (!filePath || filePath.length === 0)
            return

        if (modelCount <= 0)
            return

        const targetPath = FileUtils.trimFileProtocol(filePath)

        for (let i = 0; i < modelCount; ++i) {
            const data = makeModelData(i)

            if (!data || data.fileIsDir)
                continue

            const path =
                data.filePath
                || FileUtils.trimFileProtocol(data.fileURL || "")

            if (!path)
                continue

            if (FileUtils.trimFileProtocol(path) === targetPath) {
                // Выбираем эту карточку
                root.selectedIndex = i
                root.currentIndex = i
                root.selectedPath = path

                // Если карточка находится за пределами видимой области —
                // прокручиваем её в область видимости
                ensureVisible(i)

                // Сразу показываем превью именно этой карточки
                previewTimer.stop(); visualPreviewTimer.stop()

                Qt.callLater(() => {
                    previewCurrent()
                    forceActiveFocus()
                })

                return
            }
        }
    }

    Component.onCompleted: {
        Qt.callLater(() => {
            selectCurrentWallpaper()
            forceActiveFocus()
        })
    }

    onHeightChanged: {
        clampScroll()
        ensureVisible(selectedIndex)
    }

    Connections {
        target: Wallpapers.folderModel
        function onCountChanged() {
            if (root.showFeaturedOnly)
                return
            clampScroll()
            if (root.modelCount <= 0) { root.selectedIndex=-1; root.currentIndex=-1; root.selectedPath=""; root.previewPath=""; previewTimer.stop();visualPreviewTimer.stop() }
            else if (root.selectedIndex<0 || root.selectedIndex>=root.modelCount) { root.selectedIndex=Math.max(0,Math.min(root.modelCount-1,root.selectedIndex));root.currentIndex=root.selectedIndex }
            Qt.callLater(selectCurrentWallpaper)
        }
    }

    Connections {
        target: Wallpapers
        function onFeaturedPathsChanged() {
            if (!root.showFeaturedOnly)
                return
            clampScroll()
            if (root.modelCount <= 0) { root.selectedIndex=-1; root.currentIndex=-1; root.selectedPath=""; root.previewPath=""; previewTimer.stop();visualPreviewTimer.stop() }
            else Qt.callLater(selectCurrentWallpaper)
        }
    }

    // A held pointer scrolls the actual virtual ring, not an individual
    // recycled card. Qt only takes the exclusive grab after a real drag;
    // short taps and double-clicks remain with the card's MouseArea.
    DragHandler {
        id: gridDrag
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.TouchScreen
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType
        dragThreshold: 10
        xAxis.enabled: false
        yAxis.enabled: true
        enabled: root.modelCount > 0 && root.maxScrollRow > 0
        property real startRow: 0
        property real startY: 0
        onActiveChanged: {
            if (active) {
                root.forceActiveFocus(Qt.MouseFocusReason)
                root.requestScroll(root.scrollPosition,true)
                root.beginDragMotion()
                startRow=root.scrollPosition
                // Preserve the actual rendered origin; do not jump to a
                // previous queued wheel destination when beginning a drag.
                startY=activeTranslation.y
            } else {
                root.endDragMotion(true)
                hoverQuiet.restart()
            }
        }
        onTranslationChanged: if(active) root.moveDragged(startRow-(activeTranslation.y-startY)/Math.max(1,root.rowStep))
    }

    WheelHandler {
        id: wheelHandler
        target: root
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const pixel = event.pixelDelta.y
            const angle = event.angleDelta.y
            const type = event.device?.type ?? PointerDevice.Unknown
            const phased = event.phase !== Qt.NoScrollPhase
            const sign = n => n>0?1:-1
            if (pixel !== 0 || angle !== 0) root.cancelGlide()
            // Wayland mice can emit phased pixel-only events; that is still
            // a wheel, not a trackpad. True pad deltas stay proportional and
            // immediate, even when both pixel and angle values are present.
            // The Wayland seat may label a physical mouse as TouchPad.
            // A non-phased angular tick is a discrete wheel event regardless
            // of that label (actual Qt seat: pixel=15, angle=120, phase=0).
            // True phased touchpad gestures retain exact pixel movement.
            if(!phased && angle !== 0) {
                requestScroll(scrollTarget-sign(angle)*Math.max(.14,Math.abs(angle)/120*2.7),false)
            } else if(type === PointerDevice.TouchPad || (type === PointerDevice.Unknown && phased && pixel !== 0)) {
                if(pixel !== 0) requestScroll(scrollTarget-2.5*pixel/Math.max(1,rowStep),true)
                else if(angle !== 0) requestScroll(scrollTarget-2.5*angle/120,true)
            } else if(angle !== 0) {
                requestScroll(scrollTarget-sign(angle)*Math.max(.14,Math.abs(angle)/120*2.7),false)
            } else if(pixel !== 0) {
                if(type === PointerDevice.Mouse)
                    requestScroll(scrollTarget-sign(pixel)*Math.min(3.4,Math.max(.20,Math.abs(pixel)/40*2.7)),false)
                else requestScroll(scrollTarget-2.5*pixel/Math.max(1,rowStep),true)
            }
            if (pixel !== 0 || angle !== 0) event.accepted = true
        }
    }

    Repeater {
        id: slotRepeater
        model: root.visibleSlotCount

        delegate: Item {
            id: slotRoot
            required property int index
            property int slotIndex: index
            readonly property int rowSlot: Math.floor(slotIndex/root.columns)
            readonly property int absoluteRow: root.firstPoolRow + ((rowSlot-root.firstPoolRow%root.poolRows+root.poolRows)%root.poolRows)
            property int modelIndex: root.indexAtCell(absoluteRow,screenCol)
            property var modelData: root.makeModelData(modelIndex)

            property string filePath: modelData ? modelData.filePath : ""
            property string fileURL: modelData ? modelData.fileURL : ""
            property bool fileIsDir: modelData ? modelData.fileIsDir : false
            property string fileName: modelData ? modelData.fileName : ""

            readonly property real screenRow: absoluteRow-root.scrollPosition
            readonly property int screenCol: slotIndex%root.columns

            property real colLiftY: screenCol === 1 ? root.middleColumnLift : 0
            property real colLiftX: colLiftY * (root.cardSkew / Math.max(1, root.cardHeight))

            x: root.gridStartX
               + root.columnStep * screenCol
               + screenRow * root.rowShiftX
               + colLiftX
            y: screenRow * root.rowStep + colLiftY
            width: root.cardWidth
            height: root.cardHeight
            visible: modelData !== null && y+height>=-2 && y<=root.height+2
            z: absoluteRow*root.columns+screenCol

            Item {
                id: card
                anchors.fill: parent

                // Recycled virtual slots never replay an entrance translation
                // or scale under a stationary cursor while scrolling.
                WallpaperDirectoryItem {
                    id: dirItem
                    anchors.fill: parent
                    fileModelData: slotRoot.modelData ?? ({ fileName: "", filePath: "", fileIsDir: false })
                    itemIndex: slotRoot.modelIndex
                    selected: slotRoot.modelIndex === root.selectedIndex
                    drawSelectionOutline: false
                    acceptedButtons: Qt.NoButton // all actions belong to the guarded outer card
                    cornerRadius: root.cardRadius
                    slant: root.cardSkew
                    showLabel: true

                    // Передаем актуальное состояние featured из Wallpapers.featuredPaths с учетом версии
                    featured: {
                        const v = root.featureVersion;
                        const p = slotRoot.modelData ? (slotRoot.modelData.filePath || FileUtils.trimFileProtocol(slotRoot.modelData.fileURL || "")) : "";
                        const featured = Wallpapers.featuredPaths;
                        return p && featured && featured.indexOf(p) >= 0;
                    }

                    property color baseColor: {
                        const v = root.featureVersion;
                        const p = slotRoot.modelData ? (slotRoot.modelData.filePath || FileUtils.trimFileProtocol(slotRoot.modelData.fileURL || "")) : "";
                        const featured = Wallpapers.featuredPaths;
                        const isFeatured = p && featured && featured.indexOf(p) >= 0;
                        if (slotRoot.modelIndex === root.selectedIndex)
                            return ZzzStyle.accent;
                        if (isFeatured)
                            return ZzzStyle.gold;
                        return ZzzStyle.tile;
                    }
                    colBackground: cardMouseArea.isCardHovered ? Qt.lighter(baseColor, 1.15) : baseColor


                }

                Shape {
                    id: selectedOutline
                    anchors.fill:parent
                    visible: slotRoot.modelIndex===root.selectedIndex && slotRoot.modelIndex>=0
                    z:20; antialiasing:true
                    // Curve renderer provides analytic edge AA even when the
                    // window swapchain has no multisampling at fractional DPR.
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real inset: root.selectedBorderWidth/2+1
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: ZzzStyle.accent
                        strokeWidth: root.selectedBorderWidth
                        joinStyle: ShapePath.MiterJoin
                        capStyle: ShapePath.FlatCap
                        PathSvg {
                            path: Geometry.svg(selectedOutline.width, selectedOutline.height,
                                root.cardSkew, root.cardRadius, selectedOutline.inset)
                        }
                    }
                }

                MouseArea {
                    id: cardMouseArea
                    anchors.fill: parent

                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true
                    z: 30

                    property int pressedModelIndex: -1
                    property point pressInGrid: Qt.point(0,0)
                    property bool pressMoved: false
                    property bool cardDragging: false
                    property real cardDragOrigin: 0
                    property bool isCardHovered: !root.scrolling && containsMouse && !isOutside(mouseX, mouseY)

                    onIsCardHoveredChanged: {
                        if (isCardHovered) {
                            root.currentIndex = slotRoot.modelIndex;
                            root.hoveredIndex = slotRoot.modelIndex;
                        } else {
                            if (root.hoveredIndex === slotRoot.modelIndex) {
                                root.hoveredIndex = -1;
                            }
                        }
                    }

                    function isOutside(mx, my) {
                        const skewOffset = (my / card.height) * root.cardSkew;
                        const minX = skewOffset;
                        const maxX = card.width - root.cardSkew + skewOffset;
                        return mx < minX || mx > maxX;
                    }

                    onPositionChanged: (mouse) => {
                        cursorShape = gridDrag.active ? Qt.ClosedHandCursor : isOutside(mouse.x, mouse.y) ? Qt.ArrowCursor : Qt.PointingHandCursor
                        if (pressed) {
                            const p=mapToItem(root,mouse.x,mouse.y)
                            const dy=p.y-pressInGrid.y
                            if(Math.hypot(p.x-pressInGrid.x,dy)>10) {
                                pressMoved=true
                            }
                            // The card already owns a valid held button.
                            // Some Wayland seats do not grant the parent
                            // DragHandler exclusive ownership; use this same
                            // grid origin as a fallback, never drag a tile.
                            if((mouse.buttons & Qt.LeftButton) && !gridDrag.active && Math.abs(dy)>10) {
                                if(!cardDragging) {
                                    cardDragging=true
                                    cardDragOrigin=root.scrollPosition
                                    root.forceActiveFocus(Qt.MouseFocusReason)
                                    root.beginDragMotion()
                                }
                                root.moveDragged(cardDragOrigin-dy/Math.max(1,root.rowStep))
                            }
                        }
                    }

                    onPressed: (mouse) => {
                        pressedModelIndex=slotRoot.modelIndex
                        pressInGrid=mapToItem(root,mouse.x,mouse.y)
                        pressMoved=false
                        cardDragging=false
                        mouse.accepted=!isOutside(mouse.x,mouse.y) && slotRoot.modelData!==null
                        if(mouse.accepted && mouse.button===Qt.LeftButton) root.cancelGlide()
                    }
                    onReleased: {
                        if(cardDragging && !gridDrag.active) root.endDragMotion(true)
                        cardDragging=false
                    }
                    onCanceled: {
                        if(cardDragging && !gridDrag.active) root.endDragMotion(false)
                        pressMoved=true;pressedModelIndex=-1;cardDragging=false
                    }

                    onClicked: (mouse) => {
                        if (gridDrag.active || pressMoved || pressedModelIndex!==slotRoot.modelIndex || isOutside(mouse.x, mouse.y)) return;

                        if (mouse.button === Qt.RightButton) {
                            if (slotRoot.modelData && !slotRoot.modelData.fileIsDir) {
                                const p = slotRoot.modelData.filePath || FileUtils.trimFileProtocol(slotRoot.modelData.fileURL || "");
                                if (p) {
                                    const ext = p.split('.').pop().toLowerCase();
                                    if (['jpg', 'png', 'webp', 'gif', 'mp4'].includes(ext)) {
                                        root.toggleFeature(p);
                                    }
                                }
                            }
                            return;
                        }

                        if (!slotRoot.modelData) return
                        root.forceActiveFocus(Qt.MouseFocusReason)
                        root.selectedIndex = slotRoot.modelIndex;
                        root.currentIndex = slotRoot.modelIndex;
                        ensureVisible(slotRoot.modelIndex);

                        if (slotRoot.modelData && !slotRoot.modelData.fileIsDir) {
                            previewCurrent();
                        }
                    }

                    onDoubleClicked: (mouse) => {
                        if (gridDrag.active || pressMoved || pressedModelIndex!==slotRoot.modelIndex || isOutside(mouse.x, mouse.y)) return;
                        if (mouse.button === Qt.RightButton) return;

                        root.forceActiveFocus(Qt.MouseFocusReason)
                        root.selectedIndex = slotRoot.modelIndex;
                        root.currentIndex = slotRoot.modelIndex;
                        activateCurrent();
                    }
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: modelCount === 0
        z: 50
        Rectangle {
            width: Math.min(340, parent.width-30); height: 66
            x: Math.max(12, Math.min(parent.width-width-12, root.gridStartX+root.columnStep*1.1-width/2))
            y: (parent.height-height)/2
            radius:18;color:"#d81c1d20";border.width:1;border.color:ZzzStyle.line
            MaterialSymbol {x:17;anchors.verticalCenter:parent.verticalCenter;text:root.showFeaturedOnly?"favorite_border":"image_not_supported";iconSize:28;color:ZzzStyle.muted}
            Text {x:58;width:parent.width-70;anchors.verticalCenter:parent.verticalCenter;color:ZzzStyle.paper;text:root.showFeaturedOnly?Translation.tr("No featured wallpapers"):Translation.tr("No wallpapers found");font{family:ZzzStyle.body;pixelSize:17;weight:Font.DemiBold;italic:true}elide:Text.ElideRight}
        }
    }

    Timer {
        id:visualPreviewTimer
        interval:root.motionEnabled?145:0
        repeat:false
        onTriggered: if(root.selectedPath) root.previewPath=root.selectedPath
    }

    Timer {
        id: previewTimer
        interval: 1000
        repeat: false
        onTriggered: previewCurrent()
    }
}
