pragma Singleton
import Quickshell

Singleton {
    id: root
    /**
     * @param { string } summary 
     * @returns { string }
     */
    function findSuitableMaterialSymbol(summary = "") {
        const defaultType = 'chat';
        const lower = String(summary ?? "").slice(0, 4096).toLowerCase();
        // Match native system notification semantics, including Russian alerts.
        if (lower.includes("configuration reloaded") || lower.includes("конфигурация перезагружена")) return "reset_wrench";
        const rules = [
            ["restart_alt", ["reboot", "перезагруз"]],
            ["screen_record", ["record", "запись"]],
            ["power", ["battery", "power", "заряд", "питан", "батаре"]],
            ["screenshot_monitor", ["screenshot", "скриншот", "снимок"]],
            ["waving_hand", ["welcome", "добро пожаловать"]],
            ["schedule", ["time", "время"]],
            ["download", ["installed", "установлен"]],
            ["question_mark", ["unable", "couldn't", "не удалось", "невозможно"]],
            ["reset_wrench", ["config", "конфиг"]],
            ["update", ["update", "обновлен"]],
            ["neurology", ["ai response", "ответ ии"]],
            ["settings", ["control", "управлен"]],
            ["compare", ["upsca", "апскейл"]],
            ["queue_music", ["music", "музык"]],
            ["deployed_code_update", ["install", "установк"]],
            ["keyboard_alt", ["input", "preedit", "ввод", "предредактирован"]]
        ];
        for (const [type, keywords] of rules)
            if (keywords.some(keyword => lower.includes(keyword))) return type;
        if (lower.startsWith("file") || lower.startsWith("файл")) return "folder_copy";
        return defaultType;
    }

    // Presentation only; keeps existing threshold, urgency, audio and suspend policies.
    function batterySeverity(summary, appName) {
        if (String(appName ?? "").toLowerCase() !== "shell") return 0;
        const text = String(summary ?? "").trim().toLowerCase();
        if (text === "critically low battery" || text === "критически низкий заряд") return 2;
        if (text === "low battery" || text === "низкий заряд") return 1;
        return 0;
    }

    /**
     * @param { number | string | Date } timestamp 
     * @returns { string }
     */
    function getFriendlyNotifTimeString(timestamp) {
        if (!timestamp) return '';
        const messageTime = new Date(timestamp);
        const now = new Date();
        const diffMs = now.getTime() - messageTime.getTime();

        // Less than 1 minute
        if (diffMs < 60000)
            return 'Now';

        // Same day - show relative time
        if (messageTime.toDateString() === now.toDateString()) {
            const diffMinutes = Math.floor(diffMs / 60000);
            const diffHours = Math.floor(diffMs / 3600000);

            if (diffHours > 0) {
                return `${diffHours}h`;
            } else {
                return `${diffMinutes}m`;
            }
        }

        // Yesterday
        if (messageTime.toDateString() === new Date(now.getTime() - 86400000).toDateString())
            return 'Yesterday';

        // Older dates
        return Qt.formatDateTime(messageTime, "MMMM dd");
    }

    function processNotificationBody(body, appName) {
        let processedBody = body
        
        // Clean Chromium-based browsers notifications - remove first line
        if (appName) {
            const lowerApp = appName.toLowerCase()
            const chromiumBrowsers = [
                "brave", "chrome", "chromium", "vivaldi", "opera", "microsoft edge"
            ]

            if (chromiumBrowsers.some(name => lowerApp.includes(name))) {
                const lines = body.split('\n\n')

                if (lines.length > 1 && lines[0].startsWith('<a')) {
                    processedBody = lines.slice(1).join('\n\n')
                }
            }
        }

        processedBody = processedBody.replace(/<img/gi, '\n\n<img');
        
        return processedBody
    }
}
