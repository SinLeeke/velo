.pragma library
.import "lips.js" as Lips
.import "lexicon.js" as Lexicon
// Veli's decisions, without QML: what she does for each situation, how a song makes her feel, which
// dance suits it, when she sings and when the next frame is due. To add a state: a strip in
// veli_acting.py or veli_songs.py and a row in a table here.

// --- moods: the first row that holds wins --------------------------------------------------------
// c: djSpeaking, searching, offline, asleep, playing, mixing, step (the dance's current strip).
var moods = [
    { pose: "talk",  when: c => c.djSpeaking },
    { pose: "think", when: c => c.searching },
    { pose: "sad",   when: c => c.offline },
    { pose: "sleep", when: c => c.asleep },
    { pose: "mix",   when: c => c.playing && c.mixing },
    { pose: "",      when: c => c.playing }          // "" = the dance
]
function moodFor(c) {
    for (const row of moods) if (row.when(c)) return row.pose || c.step
    return "idle"
}

// --- one-shot answers to things that happen -------------------------------------------------------
var reactions = {
    hello: "wave", skip: "surprise", liked: "celebrate", saved: "celebrate", found: "celebrate", notFound: "sad",
    error: "sad", click: "chirp", woke: "stretch", loud: "ears", quiet: "lean", softLanding: "land", hardLanding: "splat"
}

// --- idle life ------------------------------------------------------------------------------------
// Chances out of 100 at the end of each idle breath, by day and by night. `move` rows are not
// strips of their own: Mascot.qml has a function for them.
var idles = [
    { pose: "look",  day: 11, night: 5 },
    { pose: "preen", day: 7,  night: 3 },
    { pose: "peck",  day: 6,  night: 1 },
    { pose: "fluff", day: 5,  night: 3 },
    { pose: "yawn",  day: 2,  night: 14 },
    { move: "walk",  day: 12, night: 5 },
    { move: "sit",   day: 6,  night: 8 },
    { move: "fly",   day: 3,  night: 0 }
]
function idleFor(roll, night, last) {      // roll 0..1; never the same thing twice in a row
    let r = roll * 100
    for (const row of idles) {
        const w = night ? row.night : row.day
        if (r < w) return (row.pose || row.move) === last ? null : row
        r -= w
    }
    return null
}
function isNight(hour) { return hour < 6 }

// --- dances ---------------------------------------------------------------------------------------
// steps: strips in order, one bar (4 beats) each. tempo: BPM while the song's is unknown.
// min/max: outside it she dances in half or double time.
var dances = {
    listen:   { steps: ["listen"], tempo: 84, min: 60, max: 120 },
    sway:     { steps: ["sway"], tempo: 66, min: 46, max: 92 },
    mope:     { steps: ["mope"], tempo: 60, min: 42, max: 84 },
    cuddle:   { steps: ["cuddle"], tempo: 72, min: 50, max: 100 },
    prowl:    { steps: ["prowl"], tempo: 80, min: 56, max: 112 },
    bounce:   { steps: ["bounce"], tempo: 92, min: 66, max: 132 },
    groove:   { steps: ["groove"], tempo: 90, min: 62, max: 124 },
    dance:    { steps: ["dance", "dance", "dance_spin", "dance", "dance_point", "dance_point"], tempo: 112, min: 80, max: 160 },
    headbang: { steps: ["headbang", "headbang", "solo", "solo"], tempo: 126, min: 82, max: 170 },
    hype:     { steps: ["hype", "hype", "hype_pump", "hype_pump"], tempo: 128, min: 92, max: 184 }
}
var blindCap = 0.7        // without the song's energy she never goes past "dance": bass is not joy

// energy 0..1 (-1 unknown), bpm (0 unknown), heard = averaged live pulse 0..1 (-1 not enough yet).
function danceFor(energy, bpm, heard) {
    const e = energy >= 0 ? Math.min(1, energy) : heard >= 0 ? Math.min(blindCap, heard) : -1
    if (e < 0) return "listen"
    if (e < 0.34 || (e < 0.5 && bpm > 0 && bpm < 84)) return "sway"
    if (e < 0.56) return "groove"
    if (e < 0.8) return "dance"
    // Intense: fast with a steady low end = electronic; slower, or a wall of guitars = rock.
    return bpm >= 118 && !(heard >= 0 && heard < 0.18) ? "hype" : "headbang"
}
// The strips she goes through while one song plays. With the DJ on she keeps returning to the decks.
function program(style, dj) {
    const d = dances[style]
    return dj ? ["dj", "dj", "dj", "dj"].concat(d.steps) : d.steps
}

