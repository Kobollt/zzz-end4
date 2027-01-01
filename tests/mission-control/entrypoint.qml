import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview
ShellRoot {
    Overview.Overview { id: overview }
    Process { id: pointer; stderr: SplitParser { onRead: data => console.log("MISSION_POINTER",data) } }
    Timer {
        id: qa; interval:250; repeat:true; running:true
        property int stage:0; property int ticks:0
        property var sourceId:null; property var targetId:null; property var oldActive:null; property var windowId:null; property int oldCount:0; property bool captureDone:false; property var point:null
        property real fixedHeight:0; property int countBeforeAdd:0; property int settle:0; property real oldScroll:0; property var previewSelection:null; property var activeAfterDrop:null
        function find(item,name){if(item.objectName===name)return item;for(const child of item.children??[]){const result=find(child,name);if(result)return result}return null}
        function check(x,msg){if(!x)throw new Error(msg)}
        onTriggered: {
            if(++ticks>120){console.log("MISSION_FAIL timeout stage",stage);Qt.quit();return}
            if(!Config.ready||!WM.activeWorkspace||WM.windowList.length<2)return
            try {
                const p=overview.workspacePreview
                if(stage===0){Config.options.overview.style="mission-control";Config.options.overview.enable=true;Config.options.background.wallpaperPath=Quickshell.env("QA_WALLPAPER");GlobalStates.overviewOpen=true;stage++;return}
                if(stage===1&&p&&p.workspaces.length>=2){
                    oldActive=p.activeRecord.id;sourceId=p.workspaces.find(w=>p.windowsForWorkspace(w.id).length>0&&w.id!==oldActive)?.id;targetId=oldActive
                    check(sourceId!==null&&sourceId!==undefined,"occupied source missing");check(p.selectWorkspace(sourceId),"cannot select source");check(p.selectedWindows.length>0&&p.selectedWindows.every(x=>x.workspaceId===sourceId),"scope mixed");check(p.activeRecord.id===oldActive&&GlobalStates.overviewOpen,"preview changed real focus")
                    windowId=p.selectedWindows[0].id;oldCount=p.workspaces.length;check(p.addWorkspace(),"+ failed");stage++;return
                }
                if(stage===2&&p&&p.workspaces.length>oldCount){
                    check(p.activeRecord.id===oldActive,"plus changed real focus");check(p.selectedWindows.length===0,"empty preview borrowed windows");check(p.wallpaper!=="","wallpaper missing");targetId=p.selectedId
                    p.grabToImage(result=>{result.saveToFile(Quickshell.env("QA_OUTPUT")+"/empty.png");p.selectWorkspace(sourceId);qa.captureDone=true});stage++;return
                }
                if(stage===3&&p&&captureDone){check(p.selectedWindows.length>0,"source disappeared");captureDone=false;p.grabToImage(result=>{result.saveToFile(Quickshell.env("QA_OUTPUT")+"/occupied.png");qa.captureDone=true});stage++;return}
                if(stage===4&&p&&captureDone){const rail=find(p,"mission-control-rail");const i=p.workspaces.findIndex(w=>w.id===targetId);rail.positionViewAtIndex(i,ListView.Contain);const tile=rail.itemAtIndex(i);if(!tile)return;point=tile.mapToItem(p,tile.width/2,tile.height/2);check(p.targetAt(point.x,point.y)===targetId,"rail hit wrong");p.dragWindow=p.selectedWindows.find(x=>x.id===windowId);p.dragSource=sourceId;p.dragX=point.x;p.dragY=point.y;p.dragging=true;p.updateTarget(point.x,point.y);stage++;return}
                if(stage===5&&p&&p.selectedId===targetId){check(WM.windowList.some(x=>x.id===windowId&&x.workspaceId===sourceId),"dwell moved window before release");p.commitDrop();stage++;return}
                if(stage===6&&p&&WM.windowList.some(x=>x.id===windowId&&x.workspaceId===targetId)){check(p.activeRecord.id===oldActive,"drop followed window");check(p.selectedId===targetId,"drop preview wrong");const search=find(overview.warmSurface.contentItem,"overview-search-widget");check(search&&search.missionControlNavigation,"search integration unavailable");search.activateEmptyRequested();stage++;return}
                if(stage===7&&WM.activeWorkspace.id===targetId){check(!GlobalStates.overviewOpen,"Enter did not close");if(!Quickshell.env("QA_POINTER")){console.log("MISSION_PASS",WM.compositor,"selected only / + / empty wallpaper / real nonfollow drop / Enter");Qt.quit();return} activeAfterDrop=WM.activeWorkspace.id;GlobalStates.overviewOpen=true;stage++;return}
                if(stage===8&&p&&p.workspaces.length>=2){fixedHeight=p.cardHeight;countBeforeAdd=0;stage++;return}
                if(stage===9&&p){check(p.cardHeight===fixedHeight,"card height changed with workspace count");check(WM.activeWorkspace.id===activeAfterDrop,"add activated real workspace");if(p.workspaces.length<10){if(p.workspaces.length!==countBeforeAdd&&p.canAdd){countBeforeAdd=p.workspaces.length;check(p.addWorkspace(),"repeated plus failed")}return}settle=0;stage++;return}
                if(stage===10&&p&&++settle>6){const rail=find(p,"mission-control-rail");check(Math.abs(rail.height-(4*p.cardHeight+3*p.gap))<1.5,"not four fixed slots");oldScroll=rail.contentY;check(oldScroll>0,"tail not scrollable");previewSelection=p.selectedId;const pos=rail.mapToItem(null,rail.width/2,rail.height/2);pointer.command=[Quickshell.env("QA_POINTER"),String(Math.round(pos.x)),String(Math.round(pos.y)),String(overview.warmSurface.width),String(overview.warmSurface.height),"scroll","-100","16"];pointer.running=true;settle=0;stage++;return}
                if(stage===11&&p&&!pointer.running&&++settle>6){const rail=find(p,"mission-control-rail");check(rail.contentY<oldScroll-20,"actual finger scroll did not move rail");check(p.selectedId===previewSelection&&WM.activeWorkspace.id===activeAfterDrop,"scroll changed selected/active workspaces");p.grabToImage(result=>{result.saveToFile(Quickshell.env("QA_OUTPUT")+"/ten-top.png");console.log("MISSION_PASS",WM.compositor,"ten workspaces, fixed four slots, independent actual scroll, selection/+ / empty wallpaper / real nonfollow drop / Enter");GlobalStates.overviewOpen=false;Qt.quit()});stage++;return}
            }catch(e){console.log("MISSION_FAIL",stage,e);Qt.quit()}
        }
    }
}
