pragma Singleton

import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."

Singleton {
    id: root

    property string query: ""
    
    // Cache for video metadata (videoId -> {title, artist})
    property var videoMetaCache: ({})
    // Cache for playlist metadata (url -> {title, uploader})
    property var playlistMetaCache: ({})
    // Placeholder text while loading
    property string loadingText: "Loading..."
    property string loadingPlaylistText: "Loading playlist..."

    // Parse URL and detect type
    function parseUrl(url) {
        if (!url) return { type: "unknown", isYouTube: false, isPinterest: false, hasPlaylist: false, videoId: "", cleanUrl: "" };
        
        const match = url.match(/^(?:https?:\/\/)?(?:[a-z0-9-]+\.)*(youtube\.com|youtu\.be|pinterest\.com|pin\.it)\/[^\s]+$/i)
        if (!match) return { type: "unknown" }
        if (!/^https?:/i.test(url)) url = "https://" + url
        const isYouTube = /^you/i.test(match[1])
        const isPinterest = !isYouTube
        
        if (!isYouTube && !isPinterest) {
            return { type: "unknown", isYouTube: false, isPinterest: false, hasPlaylist: false, videoId: "", cleanUrl: "" };
        }
        
        if (isPinterest) {
            return { type: "pinterest", isYouTube: false, isPinterest: true, hasPlaylist: false, videoId: "", cleanUrl: url };
        }
        
        // YouTube parsing
        const hasPlaylist = url.includes("&list=") || url.includes("?list=");
        
        // Extract video ID
        let videoId = "";
        const vMatch = url.match(/(?:[?&]v=|youtu\.be\/|\/shorts\/)([\w-]{11})(?:[?&#/]|$)/);
        if (vMatch) {
            videoId = vMatch[1];
        }
        
        // Create clean URL (without playlist) for single video
        const cleanUrl = videoId ? "https://www.youtube.com/watch?v=" + videoId : url;
        
        return { 
            type: "youtube", 
            isYouTube: true, 
            isPinterest: false, 
            hasPlaylist: hasPlaylist, 
            videoId: videoId, 
            cleanUrl: cleanUrl,
            originalUrl: url
        };
    }

    // Async fetch video metadata using oEmbed API
    function fetchVideoMetadataAsync(videoId, callback) {
        if (!videoId) {
            callback({ title: "Unknown", artist: "" });
            return;
        }
        
        // Check cache first
        if (root.videoMetaCache[videoId]) {
            callback(root.videoMetaCache[videoId]);
            return;
        }
        
        const oembedUrl = "https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=" + videoId + "&format=json";
        
        const xhr = new XMLHttpRequest();
        xhr.open("GET", oembedUrl, true); // Async request
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        const data = JSON.parse(xhr.responseText);
                        const metadata = { 
                            title: data.title || "Unknown", 
                            artist: data.author_name || "" 
                        };
                        // Cache the result
                        root.videoMetaCache[videoId] = metadata;
                        callback(metadata);
                    } catch (e) {
                        callback({ title: "Unknown", artist: "" });
                    }
                } else {
                    callback({ title: "Unknown", artist: "" });
                }
            }
        };
        xhr.send();
    }

    // Async fetch Pinterest metadata
    function fetchPinterestMetadataAsync(url, callback) {
        if (!url) {
            callback({ title: "Pinterest Pin" });
            return;
        }
        
        // Extract pin ID from URL
        const pinMatch = url.match(/\/(?:pin|p\.pin)\/[^/]*\/(\d+)|\/pin\/(\d+)/);
        const pinId = pinMatch ? (pinMatch[1] || pinMatch[2]) : "";
        
        if (!pinId) {
            const altMatch = url.match(/(\d{10,})/);
            callback({ title: altMatch ? "Pinterest Pin " + altMatch[1].slice(-4) : "Pinterest Pin" });
            return;
        }
        
        callback({ title: "Pinterest Pin " + pinId.slice(-4) });
    }

    function ensurePrefix(prefix) {
        if ([Config.options.search.prefix.action, Config.options.search.prefix.app, Config.options.search.prefix.clipboard, Config.options.search.prefix.emojis, Config.options.search.prefix.symbols, Config.options.search.prefix.math, Config.options.search.prefix.shellCommand, Config.options.search.prefix.webSearch, Config.options.search.prefix.ytDownload,].some(i => root.query.startsWith(i))) {
            root.query = prefix + root.query.slice(1);
        } else {
            root.query = prefix + root.query;
        }
    }
    
    Process {
        id: keywordHarvester
        property var pendingPages: []
        property string currentPageName: ""
        
        function startHarvesting() {
            root.settingsKeywordsCache = {}; 
            pendingPages = root.settingsIndex.slice();
            next();
        }

        function next() {
            if (pendingPages.length === 0) {
                return;
            }
            
            let currentPage = pendingPages.shift();
            let fullPath = FileUtils.trimFileProtocol(
                Quickshell.shellPath("modules/ii/settings/pages/" + currentPage.path)
            )

            let rawCommand = "grep -oP \"title:\\s*Translation.tr\\(['\\\"].*?['\\\"]\\)\" " + fullPath + " | sed -E \"s/title:\\s*Translation.tr\\(['\\\"](.*)['\\\"]\\)/\\1/g\" | tr '\\n' ' '";
            
            command = ["bash", "-c", rawCommand];
            
            keywordHarvester.currentPageName = currentPage.page;
            running = true;
        }

        onExited: (exitCode, exitStatus) => {
            keywordHarvester.next();
        }

        stdout: SplitParser {
            onRead: data => {
                let cache = root.settingsKeywordsCache;
                cache[keywordHarvester.currentPageName] = (cache[keywordHarvester.currentPageName] || "") + " " + data;
                root.settingsKeywordsCache = cache;
            }
        }
    }

    Component.onCompleted: {
        keywordHarvester.startHarvesting();
    }


    // https://specifications.freedesktop.org/menu/latest/category-registry.html
    property list<string> mainRegisteredCategories: ["AudioVideo", "Development", "Education", "Game", "Graphics", "Network", "Office", "Science", "Settings", "System", "Utility"]
    property list<string> appCategories: DesktopEntries.applications.values.reduce((acc, entry) => {
        for (const category of entry.categories) {
            if (!acc.includes(category) && mainRegisteredCategories.includes(category)) {
                acc.push(category);
            }
        }
        return acc;
    }, []).sort()

    property var settingsKeywordsCache: ({})

    property var settingsIndex: [
        { page: "General",   path: "GeneralConfig.qml" },
        { page: "Bar",       path: "BarConfig.qml" },
        { page: "Desktop",   path: "BackgroundConfig.qml" },
        { page: "Interface", path: "InterfaceConfig.qml" },
        { page: "Services",  path: "ServicesConfig.qml" },
        { page: "Hyprland",  path: "HyprlandConfig.qml" },
        { page: "About",     path: "About.qml" },
        { page: "Quick",     path: "QuickConfig.qml" },
    ]

    // Load user action scripts from ~/.config/illogical-impulse/actions/
    // Uses FolderListModel to auto-reload when scripts are added/removed
    property var userActionScripts: {
        const actions = [];
        for (let i = 0; i < userActionsFolder.count; i++) {
            const fileName = userActionsFolder.get(i, "fileName");
            const filePath = userActionsFolder.get(i, "filePath");
            if (fileName && filePath) {
                const actionName = fileName.replace(/\.[^/.]+$/, ""); // strip extension
                actions.push({
                    action: actionName,
                    execute: ((path) => (args) => {
                        Quickshell.execDetached([path, ...(args ? args.split(" ") : [])]);
                    })(FileUtils.trimFileProtocol(filePath.toString()))
                });
            }
        }
        return actions;
    }

    FolderListModel {
        id: userActionsFolder
        folder: Qt.resolvedUrl(Directories.userActions)
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Name
    }

    property var searchActions: [
        {
            action: "accentcolor",
            execute: args => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--noswitch", "--color", ...(args != '' ? [`${args}`] : [])]);
            }
        },
        {
            action: "dark",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "dark", "--noswitch"]);
            }
        },
        {
            action: "konachanwallpaper",
            execute: () => {
                Quickshell.execDetached([Quickshell.shellPath("scripts/colors/random/random_konachan_wall.sh")]);
            }
        },
        {
            action: "light",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "light", "--noswitch"]);
            }
        },
        {
            action: "superpaste",
            execute: args => {
                if (!/^(\d+)/.test(args.trim())) {
                    // Invalid if doesn't start with numbers
                    Quickshell.execDetached(["notify-send", Translation.tr("Superpaste"), Translation.tr("Usage: <tt>%1superpaste NUM_OF_ENTRIES[i]</tt>\nSupply <tt>i</tt> when you want images\nExamples:\n<tt>%1superpaste 4i</tt> for the last 4 images\n<tt>%1superpaste 7</tt> for the last 7 entries").arg(Config.options.search.prefix.action), "-a", "Shell"]);
                    return;
                }
                const syntaxMatch = /^(?:(\d+)(i)?)/.exec(args.trim());
                const count = syntaxMatch[1] ? parseInt(syntaxMatch[1]) : 1;
                const isImage = !!syntaxMatch[2];
                Cliphist.superpaste(count, isImage);
            }
        },
        {
            action: "todo",
            execute: args => {
                Todo.addTask(args);
            }
        },
        {
            action: "wallpaper",
            execute: () => {
                Hyprland.dispatch("global quickshell:wallpaperSelectorToggle")
            }
        },
        {
            action: "wipeclipboard",
            execute: () => {
                Cliphist.wipe();
            }
        },
        {
            action: "unsplash",
            execute: args => {
                if (!args || args.trim().length === 0) {
                    Quickshell.execDetached(["notify-send", "Unsplash", Translation.tr("Usage: /unsplash YOUR_API_KEY"), "-a", "Shell"]);
                    return;
                }
                KeyringStorage.setNestedField(["apiKeys", "unsplash"], args.trim());
                Quickshell.execDetached(["notify-send", "Unsplash", Translation.tr("API key saved!"), "-a", "Shell"]);
            }
        },
        {
            action: "wallhaven",
            execute: args => {
                if (!args || args.trim().length === 0) {
                    Quickshell.execDetached(["notify-send", "Wallhaven", Translation.tr("Usage: /wallhaven YOUR_API_KEY"), "-a", "Shell"]);
                    return;
                }
                KeyringStorage.setNestedField(["apiKeys", "wallhaven"], args.trim());
                Quickshell.execDetached(["notify-send", "Wallhaven", Translation.tr("API key saved!"), "-a", "Shell"]);
            }
        },
        {
            action: "pexels",
            execute: args => {
                if (!args || args.trim().length === 0) {
                    Quickshell.execDetached(["notify-send", "Pexels", Translation.tr("Usage: /pexels YOUR_API_KEY"), "-a", "Shell"]);
                    return;
                }
                KeyringStorage.setNestedField(["apiKeys", "pexels"], args.trim());
                Quickshell.execDetached(["notify-send", "Pexels", Translation.tr("API key saved!"), "-a", "Shell"]);
            }
        },
    ]

    // Combined built-in and user actions
    property var allActions: searchActions.concat(userActionScripts)

    property string mathResult: ""
    property bool clipboardWorkSafetyActive: {
        const enabled = Config.options.workSafety.enable.clipboard;
        const sensitiveNetwork = (StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
        return enabled && sensitiveNetwork;
    }

    function containsUnsafeLink(entry) {
        if (entry == undefined)
            return false;
        const unsafeKeywords = Config.options.workSafety.triggerCondition.linkKeywords;
        return StringUtils.stringListContainsSubstring(entry.toLowerCase(), unsafeKeywords);
    }

    Timer {
        id: nonAppResultsTimer
        interval: Config.options.search.nonAppResultDelay
        onTriggered: {
            let expr = root.query;
            if (expr.startsWith(Config.options.search.prefix.math)) {
                expr = expr.slice(Config.options.search.prefix.math.length);
            }
            mathProc.calculateExpression(expr);
        }
    }

    Process {
        id: mathProc
        property list<string> baseCommand: ["qalc", "-t"]
        function calculateExpression(expression) {
            mathProc.running = false;
            mathProc.command = baseCommand.concat(expression);
            mathProc.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                root.mathResult = data;
            }
        }
    }

    property list<var> results: {
        // Search results are handled here
        ////////////////// Skip? //////////////////
        if (root.query == "")
            return [];

        const prefixes = Config.options.search.prefix
        if (root.query === prefixes.help) {
            return [["action", "Actions"], ["app", "Applications"], ["clipboard", "Clipboard"],
                    ["emojis", "Emoji"], ["symbols", "Symbols"], ["keybinds", "Keybinds"],
                    ["math", "Calculator"], ["shellCommand", "Shell command"],
                    ["webSearch", "Web search"], ["ytDownload", "Download from YouTube / Pinterest"],
                    ["help", "Help commands"]].map(([key, label]) => resultComp.createObject(null, {
                name: Translation.tr(label) + (key === "webSearch" ? "  (" + prefixes[key] + "query)" : key === "ytDownload" ? "  (" + prefixes[key] + "URL)" : ""),
                iconName: prefixes[key],
                iconType: LauncherSearchResult.IconType.Text,
                verb: key === "ytDownload" ? prefixes[key] + "URL" : key === "webSearch" ? prefixes[key] + "query" : prefixes[key],
                type: Translation.tr("Help"), execute: () => {}
            }))
        }
        ///////////// Special cases ///////////////
        if (root.query.startsWith(Config.options.search.prefix.clipboard)) {
            // Clipboard
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.clipboard);
            return Cliphist.fuzzyQuery(searchString).map((entry, index, array) => {
                const mightBlurImage = Cliphist.entryIsImage(entry) && root.clipboardWorkSafetyActive;
                let shouldBlurImage = mightBlurImage;
                if (mightBlurImage) {
                    shouldBlurImage = shouldBlurImage && (root.containsUnsafeLink(array[index - 1]) || root.containsUnsafeLink(array[index + 1]));
                }
                const type = `#${entry.match(/^\s*(\S+)/)?.[1] || ""}`;
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: StringUtils.cleanCliphistEntry(entry),
                    verb: "",
                    type: type,
                    execute: () => {
                        Cliphist.copy(entry);
                    },
                    actions: [resultComp.createObject(null, {
                            name: Translation.tr("Favorite"),
                            iconName: "star",
                            iconType: LauncherSearchResult.IconType.Material,
                            isFavoriteToggle: true,
                            execute: () => {
                                Cliphist.toggleFavorite(entry);
                            }
                        }), resultComp.createObject(null, {
                            name: Translation.tr("Copy"),
                            iconName: "content_copy",
                            iconType: LauncherSearchResult.IconType.Material,
                            execute: () => {
                                Cliphist.copy(entry);
                            }
                        }), resultComp.createObject(null, {
                            name: Translation.tr("Delete"),
                            iconName: "delete",
                            iconType: LauncherSearchResult.IconType.Material,
                            execute: () => {
                                Cliphist.deleteEntry(entry);
                            }
                        })],
                    blurImage: shouldBlurImage
                });
            }).filter(Boolean);
        } else if (root.query.startsWith(Config.options.search.prefix.emojis)) {
            // Emojis
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.emojis);
            return Emojis.fuzzyQuery(searchString).map(entry => {
                const emoji = entry.match(/^\s*(\S+)/)?.[1] || "";
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: entry.replace(/^\s*\S+\s+/, ""),
                    iconName: emoji,
                    iconType: LauncherSearchResult.IconType.Text,
                    verb: Translation.tr("Copy"),
                    type: Translation.tr("Emoji"),
                    execute: () => {
                        Quickshell.clipboardText = entry.match(/^\s*(\S+)/)?.[1];
                    }
                });
            }).filter(Boolean);
        } else if (root.query.startsWith(Config.options.search.prefix.keybinds ?? "<")) {
            // Keybinds
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.keybinds ?? "<");
            const flatBinds = (function flatten(node) {
                let result = [...(node.keybinds ?? [])];
                for (const child of (node.children ?? [])) {
                    result = result.concat(flatten(child));
                }
                return result;
            })(HyprlandKeybinds.keybinds);

            return flatBinds.filter(bind => {
                if (!bind.comment) return false;
                if (searchString.length === 0) return true;
                return bind.comment.toLowerCase().includes(searchString.toLowerCase())
                    || bind.key.toLowerCase().includes(searchString.toLowerCase());
            }).map(bind => {
                const modsStr = bind.mods.join(" + ");
                const keyStr  = modsStr.length > 0 ? `${modsStr} + ${bind.key}` : bind.key;
                return resultComp.createObject(null, {
                    name: bind.comment,
                    iconName: "keyboard",
                    iconType: LauncherSearchResult.IconType.Material,
                    verb: keyStr,
                    type: Translation.tr("Keybind"),
                    comment: keyStr,
                    execute: () => {
                        Quickshell.clipboardText = keyStr;
                    }
                });
            }).filter(Boolean);
        } else if (root.query.startsWith(Config.options.search.prefix.symbols)) {
            // Material Symbols
            const searchString = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.symbols);
            return MaterialSymbolsSearch.fuzzyQuery(searchString).map(entry => {
                const tabIdx = entry.indexOf("\t");
                const symName = tabIdx >= 0 ? entry.slice(0, tabIdx) : entry;
                const symTags = tabIdx >= 0 ? entry.slice(tabIdx + 1) : "";
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: symName,
                    iconName: symName,
                    iconType: LauncherSearchResult.IconType.Material,
                    verb: Translation.tr("Copy"),
                    type: Translation.tr("Symbol"),
                    comment: symTags,
                    execute: () => {
                        Quickshell.clipboardText = symName;
                    }
                });
            }).filter(Boolean);
        } else if (prefixes.ytDownload && root.query.startsWith(prefixes.ytDownload)) {
            // YouTube / Pinterest download
            const typed = root.query.slice(prefixes.ytDownload.length).trim()
            const parsed = root.parseUrl(typed || String(Quickshell.clipboardText || "").trim());
            if (parsed.type === "unknown") {
                return [
                    resultComp.createObject(null, {
                        name: "Enter a YouTube or Pinterest URL",
                        verb: "",
                        type: "Unknown",
                        iconName: 'error',
                        iconType: LauncherSearchResult.IconType.Material,
                        execute: () => {}
                    })
                ];
            }
            if (parsed.type === "pinterest") {
                return buildPinterestResults(parsed.cleanUrl);
            }
            return buildYouTubeResults(parsed);
        }

        // Build YouTube download results with async metadata
        function buildYouTubeResults(parsed) {
            const { videoId, cleanUrl, originalUrl, hasPlaylist } = parsed;
            const loadingText = videoId ? root.loadingText : cleanUrl;
            
            const mp3Result = resultComp.createObject(null, {
                name: loadingText,
                verb: Translation.tr("Download"),
                type: "YouTube Mp3",
                iconName: 'play_circle',
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (!cleanUrl) return;
                    Quickshell.execDetached(["bash", "-c", `
                        mkdir -p ~/Music && cd ~/Music && nohup yt-dlp -x --no-playlist --audio-format mp3 --embed-thumbnail --embed-metadata -o "%(title)s.%(ext)s" -- '${StringUtils.shellSingleQuoteEscape(cleanUrl)}' 2>&1 &
                        notify-send "Download" "Music will be download into: ~/Music"
                    `]);
                }
            });
            
            const mp4Result = resultComp.createObject(null, {
                name: loadingText,
                verb: Translation.tr("Download"),
                type: "YouTube Mp4",
                iconName: 'smart_display',
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (!cleanUrl) return;
                    Quickshell.execDetached(["bash", "-c", `
                        mkdir -p ~/Downloads && cd ~/Downloads && nohup yt-dlp --no-playlist --js-runtimes node -f "bestvideo[ext=mp4][height<=1080]+bestaudio[ext=m4a]/best[ext=mp4]" -o "%(title)s.%(ext)s" --embed-thumbnail --embed-metadata -- '${StringUtils.shellSingleQuoteEscape(cleanUrl)}' 2>&1 &
                        notify-send "Download" "Video will be download into: ~/Downloads"
                    `]);
                }
            });
            
            const results = [mp3Result, mp4Result];
            
            if (hasPlaylist) {
                const playlistResult = resultComp.createObject(null, {
                    name: "YouTube Playlist",
                    verb: Translation.tr("Download"),
                    type: "YouTube Playlist",
                    iconName: 'queue_music',
                    iconType: LauncherSearchResult.IconType.Material,
                    execute: () => {
                        if (!originalUrl) return;
                        Quickshell.execDetached(["bash", "-c", `
                            mkdir -p ~/Music && cd ~/Music && nohup yt-dlp -x --audio-format mp3 --embed-thumbnail --embed-metadata\
                            -o "%(uploader|Unknown)s – %(playlist_title|Unknown)s/%(title)s.%(ext)s"\
                            '${StringUtils.shellSingleQuoteEscape(originalUrl)}' 2>&1 &
                            notify-send "Download" "Playlist will be saved to: ~/Music/author - playlist_name"
                        `]);
                    }
                });
                results.push(playlistResult);
            }
            
            if (videoId) {
                root.fetchVideoMetadataAsync(videoId, (metadata) => {
                    const displayTitle = metadata.artist ? metadata.artist + " - " + metadata.title : metadata.title;
                    mp3Result.name = displayTitle;
                    mp4Result.name = displayTitle;
                    if (hasPlaylist && results[2]) {
                        results[2].name = metadata.artist ? metadata.artist + " - Playlist" : "YouTube Playlist";
                    }
                });
            }
            
            return results;
        }
        
        // Build Pinterest download results
        function buildPinterestResults(url) {
            const loadingText = "Loading Pinterest...";
            
            const pinterestResult = resultComp.createObject(null, {
                name: loadingText,
                verb: Translation.tr("Download"),
                type: "Pinterest",
                iconName: 'push_pin',
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    Quickshell.execDetached(["bash", "-c", `
                        mkdir -p ~/Pinterest && cd ~/Pinterest && nohup gallery-dl -D ~/Pinterest\
                        '${StringUtils.shellSingleQuoteEscape(url)}' 2>&1 &
                        notify-send "Download" "Pin will be download into: ~/Pinterest"
                    `]);
                }
            });
            
            root.fetchPinterestMetadataAsync(url, (metadata) => {
                pinterestResult.name = metadata.title;
            });
            
            return [pinterestResult];
        }

        ////////////////// Init ///////////////////
        nonAppResultsTimer.restart();
        const mathResultObject = resultComp.createObject(null, {
            name: root.mathResult,
            verb: Translation.tr("Copy"),
            type: Translation.tr("Math result"),
            fontType: LauncherSearchResult.FontType.Monospace,
            iconName: 'calculate',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                Quickshell.clipboardText = root.mathResult;
            }
        });
        const appResultObjects = AppSearch.fuzzyQuery(StringUtils.cleanPrefix(root.query, Config.options.search.prefix.app)).map(entry => {
            return resultComp.createObject(null, {
                type: Translation.tr("App"),
                id: entry.id,
                name: entry.name,
                iconName: entry.icon,
                iconType: LauncherSearchResult.IconType.System,
                verb: Translation.tr("Open"),
                execute: () => {
                    if (!entry.runInTerminal)
                        entry.execute();
                    else {
                        // Probably needs more proper escaping, but this will do for now
                        Quickshell.execDetached(["bash", '-c', `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(entry.command.join(' '))}'`]);
                    }
                },
                comment: entry.comment,
                runInTerminal: entry.runInTerminal,
                genericName: entry.genericName,
                keywords: entry.keywords,
                actions: entry.actions.map(action => {
                    return resultComp.createObject(null, {
                        name: action.name,
                        iconName: action.icon,
                        iconType: LauncherSearchResult.IconType.System,
                        execute: () => {
                            if (!action.runInTerminal)
                                action.execute();
                            else {
                                Quickshell.execDetached(["bash", '-c', `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(action.command.join(' '))}'`]);
                            }
                        }
                    });
                })
            });
        });
        ////////////////// Settings search //////////////////
        const settingsQuery = root.query.toLowerCase().trim();

        const settingsResults = root.settingsIndex.reduce((acc, page) => {
            const dynamicKeywords = (root.settingsKeywordsCache[page.page] || "").toLowerCase();
            const query = root.query.toLowerCase().trim();
            if (query === "") return acc;

            if (page.page.toLowerCase().includes(query) || dynamicKeywords.includes(query)) {
                acc.push(resultComp.createObject(null, {
                    name: page.page,
                    comment: dynamicKeywords.includes(query) ? "Section: " + query : "Settings for " + page.page,
                    verb: Translation.tr("Go"),
                    type: Translation.tr("Settings"),
                    iconName: "settings",
                    iconType: LauncherSearchResult.IconType.Material,
                    execute: () => {
                        GlobalStates.settingsOpen = true;
                        Qt.callLater(() => {
                            GlobalStates.settingsPage = page.page + ":" + query;
                        });
                        root.query = "";
                    }
                }));
            }
            return acc;
        }, []);
        const commandResultObject = resultComp.createObject(null, {
            name: StringUtils.cleanPrefix(root.query, Config.options.search.prefix.shellCommand).replace("file://", ""),
            verb: Translation.tr("Run"),
            type: Translation.tr("Command"),
            fontType: LauncherSearchResult.FontType.Monospace,
            iconName: 'terminal',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                let cleanedCommand = root.query.replace("file://", "");
                cleanedCommand = StringUtils.cleanPrefix(cleanedCommand, Config.options.search.prefix.shellCommand);
                if (cleanedCommand.startsWith(Config.options.search.prefix.shellCommand)) {
                    cleanedCommand = cleanedCommand.slice(Config.options.search.prefix.shellCommand.length);
                }
                Quickshell.execDetached(["bash", "-c", root.query.startsWith('sudo') ? `${Config.options.apps.terminal} fish -C '${cleanedCommand}'` : cleanedCommand]);
            }
        });
        const webSearchResultObject = resultComp.createObject(null, {
            name: StringUtils.cleanPrefix(root.query, Config.options.search.prefix.webSearch),
            verb: Translation.tr("Search"),
            type: Translation.tr("Web search"),
            iconName: 'travel_explore',
            iconType: LauncherSearchResult.IconType.Material,
            execute: () => {
                let query = StringUtils.cleanPrefix(root.query, Config.options.search.prefix.webSearch);
                let url = Config.options.search.engineBaseUrl + query;
                for (let site of Config.options.search.excludedSites) {
                    url += ` -site:${site}`;
                }
                Qt.openUrlExternally(url);
            }
        });
        const launcherActionObjects = root.allActions.map(action => {
            const actionString = `${Config.options.search.prefix.action}${action.action}`;
            if (actionString.startsWith(root.query) || root.query.startsWith(actionString)) {
                return resultComp.createObject(null, {
                    name: root.query.startsWith(actionString) ? root.query : actionString,
                    verb: Translation.tr("Run"),
                    type: Translation.tr("Action"),
                    iconName: 'settings_suggest',
                    iconType: LauncherSearchResult.IconType.Material,
                    execute: () => {
                        action.execute(root.query.split(" ").slice(1).join(" "));
                    }
                });
            }
            return null;
        }).filter(Boolean);

        //////// Prioritized by prefix /////////
        let result = [];
        const startsWithNumber = /^\d/.test(root.query);
        const startsWithMathPrefix = root.query.startsWith(Config.options.search.prefix.math);
        const startsWithShellCommandPrefix = root.query.startsWith(Config.options.search.prefix.shellCommand);
        const startsWithWebSearchPrefix = root.query.startsWith(Config.options.search.prefix.webSearch);
        if (startsWithNumber || startsWithMathPrefix) {
            result.push(mathResultObject);
        } else if (startsWithShellCommandPrefix) {
            result.push(commandResultObject);
        } else if (startsWithWebSearchPrefix) {
            result.push(webSearchResultObject);
        }

        //////////////// Apps //////////////////
        result = result.concat(appResultObjects);
        ////////////// Settings ////////////////
        result = result.concat(settingsResults);
        ////////// Launcher actions ////////////
        result = result.concat(launcherActionObjects);

        /// Math result, command, web search ///
        if (Config.options.search.prefix.showDefaultActionsWithoutPrefix) {
            if (!startsWithShellCommandPrefix)
                result.push(commandResultObject);
            if (!startsWithNumber && !startsWithMathPrefix)
                result.push(mathResultObject);
            if (!startsWithWebSearchPrefix)
                result.push(webSearchResultObject);
        }
        
        return result;
    }

    Component {
        id: resultComp
        LauncherSearchResult {}
    }
}
