import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

StyledText {
    text: "Subsection"
    color: ZzzStyle.options.paper
    font { family: ZzzStyle.options.body; pixelSize: 18; italic: ZzzStyle.legacy || ZzzStyle.arcade; weight: Font.Black }
    Layout.leftMargin: 2
}