// --- how the song makes her feel ------------------------------------------------------------------
// listen: her dance (null = the one the energy asks for); sing: strips of her way of singing it, the
// second one for the line that deserves it; lips: how she opens the mouth; murmur: under her breath.
var feelings = {
    sad:        { listen: "mope",   sing: ["sing_sad", "sing_sad_tear"], lips: "hurt" },
    melancholic:{ listen: "sway",   sing: ["sing_blue"], lips: "hurt" },
    tender:     { listen: "cuddle", sing: ["sing_tender"], lips: "said" },
    calm:       { listen: "listen", sing: ["sing_whisper"], lips: "soft" },
    happy:      { listen: null,     sing: ["sing", "sing_point"], lips: "said" },
    euphoric:   { listen: "hype",   sing: ["sing_euphoric"], lips: "loud" },
    intense:    { listen: "headbang", sing: ["sing_rock", "sing_rock_scream"], lips: "loud" },
    mysterious: { listen: "prowl",  sing: ["sing_mystery"], lips: "soft" },
    urban:      { listen: "bounce", sing: ["sing_rap", "sing_rap_flex"], lips: "said" }
}
// Where each dance starts from, before a word is read.
var priors = {
    listen:   { calm: 0.5, melancholic: 0.2, tender: 0.2, happy: 0.1, mysterious: 0.1, urban: 0.1, sad: 0.1 },
    sway:     { melancholic: 0.5, sad: 0.32, tender: 0.32, calm: 0.34, mysterious: 0.12, urban: 0.05, happy: 0 },
    groove:   { happy: 0.5, calm: 0.34, tender: 0.3, urban: 0.25, melancholic: 0.25, mysterious: 0.15, sad: 0.05 },
    dance:    { happy: 0.6, urban: 0.3, melancholic: 0.2, tender: 0.15, mysterious: 0.1, sad: -0.1, calm: 0 },
    headbang: { intense: 0.62, euphoric: 0.3, urban: 0.28, happy: 0.2, melancholic: 0.12, mysterious: 0, tender: -0.1, sad: -0.3, calm: -0.3 },
    hype:     { euphoric: 0.62, intense: 0.34, happy: 0.34, urban: 0.25, melancholic: 0.12, mysterious: 0, tender: -0.1, sad: -0.3, calm: -0.3 }
}
// s: { style (danceFor), energy, minor (1 minor, -1 major, 0 unknown), words (Lexicon.weigh of the
// song), here (the same of the part that sounds), genre (Lexicon.genreOf), pace (syllables a second) }.
function feelingScores(s) {
    const g = s.genre || {}, w = {}
    for (const k of ["sad", "tender", "joy", "party", "rage", "mystery", "urban"]) {
        const whole = s.words ? s.words[k] : 0
        w[k] = Math.min(1, (s.here ? 0.7 * whole + 0.3 * s.here[k] : whole) + (g[k] ? 0.35 : 0))
    }
    const p = priors[s.style], minor = s.minor > 0 ? 1 : 0, major = s.minor < 0 ? 1 : 0, out = {}
    out.sad = p.sad + 0.95 * w.sad - 0.3 * (w.joy + w.party) * (1 - 0.7 * w.sad) - 0.2 * w.rage + 0.12 * minor - 0.12 * major
    out.melancholic = p.melancholic + 0.55 * w.sad + 0.12 * minor - 0.15 * w.party - 0.06 * major
    out.tender = p.tender + 0.8 * w.tender - 0.55 * w.sad - 0.3 * w.party - 0.3 * w.rage + 0.04 * major
    out.calm = p.calm - 0.2 * (w.sad + w.party + w.rage) + (g.calm ? 0.25 : 0)
    out.happy = p.happy + 0.45 * w.joy + 0.45 * w.party - 0.9 * w.sad - 0.35 * w.rage + 0.08 * major - 0.04 * minor
    out.euphoric = (p.euphoric === undefined ? -1 : p.euphoric) + 0.4 * w.party + 0.2 * w.joy - w.sad - 0.35 * w.rage
    out.intense = (p.intense === undefined ? -1 : p.intense) + 0.6 * w.rage + 0.05 * minor - 0.15 * w.party
    out.mysterious = p.mysterious + 0.8 * w.mystery + 0.1 * minor - 0.2 * w.joy
    out.urban = p.urban + 0.75 * w.urban + (s.pace > 0 ? 0.45 * Math.max(0, Math.min(1, (s.pace - 4.2) / 1.6)) : 0)
    // A song that hurts is never danced as a party, whatever its beat; and without knowing its
    // energy she neither raves nor bangs her head.
    if (w.sad >= 0.34 && w.sad > 0.7 * (w.joy + w.party)) { out.happy = -1; out.euphoric = -1 }
    if (!(s.energy >= 0.56)) { out.euphoric = -1; out.intense = -1 }
    return out
}
function feelingOf(s) {
    const scores = feelingScores(s)
    let best = "calm"
    for (const k in scores) if (scores[k] > scores[best]) best = k
    return best
}
// Hysteresis: another feeling takes over at once when the song changes part, or after holding a
// clear lead for a while. state: { now, rival, since }.
function settleFeeling(state, scores, ms, newPart) {
    let best = state.now && scores[state.now] !== undefined ? state.now : "calm"
    for (const k in scores) if (scores[k] > scores[best]) best = k
    if (!state.now) return { now: best, rival: "", since: 0 }
    if (best === state.now) return { now: best, rival: "", since: 0 }
    const lead = scores[best] - scores[state.now]
    if (scores[state.now] <= -1 || (newPart && lead > 0.05)) return { now: best, rival: "", since: 0 }
    if (lead < 0.12) return { now: state.now, rival: "", since: 0 }
    if (state.rival !== best) return { now: state.now, rival: best, since: ms }
    return ms - state.since > 6000 ? { now: best, rival: "", since: 0 } : state
}

