import QtQuick

// Shared presentation for the greeter, lock surface and both Options previews.
Item {
    id: plate
    objectName: "accessClock"
    required property date now
    required property string languageCode
    required property int style
    required property real unit
    readonly property int mode: style === 0 || style === 1 ? style : 2
    readonly property var loc: Qt.locale(!languageCode || languageCode === "C" ? "en_US" : languageCode)
    readonly property bool us: loc.name === "en_US"
    readonly property int today: (now.getDay() - loc.firstDayOfWeek + 7) % 7
    readonly property bool night: now.getHours() < 6 || now.getHours() >= 18
    readonly property color ink: "#191a19"
    readonly property color mint: "#b9e7ae"
    readonly property color paper: "#f4f1e9"
    readonly property real factor: unit * 1.34
    width: art.width * factor
    height: art.height * factor
    anchors.horizontalCenter: parent.horizontalCenter
    y: mode === 0 ? 0 : 20*unit

    component Label: Text {
        color: plate.paper
        font { family: "Inter Display"; weight: Font.Black; pixelSize: 20 }
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 8
        maximumLineCount: 1
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
    }

    Item {
        id: art
        transformOrigin: Item.TopLeft
        scale: plate.factor
        width: [524, 326, 456][plate.mode]
        height: [115, 137, 106][plate.mode]

        Rectangle {
            visible: plate.mode === 0
            anchors.fill: parent
            bottomLeftRadius: 24
            bottomRightRadius: 24
            color: plate.ink
            Row {
                x: 206; y: 22; spacing: 3
                Repeater {
                    model: plate.mode === 0 ? 7 : 0
                    Rectangle {
                        required property int index
                        readonly property date day: new Date(plate.now.getFullYear(), plate.now.getMonth(),
                                                              plate.now.getDate() + index - plate.today, 12)
                        readonly property bool selected: index === plate.today
                        readonly property bool weekend: !plate.loc.weekDays.includes(day.getDay())
                        objectName: "clockDay" + index
                        width: 39; height: 71; radius: 10
                        color: selected ? plate.mint : "transparent"
                        Label {
                            x: 2; y: 6; width: 35; height: 22
                            text: parent.day.toLocaleDateString(plate.loc, "ddd").toUpperCase()
                            color: parent.selected ? plate.ink : parent.weekend ? plate.mint : "#bcbcb5"
                            font.pixelSize: 13
                        }
                        Label {
                            width: 39; y: 27; height: 33
                            text: parent.day.toLocaleDateString(plate.loc, "dd")
                            color: parent.selected ? plate.ink : parent.weekend ? plate.mint : plate.paper
                            font.pixelSize: 24
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: plate.mode === 1
            x: 6; y: 8; width: 308; height: 107; radius: 22
            rotation: -3
            color: plate.mint
            border.width: 5; border.color: plate.ink
            Rectangle {
                x: 42; y: 85; width: 274; height: 40; radius: 10
                rotation: 3; color: plate.ink
            }
        }

        Item {
            visible: plate.mode === 2
            anchors.fill: parent
            Rectangle {
                x: 12; y: 5; width: parent.width-12; height: 96; radius: 48
                color: plate.ink; border.color: "#080908"; border.width: 4
                Rectangle {
                    anchors.fill: parent; anchors.margins: 5; radius: 42
                    color: "transparent"; border.color: "#50524d"
                }
            }
            Rectangle {
                width: 106; height: 106; radius: 53; color: "#101110"
                Rectangle {
                    anchors.fill: parent; anchors.margins: 6; radius: 47
                    color: plate.mint; border.width: 3; border.color: "#43483f"
                    Rectangle {
                        anchors.centerIn: parent
                        width: plate.night ? 52 : 32; height: width; radius: width/2
                        color: plate.ink
                        Rectangle {
                            visible: plate.night
                            width: 45; height: 45; radius: width/2
                            x: 14; y: -7; color: plate.mint
                        }
                    }
                    Repeater {
                        model: plate.night ? 0 : 8
                        Item {
                            required property int index
                            anchors.centerIn: parent
                            rotation: index * 45
                            Rectangle { x: -3; y: -33; width: 6; height: 12; radius: 3; color: plate.ink }
                        }
                    }
                }
            }
            Label {
                x: 300; y: 21; width: 133; height: 25
                text: plate.now.toLocaleDateString(plate.loc, "dddd").toUpperCase()
                color: plate.mint; font.pixelSize: 15; font.letterSpacing: 1
            }
        }

        Label {
            objectName: "accessTime"
            x: [14, 18, 115][plate.mode]; y: [3, 5, 15][plate.mode]
            width: [178, 281, 162][plate.mode]; height: [79, 91, 73][plate.mode]
            rotation: plate.mode === 1 ? -3 : 0
            readonly property string formatted: plate.now.toLocaleTimeString(plate.loc, Locale.ShortFormat)
            textFormat: plate.us ? Text.StyledText : Text.PlainText
            text: plate.us ? formatted.replace(/\s+(AM|PM)$/, " <font size='-2'>$1</font>") : formatted
            color: plate.mode === 1 ? plate.ink : plate.paper
            font.pixelSize: [61, 83, 54][plate.mode]
            font.italic: plate.mode !== 2
            font.letterSpacing: -1.5
        }
        Label {
            objectName: "accessDate"
            x: [14, 57, 294][plate.mode]; y: [75, 91, 43][plate.mode]
            width: [178, 255, 139][plate.mode]; height: [25, 41, 32][plate.mode]
            text: plate.mode === 0
                ? plate.loc.standaloneMonthName(plate.now.getMonth()) + " " + plate.now.toLocaleDateString(plate.loc, "yyyy")
                : plate.now.toLocaleDateString(plate.loc, (plate.mode === 1 ? "ddd, " : "") + (plate.us ? "MMMM d" : "d MMMM"))
            font.capitalization: plate.mode === 2 ? Font.MixedCase : Font.AllUppercase
            color: plate.mode === 0 ? plate.mint : plate.paper
            font.pixelSize: [15, 19, 21][plate.mode]
            font.letterSpacing: plate.mode === 0 ? 1 : 0
        }
    }
}
