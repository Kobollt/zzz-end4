import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ColumnLayout {
    id: root
    property bool compact: false
    property bool accentAction: false
    property alias text: change.text
    readonly property string source: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath)
        ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
    spacing: 9
    StyledText {
        visible: !root.compact
        Layout.fillWidth: true
        text: Translation.tr("Wallpaper preview")
        font.family: ZzzStyle.options.body; font.weight: Font.Black; font.italic: true; font.pixelSize: 20
        color: ZzzStyle.options.paper
        elide: Text.ElideRight
    }
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: root.compact ? 65 : Math.min(230, Math.max(100, root.width * .66))
        radius: ZzzStyle.options.menuRadius; color: ZzzStyle.options.menuCard; clip: true
        RoundedWallpaperPreview {
            anchors.fill: parent
            artworkSource: root.source
            cornerRadius: parent.radius
            borderInset: 0
        }
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: change.clicked()
            Accessible.name: change.text
        }
    }
    StyledText {
        Layout.fillWidth: true
        visible: !root.compact && text !== ""
        text: Config.options.background.wallpaperPath.split("/").pop()
        color: ZzzStyle.options.muted; elide: Text.ElideMiddle
        font.pixelSize: 12
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        WallpaperAction {
            id: change
            text: Translation.tr("Change wallpaper")
            Layout.fillWidth: true; Layout.minimumWidth: 0
        }
        RippleButton {
            visible: root.accentAction
            Layout.preferredHeight: 38; Layout.preferredWidth: 38
            buttonRadius: height/2; rippleEnabled: false
            colBackground: ZzzStyle.options.controlSurface; colBackgroundHover: ZzzStyle.options.controlHover
            Accessible.name: Translation.tr("Change accent color")
            contentItem: MaterialSymbol { text: "colorize"; iconSize: 20; color: ZzzStyle.options.accent; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            onClicked: SettingsExternalHandoff.detached([Directories.wallpaperSwitchScriptPath,"--noswitch","--color"])
            StyledToolTip { text: Translation.tr("Change accent color") }
        }
    }
}
