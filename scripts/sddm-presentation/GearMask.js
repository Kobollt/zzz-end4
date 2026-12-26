.pragma library
// Six physical bridges, only masked ordinal positions. No password characters.
var slots = 6
function mod(value, divisor) { return ((value % divisor) + divisor) % divisor }
function smooth(t) { t = Math.max(0, Math.min(1, t)); return t*t*(3-2*t) }
// Swap one mask near arrival, at a nonzero opacity if the bridge was occupied.
// Because the same continuous angle is used in reverse, deleting restores the
// previous cycle's ordinal rather than retaining a newer overlay.
function slotState(step, index) {
    step = Math.max(0, step)
    const current = Math.floor(step + 0.20 + 1e-8)
    const position = current - mod(current-index, slots)
    if(position <= 0) return { position: 0, opacity: 0, current: false }
    const age = step-position
    const floor = 0.30
    let opacity = 1
    if(age < 0) {
        const entered = smooth((age+0.20)/0.20)
        const start = position > slots ? floor : 0
        opacity = start+(1-start)*entered
    } else {
        const beforeNext = slots-age
        if(beforeNext < 0.82)
            opacity = 1-(1-floor)*smooth((0.82-beforeNext)/0.62)
    }
    return { position: position, opacity: opacity, current: position===current }
}
