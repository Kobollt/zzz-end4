.pragma library

// Opacity culling leaves layout, focus, search visibility and contentHeight
// untouched, unlike visible=false on an item managed by a ColumnLayout.
// Overscan keeps upcoming delegates ready at the edge of a fast swipe.
function find(item) {
    for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
        if (ancestor.optionsScrollViewport !== undefined) return ancestor.optionsScrollViewport
    }
    return null
}

function near(item, viewport) {
    if (!viewport) return true
    let y = 0
    let ancestor = item
    for (; ancestor && ancestor !== viewport.contentItem; ancestor = ancestor.parent) y += ancestor.y
    if (!ancestor) return true
    const overscan = 180
    const top = viewport.optionsCullBand ?? viewport.contentY
    const bandSize = viewport.optionsCullBandSize ?? 0
    return y + item.height >= top - overscan
        && y <= top + bandSize + viewport.height + overscan
}
