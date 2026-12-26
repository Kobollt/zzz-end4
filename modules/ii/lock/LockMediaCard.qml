import QtQuick
import qs.modules.common
import QtQuick.Controls
import QtQuick.Effects
import qs.modules.common.widgets
import "AccessStrings.js" as AccessStrings

Rectangle {
    id: card
    objectName: "lockMediaCard"
    property string languageCode: Qt.locale().name
    property color accent: "#ff8457"
    property real unit: 1
    property string identity: ""
    property string title: ""
    property string artist: ""
    property bool playing: false
    property bool canPrevious: false
    property bool canToggle: false
    property bool canNext: false
    property bool canSeek: false
    property bool timelineKnown: false
    property real position: 0
    property real duration: 0
    property string artUrl: ""
    property bool showLyrics: false
    property string plainLyrics: ""
    property var lyricLines: []
    property int lyricIndex: -1
    property string lyricStatus: "not_found"
    readonly property bool russian: languageCode.toLowerCase().startsWith("ru")
    readonly property string lyricMessage: lyricStatus === "loading"
        ? (russian ? "Загрузка…" : "Loading…")
        : lyricStatus === "error" ? (russian ? "Не удалось загрузить текст" : "Could not load lyrics")
        : (russian ? "Текст недоступен" : "Lyrics unavailable")
    signal lyricsToggled()
    onVisibleChanged: if (!visible) showLyrics = false
    property int seekEpoch: 0
    function invalidateSeek() {
        seekEpoch++;
        showLyrics = false
    }
    readonly property var labels: AccessStrings.labels(languageCode)
    // MPRIS artwork must be a directly registered local file URL; never fetch
    // an HTTP/data/provider URL or treat an untrusted relative path as local.
    readonly property string localArtwork: /^file:\/\/\/[^\r\n]+$/i.test(artUrl) ? artUrl : ""
    signal previous
    signal toggle
    signal next
    signal seekRequested(real seconds)

    readonly property real u: Math.max(.01, Math.min(width/660, height/244))
    readonly property bool known: timelineKnown && duration > 0 && isFinite(duration) && isFinite(position)
    readonly property color ink: Qt.hsla(accent.hslHue, accent.hslSaturation, accent.hslLightness > .52 ? .06 : .99, 1)
    function timestamp(seconds) {
        const s = Math.floor(Math.max(0, seconds))
        return Math.floor(s/60) + ":" + String(s%60).padStart(2,"0")
    }
    readonly property real displayScale: 0.8 * unit
    implicitWidth: 660 * displayScale
    implicitHeight: 244 * displayScale
    color: "#101012"
    border.color: "#040405"
    border.width: 4*u
    radius: 32*u
    topRightRadius: 10*u
    bottomLeftRadius: 10*u

    Item {
        objectName: "lockMediaControls"
        width: 660; height: 244
        transformOrigin: Item.TopLeft
        scale: card.u
        Rectangle {
            anchors.fill: parent; anchors.margins: 5
            color: "transparent"; radius: 28; topRightRadius: 6; bottomLeftRadius: 6
            border.color: "#454548"; border.width: 1
        }
        Rectangle {
            x: 17; y: 17; width: 210; height: 210; radius: 18
            color: "#252529"
            Text {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                text: "♫"; color: card.accent; font.pixelSize: 85
            }
            Image {
                id: cover
                objectName: "lockMediaArt"
                anchors.fill: parent
                source: card.localArtwork
                sourceSize: Qt.size(1024,1024)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true; smooth: true; mipmap: true; cache: false
                visible: status === Image.Ready
                layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: MultiEffect {
                    maskEnabled: true; maskSource: coverMask
                }
            }
            Rectangle {
                id: coverMask
                anchors.fill: parent; radius: 18; visible: false; layer.enabled: true
            }
        }
        Rectangle {
            id: serviceBadge
            visible: !card.showLyrics || card.lyricStatus !== "ok"
            anchors.right: parent.right; anchors.rightMargin: 25
            y: 21
            width: service.width + 30; height: 23; radius: 5
            color: card.accent
            Text {
                id: service
                anchors.centerIn: parent
                text: card.identity || "MPV"
                textFormat: Text.PlainText
                width: Math.min(implicitWidth, 136); elide: Text.ElideRight
                color: card.ink
                font { family: ZzzStyle.body; pixelSize: 15; weight: Font.DemiBold }
            }
        }
        Text {
            visible: !card.showLyrics
            objectName: "lockMediaTitle"
            x: 247; y: 28; width: serviceBadge.x - x - 12; height: 46
            text: card.title || card.labels.unknownTitle
            textFormat: Text.PlainText
            elide: Text.ElideRight; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 24
            verticalAlignment: Text.AlignVCenter
            color: "#faf9ef"
            font { family: ZzzStyle.body; pixelSize: 36; weight: Font.DemiBold }
        }
        Text {
            visible: !card.showLyrics
            objectName: "lockMediaArtist"
            x: 249; y: 75; width: 385; height: 26
            text: card.artist || "—"; textFormat: Text.PlainText; elide: Text.ElideRight
            color: "#c4c4ca"
            font { family: ZzzStyle.body; pixelSize: 21; weight: Font.Medium }
        }
        Item {
            id: lyricsView
            objectName: "lockLyricsView"
            visible: card.showLyrics
            x: 248; y: 17; width: 387; height: 100
            readonly property bool ready: card.lyricStatus === "ok"
            Column {
                objectName: "lockLyricsLoading"
                visible: card.lyricStatus === "loading"
                y: 6; spacing: 18
                Repeater {
                    model: [210,360,290]
                    Rectangle {
                        required property int modelData
                        required property int index
                        width: modelData; height: 13; radius: 7
                        color: "#36363b"
                        Rectangle {
                            width: 84; height: parent.height; radius: 6
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: .5; color: "#4affffff" }
                                GradientStop { position: 1; color: "transparent" }
                            }
                            NumberAnimation on x {
                                running: lyricsView.visible && card.lyricStatus === "loading"
                                from: 0; to: modelData - 84
                                duration: 950; loops: Animation.Infinite
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }
            }
            Flickable {
                objectName: "lockPlainLyrics"
                visible: card.lyricStatus === "plain"
                y: 29; height: 75; width: parent.width; clip: true
                contentHeight: plain.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                onVisibleChanged: if (visible) contentY=0
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; focusPolicy: Qt.NoFocus }
                Text {
                    id: plain
                    text: card.plainLyrics; textFormat: Text.PlainText
                    width: lyricsView.width - 14; wrapMode: Text.Wrap
                    color: "#ececf0"; font { family: ZzzStyle.body; pixelSize: 18; weight: Font.Medium }
                }
            }
            SyncedLyricsView {
                objectName: "lockSyncedLyrics"
                anchors.fill: parent
                visible: lyricsView.ready
                lines: card.lyricLines
                activeLine: card.lyricIndex
                highlight: card.accent
                pixelSize: 18
                seekable: card.canSeek && card.known
                onSeek: seconds => {
                    if (seekable && card.visible) card.seekRequested(Math.min(seconds, card.duration))
                }
            }
            Text {
                visible: !lyricsView.ready && card.lyricStatus !== "loading" && card.lyricStatus !== "plain"
                y: 29; width: parent.width; height: 48
                text: card.lyricMessage
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter; textFormat: Text.PlainText
                color: card.accent; font { family: ZzzStyle.body; pixelSize: 19; weight: Font.DemiBold }
            }
        }
        Row {
            x: 249; y: 133; spacing: 6
            Text {
                objectName: "lockMediaTime"
                text: card.known ? card.timestamp(wave.fraction * card.duration) : "--:--"
                color: "#c4c4ca"
                font { family: ZzzStyle.body; pixelSize: 20; weight: Font.Medium; features: ({"tnum":1}) }
            }
            Text { text: "/"; color: "#919197"; font.pixelSize: 19 }
            Text {
                objectName: "lockMediaDuration"
                text: card.known ? card.timestamp(card.duration) : "--:--"
                color: "#c4c4ca"
                font { family: ZzzStyle.body; pixelSize: 20; weight: Font.Medium; features: ({"tnum":1}) }
            }
        }
        Item {
            id: wave
            x: 287; y: 177; width: 253; height: 44
            readonly property real fraction: !card.known ? 0 : drag.pressed && drag.epoch === card.seekEpoch
                ? drag.pending : Math.min(1, Math.max(0, card.position/card.duration))
            // Use the system track. The overlay owns input so a track change
            // during a drag cannot apply its pending position to the next song.
            StyledSlider {
                anchors.fill: parent
                configuration: StyledSlider.Configuration.Wavy
                waveFrequency: width / 30
                enabled: false
                Accessible.ignored: true
                focusPolicy: Qt.NoFocus
                showValueTooltip: false
                wavy: card.known
                animateWave: visible && card.known && card.playing
                highlightColor: card.accent
                handleColor: card.known ? card.accent : "transparent"
                trackColor: Qt.tint("#515155", Qt.rgba(card.accent.r,card.accent.g,card.accent.b,.22))
                dotColor: "#e1e1dc"
                value: wave.fraction
            }
            MouseArea {
                id: drag
                objectName: "lockMediaSeek"
                property int epoch: -1
                property real pending: 0
                anchors.fill: parent
                enabled: card.known && card.canSeek
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                preventStealing: true
                Accessible.role: Accessible.Slider
                Accessible.name: card.labels.seek
                function fractionAt(px) { return Math.min(1, Math.max(0, (px - 4)/(width - 8))) }
                onPressed: mouse => { epoch = card.seekEpoch; pending = fractionAt(mouse.x) }
                onPositionChanged: mouse => { if (pressed) pending = fractionAt(mouse.x) }
                onCanceled: epoch = -1
                onReleased: mouse => {
                    if (epoch === card.seekEpoch && enabled && card.visible)
                        card.seekRequested(fractionAt(mouse.x) * card.duration)
                    epoch = -1
                }
            }
        }
        Repeater {
            model: 4
            delegate: Button {
                id: key
                required property int index
                readonly property bool primary: index === 1
                readonly property bool lyrics: index === 3
                readonly property string glyph: primary ? (card.playing ? "pause" : "play_arrow")
                    : lyrics ? "lyrics" : index === 0 ? "skip_previous" : "skip_next"
                objectName: ["mediaKey-previous","mediaKey-play","mediaKey-next","mediaKey-lyrics"][index]
                x: [239,581,541,590][index]
                y: primary ? 113 : 176
                width: primary ? 54 : 46; height: width
                Accessible.name: primary ? (card.playing ? card.labels.pause : card.labels.play)
                    : lyrics ? (card.russian ? "Текст песни" : "Lyrics")
                    : index === 0 ? card.labels.previous : card.labels.next
                enabled: primary ? card.canToggle : lyrics || (index === 0 ? card.canPrevious : card.canNext)
                onClicked: {
                    if (primary) card.toggle()
                    else if (lyrics) { card.showLyrics = !card.showLyrics; card.lyricsToggled() }
                    else if (index === 0) card.previous()
                    else card.next()
                }
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                HoverHandler { enabled: key.enabled; cursorShape: Qt.PointingHandCursor }
                opacity: enabled ? 1 : .42
                scale: down ? .95 : hovered ? 1.035 : 1
                Behavior on scale { NumberAnimation { duration: 115; easing.type: Easing.OutCubic } }
                background: Rectangle {
                    radius: key.primary && card.playing ? 17 : height/2
                    color: key.primary ? card.accent : key.hovered ? "#353539" : "transparent"
                }
                contentItem: MaterialSymbol {
                    text: key.glyph; fill: 1; iconSize: key.primary ? 33 : 28
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: key.primary ? card.ink : key.lyrics && card.showLyrics ? card.accent : "#d9d9dc"
                }
            }
        }
    }
}
