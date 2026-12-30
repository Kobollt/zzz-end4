import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.QsWindow.window?.screen)
    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel

    property string activeWindowAddress: `0x${activeWindow?.HyprlandToplevel?.address}`
    property bool focusingThisMonitor: HyprlandData.activeWorkspace?.monitor == monitor?.name
    property var biggestWindow: HyprlandData.biggestWindowForWorkspace(HyprlandData.monitors[root.monitor?.id]?.activeWorkspace.id)

    // Get the window to display for this specific monitor's workspace
    function getDisplayWindow() {
        // Return biggest window for this monitor's workspace
        return root.biggestWindow;
    }

    // Function to extract a useful title from the window title
    function extractTitle(windowClass, fullTitle) {
        if (!fullTitle) return "";

        // For code editors - extract filename (first part before " - ")
        if (windowClass === "code") {
            // Match everything before " - " separator
            const codeMatch = fullTitle.match(/^([^ ]+(?:-[^ ]+)*)/);
            if (codeMatch) return codeMatch[1].trim();
        }

        // For browsers - search for keywords in title (case-insensitive)
        const browserKeywords = ["YouTube", "ChatGPT", "DeepSeek", "GitHub", "Google", "Reddit", "Twitter", "Facebook", "VK", "Telegram", "Wikipedia", "Stack Overflow", "Amazon", "Netflix", "Spotify", "Discord", "WhatsApp", "Slack", "Twitch"];

        const lowerTitle = fullTitle.toLowerCase();
        for (let i = 0; i < browserKeywords.length; i++) {
            if (lowerTitle.includes(browserKeywords[i].toLowerCase())) {
                return browserKeywords[i];
            }
        }

        // For other apps - try to get first part before dash or em dash
        const genericMatch = fullTitle.match(/^([^-\u2014]+)/);
        if (genericMatch) return genericMatch[1].trim();

        return fullTitle;
    }

    function truncateText(text, maxLength) {
        if (!text) return "";
        if (text.length <= maxLength) return text;
        return text.slice(0, maxLength - 2).trim() + "..";
    }

    property bool vertical: Config.options.bar.vertical
    readonly property real length: Math.min(vertical ? 162 : 360, colLayout.implicitWidth)
    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : length
    implicitHeight: vertical ? length : colLayout.implicitHeight

    ColumnLayout {
        id: colLayout
        anchors.centerIn: parent
        width: root.vertical ? root.height : root.width
        rotation: root.vertical ? (Config.options.bar.bottom ? 90 : -90) : 0
        spacing: -4

        StyledText {
            Layout.fillWidth: true
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            elide: Text.ElideRight
            text: root.biggestWindow ?
                root.biggestWindow.class :
                Translation.tr("Desktop")

        }

        StyledText {
            Layout.fillWidth: true
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer0
            elide: Text.ElideRight
            text: root.biggestWindow ?
                root.truncateText(root.extractTitle(root.biggestWindow.class, root.biggestWindow.title), 50) :
                `${Translation.tr("Workspace")} ${monitor?.activeWorkspace?.id ?? 1}`
        }

    }

}
