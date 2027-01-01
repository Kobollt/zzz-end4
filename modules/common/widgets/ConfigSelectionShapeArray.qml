import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Flow {
    id: root
    Layout.fillWidth: true
    spacing: 2

    property bool optionsStyle: false
    property list<string> options: []
    property var currentValue: null
    property color shapeColor: Appearance.colors.colPrimaryContainer
    property color backgroundColor: Appearance.colors.colLayer1

    property int delegateRevision: 0

    signal selected(var newValue)

    function getShape(name) {
        switch (name) {
            case "Circle":        return MaterialShape.Shape.Circle
            case "Square":        return MaterialShape.Shape.Square
            case "Slanted":       return MaterialShape.Shape.Slanted
            case "Arch":          return MaterialShape.Shape.Arch
            case "Fan":           return MaterialShape.Shape.Fan
            case "Arrow":         return MaterialShape.Shape.Arrow
            case "SemiCircle":    return MaterialShape.Shape.SemiCircle
            case "Oval":          return MaterialShape.Shape.Oval
            case "Pill":          return MaterialShape.Shape.Pill
            case "Triangle":      return MaterialShape.Shape.Triangle
            case "Diamond":       return MaterialShape.Shape.Diamond
            case "ClamShell":     return MaterialShape.Shape.ClamShell
            case "Pentagon":      return MaterialShape.Shape.Pentagon
            case "Gem":           return MaterialShape.Shape.Gem
            case "Sunny":         return MaterialShape.Shape.Sunny
            case "VerySunny":     return MaterialShape.Shape.VerySunny
            case "Cookie4Sided":  return MaterialShape.Shape.Cookie4Sided
            case "Cookie6Sided":  return MaterialShape.Shape.Cookie6Sided
            case "Cookie7Sided":  return MaterialShape.Shape.Cookie7Sided
            case "Cookie9Sided":  return MaterialShape.Shape.Cookie9Sided
            case "Cookie12Sided": return MaterialShape.Shape.Cookie12Sided
            case "Ghostish":      return MaterialShape.Shape.Ghostish
            case "Clover4Leaf":   return MaterialShape.Shape.Clover4Leaf
            case "Clover8Leaf":   return MaterialShape.Shape.Clover8Leaf
            case "Burst":         return MaterialShape.Shape.Burst
            case "SoftBurst":     return MaterialShape.Shape.SoftBurst
            case "Boom":          return MaterialShape.Shape.Boom
            case "SoftBoom":      return MaterialShape.Shape.SoftBoom
            case "Flower":        return MaterialShape.Shape.Flower
            case "Puffy":         return MaterialShape.Shape.Puffy
            case "PuffyDiamond":  return MaterialShape.Shape.PuffyDiamond
            case "PixelCircle":   return MaterialShape.Shape.PixelCircle
            case "PixelTriangle": return MaterialShape.Shape.PixelTriangle
            case "Bun":           return MaterialShape.Shape.Bun
            case "Heart":         return MaterialShape.Shape.Heart
            default:              return MaterialShape.Shape.Cookie4Sided
        }
    }

    Repeater {
        id: choices
        model: root.options
        onItemAdded: root.delegateRevision++
        onItemRemoved: root.delegateRevision++
        delegate: GroupButton {
            id: shapeButton
            required property string modelData
            required property int index

            readonly property Item previousChoice: { const revision = root.delegateRevision; return choices.itemAt(index - 1) }
            readonly property Item nextChoice: { const revision = root.delegateRevision; return choices.itemAt(index + 1) }
            readonly property bool leftmost: !previousChoice || previousChoice.y !== y
            readonly property bool rightmost: !nextChoice || nextChoice.y !== y

            bounce: false
            enableImplicitWidthAnimation: false
            enableImplicitHeightAnimation: false
            toggled: root.currentValue === modelData
            leftRadius: (toggled || leftmost) ? (height / 2) : Appearance.rounding.unsharpenmore
            rightRadius: (toggled || rightmost) ? (height / 2) : Appearance.rounding.unsharpenmore
            horizontalPadding: 12
            verticalPadding: 8
            colBackground: root.optionsStyle ? ZzzStyle.options.controlSurface : Appearance.colors.colSecondaryContainer
            colBackgroundHover: root.optionsStyle ? ZzzStyle.options.controlHover : Appearance.colors.colSecondaryContainerHover
            colBackgroundActive: root.optionsStyle ? ZzzStyle.options.controlPressed : Appearance.colors.colSecondaryContainerActive
            colBackgroundToggled: root.optionsStyle ? ZzzStyle.options.accent : Appearance.colors.colPrimary
            colBackgroundToggledHover: root.optionsStyle ? Qt.lighter(ZzzStyle.options.accent, 1.10) : Appearance.colors.colPrimaryHover
            colBackgroundToggledActive: root.optionsStyle ? Qt.darker(ZzzStyle.options.accent, 1.10) : Appearance.colors.colPrimaryActive


            contentItem: MaterialShape {
                staticGeometry: true
                implicitSize: Appearance.font.pixelSize.larger
                shape: root.getShape(shapeButton.modelData)
                color: shapeButton.toggled
                    ? (root.optionsStyle ? ZzzStyle.options.ink : Appearance.colors.colOnPrimary)
                    : (root.optionsStyle ? ZzzStyle.options.paper : root.shapeColor)
                Behavior on color {
                    ColorAnimation { duration: 180 }
                }
            }

            onClicked: root.selected(shapeButton.modelData)
        }
    }
}