import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets as Widgets

ShellRoot {
    FloatingWindow {
        visible:true;width:800;height:600
        ColumnLayout {
            width:600; x:20;y:20
            Widgets.MaterialShape {
                id: dynamicShape
                shape: Widgets.MaterialShape.Shape.Circle
                implicitSize: 64
                color: "#b9e7ae"
                onProgressChanged: if(progress>0&&progress<1)qa.dynamicFrames++
            }
            Widgets.LayoutSection {
                id:section;sectionTitle:"Synthetic layout";layout:["current"]
                availableWidgets:Array.from({length:18},(_,i)=>({id:"widget-"+i,name:"Widget "+i,icon:"star"}))
                onUpdate:list=>layout=list
            }
        }
        Timer {
            id:qa;interval:100;repeat:true;running:true
            property int stage:0;property int ticks:0;property double started:0
            property int dynamicFrames:0
            function check(v,m){if(!v)throw new Error(m)}
            function all(item,name,result=[]){if(item.objectName===name)result.push(item);for(const child of item.children??[])all(child,name,result);return result}
            function next(){stage++;started=Date.now()}
            onTriggered:{
                try {
                    check(++ticks<100,"timeout")
                    if(!Config.ready)return
                    const d=all(section,"barLayoutDropdown")[0], l=all(section,"barLayoutDropdownLoader")[0], add=all(section,"barLayoutAddWidget")[0]
                    check(d&&l&&add,"menu components missing")
                    const elapsed=Date.now()-started
                    if(stage===0){
                        check(!l.active&&!l.item&&d.implicitHeight===0,"closed dropdown already instantiated")
                        check(all(section,"barLayoutAvailableWidget").length===0,"closed buttons allocated")
                        dynamicFrames=0;dynamicShape.shape=Widgets.MaterialShape.Shape.Diamond
                        add.clicked(null);next()
                    }else if(stage===1&&elapsed>900){
                        check(dynamicShape.morph&&dynamicShape.progress===1&&dynamicFrames>0,"default animated shape morph broken")
                        const buttons=all(section,"barLayoutAvailableWidget")
                        check(l.active&&d.choicesReady&&d.implicitHeight>0&&buttons.length===18,"available widget list not loaded")
                        buttons.find(b=>b.modelData.id==="widget-3").clicked();next()
                    }else if(stage===2&&elapsed>850){
                        check(section.layout.includes("widget-3"),"widget click not persisted")
                        check(!d.dropdownOpen&&!l.active&&!l.item&&d.implicitHeight===0,"closed choices retained")
                        add.clicked(null);next()
                    }else if(stage===3&&elapsed>800){
                        check(l.active&&all(section,"barLayoutAvailableWidget").length===18,"reopen missing widgets")
                        add.clicked(null);next()
                    }else if(stage===4&&elapsed>850){
                        check(!l.active&&!l.item,"second close retained")
                        add.clicked(null);add.clicked(null);next()
                    }else if(stage===5&&elapsed>850){
                        check(!l.active&&!l.item&&section.layout.join(",")==="current,widget-3","rapid open-close stale loader or mutation")
                        console.log("QA_PASS_LAYOUT_MENU",18,0,"animated_shape_frames",dynamicFrames);Qt.quit()
                    }
                }catch(e){console.log("QA_FAIL_LAYOUT_MENU",stage,e.message);Qt.quit()}
            }
        }
    }
}
