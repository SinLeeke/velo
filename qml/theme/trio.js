.pragma library

// Three colours from a cover: two that blend and one that stands out (OKLCH).
// Evaluated once per palette change, never per frame.

function lin(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
function gam(v) { return v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055 }
function luminance(c) { return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b) }
function ratio(a, b) {
    const x = luminance(a), y = luminance(b)
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}
// QML colour -> { l: 0..1, c, h: degrees }
function lch(color) {
    const r = lin(color.r), g = lin(color.g), b = lin(color.b)
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
    const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
    return { l: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
             c: Math.hypot(A, B), h: (Math.atan2(B, A) * 180 / Math.PI + 360) % 360 }
}
// The colour at (l, c, h); chroma gives way until it fits in sRGB.
function make(l, c, h) {
    const a = Math.cos(h * Math.PI / 180), b = Math.sin(h * Math.PI / 180)
    for (let k = c; ; k -= 0.008) {
        const x = Math.max(0, k)
        const L = Math.pow(l + 0.3963377774 * a * x + 0.2158037573 * b * x, 3)
        const M = Math.pow(l - 0.1055613458 * a * x - 0.0638541728 * b * x, 3)
        const S = Math.pow(l - 0.0894841775 * a * x - 1.291485548 * b * x, 3)
        const rgb = [4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S,
                     -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S,
                     -0.0041960863 * L - 0.7034186147 * M + 1.707614701 * S]
        if (x === 0 || rgb.every(v => v >= -0.002 && v <= 1.002)) {
            const p = rgb.map(v => gam(Math.max(0, Math.min(1, v))))
            return Qt.rgba(p[0], p[1], p[2], 1)
        }
    }
}
// No hue worth filling a window with.
function dull(color) { return lch(color).c < 0.055 }
// Same hue at the given lightness, with enough chroma to fill a large surface.
function vivid(color, l) { const c = lch(color); return make(l, Math.max(0.13, Math.min(0.19, c.c * 1.3)), c.h) }
function apart(a, b) { const d = Math.abs(a - b) % 360; return Math.min(d, 360 - d) }

// Same hue and chroma, moved in lightness (away from `ground`) until it reaches `minimum`:1 on it.
function readable(l, c, h, ground, minimum, dark) {
    let out = make(l, c, h)
    for (let i = 0; i < 40 && ratio(out, ground) < minimum; ++i) {
        l += dark ? 0.015 : -0.015
        out = make(l, c, h)
    }
    return out
}

const GREY = 0.035        // below this chroma a colour has no hue worth comparing
const STANDS_OUT = 55     // degrees from both blends

// cover: { base, glow, colors: ["#rrggbb"], veil }, accent: the app preset's own accentFill.
// The colour that stands out is looked for in this order, so no hue is made up unless needed:
//  1. a colour of the cover itself, far enough from the two that blend;
//  2. the app's accent, when it is far enough from them;
//  3. the hue across from the blends.
function of(cover, accent, dark) {
    const base = lch(cover.base), glow = lch(cover.glow)
    const list = (cover.colors || []).map(c => lch(Qt.color(c)))
    const main = base.c >= GREY ? base : glow
    const grey = main.c < GREY

    // Second blend: the neighbour on the wheel closest to 35 degrees away, else the vivid swatch.
    let other = glow
    let best = 1e9
    for (const c of [glow].concat(list)) {
        const d = apart(c.h, main.h)
        if (c.c >= GREY && d >= 14 && d <= 75 && Math.abs(d - 35) < best) { best = Math.abs(d - 35); other = c }
    }

    let pop = null
    if (!grey) {
        let score = 0
        for (const c of list) {
            const away = Math.min(apart(c.h, main.h), other.c >= GREY ? apart(c.h, other.h) : 180)
            if (c.c >= 0.05 && away >= STANDS_OUT && c.c * away > score) { score = c.c * away; pop = c }
        }
    }
    const own = lch(accent)
    if (!pop && (grey || Math.min(apart(own.h, main.h), other.c >= GREY ? apart(own.h, other.h) : 180) >= STANDS_OUT))
        pop = own
    if (!pop) {
        const mid = other.c >= GREY ? main.h + ((other.h - main.h + 540) % 360 - 180) / 2 : main.h
        pop = { l: 0.7, c: 0.15, h: (mid + 180) % 360 }
    }

    const fill = readable(dark ? 0.76 : 0.64, Math.max(0.12, Math.min(0.19, pop.c * 1.25)), pop.h,
                          cover.veil, dark ? 5 : 3.4, dark)
    let ink = make(0.17, 0.035, pop.h)
    if (ratio(ink, fill) < 4.5)
        ink = Qt.rgba(1, 1, 1, 1)
    // The blends keep the cover's own chroma: a grey cover stays grey.
    const tone = (c, l) => readable(l, Math.min(0.16, c.c * 1.1), c.h, cover.veil, dark ? 3 : 2, dark)
    return { a: tone(main, dark ? 0.68 : 0.60), b: tone(other, dark ? 0.78 : 0.68), pop: fill, ink: ink }
}
