import QtQuick
import QtQuick.Controls

Item {
    id: picker
    property string selected: "#ff8457"
    property string label: "Manual accent"
    property color labelColor: "#bcbcbf"
    signal chosen(string value)
    implicitHeight: heading.implicitHeight + 6 + swatches.childrenRect.height
    Text {
        id: heading
        anchors.left: parent.left
        anchors.top: parent.top
        text: picker.label
        color: picker.labelColor
        font.pixelSize: 14
    }
    Flow {
        id: swatches
        objectName: "accentSwatches"
        anchors.top: heading.bottom
        anchors.topMargin: 6
        width: parent.width
        spacing: 8
        Repeater {
            model: ["#ff8457", "#ff567c", "#e7b5ff", "#9eb5ff", "#65d2e8", "#ffcf57", "#f6f3eb"]
            delegate: Button {
                id: swatch
                required property string modelData
                required property int index
                objectName: "accentSwatch"+index
                width: 34; height: 34
                hoverEnabled: true
                Accessible.name: modelData
                checked: picker.selected.toLowerCase()===modelData
                background: Rectangle {
                    radius: width/2
                    color: swatch.modelData
                    border.width: swatch.checked ? 2 : 0
                    border.color: "#f6f3eb"
                }
                contentItem: Item {
                    Text {
                        anchors.centerIn: parent
                        text: "✓"
                        font { family: "Sans"; pixelSize: 20; weight: Font.Bold }
                        color: "#101012"
                        visible: swatch.checked
                    }
                }
                onClicked: picker.chosen(modelData)
                scale: down ? .92 : hovered ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            }
        }
    }
}
