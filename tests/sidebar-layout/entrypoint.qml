import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.sidebarRight as R
import qs.modules.ii.sidebarLeft as L

ShellRoot {
    R.SidebarRight { id:right }
    L.SidebarLeft { id:left }
    FrameAnimation {
        running: qa.traceSide !== ""
        onTriggered: qa.sampleFrame()
    }
    Timer {
        id: qa
        interval: 60
        repeat: true
        running: true
        property int stage: -1
        property double started: 0
        property string traceSide: ""
        property var frames: []
        property var attachedContent: null
        function check(x,msg) { if (!x) throw new Error(msg) }
        function next() { started=Date.now();stage++ }
        function begin(side) {
            traceSide=side;frames=[]
            if (side==="right") GlobalStates.sidebarRightOpen=true
            else GlobalStates.sidebarLeftOpen=true
            next()
        }
        function sampleFrame() {
            const item=traceSide==="right"?right.entranceItem:left.sidebarContent?.parent
            if (!item || item.parent.width<=1 || item.parent.height<=1) return
            frames.push([item.x,item.parent.width,item.width,item.entranceProgress])
        }
        function checkFrames(side) {
            check(frames.length>4,side+" missing configured frames")
            const first=frames[0],last=frames[frames.length-1]
            const openingSteps=frames.filter(f=>f[3]>0.001 && f[3]<0.999)
            check(openingSteps.length>=3,side+" motion skipped")
            check(first[3] < 0.001,side+" started mid-animation")
            for(let i=1;i<frames.length;i++) {
                check(frames[i][3]+0.001>=frames[i-1][3],side+" direction reversed")
                if(side==="right")check(frames[i][0]+0.001>=frames[i][1]-frames[i][2], "right jumped left")
            }
            if(side==="right") {
                check(Math.abs(first[0]-first[1])<.01,"right first frame not at edge")
                check(Math.abs(last[0]-(last[1]-last[2]))<.01,"right final edge alignment")
            } else {
                check(first[0]+first[2]<=0.01,"left first frame leaked on screen")
                check(Math.abs(last[0]-Appearance.sizes.hyprlandGapsOut)<.01,"left final gap")
            }
            console.log("QA_SIDEBAR_GEOMETRY",side,"frames",frames.length,"first",first,"last",last)
            traceSide=""
        }
        onTriggered: {
            if (!Config.ready) return
            try {
                const elapsed=Date.now()-started
                if(stage===-1) {
                    Config.options.sidebar.keepRightSidebarLoaded=true
                    next()
                }else if(stage===0 && elapsed>1200){
                    check(!right.presented,"idle right detected")
                    begin("right")
                }else if(stage===1 && elapsed>1000 && right.entranceItem.entranceProgress===1){
                    checkFrames("right");GlobalStates.sidebarRightOpen=false;next()
                }else if(stage===2 && elapsed>400){
                    check(!right.presented && !right.transitionMounted,"right did not exit")
                    begin("right")
                }else if(stage===3 && elapsed>800 && right.entranceItem.entranceProgress===1){
                    checkFrames("right");GlobalStates.sidebarRightOpen=false;next()
                }else if(stage===4 && elapsed>400){
                    Config.options.sidebar.keepRightSidebarLoaded=false;next()
                }else if(stage===5 && elapsed>300){
                    check(!right.contentReady,"cold loader retained")
                    begin("right")
                }else if(stage===6 && elapsed>1500 && right.entranceItem.entranceProgress===1){
                    checkFrames("right");GlobalStates.sidebarRightOpen=false;next()
                }else if(stage===7 && elapsed>400){
                    check(!right.presented && !right.contentReady,"right cold exit retained")
                    begin("left")
                }else if(stage===8 && elapsed>1100 && left.sidebarContent.parent.entranceProgress===1){
                    checkFrames("left");GlobalStates.sidebarLeftOpen=false;next()
                }else if(stage===9 && elapsed>400){
                    check(!left.sidebarContent.parent.visible,"left did not exit")
                    begin("left")
                }else if(stage===10 && elapsed>800 && left.sidebarContent.parent.entranceProgress===1){
                    checkFrames("left");GlobalStates.sidebarLeftOpen=false;next()
                }else if(stage===11 && elapsed>75){
                    check(left.sidebarContent.parent.visible,"left exit truncated")
                    GlobalStates.sidebarLeftOpen=true;next()
                }else if(stage===12 && elapsed>650){
                    check(left.sidebarContent.parent.entranceProgress===1,"left reversal failed")
                    attachedContent=left.sidebarContent
                    left.pin=true
                    GlobalStates.screenLocked=true;next()
                }else if(stage===13 && elapsed>250){
                    check(GlobalStates.sidebarLeftOpen && left.pin,"lock lost pinned request")
                    check(!right.presented && GlobalFocusGrab.dismissable.length===0,"locked overlays retained dismissable input")
                    GlobalStates.sidebarRightOpen=true;next()
                }else if(stage===14 && elapsed>250){
                    check(!GlobalStates.sidebarRightOpen,"locked right request accepted")
                    GlobalStates.screenLocked=false;next()
                }else if(stage===15 && elapsed>500){
                    check(left.sidebarContent.parent.entranceProgress===1,"pinned sidebar not restored")
                    left.pin=false
                    left.toggleDetach();next()
                }else if(stage===16 && elapsed>300){
                    check(left.detach && left.sidebarContent===attachedContent,"detaching discarded content")
                    left.toggleDetach();next()
                }else if(stage===17 && elapsed>500){
                    check(!left.detach && left.sidebarContent===attachedContent,"reattach discarded content")
                    GlobalStates.sidebarLeftOpen=false;next()
                }else if(stage===18 && elapsed>500){
                    check(!left.sidebarContent.parent.visible,"reattached left did not exit")
                    check(!right.presented && GlobalFocusGrab.dismissable.length===0,"closed sidebar retained input")
                    console.log("QA_PASS_SIDEBAR_LAYOUT",5);Qt.quit()
                }
                check(Date.now()-started<5500 || stage<0,"timeout stage "+stage)
            }catch(e){console.log("QA_FAIL_SIDEBAR_LAYOUT",stage,e.message);Qt.quit()}
        }
    }
}
