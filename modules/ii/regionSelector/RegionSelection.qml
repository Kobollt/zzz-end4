pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.utils
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import Qt.labs.synchronizer
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "StickerGeometry.js" as StickerGeometry

PanelWindow {
    id: root
    visible: false
    color: "transparent"
    WlrLayershell.namespace: "quickshell:regionSelector"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    // Modes
    // TODO: Ask: sidebar AI
    enum SnipAction { Copy, Edit, Search, CharRecognition, Record, RecordWithSound } 
    enum SelectionMode { RectCorners, Circle }
    enum Phase { Select, Edit, Post }
    property var action: RegionSelection.SnipAction.Copy
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    property var phase: RegionSelection.Phase.Select
    signal dismiss()
    signal editingStarted(var selectedScreen)
    readonly property var stickerEditor: inlineEditor.item
    property bool sourceHandedOff: false
    Component.onDestruction: {
        if (!sourceHandedOff && screenshotPath.length) Quickshell.execDetached(["rm", "-f", "--", screenshotPath])
    }

    // Styles
    property string screenshotDir: Directories.screenshotTemp
    property color overlayColor: ColorUtils.transparentize("#000000", 0.4)
    property color brightText: Appearance.m3colors.darkmode ? Appearance.colors.colOnLayer0 : Appearance.colors.colLayer0
    property color brightSecondary: Appearance.m3colors.darkmode ? Appearance.colors.colSecondary : Appearance.colors.colOnSecondary
    property color brightTertiary: Appearance.m3colors.darkmode ? Appearance.colors.colTertiary : Qt.lighter(Appearance.colors.colPrimary)
    property color selectionBorderColor: ColorUtils.mix(brightText, brightSecondary, 0.5)
    property color selectionFillColor: "#33ffffff"
    property color windowBorderColor: brightSecondary
    property color windowFillColor: ColorUtils.transparentize(windowBorderColor, 0.85)
    property color imageBorderColor: brightTertiary
    property color imageFillColor: ColorUtils.transparentize(imageBorderColor, 0.85)
    property color onBorderColor: "#ff000000"
    property real targetRegionOpacity: Config.options.regionSelector.targetRegions.opacity
    property bool contentRegionOpacity: Config.options.regionSelector.targetRegions.contentRegionOpacity

    // Native Niri has no reliable position for every tiled window/layer.
    // Use real screenshot content and manual selection instead of inventing snap targets.
    readonly property bool onNiri: WM.compositor === "niri"

    // Vars for indicators
    readonly property var windows: [...HyprlandData.windowList].sort((a, b) => {
        // Sort floating=true windows before others
        if (a.floating === b.floating) return 0;
        return a.floating ? -1 : 1;
    })
    readonly property var layers: HyprlandData.layers
    readonly property real falsePositivePreventionRatio: 0.5

    // Screen & interaction vars
    readonly property var monitor: WM.monitorFor(screen)
    readonly property var monitorGeometry: WM.monitorGeometry(screen)
    readonly property real monitorScale: monitorGeometry.scale
    readonly property real monitorOffsetX: monitorGeometry.x
    readonly property real monitorOffsetY: monitorGeometry.y
    property int activeWorkspaceId: WM.activeWorkspaceForMonitor(root.monitor?.name)?.id ?? 0
    property string screenshotPath: ""
    Component.onCompleted: {
        // A single immutable filename shared by grim, frozen preview and the
        // inline document. Start grim only after the actual screen is bound.
        screenshotPath = `${root.screenshotDir}/image-${screen.name.replace(/[^A-Za-z0-9._-]/g,"_")}-${Date.now()}-${Math.floor(Math.random()*1000000000)}.png`
        screenshotProc.running = true
    }
    property real dragStartX: 0
    property real dragStartY: 0
    property real draggingX: 0
    property real draggingY: 0
    property real dragDiffX: 0
    property real dragDiffY: 0
    property bool draggedAway: (dragDiffX !== 0 || dragDiffY !== 0)
    property bool dragging: false
    property list<point> points: []
    property var pathBounds: null
    property var mouseButton: null
    property var imageRegions: []
    readonly property list<var> windowRegions: root.onNiri ? [] : RegionFunctions.filterWindowRegionsByLayers(
        root.windows.filter(w => w.workspace.id === root.activeWorkspaceId),
        root.layerRegions
    ).map(window => {
        return {
            at: [window.at[0] - root.monitorOffsetX, window.at[1] - root.monitorOffsetY],
            size: [window.size[0], window.size[1]],
            class: window.class,
            title: window.title,
        }
    })
    readonly property list<var> layerRegions: {
        if (root.onNiri) return []
        const layersOfThisMonitor = root.layers[root.monitor?.name]
        const topLayers = layersOfThisMonitor?.levels["2"]
        if (!topLayers) return [];
        const nonBarTopLayers = topLayers
            .filter(layer => !(layer.namespace.includes(":bar") || layer.namespace.includes(":verticalBar") || layer.namespace.includes(":dock")))
            .map(layer => {
            return {
                at: [layer.x, layer.y],
                size: [layer.w, layer.h],
                namespace: layer.namespace,
            }
        })
        const offsetAdjustedLayers = nonBarTopLayers.map(layer => {
            return {
                at: [layer.at[0] - root.monitorOffsetX, layer.at[1] - root.monitorOffsetY],
                size: layer.size,
                namespace: layer.namespace,
            }
        });
        return offsetAdjustedLayers;
    }

    // Config
    property bool isCircleSelection: (root.selectionMode === RegionSelection.SelectionMode.Circle)
    property bool enableWindowRegions: Config.options.regionSelector.targetRegions.windows && !isCircleSelection
    property bool enableLayerRegions: Config.options.regionSelector.targetRegions.layers && !isCircleSelection
    property bool enableContentRegions: Config.options.regionSelector.targetRegions.content

    // Target
    property real targetedRegionX: -1
    property real targetedRegionY: -1
    property real targetedRegionWidth: 0
    property real targetedRegionHeight: 0
    function targetedRegionValid() {
        return (root.targetedRegionX >= 0 && root.targetedRegionY >= 0)
    }
    function setRegionToTargeted() {
        const padding = Config.options.regionSelector.targetRegions.selectionPadding; // Make borders not cut off n stuff
        root.regionX = root.targetedRegionX - padding;
        root.regionY = root.targetedRegionY - padding;
        root.regionWidth = root.targetedRegionWidth + padding * 2;
        root.regionHeight = root.targetedRegionHeight + padding * 2;
    }

    function updateTargetedRegion(x, y) {
        // Image regions
        const clickedRegion = root.imageRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedRegion) {
            root.targetedRegionX = clickedRegion.at[0];
            root.targetedRegionY = clickedRegion.at[1];
            root.targetedRegionWidth = clickedRegion.size[0];
            root.targetedRegionHeight = clickedRegion.size[1];
            return;
        }

        // Layer regions
        const clickedLayer = root.layerRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedLayer) {
            root.targetedRegionX = clickedLayer.at[0];
            root.targetedRegionY = clickedLayer.at[1];
            root.targetedRegionWidth = clickedLayer.size[0];
            root.targetedRegionHeight = clickedLayer.size[1];
            return;
        }

        // Window regions
        const clickedWindow = root.windowRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedWindow) {
            root.targetedRegionX = clickedWindow.at[0];
            root.targetedRegionY = clickedWindow.at[1];
            root.targetedRegionWidth = clickedWindow.size[0];
            root.targetedRegionHeight = clickedWindow.size[1];
            return;
        }

        root.targetedRegionX = -1;
        root.targetedRegionY = -1;
        root.targetedRegionWidth = 0;
        root.targetedRegionHeight = 0;
    }

    property real regionWidth: Math.abs(draggingX - dragStartX)
    property real regionHeight: Math.abs(draggingY - dragStartY)
    property real regionX: Math.min(dragStartX, draggingX)
    property real regionY: Math.min(dragStartY, draggingY)

    readonly property bool stickerAction: root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Edit
    readonly property var selectionPreview: {
        if(!root.screen)return null;
        let v=null;
        if(root.dragging&&root.draggedAway){
            v={x:root.regionX,y:root.regionY,w:root.regionWidth,h:root.regionHeight};
            if(root.isCircleSelection){
                // The original lasso export uses the path bounds plus padding.
                const padding=Config.options.regionSelector.circle.padding+Config.options.regionSelector.circle.strokeWidth/2;
                const bounds=root.pathBounds??{l:root.draggingX,t:root.draggingY,r:root.draggingX,b:root.draggingY};
                v={x:bounds.l-padding,y:bounds.t-padding,w:bounds.r-bounds.l+padding*2,h:bounds.b-bounds.t+padding*2};
            }
        }else if(root.targetedRegionValid()){
            const padding=Config.options.regionSelector.targetRegions.selectionPadding;
            v={x:root.targetedRegionX-padding,y:root.targetedRegionY-padding,w:root.targetedRegionWidth+padding*2,h:root.targetedRegionHeight+padding*2};
        }
        return v?StickerGeometry.selectionRect(v,root.screen.width,root.screen.height):null;
    }
    readonly property var selectionPhysical: {
        if(!selectionPreview||width<=0||height<=0)return {w:0,h:0};
        const source=frozenSource.item?.sourceSize;
        const sw=source?.width||Math.round(root.width*root.monitorScale),sh=source?.height||Math.round(root.height*root.monitorScale);
        return StickerGeometry.physicalSize(selectionPreview,root.width,root.height,sw,sh);
    }
    readonly property var selectionBadge: selectionPreview?StickerGeometry.dimensionBadge(selectionPreview,width,height):{x:0,y:0,w:0,h:0}

    // Screenshot stuff
    TempScreenshotProcess {
        id: screenshotProc
        running: false
        screen: root.screen
        screenshotDir: root.screenshotDir
        screenshotPath: root.screenshotPath
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                console.warn("[Region Selector] Screenshot capture failed")
                root.dismiss()
                return
            }
            if (root.enableContentRegions) imageDetectionProcess.running = true;
            root.preparationDone = !checkRecordingProc.running;
        }
    }
    property bool isRecording: root.action === RegionSelection.SnipAction.Record || root.action === RegionSelection.SnipAction.RecordWithSound
    property bool recordingShouldStop: false
    Process {
        id: checkRecordingProc
        running: isRecording
        command: ["pidof", "wf-recorder"]
        onExited: (exitCode, exitStatus) => {
            root.preparationDone = !screenshotProc.running
            root.recordingShouldStop = (exitCode === 0);
        }
    }
    property bool preparationDone: false
    onPreparationDoneChanged: {
        if (!preparationDone) return;
        if (root.isRecording && root.recordingShouldStop) {
            Quickshell.execDetached([Directories.recordScriptPath]);
            root.dismiss();
            return;
        }
        root.visible = true;
    }

    Connections {
        target: Persistent.states.record
        function onEnableChanged() {
            if (!Persistent.states.record.enable && root.isRecording) {
                root.dismiss();
            }
        }
    }

    Process {
        id: imageDetectionProcess
        // --hyprctl only selects the detector's output format. Niri can
        // run it without Hyprland, using the existing shell venv if installed.
        command: root.onNiri
            ? ["bash", "-c",
                "venv=\"${ILLOGICAL_IMPULSE_VIRTUAL_ENV:-${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/.venv}\"; " +
                "if [ -x \"$venv/bin/python\" ]; then exec \"$venv/bin/python\" \"$@\"; else exec python3 \"$@\"; fi",
                "_", `${Directories.scriptPath}/images/find_regions.py`,
                "--hyprctl", "--image", root.screenshotPath,
                "--max-width", String(Math.round(root.screen.width * root.monitorScale * root.falsePositivePreventionRatio)),
                "--max-height", String(Math.round(root.screen.height * root.monitorScale * root.falsePositivePreventionRatio))]
            : ["bash", "-c", `${Directories.scriptPath}/images/find-regions-venv.sh `
            + `--hyprctl ` 
            + `--image '${StringUtils.shellSingleQuoteEscape(root.screenshotPath)}' ` 
            + `--max-width ${Math.round(root.screen.width * root.falsePositivePreventionRatio)} ` 
            + `--max-height ${Math.round(root.screen.height * root.falsePositivePreventionRatio)} `]
        stdout: StdioCollector {
            id: imageDimensionCollector
            onStreamFinished: {
                try {
                    const regions = JSON.parse(imageDimensionCollector.text)
                    // The detector returns image pixels; the selector uses
                    // logical pixels, as the crop code converts back below.
                    const scale = root.onNiri ? root.monitorScale : 1
                    imageRegions = RegionFunctions.filterImageRegions(
                        regions.map(region => ({
                            at: region.at.map(value => value / scale),
                            size: region.size.map(value => value / scale)
                        })),
                        root.windowRegions
                    )
                } catch (error) {
                    // Optional detector unavailable: manual selection still works.
                    imageRegions = []
                }
            }
        }
    }

    function getScreenshotAction() {
        switch(root.action) {
            case RegionSelection.SnipAction.Copy:
                return ScreenshotAction.Action.Copy;
            case RegionSelection.SnipAction.Edit:
                return ScreenshotAction.Action.Edit;
            case RegionSelection.SnipAction.Search:
                return ScreenshotAction.Action.Search;
            case RegionSelection.SnipAction.CharRecognition:
                return ScreenshotAction.Action.CharRecognition;
            case RegionSelection.SnipAction.Record:
                return ScreenshotAction.Action.Record;
            case RegionSelection.SnipAction.RecordWithSound:
                return ScreenshotAction.Action.RecordWithSound;
            default:
                console.warn("[Region Selector] Unknown snip action, skipping snip.");
                root.dismiss();
                return;
        }
    }

    // Execution after selection
    function snip() {
        // Validity check
        if (root.regionWidth <= 0 || root.regionHeight <= 0) {
            console.warn("[Region Selector] Invalid region size, skipping snip.");
            root.dismiss();
            return
        }

        // Clamp region to screen bounds
        root.regionX = Math.max(0, Math.min(root.regionX, root.screen.width - root.regionWidth));
        root.regionY = Math.max(0, Math.min(root.regionY, root.screen.height - root.regionHeight));
        root.regionWidth = Math.max(0, Math.min(root.regionWidth, root.screen.width - root.regionX));
        root.regionHeight = Math.max(0, Math.min(root.regionHeight, root.screen.height - root.regionY));

        // Screenshot selection is now a document, not a clipboard side
        // effect. Preserve the existing right-click external editor shortcut
        // and all non-screenshot actions. Only LMB enters inline editing.
        if ((root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Edit)
                && root.mouseButton !== Qt.RightButton) {
            root.dragging = false
            root.phase = RegionSelection.Phase.Edit
            root.editingStarted(root.screen)
            return
        }
        // Existing right-click opens the configured external editor.
        if (root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Edit) {
            root.action = root.mouseButton === Qt.RightButton ? RegionSelection.SnipAction.Edit : RegionSelection.SnipAction.Copy;
        }
        
        const screenshotDir = Config.options.screenSnip.savePath !== "" ? //
            Config.options.screenSnip.savePath : "";
        var screenshotAction = root.getScreenshotAction();
        const command = ScreenshotAction.getCommand(
            root.regionX * root.monitorScale, //
            root.regionY * root.monitorScale, //
            root.regionWidth * root.monitorScale,// 
            root.regionHeight * root.monitorScale, //
            root.screenshotPath, //
            screenshotAction, //
            screenshotDir
        )
        root.sourceHandedOff = !root.isRecording; // detached original image action owns its source lifetime
        Quickshell.execDetached(command);
        if (root.action == RegionSelection.SnipAction.Record || root.action == RegionSelection.SnipAction.RecordWithSound) {
            root.phase = RegionSelection.Phase.Post
            root.selectionMode = RegionSelection.SelectionMode.RectCorners
        } else {
            root.dismiss();
        }
    }

    // Only clickable in Selection phase
    mask: Region {
        item: switch(root.phase) {
            case RegionSelection.Phase.Select: return mouseArea;
            case RegionSelection.Phase.Edit: return inlineEditor;
            case RegionSelection.Phase.Post: return null;
        }
    }

    // One immutable grim PNG for both compositors. The selector and editor
    // show exactly the pixels exported later; no second DMA-BUF capture.
    Loader {
        id:frozenSource
        anchors.fill: parent
        active: root.phase === RegionSelection.Phase.Select
        sourceComponent: Image {
            source: root.preparationDone ? "file://" + root.screenshotPath : ""
            fillMode: Image.Stretch
            cache: false
            asynchronous: false
        }
        focus: root.visible && root.phase === RegionSelection.Phase.Select
        Keys.onPressed: event => { if(event.key === Qt.Key_Escape) Qt.callLater(root.dismiss) }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        visible: root.phase !== RegionSelection.Phase.Edit
        cursorShape: Qt.CrossCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: root.phase === RegionSelection.Phase.Select
        enabled: root.phase === RegionSelection.Phase.Select

        // Controls
        onPressed: (mouse) => {
            // A stationary pointer may already be over a real window when
            // the selector opens. Resolve the target again on actual press.
            root.updateTargetedRegion(mouse.x, mouse.y);
            root.dragStartX = mouse.x;
            root.dragStartY = mouse.y;
            root.draggingX = mouse.x;
            root.draggingY = mouse.y;
            root.dragging = true;
            root.dragDiffX = 0; root.dragDiffY = 0; root.points = []; root.pathBounds = null;
            root.mouseButton = mouse.button;
        }
        onReleased: (mouse) => {
            // Detect if it was a click -> Try to select targeted region
            if (root.draggingX === root.dragStartX && root.draggingY === root.dragStartY) {
                if (root.targetedRegionValid()) {
                    root.setRegionToTargeted();
                }
            }
            // Circle dragging?
            else if (root.selectionMode === RegionSelection.SelectionMode.Circle) {
                const padding = Config.options.regionSelector.circle.padding + Config.options.regionSelector.circle.strokeWidth / 2;
                const dragPoints = (root.points.length > 0) ? root.points : [{ x: mouseArea.mouseX, y: mouseArea.mouseY }];
                const maxX = Math.max(...dragPoints.map(p => p.x));
                const minX = Math.min(...dragPoints.map(p => p.x));
                const maxY = Math.max(...dragPoints.map(p => p.y));
                const minY = Math.min(...dragPoints.map(p => p.y));
                root.regionX = minX - padding;
                root.regionY = minY - padding;
                root.regionWidth = maxX - minX + padding * 2;
                root.regionHeight = maxY - minY + padding * 2;
            }
            root.dragging = false;
            root.snip();
        }
        onPositionChanged: (mouse) => {
            root.updateTargetedRegion(mouse.x, mouse.y);
            if (!root.dragging) return;
            root.draggingX = mouse.x;
            root.draggingY = mouse.y;
            root.dragDiffX = mouse.x - root.dragStartX;
            root.dragDiffY = mouse.y - root.dragStartY;
            root.points.push({ x: mouse.x, y: mouse.y });
            if(root.isCircleSelection){
                const b=root.pathBounds??{l:mouse.x,t:mouse.y,r:mouse.x,b:mouse.y};
                root.pathBounds={l:Math.min(b.l,mouse.x),t:Math.min(b.t,mouse.y),r:Math.max(b.r,mouse.x),b:Math.max(b.b,mouse.y)};
            }
        }
        
        Loader {
            z: 2
            anchors.fill: parent
            active: root.phase !== RegionSelection.Phase.Edit && root.selectionMode === RegionSelection.SelectionMode.RectCorners
            sourceComponent: RectCornersSelectionDetails {
                regionX: root.regionX
                regionY: root.regionY
                regionWidth: root.regionWidth
                regionHeight: root.regionHeight
                mouseX: mouseArea.mouseX
                mouseY: mouseArea.mouseY
                color: root.selectionBorderColor
                overlayColor: root.overlayColor
                showDimensions: !root.stickerAction
                breathingBorderOnly: root.phase === RegionSelection.Phase.Post
            }
        }

        Loader {
            z: 2
            anchors.fill: parent
            active: root.phase === RegionSelection.Phase.Select && root.selectionMode === RegionSelection.SelectionMode.Circle
            sourceComponent: CircleSelectionDetails {
                color: root.selectionBorderColor
                overlayColor: root.overlayColor
                points: root.points
            }
        }

        // A live physical-pixel badge during region/window selection. The
        // subsequent inline editor alone hides this badge while drawing.
        Rectangle {
            objectName:"stickerSelectionPixelBadge";z:8
            visible:root.stickerAction&&root.phase===RegionSelection.Phase.Select&&root.selectionPhysical.w>0&&root.selectionPhysical.h>0
            x:root.selectionBadge.x;y:root.selectionBadge.y;width:root.selectionBadge.w;height:root.selectionBadge.h
            radius:height/2;color:Qt.rgba(.095,.11,.125,.98);border.color:"#667371"
            StyledText {anchors.centerIn:parent;font.pixelSize:12;color:"#f2f0e8";text:`${root.selectionPhysical.w} × ${root.selectionPhysical.h} px`}
        }

        // The thing to the bottom-right with an icon
        CursorGuide {
            z: 9999
            visible: root.phase === RegionSelection.Phase.Select
            x: root.dragging ? root.regionX + root.regionWidth : mouseArea.mouseX
            y: root.dragging ? root.regionY + root.regionHeight : mouseArea.mouseY
            action: root.action
            selectionMode: root.selectionMode
        }

        // Window regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableWindowRegions) {
                        return root.windowRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 2
                required property var modelData
                clientDimensions: modelData
                showIcon: true
                targeted: !root.draggedAway && //
                    (root.targetedRegionX === modelData.at[0]  //
                    && root.targetedRegionY === modelData.at[1] //
                    && root.targetedRegionWidth === modelData.size[0] //
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.targetRegionOpacity
                borderColor: root.windowBorderColor
                fillColor: targeted ? root.windowFillColor : "transparent"
                text: `${modelData.class}`
                radius: Appearance.rounding.windowRounding
            }
        }

        // Layer regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableLayerRegions) {
                        return root.layerRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 3
                required property var modelData
                clientDimensions: modelData
                targeted: !root.draggedAway &&
                    (root.targetedRegionX === modelData.at[0] 
                    && root.targetedRegionY === modelData.at[1]
                    && root.targetedRegionWidth === modelData.size[0]
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.targetRegionOpacity
                borderColor: root.windowBorderColor
                fillColor: targeted ? root.windowFillColor : "transparent"
                text: `${modelData.namespace}`
                radius: Appearance.rounding.windowRounding
            }
        }

        // Content regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableContentRegions) {
                        return root.imageRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 4
                required property var modelData
                clientDimensions: modelData
                targeted: !root.draggedAway &&
                    (root.targetedRegionX === modelData.at[0] 
                    && root.targetedRegionY === modelData.at[1]
                    && root.targetedRegionWidth === modelData.size[0]
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.contentRegionOpacity
                borderColor: root.imageBorderColor
                fillColor: targeted ? root.imageFillColor : "transparent"
                text: Translation.tr("Content region")
            }
        }

        // Controls
        Row {
            id: regionSelectionControls
            z: 10
            visible: root.phase === RegionSelection.Phase.Select
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: -height
            }
            opacity: 0
            Connections {
                target: root
                function onVisibleChanged() {
                    if (!visible) return;
                    regionSelectionControls.anchors.bottomMargin = 8;
                    regionSelectionControls.opacity = 1;
                }
            }
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Behavior on anchors.bottomMargin {
                animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
            }
            spacing: 6

            OptionsToolbar {
                Synchronizer on action {
                    property alias source: root.action
                }
                Synchronizer on selectionMode {
                    property alias source: root.selectionMode
                }
                onDismiss: root.dismiss();
            }
            ToolbarPairedFab {
                anchors.verticalCenter: parent.verticalCenter
                iconText: "close"
                onClicked: root.dismiss();
                StyledToolTip {
                    text: Translation.tr("Close")
                }
            }
        }
        
    }
    Loader {
        id:inlineEditor
        anchors.fill:parent
        z:20
        active:root.phase === RegionSelection.Phase.Edit
        sourceComponent: StickerRegionEditor {
            screenshotPath: root.screenshotPath
            region: Qt.rect(root.regionX,root.regionY,root.regionWidth,root.regionHeight)
            monitorScale: root.monitorScale
            // Save is explicit. Honor the existing configured directory;
            // without one, use the standard local Pictures/Screenshots.
            saveDir: Config.options.screenSnip.savePath !== "" ? Config.options.screenSnip.savePath : (FileUtils.trimFileProtocol(Directories.pictures ?? "").startsWith("/")?FileUtils.trimFileProtocol(Directories.pictures):Quickshell.env("HOME")+"/Pictures")+"/Screenshots"
            onCloseRequested:root.dismiss()
            onReselectRequested: {
                root.dragStartX=0;root.dragStartY=0;root.draggingX=0;root.draggingY=0
                root.regionX=Qt.binding(()=>Math.min(root.dragStartX,root.draggingX))
                root.regionY=Qt.binding(()=>Math.min(root.dragStartY,root.draggingY))
                root.regionWidth=Qt.binding(()=>Math.abs(root.draggingX-root.dragStartX))
                root.regionHeight=Qt.binding(()=>Math.abs(root.draggingY-root.dragStartY))
                root.dragDiffX=0;root.dragDiffY=0;root.points=[];root.targetedRegionX=-1;root.targetedRegionY=-1
                root.phase=RegionSelection.Phase.Select
            }
        }
    }

}
