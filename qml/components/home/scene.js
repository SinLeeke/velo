.pragma library
.import "../../theme/trio.js" as Trio

// The two lights of a scene from its cover's palette (glass/CoverSampler): only hues the cover has.
// With one hue alone the second is the same one, deeper; a grey cover lights in grey.
function lights(palette, dark) {
    const list = [palette.base, palette.glow].concat((palette.colors || []).map(c => Qt.color(c))).map(c => Trio.lch(c))
    const a = list.find(c => c.c >= Trio.GREY) || list[0]
    const grey = a.c < Trio.GREY
    let b = null, best = 0
    for (const c of list) {
        const away = Trio.apart(c.h, a.h)
        if (!grey && c.c >= Trio.GREY && away >= 14 && c.c * Math.min(away, 60) > best) { best = c.c * Math.min(away, 60); b = c }
    }
    const lit = (c, h, deep) => {
        const k = grey ? c * 0.6 : Math.min(0.21, 0.05 + c * 1.5)
        const l = (dark ? Trio.vivid(k, h, 0.60, 0.82) : 0.80) - deep
        return Trio.make(l, k, h)
    }
    return { a: lit(a.c, a.h, 0), b: b ? lit(b.c, b.h, 0) : lit(a.c, a.h, dark ? 0.14 : 0.08) }
}
