import QtQuick

WheelHandler {
    required property Flickable view
    property real gain: 2.5
    target: null
    acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
    onWheel: event => {
        const angle = event.angleDelta.y
        const pixels = event.pixelDelta.y
        // Some Wayland seats report mouse detents as unphased TouchPad events.
        if (event.phase === Qt.NoScrollPhase && angle && angle % 120 === 0) {
            event.accepted = false
            return
        }
        const dy = pixels || angle
        const span = view.contentHeight - view.height
        if (!dy || span <= 0 || !view.interactive || Math.abs(event.pixelDelta.x) > Math.abs(dy)) {
            event.accepted = false
            return
        }
        view.cancelFlick()
        const y = Math.max(view.originY, Math.min(view.originY + span, view.contentY - dy * gain))
        event.accepted = y !== view.contentY
        if (event.accepted) view.contentY = y
    }
}
