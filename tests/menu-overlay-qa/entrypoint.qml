import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.bar as Bar
import qs.modules.ii.dock as Dock
import qs.modules.ii.launchpad as Apps
import qs.modules.ii.wallpaperSelector as Walls
ShellRoot {
    Bar.Bar {}
    Dock.Dock {}
    Apps.Launchpad {}
    Walls.WallpaperSelector { id: walls }
    Timer {
        id: qa; interval:100;repeat:true;running:true
        property int stage:-1;property double since:Date.now();property int ticks:0
        function next(){stage++;since=Date.now()}
        function check(x,msg){if(!x)throw new Error(msg)}
        onTriggered: {
            if(++ticks>300){console.log("QA_FAIL_MENU_TIMEOUT",stage);Qt.quit();return}
            if(!Config.ready||!Quickshell.screens.length)return
            try {
                const screen=Quickshell.screens[0]; const elapsed=Date.now()-since
                if(stage===-1 && elapsed>1200) {
                    Config.options.bar.cornerStyle=4
                    Config.options.bar.autoHide.enable=false
                    Config.options.bar.vertical=false
                    Config.options.dock.enable=true
                    GlobalStates.barOpen=true
                    Config.options.background.wallpaperPath=Quickshell.env("HOME")+"/Pictures/Wallpapers/fixture-00.png"
                    GlobalStates.wallpaperSelectorOpen=true;next()
                }else if(stage===0 && walls.contentReady && walls.progress>.99) {
                    check(GlobalStates.barOverlayCovered(screen),"wallpaper did not cover bar phase")
                    check(GlobalStates.wallpaperOverlayScreen?.name===screen.name,"wallpaper screen registration")
                    console.log("QA_WALLPAPER_COLD_MS",elapsed,"raster",screen.width,screen.height)
                    next()
                }else if(stage===1 && elapsed>1200) {
                    check(Wallpapers.folderModel.count>=10,"default folder not populated")
                    GlobalStates.wallpaperSelectorOpen=false
                    check(GlobalStates.wallpaperPresented,"dock unmounted before wallpaper exit")
                    next()
                }else if(stage===2 && !walls.presented && elapsed>450) {
                    check(!GlobalStates.wallpaperPresented&&!GlobalStates.barOverlayMounted(screen),"wallpaper close retained frame")
                    GlobalStates.launchpadStorage=false;GlobalStates.launchpadScreen=screen;GlobalStates.launchpadOpen=true;next()
                }else if(stage===3 && elapsed>2000) {
                    check(GlobalStates.barOverlayCovered(screen),"More did not cover frame")
                    GlobalStates.launchpadOpen=false;GlobalStates.launchpadScreen=null
                    check(GlobalStates.launchpadPresented,"More restored dock early")
                    next()
                }else if(stage===4 && elapsed>800) {
                    check(!GlobalStates.launchpadPresented&&!GlobalStates.barOverlayMounted(screen),"More close retained frame")
                    console.log("QA_PASS_MENU_OVERLAYS",WM.compositor,screen.name);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_MENU",stage,e.message);Qt.quit()}
        }
    }
}
