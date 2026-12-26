import QtQuick
import QtTest
import "../../modules/common/widgets"
Rectangle {
    id: screen
    width: 400; height: 300
    color: "white"
    BarFrameSurface {
        id: frame
        anchors.fill: parent
        vertical: false; opposite: false
        thickness: 10; rounding: 25; barExtent: 40
        tint: "black"
    }
    TestCase {
        name: "BarFrame"
        when: windowShown
        function test_contour() {
            for(let v of [false,true]) for(let b of [false,true]) for(let t of [1,10,32]) for(let r of [0,25,64]) for(let e of [0,40]){
                frame.vertical=v; frame.opposite=b; frame.thickness=t; frame.rounding=r; frame.barExtent=e; frame.paintedExtent=e
                wait(20)
                let img=grabImage(screen)
                compare(img.red(200,150),255)
                compare(img.red(frame.leftInset+1,frame.topInset+1),r?0:255)
                for(let i=0;i<4;i++){
                    let bar=(v?2:0)+(b?1:0)===i
                    let pixel=d=>img.red(i<2?200:i===2?d:399-d,i>=2?150:i===0?d:299-d)
                    compare(pixel(0),bar&&e?255:0)
                    compare(pixel(bar&&e?e:t),255)
                    if(!bar||!e)compare(pixel(t-1),0)
                }
            }
        }
    }
}
