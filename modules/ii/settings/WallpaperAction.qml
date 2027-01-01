import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

RippleButton {
    id: action
    implicitHeight: 38
    implicitWidth: label.implicitWidth + 32
    buttonRadius: height / 2
    colBackground: ZzzStyle.options.controlSurface
    colBackgroundHover: ZzzStyle.options.controlHover
    text: Translation.tr("Change wallpaper")
    Accessible.name: text
    contentItem: RowLayout {
        id: label
        spacing: 8
        Item { Layout.fillWidth: true }
        MaterialSymbol { text: "wallpaper"; iconSize: 20; color: ZzzStyle.options.paper }
        StyledText {
        text: action.text
        font.weight: Font.Bold
        font.pixelSize: 14
        color: ZzzStyle.options.paper
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        Layout.minimumWidth: 0
        }
        Item { Layout.fillWidth: true }
    }
    onClicked: {
        GlobalStates.wallpaperSelectorTarget = "wallpaper"
        GlobalStates.wallpaperSelectorOpen = true
    }
}