// --- the song as something to sing ------------------------------------------------------------------
var LEAD = 880             // ms before a line: time to put away what she holds, take the mic and breathe
var TAIL = 420             // she holds the pose a moment after the last word
var MUSIC_GAP = 4200       // more than this without words is an interlude

// rows: [{ text, timeMs }] in order. wave: { low, mid, high } over the whole song, or null.
// -> { lines: [{ start, end, room, steps, n, voiceless, chorus, strong, long, cue, part }], ... }
// cue: "sing" (chorus and the loud parts), "murmur" (every other verse) or "listen".
function songPlan(rows, durationMs, wave) {
    const all = rows.map(r => r.text).join("\n"), language = Lips.languageOf(all)
    const seen = {}, lines = []
    let syllables = 0, sung = 0
    for (let i = 0; i < rows.length; ++i) {
        const start = rows[i].timeMs, next = i + 1 < rows.length ? rows[i + 1].timeMs : Math.max(start + 4000, Math.min(durationMs || 0, start + 9000))
        const voiceless = Lips.isVoiceless(rows[i].text)
        const p = voiceless ? { steps: [], end: start, n: 0 } : Lips.plan(rows[i].text, start, Math.max(200, next - start), language)
        const key = voiceless ? "" : Lips.plain(rows[i].text).replace(/[^a-z\u00df-\uffff]+/g, " ").trim()
        if (key.length > 5) seen[key] = (seen[key] || 0) + 1
        lines.push({ start: start, end: p.end, room: next - start, steps: p.steps, n: p.n, voiceless: voiceless, key: key,
                     chorus: false, strong: false, long: false, cue: "listen", part: 0 })
        syllables += p.n; sung += p.end - start
    }
    const voiced = lines.filter(l => !l.voiceless)
    // A line that comes back is a chorus. In a song that is nearly all repetition, only what comes
    // back most is.
    let need = 2
    while (need < 6 && voiced.filter(l => seen[l.key] >= need).length > 0.62 * voiced.length) ++need
    for (const l of voiced) l.chorus = seen[l.key] >= need
    for (let i = 1; i + 1 < lines.length; ++i)          // a changed line inside the chorus is still the chorus
        if (!lines[i].voiceless && lines[i - 1].chorus && lines[i + 1].chorus) lines[i].chorus = true
    const loud = loudness(voiced, durationMs, wave)
    for (let i = 0; i < voiced.length; ++i) voiced[i].strong = loud[i]
    // Parts: a stretch of the same kind with no long gap inside.
    let part = 0, last = null
    for (const l of lines) {
        const kind = l.voiceless ? "music" : l.chorus || l.strong ? "sing" : "verse"
        if (last && (kind !== last.kind || l.start - last.end > MUSIC_GAP)) ++part
        l.part = part
        last = { kind: kind, end: Math.max(l.end, l.start) }
        l.cue = kind === "sing" ? "sing" : "listen"
        l.long = l.n > 0 && (l.end - l.start > 4200 || (l.steps.length > 1 && l.end - l.steps[l.steps.length - 2].at > 720))
    }
    // One loud line on its own is not worth taking the mic out; a verse line inside a chorus is sung.
    const groups = {}
    for (const l of voiced) (groups[l.part] = groups[l.part] || []).push(l)
    let verse = 0
    for (const k in groups) {
        const g = groups[k], span = g[g.length - 1].end - g[0].start
        if (g[0].cue === "sing" && span < 3600 && !g.some(l => l.chorus)) for (const l of g) l.cue = "listen"
        // Verses: two lines listening, two moving her lips.
        if (g[0].cue !== "sing") for (let i = 0; i < g.length; ++i) g[i].cue = Math.floor((verse + i) / 2) % 2 === 1 ? "murmur" : "listen"
        if (g[0].cue !== "sing") verse += g.length
    }
    for (const l of lines) delete l.key                 // the words are not needed any more
    return { lines: lines, language: language, pace: sung > 0 ? syllables / (sung / 1000) : 0 }
}
// Which lines are clearly louder than the song's average (its waveform; all false without one).
function loudness(lines, durationMs, wave) {
    const n = wave && wave.mid ? wave.mid.length : 0
    if (n < 16 || !(durationMs > 0) || lines.length < 4) return lines.map(() => false)
    const at = []
    for (let i = 0; i < n; ++i) at.push(0.4 * wave.low[i] + 0.45 * wave.mid[i] + 0.15 * wave.high[i])
    const of = l => {
        const a = Math.max(0, Math.min(n - 1, Math.floor(l.start / durationMs * n))), b = Math.max(a, Math.min(n - 1, Math.floor(l.end / durationMs * n)))
        let sum = 0
        for (let i = a; i <= b; ++i) sum += at[i]
        return sum / (b - a + 1)
    }
    const levels = lines.map(of), mean = levels.reduce((s, v) => s + v, 0) / levels.length
    const dev = Math.sqrt(levels.reduce((s, v) => s + (v - mean) * (v - mean), 0) / levels.length)
    return levels.map(v => dev > 0.03 && v > mean + 0.6 * dev)
}

