import QtQuick
import QtTest
import QtCore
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
    FrameBarInsets {
        id: insets
        framed: true
        thickness: 10
        panelSpan: 380
        screenSpan: 400
    }
    Rectangle {
        id: strip
        visible: false
        color: frame.tint
        x: frame.vertical && frame.opposite ? screen.width - width : 0
        y: !frame.vertical && frame.opposite ? screen.height - height : 0
        width: frame.vertical ? frame.barExtent : screen.width
        height: frame.vertical ? screen.height : frame.barExtent
    }
    TestCase {
        name: "BarFrame"
        when: windowShown
        function test_endInsets() {
            for (let t of [1, 10, 32]) {
                insets.framed = true
                insets.thickness = t
                for (let span of [400-2*t, 400, 400+2*t, 400-2*t+1]) {
                    insets.panelSpan = span
                    compare(insets.expansion, t)
                    compare(insets.contentEndInset, Math.max(0, (span-400)/2 + t))
                    // The initial content occupied [t, screenSpan-t] in the
                    // centered shortened layer; that stays exact when widened.
                    compare((400-span)/2 + insets.contentEndInset, t)
                }
                insets.framed = false
                compare(insets.expansion, 0)
                compare(insets.contentEndInset, 0)
            }
        }
        function test_frameStrip() {
            // The granted panel spans the screen after negative end margins.
            // Test real translucent fills around the former seam on both
            // ends and keep the frame itself at the same alpha.
            frame.tint = Qt.rgba(0.10, 0.15, 0.20, 0.89)
            strip.visible = true
            for (let v of [false,true]) for (let b of [false,true]) for (let t of [1,10,32]) {
                frame.vertical = v; frame.opposite = b
                frame.thickness = t; frame.rounding = 25
                frame.barExtent = 40; frame.paintedExtent = 40
                wait(30)
                let img = grabImage(screen)
                const sx = img.width / screen.width, sy = img.height / screen.height
                const along = v ? screen.height : screen.width
                function pix(pos) {
                    const x = v ? (b ? screen.width - 20 : 20) : pos
                    const y = v ? pos : (b ? screen.height - 20 : 20)
                    return img.pixel(Math.min(img.width-1, Math.floor(x*sx)), Math.min(img.height-1, Math.floor(y*sy)))
                }
                const expected = pix(along/2)
                for (let logical = 0; logical < along; logical += 0.5)
                    compare(pix(logical), expected, "nonuniform strip at " + logical + " with thickness " + t)
            }
            strip.visible = false
            frame.tint = "black"
        }
        function test_scaledStrip() {
            // Capture the complete composited item using an explicit physical
            // render size, unlike QTest grabImage which crops at high-DPI.
            const path = StandardPaths.writableLocation(StandardPaths.TempLocation).toString().replace(/^file:\/\//, "")
            frame.tint = Qt.rgba(0.10, 0.15, 0.20, 0.89)
            strip.visible = true
            for (let v of [false,true]) for (let b of [false,true]) {
                frame.vertical = v; frame.opposite = b
                frame.thickness = 10; frame.rounding = 25
                frame.barExtent = 40; frame.paintedExtent = 40
                wait(30)
                for (let factor of [1, 1.25, 1.5, 2]) {
                    let done = false
                    let saved = false
                    const filename = path + "/frame-strip-" + Number(v) + "-" + Number(b) + "-" + factor + ".png"
                    verify(screen.grabToImage(result => {
                        saved = result.saveToFile(filename)
                        done = true
                    }, Qt.size(Math.round(screen.width*factor), Math.round(screen.height*factor))))
                    tryVerify(() => done, 2000)
                    verify(saved, filename)
                }
            }
            strip.visible = false
            frame.tint = "black"
        }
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
