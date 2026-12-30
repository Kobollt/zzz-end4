import QtQuick
import qs.modules.common

Text {
    color: ZzzStyle.paper
    font.family: ZzzStyle.display
    font.pixelSize: ZzzStyle.menuTitleSize
    font.weight: Font.Black
    font.italic: true
    textFormat: Text.PlainText
    maximumLineCount: 1
    elide: Text.ElideRight
    fontSizeMode: Text.HorizontalFit
    minimumPixelSize: 16
    verticalAlignment: Text.AlignVCenter
}
