import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.settings as Options
import qs.modules.ii.launchpad as Apps
import qs.modules.ii.bar as Bar
import qs.modules.ii.sidebarRight as Side

ShellRoot {
    // Real live underlying pixels; Liquid is composited, not a screenshot.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "qa-material-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            color: "#193c41"
            Rectangle { anchors.centerIn: parent; width: parent.width * .72; height: parent.height * .64; rotation: -12; color: "#813f58" }
            Repeater {
                model: 15
                Rectangle {
                    required property int index
                    x: parent.width * (index + 1) / 16; y: parent.height * .15
                    width: 7; height: parent.height * .7
                    color: index % 2 ? "#c9ab7c" : "#6aabad"
                }
            }
        }
    }
    Bar.Bar {}
    Side.SidebarRight {}
    Apps.Launchpad {}
    Options.Settings {}

    Timer {
        id: qa
        interval: 100; repeat: true; running: true
        property int stage: -1
        property int themeIndex: 0
        property int ticks: 0
        property double since: Date.now()
        property var themes: ["frosted","zzz-native","liquid"]
        property var originalRaw: null
        function next(){stage++;since=Date.now()}
        function check(x,msg){if(!x)throw new Error(msg)}
        function find(item,name) {
            if (!item) return null
            if (item.objectName===name) return item
            for (const child of item.children ?? []) {
                const f=find(child,name);if(f)return f
            }
            return null
        }
        function capture(tag){console.log("QA_CAPTURE",tag);next()}
        function click(name) {
            const item=find(GlobalStates.currentPageInstance,name)
            check(item && item.visible,"missing actual control "+name)
            item.clicked()
        }
        function openSettings() { GlobalStates.settingsOpen=true }
        function openApps(storage) {
            GlobalStates.launchpadStorage=storage
            GlobalStates.launchpadScreen=Quickshell.screens[0]
            GlobalStates.launchpadOpen=true
        }
        function closeApps() { GlobalStates.launchpadOpen=false; GlobalStates.launchpadScreen=null }
        onTriggered: {
            if (++ticks>1200) {console.log("QA_FAIL_TIMEOUT",stage,themeIndex);Qt.quit();return}
            if (!Config.ready || !Quickshell.screens.length) return
            const elapsed=Date.now()-since
            try {
                if(stage===-1 && elapsed>1200) {
                    check(Appearance.surfaceStyle==="legacy","legacy default altered")
                    check(ZzzStyle.menuGlass.toString()==="#d70e1014" && ZzzStyle.windowRadius===24,"legacy visuals changed")
                    originalRaw=Appearance.m3colors.m3primary.toString()
                    Config.options.bar.cornerStyle=4
                    Config.options.bar.vertical=false
                    Config.options.background.wallpaperPath=Quickshell.env("HOME")+"/Pictures/Wallpapers/fixture-00.png"
                    GlobalStates.barOpen=true
                    openSettings();next()
                } else if(stage===0 && GlobalStates.settingsOverlayMotion?.progress>.99 && elapsed>500) {
                    check(find(GlobalStates.currentPageInstance,"surfaceStylePicker"),"real Quick preview absent")
                    click("surfaceStyle-"+themes[themeIndex]);next()
                } else if(stage===1 && elapsed>950) {
                    check(Appearance.surfaceStyle===themes[themeIndex],"real selection not applied")
                    check(Appearance.m3colors.m3primary.toString()===originalRaw,"Matugen raw role changed")
                    check(Config.options.appearance.palette.type==="scheme-tonal-spot","palette selection modified")
                    check(!Config.options.appearance.transparency.enable,"transparency setting overwritten")
                    check(!Config.options.appearance.wallpaperTheming.enableAppsAndShell,"wallpaper theme setting overwritten")
                    console.log("QA_STYLE",Appearance.surfaceStyle,"window",ZzzStyle.windowRadius,"menuAccent",ZzzStyle.accent,"background",Appearance.material.background)
                    capture(themes[themeIndex]+"-options")
                } else if(stage===2 && elapsed>1400) { GlobalStates.settingsOpen=false;next() }
                else if(stage===3 && elapsed>850) { openApps(false);next() }
                else if(stage===4 && elapsed>2000) { capture(themes[themeIndex]+"-more") }
                else if(stage===5 && elapsed>1400) { closeApps();next() }
                else if(stage===6 && elapsed>850) { openApps(true);next() }
                else if(stage===7 && elapsed>2000) { capture(themes[themeIndex]+"-storage") }
                else if(stage===8 && elapsed>1400) { closeApps();next() }
                else if(stage===9 && elapsed>850) { GlobalStates.sidebarRightOpen=true;next() }
                else if(stage===10 && elapsed>1700) { capture(themes[themeIndex]+"-sidebar") }
                else if(stage===11 && elapsed>1400) {
                    GlobalStates.sidebarRightOpen=false
                    themeIndex++
                    if(themeIndex<themes.length) { stage=0;since=Date.now();openSettings() }
                    else {next();openSettings()}
                } else if(stage===12 && GlobalStates.settingsOverlayMotion?.progress>.99 && elapsed>850) {
                    click("surfaceMode-light");next()
                } else if(stage===13 && elapsed>850) {
                    check(!Appearance.effectiveDark && Appearance.surfaceStyle==="liquid","Light with disabled Matugen not applied")
                    check(Appearance.material.paper.hslLightness<.25 && Appearance.material.background.hslLightness>.6,"light contrast roles incorrect")
                    check(Appearance.colors.colOnSecondaryContainer.hslLightness<.25
                        && Appearance.colors.colSecondaryContainer.hslLightness>.6,"shared floating secondary roles not themed")
                    check(Appearance.colors.colSurfaceContainer.toString()===Appearance.colors.colLayer2.toString(),"surface alias bypasses material")
                    capture("liquid-light")
                } else if(stage===14 && elapsed>1400) {
                    click("surfaceStyle-frosted");next()
                } else if(stage===15 && elapsed>850) {
                    check(!Appearance.effectiveDark && Appearance.surfaceStyle==="frosted","style changed mode")
                    capture("frosted-light")
                } else if(stage===16 && elapsed>1400) {
                    click("surfaceStyle-zzz-native");next()
                } else if(stage===17 && elapsed>850) {capture("zzz-native-light")}
                else if(stage===18 && elapsed>1400) {
                    // Simulate fresh Matugen values without invoking scripts.
                    Config.options.appearance.wallpaperTheming.enableAppsAndShell=true
                    Appearance.m3colors.m3primary="#9aca9d"
                    check(Appearance.material.accent.toString()!=="#9aca9d","ZZZ accent lost to Matugen")
                    click("surfaceStyle-frosted");next()
                } else if(stage===19 && elapsed>850) {
                    check(Appearance.material.accent.toString()==="#9aca9d","Frosted should retain enabled Matugen accent")
                    check(Appearance.m3colors.m3primary.toString()==="#9aca9d","raw Matugen role mutated")
                    const picker=find(GlobalStates.currentPageInstance,"surfaceStylePicker")
                    picker.choose("legacy")
                    check(Appearance.surfaceStyle==="legacy"&&ZzzStyle.menuGlass.toString()==="#d70e1014","restore legacy appearance did not work")
                    picker.choose("frosted");next()
                } else if(stage===20 && elapsed>400) {
                    check(Appearance.surfaceStyle==="frosted","selection after restore not applied")
                    console.log("QA_PASS_SURFACE_STYLES");Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_SURFACE_STYLES",stage,themeIndex,e.message);Qt.quit()}
        }
    }
}
