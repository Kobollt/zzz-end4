.pragma library
// Select only existing, directly registered local MPRIS audio players.
// A proxy (playerctld) mirrors metadata/capabilities and is not a second player.
function name(player) { return String(player?.dbusName || "").toLowerCase() }
function isProxy(player) {
    return /^org\.mpris\.mediaplayer2\.playerctld(?:\.|$)/.test(name(player))
}
function hasMpvIdentity(player) {
    return !!player && (/(^|[ ._-])mpv([ ._-]|$)/i.test([player.identity,player.desktopEntry].join(" "))
        || /^org\.mpris\.mediaplayer2\.mpv(?:[._-]|$)/.test(name(player)))
}
function hasSyncSoundIdentity(player) {
    return !!player && (/^syncsound$/i.test(String(player.identity || ""))
        || /^com\.syncsound\.syncsound(?:\.desktop)?$/i.test(String(player.desktopEntry || ""))
        || /^org\.mpris\.mediaplayer2\.syncsound(?:\.instance\d+)?$/.test(name(player)))
}
function isMpv(player) { return !isProxy(player) && hasMpvIdentity(player) }
function isSyncSound(player) { return !isProxy(player) && hasSyncSoundIdentity(player) }
function isLocalIdentity(player) { return hasSyncSoundIdentity(player) || hasMpvIdentity(player) }
function isLocalPlayer(player) { return isMpv(player) || isSyncSound(player) }
// An idle MPRIS bus can outlive its track. Read trackTitle in the binding
// so metadata arriving on the same bus restores the card without a reconnect.
function hasTitle(player) {
    const title = String(player?.trackTitle ?? "").trim()
    return title.length > 0 && !/^(untitled|без названия)$/i.test(title)
}
function chooseLocalPlayer(active, players, enabled) {
    if (!enabled) return null
    const direct = []
    for (const player of players || []) if (isLocalPlayer(player) && hasTitle(player)) direct.push(player)
    // Require membership, not a lingering selected object from a closed bus.
    const preferred = direct.find(player => player === active || (name(player) && name(player) === name(active)))
    if (preferred?.isPlaying) return preferred
    const playing = direct.find(player => !!player.isPlaying)
    if (playing) return playing
    return preferred || direct.find(player => isSyncSound(player)) || direct[0] || null
}
// Compatibility for other existing tests/consumers of the narrower selector.
function chooseMpv(active, players, enabled) {
    const direct = []
    for (const player of players || []) if (isMpv(player)) direct.push(player)
    return chooseLocalPlayer(active, direct, enabled)
}
