pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import Quickshell
import QtQuick
import Quickshell.Io

/**
 * - Eases fuzzy searching for applications by name
 * - Guesses icon name for window class name
 */
Singleton {
    id: root
    property var alternateIcons: ({})
    Process {
        id: lookup
        command: ["python3", Quickshell.shellPath("scripts/app-icons.py"), "syncsound", "kitty"].concat(
            DesktopEntries.applications.values.map(a => a.icon || a.id).filter(n => n && !n.startsWith("/") && !Quickshell.iconPath(n, true)))
        onCommandChanged: refresh.restart()
        stdout: StdioCollector {
            onStreamFinished: if (text.trim()) root.alternateIcons = JSON.parse(text)
        }
    }
    Timer {
        id: refresh
        interval: 150
        running: true
        onTriggered: if (lookup.running) restart(); else lookup.running = true
    }
    function iconSource(name, id = "") {
        for (const n of [name, id]) {
            if (!n) continue
            if (n.startsWith("/")) return "file://" + n
            if (n.startsWith("file:")) return n
            const path = Quickshell.iconPath(n, true) || alternateIcons[n]
            if (path) return path
        }
        return ""
    }
    function windowIcon(cls) {
        if (cls && /^kitty(-dropterm)?$/i.test(cls))
            return iconSource("kitty") || Quickshell.iconPath("utilities-terminal")
        if (cls && /(^|[.])syncsound$/i.test(cls))
            return iconSource("syncsound") || Quickshell.iconPath("audio-x-generic")
        return iconSource(guessIcon(cls), cls) || Quickshell.iconPath("image-missing")
    }
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
        "org.telegram.desktop": "/usr/share/icons/hicolor/64x64/apps/org.telegram.desktop.png",
        "com.kobollt.meowsic": Quickshell.env("HOME") + "/.local/share/icons/hicolor/scalable/actions/kobollt-mp-circle.png",
    })
    property var regexSubstitutions: [
        {
            "regex": /^steam_app_(\d+)$/,
            "replace": "steam_icon_$1"
        },
        {
            "regex": /Minecraft.*/,
            "replace": "minecraft"
        },
        {
            "regex": /.*polkit.*/,
            "replace": "system-lock-screen"
        },
        {
            "regex": /gcr.prompter/,
            "replace": "system-lock-screen"
        }
    ]

    // Deduped list to fix double icons
    readonly property list<DesktopEntry> list: Array.from(DesktopEntries.applications.values)
        .filter((app, index, self) => 
            index === self.findIndex((t) => (
                t.id === app.id
            ))
    )
    
    readonly property var preppedNames: list.map(a => ({
        name: Fuzzy.prepare(`${a.name} `),
        entry: a
    }))

    readonly property var preppedIcons: list.map(a => ({
        name: Fuzzy.prepare(`${a.icon} `),
        entry: a
    }))

    function fuzzyQuery(search: string): var { // Idk why list<DesktopEntry> doesn't work
        if (root.sloppySearch) {
            const results = list.map(obj => ({
                entry: obj,
                score: Levendist.computeScore(obj.name.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, preppedNames, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        return (Quickshell.iconPath(iconName, true).length > 0) 
            && !iconName.includes("image-missing");
    }

    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }

    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }

    function getUndescoreToKebabAppName(str) {
        return str.toLowerCase().replace(/_/g, "-");
    }

    function guessIcon(str) {
        if (!str || str.length == 0) {
            return "image-missing";
        }

        // Desktop entry lookup
        const entry = DesktopEntries.byId(str);
        if (entry) {
            if (iconExists(entry.icon)) {
                return entry.icon;
            }
        } 

        // Normal substitutions
        if (substitutions[str]) {
            if (iconExists(substitutions[str])) return substitutions[str];
        }
        if (substitutions[str.toLowerCase()]) {
            console.debug("DEBUG qml: GUESS ICON SUBSTITUTION LOWER:", str.toLowerCase(), "->", substitutions[str.toLowerCase()]);
            if (iconExists(substitutions[str.toLowerCase()])) return substitutions[str.toLowerCase()];
        }

        // Regex substitutions
        for (let i = 0; i < regexSubstitutions.length; i++) {
            const substitution = regexSubstitutions[i];
            const replacedName = str.replace(substitution.regex, substitution.replace);
            if (replacedName != str && iconExists(replacedName)) {
                return replacedName;
            }
        }

        // Icon exists -> return as is
        if (iconExists(str)) {
            return str;
        }

        // Simple guesses
        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;

        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) {
            return reverseDomainNameAppName;
        }

        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;

        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;

        const undescoreToKebabGuess = getUndescoreToKebabAppName(str);
        if (iconExists(undescoreToKebabGuess)) return undescoreToKebabGuess;

        // Fuzzy search in icons
        const iconSearchResults = Fuzzy.go(str, preppedIcons, { all: true, key: "name" }).map(r => r.obj.entry);
        if (iconSearchResults.length > 0) {
            const guess = iconSearchResults[0].icon;
            if (iconExists(guess)) {
                return guess;
            }
        }

        // Fuzzy search in names
        const nameSearchResults = root.fuzzyQuery(str);
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon;
            if (iconExists(guess)) {
                return guess;
            }
        }

        // Heuristic lookup
        const heuristicEntry = DesktopEntries.heuristicLookup(str);
        if (heuristicEntry && iconExists(heuristicEntry.icon)) {
            return heuristicEntry.icon;
        }

        return "application-x-executable";
    }
}