// What she does at `ms`: { cue: "sing" | "murmur" | "listen" | "music" | "", line, v }.
// `line` is the one she is on or about to start (-1 = none); `v` the vowel of this instant.
function cueAt(plan, ms) {
    const lines = plan ? plan.lines : []
    if (lines.length === 0) return { cue: "", line: -1, v: "" }
    let i = -1, lo = 0, hi = lines.length - 1
    while (lo <= hi) { const mid = (lo + hi) >> 1; if (lines[mid].start <= ms) { i = mid; lo = mid + 1 } else hi = mid - 1 }
    const next = i + 1 < lines.length ? lines[i + 1] : null, now = i >= 0 ? lines[i] : null
    // Lines often follow each other without a breath: she gets ready over the end of the one before.
    const ready = next && next.cue === "sing" && next.start - ms <= LEAD && !(now && now.cue === "sing" && ms < now.end)
    if (ready) return { cue: "sing", line: i + 1, v: "" }
    if (now && !now.voiceless && ms < now.end) {
        const step = Lips.stepAt(now.steps, ms)
        return { cue: now.cue, line: i, v: step < 0 ? "" : now.steps[step].v }
    }
    const quiet = next ? next.start - (now ? Math.max(now.end, now.start) : 0) : Infinity
    if (now && !now.voiceless && (ms - now.end < TAIL || (quiet <= MUSIC_GAP && next && !next.voiceless && next.cue === now.cue))) return { cue: now.cue, line: i, v: "" }
    return { cue: quiet > MUSIC_GAP || (now && now.voiceless) ? "music" : "listen", line: -1, v: "" }
}
// The strip to sing with. The special one is for the line that earns it: the long one when it
// hurts or roars, every fourth line for a rapper, every other bar of a happy chorus.
function singStrip(feeling, line, index, bar) {
    const strips = feelings[feeling].sing
    if (strips.length < 2) return strips[0]
    const special = feeling === "happy" ? bar % 4 >= 2 : feeling === "urban" ? index % 4 === 3 : !!line && line.long
    return strips[special ? 1 : 0]
}
// The dance for a feeling; happy follows the energy, and in an interlude the intense one plays.
function stepsFor(feeling, style, dj, cue) {
    if (feeling === "intense" && cue === "music" && !dj) return ["solo"]
    return program(danceOf(feeling, style), dj)
}
// Two strips that hold the same thing (the cap, the lantern): she only takes the mic, or puts it
// away, from this frame of the singing one's way in, instead of leaving everything and coming back.
var kin = { bounce: { family: "sing_rap", at: 6 }, prowl: { family: "sing_mystery", at: 5 } }
function shortcut(from, to) {
    if (kin[from] && kin[from].family === to) return kin[from].at
    if (kin[to] && kin[to].family === from) return kin[to].at
    return -1
}
function danceOf(feeling, style) {
    return feelings[feeling].listen || (style === "dance" || style === "hype" || style === "headbang" ? "dance" : "groove")
}

