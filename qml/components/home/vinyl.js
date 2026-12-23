.pragma library
.import "../../theme/trio.js" as Trio

// What a record is pressed in: two colours of its own cover (never one it does not have) and one of
// four pressings, always the same for the same list. Colours are kept by cover, so a record that was
// seen once has its colours before it leaves the sleeve.
const known = {}
let kept = 0

// The cover's hue, deep enough to look poured; a grey cover gives grey vinyl.
function deep(c, l, least, most) { return c.c < 0.03 ? Trio.make(l, c.c, c.h) : Trio.make(l, Math.max(least, Math.min(most, c.c * 1.45)), c.h) }
function tones(palette, accent) {
    const t = Trio.pick(palette, accent)
    const one = t.a.c < 0.03 || t.b.c < 0.03 || Trio.apart(t.a.h, t.b.h) < 12
    return { a: deep(t.a, one ? 0.50 : 0.57, 0.12, 0.20), b: deep(t.b, one ? 0.78 : 0.69, 0.10, 0.18) }
}
function keep(url, palette, accent) {
    if (kept > 200) { for (const k in known) delete known[k]; kept = 0 }
    if (!known[url]) ++kept
    known[url] = tones(palette, accent)
    return known[url]
}
// 0..1, always the same for the same words.
function seed(words) {
    let h = 2166136261
    for (let i = 0; i < words.length; ++i) h = Math.imul(h ^ words.charCodeAt(i), 16777619)
    return ((h >>> 0) % 9973) / 9973
}
function style(words) { return Math.floor(seed(words + "~") * 4) }

// The list that sounds: «Tus me gusta» has two names in Spotify, a song is not a context.
function sounds(entry, contextUri, trackUri) {
    if (!entry || !entry.uri) return false
    if (entry.kind === "track" || entry.kind === "episode") return trackUri === entry.uri
    if (contextUri === "") return false
    return contextUri === entry.uri || (entry.kind === "liked" && /:collection$/.test(contextUri))
}
