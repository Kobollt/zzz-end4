import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets as Widgets
import qs.modules.ii.settings as Options

ShellRoot {
    FloatingWindow {
        id: window
        visible:true; width:850;height:600
        Rectangle { id: fakeBar; width:700;height:34;color:"#333433"; Text {text:"SYNTHETIC BAR";color:"#b9e7ae";anchors.centerIn:parent} }
        Widgets.ContentPage {
            id: page; x:0; y:50; width:780; height:500; forceWidth:true
            Rectangle { Layout.fillWidth:true; implicitHeight:650;color:"#232325" }
            Rectangle {
                Layout.fillWidth:true;implicitHeight:400;color:"#282829"
                Options.BarSettingsPreview { id:preview;anchors.fill:parent;viewport:page }
            }
            Rectangle { Layout.fillWidth:true;implicitHeight:850;color:"#232325" }
        }
        Timer {
            id: qa;interval:100;repeat:true;running:true
            property int stage:0;property int ticks:0;property double started:0;property var saved:null
            function check(x,m){if(!x)throw new Error(m)}
            function next(){stage++;started=Date.now()}
            onTriggered:{
                try {
                    check(++ticks<100,"timeout")
                    if(!Config.ready)return
                    const elapsed=Date.now()-started
                    if(stage===0){
                        Config.options.bar.vertical=false;GlobalStates.registerBar(fakeBar,{name:"QA",width:1920,height:1080},false);GlobalStates.settingsOpen=true;next()
                    }else if(stage===1&&elapsed>500){
                        const timer=preview.data.find(i=>i.interval===500&&i.running!==undefined)
                        check(timer&&!timer.running&&!preview.inViewport,"initial offscreen timer running")
                        page.contentY=610;next()
                    }else if(stage===2&&elapsed>1000){
                        const timer=preview.data.find(i=>i.interval===500&&i.running!==undefined)
                        check(timer.running&&preview.inViewport&&preview.snapshot,"visible bar capture missing")
                        saved=preview.snapshot;page.contentY=page.contentHeight-500;next()
                    }else if(stage===3&&elapsed>700){
                        const timer=preview.data.find(i=>i.interval===500&&i.running!==undefined)
                        console.log("QA_BAR_OFFSCREEN",timer.running,preview.inViewport,preview.snapshot===saved,page.contentY,page.contentHeight);check(!timer.running&&!preview.inViewport&&preview.snapshot===saved,"offscreen capture timer/retention")
                        fakeBar.color="#797e72";next()
                    }else if(stage===4&&elapsed>650){
                        check(preview.snapshot===saved,"offscreen capture occurred")
                        page.contentY=610;next()
                    }else if(stage===5&&elapsed>700){
                        check(preview.inViewport&&preview.snapshot&&preview.snapshot!==saved,"capture did not resume")
                        console.log("QA_PASS_BAR_PREVIEW",page.contentHeight);Qt.quit()
                    }
                }catch(e){console.log("QA_FAIL_BAR_PREVIEW",stage,e.message);Qt.quit()}
            }
        }
    }
}
