.pragma library

// One contour for the bitmap clip and selected outline. Only the acute
// diagonal (top-left, bottom-right) is rounded; the opposite corners
// stay sharp. The inset follows the slanted edges' true normal distance.
function contour(width, height, slant, radius, inset) {
    const w = Math.max(0, width), h = Math.max(0, height);
    const s = Math.min(Math.max(0, slant), w / 2);
    const slope = h > 0 ? s / h : 0;
    const i = Math.max(0, Math.min(inset || 0, h / 2, (w-s) / 4));
    const dx = i * Math.sqrt(1 + slope * slope);
    const top = i, bottom = h - i;
    const tl = slope * top + dx;
    const tr = w - s + slope * top - dx;
    const bl = slope * bottom + dx;
    const br = w - s + slope * bottom - dx;
    const r = Math.max(0, Math.min(radius - i, (bottom-top)/2, (tr-tl)/2));
    return [
        ["M", tl+r, top],
        ["L", tr, top],
        ["L", br-r*slope, bottom-r],
        ["Q", br, bottom, br-r, bottom],
        ["L", bl, bottom],
        ["L", tl+r*slope, top+r],
        ["Q", tl, top, tl+r, top],
        ["Z"]
    ];
}

function trace(ctx, width, height, slant, radius, inset) {
    ctx.beginPath();
    for (const point of contour(width,height,slant,radius,inset)) {
        switch (point[0]) {
        case "M": ctx.moveTo(point[1],point[2]); break;
        case "L": ctx.lineTo(point[1],point[2]); break;
        case "Q": ctx.quadraticCurveTo(point[1],point[2],point[3],point[4]); break;
        case "Z": ctx.closePath(); break;
        }
    }
}

function svg(width,height,slant,radius,inset) {
    return contour(width,height,slant,radius,inset).map(point => point.join(" ")).join(" ");
}
