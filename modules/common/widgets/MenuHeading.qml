import QtQuick
import qs.modules.common

Text {
    property bool secondary: false
    color: secondary ? ZzzStyle.accent : ZzzStyle.paper
    font.family: ZzzStyle.display
    font.pixelSize: secondary ? 21 : ZzzStyle.menuTitleSize
    font.weight: Font.Black
    font.italic: ZzzStyle.legacy || ZzzStyle.arcade
    textFormat: Text.PlainText
    maximumLineCount: 1
    elide: Text.ElideRight
    fontSizeMode: Text.HorizontalFit
    minimumPixelSize: 16
    verticalAlignment: Text.AlignVCenter
}
