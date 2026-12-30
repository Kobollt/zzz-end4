pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "StickerGeometry.js" as Geometry

FocusScope {
    id: root
    required property string screenshotPath
    required property rect region
    property rect workingRegion: region
    property rect shownRegion: Qt.rect(0,0,0,0)
    property rect jobRegion: Qt.rect(0,0,0,0)
    property rect reshapeStart: Qt.rect(0,0,0,0)
    property point reshapePointer: Qt.point(0,0)
    property string reshapeMode: ""
    readonly property bool reshaping: reshapeMode.length>0
    required property real monitorScale
    required property string saveDir
    signal closeRequested()
    signal reselectRequested()
    property var marks: []
    property var redoMarks: []
    property var draft: null
    property string tool: "pen"
    property string markColor: "#ffab6a"
    property bool paletteOpen: false
    property int revision: 0
    property int markRevision: 0
    property int shownMarkRevision: -1
    property int jobMarkRevision: -1
    property int shownRevision: -1
    readonly property int pixelWidth: physical.w
    readonly property int pixelHeight: physical.h
    readonly property var physical: Geometry.physicalSize({x:workingRegion.x,y:workingRegion.y,w:workingRegion.width,h:workingRegion.height},Math.max(1,width),Math.max(1,height),fullSource.sourceSize.width||Math.round(width*monitorScale),fullSource.sourceSize.height||Math.round(height*monitorScale))
    property string previewPath: ""
    property string pendingAction: ""
    property string jobMode: ""
    property var jobSnapshot: []
    property int jobRevision: -1
    property bool closing: false
    property string status: ""
    property real glitch: 0
    property point textPosition: Qt.point(0,0)
    readonly property string sourceUrl: "file://"+screenshotPath
    property string sessionPath: ""
    readonly property string renderer: Directories.scriptPath+"/capture/sticker-export.py"
    readonly property bool exporting: pendingAction.length>0 || (renderProc.running&&jobMode!=="preview")
    // One shared Sticker palette and geometry across the Native and QML editors.
    readonly property color stickerBg: Qt.rgba(.095,.11,.125,.98)
    readonly property color stickerEdge: "#667371"
    readonly property color stickerCream: "#f2f0e8"
    readonly property color stickerMint: "#a8e8ad"
    readonly property color stickerHover: "#384740"
    readonly property color stickerOnMint: "#1a2921"
    readonly property bool drawing: draft !== null
    readonly property bool russian: Translation.languageCode === "ru_RU"
    readonly property var layout: Geometry.layout(width,height,{x:workingRegion.x,y:workingRegion.y,w:workingRegion.width,h:workingRegion.height},russian?250:232,40,44,129,24)
    component StickerIcon: IconToolbarButton {
        id:stickerIcon
        buttonRadius: Math.min(width,height)/2
        colBackground: "transparent"
        colBackgroundHover: root.stickerHover
        colBackgroundToggled: root.stickerMint
        colBackgroundToggledHover: root.stickerMint
        colRipple: root.stickerEdge
        colRippleToggled: root.stickerOnMint
        colText: toggled?root.stickerOnMint:root.stickerCream
        contentItem: MaterialSymbol {anchors.centerIn:parent;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;iconSize:Math.max(8,Math.min(22,Math.min(stickerIcon.width,stickerIcon.height)-6));text:stickerIcon.text;color:stickerIcon.colText;animateChange:true}
        rippleEnabled: false
    }
    component StickerAction: IconAndTextToolbarButton {
        buttonRadius: Math.min(width,height)/2
        colBackground: "transparent"
        colBackgroundHover: root.stickerHover
        colBackgroundToggled: root.stickerMint
        colBackgroundToggledHover: root.stickerMint
        colRipple: root.stickerEdge
        colRippleToggled: root.stickerOnMint
        colText: toggled?root.stickerOnMint:root.stickerCream
        rippleEnabled: false
    }
    readonly property var tools: [
        {key:"pen",icon:"edit",label:Translation.tr("Pen")},
        {key:"arrow",icon:"arrow_outward",label:Translation.tr("Arrow")},
        {key:"rect",icon:"activity_zone",label:Translation.tr("Rect")},
        {key:"circle",icon:"circle",label:Translation.tr("Circle")},
        {key:"text",icon:"title",label:Translation.tr("Text")},
        {key:"blur",icon:"blur_on",label:Translation.tr("Blur")},
        {key:"undo",icon:"undo",label:Translation.tr("Undo")},
        {key:"redo",icon:"redo",label:Translation.tr("Redo")}
    ]
    focus: true

    // Marks use absolute normalized output coordinates (not crop-relative).
    function normalized(x,y) {return [Math.round(Geometry.clamp((viewport.x+Geometry.clamp(x,0,viewport.width))/Math.max(1,width),0,1)*1000000)/1000000,Math.round(Geometry.clamp((viewport.y+Geometry.clamp(y,0,viewport.height))/Math.max(1,height),0,1)*1000000)/1000000]}
    function sameRect(a,b){return a.x===b.x&&a.y===b.y&&a.width===b.width&&a.height===b.height}
    function beginReshape(mode,point){if(exporting||closing||drawing)return; if(textField.visible)commitText();paletteOpen=false;reshapeStart=workingRegion;reshapePointer=point;reshapeMode=mode;forceActiveFocus();annotation.requestPaint()}
    function updateReshape(point){if(!reshaping)return;const v=Geometry.reshape({x:reshapeStart.x,y:reshapeStart.y,w:reshapeStart.width,h:reshapeStart.height},reshapeMode,point.x-reshapePointer.x,point.y-reshapePointer.y,width,height);workingRegion=Qt.rect(v.x,v.y,v.w,v.h)}
    function finishReshape(cancel){if(!reshaping)return;if(cancel)workingRegion=reshapeStart;const changed=!sameRect(reshapeStart,workingRegion);reshapeMode="";if(changed)revision++;annotation.requestPaint();runNext()}
    onWorkingRegionChanged:{frameCanvas?.requestPaint();annotation?.requestPaint()}

    function totalPoints() {return marks.reduce((n,m)=>n+m.points.length,0)}
    function totalText() {return marks.reduce((n,m)=>n+(m.text?m.text.length:0),0)}
    function addMark(mark) {
        if (exporting || closing || marks.length>=128 || totalPoints()+mark.points.length>4096 || totalText()+(mark.text?mark.text.length:0)>4096) return false
        marks=marks.concat([mark]);redoMarks=[];markRevision++;revision++;annotation.requestPaint();runNext();return true
    }
    function undo() {if(exporting||closing||reshaping||!marks.length)return;redoMarks=redoMarks.concat([marks[marks.length-1]]);marks=marks.slice(0,-1);markRevision++;revision++;annotation.requestPaint();runNext()}
    function redo() {if(exporting||closing||reshaping||!redoMarks.length)return;marks=marks.concat([redoMarks[redoMarks.length-1]]);redoMarks=redoMarks.slice(0,-1);markRevision++;revision++;annotation.requestPaint();runNext()}
    function setTool(key) {if(key==="undo")undo();else if(key==="redo")redo();else {tool=key;paletteOpen=false;forceActiveFocus()}}
    function exportAction(mode) {
        if(exporting||closing||drawing||reshaping||(mode!=="copy"&&mode!=="save"))return
        if(textField.visible)commitText()
        pendingAction=mode;runNext()
    }
    function runNext() {
        if(renderProc.running||closing||reshaping)return
        const mode=pendingAction!==""?pendingAction:(shownRevision!==revision?"preview":"")
        if(!mode)return
        jobMode=mode;jobRevision=revision;jobSnapshot=marks;jobRegion=workingRegion;jobMarkRevision=markRevision
        const command=["python3",renderer,"--mode",mode,"--source",screenshotPath,"--session",sessionPath,
                       "--logical",JSON.stringify([width,height]),"--crop",JSON.stringify([jobRegion.x,jobRegion.y,jobRegion.width,jobRegion.height]),"--marks",JSON.stringify(jobSnapshot),"--marks-space","screen","--revision",String(jobRevision)]
        if(mode==="save")command.push("--save-dir",saveDir)
        renderProc.command=command;renderProc.running=true
    }
    function showStatus(text) {status=text;statusTimer.restart()}
    function finishClose(reselect) {
        if(renderProc.running){closing=true;closeAgain=!!reselect;return}
        if(reselect)reselectRequested();else closeRequested()
    }
    property bool closeAgain: false
    function beginText(x,y) {
        textPosition=Qt.point(x,y);textField.text="";textField.visible=true;textField.forceActiveFocus()
    }
    function commitText() {
        if(!textField.visible)return
        const value=textField.text;textField.visible=false;textField.focus=false;forceActiveFocus();Qt.callLater(()=>root.forceActiveFocus())
        if(value.trim().length)addMark({kind:"text",color:markColor,points:[normalized(textPosition.x,textPosition.y)],text:value.slice(0,512)})
    }
    function cancelText() {textField.visible=false;textField.focus=false;forceActiveFocus();Qt.callLater(()=>root.forceActiveFocus())}
    function beginGlitch() {glitchAnimation.restart()}
    onGlitchChanged: frameCanvas.requestPaint()
    Component.onCompleted: {sessionPath=Quickshell.env("XDG_RUNTIME_DIR")+"/zzz-sticker-"+Date.now()+"-"+Math.floor(Math.random()*1000000000);frameCanvas.loadImage(sourceUrl);runNext();beginGlitch();forceActiveFocus()}
    Component.onDestruction: {if(sessionPath.length)Quickshell.execDetached(["python3",renderer,"--mode","cleanup","--session",sessionPath])}
    onWidthChanged: {frameCanvas.requestPaint();annotation.requestPaint()}
    onHeightChanged: {frameCanvas.requestPaint();annotation.requestPaint()}
    Keys.onPressed: event => {
        if(event.key===Qt.Key_Escape){if(reshaping)finishReshape(true);else finishClose(false);event.accepted=true}
        else if((event.modifiers&(Qt.ControlModifier|Qt.MetaModifier))&&event.key===Qt.Key_C){exportAction("copy");event.accepted=true}
        else if((event.modifiers&(Qt.ControlModifier|Qt.MetaModifier))&&event.key===Qt.Key_S){exportAction("save");event.accepted=true}
        else if((event.modifiers&(Qt.ControlModifier|Qt.MetaModifier))&&event.key===Qt.Key_Z){if(event.modifiers&Qt.ShiftModifier)redo();else undo();event.accepted=true}
        else if(event.key===Qt.Key_R&&!(event.modifiers&(Qt.ControlModifier|Qt.MetaModifier))){finishClose(true);event.accepted=true}
    }
    NumberAnimation {id:glitchAnimation;target:root;property:"glitch";from:1;to:0;duration:145;easing.type:Easing.OutQuad}
    Timer {id:statusTimer;interval:1800;onTriggered:root.status=""}
    Process {
        id:renderProc
        stdout: StdioCollector {id:resultCollector}
        onExited: (exitCode,exitStatus) => {
            let result={ok:false}
            try{result=JSON.parse(resultCollector.text)}catch(e){}
            if(exitCode===0&&result.ok){
                if(root.jobMode==="preview"){
                    root.previewPath=result.preview;root.shownRevision=root.jobRevision;root.shownMarkRevision=root.jobMarkRevision;root.shownRegion=root.jobRegion;annotation.requestPaint()
                }else if(root.jobMode==="copy"){root.showStatus(Translation.tr("Screenshot copied"));root.beginGlitch()}
                else root.showStatus(Translation.tr("Saved locally"))
            }else{
                root.showStatus(root.jobMode==="preview"?Translation.tr("Preview unavailable"):Translation.tr("Screenshot export failed"))
                // A failed preview must not loop forever; another mark retries.
                if(root.jobMode==="preview")root.shownRevision=root.jobRevision
            }
            if(root.jobMode!=="preview")root.pendingAction=""
            root.jobMode=""
            if(root.closing){if(root.closeAgain)root.reselectRequested();else root.closeRequested()}
            else Qt.callLater(root.runNext)
        }
    }

    // Frozen source and dim outside; the cropped viewport is redrawn from
    // that exact same screenshot, not a second capture of the editor UI.
    Image {id:fullSource;anchors.fill:parent;source:root.sourceUrl;fillMode:Image.Stretch;cache:false;asynchronous:false}
    Rectangle {anchors.fill:parent;color:"#99000000"}
    Item {
        id:viewport
        objectName:"stickerViewport"
        x:root.workingRegion.x;y:root.workingRegion.y;width:root.workingRegion.width;height:root.workingRegion.height;clip:true
        Image {x:-root.workingRegion.x;y:-root.workingRegion.y;width:root.width;height:root.height;source:root.sourceUrl;fillMode:Image.Stretch;cache:false;asynchronous:false}
        // Preserve the previously rendered pixels at their fixed screen location
        // while moving/resizing; newly exposed marks are drawn in the uncovered
        // area until the exact local renderer returns on release.
        Image {id:preview;x:root.shownRegion.x-viewport.x;y:root.shownRegion.y-viewport.y;width:root.shownRegion.width;height:root.shownRegion.height;source:root.previewPath.length?"file://"+root.previewPath:"";fillMode:Image.Stretch;cache:false;asynchronous:false;visible:status===Image.Ready&&root.shownMarkRevision===root.markRevision;onVisibleChanged:annotation?.requestPaint()}
        Canvas {
            id:annotation;anchors.fill:parent;antialiasing:true
            function drawMark(ctx,m) {
                const pts=m.points.map(p=>[p[0]*root.width-viewport.x,p[1]*root.height-viewport.y]);if(!pts.length)return
                const a=pts[0],b=pts[pts.length-1],x=Math.min(a[0],b[0]),y=Math.min(a[1],b[1]),w=Math.abs(a[0]-b[0]),h=Math.abs(a[1]-b[1])
                ctx.strokeStyle=m.color;ctx.fillStyle=m.color;ctx.lineWidth=3;ctx.lineCap="round";ctx.lineJoin="round";ctx.beginPath()
                if(m.kind==="pen"){ctx.moveTo(a[0],a[1]);for(let p of pts.slice(1))ctx.lineTo(p[0],p[1]);ctx.stroke();if(pts.length===1){ctx.beginPath();ctx.arc(a[0],a[1],1.5,0,Math.PI*2);ctx.fill()}}
                else if(m.kind==="arrow"){ctx.moveTo(a[0],a[1]);ctx.lineTo(b[0],b[1]);let angle=Math.atan2(b[1]-a[1],b[0]-a[0]);ctx.moveTo(b[0]-12*Math.cos(angle-.55),b[1]-12*Math.sin(angle-.55));ctx.lineTo(b[0],b[1]);ctx.lineTo(b[0]-12*Math.cos(angle+.55),b[1]-12*Math.sin(angle+.55));ctx.stroke()}
                else if(m.kind==="rect"){ctx.strokeRect(x,y,w,h)}
                else if(m.kind==="circle"&&w>0&&h>0){ctx.ellipse(x,y,w,h);ctx.stroke()}
                else if(m.kind==="blur"){ctx.fillStyle="#3355ccaa";ctx.fillRect(x,y,w,h);ctx.strokeStyle="#aaddbb";ctx.strokeRect(x,y,w,h)}
                else if(m.kind==="text"){ctx.font="18px Inter";ctx.textBaseline="top";ctx.fillText(m.text,a[0],a[1])}
            }
            onPaint:{
                const ctx=getContext("2d");ctx.reset();ctx.clearRect(0,0,width,height);
                if(root.marks.length){
                    ctx.save();
                    if(preview.visible){
                        const l=Geometry.clamp(preview.x,0,width),r=Geometry.clamp(preview.x+preview.width,0,width),t=Geometry.clamp(preview.y,0,height),b=Geometry.clamp(preview.y+preview.height,0,height);
                        ctx.beginPath();ctx.rect(0,0,width,t);ctx.rect(0,t,l,b-t);ctx.rect(r,t,width-r,b-t);ctx.rect(0,b,width,height-b);ctx.clip();
                    }
                    for(let m of root.marks)drawMark(ctx,m);
                    ctx.restore();
                }
                if(root.draft)drawMark(ctx,root.draft)
            }
        }
        MouseArea {
            id:drawArea;anchors.fill:parent;acceptedButtons:Qt.LeftButton;cursorShape:Qt.CrossCursor;enabled:!root.exporting&&!root.closing&&!root.reshaping
            onPressed:m=>{root.paletteOpen=false;if(root.tool==="text"){root.beginText(m.x,m.y);return}root.forceActiveFocus();root.draft={kind:root.tool,color:root.markColor,points:[root.normalized(m.x,m.y)]};annotation.requestPaint()}
            onPositionChanged:m=>{if(!pressed||!root.draft)return;let p=root.normalized(m.x,m.y),pts=root.draft.points;if(root.tool==="pen"){if(pts.length<Math.min(1024,4096-root.totalPoints()))pts=pts.concat([p])}else pts=[pts[0],p];root.draft={kind:root.tool,color:root.markColor,points:pts};annotation.requestPaint()}
            onReleased:m=>{if(!root.draft)return;const d=root.draft;root.draft=null;if(d.kind==="pen"||d.points.length>1)root.addMark(d);annotation.requestPaint()}
            onCanceled:{root.draft=null;annotation.requestPaint()}
        }
        TextField {
            id:textField;visible:false;z:3
            x:Geometry.clamp(root.textPosition.x,0,Math.max(0,viewport.width-width));y:Geometry.clamp(root.textPosition.y,0,Math.max(0,viewport.height-height))
            width:Math.min(240,viewport.width);height:34;maximumLength:512
            color:root.markColor;font.pixelSize:18;placeholderText:Translation.tr("Type text · Enter")
            background:Rectangle{radius:8;color:"#df202529";border.color:root.markColor}
            onAccepted:root.commitText();Keys.onEscapePressed:{root.cancelText()}
            Keys.onPressed:event=>{if((event.modifiers&(Qt.ControlModifier|Qt.MetaModifier))&&(event.key===Qt.Key_C||event.key===Qt.Key_S)){root.commitText();root.exportAction(event.key===Qt.Key_C?"copy":"save");event.accepted=true}}
        }
    }
    // Sticker corners + a single 145ms CRT displacement, clipped strictly
    // outside the actual selected image. This canvas is never exported.
    Canvas {
        id:frameCanvas;anchors.fill:parent;z:2;antialiasing:true
        onImageLoaded:requestPaint()
        onPaint:{
            const ctx=getContext("2d"),v=root.workingRegion;ctx.reset();ctx.clearRect(0,0,width,height)
            if(root.glitch>0&&isImageLoaded(root.sourceUrl)){
                const outside=[[0,0,width,v.y],[0,v.y,v.x,v.height],[v.x+v.width,v.y,width-v.x-v.width,v.height],[0,v.y+v.height,width,height-v.y-v.height]]
                for(let r of outside){if(r[2]<=0||r[3]<=0)continue;ctx.save();ctx.beginPath();ctx.rect(r[0],r[1],r[2],r[3]);ctx.clip();ctx.globalAlpha=.18*root.glitch
                    for(let i=0;i<3;i++){let y=Geometry.clamp(v.y-12+i*Math.max(6,v.height/2),1,height-4);ctx.save();ctx.beginPath();ctx.rect(Math.max(0,v.x-20),y,Math.min(width-Math.max(0,v.x-20),v.width+40),3);ctx.clip();ctx.drawImage(root.sourceUrl,i%2?7:-6,0,width,height);ctx.restore()}
                    ctx.restore()
                }
            }
            ctx.strokeStyle="#bacfc4";ctx.lineWidth=1;ctx.beginPath();ctx.roundedRect(v.x+.5,v.y+.5,Math.max(0,v.width-1),Math.max(0,v.height-1),3,3);ctx.stroke()
            const scale=Math.min(1,v.width/58,v.height/58)
            for(let c of [[v.x,v.y,1,1],[v.x+v.width,v.y,-1,1],[v.x+v.width,v.y+v.height,-1,-1],[v.x,v.y+v.height,1,-1]]){
                function poly(points,color){
                    const pp=points.map(p=>[c[0]+c[2]*p[0]*scale,c[1]+c[3]*p[1]*scale]);ctx.beginPath()
                    for(let i=0;i<pp.length;i++){let p=pp[i],a=pp[(i+pp.length-1)%pp.length],b=pp[(i+1)%pp.length];let d1=Math.hypot(a[0]-p[0],a[1]-p[1]),d2=Math.hypot(b[0]-p[0],b[1]-p[1]);let rr=Math.min(1.8*scale,d1/3,d2/3);let u=[p[0]+(a[0]-p[0])*rr/Math.max(.001,d1),p[1]+(a[1]-p[1])*rr/Math.max(.001,d1)],v=[p[0]+(b[0]-p[0])*rr/Math.max(.001,d2),p[1]+(b[1]-p[1])*rr/Math.max(.001,d2)];if(i===0)ctx.moveTo(u[0],u[1]);else ctx.lineTo(u[0],u[1]);ctx.quadraticCurveTo(p[0],p[1],v[0],v[1])}ctx.closePath();ctx.fillStyle=color;ctx.fill()
                }
                poly([[-3,-3],[27,-3],[21,5],[5,5],[5,21],[-3,27]],"#f2f0e8")
            }
        }
    }
    // A real pointer grab on the border never starts an annotation.
    // Mid-edge and corner handles resize; the remaining border moves.
    Repeater {
        // Static identities keep the grabbed MouseArea alive as its own
        // position changes with the region.
        model:["move-n","move-s","move-w","move-e","nw","n","ne","w","e","sw","s","se"]
        delegate: MouseArea {
            required property string modelData
            readonly property bool moveHandle:modelData.startsWith("move-")
            readonly property string edge:modelData.slice(-1)
            readonly property var hit:{
                const v=root.workingRegion,x=v.x,y=v.y,w=v.width,h=v.height,pad=6;
                const side=Math.max(8,Math.min(14,w/3,h/3));
                if(moveHandle){
                    if(edge==="n"||edge==="s")return {x:x-pad,y:(edge==="n"?y:y+h)-pad,w:w+pad*2,h:pad*2};
                    return {x:(edge==="w"?x:x+w)-pad,y:y-pad,w:pad*2,h:h+pad*2};
                }
                const cx=modelData.includes("w")?x:modelData.includes("e")?x+w:x+w/2;
                const cy=modelData.includes("n")?y:modelData.includes("s")?y+h:y+h/2;
                return {x:cx-side/2,y:cy-side/2,w:side,h:side};
            }
            z:moveHandle?3:3.1
            x:hit.x;y:hit.y;width:hit.w;height:hit.h
            acceptedButtons:Qt.LeftButton;hoverEnabled:true
            cursorShape:moveHandle?Qt.SizeAllCursor:modelData==="n"||modelData==="s"?Qt.SizeVerCursor:modelData==="w"||modelData==="e"?Qt.SizeHorCursor:modelData==="nw"||modelData==="se"?Qt.SizeFDiagCursor:Qt.SizeBDiagCursor
            enabled:!root.exporting&&!root.closing&&!root.drawing
            onPressed:m=>root.beginReshape(moveHandle?"move":modelData,mapToItem(root,m.x,m.y))
            onPositionChanged:m=>{if(pressed)root.updateReshape(mapToItem(root,m.x,m.y))}
            onReleased:m=>root.finishReshape(false)
            onCanceled:root.finishReshape(true)
        }
    }
    Rectangle {
        id:pixelBadge;objectName:"stickerPixelBadge";z:4;x:root.layout.badge.x;y:root.layout.badge.y;width:root.layout.badge.w;height:root.layout.badge.h;radius:height/2;color:root.stickerBg;border.color:root.stickerEdge
        opacity:root.drawing?0:1;visible:opacity>0&&width>18
        Behavior on opacity {NumberAnimation{duration:120;easing.type:Easing.OutQuad}}
        StyledText {anchors.centerIn:parent;text:`${root.pixelWidth} × ${root.pixelHeight} px`;font.pixelSize:12;color:root.stickerCream}
    }
    Rectangle {
        id:rail;enabled:!root.reshaping;objectName:"stickerRail";z:5;x:root.layout.rail.x;y:root.layout.rail.y;width:root.layout.rail.w;height:root.layout.rail.h;radius:Math.min(width,height)/2;color:root.stickerBg;border.color:root.stickerEdge
        Grid {anchors.centerIn:parent;columns:root.layout.rail.horizontal?9:1;spacing:2
            Repeater {model:root.tools;delegate:Item {
                required property var modelData
                required property int index
                width:root.layout.rail.horizontal?root.layout.rail.cell-2:rail.width-6;height:root.layout.rail.horizontal?rail.height-6:root.layout.rail.cell-2
                StickerIcon {anchors.centerIn:parent;width:index===0?Math.min(parent.width,parent.height):parent.width;height:index===0?Math.min(parent.width,parent.height):parent.height;text:modelData.icon;toggled:root.tool===modelData.key;enabled:!root.exporting&&(modelData.key!=="undo"||root.marks.length>0)&&(modelData.key!=="redo"||root.redoMarks.length>0);opacity:1;colText:!enabled?"#777c7c":toggled?root.stickerOnMint:root.stickerCream;onClicked:root.setTool(modelData.key);StyledToolTip{text:modelData.label}}
            }}
            Item {width:root.layout.rail.horizontal?root.layout.rail.cell-2:rail.width-6;height:root.layout.rail.horizontal?rail.height-6:root.layout.rail.cell-2
                StickerIcon {anchors.centerIn:parent;width:Math.min(parent.width,parent.height);height:width;text:"";onClicked:root.paletteOpen=!root.paletteOpen;enabled:!root.exporting
                    Rectangle{anchors.centerIn:parent;width:Math.min(18,parent.width*.6,parent.height*.6);height:width;radius:width/2;color:root.markColor}
                    StyledToolTip{text:Translation.tr("Color")}
                }
            }
        }
    }
    Rectangle {
        id:palette;visible:root.paletteOpen;z:7;width:Math.min(204,root.width-8);height:36;radius:18;color:root.stickerBg;border.color:root.stickerEdge
        x:Geometry.clamp(rail.x-width-6,4,root.width-width-4);y:Geometry.clamp(rail.y+rail.height-height,4,root.height-height-4)
        Row {anchors.centerIn:parent;spacing:5;Repeater {model:["#ffab6a","#f46b7a","#f9df81","#83e3a9","#84baff","#ffffff"];delegate:Rectangle{required property string modelData;width:25;height:25;radius:13;color:modelData;border.color:root.markColor===modelData?root.stickerCream:"transparent";border.width:2;MouseArea{anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:{root.markColor=parent.modelData;root.paletteOpen=false;root.forceActiveFocus()}}}}}
    }
    Rectangle {
        id:actions;objectName:"stickerActions";z:6;x:root.layout.actions.x;y:root.layout.actions.y;width:root.layout.actions.w;height:root.layout.actions.h;radius:height/2;color:root.stickerBg;border.color:root.stickerEdge
        opacity:root.drawing||root.reshaping?0:1;visible:opacity>0
        // The faded row must not intercept annotation gestures, and must
        // stay non-interactive until its return animation has finished.
        enabled:!root.drawing&&!root.reshaping&&opacity>=.999
        Behavior on opacity {NumberAnimation{duration:120;easing.type:Easing.OutQuad}}
        readonly property real buttonW:width<138?(width-10)/3:(width-36)/2
        readonly property real copyW:buttonW+(root.russian&&width>=250?9:0)
        readonly property real saveW:buttonW-(root.russian&&width>=250?9:0)
        Row {anchors.centerIn:parent;spacing:1
            StickerAction {objectName:"stickerCopy";width:actions.copyW;height:actions.height-6;iconText:"content_copy";text:width>=(root.russian?116:85)?Translation.tr("Copy"):"";toggled:true;buttonColor:root.exporting?"transparent":root.stickerMint;opacity:root.exporting ? .4 : 1;enabled:!root.exporting;onClicked:root.exportAction("copy");StyledToolTip{text:Translation.tr("Copy")+" · Ctrl+C"}}
            StickerAction {objectName:"stickerSave";width:actions.saveW;height:actions.height-6;iconText:"save";text:width>=(root.russian?98:85)?Translation.tr("Save"):"";opacity:root.exporting ? .4 : 1;enabled:!root.exporting;onClicked:root.exportAction("save");StyledToolTip{text:Translation.tr("Save")+" · Ctrl+S"}}
            StickerIcon {width:actions.width<138?actions.buttonW:27;height:actions.height-6;text:"close";opacity:1;onClicked:root.finishClose(false);StyledToolTip{text:Translation.tr("Close")}}
        }
    }
    Rectangle {z:9;visible:root.status.length>0;radius:12;width:Math.min(root.width-8,statusText.implicitWidth+20);height:27;x:Geometry.clamp(actions.x+actions.width/2-width/2,4,root.width-width-4);y:Geometry.clamp(actions.y-height-5,4,root.height-height-4);color:root.stickerBg;border.color:root.stickerEdge;StyledText{id:statusText;anchors.centerIn:parent;text:root.status;color:root.stickerMint;font.pixelSize:12}}
}
