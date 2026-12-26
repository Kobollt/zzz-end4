import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

Item {
    Layout.fillHeight: true
    Layout.topMargin: Appearance.sizes.elevationMargin + dockRow.padding + Appearance.rounding.normal - 4
    Layout.bottomMargin: Appearance.sizes.hyprlandGapsOut + dockRow.padding + Appearance.rounding.normal
    implicitWidth: 1

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        color: ColorUtils.transparentize(Appearance.colors.colDockBorderStrong, 0.5)
    }

    Rectangle {
        anchors.centerIn: parent
        width: 1
        height: Math.max(4, parent.height * 0.15)
        radius: 0.5
        color: Appearance.colors.colDockAccent
        opacity: 0.5
    }
}
