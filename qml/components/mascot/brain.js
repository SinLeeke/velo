.pragma library
// Veli's decisions, without QML: what she does for each situation, which dance suits a song and
// when the next frame is due. To add a state: a strip in veli_acting.py and a row in a table here.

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
// min/max: outside it she dances in half or double time. sings: she may take the mic.
var dances = {
    listen:   { steps: ["listen"], tempo: 84, min: 60, max: 120, sings: true },
    sway:     { steps: ["sway"], tempo: 66, min: 46, max: 92, sings: true },
    groove:   { steps: ["groove"], tempo: 90, min: 62, max: 124, sings: true },
    dance:    { steps: ["dance", "dance", "dance_spin", "dance", "dance_point", "dance_point"], tempo: 112, min: 80, max: 160, sings: true },
    headbang: { steps: ["headbang", "headbang", "solo", "solo"], tempo: 126, min: 82, max: 170, sings: false },
    hype:     { steps: ["hype", "hype", "hype_pump", "hype_pump"], tempo: 128, min: 92, max: 184, sings: false }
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
function program(style, dj, lyrics) {
    const d = dances[style]
    let list = dj ? ["dj", "dj", "dj", "dj"].concat(d.steps) : d.steps
    if (lyrics && d.sings) list = list.concat(["sing", "sing"])
    return list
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
