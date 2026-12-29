import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.settings as Options

ShellRoot {
    Options.Settings { id: settings }
    Process { id: ipc }
    Timer {
        id: qa
        interval: 16; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property int pageIndex: 0
        property var pageKeys: Quickshell.env("QA_SCROLL_PAGES")==="heavy" ? ["background","bar"] : ["general","interface","niri"]
        property var previousPage: null
        property real stableHeight: -1
        property double stableSince: 0
        property var page: null
        property var handler: null
        property var gaps: []
        property double started: 0
        property double last: 0
        property int sample: 0
        property real initial: 0
        property real expected: 0
        property real originalHeight: 0
        function check(x,m){if(!x)throw new Error(m)}
        function next(){stage++;started=Date.now();last=started}
        function find(item) {
            if(!item)return null
            if(typeof item.handleWheel==="function" && item.view?.contentHeight>item.view?.height)return item
            for(const child of item.children??[]){const result=find(child);if(result)return result}
            return null
        }
        function verifyViewport() {
            const view=handler.view
            let culled=0, shown=0
            function visit(item) {
                if(item.searchSection===true && item.visible && item.height>0) {
                    const p=item.mapToItem(view.contentItem,0,0)
                    if(p.y+item.height>=view.contentY && p.y<=view.contentY+view.height) {
                        check(item.opacity===1,"visible section lost: "+item.title)
                        shown++
                    } else if(p.y+item.height<view.contentY-244 || p.y>view.contentY+view.height+244) {
                        check(item.opacity===0,"offscreen section drawn: "+item.title)
                        culled++
                    }
                }
                for(const child of item.children??[])visit(child)
            }
            visit(page)
            check(shown>0 && culled>0,"culling not exercised")
            check(view.contentHeight===originalHeight,"culling altered layout "+originalHeight+"→"+view.contentHeight)
        }
        function send(phase,y){
            const ev={phase:phase,pixelDelta:Qt.point(0,y),angleDelta:Qt.point(0,0),inverted:true}
            handler.handleWheel(ev,Date.now())
            return ev.accepted
        }
        onTriggered: {
            if(++ticks>2100){console.log("QA_FAIL_SCROLL timeout",stage,pageIndex);Qt.quit();return}
            if(!Config.ready || !WM.activeWorkspace?.output)return
            const elapsed=Date.now()-started
            try {
                if(stage===0){
                    ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call","settings","open"];ipc.running=true;next()
                }else if(stage===1 && GlobalStates.settingsOverlayMotion?.progress>.99 && elapsed>400){
                    previousPage=GlobalStates.currentPageInstance
                    stableHeight=-1;stableSince=Date.now()
                    GlobalStates.settingsPage=pageKeys[pageIndex];next()
                }else if(stage===2 && GlobalStates.currentPageInstance && GlobalStates.currentPageInstance!==previousPage && elapsed>850){
                    page=GlobalStates.currentPageInstance;handler=find(page)
                    check(handler,"no scroll handler for "+pageKeys[pageIndex])
                    if(stableHeight!==handler.view.contentHeight){stableHeight=handler.view.contentHeight;stableSince=Date.now();return}
                    if(Date.now()-stableSince<400)return
                    check(handler.view.contentHeight-handler.view.height>250,"page not scrollable")
                    handler.view.contentY=0
                    originalHeight=handler.view.contentHeight
                    verifyViewport()
                    // Quantization may only change culling when crossing a
                    // band. A one-pixel gesture must still move content.
                    if (handler.view.optionsCullBand !== undefined) {
                        handler.view.contentY=63; check(handler.view.optionsCullBand===0,"early band shift")
                        handler.view.contentY=64; check(handler.view.optionsCullBand===64,"band shift delayed")
                        verifyViewport()
                        handler.view.contentY=0
                    }
                    const detent={phase:Qt.NoScrollPhase,pixelDelta:Qt.point(0,0),angleDelta:Qt.point(0,-120)}
                    handler.handleWheel(detent,Date.now())
                    check(!detent.accepted && handler.view.contentY===0,"mouse wheel was swallowed")
                    send(Qt.ScrollBegin,0)
                    initial=handler.view.contentY;expected=initial
                    for(let i=0;i<5;i++){expected+=2*handler.gain;send(Qt.ScrollUpdate,-2)}
                    check(handler.view.contentY>initial,"positive motion missing")
                    gaps=[];sample=0
                    console.log("QA_SCROLL_BEGIN",pageKeys[pageIndex],handler.view.contentHeight,handler.view.height)
                    next()
                }else if(stage===3){
                    const now=Date.now();gaps.push(now-last);last=now
                    // Two input samples per display tick simulate a modern
                    // high-rate touchpad; include reversing and small deltas.
                    if(sample<70){
                        const forward=Math.max(27,Math.ceil((handler.view.contentHeight-handler.view.height)/(45*2*handler.gain)))
                        const delta=sample<45?-forward:Math.round(forward*.48)
                        for(let i=0;i<2;i++){send(Qt.ScrollUpdate,delta);expected=Math.max(0,Math.min(handler.view.contentHeight-handler.view.height,expected-delta*handler.gain))}
                        sample++
                    }else{
                        verifyViewport()
                        send(Qt.ScrollMomentum,-3);expected=Math.min(handler.view.contentHeight-handler.view.height,expected+3*handler.gain)
                        send(Qt.ScrollEnd,0)
                        check(Math.abs(handler.view.contentY-expected)<1,"gesture distance "+handler.view.contentY+" vs "+expected)
                        const sorted=gaps.slice().sort((a,b)=>a-b)
                        console.log("QA_SCROLL_RESULT",pageKeys[pageIndex],"max",sorted[sorted.length-1],"p95",sorted[Math.floor(sorted.length*.95)],"actual",handler.view.contentY)
                        console.log("QA_SCROLL_END",pageKeys[pageIndex]);next()
                    }
                }else if(stage===4 && elapsed>220){
                    check(Math.abs(handler.view.contentY-expected)<1 && !handler.view.flicking,"duplicate coast")
                    verifyViewport()
                    handler.view.contentY=handler.view.contentHeight-handler.view.height
                    verifyViewport()
                    handler.view.contentY=0
                    verifyViewport()
                    console.log("QA_CULLING_PASS",pageKeys[pageIndex])
                    if(++pageIndex===pageKeys.length){
                        ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call","settings","close"];ipc.running=true;next();return
                    }
                    stage=1
                }else if(stage===5 && elapsed>1000){
                    check(!GlobalStates.settingsOverlayPresented,"options retained")
                    console.log("QA_PASS_OPTIONS_SCROLL",pageIndex);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_SCROLL",stage,pageIndex,e.message);Qt.quit()}
        }
    }
}
