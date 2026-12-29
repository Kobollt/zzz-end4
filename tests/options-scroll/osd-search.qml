import QtQuick
import Quickshell
import qs.modules.ii.settings as Options
import qs.modules.common

ShellRoot {
    FloatingWindow {
        visible: true; width: 1180; height: 780
        Options.SettingsContent { id: content; anchors.fill: parent; presented: true; pageActivated: true }
        Timer {
            interval: 200; repeat: true; running: true
            property int ticks: 0
            property int stage: 0
            property var field: null
            function find(item, predicate) {
                if (predicate(item)) return item
                for (const child of item.children ?? []) { const match=find(child,predicate); if(match)return match }
                return null
            }
            function check(value,message){if(!value)throw new Error(message)}
            onTriggered: {
                try {
                    check(++ticks<100,"timeout")
                    if(!Config.ready || !content.activePageLoader?.item) return
                    if(stage===0){
                        field=find(content, i=>typeof i.clearSearch==="function" && i.matches!==undefined)
                        if(!field || !field.catalog.some(row=>row.name==="OSD style")) return
                        field.text="OSD style"; stage=1
                    }else if(stage===1){
                        if(content.pages[content.currentPage].key!=="interface" || content.pendingPage!==-1) return
                        const page=content.activePageLoader.item
                        const control=find(page,i=>i.text==="OSD style" && i.visible && i.currentValue!==undefined)
                        check(field.currentMatch?.name==="OSD style" && field.currentMatch.group==="On-screen display","wrong search target")
                        check(control && page.searchBindings.length>0,"no filtered OSD control")
                        const original=control.currentValue
                        const next=original==="normal"?"sticker":"normal"
                        control.selected(next);check(Config.options.osd.style===next,"style did not change")
                        control.selected(original);check(Config.options.osd.style===original,"style did not restore")
                        check(!find(page,i=>i.searchSection===true && i.title==="Overview" && i.visible),"other section remained in filtered results")
                        console.log("QA_OSD_SEARCH",field.currentMatch.name,field.currentMatch.group,page.searchBindings.length)
                        field.clearSearch();stage=2
                    }else if(stage===2){
                        const page=content.activePageLoader.item
                        check(!content.searchingSettings && !page.searchBindings.length,"filters not cleared")
                        check(find(page,i=>i.searchSection===true&&i.title==="Overview"&&i.visible),"overview did not restore")
                        check(find(page,i=>i.text==="OSD style"&&i.visible),"OSD control not restored")
                        console.log("QA_PASS_OSD_SEARCH");Qt.quit()
                    }
                }catch(e){console.log("QA_FAIL_OSD_SEARCH",stage,e.message);Qt.quit()}
            }
        }
    }
}
