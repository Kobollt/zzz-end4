import QtQuick
import QtQuick.Layouts

GridLayout {
    id: root
    property bool uniform: false
    readonly property var visibleControls: children.filter(item => item.visible)
    readonly property real naturalWidth: {
        const widths=visibleControls.map(item => item.implicitWidth)
        const gaps=Math.max(0,widths.length-1)*columnSpacing
        return (uniform && widths.length ? Math.max(...widths)*widths.length : widths.reduce((a,b)=>a+b,0))+gaps
    }
    columns: width >= Math.max(360,naturalWidth) ? Math.max(1,visibleControls.length) : 1
    columnSpacing: 8
    rowSpacing: 6
    uniformCellWidths: uniform
    Layout.fillWidth: true
    Layout.minimumWidth: 0
}
