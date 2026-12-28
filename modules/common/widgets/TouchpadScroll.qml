import QtQuick

WheelHandler {
    id: root
    required property Flickable view
    property real gain: 2.5
    property bool horizontal: false
    property real velocity: 0
    property double lastSample: 0
    property Timer release: Timer {
        interval: 52
        onTriggered: root.finish(Date.now())
    }

    target: null
    acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
    onWheel: event => handleWheel(event, Date.now())

    function resetMotion() {
        release.stop()
        velocity = 0
        lastSample = 0
    }

    function finish(now) {
        const speed = velocity * Math.max(0, 1 - (now - lastSample) / 135)
        resetMotion()
        if (!view.visible || !view.interactive || !view.enabled || view.dragging || Math.abs(speed) < 70) return
        // Let Qt integrate deceleration and stop at the current model bounds.
        const cap = Math.min(2400, view.maximumFlickVelocity)
        const v = Math.max(-cap, Math.min(cap, speed))
        view.flick(horizontal ? v : 0, horizontal ? 0 : v)
    }

    function handleWheel(event, now) {
        const angle = event.angleDelta.y
        const pixels = event.pixelDelta.y
        const phase = event.phase
        // Some Wayland seats report mouse detents as unphased TouchPad events.
        const detent = phase === Qt.NoScrollPhase && angle !== 0 && angle % 120 === 0
        const span = horizontal ? view.contentWidth - view.width : view.contentHeight - view.height
        const dy = pixels || angle
        event.accepted = false
        if (detent || phase === Qt.ScrollBegin || phase === Qt.ScrollMomentum) resetMotion()
        if ((detent && !horizontal) || span <= 0 || !view.interactive || Math.abs(event.pixelDelta.x) > Math.abs(dy)) return
        if (phase === Qt.ScrollBegin || view.flicking && dy) view.cancelFlick()
        if (dy) {
            const origin = horizontal ? view.originX : view.originY
            const before = horizontal ? view.contentX : view.contentY
            const next = Math.max(origin, Math.min(origin + span, before - dy * (detent ? 1 : gain)))
            if (next === before) {
                resetMotion()
                return
            }
            if (horizontal) view.contentX = next
            else view.contentY = next
            event.accepted = true
            // Never add a second coast on top of compositor momentum.
            if (detent || phase === Qt.ScrollMomentum) return
            const distance = before - next
            const dt = lastSample ? Math.max(1, now - lastSample) : 16
            if (dt > 85 || distance * velocity < 0) velocity = 0
            const alpha = 1 - Math.exp(-dt / 32)
            velocity += (distance * 1000 / dt - velocity) * alpha
            lastSample = now
            // Some seats omit the zero-delta ScrollEnd.
            release.restart()
        }
        if (phase === Qt.ScrollEnd && lastSample) {
            event.accepted = true
            finish(now)
        }
    }
}
