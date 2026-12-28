import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import QtCore

MouseArea {
    id: root

    property int columns: 3
    property real previewCellAspectRatio: 16 / 9
    property bool useDarkMode: Appearance.m3colors.darkmode
    property bool filterFieldFocused: false

    property bool showFeaturedOnly: false
    property string activeDirKey: "wallpapers"

    readonly property bool featuresEnabled: Wallpapers.featuredPaths.length > 0

    // Список элементов для циклической навигации по Tab
    property var focusableItems: [
        gridLoader.item,
        backBtn,
        homeBtn,
        wallsBtn,
        featBtn,
        filterField,
        randomBtn,
        selectAction
    ]
    property int currentFocusIndex: -1

    function cycleFocus(step) {
        const focusedIndex = focusableItems.findIndex(item => item && item.activeFocus)
        if (focusedIndex >= 0) currentFocusIndex = focusedIndex
        for (let i = 0; i < focusableItems.length; ++i) {
            currentFocusIndex = (currentFocusIndex + step + focusableItems.length) % focusableItems.length
            const target = focusableItems[currentFocusIndex]
            if (target && target.enabled && target.visible) {
                target.forceActiveFocus(step > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason)
                return
            }
        }
    }

    function focusNext() { cycleFocus(1) }
    function focusPrev() { cycleFocus(-1) }

    function toggleFeature(path) {
        Wallpapers.toggleFeatured(path)
        if (showFeaturedOnly && !featuresEnabled)
            openWallpapers()
    }

    function clearFilter() {
        gridLoader.item?.cancelGlide()
        filterField.text = ""
        if (typeof Wallpapers !== "undefined") {
            if (typeof Wallpapers.setFilter === "function") {
                Wallpapers.setFilter("")
            } else if (Wallpapers.folderModel) {
                if (typeof Wallpapers.folderModel.setFilterWildcard === "function") {
                    Wallpapers.folderModel.setFilterWildcard("*")
                } else if (Wallpapers.folderModel.nameFilters !== undefined) {
                    Wallpapers.folderModel.nameFilters = ["*"]
                }
            }
        }
    }

    readonly property bool wallpapersEnabled: true

    Component.onCompleted: {
        if (activeDirKey === "wallpapers" && !showFeaturedOnly) {
            openWallpapers()
        }
    }

    readonly property color accent: ZzzStyle.accent
    readonly property bool glassAvailable: GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown
    readonly property color background: ZzzStyle.panel
    readonly property color panel: ZzzStyle.ink
    readonly property color textPrimary: ZzzStyle.paper
    readonly property color textSecondary: ZzzStyle.paper

    property string previewSource: {
        const g = gridLoader.item
        const fromGrid = g && g.previewPath ? g.previewPath : ""
        const p = fromGrid
            || Wallpapers.previewPath
            || Wallpapers.confirmedPath
            || Config.options.background.wallpaperPath
            || ""
        return p
    }

    onPreviewSourceChanged: ZzzStyle.preview = previewSource
    Component.onDestruction: ZzzStyle.preview = ""

    function applySelectedWallpaper(filePath) {
        if (GlobalStates.wallpaperSelectorTarget === "lockWall") {
            Wallpapers.select(filePath, root.useDarkMode, finalPath => {
                Config.options.background.lockWall = finalPath
                GlobalStates.wallpaperSelectorTarget = "wallpaper"
                fadeOut()
            })
        } else {
            if (Config.options.background.enableWallpaperPreview)
                Wallpapers.stopPreview()
            Wallpapers.select(filePath, root.useDarkMode)
            fadeOut()
        }
    }

    function fadeOut() {
        gridLoader.item?.cancelGlide()
        // The parent owns the one reversible exit. Do not clear the visible
        // grid or reset its opacity mid-transition; a new open resets the filter.
        GlobalStates.wallpaperSelectorOpen = false
    }

    function selectWallpaperPath(filePath) {
        if (!filePath || filePath.length === 0)
            return
        root.applySelectedWallpaper(filePath)
    }

    function focusGrid(reason = Qt.OtherFocusReason) {
        const g = gridLoader.item
        if (g && g.enabled && g.visible) g.forceActiveFocus(reason)
    }

    function moveSelection(delta) {
        const g = gridLoader.item
        if (g && g.moveSelection) {
            // A visible selection moved by keyboard is now the focused grid.
            // Enter/Space must not activate a stale focused toolbar button.
            focusGrid()
            g.moveSelection(delta)
        }
    }

    function openHome() {
        clearFilter()
        root.showFeaturedOnly = false
        root.activeDirKey = "home"
        Wallpapers.setDirectory(`${Directories.home}`)
    }

    function openWallpapers() {
        clearFilter()
        root.showFeaturedOnly = false
        root.activeDirKey = "wallpapers"
        directoryCheck.running = true
    }

    Process {
        id: directoryCheck
        readonly property string directory: Directories.pictures.replace(/^file:\/\//, "") + "/Wallpapers"
        command: ["test", "-d", directory]
        onExited: code => {
            if (root.activeDirKey !== "wallpapers") return
            if (code === 0) Wallpapers.setDirectory(directory)
            else root.openHome()
        }
    }

    function openFeatures() {
        clearFilter()
        if (!featuresEnabled) return;
        root.showFeaturedOnly = true
        root.activeDirKey = "features"
    }

    acceptedButtons: Qt.BackButton | Qt.ForwardButton
    onPressed: event => {
        if (event.button === Qt.BackButton)
            Wallpapers.navigateBack()
        else if (event.button === Qt.ForwardButton)
            Wallpapers.navigateForward()
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.filterFieldFocused) {
                root.focusGrid()
                event.accepted = true
                return
            }
            Wallpapers.stopPreview()
            GlobalStates.wallpaperSelectorOpen = false
            event.accepted = true
            return
        }

        // Обработка Tab для циклического переключения фокуса
        if (event.key === Qt.Key_Tab) {
            if (event.modifiers & Qt.ShiftModifier) {
                focusPrev()
            } else {
                focusNext()
            }
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Backtab) {
            focusPrev()
            event.accepted = true
            return
        }

        if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left) {
            Wallpapers.navigateBack()
            event.accepted = true
            return
        }
        if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Right) {
            Wallpapers.navigateForward()
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Up && !root.filterFieldFocused) {
            root.moveSelection(-root.columns)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Down && !root.filterFieldFocused) {
            root.moveSelection(root.columns)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Left && !root.filterFieldFocused) {
            root.moveSelection(-1)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Right && !root.filterFieldFocused) {
            root.moveSelection(1)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (event.isAutoRepeat) { event.accepted = true; return }
            if (!root.filterFieldFocused) {
                if (backBtn.activeFocus) {
                    Wallpapers.stopPreview()
                    GlobalStates.wallpaperSelectorOpen = false
                } else if (homeBtn.activeFocus) {
                    root.openHome()
                } else if (wallsBtn.activeFocus) {
                    root.openWallpapers()
                } else if (featBtn.activeFocus) {
                    root.openFeatures()
                } else if (randomBtn.activeFocus && randomBtn.enabled) {
                    Wallpapers.randomFromCurrentFolder()
                } else if (selectAction.activeFocus && selectAction.enabled) {
                    const g = gridLoader.item
                    if (g && g.activateCurrent)
                        g.activateCurrent()
                } else {
                    const g = gridLoader.item
                    if (g && g.activateCurrent)
                        g.activateCurrent()
                }
            }
            event.accepted = true
            return
        }
        if (event.text.length > 0 && !root.filterFieldFocused && event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) {
            filterField.forceActiveFocus()
            filterField.text += event.text
            event.accepted = true
            return
        }
    }

    anchors.fill: parent
    focus: true
    hoverEnabled: true

    Rectangle {
        anchors.fill: parent
        color: root.background
        z: 0
    }

    Image {
        id: fullPreview
        retainWhileLoading: true
        // A retained image is swapped only after the grid's quiet selection
        // period; do not restart a zoom on every rapid arrow or asset decode.
        anchors.fill: parent
        z: 1
        source: {
            const s = root.previewSource
            if (!s || s.length === 0)
                return ""
            if (s.startsWith("file://") || s.startsWith("http"))
                return s
            return "file://" + s
        }
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
        opacity: status === Image.Error || status === Image.Null ? 0 : 1
        Behavior on opacity {
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
    }

    Rectangle {
        anchors.fill: parent
        z: 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.32; color: "transparent" }
            GradientStop { position: 0.72; color: "#85070709" }
            GradientStop { position: 1; color: "#ce070709" }
        }
    }

    // Restore the wallpaper selector's own original angular controls.
    AbstractButton {
        id: backBtn
        x: 32; y: 28; z: 100; width: 80; height: 44
        text: Translation.tr("Back")
        hoverEnabled: true; focusPolicy: Qt.StrongFocus
        HoverHandler { enabled: backBtn.enabled; cursorShape: Qt.PointingHandCursor }
        property real hoverProgress: hovered ? 1 : 0
        Behavior on hoverProgress { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        background: Canvas {
            id: backShape
            onPaint: {
                const c=getContext("2d"), w=width, h=height, oval=h/2
                c.clearRect(0,0,w,h); c.beginPath(); c.moveTo(0,1); c.lineTo(w-oval,1)
                c.bezierCurveTo(w+2,1,w+2,h-1,w-oval,h-1); c.lineTo(18,h-1); c.closePath()
                c.fillStyle="rgba(0,0,0,"+(.35+.15*backBtn.hoverProgress)+")"; c.fill()
                c.strokeStyle=backBtn.activeFocus?"#ff3b22":"#ba2b18"; c.lineWidth=backBtn.activeFocus?4:2+backBtn.hoverProgress
                c.lineJoin="round"; c.lineCap="round"; c.stroke()
            }
            Component.onCompleted: requestPaint()
            onWidthChanged: requestPaint(); onHeightChanged: requestPaint()
            Connections { target: backBtn; function onHoverProgressChanged(){backShape.requestPaint()} function onActiveFocusChanged(){backShape.requestPaint()} }
        }
        contentItem: Item {
            Image {
                anchors.centerIn: parent; width:32; height:32
                source: Qt.resolvedUrl("../../../assets/icons/back-button.svg")
                fillMode: Image.PreserveAspectFit
                layer.enabled: root.glassAvailable
                layer.effect: ColorOverlay { color: backBtn.activeFocus?"#ff3b22":backBtn.hovered?"#e9341e":"#ba2b18" }
                visible: root.glassAvailable
            }
            MaterialSymbol {
                anchors.centerIn: parent; visible: !root.glassAvailable
                text: "undo"; iconSize: 28; color: backBtn.activeFocus?"#ff3b22":backBtn.hovered?"#e9341e":"#ba2b18"
            }
        }
        onClicked: { Wallpapers.stopPreview(); GlobalStates.wallpaperSelectorOpen = false }
    }
    Rectangle {
        x: backBtn.x + backBtn.width + 6; y: backBtn.y
        width: 194; height: 44; z: 100; radius: 22
        color: "#dc0b0b0c"; border.width: 2; border.color: ZzzStyle.line
        Rectangle {
            width:44; height:44; radius:22; anchors.left:parent.left; anchors.verticalCenter:parent.verticalCenter
            color:"#2e000000"; border.width:2; border.color:ZzzStyle.line
            MaterialSymbol { anchors.centerIn:parent; text:"wallpaper"; iconSize:24; color:"#e2e2e1" }
        }
        Text {
            x:55; width:parent.width-65; anchors.verticalCenter:parent.verticalCenter
            text:"WALLPAPERS"; color:ZzzStyle.paper
            font {family:ZzzStyle.display;pixelSize:16;weight:Font.Black;italic:true}
            minimumPixelSize:12; fontSizeMode:Text.HorizontalFit
        }
    }
    AbstractButton {
        id: randomBtn
        width:44; height:44; x: wallpaperGrid.x+wallpaperGrid.width-width-68; y:backBtn.y; z:50
        text:Translation.tr("Random wallpaper"); hoverEnabled:true; focusPolicy:Qt.StrongFocus
        enabled:(gridLoader.item?.modelCount??0)>0; opacity:enabled?1:.4
        HoverHandler { enabled:randomBtn.enabled; cursorShape:Qt.PointingHandCursor }
        ToolTip.visible: hovered; ToolTip.text: text
        background:Rectangle { radius:22; color:randomBtn.hovered?Qt.lighter(root.panel,1.20):root.panel; border.width:randomBtn.activeFocus?3:2; border.color:randomBtn.activeFocus?root.accent:ZzzStyle.line; Behavior on color { ColorAnimation{duration:120} } }
        contentItem:MaterialSymbol { text:"casino"; iconSize:24; color:root.textSecondary; horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter }
        onClicked:Wallpapers.randomFromCurrentFolder()
    }
    Item {
        id: selectButton
        anchors { right:parent.right; top:parent.top; bottom:parent.bottom }
        width:Math.min(parent.height*.143,parent.width*.1); z:40
        Item {
            id: selectAction
            anchors.fill: parent
            activeFocusOnTab:true
            enabled:(gridLoader.item?.modelCount??0)>0; opacity:enabled?1:.4
            Accessible.role:Accessible.Button; Accessible.name:Translation.tr("Select")
            readonly property bool hovered: selectMouse.containsMouse&&triangleContains(selectMouse.mouseX,selectMouse.mouseY)
            readonly property bool down: selectMouse.pressed&&hovered
            function triangleContains(x,y) {return x>=Math.abs(2*y/Math.max(1,height)-1)*width && x<=width && y>=0 && y<=height}
            function activate(){const g=gridLoader.item;if(enabled&&g&&g.activateCurrent)g.activateCurrent()}
            Accessible.onPressAction: activate()
            Item {
                anchors.fill:parent
                Shape {
                    anchors.fill:parent
                    ShapePath {
                        fillColor:selectAction.hovered&&selectAction.enabled?Qt.lighter(root.accent,1.15):root.accent
                        strokeColor:selectAction.activeFocus?root.panel:"transparent"; strokeWidth:selectAction.activeFocus?3:0
                        Behavior on fillColor { ColorAnimation{duration:155} }
                        startX:0; startY:selectAction.height/2
                        PathLine{x:selectAction.width;y:0} PathLine{x:selectAction.width;y:selectAction.height} PathLine{x:0;y:selectAction.height/2}
                    }
                }
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        const c=getContext("2d"); c.clearRect(0,0,width,height); c.save()
                        c.beginPath();c.moveTo(0,height/2);c.lineTo(width,0);c.lineTo(width,height);c.closePath();c.clip()
                        c.fillStyle="rgba(0,0,0,0.32)"; for(let y=2;y<height;y+=4)for(let x=2;x<width;x+=4)c.fillRect(x,y,2,2)
                        c.restore()
                    }
                    onWidthChanged:requestPaint();onHeightChanged:requestPaint();Component.onCompleted:requestPaint()
                }
            }
            Item {
                anchors.fill:parent
                Item {
                    width:168;height:66; anchors.centerIn:parent; anchors.horizontalCenterOffset: parent.width*.13
                    rotation:-90
                    scale: Math.min(1.15,selectAction.width/152)*(selectAction.down ? .89 : selectAction.hovered?1.08:1)
                    Behavior on scale{NumberAnimation{duration:125;easing.type:Easing.OutCubic}}
                    Shape {
                        anchors.fill:parent
                        ShapePath {fillColor:root.accent;strokeColor:root.panel;strokeWidth:5;startX:9;startY:23;PathLine{x:84;y:3}PathLine{x:159;y:23}PathLine{x:163;y:61}PathLine{x:5;y:61}PathLine{x:9;y:23}}
                        ShapePath {fillColor:root.panel;strokeColor:"transparent";strokeWidth:0; startX:29;startY:23;PathLine{x:84;y:10}PathLine{x:139;y:23}PathLine{x:29;y:23}}
                    }
                    Text {anchors.horizontalCenter:parent.horizontalCenter;y:22;text:"SELECT";color:root.panel;font{family:ZzzStyle.display;pixelSize:38;weight:Font.Black;italic:true}}
                }
            }
            MouseArea {
                id:selectMouse;anchors.fill:parent;hoverEnabled:true
                cursorShape:selectAction.enabled&&selectAction.triangleContains(mouseX,mouseY)?Qt.PointingHandCursor:Qt.ArrowCursor
                onPressed:mouse=>{if(!selectAction.triangleContains(mouse.x,mouse.y))mouse.accepted=false}
                onClicked:mouse=>{if(selectAction.triangleContains(mouse.x,mouse.y)){selectAction.forceActiveFocus();selectAction.activate()}}
            }
        }
    }

    Item {
        id: wallpaperGrid
        anchors {
            left: parent.left
            right: selectButton.left
            top: parent.top
            bottom: parent.bottom
            rightMargin: 7
        }
        z: 10

        Loader {
            id: gridLoader
            anchors.fill: parent
            sourceComponent: localGridComponent
            onLoaded: Qt.callLater(() => root.focusGrid())
        }

        Connections {
            target: Wallpapers

            function onRandomWallpaperSelected(filePath) {
                const grid = gridLoader.item

                if (grid && grid.selectWallpaperByPath) {
                    grid.selectWallpaperByPath(filePath)
                }
            }
        }

        Component {
            id: localGridComponent
            LocalWallpaperGrid {
                columns: 3
                slope: 2 * selectButton.width / Math.max(1, root.height)
                previewCellAspectRatio: root.previewCellAspectRatio
                showFeaturedOnly: root.showFeaturedOnly

                onWallpaperSelected: path => root.selectWallpaperPath(path)
                onToggleFeature: path => root.toggleFeature(path)
            }
        }
    }

    Text {
        anchors.centerIn: parent
        width: Math.max(1, parent.width - 48)
        horizontalAlignment: Text.AlignHCenter
        visible: gridLoader.item?.modelCount === 0
        z: 11
        text: root.showFeaturedOnly ? Translation.tr("No featured wallpapers") : Translation.tr("No wallpapers found")
        font { family: ZzzStyle.body; pixelSize: 18; weight: Font.Medium }
        color: ZzzStyle.paper
        style: Text.Raised
        styleColor: "#90000000"
        elide: Text.ElideRight
    }

    // Only the bottom toolbar is rounded frosted glass. One downsampled blur
    // is shared by all four row masks, not one full-wallpaper blur per button.
    Item {
        id: toolbarGlass
        x:leftSidebar.x; y:leftSidebar.y; width:leftSidebar.width; height:leftSidebar.height; z:29
        visible: root.glassAvailable && fullPreview.status === Image.Ready
        ShaderEffectSource {
            id: toolbarCapture
            sourceItem: fullPreview
            sourceRect: Qt.rect(toolbarGlass.x,toolbarGlass.y,toolbarGlass.width,toolbarGlass.height)
            textureSize: Qt.size(Math.max(1,Math.ceil(toolbarGlass.width/2)),Math.max(1,Math.ceil(toolbarGlass.height/2)))
            anchors.fill:parent; visible:false; live:false
            onSourceRectChanged: if (toolbarGlass.visible) scheduleUpdate()
            onTextureSizeChanged: if (toolbarGlass.visible) scheduleUpdate()
            Connections {
                target: toolbarGlass
                function onVisibleChanged() { if (toolbarGlass.visible) toolbarCapture.scheduleUpdate() }
            }
            Connections {
                target: fullPreview
                function onStatusChanged() { if (fullPreview.status === Image.Ready) toolbarCapture.scheduleUpdate() }
                function onSourceChanged() { if (toolbarGlass.visible) toolbarCapture.scheduleUpdate() }
                function onOpacityChanged() { if (toolbarGlass.visible) toolbarCapture.scheduleUpdate() }
            }
        }
        FastBlur { id:toolbarBlur; anchors.fill:parent;source:toolbarCapture;radius:28;visible:false;transparentBorder:false }
        Item {
            id:toolbarMask; anchors.fill:parent;visible:false
            Repeater { model:4; Rectangle { required property int index; x:index*leftSidebar.step; y:index*(leftSidebar.btnHeight+leftSidebar.spacing); width:leftSidebar.btnWidth;height:leftSidebar.btnHeight;radius:height/2;color:"white" } }
        }
        OpacityMask { anchors.fill:parent;source:toolbarBlur;maskSource:toolbarMask;visible:toolbarGlass.visible }
    }
    Column {
        id:leftSidebar
        anchors.bottom:parent.bottom; anchors.bottomMargin:40
        width:btnWidth+step*3; spacing:6; z:30
        property real btnHeight:46
        property real btnWidth:Math.min(210,Math.max(168,root.width*.15))
        property real cardSkewVal:gridLoader.item?gridLoader.item.cardSkew:60
        property real cardHeightVal:gridLoader.item?gridLoader.item.cardHeight:140
        property real step:Math.max(0,Math.min(22,(btnHeight+spacing)*cardSkewVal/Math.max(1,cardHeightVal)))
        x: {
            const grid=gridLoader.item
            if(grid) return Math.max(20,wallpaperGrid.x+grid.bottomVisibleLeftX-width-12)
            return 48
        }
        Behavior on x{NumberAnimation{duration:250;easing.type:Easing.OutCubic}}
        FrostedDirectoryButton { id:homeBtn; width:leftSidebar.btnWidth;height:leftSidebar.btnHeight;x:0; iconName:"home";text:Translation.tr("Home");selected:!root.showFeaturedOnly&&root.activeDirKey==="home";onClicked:root.openHome() }
        FrostedDirectoryButton { id:wallsBtn; width:leftSidebar.btnWidth;height:leftSidebar.btnHeight;x:leftSidebar.step; iconName:"wallpaper";text:Translation.tr("Wallpapers");selected:!root.showFeaturedOnly&&root.activeDirKey==="wallpapers";onClicked:root.openWallpapers() }
        FrostedDirectoryButton { id:featBtn; width:leftSidebar.btnWidth;height:leftSidebar.btnHeight;x:2*leftSidebar.step; iconName:"favorite";text:Translation.tr("Favorites");selected:root.showFeaturedOnly;enabled:root.featuresEnabled;onClicked:root.openFeatures() }
        Rectangle {
            id:searchBtn
            width:leftSidebar.btnWidth;height:leftSidebar.btnHeight;x:3*leftSidebar.step;radius:height/2
            color:filterField.activeFocus?"#a818181e":"#8618181e"
            border.width:filterField.activeFocus?2:1;border.color:filterField.activeFocus?root.accent:"#9a81818a"
            MaterialSymbol { x:14;anchors.verticalCenter:parent.verticalCenter;text:"search";color:root.textPrimary;iconSize:22 }
            TextField {
                id: filterField
                anchors.fill: parent
                leftPadding: 44; rightPadding: 12
                background: Item {}
                color: root.textPrimary
                placeholderText: Translation.tr("Search...")
                placeholderTextColor: root.textSecondary
                font.family: ZzzStyle.body
                font.italic: true
                font.pixelSize: 16
                font.bold: true
                horizontalAlignment: TextInput.AlignLeft
                verticalAlignment: TextInput.AlignVCenter

                onActiveFocusChanged: {
                    root.filterFieldFocused = activeFocus
                }

                onTextChanged: {
                    gridLoader.item?.cancelGlide()
                    if (typeof Wallpapers !== "undefined") {
                        if (typeof Wallpapers.setFilter === "function") {
                            Wallpapers.setFilter(text);
                        } else if (Wallpapers.folderModel) {
                            if (typeof Wallpapers.folderModel.setFilterWildcard === "function") {
                                Wallpapers.folderModel.setFilterWildcard("*" + text + "*");
                            } else if (Wallpapers.folderModel.nameFilters !== undefined) {
                                Wallpapers.folderModel.nameFilters = text ? ["*" + text + "*"] : ["*"];
                            }
                        }
                    }
                }
            }
        }
    }
    component FrostedDirectoryButton: AbstractButton {
        id: directoryButton
        property string iconName:""
        property bool selected:false
        hoverEnabled:true;focusPolicy:Qt.StrongFocus;opacity:enabled?1:.4
        HoverHandler {enabled:directoryButton.enabled;cursorShape:Qt.PointingHandCursor}
        background:Rectangle {
            radius:height/2
            color:directoryButton.selected?Qt.rgba(root.accent.r,root.accent.g,root.accent.b,.91):directoryButton.hovered?"#b52f3036":"#8618181e"
            border.width:directoryButton.activeFocus?2:1
            border.color:directoryButton.activeFocus||directoryButton.selected?root.accent:"#9a81818a"
            Behavior on color { ColorAnimation{duration:130;easing.type:Easing.OutCubic} }
        }
        contentItem:Item {
            MaterialSymbol { x:14;anchors.verticalCenter:parent.verticalCenter;text:directoryButton.iconName;iconSize:22;color:directoryButton.selected?root.panel:root.textPrimary }
            Text { x:44;width:parent.width-55;anchors.verticalCenter:parent.verticalCenter;text:directoryButton.text;color:directoryButton.selected?root.panel:root.textPrimary;elide:Text.ElideRight;font{family:ZzzStyle.body;pixelSize:16;italic:true;weight:Font.Black} }
        }
    }

}