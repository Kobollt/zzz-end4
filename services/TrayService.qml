pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Io

Singleton {
    id: root

    // SyncSound can outlive a restarted StatusNotifierWatcher. Re-register
    // only its existing, verified D-Bus item once as this shell starts.
    Timer {
        interval: 650
        running: true
        repeat: false
        onTriggered: syncsoundTrayRecovery.running = true
    }
    Process {
        id: syncsoundTrayRecovery
        command: ["python3", Quickshell.shellPath("scripts/syncsound-tray-recover.py")]
    }

    property bool smartTray: Config.options.tray.filterPassive
    property list<var> itemsInUserList: SystemTray.items.values.filter(i => (Config.options.tray.pinnedItems.includes(i.id) && (!smartTray || i.status !== Status.Passive)))
    property list<var> itemsNotInUserList: SystemTray.items.values.filter(i => (!Config.options.tray.pinnedItems.includes(i.id) && (!smartTray || i.status !== Status.Passive)))

    property bool invertPins: Config.options.tray.invertPinnedItems
    property list<var> pinnedItems: invertPins ? itemsNotInUserList : itemsInUserList
    property list<var> unpinnedItems: invertPins ? itemsInUserList : itemsNotInUserList

    function readableTrayLabel(value) {
        if (typeof value !== "string") return "";
        const name = value.trim();
        if (!name || name.length > 512 || /[\x00-\x1f\x7f]/.test(name)) return "";
        if (/^(statusnotifieritem|status_notifier_item|(?:chrome|chromium)_status_icon.*)$/i.test(name)) return "";
        return name;
    }

    function getTooltipForItem(item) {
        if (!item) return "";
        let result = readableTrayLabel(item.tooltipTitle) || readableTrayLabel(item.title)
            || readableTrayLabel(item.id) || Translation.tr("System tray");
        const description = String(item.tooltipDescription ?? "").trim();
        // Preserve the existing description and explicit Show item ID option.
        if (description && description.length <= 512 && description !== result) result += " • " + description;
        if (Config.options.tray.showItemId && item.id) result += "\n[" + item.id + "]";
        return result;
    }

    // Pinning
    function pin(itemId) {
        var pins = Config.options.tray.pinnedItems;
        if (pins.includes(itemId)) return;
        Config.options.tray.pinnedItems.push(itemId);
    }
    function unpin(itemId) {
        Config.options.tray.pinnedItems = Config.options.tray.pinnedItems.filter(id => id !== itemId);
    }
    function isPinned(itemId) {
        for (var i = 0; i < root.pinnedItems.length; i++) {
            if (root.pinnedItems[i].id === itemId)
                return true;
        }
        return false;
    }

    function togglePin(itemId) {
        var pins = Config.options.tray.pinnedItems;
        if (pins.includes(itemId)) {
            unpin(itemId)
        } else {
            pin(itemId)
        }
    }

}
