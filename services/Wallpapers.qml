import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import QtCore
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [ // TODO: add videos
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0
    // External wallpaper writes must supersede any old local preview.
    WallpaperSelectionState {
        id: selectionState
        configuredPath: root.cleanPath(Config.options.background.wallpaperPath)
    }
    property alias previewPath: selectionState.previewPath
    property alias confirmedPath: selectionState.confirmedPath
    readonly property string effectivePath: selectionState.effectivePath

    // --- FEATURED WALLPAPERS LOGIC ---
    property list<string> featuredPaths: []

    readonly property string featuredConfigPath:
        `${StandardPaths.standardLocations(StandardPaths.ConfigLocation)[0]}/quickshell/featured_wallpapers.json`

    function cleanPath(filePath) {
        if (!filePath) return ""
        return FileUtils.trimFileProtocol(String(filePath))
    }

    function isFeatured(filePath) {
        const p = root.cleanPath(filePath)
        if (!p) return false
        return root.featuredPaths.indexOf(p) !== -1
    }

    function toggleFeatured(filePath) {
        const p = root.cleanPath(filePath)
        if (!p) return false

        const idx = root.featuredPaths.indexOf(p)
        let next = root.featuredPaths.slice()

        if (idx !== -1) {
            next.splice(idx, 1)
        } else {
            next.push(p)
        }

        root.featuredPaths = next
        root.saveFeatured()
        return idx === -1 // true = теперь featured
    }

    function setFeatured(filePath, enabled) {
        const p = root.cleanPath(filePath)
        if (!p) return

        const idx = root.featuredPaths.indexOf(p)
        let next = root.featuredPaths.slice()

        if (enabled && idx === -1) {
            next.push(p)
        } else if (!enabled && idx !== -1) {
            next.splice(idx, 1)
        } else {
            return
        }

        root.featuredPaths = next
        root.saveFeatured()
    }

    function loadFeatured() {
        loadFeaturedProc.running = false
        loadFeaturedProc.command = [
            "bash", "-c",
            `test -f "${root.cleanPath(root.featuredConfigPath)}" && cat "${root.cleanPath(root.featuredConfigPath)}" || echo '[]'`
        ]
        loadFeaturedProc.running = true
    }

    function saveFeatured() {
        const content = JSON.stringify(root.featuredPaths, null, 2)
        const path = root.cleanPath(root.featuredConfigPath)
        saveFeaturedProc.running = false
        saveFeaturedProc.command = [
            "bash", "-c",
            `mkdir -p "$(dirname "${path}")" && cat > "${path}" << 'EOF'\n${content}\nEOF`
        ]
        saveFeaturedProc.running = true
    }

    // Убрать из featured пути, которых уже нет на диске
    function pruneFeatured() {
        if (root.featuredPaths.length === 0)
            return

        pruneFeaturedProc.running = false
        pruneFeaturedProc.command = [
            "bash", "-c", 'for f do if [ -f "$f" ]; then printf "%s\\n" "$f"; fi; done',
            "wallpapers", ...root.featuredPaths
        ]
        pruneFeaturedProc.running = true
    }

    Process {
        id: loadFeaturedProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim()
                if (!raw.length) {
                    root.featuredPaths = []
                    return
                }
                try {
                    const parsed = JSON.parse(raw)
                    if (Array.isArray(parsed)) {
                        root.featuredPaths = parsed
                            .map(p => root.cleanPath(p))
                            .filter(p => p.length > 0)
                        // после загрузки — выкинуть удалённые файлы
                        root.pruneFeatured()
                    }
                } catch (e) {
                    console.error("[Wallpapers] featured json parse error:", e)
                    root.featuredPaths = []
                }
            }
        }
    }

    Process {
        id: saveFeaturedProc
    }

    Process {
        id: pruneFeaturedProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n")
                    .map(s => s.trim())
                    .filter(s => s.length > 0)

                const before = root.featuredPaths.slice()
                const after = lines.map(p => root.cleanPath(p))

                // изменилось — сохранить
                const same = before.length === after.length
                    && before.every((p, i) => p === after[i])

                if (!same) {
                    root.featuredPaths = after
                    root.saveFeatured()
                }
            }
        }
    }

    Component.onCompleted: {
        loadFeatured()
    }
    // --- end FEATURED ---

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)
    signal randomWallpaperSelected(string filePath)

    function load () {} // For forcing initialization

    function startPreview(path) {
        if (!path || path.length === 0) return;
        root.previewPath = path;
    }

    function stopPreview() {
        root.previewPath = "";
    }

    // Executions
    Process {
        id: applyProc
    }
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode, startDir = "") {
        const args = [Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--pick"];
        if (startDir !== "") {
            args.push("--start-dir", startDir);
        }
        Quickshell.execDetached(args);
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        selectionState.confirm(root.cleanPath(path));
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path]);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        property var onFileSelected: null
        function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.onFileSelected = onFileSelected
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            if (selectProc.onFileSelected) {
                selectProc.onFileSelected(selectProc.filePath);
            } else {
                root.apply(selectProc.filePath, selectProc.darkMode);
            }
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
        selectProc.select(filePath, darkMode, onFileSelected);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        const filePath = root.getRandomWallpaperPath(root.effectivePath);
        if (!filePath || filePath.length === 0)
            return;
        print("Randomly selected wallpaper:", filePath);
        randomWallpaperSelected(filePath);
        root.select(filePath, darkMode);
    }

    function getRandomWallpaperPath(excludePath = "") {
        if (folderModel.count === 0) return "";
        const excludeClean = FileUtils.trimFileProtocol(excludePath);
        const candidates = [];
        for (let i = 0; i < folderModel.count; i++) {
            if (folderModel.get(i, "fileIsDir")) continue;
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
            if (path && path.length && FileUtils.trimFileProtocol(path) !== excludeClean) {
                candidates.push(path);
            }
        }
        if (candidates.length === 0) return "";
        return candidates[Math.floor(Math.random() * candidates.length)];
    }

    Process {
        id: validateDirProc
        property string requestedPath: ""
        property string activePath: ""
        property bool fallbackHome: false
        property bool activeFallbackHome: false
        function setDirectoryIfValid(path, fallback = false) {
            const clean = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            requestedPath = clean || "/"
            fallbackHome = fallback
            if (!running) dispatch()
        }
        function dispatch() {
            if (running || !requestedPath) return
            activePath = requestedPath
            activeFallbackHome = fallbackHome
            // Folder names are positional data, not shell interpolation.
            // Retain the old file->parent convenience without accepting invalid paths.
            exec(["bash", "-c", 'if [ -d "$1" ]; then echo dir; elif [ -f "$1" ]; then echo file; else echo invalid; fi', "folder-check", activePath])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (validateDirProc.activePath !== validateDirProc.requestedPath || validateDirProc.activeFallbackHome !== validateDirProc.fallbackHome) return
                const result = text.trim()
                if (result === "dir") {
                    root.directory = Qt.resolvedUrl(validateDirProc.activePath)
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.activePath))
                } else if (validateDirProc.activeFallbackHome) {
                    root.directory = Qt.resolvedUrl(Directories.home)
                    root.defaultDirectoryFallback()
                }
            }
        }
        onExited: Qt.callLater(() => {
            if (validateDirProc.activePath !== validateDirProc.requestedPath || validateDirProc.activeFallbackHome !== validateDirProc.fallbackHome) validateDirProc.dispatch()
        })
    }

    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    signal defaultDirectoryFallback()
    function openDefaultDirectory() {
        const path = FileUtils.trimFileProtocol(root.defaultFolder.toString()).replace(/\/+$/, "")
        // Shell already has a ready default FolderListModel; do not spawn
        // two redundant directory-validation subprocesses at first open.
        if (root.effectiveDirectory === path && folderModel.status === FolderListModel.Ready && folderModel.count > 0) return
        validateDirProc.setDirectoryIfValid(path, true)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            const paths = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) paths.push(path)
            }
            root.wallpapers = paths
        }
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }
        // Read-only troubleshooting; does not change or load any file.
        function state(): string {
            return JSON.stringify({configured: selectionState.configuredPath,
                confirmed: root.confirmedPath, preview: root.previewPath,
                effective: root.effectivePath});
        }
    }
}