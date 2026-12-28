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
    Side.SidebarRight { id: sidebar }
    Options.Settings { id: settings }
    Walls.WallpaperSelector { id: wallpapers }
    Overview.Overview { id: overview }

    Timer {
        id: qa
        interval: 180
        repeat: true; running: true
        property int stage: -1
        property int ticks: 0
        property double started: 0
        function check(value,msg){if(!value)throw new Error(msg)}
        function next(){stage++;started=Date.now()}
        onTriggered: {
            if(++ticks>100){console.log("QA_FAIL_ACTUAL_PANEL_TIMEOUT",stage);Qt.quit();return}
            if(!Config.ready)return
            try {
                const elapsed=Date.now()-started
                if(stage===-1){
                    if(ticks<7)return
                    check(sidebar.animatedEntrance,"must exercise Niri sidebar")
                    Config.options.sidebar.keepRightSidebarLoaded=false
                    Config.options.overview.enable=false
                    Config.options.background.wallpaperPath="/tmp/qa/home/Pictures/Wallpapers/fixture-00.png"
                    Cliphist.entries=Array.from({length:1200},(_,i)=>(i+1)+"\tSynthetic clipboard entry "+i+" alpha")
                    Cliphist.favorites=[{id:"fixture",type:"text",preview:"Synthetic favorite",text:"Synthetic favorite"}]
                    GlobalStates.sidebarRightOpen=true;next()
                }else if(stage===0 && elapsed>700){
                    check(sidebar.presented && sidebar.contentReady,"sidebar did not asynchronously open")
                    GlobalStates.sidebarRightOpen=false;next()
                }else if(stage===1 && elapsed>=180){
                    check(sidebar.transitionMounted,"sidebar exit was truncated before 250ms")
                    GlobalStates.sidebarRightOpen=true;next()
                }else if(stage===2 && elapsed>500){
                    check(sidebar.presented,"sidebar reversal")
                    GlobalStates.sidebarRightOpen=false;next()
                }else if(stage===3 && elapsed>500){
                    check(!sidebar.presented && !sidebar.transitionMounted,"sidebar did not close")
                    GlobalStates.settingsOpen=true;next()
                }else if(stage===4 && elapsed>1500){
                    check(GlobalStates.settingsOverlayMotion?.progress>.99 && GlobalStates.settingsOverlayPresented,"Options not settled")
                    GlobalStates.settingsOpen=false;next()
                }else if(stage===5 && elapsed>900){
                    check(!GlobalStates.settingsOverlayPresented,"Options did not close")
                    GlobalStates.wallpaperSelectorOpen=true;next()
                }else if(stage===6 && elapsed>1700){
                    check(wallpapers.contentReady && wallpapers.progress>.99,"Wallpapers async loader not settled")
                    GlobalStates.wallpaperSelectorOpen=false;next()
                }else if(stage===7 && elapsed>750){
                    check(!wallpapers.presented,"Wallpapers did not unload")
                    overview.toggleClipboard();next()
                }else if(stage===8 && elapsed>800){
                    check(GlobalStates.overviewOpen && LauncherSearch.results.length===1200 && overview.resultCount===1200,"clipboard full history not accessible")
                    check(overview.favoritesLoaded && overview.hasClipboardFavorites,"favorite panel not loaded")
                    const entry=LauncherSearch.clipboardRecord(LauncherSearch.results[0],0)
                    check(entry.actions.length===3 && entry.actions[0].isFavoriteToggle && entry.name==="Synthetic clipboard entry 0 alpha","clipboard actions lost")
                    overview.toggleClipboard();next()
                }else if(stage===9 && elapsed>450){
                    check(!GlobalStates.overviewOpen && !LauncherSearch.query && overview.resultCount===0 && !overview.favoritesLoaded,"closed clipboard retained rows")
                    overview.toggleClipboard();next()
                }else if(stage===10 && elapsed>800){
                    check(overview.resultCount===1200 && overview.hasClipboardFavorites,"clipboard reopen")
                    GlobalStates.overviewOpen=false
                    console.log("QA_PASS_ACTUAL_PANEL_ENTRYPOINT",11);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_ACTUAL_PANEL",stage,e.message);Qt.quit()}
        }
    }
}
