import qs.modules.common
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.services

MaterialShape { // App icon
    id: root
    property var appIcon: ""
    property string appName: ""
    property var summary: ""
    property var urgency: NotificationUrgency.Normal
    property bool isUrgent: urgency === NotificationUrgency.Critical
    property var image: ""
    property real materialIconScale: 0.57
    property real appIconScale: 0.8
    property real smallAppIconScale: 0.49
    property real materialIconSize: implicitSize * materialIconScale
    property real appIconSize: implicitSize * appIconScale
    property real smallAppIconSize: implicitSize * smallAppIconScale

    implicitSize: 38 * scale
    readonly property int batterySeverity: NotificationUtils.batterySeverity(summary, appName)
    readonly property color foregroundColor: batterySeverity === 2 ? "#472426" : batterySeverity === 1 ? "#493a25"
        : isUrgent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
    // Stable shape on rebind instead of a different critical badge per paint.
    shape: isUrgent ? (batterySeverity === 2 || (String(summary).length % 2 === 1)
        ? MaterialShape.Shape.SoftBurst : MaterialShape.Shape.VerySunny) : MaterialShape.Shape.Circle
    color: batterySeverity === 2 ? "#ff7777" : batterySeverity === 1 ? "#ffcb76"
        : isUrgent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer

    function iconForDesktopEntry(value) {
        if (typeof value !== "string" || !value.trim() || value.length > 256) return "";
        const name = value.trim();
        const lower = name.toLowerCase();
        const entry = DesktopEntries.applications.values.find(app =>
            String(app.id).toLowerCase().replace(/\.desktop$/, "") === lower.replace(/\.desktop$/, "")
                || String(app.name).toLowerCase() === lower);
        if (entry) return AppSearch.iconSource(entry.icon, entry.id);
        // A notification appName is not a file path; only a valid theme-name fallback.
        return /^[a-zA-Z0-9._-]+$/.test(name) ? AppSearch.iconSource(name, lower) : "";
    }
    function resolveIcon() {
        const provided = String(root.appIcon ?? "");
        if (provided) {
            const direct = AppSearch.iconSource(provided);
            if (direct) return direct;
            const desktop = iconForDesktopEntry(provided);
            if (desktop) return desktop;
        }
        return iconForDesktopEntry(root.appName);
    }
    readonly property string resolvedIconSource: resolveIcon()
    readonly property bool avatarReady: notifImageLoader.item?.imageReady ?? false
    readonly property bool applicationIconReady: appIconLoader.item?.status === Image.Ready

    Loader {
        id: materialSymbolLoader
        active: !root.avatarReady && !root.applicationIconReady
        anchors.fill: parent
        sourceComponent: MaterialSymbol {
            text: {
                const defaultIcon = NotificationUtils.findSuitableMaterialSymbol("")
                const guessedIcon = NotificationUtils.findSuitableMaterialSymbol(root.summary)
                return (root.urgency == NotificationUrgency.Critical && guessedIcon === defaultIcon) ?
                    "priority_high" : guessedIcon
            }
            anchors.fill: parent
            color: root.foregroundColor
            iconSize: root.materialIconSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    Loader {
        id: appIconLoader
        active: root.resolvedIconSource !== ""
        visible: root.applicationIconReady && !root.avatarReady
        anchors.centerIn: parent
        sourceComponent: IconImage {
            id: appIconImage
            implicitSize: root.appIconSize
            asynchronous: true
            source: root.resolvedIconSource
        }
    }
    Loader {
        id: notifImageLoader
        active: !!root.image
        visible: root.avatarReady
        anchors.fill: parent
        sourceComponent: Item {
            anchors.fill: parent
            readonly property bool imageReady: notifImage.status === Image.Ready
            Image {
                id: notifImage
                anchors.fill: parent
                readonly property int size: parent.width

                source: root.image
                fillMode: Image.PreserveAspectCrop
                cache: false
                antialiasing: true
                asynchronous: true

                width: size
                height: size
                sourceSize.width: size
                sourceSize.height: size

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: notifImage.size
                        height: notifImage.size
                        radius: Appearance.rounding.full
                    }
                }
            }
            Loader {
                id: notifImageAppIconLoader
                active: root.applicationIconReady
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                sourceComponent: IconImage {
                    implicitSize: root.smallAppIconSize
                    asynchronous: true
                    source: root.resolvedIconSource
                }
            }
        }
    }
}