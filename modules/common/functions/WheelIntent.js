.pragma library

// Qt/Wayland has already applied the compositor's natural-scrolling choice
// to the sign of both deltas. `event.inverted` describes that choice, not an
// instruction to negate them again. Unphased 120-angle detents are mouse
// wheel steps, including devices reported as TouchPad by some Wayland seats.
function deltas(event) {
    const ax = event.angleDelta.x
    const ay = event.angleDelta.y
    const px = event.pixelDelta.x
    const py = event.pixelDelta.y
    const detent = event.phase === Qt.NoScrollPhase && (ax || ay) !== 0
        && ax % 120 === 0 && ay % 120 === 0
    const pixelBased = !detent && (px !== 0 || py !== 0)
    const x = pixelBased ? px : ax
    const y = pixelBased ? py : ay
    return { x, y, detent, pixelBased, horizontal: Math.abs(x) > Math.abs(y) }
}

function dominant(event) {
    const d = deltas(event)
    return d.horizontal ? d.x : d.y
}
