import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.bar as Bar

ShellRoot {
    Bar.Bar {}
    Process { id: pointer; stderr: SplitParser { onRead: data => console.log("TRAY_POINTER",data) } }
    Timer {
        id: qa; interval:250; repeat:true; running:true
        property int stage:0; property int ticks:0; property int delay:0
        property var targets:[]
        function find(item){if(item.item?.id==="zzz-qa" && item.implicitWidth===20)return item;for(const child of item.children??[]){const result=find(child);if(result)return result}return null}
        onTriggered:{
            if(++ticks>100){console.log("TRAY_MULTI_FAIL timeout",stage,GlobalStates.previewBars.length,Quickshell.screens.length);Qt.quit();return}
            if (!Config.ready||!SystemTray.items.values.length||GlobalStates.previewBars.length<2||WM.monitors.length<2)return
            if(stage===0){
                const items=GlobalStates.previewBars.map(b=>({screen:b.monitor,control:find(b.item),bar:b.item}))
                if(items.some(b=>!b.control))return
                const minX=Math.min(...WM.monitors.map(m=>m.x)),minY=Math.min(...WM.monitors.map(m=>m.y));const maxX=Math.max(...WM.monitors.map(m=>m.x+m.width/m.scale)),maxY=Math.max(...WM.monitors.map(m=>m.y+m.height/m.scale))
                targets=items.map(b=>{const mon=WM.monitors.find(m=>m.name===b.screen.name),window=b.control.QsWindow.window;const point=b.control.mapToItem(null,b.control.width/2,b.control.height/2);return {name:b.screen.name,x:Math.round(mon.x-minX+window.margins.left+point.x),y:Math.round(mon.y-minY+window.margins.top+point.y),w:Math.round(maxX-minX),h:Math.round(maxY-minY)}}).sort((a,b)=>a.x-b.x)
                console.log("TRAY_MULTI_TARGETS",JSON.stringify(targets));stage++;delay=0;return
            }
            if(stage===1||stage===2){if(pointer.running)return;if(delay++<3)return;const t=targets[stage-1];pointer.command=[Quickshell.env("QA_POINTER"),String(t.x),String(t.y),String(t.w),String(t.h),"left"];pointer.running=true;stage++;delay=0;return}
            if(stage===3&&!pointer.running&&++delay>4){console.log("TRAY_MULTI_PASS two actual bar item clicks");Qt.quit()}
        }
    }
}
