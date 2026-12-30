#!/usr/bin/env bash
# Source-linked native QML check, no real shell, monitors, or user config.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$root/modules/ii/dock/DockOverlayMotion.qml" "$tmp/"
cp "$root/tests/bar-overlay-lifecycle/tst_BarOverlayLifecycle.qml" "$tmp/"
python - "$root" "$tmp" <<'PY'
from pathlib import Path
import sys
root, tmp = map(Path, sys.argv[1:])
g=(root/"GlobalStates.qml").read_text()
state = g[g.index("    readonly property bool effectiveBarOpen:"):g.index("    property bool osdVolumeOpen:")]
(tmp/"MockGlobal.qml").write_text("import QtQuick\nQtObject {\n property bool barOpen: true\n property bool screenLocked: false\n property bool launchpadOpen: false\n property bool wallpaperSelectorOpen: false\n"+state+"}\n")
for name,source in (("Horizontal","modules/ii/bar/Bar.qml"),("Vertical","modules/ii/verticalBar/VerticalBar.qml")):
    s=(root/source).read_text()
    state = s[s.index("                readonly property bool overlayMounted:"):s.index("                onOverlayMountedChanged: syncMustShow()")+len("                onOverlayMountedChanged: syncMustShow()")]
    zone=s[s.index("                exclusiveZone:"):s.index("                WlrLayershell.namespace:")].replace("exclusiveZone:","readonly property int exclusiveZone:",1)
    mask="readonly property bool inputEnabled: !overlayMounted && !globalStates.screenLocked\nreadonly property real visualOpacity: overlayCovered || globalStates.screenLocked ? 0 : 1"
    assert "item: barRoot.overlayMounted || GlobalStates.screenLocked ? null : hoverMaskRegion" in s
    assert "opacity: barRoot.overlayCovered ? 0 : 1" in s
    assert "enabled: !barRoot.overlayMounted && !GlobalStates.screenLocked" in s
    assert "active: GlobalStates.barOpen" in s
    assert "visible: GlobalStates.effectiveBarOpen" in s
    (tmp/f"Mock{name}.qml").write_text('''import QtQuick
Item {
    id: barRoot
    required property var globalStates
    required property var config
    required property var appearance
    property alias screen: barLoader.modelData
    property alias hover: hoverRegion.containsMouse
    property bool superShow: false
    QtObject { id: barLoader; property var modelData }
    QtObject { id: hoverRegion; property bool containsMouse: false }
''' + state.replace("GlobalStates", "globalStates") + "\n" + zone.replace("Config","config").replace("Appearance","appearance") + "\n" + mask + "\nComponent.onCompleted: syncMustShow()\n}\n")
s=(root/"modules/ii/bar/SystemIcons.qml").read_text()
loader=s[s.index('        Loader {\n            objectName: "notificationsIcon"'):s.index('            source: "NotificationUnreadCount.qml"')+len('            source: "NotificationUnreadCount.qml"')]
loader=loader.replace('objectName: "notificationsIcon"', 'id: notifLoader').replace('BarSystemIcons.notifications','notificationState.enabled')
(tmp/"MockNotification.qml").write_text('''import QtQuick
Item {
    property alias item: notifLoader.item
    property alias loadedWidth: notifLoader.width
    property alias loadedHeight: notifLoader.height
    property alias loaded: notifLoader.active
    property alias shown: notifLoader.visible
    property alias enabledByConfig: notificationState.enabled
    QtObject { id: notificationState; property bool enabled: false }
''' + loader.replace("Notifications","notificationState") + "\n        }\n}\n")
(tmp/"NotificationUnreadCount.qml").write_text("import QtQuick\nText { text: 'N'; font.pixelSize: 22 }\n")
PY
env -i HOME="$tmp" PATH="$PATH" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input "$tmp/tst_BarOverlayLifecycle.qml" -o -,txt
