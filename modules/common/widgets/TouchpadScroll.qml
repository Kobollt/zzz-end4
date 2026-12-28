import QtQuick
import "../functions/WheelIntent.js" as Wheel

MouseArea {
    id: root
    required property Flickable view
    property real gain: 2.5
    property bool horizontal: view.contentWidth > view.width && view.contentHeight <= view.height
    property real velocity: 0
    property double lastSample: 0
    property Timer release: Timer {
        interval: 52
        onTriggered: root.finish(Date.now())
    }

    // A non-blocking WheelHandler cannot conditionally consume a pointer
    // event; a blocking one swallows ignored detents. MouseArea's accepted
    // flag really passes declined wheel events on to the native Flickable.
    // Put the wheel surface behind delegates and nested controls, with no
    // accepted mouse buttons, and keep it aligned to the viewport.
    parent: view.contentItem
    x: view.contentX
    y: view.contentY
    width: view.width
    height: view.height
    z: -1
    acceptedButtons: Qt.NoButton
    scrollGestureEnabled: true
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
        const delta = Wheel.deltas(event)
        const phase = event.phase
        const detent = delta.detent
        const span = horizontal ? view.contentWidth - view.width : view.contentHeight - view.height
        // Horizontal strips use the actual horizontal gesture; retain the
        // vertical-wheel mapping when no horizontal component dominates.
        const movement = horizontal && delta.horizontal ? delta.x : delta.y
        event.accepted = false
        if (detent || phase === Qt.ScrollBegin || phase === Qt.ScrollMomentum) resetMotion()
        // Preserve Qt's native wheel acceleration for ordinary detents, and
        // let a native two-axis Flickable handle a sideways gesture itself.
        if ((detent && (!horizontal || delta.horizontal)) || (!horizontal && delta.horizontal)
                || span <= 0 || !view.interactive) return
        if (phase === Qt.ScrollBegin || view.flicking && movement) view.cancelFlick()
        if (movement) {
            const origin = horizontal ? view.originX : view.originY
            const before = horizontal ? view.contentX : view.contentY
            const next = Math.max(origin, Math.min(origin + span, before - movement * (detent ? 1 : gain)))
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
