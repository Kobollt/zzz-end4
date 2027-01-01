import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview

ShellRoot {
    Overview.Overview { id: overview }
    Process { id: action; stderr: SplitParser { onRead: data => console.log("SPOTLIGHT_POINTER",data) } }
    Timer {
        id: qa; interval: 200; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property int delay: 0
        property point before
        property bool captured: false
        function next(){stage++;delay=0}
        function find(item, name) { if(item.objectName===name) return item; for(const child of item.children??[]){const result=find(child,name);if(result)return result}return null }
        function check(x,msg){if(!x)throw new Error(msg);console.log("SPOTLIGHT_CHECK",msg)}
        function shot(name){captured=false;overview.spotlightSearch.grabToImage(result=>{result.saveToFile(Quickshell.env("QA_OUTPUT")+"/"+name+".png");qa.captured=true})}
        onTriggered: {
            if(++ticks>100) { console.log("SPOTLIGHT_FAIL timeout",stage,LauncherSearch.query,LauncherSearch.mathResult); Qt.quit();return }
            if(!Config.ready||!WM.activeWorkspace)return
            delay++
            try {
                const panel=overview.spotlightSearch
                if(stage===0){ Config.options.overview.style="mission-control"; Config.options.overview.enable=true; overview.toggleSpotlight();next();return }
                if(stage===1&&delay>3){check(overview.spotlightMode && GlobalStates.overviewOpen && !overview.workspacePreviewLoaded,"standalone hides workspace preview only");check(panel.width>=Math.min(650,overview.warmSurface.width-40) && panel.width<=overview.warmSurface.width-16 && panel.height<130,"compact Spotlight initial size");before=panel.mapToItem(null,0,0);console.log("SPOTLIGHT_GEOMETRY",panel.x,panel.y,panel.width,panel.height,panel.parent.x,panel.parent.y,panel.parent.width,panel.parent.height,overview.warmSurface.width,overview.warmSurface.height,overview.spotlightMode);shot("empty");next();return}
                if(stage===2&&captured){const grip=find(panel,"spotlight-drag-grip");check(grip!==null,"drag grip exists");const point=grip.mapToItem(null,grip.width/2,grip.height/2);const w=overview.warmSurface.width;const h=overview.warmSurface.height;console.log("SPOTLIGHT_GRIP",point,w,h);action.command=[Quickshell.env("QA_POINTER"),String(Math.round(point.x)),String(Math.round(point.y)),String(w),String(h),"drag",String(Math.round(point.x+140)),String(Math.round(point.y+70))];action.running=true;next();return}
                if(stage===3&&!action.running&&delay>3){const p=panel.mapToItem(null,0,0);console.log("SPOTLIGHT_POSITION",before,p);check(p.x>before.x+90 && p.y>before.y+40,"real pointer drags Spotlight, not text field");panel.setSearchingText("2+2");next();return}
                if(stage===4&&delay>4&&String(LauncherSearch.mathResult).includes("4")&&panel.resultCount>0){check(overview.spotlightMode&&!overview.workspacePreviewLoaded,"calculator works inside moved Spotlight");shot("calculator");next();return}
                if(stage===5&&captured){panel.setSearchingText("foot");next();return}
                if(stage===6&&delay>3&&LauncherSearch.results.some(x=>String(x.name).toLowerCase().includes("foot"))){check(panel.resultCount>0,"existing application search works");shot("apps");next();return}
                if(stage===7&&captured){panel.setSearchingText(Config.options.search.prefix.help);next();return}
                if(stage===8&&delay>3){check(LauncherSearch.results.length>0,"existing prefix help remains available");panel.setSearchingText("");overview.toggleSpotlight();next();return}
                if(stage===9&&delay>3&&overview.workspacePreviewLoaded){check(!overview.spotlightMode && overview.workspacePreviewLoaded,"back to configured Mission Control");GlobalStates.overviewOpen=false;next();return}
                if(stage===10&&delay>2){check(!overview.spotlightMode && !GlobalStates.overviewOpen,"normal close/reset preserves original route");console.log("SPOTLIGHT_PASS");Qt.quit()}
            }catch(e){console.log("SPOTLIGHT_FAIL",stage,e);Qt.quit()}
        }
    }
}
