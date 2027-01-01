pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Opt-in Mission Control. Preview selection is local; only Enter/window click
// or a completed drop calls the compositor. No configuration is written.
Item {
    id: root
    required property var screen
    property bool niri: WM.compositor === "niri"
    readonly property string outputName: niri ? (WM.activeWorkspace?.output ?? screen?.name ?? "") : (WM.focusedMonitor?.name ?? screen?.name ?? "")
    readonly property var activeRecord: WM.activeWorkspaceForMonitor(outputName) ?? WM.activeWorkspace
    readonly property var actualWorkspaces: (niri ? WM.ordinaryWorkspaces : WM.workspaces).filter(w => niri ? w.output === outputName : Number.isInteger(w.id) && w.id > 0 && w.id <= 100 && (w.monitor === outputName || w.id === activeRecord?.id)).sort((a,b) => niri ? a.idx-b.idx : a.id-b.id)
    property var pendingSlots: []
    readonly property var workspaces: niri ? actualWorkspaces : actualWorkspaces.concat(pendingSlots.filter(w => !actualWorkspaces.some(a=>a.id===w.id))).sort((a,b)=>a.id-b.id)
    property var selectedId: null
    readonly property var selectedWorkspace: workspaces.find(w => w.id === selectedId) ?? null
    readonly property var selectedWindows: windowsForWorkspace(selectedId)
    readonly property real gap: 10
    readonly property real railWidth: Math.min(230, Math.max(100, implicitWidth * .19))
    readonly property real cardHeight: Math.max(28, (implicitHeight - 2*gap - 3*gap)/4)
    readonly property string wallpaper: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath || ""
    implicitWidth: Math.max(320,(screen?.width ?? 1280)-48)
    implicitHeight: Math.max(180,(screen?.height ?? 800)-130)
    property var dragWindow: null
    property var dragSource: null
    property var dragTarget: null
    property real dragX: 0
    property real dragY: 0
    property bool dragging: false
    property bool initialized: false
    property int pendingTailCount: 0
    function windowsForWorkspace(id) {
        if (!workspaces.some(w=>w.id===id)) return []
        return WM.windowList.filter(w=>w.workspaceId===id)
    }
    function workspaceLabel(ws) {
        return niri ? (ws.name || Translation.tr("Workspace %1").arg(workspaces.findIndex(w=>w.id===ws.id)+1)) : Translation.tr("Workspace %1").arg(ws.id)
    }
    function selectWorkspace(id) {
        if (!workspaces.some(w=>w.id===id)) return false
        selectedId=id; return true
    }
    function resetSelection() {
        cancelDrag(); pendingSlots=[]; selectedId=actualWorkspaces.some(w=>w.id===activeRecord?.id) ? activeRecord.id : actualWorkspaces[0]?.id ?? null
        if (selectedId!==null) Qt.callLater(()=>rail.positionViewAtIndex(workspaces.findIndex(w=>w.id===selectedId),ListView.Contain))
    }
    function step(direction) {
        if (!workspaces.length) return false
        const i=workspaces.findIndex(w=>w.id===selectedId)
        const j=Math.min(workspaces.length-1,Math.max(0,i+direction))
        selectWorkspace(workspaces[j].id); rail.positionViewAtIndex(j,ListView.Contain); return true
    }
    function validTarget(id) {
        if (!workspaces.some(w=>w.id===id)) return false
        if(niri)return actualWorkspaces.some(w=>w.id===id)
        const existing=WM.workspaces.find(w=>w.id===id)
        return !existing || existing.monitor===outputName || existing.id===activeRecord?.id
    }
    function confirmSelection() {
        if (!selectedWorkspace || dragging || !validTarget(selectedId)) return false
        if (niri) { if (!WM.focusOrdinaryWorkspace(selectedId)) return false }
        else WM.switchWorkspace(selectedId)
        GlobalStates.overviewOpen=false; return true
    }
    function addWorkspace() {
        if (niri) {
            const last=actualWorkspaces[actualWorkspaces.length-1]
            if (!last || !WM.backend?.promoteEmptyWorkspace(last.id)) return false
            pendingTailCount=actualWorkspaces.length+1
            selectWorkspace(last.id)
        } else {
            // Hyprland numeric empty workspaces exist only while occupied/active
            // unless configured persistent. Reserve locally until explicit Enter/drop.
            const id=nextHyprWorkspace
            if (id<1) return false
            pendingSlots=pendingSlots.concat([{id:id, pending:true}]); selectWorkspace(id)
        }
        Qt.callLater(()=>rail.positionViewAtEnd()); return true
    }
    readonly property int nextHyprWorkspace: {
        const used=WM.workspaces.concat(pendingSlots).map(w=>w.id).filter(id=>id>0&&id<=100)
        let id=Math.max(0,...workspaces.map(w=>w.id))+1
        while (used.includes(id)&&id<=100) id++
        return id<=100?id:-1
    }
    readonly property bool canAdd: niri ? actualWorkspaces.length>0 && !actualWorkspaces[actualWorkspaces.length-1].name && windowsForWorkspace(actualWorkspaces[actualWorkspaces.length-1].id).length===0 : nextHyprWorkspace>0
    function cancelDrag() { dwell.stop(); dragWindow=null; dragSource=null; dragTarget=null; dragging=false }
    function targetAt(x,y) {
        const point=rail.mapFromItem(root,x,y)
        if (point.x<0||point.x>=rail.width||point.y<0||point.y>=rail.height) return null
        const content=rail.contentItem.mapFromItem(root,x,y)
        const index=rail.indexAt(content.x,content.y)
        return index>=0&&index<workspaces.length ? workspaces[index].id : null
    }
    function updateTarget(x,y) { const target=targetAt(x,y); if(target===dragTarget)return; dragTarget=target; dwell.stop(); if(target!==null&&target!==dragSource)dwell.restart() }
    function commitDrop() {
        const window=WM.windowList.find(w=>w.id===dragWindow?.id&&w.workspaceId===dragSource)
        const target=dragTarget
        if (window && target!==null && target!==dragSource && validTarget(target)) { WM.moveWindowToWorkspace(window.id,target,true); selectWorkspace(target) }
        cancelDrag()
    }
    Component.onCompleted: { initialized=true; resetSelection() }
    onActualWorkspacesChanged: {
        if(initialized && !workspaces.some(w=>w.id===selectedId)) {selectedId=activeRecord?.id??workspaces[0]?.id??null;cancelDrag()}
        if (pendingTailCount > 0 && actualWorkspaces.length >= pendingTailCount) { pendingTailCount=0; Qt.callLater(()=>rail.positionViewAtEnd()) }
    }
    onOutputNameChanged: if(initialized) resetSelection()
    onVisibleChanged: if(!visible)cancelDrag()
    Timer { id:dwell; interval:450; repeat:false; onTriggered: if(root.dragging&&root.dragTarget!==null)root.selectWorkspace(root.dragTarget) }
    Timer {
        interval:45; repeat:true; running:root.dragging
        onTriggered:{const p=rail.mapFromItem(root,root.dragX,root.dragY);if(p.x<0||p.x>rail.width||p.y<0||p.y>rail.height)return;const delta=p.y<24?-12:p.y>rail.height-24?12:0;if(delta){rail.contentY=Math.max(0,Math.min(rail.contentHeight-rail.height,rail.contentY+delta));root.updateTarget(root.dragX,root.dragY)}}
    }
    component Wallpaper: Image {
        source: root.wallpaper ? (root.wallpaper.startsWith("file:") ? root.wallpaper : "file://"+root.wallpaper) : ""
        fillMode: Image.PreserveAspectCrop; asynchronous:true; cache:true
    }
    Rectangle {
        id: backing
        x:0; y:Math.max(0,(root.height-height)/2); width:root.railWidth
        height:Math.min(root.height, rail.contentHeight+2*root.gap)
        color:ZzzStyle.menuGlass; radius:20; border.color:ZzzStyle.menuEdge
        ListView {
            id: rail; objectName:"mission-control-rail"
            anchors.fill:parent; anchors.margins:root.gap
            clip:true; spacing:root.gap; boundsBehavior:Flickable.StopAtBounds
            model:root.workspaces.concat([{add:true}]); cacheBuffer:0
            TouchpadScroll { view:rail; horizontal:false }
            ScrollBar.vertical: ScrollBar {
                parent: backing
                x: backing.width - width - 3; y: root.gap; height: rail.height
                width:3; policy:ScrollBar.AsNeeded
                contentItem:Rectangle { radius:2; color:"#80e4e2df" }
                background:Item {}
            }
            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property bool isAdd: modelData.add === true
                width:rail.width; height:root.cardHeight; radius:12; clip:true
                layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: OpacityMask { maskSource:Rectangle { width:card.width; height:card.height; radius:card.radius } }
                readonly property bool selected: card.modelData.id===root.selectedId||card.modelData.id===root.dragTarget
                readonly property real labelHeight: Math.min(24, Math.max(12, height * .21))
                color:card.selected?ZzzStyle.menuHover:ZzzStyle.menuCard
                border.color:ZzzStyle.menuEdge
                Item {
                    anchors.fill:parent; anchors.margins:5; anchors.bottomMargin:card.labelHeight+5
                    visible:!card.isAdd; clip:true
                    Wallpaper { anchors.fill:parent; fillMode:Image.PreserveAspectFit }
                    Row { anchors.centerIn:parent; spacing:4
                        Repeater { model:card.isAdd?[]:root.windowsForWorkspace(card.modelData.id).slice(0,4); delegate: Image { required property var modelData; source:AppSearch.windowIcon(modelData.appId); width:18; height:18; fillMode:Image.PreserveAspectFit } }
                    }
                }
                StyledText {
                    anchors.left:parent.left; anchors.right:parent.right; anchors.bottom:parent.bottom
                    anchors.leftMargin:5; anchors.rightMargin:5; anchors.bottomMargin:3
                    height:card.labelHeight; visible:!card.isAdd
                    horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter
                    text:card.isAdd?"":root.workspaceLabel(card.modelData); color:ZzzStyle.paper
                    font.pixelSize:Math.min(14,card.labelHeight-2); elide:Text.ElideRight
                }
                Rectangle { anchors.fill:parent; radius:card.radius; visible:card.isAdd; opacity:root.canAdd?1:.4; gradient:Gradient { GradientStop { position:0; color:"#36ffffff" } GradientStop { position:0.48; color:"#0bffffff" } GradientStop { position:1; color:"#20ffffff" } } }
                Text { anchors.centerIn:parent; visible:card.isAdd; text:"+"; color:ZzzStyle.paper; opacity:root.canAdd?1:.4; font.pixelSize:30; font.weight:Font.Light }
                MouseArea { anchors.fill:parent; cursorShape:Qt.PointingHandCursor; enabled:!card.isAdd||root.canAdd; onClicked:card.isAdd?root.addWorkspace():root.selectWorkspace(card.modelData.id) }
            }
        }
    }
    Rectangle {
        id: center; objectName:"mission-control-preview"
        x:root.railWidth+root.gap; width:Math.max(1,root.width-x); height:root.height; radius:20; clip:true
        color:ZzzStyle.panel; border.color:ZzzStyle.line
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask { maskSource:Rectangle { width:center.width; height:center.height; radius:center.radius } }
        Wallpaper { anchors.fill:parent; fillMode:Image.PreserveAspectFit }
        Rectangle { anchors.fill:parent; visible:root.selectedWindows.length>0; color:"#26000000" }
        GridLayout {
            id:grid; anchors.fill:parent; anchors.margins:22; anchors.topMargin:42
            columns:Math.max(1,Math.ceil(Math.sqrt(root.selectedWindows.length * width/Math.max(1,height))))
            rowSpacing:14; columnSpacing:14
            Repeater {
                id:tiles; model:root.selectedWindows
                delegate:Item {
                    id:tile; required property var modelData
                    property alias windowCard: windowCard
                    Layout.fillWidth:true; Layout.fillHeight:true; Layout.minimumWidth:0; Layout.minimumHeight:0; Layout.preferredWidth:1; Layout.preferredHeight:1
                    Rectangle {
                    id:windowCard
                    readonly property real aspect: Math.max(.5,Math.min(3,(tile.modelData.width||1200)/Math.max(1,tile.modelData.height||800)))
                    readonly property real availableWidth:tile.width*(root.selectedWindows.length===1?.72:.95)
                    readonly property real availableHeight:tile.height*(root.selectedWindows.length===1?.82:.95)
                    width:Math.min(availableWidth,availableHeight*aspect);height:width/aspect;anchors.centerIn:parent
                    color:"#dc17191d"; radius:12; border.color:ZzzStyle.line; clip:true
                    ScreencopyView { anchors.fill:parent; live:root.visible; captureSource:root.niri?null:ToplevelManager.toplevels.values.find(t=>`0x${t.HyprlandToplevel?.address}`===tile.modelData.id)??null; visible:!root.niri }
                    Column { anchors.centerIn:parent; spacing:4; width:parent.width-12
                        Image { anchors.horizontalCenter:parent.horizontalCenter; source:AppSearch.windowIcon(tile.modelData.appId); width:Math.min(56,windowCard.width*.3); height:width; fillMode:Image.PreserveAspectFit }
                        Text { width:parent.width; horizontalAlignment:Text.AlignHCenter; text:tile.modelData.title||tile.modelData.appId; elide:Text.ElideRight; color:ZzzStyle.paper; font.pixelSize:12 }
                    }
                    }
                }
            }
        }
        StyledText { anchors.top:parent.top; anchors.left:parent.left; anchors.margins:14; visible:root.selectedWorkspace?.pending ?? false; text:root.selectedWorkspace?root.workspaceLabel(root.selectedWorkspace)+" · "+Translation.tr("New workspace"):""; color:ZzzStyle.paper; font.pixelSize:15 }
        MouseArea {
            anchors.fill:parent; acceptedButtons:Qt.LeftButton; hoverEnabled:true
            property real startX:0; property real startY:0
            function windowAt(x,y) { for(let i=0;i<tiles.count;i++){const tile=tiles.itemAt(i);const card=tile.windowCard;const p=card.mapFromItem(this,x,y);if(p.x>=0&&p.x<card.width&&p.y>=0&&p.y<card.height)return tile.modelData}return null }
            cursorShape: root.dragging?Qt.ClosedHandCursor:windowAt(mouseX,mouseY)?Qt.PointingHandCursor:Qt.ArrowCursor
            onPressed:m=>{ root.cancelDrag(); root.dragWindow=windowAt(m.x,m.y);root.dragSource=root.selectedId;startX=m.x;startY=m.y }
            onPositionChanged:m=>{if(!pressed||!root.dragWindow)return;const p=mapToItem(root,m.x,m.y);root.dragX=p.x;root.dragY=p.y;if(Math.hypot(m.x-startX,m.y-startY)>8)root.dragging=true;if(root.dragging)root.updateTarget(p.x,p.y)}
            onReleased:m=>{if(root.dragging){const p=mapToItem(root,m.x,m.y);root.updateTarget(p.x,p.y);root.commitDrop()}else if(root.dragWindow&&windowAt(m.x,m.y)?.id===root.dragWindow.id){WM.focusWindow(root.dragWindow.id);root.cancelDrag();GlobalStates.overviewOpen=false}else root.cancelDrag()}
            onCanceled:root.cancelDrag()
        }
    }
    Rectangle { visible:root.dragging; x:root.dragX-55;y:root.dragY-20;width:110;height:40;radius:10;color:ZzzStyle.panel;border.color:ZzzStyle.paper;z:100
        Text { anchors.fill:parent; anchors.margins:6; verticalAlignment:Text.AlignVCenter; horizontalAlignment:Text.AlignHCenter; text:root.dragWindow?.title??""; color:ZzzStyle.paper; elide:Text.ElideRight; font.pixelSize:11 }
    }
}
