import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    Layout.fillHeight: true
    Layout.topMargin: Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut
    implicitWidth: implicitHeight - topInset - bottomInset
    buttonRadius: Appearance.sizes.dockRadius
    border: true
    borderWidth: Appearance.sizes.dockBorderWidth
    colBorder: Appearance.colors.colDockBorder
    background.implicitHeight: 50
}
