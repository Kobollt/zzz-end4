import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.bar as Bar

ShellRoot {
    PanelWindow {
        id: panel
        visible: true
        anchors { top: true; left: true; right: true }
        implicitHeight: 48
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        Rectangle { anchors.fill: parent; color: "#182018" }
        Rectangle {
            x: 400; y: 0; width: 100; height: parent.height; color: "#505050"
            MouseArea { anchors.fill: parent; onClicked: qa.barClicks++ }
        }
        Bar.SysTray {
            id: tray
            anchors.left: parent.left; anchors.leftMargin: 100; anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth; height: parent.height
        }
    }
    Process { id: command; stderr: SplitParser {onRead: data => console.log("QA_CMD_ERROR",data)} }
    Timer {
        id: qa
        interval: 100; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property double started: 0
        property int barClicks: 0
        function process(args){command.command=args;command.running=true}
        function click(x,y,button){
            process(["/tmp/qa/pointer",String(x),String(y),String(button)])
        }
        function next(){stage++;started=Date.now()}
        function findStack(item){
            if(item && item.depth!==undefined && item.currentItem!==undefined)return item
            for(const child of item?.children??[]){const result=findStack(child);if(result)return result}
            return null
        }
        function pass(name,ok){console.log("QA_TRAY",name,ok?"PASS":"FAIL");if(!ok){Qt.quit();return false}return true}
        onTriggered: {
            if(++ticks>180){console.log("QA_FAIL_TRAY timeout",stage, SystemTray.items.values.length);Qt.quit();return}
            if(!Config.ready || !SystemTray.items.values.length)return
            const elapsed=Date.now()-started
            if(stage===0){
                console.log("QA_SNI_READY", SystemTray.items.values[0].hasMenu, tray.width, tray.height)
                click(Math.round(tray.x+tray.width/2),24,273);next()
            }else if(stage===1 && elapsed>700){
                if(!pass("opened",!!tray.activeMenu && tray.activeMenu.visible))return
                console.log("QA_MENU_SIZE",tray.activeMenu.width,tray.activeMenu.height)
                click(700,500,272);next()
            }else if(stage===2 && elapsed>600){
                if(!pass("outside-dismiss",!tray.activeMenu || !tray.activeMenu.visible))return
                click(700,500,272);next()
            }else if(stage===3 && elapsed>500){
                click(Math.round(tray.x+tray.width/2),24,273);next()
            }else if(stage===4 && elapsed>700){
                if(!pass("reopened",!!tray.activeMenu && tray.activeMenu.visible))return
                click(450,24,272);next()
            }else if(stage===5 && elapsed>600){
                console.log("QA_TRAY bar-click-count",barClicks)
                if(!pass("same-bar-dismiss",!tray.activeMenu || !tray.activeMenu.visible))return
                if(!pass("same-bar-action",barClicks===1))return
                click(Math.round(tray.x+tray.width/2),24,273);next()
            }else if(stage===6 && elapsed>1300){
                if(!pass("reopened-again",!!tray.activeMenu && tray.activeMenu.visible))return
                const stack=findStack(tray.activeMenu.contentItem)
                console.log("QA_STACK",stack?.depth)
                process(["grim","-o","HEADLESS-1","/tmp/qa/tray.png"]);next()
            }else if(stage===7 && elapsed>800){
                click(110,145,272);next()
            }else if(stage===8 && elapsed>600){
                const stack=findStack(tray.activeMenu?.contentItem)
                if(!pass("submenu-stays-open",!!tray.activeMenu && tray.activeMenu.visible && stack?.depth===2))return
                click(700,500,272);next()
            }else if(stage===9 && elapsed>600){
                if(!pass("submenu-outside-dismiss",!tray.activeMenu || !tray.activeMenu.visible))return
                if(!pass("pin-preserved",TrayService.isPinned(SystemTray.items.values[0].id)))return
                console.log("QA_PASS_TRAY_CLICKAWAY");Qt.quit()
            }
        }
    }
}
