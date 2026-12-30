import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.ii.settings

ContentPage {
    id: page
    forceWidth: true
    bottomContentPadding: 35

    function goTo(term) {
        const t = term.toLowerCase().trim()
        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                let child = rootItem.children[i]
                if (child.title && child.title.toLowerCase().includes(t)) return child
            }
            for (let i = 0; i < rootItem.children.length; i++) {
                let found = findTarget(rootItem.children[i])
                if (found) return found
            }
            return null
        }
        let target = findTarget(mainLayout)
        if (target) {
            let pos = target.mapToItem(mainLayout, 0, 0)
            page.contentY = Math.max(0, pos.y - 0)
        }
    }

    component SmallLightDarkPreferenceButton: RippleButton {
        id: smallLightDarkPreferenceButton
        required property bool dark
        property color colText: toggled ? ZzzStyle.ink : ZzzStyle.paper
        padding: 5
        Layout.fillWidth: true
        Layout.fillHeight: true
        toggled: Appearance.m3colors.darkmode === dark
        rippleEnabled: false
        colBackground: "#252528"
        buttonRadius: 28
        colBackgroundToggled: ZzzStyle.accent
        colBackgroundToggledHover: Qt.lighter(ZzzStyle.accent, 1.15)
        colBackgroundHover: ZzzStyle.controlHover
        onClicked: {
            Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --mode ${dark ? "dark" : "light"} --noswitch`]);
        }
        contentItem: Item {
            anchors.centerIn: parent
            RowLayout {
                anchors.centerIn: parent
                spacing: 9
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    iconSize: 24
                    text: dark ? "dark_mode" : "light_mode"
                    color: smallLightDarkPreferenceButton.colText
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: dark ? Translation.tr("Dark") : Translation.tr("Light")
                    font.pixelSize: 16; font.weight: Font.Black; font.italic: true
                    color: smallLightDarkPreferenceButton.colText
                }
            }
        }
    }

    ColumnLayout {
        id: mainLayout
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 16

        ContentSection {
            icon: "screenshot_monitor"
            title: Translation.tr("Wallpaper & Colors")
            shape: MaterialShape.Shape.Puffy
            Layout.fillWidth: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 9
                ColumnLayout {
                    Layout.preferredWidth: Math.max(1, (parent.width - parent.spacing) * 0.45)
                    Layout.maximumWidth: Layout.preferredWidth
                    Layout.minimumWidth: 0
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 224
                        radius: ZzzStyle.menuRadius
                        color: ZzzStyle.tile
                        clip: true
                        RoundedWallpaperPreview {
                            anchors.fill: parent
                            cornerRadius: parent.radius
                            borderInset: 0
                            artworkSource: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath)
                                ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        WallpaperAction { text: Translation.tr("Change wallpaper"); Layout.fillWidth: true; Layout.minimumWidth: 0 }
                        RippleButton {
                            Layout.preferredHeight: 38
                            Layout.preferredWidth: 38
                            buttonRadius: height / 2
                            colBackground: ZzzStyle.controlSurface
                            colBackgroundHover: ZzzStyle.controlHover
                            rippleEnabled: false
                            Accessible.name: Translation.tr("Change accent color")
                            contentItem: MaterialSymbol { text: "colorize"; iconSize: 20; color: ZzzStyle.accent; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            onClicked: SettingsExternalHandoff.detached([Directories.wallpaperSwitchScriptPath, "--noswitch", "--color"])
                            StyledToolTip { text: Translation.tr("Change accent color") }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 1
                    spacing: 9

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6
                        uniformCellSizes: true
                        SmallLightDarkPreferenceButton { dark: false }
                        SmallLightDarkPreferenceButton { dark: true }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        rowSpacing: 6
                        columnSpacing: 6

                        Repeater {
                            model: [
                                { value: "auto",               displayName: Translation.tr("Auto"),        icon: "auto_awesome" },
                                { value: "scheme-content",     displayName: Translation.tr("Content"),     icon: "image" },
                                { value: "scheme-expressive",  displayName: Translation.tr("Expressive"),  icon: "palette" },
                                { value: "scheme-fidelity",    displayName: Translation.tr("Fidelity"),    icon: "equal" },
                                { value: "scheme-fruit-salad", displayName: Translation.tr("Fruit Salad"), icon: "nutrition" },
                                { value: "scheme-monochrome",  displayName: Translation.tr("Monochrome"),  icon: "invert_colors" },
                                { value: "scheme-neutral",     displayName: Translation.tr("Neutral"),     icon: "tonality" },
                                { value: "scheme-rainbow",     displayName: Translation.tr("Rainbow"),     icon: "gradient" },
                                { value: "scheme-tonal-spot",  displayName: Translation.tr("Tonal Spot"),  icon: "lens" },
                            ]

                            delegate: Rectangle {
                                id: paletteCell
                                required property int index
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 69
                                radius: 16
                                property bool isSelected: Config.options.appearance.palette.type === modelData.value
                                property bool hovered: hoverArea.containsMouse
                                Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 130 } }
                                color: isSelected ? ZzzStyle.menuSelection : hovered ? ZzzStyle.menuHover : ZzzStyle.menuCard
                                border.width: isSelected ? 2 : 1; border.color: isSelected ? ZzzStyle.accent : ZzzStyle.menuEdge

                                // Small illustrative palette samples. Selection stays bound to
                                // the existing scheme, independently of the wallpaper accent.
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 12
                                    spacing: -3
                                    Repeater {
                                        model: [
                                            [ZzzStyle.accent, Qt.lighter(ZzzStyle.accent, 1.26), "#dededa"],
                                            ["#87ad79", "#b1c88c", "#e9ced0"],
                                            ["#a696ff", "#ffa2b0", "#ffd792"],
                                            ["#60af68", "#9fda64", "#f5e883"],
                                            ["#fa8a69", "#eec855", "#91d269"],
                                            ["#707078", "#aaabb1", "#f2f2f4"],
                                            ["#979e90", "#b3baa7", "#d5d9c9"],
                                            ["#ff8585", "#ffd464", "#7ade69", "#7abafe", "#c699ff"],
                                            ["#82c596", "#86a598", "#b3b0d7"]
                                        ][paletteCell.index]
                                        Rectangle { required property var modelData; width: 15; height: 15; radius: 8; color: modelData }
                                    }
                                }

                                StyledText {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottomMargin: 9
                                    width: parent.width - 6; horizontalAlignment: Text.AlignHCenter
                                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10; elide: Text.ElideRight
                                    text: modelData.displayName
                                    font.pixelSize: 14
                                    font.weight: Font.Black
                                    color: parent.isSelected ? ZzzStyle.accent : ZzzStyle.paper
                                }

                                MouseArea {
                                    id: hoverArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Config.options.appearance.palette.type = modelData.value
                                        Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --noswitch`])
                                    }
                                }
                            }
                        }
                    }
                }
            }

            GroupedList {
                optionsStyle: true
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "motion_mode"
                        text: Translation.tr("Transparency")
                        checked: Config.options.appearance.transparency.enable
                        onCheckedChanged: { Config.options.appearance.transparency.enable = checked; }
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "autofps_select"
                        enabled: Config.options.appearance.transparency.enable
                        text: Translation.tr("Automatic")
                        checked: Config.options.appearance.transparency.automatic
                        onCheckedChanged: { Config.options.appearance.transparency.automatic = checked; }
                    }
                }
            }
        }

        ContentSection {
            icon: "screenshot_monitor"
            title: Translation.tr("Bar & Screen")
            shape: MaterialShape.Shape.ClamShell
            Layout.fillWidth: true

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 8
                columnSpacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: barPosCol.implicitHeight + 24
                    Layout.fillHeight: true
                    radius: ZzzStyle.menuRadius
                    color: ZzzStyle.menuCard
                    border.width: 1
                    border.color: "transparent"

                    ColumnLayout {
                        id: barPosCol
                        anchors { fill: parent; margins: 12 }
                        spacing: 8

                        RowLayout {
                            spacing: 6
                            MaterialSymbol {
                                text: "swap_vert"
                                iconSize: Appearance.font.pixelSize.normal + 4
                                color: ZzzStyle.paper
                            }
                            StyledText {
                                text: Translation.tr("Bar position")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: ZzzStyle.paper
                                font.weight: Font.Black
                            }
                        }

                        ConfigSelectionArray {
                            optionsStyle: true
                            id: barPosArray
                            Layout.fillWidth: true
                            compactLabels: true
                            Layout.leftMargin: 0
                            Layout.rightMargin: 0
                            currentValue: (Config.options.bar.bottom ? 1 : 0) | (Config.options.bar.vertical ? 2 : 0)
                            onSelected: newValue => Config.selectBarPosition(newValue)
                            options: [
                                { displayName: Translation.tr("Top"), icon: "arrow_upward",   value: 0 },
                                { displayName: Translation.tr("Left"), icon: "arrow_back",     value: 2 },
                                { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: 1 },
                                { displayName: Translation.tr("Right"), icon: "arrow_forward",  value: 3 }
                            ]
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: barStyleCol.implicitHeight + 24
                    Layout.fillHeight: true
                    radius: ZzzStyle.menuRadius
                    color: ZzzStyle.menuCard
                    border.width: 1
                    border.color: "transparent"

                    ColumnLayout {
                        id: barStyleCol
                        anchors { fill: parent; margins: 12 }
                        spacing: 8

                        RowLayout {
                            spacing: 6
                            MaterialSymbol {
                                text: "settop_component"
                                iconSize: Appearance.font.pixelSize.normal + 4
                                color: ZzzStyle.paper
                            }
                            StyledText {
                                text: Translation.tr("Bar style")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: ZzzStyle.paper
                                font.weight: Font.Black
                            }
                        }

                        ConfigSelectionArray {
                            optionsStyle: true
                            id: barStyleArray
                            Layout.fillWidth: true
                            compactLabels: true
                            Layout.leftMargin: 0
                            Layout.rightMargin: 0
                            // Constrain the natural button row to the card; Flow wraps
                            // the remaining choices onto the next line when needed.
                            Layout.minimumWidth: 0
                            Layout.maximumWidth: Math.max(0, barStyleCol.width - Layout.leftMargin - Layout.rightMargin)
                            Layout.preferredWidth: Math.min(implicitWidth, Layout.maximumWidth)
                            currentValue: Config.options.bar.cornerStyle
                            onSelected: newValue => { Config.options.bar.cornerStyle = newValue; }
                            options: [
                                { displayName: Translation.tr("Hug"), icon: "line_curve", value: 0 },
                                { displayName: Translation.tr("Float"), icon: "view_day",   value: 1 },
                                { displayName: Translation.tr("Islands"), icon: "crop_3_2",   value: 2 },
                                { displayName: Translation.tr("M3"), icon: "interests",  value: 3 },
                                { displayName: Translation.tr("Frame"), icon: "border_outer", value: 4 }
                            ]
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: groupStyleCol.implicitHeight + 24
                    Layout.fillHeight: true
                    radius: ZzzStyle.menuRadius
                    color: ZzzStyle.menuCard
                    ColumnLayout {
                        id: groupStyleCol
                        anchors { fill: parent; margins: 12 }
                        spacing: 8

                        RowLayout {
                            spacing: 6
                            MaterialSymbol {
                                text: "tab_group"
                                iconSize: Appearance.font.pixelSize.normal + 4
                                color: ZzzStyle.paper
                            }
                            StyledText {
                                text: Translation.tr("Group style")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: ZzzStyle.paper
                                font.weight: Font.Black
                            }
                        }

                        ConfigSelectionArray {
                            optionsStyle: true
                            id: groupStyleArray
                            Layout.fillWidth: true
                            compactLabels: true
                            Layout.leftMargin: 0
                            Layout.rightMargin: 0
                            currentValue: Config.options.bar.borderless
                            onSelected: newValue => { Config.options.bar.borderless = newValue; }
                            options: [
                                { displayName: Translation.tr("No"),          icon: "close",         value: "transparent" },
                                { displayName: Translation.tr("Pills"),     icon: "pill",          value: "pills" },
                                { displayName: Translation.tr("Separated"), icon: "view_column_2", value: "separated" }
                            ]
                        }
                    }
                    
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: screenRoundCol.implicitHeight + 24
                    Layout.fillHeight: true
                    radius: ZzzStyle.menuRadius
                    color: ZzzStyle.menuCard

                    ColumnLayout {
                        id: screenRoundCol
                        anchors { fill: parent; margins: 12 }
                        spacing: 8

                        RowLayout {
                            spacing: 6
                            MaterialSymbol {
                                text: "rounded_corner"
                                iconSize: Appearance.font.pixelSize.normal + 4
                                color: ZzzStyle.paper
                            }
                            StyledText {
                                text: Translation.tr("Screen round corner")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: ZzzStyle.paper
                                font.weight: Font.Black
                            }
                        }

                        ConfigSelectionArray {
                            optionsStyle: true
                            id: screenRoundArray
                            Layout.fillWidth: true
                            compactLabels: true
                            Layout.leftMargin: 0
                            Layout.rightMargin: 0
                            currentValue: Config.options.appearance.fakeScreenRounding
                            onSelected: newValue => { Config.options.appearance.fakeScreenRounding = newValue; }
                            options: [
                                { displayName: Translation.tr("No"),                  icon: "close",           value: 0 },
                                { displayName: Translation.tr("Yes"),                 icon: "check",           value: 1 },
                                { displayName: Translation.tr("When not fullscreen"), icon: "fullscreen_exit", value: 2 }
                            ]
                        }
                    }
                }
            }
        }
    }
}
