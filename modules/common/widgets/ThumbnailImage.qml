import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services

/**
 * Thumbnail image. It currently generates to the right place at the right size, but does not handle metadata/maintenance on modification.
 * See Freedesktop's spec: https://specifications.freedesktop.org/thumbnail-spec/thumbnail-spec-latest.html
 */
StyledImage {
    id: root

    property bool generateThumbnail: true
    property int generationPriority: 0
    required property string sourcePath
    property string thumbnailSizeName: Images.thumbnailSizeNameForDimensions(sourceSize.width, sourceSize.height)
    property string cacheVariant: ""
    // Prefer existing higher-resolution cache files, but generate new ones
    // only at the actual bounded tile size. No old cache files are deleted.
    property string legacyCacheVariant: ""
    property bool legacyMissing: false
    readonly property bool checkingLegacy: legacyCacheVariant.length > 0 && !legacyMissing
    property int thumbnailMaxSize: Images.thumbnailSizes[thumbnailSizeName] ?? 1024
    property string attemptedPath: ""
    property string thumbnailPath: {
        if (sourcePath.length == 0) return "";
        const resolvedUrlWithoutFileProtocol = FileUtils.trimFileProtocol(`${Qt.resolvedUrl(sourcePath)}`);
        const encodedUrlWithoutFileProtocol = resolvedUrlWithoutFileProtocol.split("/").map(part => encodeURIComponent(part)).join("/");
        const md5Hash = Qt.md5(`file://${encodedUrlWithoutFileProtocol}`);
        return `${Directories.genericCache}/thumbnails/${checkingLegacy ? legacyCacheVariant : cacheVariant || thumbnailSizeName}/${md5Hash}.png`;
    }
    source: thumbnailPath

    asynchronous: true
    smooth: true
    mipmap: false

    opacity: status === Image.Ready ? 1 : 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // A recycled tile can keep exactly the same probe dimensions while
    // switching to a new file. Generate on a missing cache texture, not just
    // geometry changes. One in-flight process per tile; stale completions
    // cannot replace the current texture.
    function ensureGeneration() {
        if (checkingLegacy || !generateThumbnail || status !== Image.Error || !sourcePath || !thumbnailPath
                || attemptedPath === thumbnailPath || thumbnailGeneration.running) return
        ThumbnailScheduler.request(root, startGeneration, () => root.generationPriority)
    }
    function startGeneration() {
        if (checkingLegacy || !generateThumbnail || status !== Image.Error || !sourcePath || !thumbnailPath
                || attemptedPath === thumbnailPath || thumbnailGeneration.running) return false
        attemptedPath = thumbnailPath
        thumbnailGeneration.destination = FileUtils.trimFileProtocol(thumbnailPath)
        // FolderListModel supplies a raw local path. Preserve literal spaces,
        // apostrophes and percent signs rather than re-encoding it as a URL.
        const rawPath = String(sourcePath)
        let input = FileUtils.trimFileProtocol(rawPath)
        if (rawPath.startsWith("file://")) {
            try { input = decodeURIComponent(input) } catch (_) {}
        }
        thumbnailGeneration.inputPath = input
        thumbnailGeneration.maxSize = Math.max(1, thumbnailMaxSize)
        thumbnailGeneration.running = true
        return true
    }
    function reloadThumbnail() {
        source = ""
        source = Qt.binding(() => root.thumbnailPath)
    }
    onSourcePathChanged: legacyMissing = false
    onStatusChanged: if (status === Image.Error) {
        if (checkingLegacy) legacyMissing = true
        else Qt.callLater(ensureGeneration)
    }
    onThumbnailPathChanged: {
        attemptedPath = ""
        Qt.callLater(ensureGeneration)
    }
    onGenerateThumbnailChanged: {
        if (generateThumbnail) Qt.callLater(ensureGeneration)
        else if (!thumbnailGeneration.running) ThumbnailScheduler.release(root)
    }
    Component.onDestruction: ThumbnailScheduler.release(root)
    Process {
        id: thumbnailGeneration
        property string inputPath
        property string destination
        property int maxSize
        // Paths are positional argv, not interpolated into shell code.
        // Generate an atomic file only within the thumbnail cache.
        command: ["bash", "-c",
            'mkdir -p -- "$(dirname -- "$2")" || exit 2; [ -s "$2" ] && exit 0; tmp=$(mktemp "$(dirname -- "$2")/.thumbnail.XXXXXX.png") || exit 2; trap \'rm -f -- "$tmp"\' EXIT; magick -limit thread 2 "$1[0]" -resize "${3}x${3}>" "$tmp" && mv -f -- "$tmp" "$2" && exit 1; exit 2',
            "thumbnail", inputPath, destination, String(maxSize)]
        onExited: (exitCode, exitStatus) => {
            ThumbnailScheduler.release(root)
            if (destination === FileUtils.trimFileProtocol(root.thumbnailPath)) {
                if (exitCode === 0 || exitCode === 1) root.reloadThumbnail()
            } else Qt.callLater(root.ensureGeneration)
        }
    }
}
