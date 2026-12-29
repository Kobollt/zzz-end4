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
        id: qa; interval:100; repeat:true; running:true
        property int stage:0; property int ticks:0; property double started:0
        property var page:null; property var handler:null; property var clock:null; property var clockCard:null
        property double oldTime:0; property real oldAngle:0; property var shapeList:null; property var preview:null
        property int shapeCount:0; property int morphCount:0; property bool changed:false
        property bool expectedOptimized: Quickshell.env("QA_OPTIMIZED")==="1"
        function check(x,m){if(!x)throw new Error(m)}
        function next(){stage++;started=Date.now()}
        function all(item,predicate,result=[]){if(!item)return result;if(predicate(item))result.push(item);for(const child of item.children??[])all(child,predicate,result);return result}
        function find(item,predicate){return all(item,predicate)[0]??null}
        function activate(key){page=GlobalStates.currentPageInstance;GlobalStates.settingsPage=key;started=Date.now()}
        function newPage(){return GlobalStates.currentPageInstance && GlobalStates.currentPageInstance!==page}
        function usePage(){page=GlobalStates.currentPageInstance;handler=find(page,i=>typeof i.handleWheel==="function" && i.view?.contentHeight>i.view?.height);check(handler,"no page scroll")}
        function scrollInto(item){const view=handler.view;const p=item.mapToItem(view.contentItem,0,0);view.contentY=Math.max(0,Math.min(p.y-40,view.contentHeight-view.height))}
        onTriggered:{
            if(++ticks>220){console.log("QA_FAIL_HEAVY timeout",stage);Qt.quit();return}
            if(!Config.ready || !WM.activeWorkspace?.output)return
            const elapsed=Date.now()-started
            try {
                if(stage===0){
                    Config.options.time.secondPrecision=true
                    Config.options.background.centeredWallpaper=true
                    Config.options.background.wallpaperPath="/tmp/qa/test-wallpaper.svg"
                    Config.options.bar.vertical=false
                    ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call","settings","open"];ipc.running=true;next()
                }else if(stage===1 && GlobalStates.settingsOverlayMotion?.progress>.99){activate("general");next()}
                else if(stage===2 && newPage() && elapsed>400){
                    usePage();clock=find(page,i=>typeof i.hourAngle==="number"&&typeof i.minuteAngle==="number"&&i.autoTime!==undefined);clockCard=find(page,i=>i.now instanceof Date && i.width>100)
                    check(clock&&clockCard,"no actual General clock")
                    if(expectedOptimized) {
                        const ordinary=all(page,i=>i.previousChoice!==undefined&&typeof i.modelData==="object"&&i.leftmost!==undefined)
                        check(ordinary.length>=3,"ordinary choice rows missing")
                        for(const b of ordinary)check(b.leftmost===(!b.previousChoice||b.previousChoice.y!==b.y)&&b.rightmost===(!b.nextChoice||b.nextChoice.y!==b.y),"ordinary row ends wrong")
                        console.log("QA_ORDINARY_WRAP",ordinary.length)
                    }
                    handler.view.contentY=handler.view.contentHeight-handler.view.height;next()
                }else if(stage===3 && elapsed>300){oldAngle=clock.minuteAngle;oldTime=clockCard.now.getTime();next()}
                else if(stage===4 && elapsed>2300){
                    const da=clock.minuteAngle-oldAngle,dt=clockCard.now.getTime()-oldTime
                    console.log("QA_GENERAL_OFFSCREEN",dt,da,clock.autoTime)
                    if(expectedOptimized)check(dt===0&&Math.abs(da)<.001&&!clock.autoTime,"offscreen clocks still run")
                    else check(dt>900&&Math.abs(da)>.001,"baseline did not exercise clock updates")
                    handler.view.contentY=0;next()
                }else if(stage===5 && elapsed>350){
                    check(clock.autoTime,"clock did not resume");check(clockCard.now.getTime()>oldTime,"clock stale after return")
                    activate("background");next()
                }else if(stage===6 && newPage() && elapsed>400){
                    usePage(); const shapes=all(page,i=>i.roundedPolygon!==undefined&&i.morph!==undefined&&i.implicitSize!==undefined&&i.implicitSize<32)
                    shapeCount=shapes.length;morphCount=shapes.filter(i=>i.morph!==null&&i.morph!==undefined).length
                    check(shapeCount>=60,"not real shape arrays "+shapeCount)
                    console.log("QA_DESKTOP_SHAPES",shapeCount,morphCount,"page_load_ms",elapsed)
                    if(expectedOptimized)check(morphCount===0,"static shape morph allocations remain")
                    else check(morphCount===shapeCount,"baseline morph allocation count")
                    shapeList=find(page,i=>i.optionsStyle===true&&i.options?.length>=30&&typeof i.getShape==="function")
                    check(shapeList,"shape list missing")
                    if(expectedOptimized) {
                        const buttons=all(shapeList,i=>typeof i.modelData==="string" && i.leftmost!==undefined && i.rightmost!==undefined).sort((a,b)=>a.index-b.index)
                        check(buttons.length===31,"shape button count")
                        for(let i=0;i<buttons.length;i++) {
                            const b=buttons[i]
                            check(b.leftmost===(i===0||buttons[i-1].y!==b.y) && b.rightmost===(i===buttons.length-1||buttons[i+1].y!==b.y),"row ends wrong")
                        }
                    }
                    scrollInto(shapeList);next()
                }else if(stage===7 && elapsed>550){
                    const rect=shapeList.mapToItem(handler.view,0,0,shapeList.width,shapeList.height)
                    check(rect.y+rect.height>=0&&rect.y<=handler.view.height,"shape list not visible")
                    check(shapeList.grabToImage(result=>{check(result.saveToFile("/tmp/qa/shape-grid.png"),"shape grid capture");changed=true}),"shape capture request")
                    next()
                }else if(stage===8 && changed){
                    const choices=all(shapeList,i=>i.modelData==="Diamond"&&typeof i.clicked==="function")
                    check(choices.length===1,"no shape button")
                    choices[0].clicked();check(shapeList.currentValue==="Diamond","shape selection lost")
                    const art=find(page,i=>i.rasterSize!==undefined&&i.imageLoaded!==undefined)
                    check(art,"wallpaper preview missing")
                    scrollInto(art);next()
                }else if(stage===9 && elapsed>700){
                    const art=find(page,i=>i.rasterSize!==undefined&&i.imageLoaded!==undefined)
                    check(art.imageLoaded&&art.rasterSize.width>0,"wallpaper art was not decoded")
                    console.log("QA_WALLPAPER_RASTER",art.rasterSize.width,art.rasterSize.height)
                    console.log("QA_PASS_HEAVY_PAGES",shapeCount,morphCount);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_HEAVY",stage,e.message);Qt.quit()}
        }
    }
}
