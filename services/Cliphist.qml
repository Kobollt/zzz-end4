pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    // property string cliphistBinary: FileUtils.trimFileProtocol(`${Directories.home}/.cargo/bin/stash`)
    property string cliphistBinary: "cliphist"
    property real pasteDelay: 0.05
    property string pressPasteCommand: "ydotool key -d 1 29:1 47:1 47:0 29:0"
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property list<string> entries: []
    property var favorites: []
    property bool favoritesLoaded: false
    property string favoritesFilePath: Directories.clipboardFavoritesPath
    property string favoritesImagesDir: Directories.clipboardFavoritesImagesDir
    property var pendingFavoriteQueue: []
    readonly property var preparedEntries: entries.map(a => ({
        name: Fuzzy.prepare(`${a.replace(/^\s*\S+\s+/, "")}`),
        entry: a
    }))
    function fuzzyQuery(search: string): var {
        if (search.trim() === "") {
            return entries;
        }
        if (root.sloppySearch) {
            const results = entries.slice(0, 100).map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, preparedEntries, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function entryIsImage(entry) {
        return !!(/^\d+\t\[\[.*binary data.*\d+x\d+.*\]\]$/.test(entry))
    }

    function findFavoriteIndexForEntry(entry) {
        if (!entry) return -1;
        const cleanEntry = StringUtils.cleanCliphistEntry(entry);
        const isImg = root.entryIsImage(entry);
        const exactIdx = root.favorites.findIndex(f => f.cliphistEntry === entry);
        if (exactIdx !== -1) return exactIdx;
        if (!isImg && !cleanEntry.endsWith("…")) {
            return root.favorites.findIndex(f => f.type === "text" && f.preview === cleanEntry && !String(f.preview || "").endsWith("…"));
        }
        return -1;
    }

    function isFavorite(entry) {
        return root.findFavoriteIndexForEntry(entry) !== -1;
    }

    function filteredFavorites(search) {
        const q = (search || "").trim().toLowerCase();
        if (q === "") return root.favorites;
        return root.favorites.filter(fav => {
            if (fav.type === "image") {
                return String(fav.preview || "").toLowerCase().includes(q) || "image".includes(q);
            }
            return String(fav.text || "").toLowerCase().includes(q)
                || String(fav.preview || "").toLowerCase().includes(q);
        });
    }

    function saveFavorites() {
        favoritesFileView.setText(JSON.stringify(root.favorites));
    }

    function commitDecodedFavorite(entry, isImg, data) {
        if (!data || !data.hash) return;
        const existingIdx = root.favorites.findIndex(f => f.hash === data.hash);
        if (existingIdx !== -1) {
            const updated = root.favorites.slice(0);
            if (updated[existingIdx].cliphistEntry !== entry) {
                updated[existingIdx] = Object.assign({}, updated[existingIdx], { cliphistEntry: entry });
                root.favorites = updated;
                root.saveFavorites();
            }
            return;
        }
        const dimMatch = entry.match(/(\d+)x(\d+)/);
        const width = dimMatch ? parseInt(dimMatch[1]) : 0;
        const height = dimMatch ? parseInt(dimMatch[2]) : 0;
        const fav = {
            id: Date.now().toString() + "-" + Math.floor(Math.random() * 10000),
            type: isImg ? "image" : "text",
            preview: StringUtils.cleanCliphistEntry(entry),
            text: isImg ? "" : (data.text ?? ""),
            imagePath: isImg ? (data.imagePath ?? "") : "",
            width: width,
            height: height,
            hash: data.hash,
            cliphistEntry: entry,
            createdAt: Date.now()
        };
        root.favorites = [fav, ...root.favorites];
        root.saveFavorites();
    }

    function processNextFavorite() {
        if (decodeFavoriteProc.running || root.pendingFavoriteQueue.length === 0) return;
        const entry = root.pendingFavoriteQueue.shift();
        if (!entry || root.isFavorite(entry)) {
            Qt.callLater(root.processNextFavorite);
            return;
        }
        const isImg = root.entryIsImage(entry);
        const useClassicCliphist = root.cliphistBinary.includes("cliphist");
        const entryId = entry.split("\t")[0];
        const decodeStep = useClassicCliphist ? 'printf "%s" "$1" | "$2" decode' : '"$2" decode "$4"';

        const pyScript = isImg
            ? `import sys, os, hashlib, json
data = sys.stdin.buffer.read()
if not data:
    sys.exit(1)
h = hashlib.sha256(data).hexdigest()
if data.startswith(b"\\x89PNG\\r\\n\\x1a\\n"):
    ext = "png"
elif data.startswith(b"\\xff\\xd8\\xff"):
    ext = "jpg"
elif data.startswith(b"GIF8"):
    ext = "gif"
elif data[:4] == b"RIFF" and data[8:12] == b"WEBP":
    ext = "webp"
elif data.startswith(b"BM"):
    ext = "bmp"
else:
    ext = "png"
img_dir = sys.argv[1]
os.makedirs(img_dir, exist_ok=True)
out_path = os.path.join(img_dir, f"{h}.{ext}")
if not os.path.exists(out_path):
    tmp_path = f"{out_path}.tmp.{os.getpid()}"
    with open(tmp_path, "wb") as f:
        f.write(data)
    os.replace(tmp_path, out_path)
print(json.dumps({"hash": h, "imagePath": out_path}))`
            : `import sys, hashlib, json
data = sys.stdin.buffer.read()
if not data:
    sys.exit(1)
h = hashlib.sha256(data).hexdigest()
print(json.dumps({"hash": h, "text": data.decode("utf-8", errors="replace")}))`;

        const bashScript = `${decodeStep} | python3 -c '${pyScript}' "$3"`;
        decodeFavoriteProc.currentEntry = entry;
        decodeFavoriteProc.currentIsImage = isImg;
        decodeFavoriteProc.streamFinished = false;
        decodeFavoriteProc.processExited = false;
        decodeFavoriteProc.lastExitCode = -1;
        decodeFavoriteProc.collectedOutput = "";
        decodeFavoriteProc.command = ["bash", "-c", bashScript, "_", entry, root.cliphistBinary, root.favoritesImagesDir, entryId];
        decodeFavoriteProc.running = true;
    }

    function addFavorite(entry) {
        if (!entry || root.isFavorite(entry)) return;
        if (!root.pendingFavoriteQueue.includes(entry)) {
            root.pendingFavoriteQueue.push(entry);
        }
        root.processNextFavorite();
    }

    function removeFavorite(id) {
        const idx = root.favorites.findIndex(f => f.id === id);
        if (idx === -1) return;
        const removed = root.favorites[idx];
        const updated = root.favorites.slice(0);
        updated.splice(idx, 1);
        root.favorites = updated;
        root.saveFavorites();
        if (removed.type === "image" && removed.imagePath) {
            const stillUsed = updated.some(f => f.imagePath === removed.imagePath);
            if (!stillUsed) {
                Quickshell.execDetached(["rm", "-f", removed.imagePath]);
            }
        }
    }

    function toggleFavorite(entry) {
        if (!entry) return;
        const idx = root.findFavoriteIndexForEntry(entry);
        if (idx !== -1) {
            root.removeFavorite(root.favorites[idx].id);
        } else {
            root.addFavorite(entry);
        }
    }

    function copyFavorite(fav) {
        if (!fav) return;
        if (fav.type === "image") {
            if (!fav.imagePath) return;
            Quickshell.execDetached(["bash", "-c", '[ -f "$1" ] && wl-copy < "$1"', "_", fav.imagePath]);
        } else {
            Quickshell.execDetached(["bash", "-c", 'printf "%s" "$1" | wl-copy', "_", fav.text ?? ""]);
        }
    }

    property bool refreshInFlight: false
    property bool refreshPending: false

    function refresh() {
        // Both the Wayland watcher and the copy action can request refresh.
        // Never clear the buffer of an in-progress cliphist list command.
        if (root.refreshInFlight) {
            root.refreshPending = true
            return
        }
        root.refreshInFlight = true
        root.refreshPending = false
        readProc.buffer = []
        readProc.running = true
    }

    function copy(entry) {
        if (root.cliphistBinary.includes("cliphist")) // Classic cliphist
            Quickshell.execDetached(["bash", "-c", `printf '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy`]);
        else { // Stash
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy`]);
        }
    }

    function paste(entry) {
        if (root.cliphistBinary.includes("cliphist")) // Classic cliphist
            Quickshell.execDetached(["bash", "-c", `printf '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && wl-paste`]);
        else { // Stash
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy; ${root.pressPasteCommand}`]);
        }
    }

    function superpaste(count, isImage = false) {
        // Find entries
        const targetEntries = entries.filter(entry => {
            if (!isImage) return true;
            return entryIsImage(entry);
        }).slice(0, count)
        const pasteCommands = [...targetEntries].reverse().map(entry => `printf '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && sleep ${root.pasteDelay} && ${root.pressPasteCommand}`)
        // Act
        Quickshell.execDetached(["bash", "-c", pasteCommands.join(` && sleep ${root.pasteDelay} && `)]);
    }

    Process {
        id: deleteProc
        property string entry: ""
        command: ["bash", "-c", `echo '${StringUtils.shellSingleQuoteEscape(deleteProc.entry)}' | ${root.cliphistBinary} delete`]
        function deleteEntry(entry) {
            deleteProc.entry = entry;
            deleteProc.running = true;
            deleteProc.entry = "";
        }
        onExited: (exitCode, exitStatus) => {
            root.refresh();
        }
    }

    function deleteEntry(entry) {
        deleteProc.deleteEntry(entry);
    }

    Process {
        id: wipeProc
        command: ["bash", "-c", '"$1" wipe && ([ -d "$2" ] && find "$2" -mindepth 1 -delete || true)', "_", root.cliphistBinary, Directories.cliphistDecode]
        onExited: (exitCode, exitStatus) => {
            root.entries = [];
            root.refresh();
        }
    }

    function wipe() {
        root.entries = [];
        wipeProc.running = true;
    }

    Process {
        id: decodeFavoriteProc
        property string currentEntry: ""
        property bool currentIsImage: false
        property bool streamFinished: false
        property bool processExited: false
        property int lastExitCode: -1
        property string collectedOutput: ""

        function maybeCommit() {
            if (!streamFinished || !processExited) return;
            const entry = currentEntry;
            const isImg = currentIsImage;
            const output = collectedOutput.trim();
            const exitCode = lastExitCode;
            currentEntry = "";
            collectedOutput = "";
            streamFinished = false;
            processExited = false;
            lastExitCode = -1;

            if (exitCode === 0 && output.length > 0) {
                try {
                    const data = JSON.parse(output);
                    root.commitDecodedFavorite(entry, isImg, data);
                } catch (e) {
                    console.error("[Cliphist] Failed to parse favorite payload:", e);
                }
            } else {
                console.error("[Cliphist] Failed to decode favorite for entry:", entry, "exitCode:", exitCode);
            }
            Qt.callLater(root.processNextFavorite);
        }

        stdout: StdioCollector {
            id: decodeFavoriteCollector
            onStreamFinished: {
                decodeFavoriteProc.collectedOutput = decodeFavoriteCollector.text;
                decodeFavoriteProc.streamFinished = true;
                decodeFavoriteProc.maybeCommit();
            }
        }

        onExited: (exitCode, exitStatus) => {
            decodeFavoriteProc.lastExitCode = exitCode;
            decodeFavoriteProc.processExited = true;
            decodeFavoriteProc.maybeCommit();
        }
    }

    FileView {
        id: favoritesFileView
        path: Qt.resolvedUrl(root.favoritesFilePath)
        onLoaded: {
            const fileContents = favoritesFileView.text();
            try {
                const parsed = JSON.parse(fileContents);
                root.favorites = Array.isArray(parsed) ? parsed : [];
            } catch (e) {
                console.log("[Cliphist] Corrupt or empty favorites file, resetting. Error:", e);
                root.favorites = [];
                favoritesFileView.setText(JSON.stringify(root.favorites));
            }
            root.favoritesLoaded = true;
        }
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound) {
                root.favorites = [];
                favoritesFileView.setText(JSON.stringify(root.favorites));
            } else {
                console.log("[Cliphist] Error loading favorites file:", error);
            }
            root.favoritesLoaded = true;
        }
    }

    Component.onCompleted: {
        favoritesFileView.reload();
    }

    // Hyprland already launches its own wl-paste watchers from its session
    // config. Start ours only in a live Niri session (not an offline preview).
    readonly property bool watchNiriClipboard: WM.compositor === "niri"
        && !!Quickshell.env("NIRI_SOCKET") && !!Quickshell.env("WAYLAND_DISPLAY")

    component NiriClipboardWatcher: Scope {
        id: watcher
        required property string kind
        Process {
            id: watchProc
            command: ["bash", Quickshell.shellPath("scripts/clipboard/watch.sh"), watcher.kind, root.cliphistBinary]
            running: root.watchNiriClipboard
            stdout: SplitParser {
                onRead: line => {
                    if (line === "stored") root.refresh()
                }
            }
            onExited: (exitCode, exitStatus) => {
                if (!root.watchNiriClipboard) return
                // Another shell instance can own the session lock (75); other
                // unexpected exits retry more slowly to avoid a crash loop.
                watchRetry.interval = exitCode === 75 ? 3000 : 15000
                watchRetry.restart()
            }
        }
        Timer {
            id: watchRetry
            repeat: false
            onTriggered: {
                if (root.watchNiriClipboard) watchProc.running = true
            }
        }
    }

    NiriClipboardWatcher { kind: "text" }
    NiriClipboardWatcher { kind: "image" }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            delayedUpdateTimer.restart()
        }
    }

    Timer {
        id: delayedUpdateTimer
        interval: Config.options.hacks.arbitraryRaceConditionDelay
        repeat: false
        onTriggered: {
            root.refresh()
        }
    }

    Process {
        id: readProc
        property list<string> buffer: []

        command: [root.cliphistBinary, "list"]

        stdout: SplitParser {
            onRead: (line) => {
                readProc.buffer.push(line)
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.entries = readProc.buffer.slice()
            } else {
                // A failed refresh must not erase the last good view.
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus)
            }
            root.refreshInFlight = false
            if (root.refreshPending) Qt.callLater(root.refresh)
        }
    }

    IpcHandler {
        target: "cliphistService"

        function update(): void {
            root.refresh()
        }
    }
}
