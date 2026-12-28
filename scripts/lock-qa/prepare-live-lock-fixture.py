"""Actual AccessFace / LockSurface media-binding, fake players and no session lock."""
from pathlib import Path
import sys,shutil
root=Path(__file__).resolve().parents[2];out=Path(sys.argv[1])
for name in ("AccessFace.qml","AccessStrings.js","GearMask.js","ClockPlate.qml","LockMediaCard.qml","MediaSelection.js"):
    shutil.copyfile(root/"modules/ii/lock"/name,out/name)
shutil.copyfile(root/"assets/icons/equipment.png",out/"equipment.png")
from prepare_player_fixture import prepare_player
prepare_player(root,out)
source=(root/"modules/ii/lock/LockSurface.qml").read_text()
a=source.index("    readonly property MprisPlayer lockMediaPlayer:")
b=source.index("\n\n    Image {",a)
bindings=source[a:b].replace("MprisPlayer lockMediaPlayer","var lockMediaPlayer").replace("MprisController.players","root.players").replace("Config.options.lock.showMpv","root.allowed").replace("Config.options.lock.showToolbars","root.toolbars").replace("Config.options.lock.showMedia","root.generalMedia")
a=source.index("    LockMediaCard {\n        id: mediaCard")
b=source.index("\n    Rectangle {",a);card=source[a:b]
head="""import QtQuick
import QtTest
import "MediaSelection.js" as MediaSelection
import "GearMask.js" as Gear
Rectangle {
    id: root
    width: 1280; height: 720; color: "#392f37"
    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position:0; color:"#111219" }; GradientStop { position:1; color:"#6d3530" } }
    property bool allowed: true
    property bool intro: false
    property bool toolbars: true
    property bool generalMedia: true
    property string languageCode: "en_US"
    property color accent: "#ff8457"
    readonly property real accessUnit: Math.min(width/1920,height/1080)
    property list<QtObject> players: [sync, firefox, proxy]
    property var activePlayer: proxy

    property var lyricSource: null
    property int focusCalls: 0
    function forceFieldFocus(){focusCalls++}
    property QtObject context: QtObject { property int resetCalls: 0; function resetClearTimer(){resetCalls++} }
    component Player: QtObject {
        property string dbusName: ""
        property string identity: ""
        property string desktopEntry: ""
        property string trackTitle: "Synthetic title — long title is elided without spilling into controls"
        property string trackArtist: "Synthetic artist"
        property bool isPlaying: false
        property bool canControl: true
        property bool canGoPrevious: true
        property bool canTogglePlaying: true
        property bool canGoNext: true
        property bool canSeek: true
        property bool lengthSupported: true
        property bool positionSupported: true
        property real length: 200
        property real position: 72
        property string trackArtUrl: Qt.resolvedUrl("media-preview-cover.svg").toString()
        signal trackChanged()

        property int toggles: 0
        property int previousCalls: 0
        property int nextCalls: 0
        function togglePlaying(){toggles++;isPlaying=!isPlaying}
        function previous(){previousCalls++}
        function next(){nextCalls++}
    }
    Player { id: sync; dbusName:"org.mpris.MediaPlayer2.SyncSound";identity:"SyncSound";desktopEntry:"com.syncsound.SyncSound" }
    Player { id: mpv; dbusName:"org.mpris.MediaPlayer2.mpv.instance104";identity:"mpv";desktopEntry:"mpv" }
    Player { id: otherSync; dbusName:"org.mpris.MediaPlayer2.SyncSound.instance104";identity:"SyncSound";desktopEntry:"com.syncsound.SyncSound" }
    Player { id: proxy; dbusName:"org.mpris.MediaPlayer2.playerctld";identity:"SyncSound";desktopEntry:"com.syncsound.SyncSound";isPlaying:true }
    Player { id: firefox; dbusName:"org.mpris.MediaPlayer2.firefox.instance_1_54";identity:"Mozilla firefox";desktopEntry:"firefox" }
    Player { id: decoy; dbusName:"org.mpris.MediaPlayer2.notSyncSound";identity:"NotSyncSound";desktopEntry:"not.SyncSound" }
    AccessFace {
        id: face; anchors.fill: parent; languageCode:root.languageCode; accent:root.accent
        reservePlayerSpace:mediaCard.visible; usePhoto:false; heading:""; username:"Demo"; spinTime:90
        currentTime:new Date(2026,11,26,17,0)
        equipmentPath: Qt.resolvedUrl("equipment.png")
    }
"""
# QML semicolon between two object declarations is not accepted.
head=head.replace('color:"#111219" }; GradientStop','color:"#111219" } GradientStop')
tail="""
    TestCase {
        name: "LiveLockPresentation"; when: windowShown
        function bridge(index){return findChild(face,"maskedBridge"+index)}
        function visiblePositions(){
            const p=[]
            for(let i=0;i<6;i++){
                const b=bridge(i);verify(b)
                const g=findChild(b,"maskedGlyph"+i);verify(g)
                verify(!g.layer.enabled)
                if(b.shown>0){verify(g.visible);p.push(b.shown)}
                else verify(!g.visible)
            }
            compare(p.length,new Set(p).size)
            return p.sort((a,b)=>a-b).join(",")
        }
        function snap(name){
            let done=false,ok=false
            root.grabToImage(result=>{ok=result.saveToFile(Qt.resolvedUrl(name+".png").toString().slice(7));done=true})
            tryVerify(()=>done,2000);verify(ok)
        }
        function test_gear_lead_and_reverse() {
            face.count=6;tryCompare(face,"presentedStep",6,500)
            tryCompare(face,"presentedLead",1,500)
            compare(visiblePositions(),"1,2,3,4,5,6")
            verify(bridge(1).level>.72&&bridge(1).level<.80)
            for(let i of [0,2,3,4,5])compare(bridge(i).level,1)
            snap("lead-six")
            // Smooth nonzero swap boundary, for both forward and reverse lead.
            for(let l of [0,.5,1]){
                const a=Gear.slotState(6.799,1,l),b=Gear.slotState(6.801,1,l)
                compare(a.position,1);compare(b.position,7)
                verify(a.opacity>.299&&b.opacity>.299&&Math.abs(a.opacity-b.opacity)<.01)
            }
            face.count=7;wait(20);verify(bridge(1).level>0)
            face.count=8;tryCompare(face,"presentedStep",8,500)
            compare(visiblePositions(),"3,4,5,6,7,8");snap("typed-eight")
            face.count=7;tryCompare(face,"presentedStep",7,500);tryCompare(face,"presentedLead",0,500)
            compare(visiblePositions(),"2,3,4,5,6,7")
            for(let i=0;i<6;i++)compare(bridge(i).level,1)
            face.count=6;tryCompare(face,"presentedStep",6,500)
            compare(visiblePositions(),"1,2,3,4,5,6")
            for(let i=0;i<6;i++)compare(bridge(i).level,1)
            snap("reversed-six")
            face.count=0;compare(face.presentedStep,0);compare(visiblePositions(),"")
            wait(180);compare(visiblePositions(),"");snap("cleared")
        }
        function test_repeated_fast_resets() {
            // No password strings: synthetic counts only. Pause at a live
            // intermediate frame; interrupt on both directions; bulk clear.
            for(let cycle=0;cycle<64;cycle++){
                face.count=6;wait(3)
                face.count=7;wait(8)
                face.count=8;wait(8)
                face.count=7;wait(8)
                face.count=6;wait(8)
                face.count=0;wait(12)
                compare(face.presentedStep,0);compare(visiblePositions(),"")
                face.count=32;wait(1);face.count=0
                compare(face.presentedStep,0);compare(visiblePositions(),"")
            }
            wait(160);compare(visiblePositions(),"")
        }
        function test_geometry_shared_card() {
            root.allowed=true;root.intro=false;root.players=[sync];root.activePlayer=sync
            for (const [w,h] of [[1920,1080],[1280,720],[960,600],[720,1280]]) {
                root.width=w;root.height=h;wait(60)
                tryCompare(face,"splitProgress",1,900)
                fuzzyCompare(face.centerX,w*.275,.1)
                fuzzyCompare(mediaCard.width,528*root.accessUnit,.1)
                root.allowed=false
                verify(!mediaCard.visible)
                tryCompare(face,"splitProgress",0,900)
                fuzzyCompare(face.centerX,w*.5,.1)
                root.allowed=true
                tryCompare(face,"splitProgress",1,900)
                verify(mediaCard.x > face.centerX + 420 * root.accessUnit)
                verify(mediaCard.x+mediaCard.width <= root.width)
                verify(mediaCard.y>=0&&mediaCard.y+mediaCard.height<=root.height)
                const controls=findChild(mediaCard,"lockMediaControls"),title=findChild(mediaCard,"lockMediaTitle"),seek=findChild(mediaCard,"lockMediaSeek")
                verify(controls&&title&&seek&&title.width>0&&seek.width>15)
                fuzzyCompare(controls.width * controls.scale,mediaCard.width,.1)
                snap("geometry-"+w+"x"+h)
            }
            root.width=1280;root.height=720
        }
        function test_gear_follows_card() {
            root.allowed=true;root.intro=false;root.players=[];root.activePlayer=sync
            tryCompare(face,"splitProgress",0,900)
            verify(!findChild(face,"gearShadow"))
            for(const name of ["accessUsername","accessPrompt"]) {
                const label=findChild(face,name)
                compare(label.style,Text.Outline)
                compare(label.textFormat,Text.PlainText)
                compare(label.children[0].text,label.text)
            }
            root.players=[proxy,firefox]
            verify(!mediaCard.visible)
            root.players=[sync]
            tryVerify(()=>face.splitProgress>0 && face.splitProgress<1,500)
            tryCompare(face,"splitProgress",1,900)
            sync.isPlaying=false
            verify(mediaCard.visible)
            root.players=[]
            tryVerify(()=>face.splitProgress>0 && face.splitProgress<1,500)
            root.players=[mpv]
            tryCompare(face,"splitProgress",1,900)
            root.players=[]
            tryCompare(face,"splitProgress",0,900)
            fuzzyCompare(face.centerX,root.width/2,.1)
        }
        function test_untitled_reflows_without_reconnecting() {
            root.allowed=true;root.intro=false;root.players=[sync];root.activePlayer=sync
            const original=sync.trackTitle
            tryCompare(face,"splitProgress",1,1000)
            sync.trackTitle="  unTITLEd  "
            compare(root.lockMediaPlayer,null)
            verify(!mediaCard.visible && !root.showPlayer)
            tryCompare(face,"splitProgress",0,1000)
            for (const name of ["passwordGear","accessUsername","accessPrompt"]) {
                const item=findChild(face,name)
                fuzzyCompare(item.mapToItem(root,item.width/2,item.height/2).x,root.width/2,1)
            }
            for (const title of ["", "  ", "Untitled", "Без названия"]) {
                sync.trackTitle=title
                compare(root.lockMediaPlayer,null)
            }
            sync.trackTitle="Untitled #2"
            verify(mediaCard.visible)
            tryVerify(()=>face.splitProgress>0 && face.splitProgress<1,500)
            tryCompare(face,"splitProgress",1,1000)
            fuzzyCompare(face.centerX,root.width*.275,.1)
            root.players=[sync,mpv]
            sync.trackTitle="Untitled"
            compare(root.lockMediaPlayer,mpv)
            verify(mediaCard.visible)
            sync.trackTitle=original
        }
        function test_media_exact_registration() {
            root.allowed=true;root.intro=false;root.players=[sync,firefox,proxy];root.activePlayer=proxy
            sync.isPlaying=false;mpv.isPlaying=false;sync.canControl=true;sync.canTogglePlaying=true
            compare(root.lockMediaPlayer,sync)
            verify(mediaCard.visible)
            compare(mediaCard.identity,"SyncSound")
            compare(mediaCard.title,sync.trackTitle);compare(mediaCard.artist,sync.trackArtist)
            compare(root.showPlayer,false) // avoid playerctld duplicate
            const t=findChild(mediaCard,"lockMediaTitle"),a=findChild(mediaCard,"lockMediaArtist")
            verify(t&&a&&t.width>0&&a.width>0)
            compare(t.textFormat,Text.PlainText);compare(a.textFormat,Text.PlainText)
            wait(90);snap("syncsound-paused")
            const play=findChild(mediaCard,"mediaKey-play");verify(play&&play.enabled)
            mouseClick(play);compare(sync.toggles,1);compare(proxy.toggles,0);compare(root.focusCalls,1);compare(root.context.resetCalls,1)
            compare(mediaCard.playing,true);wait(90);snap("syncsound-playing")
            const shared=findChild(mediaCard,"lockMediaControls");verify(shared)
            compare(t.font.family,"Inter Display");compare(t.font.weight,Font.DemiBold);verify(!t.font.italic);compare(a.font.weight,Font.Medium);compare(play.text,"");compare(play.glyph,"pause")
            const lyrics=findChild(mediaCard,"mediaKey-lyrics");verify(lyrics&&lyrics.enabled)
            mouseClick(lyrics);verify(mediaCard.showLyrics);compare(root.focusCalls,2)
            root.lyricSource=({status:"loading"})
            verify(findChild(mediaCard,"lockLyricsLoading").visible)
            root.lyricSource=({status:"plain",plainText:"Synthetic plain text"})
            verify(findChild(mediaCard,"lockPlainLyrics").visible)
            verify(!findChild(mediaCard,"lockLyricsLoading").visible)
            const lines=Array.from({length:20},(_,i)=>({time:i*5,text:"Line "+i}))
            root.lyricSource=({status:"ok",lines:lines,index:4})
            const view=findChild(mediaCard,"lockSyncedLyrics")
            tryVerify(()=>view.visible && view.contentHeight>view.height)
            wait(400)
            const start=view.contentY
            root.lyricSource=({status:"ok",lines:lines,index:5})
            wait(160);verify(view.contentY>start && view.contentY<start+33.3)
            wait(260);fuzzyCompare(view.contentY,start+33.3,1)
            mouseClick(findChild(view,"lyricRow-6"))
            tryCompare(sync,"position",30,300)
            sync.position=72
            sync.canSeek=false
            mouseClick(findChild(view,"lyricRow-6"))
            compare(sync.position,72)
            sync.canSeek=true
            const initial=view.contentY
            mouseWheel(view,100,50,0,-120)
            tryVerify(()=>view.contentY>initial && view.browsing,1000)
            wait(500)
            compare(sync.position,72)
            const stopped=view.contentY
            root.lyricSource=({status:"ok",lines:lines,index:2})
            wait(400)
            fuzzyCompare(view.contentY,stopped,1)
            tryVerify(()=>!view.browsing,5500)
            wait(430)
            fuzzyCompare(view.contentY,start-66.6,1)
            mouseClick(lyrics);verify(!mediaCard.showLyrics)
            mouseClick(lyrics);sync.trackChanged();verify(!mediaCard.showLyrics)
            root.lyricSource=null
            const aImg=findChild(mediaCard,"lockMediaArt");tryCompare(aImg,"status",Image.Ready,1000)
            const seek=findChild(mediaCard,"lockMediaSeek");verify(seek);verify(seek.enabled)
            compare(mediaCard.timelineKnown,true);compare(findChild(mediaCard,"lockMediaTime").text,"1:12");compare(findChild(mediaCard,"lockMediaDuration").text,"3:20")
            verify(seek.width>10 && seek.height>0)
            mousePress(seek,Math.round(seek.width*.3),Math.round(seek.height/2))
            mouseMove(seek,Math.round(seek.width*.75),Math.round(seek.height/2),30)
            mouseRelease(seek,Math.round(seek.width*.75),Math.round(seek.height/2))
            tryVerify(()=>sync.position>130 && sync.position<170,1000)
            // Track replacement while pressed invalidates the seek.
            const saved=sync.position
            mousePress(seek,Math.round(seek.width*.3),Math.round(seek.height/2))
            mouseMove(seek,Math.round(seek.width*.1),Math.round(seek.height/2),30)
            sync.trackChanged()
            mouseRelease(seek,Math.round(seek.width*.1),Math.round(seek.height/2))
            compare(sync.position,saved)
            sync.canSeek=false;wait(20);verify(!findChild(mediaCard,"lockMediaSeek").enabled)
            sync.lengthSupported=false;wait(20);compare(findChild(mediaCard,"lockMediaTime").text,"--:--")
            sync.trackArtUrl="https://invalid.example/no-fetch.png";wait(20);compare(mediaCard.localArtwork,"");compare(aImg.source.toString(),"")
            sync.trackArtUrl=Qt.resolvedUrl("media-preview-cover.svg").toString();sync.lengthSupported=true;sync.canSeek=true
            tryCompare(aImg,"status",Image.Ready,1000)


            const next=findChild(mediaCard,"mediaKey-next");verify(next&&next.enabled)
            mouseClick(next);compare(sync.nextCalls,1);compare(proxy.nextCalls,0)
            sync.canControl=false;compare(mediaCard.canToggle,false);compare(next.enabled,false)
            mouseClick(next);compare(sync.nextCalls,1) // no unpermitted actions
            sync.canControl=true
            root.intro=true;compare(mediaCard.visible,false)
            root.intro=false;compare(mediaCard.visible,true)
            root.allowed=false;compare(root.lockMediaPlayer,null);compare(mediaCard.visible,false)
            root.allowed=true
            root.players=[proxy,firefox,decoy];compare(root.lockMediaPlayer,null);compare(mediaCard.visible,false)
            root.players=[proxy,mpv,otherSync];root.activePlayer=firefox
            mpv.isPlaying=true;otherSync.isPlaying=false
            compare(root.lockMediaPlayer,mpv);compare(mediaCard.identity,"mpv")
            otherSync.isPlaying=true;root.activePlayer=otherSync
            compare(root.lockMediaPlayer,otherSync)
            root.players=[proxy,mpv];compare(root.lockMediaPlayer,mpv)
            root.players=[sync];sync.isPlaying=false;root.activePlayer=sync
            compare(root.lockMediaPlayer,sync)
            root.languageCode="ru_RU";wait(80);snap("syncsound-ru")
            // An empty track should not reserve space for the hidden card.
            sync.trackTitle="";sync.trackArtist=""
            compare(root.lockMediaPlayer,null);verify(!mediaCard.visible);verify(!root.showPlayer)
            sync.trackTitle="Synthetic title";sync.trackArtist="Synthetic artist"
        }
    }
}
"""
(out/"tst_live.qml").write_text(head+bindings+"\n"+card+tail)
