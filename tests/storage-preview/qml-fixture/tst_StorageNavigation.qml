import QtQuick
import QtTest
import Quickshell
import "actual" as Actual
Item {
    width: 1280
    height: 720
    id: scene
    QtObject {
        id: motion
        property bool requested: true
        property bool suspended: false
        property bool reducedMotion: true
        property real progress: 1
        property real backdropOpacity: 1
        property real surfaceOpacity: 1
        property real offsetX: 0
        property real offsetY: 0
    }
    Actual.Storage {
        id: storage
        anchors.fill: parent
        dockMotion: motion
        fixturePlaces: [{title:"Home",icon:"home",path:"/fixture/home"},{title:"Downloads",icon:"download",path:"/fixture/downloads"}]
        fixturePreviews: ({"/fixture/home": Array.from({length:24},(_,i)=>({name:"Synthetic "+i,kind:i===1?"image":"file",size:i*100,openKey:"fixture-"+i})),
            "/fixture/downloads":[{name:"Other",kind:"folder",openKey:"fixture-folder"}]})
    }
    SignalSpy { id: dismissSpy; target: storage; signalName: "dismissed" }
    TestCase {
        name: "StorageNavigation"
        when: windowShown
        function reopen() {
            motion.requested=false
            wait(20)
            motion.requested=true
            storage.prepareFocus()
        }
        function test_activation() {
            tryVerify(()=>storage.previewEntries.length===24)
            const places = findChild(storage,"storagePlaces")
            const list = findChild(storage,"storagePreviewList")
            Quickshell.calls=[]
            dismissSpy.clear()
            storage.prepareFocus()
            verify(places.activeFocus)
            keyClick(Qt.Key_Space)
            compare(Quickshell.calls.length,1)
            compare(Quickshell.calls[0][2],"--open-place")
            compare(Quickshell.calls[0][3],"/fixture/home")
            compare(dismissSpy.count,1)
            keyClick(Qt.Key_Return)
            compare(Quickshell.calls.length,1) // no double activation before close
            reopen()
            keyClick(Qt.Key_Right)
            verify(list.activeFocus)
            keyClick(Qt.Key_Down)
            compare(Quickshell.calls.length,1) // navigation never opens
            mouseMove(list.currentItem,10,10)
            compare(Quickshell.calls.length,1) // hover never opens
            keyClick(Qt.Key_Return)
            compare(Quickshell.calls.length,2)
            compare(Quickshell.calls[1][2],"--open-entry")
            compare(Quickshell.calls[1][3],"/fixture/home")
            compare(Quickshell.calls[1][4],"fixture-1")
            compare(dismissSpy.count,2)
            reopen()
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Space)
            compare(Quickshell.calls.length,3)
            compare(Quickshell.calls[2][4],"fixture-1")
            reopen()
            keyClick(Qt.Key_Right)
            motion.suspended=true
            keyClick(Qt.Key_Return)
            compare(Quickshell.calls.length,3)
            motion.suspended=false
            storage.prepareFocus()
            verify(list.activeFocus)
            mouseClick(list.currentItem,10,10)
            compare(Quickshell.calls.length,4)
            compare(Quickshell.calls[3][4],"fixture-1")
            reopen()
            keyClick(Qt.Key_Down)
            tryVerify(()=>storage.previewEntries.length===1)
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Enter)
            compare(Quickshell.calls.length,5)
            compare(Quickshell.calls[4][3],"/fixture/downloads")
            compare(Quickshell.calls[4][4],"fixture-folder")
            // Keep the pointer off newly created rows when returning to Home.
            mouseMove(scene, scene.width-2, scene.height-2)
            reopen()
            keyClick(Qt.Key_Up)
            tryVerify(()=>storage.previewEntries.length===24)
            compare(dismissSpy.count,5)
            Quickshell.calls=[]
            dismissSpy.clear()
        }
        function test_navigation() {
            mouseMove(scene,scene.width-2,scene.height-2)
            wait(40)
            tryCompare(storage,"previewLoading",false,2000)
            tryCompare(storage,"previewAllowed",true)
            tryVerify(()=>storage.previewEntries.length===24)
            const places = findChild(storage,"storagePlaces")
            const list = findChild(storage,"storagePreviewList")
            const detail = findChild(storage,"storageSelectedFileName")
            storage.prepareFocus()
            verify(places.activeFocus)
            keyClick(Qt.Key_Right)
            verify(list.activeFocus)
            compare(detail.text,"Synthetic 0")
            const centered = findChild(storage,"storageCenteredDetail")
            const card = findChild(storage,"storageFileDetail")
            fuzzyCompare(centered.y + centered.height/2,card.height/2,0.5)
            for (let i=0;i<8;i++) keyClick(Qt.Key_Down)
            compare(list.currentIndex,8)
            compare(detail.text,"Synthetic 8")
            wait(40)
            storage.thumbnailData = ({text:("<b>literal</b>\n").repeat(80),truncated:true})
            const textFlick = findChild(storage,"storageTextFlick")
            const plain = findChild(storage,"storagePlainText")
            tryCompare(textFlick,"visible",true)
            verify(plain.text.startsWith("<b>literal</b>"))
            compare(plain.textFormat,Text.PlainText)
            keyClick(Qt.Key_PageDown)
            verify(textFlick.contentY>0)
            keyClick(Qt.Key_PageUp)
            compare(textFlick.contentY,0)
            wait(40)
            storage.thumbnailData = ({source:"data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAGUlEQVR4nGPsvxXEQApgIkn1qIZRDUNKAwB90gHbirVPkQAAAABJRU5ErkJggg==",width:16,height:16})
            tryCompare(findChild(storage,"storageThumbnail"),"status",Image.Ready,1500)
            verify(list.contentY>0)
            keyClick(Qt.Key_Up)
            compare(list.currentIndex,7)
            storage.prepareFocus()
            verify(list.activeFocus)
            motion.suspended=true
            wait(150)
            compare(storage.previewAllowed,false)
            motion.suspended=false
            storage.prepareFocus()
            verify(list.activeFocus)
            compare(list.currentIndex,7)
            keyClick(Qt.Key_Left)
            verify(places.activeFocus)
            keyClick(Qt.Key_Down)
            tryVerify(()=>storage.previewEntries.length===1)
            compare(detail.text,"Other")
            fuzzyCompare(centered.y + centered.height/2,card.height/2,0.5)
            keyClick(Qt.Key_Right)
            verify(list.activeFocus)
            motion.requested=false
            wait(40)
            compare(storage.previewFocused,false)
            motion.requested=true
            storage.prepareFocus()
            verify(places.activeFocus)
            verify(storage.previewWidth>storage.paneWidth*2)
            verify(findChild(storage,"storageFileDetail").width>350)
            verify(findChild(storage,"storageFileDetail").height>300)
            scene.width=760
            wait(30)
            verify(findChild(storage,"storagePreviewPane").width>0)
        }
    }
}
