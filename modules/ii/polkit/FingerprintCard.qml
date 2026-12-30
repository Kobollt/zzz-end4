import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

Rectangle {
    id: card
    property bool showing: true
    property bool ready: false
    Component.onCompleted: ready = true
    opacity: showing && ready ? 1 : 0
    Behavior on opacity {
        NumberAnimation {
            duration: 140
            easing.type: Easing.OutQuad
        }
    }
    property int phase: 2
    Timer {
        running: card.visible && card.showing
        interval: 380
        repeat: true
        onTriggered: card.phase = (card.phase + 1) % 3
    }
    width: 404
    height: 116
    radius: 27
    color: "#101012"
    border.color: "#47474b"
    border.width: 1.5
    Canvas {
        anchors.fill: parent
        onPaint: {
            let c = getContext('2d');
            c.fillStyle = "#1d1d20";
            c.beginPath();
            c.moveTo(29, 2);
            c.lineTo(120, 2);
            c.lineTo(89, 114);
            c.lineTo(29, 114);
            c.arcTo(2, 114, 2, 86, 26);
            c.arcTo(2, 2, 29, 2, 26);
            c.fill();
            c.fillStyle = "#353539";
            for (let i = 10; i < 112; i += 6)
                for (let j = 8; j < 112; j += 6)
                    if (i + j * .28 < 116 && (i > 21 || j > 16 && j < 99)) {
                        c.beginPath();
                        c.arc(i, j, 1, 0, 6.29);
                        c.fill();
                    }
        }
    }
    Row {
        x: 349
        y: 17
        spacing: 5
        Repeater {
            model: 3
            Rectangle {
                width: 7
                height: 12
                color: index === card.phase ? ZzzStyle.accent : "#414145"
                Behavior on color {
                    ColorAnimation {
                        duration: 140
                    }
                }
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -.5, 0, 3, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }
        }
    }
    Rectangle {
        x: 17
        y: 19
        width: 78
        height: 78
        radius: 39
        color: "#09090a"
        border.width: 2
        border.color: "#48484b"
        MaterialSymbol {
            anchors.centerIn: parent
            text: "fingerprint"
            iconSize: 52
            color: ZzzStyle.accent
            SequentialAnimation on opacity {
                running: card.visible && card.showing
                loops: Animation.Infinite
                NumberAnimation {
                    from: 1
                    to: 0.66
                    duration: 800
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: 0.66
                    to: 1
                    duration: 800
                    easing.type: Easing.InOutSine
                }
            }
        }
    }
    Text {
        x: 126
        y: 13
        width: 210
        text: Translation.tr("WAITING")
        font {
            family: ZzzStyle.body
            pixelSize: 12
            weight: Font.Black
            letterSpacing: 1.4
        }
        color: ZzzStyle.accent
    }
    Text {
        x: 124
        y: 29
        width: 268
        text: Translation.tr("FINGERPRINT")
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 17
        font {
            family: text === "FINGERPRINT" ? ZzzStyle.display : ZzzStyle.body
            pixelSize: text === "FINGERPRINT" ? 28 : 24
            weight: Font.Black
            italic: true
        }
        color: ZzzStyle.paper
    }
    Text {
        x: 125
        y: 62
        width: 267
        height: 48
        wrapMode: Text.Wrap
        fontSizeMode: Text.Fit
        minimumPixelSize: 12
        text: Translation.tr("Check the request, then touch\nthe fingerprint sensor.")
        font {
            family: ZzzStyle.body
            pixelSize: 15
            weight: Font.Medium
        }
        color: "#cdccd0"
    }
}
