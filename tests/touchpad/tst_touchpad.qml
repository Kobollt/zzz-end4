import QtQuick
import QtTest
import "../../modules/common/widgets" as Widgets

Item {
    width: 300
    height: 300
    Flickable {
        id: list
        anchors.fill: parent
        contentHeight: 3000
        boundsBehavior: Flickable.StopAtBounds
        Widgets.TouchpadScroll { id: handler; view: list }
    }
    TestCase {
        name: "Touchpad"
        when: windowShown
        function init() {
            list.cancelFlick()
            handler.resetMotion()
            list.contentY = 500
        }
        function send(phase, y, time, angle = 0) {
            const event = { phase, pixelDelta: Qt.point(0,y), angleDelta: Qt.point(0,angle) }
            handler.handleWheel(event, time)
            return event.accepted
        }
        function swipe() {
            send(Qt.ScrollBegin, 0, 1000)
            send(Qt.ScrollUpdate, -8, 1016)
            send(Qt.ScrollUpdate, -8, 1032)
            compare(list.contentY, 540)
        }
        function test_coastAndStop() {
            swipe()
            send(Qt.ScrollEnd, 0, 1040)
            verify(list.flicking)
            wait(65)
            verify(list.contentY > 540)
            tryCompare(list, "flicking", false, 2000)
            verify(list.contentY < 1000)
        }
        function test_reverseAndInterrupt() {
            swipe()
            send(Qt.ScrollUpdate, 12, 1048)
            send(Qt.ScrollEnd, 0, 1050)
            wait(65)
            verify(list.contentY < 510)
            send(Qt.ScrollBegin, 0, 1100)
            verify(!list.flicking)
        }
        function test_momentumAndPause() {
            swipe()
            send(Qt.ScrollMomentum, -4, 1048)
            send(Qt.ScrollEnd, 0, 1056)
            compare(list.contentY, 550)
            verify(!list.flicking)
            send(Qt.ScrollUpdate, -8, 1080)
            send(Qt.ScrollEnd, 0, 1400)
            verify(!list.flicking)
        }
        function test_detentAndEdge() {
            verify(!send(Qt.NoScrollPhase, -15, 1000, -120))
            compare(list.contentY, 500)
            list.contentY = 2
            send(Qt.ScrollUpdate, 8, 1016)
            send(Qt.ScrollEnd, 0, 1024)
            compare(list.contentY, 0)
            verify(!list.flicking)
        }
        function test_unphased() {
            send(Qt.NoScrollPhase, -10, Date.now())
            tryVerify(() => list.contentY > 525, 500)
        }
    }
}
