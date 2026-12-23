.pragma library
// Where Veli can stand on the bar without covering anything that matters: looks at what the page
// has right behind her strip of the window. Small controls weigh far more than words, words more
// than pictures; wide clickable rows weigh nothing (only their buttons and their text do).

// Everything of interest that touches `band` (in `root`'s coordinates): { x, y, w, h, weight, control }.
function survey(from, root, band, skip) {
    const out = [], left = { n: 5000 }
    walk(from, root, band, skip, out, left, 0)
    return out
}
function walk(item, root, band, skip, out, left, depth) {
    const kids = item.children
    for (let i = 0; i < kids.length; ++i) {
        const c = kids[i]
        if (!c.visible || c.opacity < 0.05 || skip.includes(c) || --left.n < 0 || depth > 48) continue
        const p = c.mapToItem(root, 0, 0), empty = !(c.width > 0 && c.height > 0)
        const meets = !empty && p.x < band.x + band.w && p.x + c.width > band.x && p.y < band.y + band.h && p.y + c.height > band.y
        if (!meets && !empty) continue
        if (meets) {
            const mark = read(c, band)
            if (mark) { mark.x += p.x; mark.y = p.y; out.push(mark); if (mark.control) continue }
        }
        walk(c, root, band, skip, out, left, depth + 1)
    }
}
function read(c, band) {
    if (typeof c.text === "string" && typeof c.contentWidth === "number" && typeof c.clicked !== "function") {
        if (c.text === "") return null
        const w = Math.min(c.width, c.contentWidth)       // the words, not the room they were given
        const free = c.width - w
        return { x: c.horizontalAlignment === 4 ? free / 2 : c.horizontalAlignment === 2 ? free : 0, y: 0, w: w, h: c.height, weight: 1, control: false }
    }
    if ((typeof c.clicked === "function" || typeof c.containsMouse === "boolean") && c.enabled !== false)
        return c.width <= Math.min(220, 0.3 * band.w) && c.height <= 72 ? { x: 0, y: 0, w: c.width, h: c.height, weight: 6, control: true } : null
    if (typeof c.paintedWidth === "number" && c.source !== undefined && c.width < 0.4 * band.w)
        return { x: 0, y: 0, w: c.width, h: c.height, weight: 0.35, control: false }
    return null
}
// How much she would cover standing with her body at x..x+w: widths she hides, by weight; a control
// counts whole as soon as she touches it.
function cost(marks, x, w) {
    let sum = 0
    for (const m of marks) {
        const over = Math.min(x + w, m.x + m.w) - Math.max(x, m.x)
        if (over > 0) sum += m.weight * (m.control ? 40 : over)
    }
    return sum
}
// The best x in 0..max for a body `w` wide that starts `inset` inside her box. She only leaves
// where she is for a place clearly better, and prefers a near one. `avoid`: x to stay away from.
function best(marks, x0, max, inset, w, avoid) {
    let at = x0, low = Infinity
    for (let x = 0; x <= max; x += 6) {
        const c = cost(marks, x + inset, w) + 0.03 * Math.abs(x - x0) + (avoid >= 0 && Math.abs(x + inset + w / 2 - avoid) < 1.6 * w ? 300 : 0)
        if (c < low) { low = c; at = x }
    }
    const here = cost(marks, x0 + inset, w) + (avoid >= 0 && Math.abs(x0 + inset + w / 2 - avoid) < 1.6 * w ? 300 : 0)
    return here - low > 24 ? at : x0
}
// The control under a point, if any.
function controlAt(marks, x, y, margin) {
    for (const m of marks) if (m.control && x >= m.x - margin && x <= m.x + m.w + margin && y >= m.y - margin && y <= m.y + m.h + margin) return m
    return null
}
