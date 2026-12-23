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
        const x = k > 0 ? k : 0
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
function flood(color, l) { const c = lch(color); return make(l, Math.max(0.13, Math.min(0.19, c.c * 1.3)), c.h) }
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

// The three roles of a cover, as { a, b, pop } in OKLCH: `a` and `b` blend, `pop` stands out.
// cover: { base, glow, colors: ["#rrggbb"] }, accent: the app preset's own pop.
// The colour that stands out is looked for in this order, so no hue is made up unless needed:
//  1. a colour of the cover itself, far enough from the two that blend;
//  2. the app's accent, when it is far enough from them;
//  3. the hue across from the blends.
function pick(cover, accent) {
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

    let pop = null, score = 0
    for (const c of list) {
        // On a grey cover any vivid colour stands out (the red of a black and white sleeve).
        const away = grey ? 180 : Math.min(apart(c.h, main.h), other.c >= GREY ? apart(c.h, other.h) : 180)
        if (c.c >= (grey ? 0.08 : 0.05) && away >= STANDS_OUT && c.c * away > score) { score = c.c * away; pop = c }
    }
    const own = lch(accent)
    if (!pop && (main.c < 0.015 || Math.min(apart(own.h, main.h), other.c >= GREY ? apart(own.h, other.h) : 180) >= STANDS_OUT))
        pop = own
    if (!pop) {
        const mid = other.c >= GREY ? main.h + ((other.h - main.h + 540) % 360 - 180) / 2 : main.h
        pop = { l: 0.7, c: 0.12, h: (mid + 180) % 360 }
    }
    return { a: main, b: other, pop: pop }
}

// The trio on the Now Playing room (`cover.veil` is its ground).
function of(cover, accent, dark) {
    const t = pick(cover, accent)
    const fill = readable(dark ? 0.76 : 0.64, Math.max(0.12, Math.min(0.19, t.pop.c * 1.25)), t.pop.h,
                          cover.veil, dark ? 5 : 3.4, dark)
    let ink = make(0.17, 0.035, t.pop.h)
    if (ratio(ink, fill) < 4.5)
        ink = Qt.rgba(1, 1, 1, 1)
    // The blends keep the cover's own chroma: a grey cover stays grey.
    const tone = (c, l) => readable(l, Math.min(0.16, c.c * 1.1), c.h, cover.veil, dark ? 3 : 2, dark)
    return { a: tone(t.a, dark ? 0.68 : 0.60), b: tone(t.b, dark ? 0.78 : 0.68), pop: fill, ink: ink }
}

// ---------------------------------------------------------------- the whole app from three colours
// One song, one light: every colour of the library world (grounds, inks, fills, glass, the light
// behind everything) comes out of one trio, a preset's or the playing cover's. The presets go
// through here too, so there is a single set of rules; scripts/check_contrast.py and
// tst_ColorWorld run this very function over the presets, the bench covers and the whole wheel.

// Brightest (dark) / darkest (light) luminance the light may reach under page text. The inks
// below are solved against it. LIGHT_OPEN: where only glass or nothing lies over the light.
const LIGHT_PAGE = { dark: 0.040, light: 0.70 }
const LIGHT_OPEN = { dark: 0.150, light: 0.52 }

function grey(y) { const v = gam(y); return Qt.rgba(v, v, v, 1) }
// 0..1: amber, gold, yellow. Dark and saturated they turn to mud: they need less chroma in the
// grounds and more light in the fills.
function warmth(h) {
    const d = apart(h, 88)
    return d >= 55 ? 0 : d <= 35 ? 1 : (55 - d) / 20
}
// How much a light made of these two colours is a gold (0..1). Dim gold is brown to the eye, so
// lava.frag keeps it either lit or out, and the glass over its brighter hearts takes more tint.
function goldness(a, b) {
    const w = c => { const o = lch(c); return warmth(o.h) * Math.min(1, o.c / 0.05) }
    return 0.5 * (w(a) + w(b))
}
// The lightness between lo and hi where a hue holds the most chroma (up to `c`), the lighter one
// on a draw: red stays red instead of turning salmon, yellow stays yellow instead of mustard.
function vivid(c, h, lo, hi) {
    let best = lo, most = -1
    for (let l = lo; l <= hi + 1e-6; l += 0.02) {
        const got = lch(make(l, c, h)).c
        if (got >= most - 0.003) { most = Math.max(most, got); best = l }
    }
    return best
}
function mixHue(a, b, t) { return (a + ((b - a + 540) % 360 - 180) * t + 360) % 360 }

