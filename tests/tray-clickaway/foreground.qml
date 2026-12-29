import QtQuick
import Quickshell
ShellRoot {
    FloatingWindow {
        visible: true; width: 900; height: 600
        Rectangle { anchors.fill: parent; color: "#363645"
            MouseArea { anchors.fill: parent; onClicked: console.log("QA_OUTSIDE_CLICK") }
        }
    }
}
