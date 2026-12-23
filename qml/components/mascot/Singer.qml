import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "brain.js" as Brain
import "lexicon.js" as Lexicon
import "lips.js" as Lips

// Veli's ear: reads the song that plays (its lyrics, and the energy, tempo, key and waveform Velo
// already has) and says what it feels like, when to sing and which mouth to make right now.
// Asks nothing of the network, and the lyrics stay in memory only while their song plays.
Item {
    id: ear
    visible: false
    property bool active: true
    property bool timed: true              // someone is watching her move: keep time with the words
    property string style: "listen"        // Brain.danceFor: what the sound alone suggests

    property string feeling: "calm"
    property string cue: ""                // sing | murmur | listen | music | "" (no timed lyrics)
    property int line: -1
    property string v: ""                  // the vowel of this instant, "" = shut
    readonly property var current: plan && line >= 0 && line < plan.lines.length ? plan.lines[line] : null

    property var plan: null
    property var words: null               // what the whole song talks about (Lexicon.weigh)
    property var near: []                  // the same around each line
    property var analysis: null
    property var state: ({ now: "", rival: "", since: 0 })
    property int part: -1

    readonly property string uri: Backend.Player.trackUri
    readonly property int bpm: typeof Backend.Player.trackBpm === "number" ? Backend.Player.trackBpm : 0
    readonly property real energy: typeof Backend.Player.trackEnergy === "number" ? Backend.Player.trackEnergy : -1
    readonly property string status: Backend.Lyrics.status
    readonly property string names: [Backend.Player.title, Backend.Player.contextTitle, Backend.Player.album].join(" · ")

    // --- the lyrics -------------------------------------------------------------------------------
    // The model may be QML's or Rust's: small objects read its roles, only while someone listens.
    Instantiator {
        id: rows
        active: ear.active && ear.status === "synced"
        model: active ? Backend.Lyrics.model : null
        delegate: QtObject { required property string text; required property int timeMs }
        onObjectAdded: ear.later()
        onObjectRemoved: ear.later()
    }
    function later() { reading.restart() }
    Timer { id: reading; interval: 0; onTriggered: ear.read() }
    onStatusChanged: later()
    onActiveChanged: later()
    onUriChanged: { analysis = null; plan = null; words = null; near = []; cue = ""; v = ""; line = -1; state = { now: "", rival: "", since: 0 }; later() }
    onBpmChanged: later()
    onEnergyChanged: later()
    onStyleChanged: judge(true)

    function read() {
        // Known tempo = the analysis is already here (without it, asking would go to the network).
        if (active && analysis === null && bpm > 0 && typeof Backend.Player.analysisJson === "function") {
            try { analysis = JSON.parse(Backend.Player.analysisJson(uri)) } catch (e) { analysis = null }
        }
        const lines = []
        if (rows.active)
            for (let i = 0; i < rows.count; ++i) { const r = rows.objectAt(i); if (r) lines.push({ text: r.text, timeMs: r.timeMs }) }
        const title = Lexicon.count(Backend.Player.title), each = lines.map(l => Lexicon.count(l.text))
        const sum = list => list.reduce((s, c) => { for (const k in c) s[k] = (s[k] || 0) + c[k]; return s }, { n: 0 })
        const all = lines.length > 0 ? sum(each) : status === "plain" && active ? Lexicon.count(Backend.Lyrics.plainText) : null
        words = Lexicon.weigh(all ? sum([all, title, title]) : title, all ? 90 : 30)
        near = each.map((c, i) => Lexicon.weigh(sum(each.slice(Math.max(0, i - 3), i + 5)), 40))
        plan = lines.length > 0 ? Brain.songPlan(lines, Backend.Player.durationMs, analysis ? analysis.waveform : null) : null
        judge(true)
        follow(Date.now())
    }
    // What the song feels like. `fresh`: something was learnt about it, or it changed part.
    function judge(fresh) {
        const i = Math.max(line, plan && plan.lines.length > 0 ? 0 : -1)
        const minor = analysis && analysis.camelotKey ? (/A$/.test(analysis.camelotKey) ? 1 : -1) : 0
        const scores = Brain.feelingScores({ style: style, energy: energy, minor: minor, words: words, here: near[i] || null,
                                             genre: Lexicon.genreOf(names), pace: plan ? plan.pace : 0 })
        state = Brain.settleFeeling(state, scores, Date.now(), fresh === true)
        feeling = state.now
    }

    // --- the clock ----------------------------------------------------------------------------------
    // The position arrives a few times a second; in between it runs on its own.
    property real seen: Backend.Player.positionMs
    property real seenAt: Date.now()
    Connections {
        target: Backend.Player
        enabled: ear.active
        function onPositionMsChanged() { ear.seen = Backend.Player.positionMs; ear.seenAt = Date.now() }
    }
    function place(now) { return seen + Math.max(0, Math.min(1200, now - seenAt)) * (Backend.Player.fxSpeed || 1) }

    // Called on every frame of hers; the lips keep their own time while there are words to say.
    function follow(t) {
        const c = active && timed ? Brain.cueAt(plan, place(t)) : { cue: "", line: -1, v: "" }
        line = c.line
        cue = c.cue
        v = c.v
        if (current && part !== current.part) { part = current.part; judge(true) }
        if (!current || (cue !== "sing" && cue !== "murmur")) { mouth.stop(); return }
        const at = place(t), i = Lips.stepAt(current.steps, at) + 1
        if (i >= current.steps.length) { mouth.stop(); return }
        mouth.interval = Math.max(16, Math.min(400, (current.steps[i].at - at) / (Backend.Player.fxSpeed || 1)))
        mouth.restart()
    }
    Timer { id: mouth; onTriggered: ear.follow(Date.now()) }
    readonly property alias mouthing: mouth.running
    onTimedChanged: if (!timed) follow(0)

    // How loud the voice is right now, -1 when nobody measures it.
    readonly property real voice: Theme.v6.live ? Theme.v6.tones.y : -1
}
