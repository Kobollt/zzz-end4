import QtQuick

// A dock overlay has a requested state and a presentation state. The latter
// lives through the entire exit; the caller owns focus and content lifetime.
// This object has no timers/frame callbacks and doesn't change any config.
QtObject {
    id: motion
    property string variant: "options"
    property bool requested: false
    property bool ready: true
    property bool reducedMotion: false
    // Suspension is distinct from closing. Keep the requested page/loader
    // alive while the secure session lock hides the window and removes input.
    property bool suspended: false
    property bool resumeWithoutAnimation: false
    property real progress: 0
    property bool initialized: false

    readonly property bool running: driver.running
    readonly property bool mounted: requested || running || progress > 0.0001
    readonly property bool interactive: requested && ready && !suspended
    // The SDDM GIF/video → gear presentation traverses one solid skewed
    // shutter in 610/440 ms. Keep that deliberate pacing, not a decorative
    // line sweep. Every visual is derived from one reversible phase.
    readonly property int enterDuration: 610
    readonly property int exitDuration: 440

    function stage(a, b) {
        return Math.max(0, Math.min(1, (progress - a) / (b - a)))
    }
    function easeStage(a, b) {
        const t = stage(a, b)
        return t * t * (3 - 2 * t)
    }
    // Full-screen sibling shutters cover the scene at the midpoint. The
    // old/new composition switches there, just like the SDDM presentation;
    // no panel ghost or dark fade is visible ahead of the reveal.
    readonly property real backdropOpacity: progress >= 0.5 ? 1 : 0
    readonly property real surfaceOpacity: backdropOpacity
    readonly property real settle: easeStage(0.46, 1)
    readonly property real offsetX: (variant === "storage" ? -12 : variant === "more" ? 9 : 0) * (1 - settle)
    readonly property real offsetY: (variant === "wallpapers" ? -10 : variant === "options" ? 8 : 0) * (1 - settle)
    readonly property real surfaceScale: 1 + (variant === "options" ? 0.065 : variant === "wallpapers" ? 0.045 : variant === "more" ? 0.035 : 0.018) * (1 - settle)
    readonly property real edgeOpacity: (reducedMotion || suspended) ? 0 : (progress > 0.0001 && progress < 0.9999 ? 1 : 0)

    function retarget() {
        if (!initialized)
            return
        const goal = requested && ready ? 1 : 0
        // Cancel at the actual current value. Reversal never resets to 0/1
        // or replays a one-shot entrance over an already visible surface.
        const from = progress
        driver.stop()
        if (suspended) {
            resumeWithoutAnimation = requested
            progress = goal
            return
        }
        if (resumeWithoutAnimation) {
            // If content becomes ready only after unlock, present it at the
            // settled endpoint rather than replaying a cold opening shutter.
            if (!requested || ready) resumeWithoutAnimation = false
            progress = goal
            return
        }
        if (reducedMotion || Math.abs(goal - from) < 0.001) {
            progress = goal
            return
        }
        driver.from = from
        driver.to = goal
        driver.duration = Math.max(80, Math.round((goal > from ? enterDuration : exitDuration) * Math.abs(goal - from)))
        driver.easing.type = Easing.InOutCubic
        driver.start()
    }

    onRequestedChanged: retarget()
    onReadyChanged: retarget()
    onReducedMotionChanged: retarget()
    onSuspendedChanged: retarget()
    Component.onCompleted: {
        initialized = true
        retarget()
    }

    property NumberAnimation driver: NumberAnimation {
        target: motion
        property: "progress"
    }
}
