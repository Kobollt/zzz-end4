import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview

ShellRoot {
    Overview.Cheatsheet { id: sheet }
    Process { id: ipc }
    Timer {
        interval: 30; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        function check(condition,message){if(!condition)throw new Error(message)}
        function find(item,name){
            if(!item)return null
            if(item.objectName===name)return item
            for(const child of item.children ?? []){const match=find(child,name);if(match)return match}
            return null
        }
        onTriggered: {
            if(++ticks>500){console.log("QA_FAIL_CHEATSHEET_EDITOR timeout",stage);Qt.quit();return}
            if(!Config.ready || !HyprlandKeybinds.loaded)return
            try{
                if(stage===0){
                    check(!sheet.isNiri && sheet.supportsEditing && sheet.rows.length===2,"Hyprland reader unavailable")
                    ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call","cheatsheet","toggle"]
                    ipc.running=true;stage=1
                }else if(stage===1 && sheet.progress>=.999 && !sheet.transitionRunning){
                    const card=find(sheet.surface.contentItem,"shortcuts-card")
                    const editor=find(sheet.surface.contentItem,"shortcuts-editor")
                    const binding=sheet.rows.find(b=>b.chord==="SUPER + F8")
                    check(!!card && !!editor.item && editor.active && !!binding,"editable controls missing")
                    card.beginEdit(binding)
                    check(editor.visible && editor.item.keyField.text==="SUPER + F8","editor did not initialize chord")
                    check(editor.item.titleField.text==="Synthetic custom" && editor.item.commandField.text==="true","editor lost name/action")
                    // Submit a real edit against the isolated temporary config;
                    // no user host files or compositor IPC are accessible.
                    editor.item.keyField.text="WIN + F9"
                    card.submit();stage=2
                }else if(stage===2 && sheet.rows.some(b=>b.chord==="SUPER + F9")){
                    check(!sheet.editing && !sheet.error,"editor reported an error")
                    check(sheet.rows.length===2,"editing duplicated or removed rows")
                    sheet.togglePanel();stage=3
                }else if(stage===3 && !sheet.mounted){
                    console.log("QA_PASS_CHEATSHEET_EDITOR");Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_CHEATSHEET_EDITOR",stage,e.message);Qt.quit()}
        }
    }
}
