import QtQuick
import QtTest
import "../../modules/ii/launchpad" as Apps
Rectangle {
    id: scene
    width: 420; height: 180; color:"#adadad"
    Apps.LaunchpadAppCard {
        id: card; x:20; y:20; width:126; height:132
        appName: "SyncSound"; roundIcon:true
        iconSource: Qt.resolvedUrl("fixture-icon.svg")
        normalColor:"#df24262b"; hoverColor:"#e53a3c42"; selectedColor:"#39302d";accent:"#ff8457"
        labelColor:"#111317";edgeColor:"#515256"
    }
    TestCase {
        name:"LaunchpadCard"; when:windowShown
        function test_pixel_geometry_and_states() {
            const icon=findChild(card,"appCardIcon"); const backing=findChild(card,"appCardLabel")
            verify(icon&&backing);tryCompare(icon,"status",Image.Ready,2000)
            const pos=icon.mapToItem(scene,0,0)
            for(const s of [0,1,2]) {
                card.hovered=s===1;card.selected=s===2;wait(180)
                const img=grabImage(scene)
                compare(img.pixel(card.x,card.y+card.height-1),"#adadad")
                compare(img.pixel(card.x+card.width-1,card.y+card.height-1),"#adadad")
                compare(String(img.pixel(card.x+card.width/2,card.y+card.height-1)),String(s===2?"#ff8457":s===1?Qt.lighter(card.edgeColor,1.3):card.edgeColor))
                compare(img.pixel(pos.x,pos.y),img.pixel(pos.x-3,pos.y))
                compare(img.pixel(pos.x+icon.width/2,pos.y+icon.height/2),"#09d4ef")
                verify(backing.radius>0 && backing.x>=3 && backing.y+backing.height<=card.height-3)
            }
            card.roundIcon=false;wait(80);compare(grabImage(scene).pixel(pos.x,pos.y),"#09d4ef")
        }
    }
}
