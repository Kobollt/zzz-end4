import QtQuick

// Original industrial micro-lettering for just this emblem. The two rows
// echo the supplied calendar's tall heavy ink and reverse NAME label, not
// any existing game logo or proprietary font. No fonts or images are fetched.
Item {
    id: root
    property color accent: "#c6ee77"
    property color ink: "#121214"
    property color pale: "#f2ebd9"
    property color calendarSurface: "#161618"
    implicitWidth: 190
    implicitHeight: 71
    Accessible.role: Accessible.StaticText
    Accessible.name: "Shell Zenless"
    onAccentChanged: face.requestPaint()
    onInkChanged: face.requestPaint()
    onPaleChanged: face.requestPaint()
    onCalendarSurfaceChanged: face.requestPaint()
    Canvas {
        id: face
        anchors.centerIn: parent
        width: root.width * 3
        height: root.height * 3
        scale: 1/3
        smooth: true
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onAvailableChanged: if (available) requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0,0,width,height)
            if (width <= 0 || height <= 0) return
            ctx.save()
            ctx.scale(width/190,height/71)
            const mint = Qt.tint("#f7f6e8", Qt.rgba(root.accent.r,root.accent.g,root.accent.b,.53))
            function plate() {
                ctx.beginPath()
                ctx.moveTo(30,2); ctx.lineTo(180,2)
                ctx.quadraticCurveTo(187,2,184,9)
                ctx.lineTo(167,59); ctx.quadraticCurveTo(165,65,159,65)
                ctx.lineTo(8,65); ctx.quadraticCurveTo(1,65,4,58)
                ctx.lineTo(21,9); ctx.quadraticCurveTo(23,2,30,2)
                ctx.closePath()
            }
            ctx.save()
            ctx.translate(4,6); plate(); ctx.fillStyle="#030303"; ctx.fill()
            ctx.translate(-1,-1.5); plate(); ctx.fillStyle=mint; ctx.fill()
            ctx.restore()
            plate(); ctx.fillStyle=calendarSurface; ctx.fill()
            ctx.strokeStyle="#070708"; ctx.lineWidth=3.5; ctx.stroke()
            ctx.save()
            ctx.clip()
            const shine=ctx.createLinearGradient(0,0,190,65)
            shine.addColorStop(0,"#414143")
            shine.addColorStop(.31,"#1d1d1f")
            shine.addColorStop(.67,"#161618")
            shine.addColorStop(1,"#353537")
            ctx.fillStyle=shine; ctx.fillRect(0,0,190,67)
            ctx.fillStyle="#101012"
            for(let y=1;y<66;y+=2) {
                for(let x=(y%4);x<188;x+=4) {
                    const radius=Math.min(1.25,Math.max(0,(Math.abs(x + y*.34 - 105)-44)/34))
                    if(radius<.15) continue
                    ctx.beginPath();ctx.arc(x,y,radius,0,2*Math.PI);ctx.fill()
                }
            }
            ctx.restore()
            plate(); ctx.strokeStyle="#a5a5a3";ctx.lineWidth=.85;ctx.stroke()
            ctx.fillStyle=mint
            for(const start of [42,135]) {
                for(let i=0;i<3;i++) {
                    const x=start+i*3.5
                    ctx.beginPath();ctx.moveTo(x,58);ctx.lineTo(x+2,58)
                    ctx.lineTo(x+5,53);ctx.lineTo(x+3,53);ctx.closePath();ctx.fill()
                }
            }
            // Fixed original 40x52 design units, broad vertical stems and
            // clipped notches. Optical width is fitted to the angled plaque.
            function letter(ch) {
                ctx.beginPath()
                switch (ch) {
                case "S":
                    ctx.moveTo(7,0);ctx.lineTo(34,0);ctx.quadraticCurveTo(40,0,40,7);ctx.lineTo(40,13);
                    ctx.lineTo(13,13);ctx.lineTo(13,19);ctx.lineTo(33,24);ctx.quadraticCurveTo(40,26,40,34);
                    ctx.lineTo(40,44);ctx.quadraticCurveTo(40,52,32,52);ctx.lineTo(6,52);ctx.quadraticCurveTo(0,52,0,45);
                    ctx.lineTo(0,39);ctx.lineTo(27,39);ctx.lineTo(27,33);ctx.lineTo(7,28);ctx.quadraticCurveTo(0,26,0,18);
                    ctx.lineTo(0,7);ctx.quadraticCurveTo(0,0,7,0);break
                case "H":
                    ctx.moveTo(0,0);ctx.lineTo(13,0);ctx.lineTo(13,19);ctx.lineTo(26,19);ctx.lineTo(26,0);ctx.lineTo(40,0);
                    ctx.lineTo(40,52);ctx.lineTo(26,52);ctx.lineTo(26,32);ctx.lineTo(13,32);ctx.lineTo(13,52);ctx.lineTo(0,52);break
                case "E":
                    ctx.moveTo(0,5);ctx.lineTo(5,0);ctx.lineTo(40,0);ctx.lineTo(40,12);ctx.lineTo(13,12);ctx.lineTo(13,20);
                    ctx.lineTo(34,20);ctx.lineTo(34,32);ctx.lineTo(13,32);ctx.lineTo(13,40);ctx.lineTo(40,40);ctx.lineTo(40,52);ctx.lineTo(0,52);break
                case "L":
                    ctx.moveTo(0,0);ctx.lineTo(13,0);ctx.lineTo(13,40);ctx.lineTo(40,40);ctx.lineTo(36,52);ctx.lineTo(0,52);break
                case "Z":
                    ctx.moveTo(0,0);ctx.lineTo(40,0);ctx.lineTo(40,10);ctx.lineTo(15,40);ctx.lineTo(40,40);
                    ctx.lineTo(40,52);ctx.lineTo(0,52);ctx.lineTo(0,41);ctx.lineTo(25,12);ctx.lineTo(0,12);break
                case "N":
                    ctx.moveTo(0,0);ctx.lineTo(12,0);ctx.lineTo(26,29);ctx.lineTo(26,0);ctx.lineTo(40,0);ctx.lineTo(40,52);
                    ctx.lineTo(27,52);ctx.lineTo(13,24);ctx.lineTo(13,52);ctx.lineTo(0,52);break
                }
                ctx.closePath();ctx.fill()
            }
            function row(text,cx,y,targetWidth,targetHeight,color) {
                const advance=43
                const natural=(text.length-1)*advance+40
                ctx.save();ctx.translate(cx-targetWidth/2,y);ctx.scale(targetWidth/natural,targetHeight/52);ctx.fillStyle=color
                for(let i=0;i<text.length;++i){ctx.save();ctx.translate(i*advance,0);letter(text[i]);ctx.restore()}
                ctx.restore()
            }
            row("SHELL",95,8,121,18,mint)
            row("ZENLESS",95,28,130,17,root.pale)
            // A literal Japanese rendering of the name, not a character name
            // or copied logo. Keep it a smaller editorial caption.
            ctx.fillStyle = mint
            ctx.font = "bold 9px 'Noto Sans CJK JP'"
            ctx.textAlign = "center"; ctx.textBaseline = "middle"
            ctx.fillText("シェル・ゼンレス",95,55.5)
            ctx.restore()
        }
    }
}
