import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.settings as S
import qs.modules.ii.bar as B

ShellRoot {
    FloatingWindow {
        id: window
        visible: true
        width: Number(Quickshell.env("QA_WIDTH") || 1180)
        height: Number(Quickshell.env("QA_HEIGHT") || 864)
        Rectangle {
            id: stage; anchors.fill: parent; color: "#17181b"
            S.SettingsContent { id: settings; anchors.fill: parent; presented: true; pageActivated: true }
        }
        B.BarContent { id: testbar; y: window.height+10; width: 1100
            Component.onCompleted: { GlobalStates.settingsOpen=true; GlobalStates.registerBar(testbar,{ name:"QA",width:1920,height:1080 },false) }
        }
        Timer {
            id: qa; running:true; repeat:true; interval:150
            property int step:0; property int ticks:0; property var pages:[0,2,3,6,6,1,4,5,7,8,9]
            property var origin:null; property var sticky:null; property bool changedPage:false
            property bool scrolled:false; property var start:null; property bool capturing:false
            function check(ok,msg) { if(!ok) throw Error(msg) }
            function find(item,matcher){ if(matcher(item))return item;for(const child of item.children??[]){const result=find(child,matcher);if(result)return result}return null}
            onTriggered: {
                try {
                    if(capturing)return
                    check(++ticks<150,"timeout")
                    if(!Config.ready)return
                    if(step>=pages.length){console.log("QA_PASS_STICKY_PREVIEW",window.width,window.height);Qt.quit();return}
                    if(!changedPage){
                        Config.options.background.wallpaperPath="/tmp/qa/synthetic.svg"
                        Config.options.profile.displayName="QA profile"
                        settings.showingProfile=pages[step]===9
                        settings.currentPage=pages[step]===9?8:pages[step];changedPage=true;scrolled=false;start=Date.now();return
                    }
                    const page=settings.activePageLoader?.item
                    if(!page||Date.now()-start<550)return
                    if(step>=5){
                        check(!page.stickyPreviewItem,"unrelated settings page has spurious preview")
                        console.log("QA_VISIT_ORDINARY",pages[step],settings.activePageLoader.status)
                        step++;changedPage=false;return
                    }
                    if(!page.stickyPreviewItem)return
                    if(step===4&&page.lockTab===false){page.lockTab=true;start=Date.now();return}
                    if(!scrolled){
                        sticky=page.stickyPreviewItem
                        check(sticky.parent===page.stickyPreviewContainer,"not outside settings Flickable")
                        check(page.stickySplit,"expected responsive split at this width")
                        check(page.settingsLaneWidth<page.width-140,"settings lane not bounded")
                        check(sticky.width>120&&sticky.height>45,"preview is not rendered")
                        origin=sticky.mapToItem(stage,0,0)
                        check(origin.x>page.mapToItem(stage,0,0).x+page.settingsLaneWidth-4,"sticky is not right-aligned")
                        if(step===0||step===2)check(page.revealSetting("Change wallpaper",step===0?"Wallpaper & Colors":"Wallpaper"),"right CTA not searchable")
                        if(step===3||step===4) {
                            const change=find(sticky,i=>i.mainText==="Change wallpaper" && i.visible)
                            check(change && page.revealSetting("Change wallpaper"),"login/lock wallpaper CTA missing")
                        }
                        if(step===1) {
                            const preview=find(sticky,i=>i.zoomPart!==undefined)
                            check(preview && preview.stickyDetail,"bar magnification missing")
                            const picker=find(preview,i=>i.currentValue===.5 && i.options?.length===3)
                            if(picker){picker.selected(0);check(preview.zoomPart===0,"bar detail selector didn't update");picker.selected(.5)}
                        }
                        const prevY=page.contentY
                        page.contentY=Math.max(0,page.contentHeight-page.height-15)
                        check(page.contentY>prevY,"settings don't scroll")
                        scrolled=true;start=Date.now();return
                    }
                    const p=sticky.mapToItem(stage,0,0)
                    check(Math.abs(p.x-origin.x)<0.1&&Math.abs(p.y-origin.y)<0.1,"preview moved while scrolling")
                    console.log("QA_STICKY",step,page.settingsLaneWidth,sticky.width,page.contentY,p.x,p.y)
                    const key=step
                    if(Quickshell.env("QA_CAPTURE")!=="") {
                        capturing=true
                        check(stage.grabToImage(r=>{
                            r.saveToFile("/tmp/qa/sticky-"+window.width+"-"+key+".png")
                            page.contentY=0;step++;changedPage=false;capturing=false
                        }),"capture request failed")
                    } else { page.contentY=0;step++;changedPage=false }
                } catch(e){console.log("QA_FAIL_STICKY_PREVIEW",step,e.message);Qt.quit()}
            }
        }
    }
}