// --- pulse ----------------------------------------------------------------------------------------
// Length of her beat in ms, folded into the dance's comfortable range.
function beatMs(style, bpm) {
    const d = dances[style] || dances.dance
    let b = bpm > 0 ? bpm : d.tempo
    while (b > d.max) b /= 2
    while (b < d.min) b *= 2
    return 60000 / b
}
// A kick at `now`: the time of beat 0 moves a little towards it. Never more than an eighth of a
// beat at once, so frames only get slightly shorter or longer.
function lock(anchor, grid, now, strength) {
    const pos = (now - anchor) / grid
    const err = pos - Math.round(pos)
    const gain = 0.12 + 0.2 * Math.max(0, Math.min(1, strength))
    return anchor + Math.max(-0.125, Math.min(0.125, err * gain)) * grid
}
// The last beat 0 a strip can start from (nearest beat to now).
function nearestBeat(anchor, beat, now) { return anchor + Math.round((now - anchor) / beat) * beat }
// Milliseconds until frame count + 1, kept near the nominal length whatever the correction.
function dueIn(anchor, count, frameMs, now) {
    return Math.max(0.55 * frameMs, Math.min(1.6 * frameMs, anchor + (count + 1) * frameMs - now))
}
// BPM from the last kicks (times in ms), 0 when they are not regular enough to trust.
function tempoOf(times) {
    if (times.length < 6) return 0
    const gaps = []
    for (let i = 1; i < times.length; ++i) gaps.push(times[i] - times[i - 1])
    gaps.sort((a, b) => a - b)
    const mid = gaps[Math.floor(gaps.length / 2)]
    const near = gaps.filter(g => Math.abs(g - mid) < 0.12 * mid)
    if (mid < 260 || mid > 1300 || near.length < 0.7 * gaps.length) return 0
    return 60000 / (near.reduce((s, g) => s + g, 0) / near.length)
}

// --- the mouse ------------------------------------------------------------------------------------
function newStroke() { return { x: 0, dir: 0, turns: [] } }
// Feeds a cursor position; true once she has been rubbed back and forth (three turns in 2.5 s).
function stroke(s, x, now, minMove) {
    const d = x - s.x
    if (Math.abs(d) < minMove) return s.turns.length >= 3 && now - s.turns[s.turns.length - 1] < 900
    const dir = d > 0 ? 1 : -1
    if (s.dir !== 0 && dir !== s.dir) s.turns.push(now)
    s.dir = dir
    s.x = x
    s.turns = s.turns.filter(t => now - t < 2500)
    return s.turns.length >= 3
}
// 0 ahead, 1 up and ahead, 2 straight up (rows of the gaze strip), from the offset to her face.
function gazeRow(dx, dy) {
    if (dy > -0.35 * Math.abs(dx)) return 0
    return Math.abs(dx) > -0.55 * dy ? 1 : 2
}
