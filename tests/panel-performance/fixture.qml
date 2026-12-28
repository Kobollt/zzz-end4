import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.sidebarRight as Side
import qs.modules.ii.settings as Options
import qs.modules.ii.wallpaperSelector as Walls
import qs.modules.ii.overview as Overview

ShellRoot {
    FloatingWindow {
        visible: true; width: 1180; height: 780
        Rectangle {
            id: surface
            anchors.fill: parent; color:"#171b24"
            Loader { id: panel; anchors.fill:parent }
            Rectangle {
                width:3; height:3; x: paintProbe.xCoordinate; y:0; color:"white"
            }
        }
        Component { id: side; Side.SidebarRightContent { width: 430; anchors.right:parent.right } }
        Component { id: options; Options.SettingsContent { presented: true; pageActivated: true } }
        Component { id: walls; Walls.WallpaperSelectorContent {} }
        Component { id: clipboard; Overview.SearchWidget { anchors.top:parent.top; anchors.horizontalCenter:parent.horizontalCenter } }
        FrameAnimation {
            id: paintProbe
            running: true
            property real xCoordinate: 0
            property var intervals: []
            property int count: 0
            onTriggered: {
                xCoordinate = (xCoordinate+1)%100
                count++
                if (qa.measuring && frameTime>0) intervals.push(frameTime*1000)
            }
        }
        Timer {
            id: qa
            interval: 150; repeat: true; running: true
            property int ticks: 0
            property int stage: -1
            property double startMs: 0
            property bool measuring: false
            property bool capturePending: false
            property var names: ["sidebar","options","wallpapers","clipboard"]
            function begin(n,c) {
                stage=n
                paintProbe.intervals=[]
                measuring=true
                startMs=Date.now()
                panel.sourceComponent=c
                console.log("QA_PANEL_MOUNT",names[n],Date.now()-startMs)
            }
            function finish(next) {
                measuring=false
                let samples=paintProbe.intervals.slice().sort((a,b)=>a-b)
                console.log("QA_PANEL_METRIC",names[stage],JSON.stringify({samples:samples.length, p95:samples[Math.floor((samples.length-1)*.95)]??0,max:samples[samples.length-1]??0,over32:samples.filter(x=>x>32).length}))
                let path="/tmp/qa/"+names[stage]+".png"
                capturePending=true
                surface.grabToImage(result=>{result.saveToFile(path);capturePending=false;next()})
            }
            onTriggered: {
                if (++ticks>170){console.log("QA_FAIL_PANEL_TIMEOUT");Qt.quit();return}
                if (!Config.ready || capturePending) return
                if (stage===-1) {
                    if (ticks<8) return
                    Config.options.background.wallpaperPath="/tmp/qa/home/Pictures/Wallpapers/fixture-00.png"
                    Cliphist.entries=Array.from({length:1200},(_,i)=>(i+1)+"\tSynthetic clipboard entry "+i+" alpha")
                    Cliphist.favorites=Array.from({length:100},(_,i)=>({id:String(i),type:"text",preview:"Synthetic favorite "+i,text:"Synthetic favorite "+i}))
                    GlobalStates.sidebarRightOpen=true
                    begin(0,side)
                } else if (stage===0 && Date.now()-startMs>1300) {
                    finish(()=>{GlobalStates.sidebarRightOpen=false;begin(1,options)})
                } else if(stage===1 && Date.now()-startMs>2200) {
                    finish(()=>begin(2,walls))
                } else if(stage===2 && Date.now()-startMs>4200) {
                    finish(()=>{
                        GlobalStates.overviewOpen=true;begin(3,clipboard)
                        let start=Date.now()
                        LauncherSearch.query=Config.options.search.prefix.clipboard
                        const count=LauncherSearch.results.length
                        console.log("QA_CLIPBOARD_RESULTS",count,Date.now()-start)
                    })
                } else if(stage===3 && Date.now()-startMs>1300) {
                    finish(()=>{
                        const t=Date.now()
                        LauncherSearch.query=Config.options.search.prefix.clipboard+"alpha"
                        console.log("QA_CLIPBOARD_FILTER",LauncherSearch.results.length,Date.now()-t)
                        GlobalStates.overviewOpen=false
                        stage=4; startMs=Date.now()
                    })
                } else if(stage===4 && Date.now()-startMs>500){
                    console.log("QA_PASS_PANEL_PERFORMANCE"); Qt.quit()
                }
            }
        }
    }
}
