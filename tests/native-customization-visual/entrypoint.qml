import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

ShellRoot {
    FloatingWindow {
        id: panel
        visible: true
        implicitWidth: 900
        implicitHeight: 230
        color: "#242426"
        Rectangle {
            id: visualPlate
            anchors.fill: parent
            color: "#242426"
        Row {
            anchors.centerIn: parent
            spacing: 26
            NotificationAppIcon { id: low; implicitSize: 64; summary: "Низкий заряд"; appName: "Shell"; urgency: NotificationUrgency.Critical }
            NotificationAppIcon { id: critical; implicitSize: 64; summary: "Critically low battery"; appName: "Shell"; urgency: NotificationUrgency.Critical }
            NotificationAppIcon { id: avatar; implicitSize: 64; image: "file:///tmp/qa/avatar.png"; appName: "Synthetic App" }
            NotificationAppIcon { id: fallback; implicitSize: 64; image: "file:///tmp/qa/does-not-exist.png"; appName: "Synthetic App" }
            NotificationAppIcon { id: unresolved; implicitSize: 64; appIcon: "missing-icon-qa-zzzzz"; appName: "Unknown test app"; summary: "Скриншот" }
            StyledToolTipContent { id: pearl; width: implicitWidth; height: implicitHeight; text: "ChatGPT"; shown: true; surfaceColor: "#fae4e2df"; labelColor: "#131412"; edgeColor: "transparent" }
        }
        }
    }
    Timer {
        id: qa; interval: 250; repeat: true; running: true
        property int ticks: 0
        function check(label, ok) { console.log("QA_CHECK", label, ok ? "PASS" : "FAIL"); if (!ok) { Qt.quit(); return false } return true }
        onTriggered: {
            if (++ticks > 80) { console.log("QA_TIMEOUT", avatar.avatarReady, fallback.applicationIconReady, fallback.resolvedIconSource); Qt.quit(); return }
            if (!Config.ready || !avatar.avatarReady || !fallback.applicationIconReady) return
            if (!check("avatar-over-app", avatar.avatarReady && avatar.applicationIconReady)) return
            if (!check("invalid-avatar-falls-back-to-verified-desktop-app", !fallback.avatarReady && fallback.applicationIconReady && fallback.resolvedIconSource.length > 0)) return
            if (!check("unknown-app-uses-material", !unresolved.avatarReady && !unresolved.applicationIconReady && unresolved.resolvedIconSource === "")) return
            if (!check("battery-low-and-critical-colors", low.batterySeverity === 1 && critical.batterySeverity === 2 && String(low.color) === "#ffcb76" && String(critical.color) === "#ff7777")) return
            for (const [summary, expected] of [["reboot", "restart_alt"], ["Configuration reloaded", "reset_wrench"], ["Конфигурация перезагружена", "reset_wrench"], ["Скриншот", "screenshot_monitor"], ["Низкий заряд", "power"], ["time", "schedule"], ["Файл скопирован", "folder_copy"], ["Запись экрана", "screen_record"], ["Music", "queue_music"], ["обычное сообщение", "chat"]]) {
                if (!check("semantic-" + expected, NotificationUtils.findSuitableMaterialSymbol(summary) === expected)) return
            }
            const old = Config.options.tray.showItemId;
            Config.options.tray.showItemId = false;
            if (!check("tooltip-actual-chromium-title", TrayService.getTooltipForItem({tooltipTitle:"ChatGPT",title:"chrome_status_icon",id:"chrome_status_icon_1"}) === "ChatGPT")) return
            if (!check("tooltip-generic-fallback", TrayService.getTooltipForItem({tooltipTitle:"",title:"chrome_status_icon",id:"chrome_status_icon_1"}) === Translation.tr("System tray"))) return
            if (!check("tooltip-preserves-description", TrayService.getTooltipForItem({tooltipTitle:"App",tooltipDescription:"Playing",title:"",id:"test"}) === "App • Playing")) return
            Config.options.tray.showItemId = true;
            if (!check("explicit-id-option-preserved", TrayService.getTooltipForItem({tooltipTitle:"App",title:"",id:"test"}) === "App\n[test]")) return
            Config.options.tray.showItemId = old;
            if (!check("group-app-icon-fallback", Notifications.groupsForList([{appName:"Test",appIcon:"",time:1},{appName:"Test",appIcon:"test-symbol",time:2}]).Test.appIcon === "test-symbol")) return
            console.log("QA_PASS_NATIVE_VISUALS"); running = false
            visualPlate.grabToImage(result => { result.saveToFile("/tmp/qa/visual.png"); quitTimer.start() })
        }
    }
    Timer { id: quitTimer; interval: 1000; repeat: false; onTriggered: Qt.quit() }
}
