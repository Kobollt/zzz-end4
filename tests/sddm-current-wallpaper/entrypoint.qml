import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.settings as Settings

ShellRoot {
    FloatingWindow {
        visible: true; width: 1180; height: 780
        Settings.SettingsContent { id: settings; anchors.fill: parent; presented: true; pageActivated: true }
    }
    Timer {
        interval: 220; running: true; repeat: true
        property int stage: 0
        property int ticks: 0
        property var field: null
        property bool capturePending: false
        property int captureDelay: 0
        function find(item, predicate) {
            if (!item) return null
            if (predicate(item)) return item
            for (const child of item.children ?? []) { const match=find(child,predicate); if(match) return match }
            return null
        }
        function check(value, why) { if (!value) throw new Error(why) }
        onTriggered: {
            if (capturePending) return
            if (++ticks>100) { console.log("QA_FAIL_SDDM_CURRENT timeout",stage); Qt.quit();return }
            if (!Config.ready) return
            try {
                if (stage===0) {
                    check(WM.compositor==="niri", "expected Niri settings")
                    Config.options.background.wallpaperPath="/tmp/qa/current.png"
                    Config.options.background.lockWall="/tmp/qa/lock.png"
                    field=find(settings,i=>typeof i.clearSearch==="function" && i.matches!==undefined)
                    if (!field) return
                    field.text="current desktop wallpaper"; stage++
                } else if (stage===1) {
                    const page=settings.activePageLoader?.item
                    if (!page?.ready || settings.pendingPage!==-1) return
                    const button=find(page,i=>i.objectName==="sddmCurrentWallpaper")
                    const def=find(page,i=>i.objectName==="sddmDefaultWallpaper")
                    if (!button) return
                    check(settings.currentPage===6 && !page.lockTab,"search didn't open SDDM")
                    check(field.matches.some(i=>i.name==="Current desktop wallpaper"&&!i.lock),"missing search entry")
                    check(button.visible&&button.enabled&&!button.selected&&def.selected,"wrong initial selection")
                    check(def.enabled && def.shadeSelection && button.shadeSelection,"wallpaper choices not separately styled")
                    check(def.selectedBackground.r < def.colBackground.r && def.selectedBackground.r < .14 && def.labelColor===ZzzStyle.paper,"default selection not darkened/readable")
                    button.clicked()
                    check(page.follow&&button.selected&&!def.selected&&page.wall==="/tmp/qa/current.png","desktop selection didn't set preview")
                    check(Config.options.background.lockWall==="/tmp/qa/lock.png","lock changed")
                    stage++
                } else if (stage===2) {
                    const page=settings.activePageLoader.item
                    const preview=find(page,i=>i.objectName==="accessPreviewWallpaper")
                    if (preview.status!==Image.Ready) return
                    check(preview.source.toString().endsWith("/current.png"),"preview source wrong")
                    const button=find(page,i=>i.objectName==="sddmCurrentWallpaper")
                    const apply=find(page,i=>i.mainText==="Apply")
                    const def=find(page,i=>i.objectName==="sddmDefaultWallpaper")
                    if (Math.abs(button.background.color.r-button.selectedBackground.r)>.01 || Math.abs(def.background.color.r-def.colBackground.r)>.01) return
                    check(button.background.color.r < .14 && button.labelColor===ZzzStyle.paper,"selected wallpaper not dark and readable")
                    check(def.background.color.r > button.background.color.r,"unselected wallpaper not brighter")
                    check(!apply.shadeSelection && apply.selectedBackground===ZzzStyle.accent,"Apply styling changed")
                    Config.options.background.wallpaperPath="/tmp/qa/next.png"
                    stage++
                } else if (stage===3) {
                    const page=settings.activePageLoader.item
                    const preview=find(page,i=>i.objectName==="accessPreviewWallpaper")
                    if (preview.status!==Image.Ready) return
                    check(page.follow&&preview.source.toString().endsWith("/next.png"),"follow failed to refresh")
                    if (captureDelay===0) {
                        page.lockTab=true
                        check(page.wall==="/tmp/qa/lock.png","lock picked SDDM background")
                        page.lockTab=false
                        field.clearSearch();page.revealSetting("Current desktop wallpaper")
                    }
                    // The search reveal overlay is temporary accent feedback,
                    // not the normal selected button rendering.
                    if (++captureDelay<7) return
                    capturePending=true
                    check(settings.grabToImage(result=>{check(result.saveToFile("/tmp/qa/current-wallpaper.png"),"capture failed");capturePending=false;stage++}),"capture request failed")
                } else if (stage===4) {
                    const page=settings.activePageLoader.item
                    const button=find(page,i=>i.objectName==="sddmCurrentWallpaper")
                    const def=find(page,i=>i.objectName==="sddmDefaultWallpaper")
                    def.clicked()
                    check(!page.follow&&!button.selected&&def.selected&&!page.useWall,"default didn't reset selection")
                    page.useWall=true;page.wallPath="/tmp/qa/lock.png"
                    check(page.wall==="/tmp/qa/lock.png","custom selection unavailable")
                    button.clicked()
                    check(page.follow&&!page.useWall&&page.wallPath==="","previous custom selection persisted in follow draft")
                    Config.options.background.wallpaperPath=""
                    stage++
                } else if (stage===5) {
                    const page=settings.activePageLoader.item
                    if (page.desktop) return
                    const button=find(page,i=>i.objectName==="sddmCurrentWallpaper")
                    const apply=find(page,i=>i.mainText==="Apply")
                    check(button.visible&&!button.enabled&&!apply.enabled&&page.wall!=="","empty wallpaper has invalid draft")
                    page.run("apply")
                    check(!page.externalJobActive,"missing wallpaper started privileged apply")
                    console.log("QA_PASS_SDDM_CURRENT 6 stages");Qt.quit()
                }
            } catch(e) { console.log("QA_FAIL_SDDM_CURRENT",stage,e.toString()); Qt.quit() }
        }
    }
}