// Two that blend must be two. When a cover gives one hue only, its partner is the neighbour that
// makes the richer light with it: yellow burns to orange, cyan sinks to blue, blue to violet.
function partner(h, away) {
    const near = h >= 20 && h < 110 ? h - 36 : h >= 110 && h < 290 ? h + 38 : h - 38
    const far = 2 * h - near
    return ((apart(near, away) >= STANDS_OUT || apart(near, away) >= apart(far, away) ? near : far) + 360) % 360
}

function world(trio, dark) {
    const A = trio.a, B = trio.b, P = trio.pop
    // A cover's average is duller than the cover looks: give the hue back (a grey one stays grey).
    const lively = c => c.c < 0.012 ? c.c : Math.min(0.19, 0.050 * Math.min(1, (c.c - 0.012) / 0.02) + c.c * 1.45)
    const ca = lively(A), cb = Math.max(lively(B), ca * 0.75 * Math.min(1, B.c / 0.012))
    const hb = A.c < 0.012 ? (B.c < 0.012 ? A.h : B.h) : B.c < 0.012 || apart(A.h, B.h) < 14 ? partner(A.h, P.h) : B.h
    const wa = A.c < 0.012 ? 0 : warmth(A.h), wb = B.c < 0.012 ? 0 : warmth(hb)

    // Grounds: nearly black (or white) with a breath of the song's hue.
    const n = Math.min(0.017, ca * 0.13) * (1 - 0.40 * wa)
    const g = (l, k) => make(l, n * k, A.h)
    const out = dark
        ? { bg: g(0.108, 0.8), surface1: g(0.190, 1), surface2: g(0.235, 1.15), surface3: g(0.290, 1.3) }
        : { bg: g(0.972, 0.55), surface1: g(0.992, 0.25), surface2: g(0.950, 0.8), surface3: g(0.915, 1.1) }
    const lit = grey(dark ? LIGHT_PAGE.dark : LIGHT_PAGE.light)
    const grounds = [out.bg, out.surface1, out.surface2, out.surface3, lit]
    // The ground hardest to read on: the lightest one in dark mode, the darkest in light mode.
    const worst = grounds.reduce((x, y) => (luminance(x) > luminance(y)) === dark ? x : y)

    out.text = make(dark ? 0.975 : 0.185, n * 0.35, A.h)
    out.textSecondary = readable(dark ? 0.815 : 0.415, n * 0.9, A.h, worst, 4.6, dark)
    out.textTertiary = readable(dark ? 0.700 : 0.480, n * 0.9, A.h, worst, dark ? 4.8 : 4.55, dark)
    out.textDisabled = make(dark ? 0.47 : 0.72, n, A.h)
    out.controlBorder = readable(dark ? 0.55 : 0.60, n * 1.2, A.h, worst, 3.1, dark)
    // Between a neutral grey and white: legible and calm on every ground.
    out.danger = readable(dark ? 0.72 : 0.52, 0.17, 22, worst, 4.55, dark)

    // The one that stands out: `accent` also reads as small text, `accentFill` is its vivid tone.
    const cp = Math.max(!dark && warmth(P.h) > 0 ? 0.17 : 0.125, Math.min(0.19, P.c * 1.2))
    // On paper a yellow can only be mustard: there it burns to orange, as far as it still stands
    // apart from the other two.
    let hp = P.h
    if (!dark && warmth(P.h) > 0) {
        hp = 47
        while (hp < P.h && Math.min(ca < 0.012 ? 180 : apart(hp, A.h), cb < 0.012 ? 180 : apart(hp, hb)) < STANDS_OUT + 2) hp += 2
        hp = mixHue(P.h, hp, warmth(P.h))
    }
    out.accent = readable(dark ? vivid(cp, hp, 0.72, 0.85) : 0.50, cp, hp, worst, dark ? 4.8 : 4.6, dark)
    out.accentFill = dark ? out.accent : readable(vivid(cp, hp, 0.50, 0.66), cp, hp, out.surface3, 3.1, false)
    // On paper a cool pop carries white ink, so it goes a little deeper; amber keeps its dark ink
    // while it is light enough for it.
    if (!dark && (warmth(hp) < 0.5 || ratio(make(0.17, 0.035, P.h), out.accentFill) < 4.6))
        for (let l = 0.62; l > 0.3 && ratio(Qt.rgba(1, 1, 1, 1), out.accentFill) < 5.35; l -= 0.01) out.accentFill = make(l, cp, hp)
    const af = lch(out.accentFill), at = lch(out.accent)
    out.accentHover = make(at.l + (dark ? 0.045 : -0.05), at.c, at.h)
    out.accentFillHover = make(af.l + (dark ? 0.04 : 0.02), af.c, af.h)
    const inkOn = (h, fills) => {
        const deep = make(0.17, 0.035, h), white = Qt.rgba(1, 1, 1, 1)
        const least = c => Math.min.apply(null, fills.map(f => ratio(c, f)))
        return least(deep) >= least(white) ? deep : white
    }
    out.accentInk = inkOn(P.h, [out.accent])
    out.accentFillInk = inkOn(P.h, [out.accentFill, out.accentFillHover])

    // The two that melt, as fills. A gold song glows (light fills, dark ink); any other is deep.
    // Beside a deep colour a gold neighbour leans towards it: burnt orange, never brown.
    const gold = wa > 0.5
    const hf = gold ? mixHue(hb, 66, 0.6 * (1 - wb)) : mixHue(hb, A.h, 0.45 * wb)
    const fill = (h, c, l) => {
        let x = make(l, c, h)
        for (let i = 0; !gold && i < 30 && ratio(Qt.rgba(1, 1, 1, 1), x) < 4.7; ++i) x = make(l -= 0.01, c, h)
        return x
    }
    out.blendA = fill(A.h, Math.min(gold ? 0.15 : 0.17, ca), gold ? 0.82 : 0.525)
    out.blendB = fill(hf, Math.min(gold ? 0.15 : 0.17, cb), gold ? 0.77 : 0.565)
    out.blendInk = gold ? make(0.18, 0.03, A.h) : Qt.rgba(1, 1, 1, 1)
    // The melting pair as an ink, on every ground and on the wash of a chosen row.
    const chosen = over(out.blendA, dark ? 0.20 : 0.12, worst)
    out.blendText = readable(dark ? 0.84 : 0.44, Math.min(0.10, ca * 0.8), mixHue(A.h, hb, 0.35), chosen, 4.6, dark)

    // The satin of a raised piece (buttons, tiles) and the same under the pointer: enough of the
    // song's hue to belong, little enough of a yellow not to turn olive.
    const cs = Math.min(0.065, ca * 0.55) * (1 - 0.62 * wa)
    out.satin = make(dark ? 0.300 : 0.925, dark ? cs : cs * 0.45, A.h)
    out.satinHover = make(dark ? 0.345 : 0.895, dark ? cs * 1.1 : cs * 0.6, A.h)

    // Glass and the light itself. The light is scaled in linear light by the shader, so these
    // carry only hue and saturation; gold leans to amber and loses chroma (candle, not mud).
    out.glassTint = make(dark ? 0.135 : 0.985, n * (dark ? 0.9 : 0.4), A.h)
    out.glassSolid = make(dark ? 0.215 : 0.965, n * 1.1, A.h)
    const beam = (h, c, w) => {
        const hue = h < 105 ? mixHue(h, 82, 0.50 * w) : h
        const k = Math.min(0.22, c * (dark ? 1.35 : 0.95)) * (1 - 0.25 * w)
        return make(dark ? vivid(k, hue, 0.62, 0.84) : 0.80 + 0.06 * w, k, hue)
    }
    out.lightA = beam(A.h, ca, wa)
    out.lightB = beam(hb, cb, wb)
    out.lightPop = make(dark ? 0.86 : 0.78, cp * 0.8, P.h)
    return out
}
function over(top, alpha, base) {
    const f = (t, b) => t * alpha + b * (1 - alpha)
    return Qt.rgba(f(top.r, base.r), f(top.g, base.g), f(top.b, base.b), 1)
}
