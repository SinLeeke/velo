.pragma library
// How the mouth follows a line of the lyrics: its syllables, spread over the time the line lasts.
// Works on the text in memory only; nothing is kept beyond the plan of the song that plays.

var MARKS = /[\u0300-\u036f]/g
function plain(text) { return String(text || "").toLowerCase().normalize("NFD").replace(MARKS, "") }

// A line that is not words: "♪", "(instrumental)", "...".
function isVoiceless(text) {
    const t = plain(text).replace(/[\[(].*?[\])]/g, m => /instrumental|solo|music|interlu/.test(m) ? "" : m)
    return !/[a-z\u00df-\uffff]/.test(t.replace(/[♩♪♫♬]/g, ""))
}

// "es" (also pt: every written vowel sounds) or "en" (silent e, ee = i, oo = u), by the small words.
function languageOf(text) {
    const words = plain(text).split(/[^a-z']+/)
    const en = new Set(["the", "you", "and", "i", "my", "is", "it", "to", "of", "in", "we", "your", "that", "i'm", "don't", "for", "on", "with", "be", "was"])
    const es = new Set(["que", "de", "la", "el", "y", "en", "te", "un", "no", "se", "los", "por", "mi", "tu", "con", "una", "lo", "o", "eu", "um", "nao", "voce", "e", "as", "os"])
    let a = 0, b = 0
    for (const w of words) { if (en.has(w)) ++a; if (es.has(w)) ++b }
    return a > b ? "en" : "es"
}

// [{ v: "a|e|i|o|u", shut: bool, gap: bool }]: the vowel, whether the lips meet before it (m, b, p)
// and whether the singer breathes before it (a comma, a dash).
function syllables(text, language) {
    const out = [], t = plain(text)
    let gap = false
    for (const token of t.match(/[a-z']+|[,;:.!?\u2026-]+|[^\sa-z',;:.!?\u2026-]+/g) || []) {
        if (/^[,;:.!?\u2026-]/.test(token)) { gap = out.length > 0; continue }
        const before = out.length
        if (/^[a-z']/.test(token)) latin(token, language || "es", out)
        else other(token, out)
        if (gap && out.length > before) out[before].gap = true
        if (out.length > before) gap = false
    }
    return out
}
function latin(word, language, out) {
    let w = word.replace(/'/g, "")
    if (!/[aeiouy]/.test(w)) { if (/m/.test(w)) out.push({ v: "u", shut: true, gap: false }); return }     // "mmm", "hm"
    if (language === "en") {
        if (/[aeiouy].*[^aeiouyl]e$/.test(w)) w = w.slice(0, -1)
        else if (/[aeiouy].*[^aeiouytd]ed$/.test(w)) w = w.slice(0, -2) + "d"
        w = w.replace(/ee|ea/g, "i").replace(/oo|ou(?!s)/g, "u").replace(/igh/g, "ai").replace(/^i$/, "ai")
    } else w = w.replace(/([gq])u([ei])/g, "$1$2")
    for (const g of w.match(/[^aeiouy]*[aeiouy]+/g) || []) {
        const cut = g.search(/[aeiouy]/), consonants = g.slice(0, cut), vowels = g.slice(cut)
        const shut = /[mbp][^mbp]?$/.test(consonants)
        if (language !== "en") {
            // Two open vowels are two syllables (ma-re-a); with i or u they are one (tie-ne).
            const open = vowels.replace(/[iuy]/g, "")
            if (open.length > 1) { for (let i = 0; i < open.length; ++i) out.push({ v: open[i], shut: i === 0 && shut, gap: false }); continue }
        }
        const v = vowels.replace(/[iuy]/g, "")[0] || vowels[0]
        out.push({ v: v === "y" ? "i" : v, shut: shut, gap: false })
    }
}
// Other alphabets: about one mouth per sign (Chinese, Japanese, Korean) or per two and a half letters.
function other(word, out) {
    const dense = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(word)
    const n = Math.max(1, Math.round(word.length / (dense ? 1 : 2.5)))
    for (let i = 0; i < n; ++i) {
        const code = word.charCodeAt(Math.min(word.length - 1, Math.floor(i * word.length / n)))
        out.push({ v: "aeiou"[code % 5], shut: code % 7 === 0, gap: false })
    }
}

// Nobody sings slower than this per syllable without letting go of the word: when a line has more
// room than words, the rest of it is music.
var SLOWEST = 460
var FASTEST = 90
// { steps: [{ at, v }], end }: from `at` (ms in the song) the mouth is v ("m" = shut) until the next.
// `room` is the time until the next line. The last syllable is held longest.
function plan(text, start, room, language) {
    const list = syllables(text, language), n = list.length
    if (n === 0) return { steps: [], end: start, n: 0 }
    let units = 0
    for (let i = 0; i < n; ++i) units += (list[i].gap ? 0.7 : 0) + (i === n - 1 ? 1.9 : 1)
    const unit = Math.max(FASTEST, Math.min(SLOWEST, room * 0.94 / units))
    const steps = []
    let t = start, last = ""
    for (let i = 0; i < n; ++i) {
        const s = list[i]
        if (s.gap) { steps.push({ at: Math.round(t), v: "m" }); t += 0.7 * unit }
        const length = (i === n - 1 ? 1.9 : 1) * unit
        // The lips meet for m, b, p; the same vowel twice needs a beat between, or she would just gape.
        const shut = s.shut || s.v === last ? Math.min(0.35 * unit, 110) : 0
        if (shut > 0 && i > 0) steps.push({ at: Math.round(t), v: "m" })
        steps.push({ at: Math.round(i > 0 ? t + shut : t), v: s.v })
        t += length
        last = s.v
    }
    t = Math.min(t, start + room)
    steps.push({ at: Math.round(t), v: "m" })
    return { steps: steps, end: Math.round(t), n: n }
}
// Index of the step at `ms`, -1 before the first.
function stepAt(steps, ms) {
    let lo = 0, hi = steps.length - 1, found = -1
    while (lo <= hi) {
        const mid = (lo + hi) >> 1
        if (steps[mid].at <= ms) { found = mid; lo = mid + 1 } else hi = mid - 1
    }
    return found
}

// The mouth to draw. `set` is the strip's way of opening it, `voice` how loud the singing is now
// (0..1, -1 = unknown): a thin voice opens it less, a full one more.
var softer = { loud: "said", said: "soft", hurt: "soft", soft: "soft" }
function shape(set, v, voice) {
    if (v === "" || v === "m") return ""          // shut = the frame's own mouth
    const s = voice >= 0 && voice < 0.16 ? softer[set] : voice > 0.86 && set === "said" ? "loud" : set
    return s + "." + v
}
