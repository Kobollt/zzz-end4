import QtQuick
import "../../modules/common/widgets" as Widgets

Rectangle {
    objectName: "root"
    width: 600; height: 400
    property alias contentY: vertical.contentY
    property alias contentX: horizontal.contentX
    property alias referenceY: reference.contentY
    property alias nestedY: nested.contentY
    property alias clicked: clickArea.clickedFlag

    Flickable {
        id: vertical
        width: 200; height: 400
        contentHeight: 2000; contentWidth: width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Widgets.TouchpadScroll { id: handler; view: vertical }
        Rectangle {
            width: parent.width; height: 2000
            color: "#224422"
            MouseArea { id: clickArea; anchors.fill: parent; property bool clickedFlag: false; onClicked: clickedFlag = true }
        }
        ListView {
            id: nested
            x: 20; y: 1000; width: 160; height: 120
            clip: true
            model: 20
            boundsBehavior: Flickable.StopAtBounds
            Widgets.TouchpadScroll { id: nestedHandler; view: nested }
            delegate: Rectangle { width: nested.width; height: 60; color: "#556655" }
        }
    }
    Flickable {
        id: horizontal
        x: 200; width: 200; height: 400
        contentHeight: height; contentWidth: 2000
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Widgets.TouchpadScroll { id: hHandler; view: horizontal; horizontal: true }
        Rectangle { width: 2000; height: parent.height; color: "#224444" }
    }
    Flickable {
        id: reference
        x: 400; width: 200; height: 400
        contentHeight: 2000; contentWidth: width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Rectangle { width: parent.width; height: 2000; color: "#444422" }
    }
    function reset() {
        handler.resetMotion(); hHandler.resetMotion(); nestedHandler.resetMotion()
        vertical.cancelFlick(); horizontal.cancelFlick(); reference.cancelFlick(); nested.cancelFlick()
        vertical.contentY = 500; horizontal.contentX = 500; reference.contentY = 500; nested.contentY = 500
        clickArea.clickedFlag = false
    }
}
