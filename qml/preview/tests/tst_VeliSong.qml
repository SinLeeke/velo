import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/mascot"
import "../../components/mascot/brain.js" as Brain
import "../../components/mascot/lexicon.js" as Lexicon
import "../../components/mascot/lips.js" as Lips
import "../../components/mascot/perch.js" as Perch
import "../../components/mascot/sheets.js" as Sheets

// Veli and the song: how it makes her feel, when she sings, which mouth she makes, and that she
// never gets in the way. Every lyric here was invented for the test.
TestCase {
    id: test
    name: "VeliSong"
    when: windowShown
    visible: true
    width: 900
    height: 600

    readonly property var sadSong: [
        "Se fue la tarde y te fuiste con ella", "Guardo tu taza rota en la repisa", "Y lloro bajito para no despertarte",
        "Adiós, mi casa vacía", "Adiós, me duele tu risa", "Nadie contesta en la otra habitación", "La lluvia sabe mi pena",
        "♪", "Adiós, mi casa vacía", "Adiós, me duele tu risa"]
    readonly property var partySong: [
        "Sube el volumen que la calle despierta", "Trae a tu gente y abre la puerta", "Manos arriba, vamos a bailar",
        "Baila, baila, que la fiesta empieza", "Salta, salta, fuego en la cabeza", "Todos los vecinos quieren entrar", "",
        "Baila, baila, que la fiesta empieza", "Salta, salta, fuego en la cabeza"]
    readonly property var tenderSong: ["Dame un beso antes del café", "Quédate en mis brazos otra vez", "Te quiero como quieren los abrazos lentos", "Mi amor, mi cielo, quédate"]
    readonly property var angrySong: ["I hate the way your lies burn down my name", "Scream until the walls fall down", "Blood on the wire, war in my head", "I will destroy this hell you made"]
    readonly property var darkSong: ["Una sombra susurra en el espejo", "Secretos bajo la luna oscura", "Un fantasma cruza el laberinto"]
    readonly property var streetSong: ["Yo cuento billetes en la calle con mi combo, el flow no se compra", "En el barrio me conocen, rimas que te tumban en la sombra"]

    function rows(texts, from, step) { return texts.map((t, i) => ({ text: t, timeMs: from + i * step })) }
    function wordsOf(texts) {
        const all = Lexicon.count(texts.join("\n"))
        return Lexicon.weigh(all, 90)
    }
    function feel(texts, energy, bpm, minor, extra) {
        return Brain.feelingOf(Object.assign({ style: Brain.danceFor(energy, bpm, -1), energy: energy, minor: minor || 0, words: wordsOf(texts), pace: 0 }, extra || {}))
    }

    ListModel { id: song }
    Component { id: mascotComponent; Mascot { width: test.width; height: test.height; floorY: 500; ceilingY: 40; scene: page } }
    // A page with a list whose rows end in small buttons, like the one she used to stand on.
    Item {
        id: page
        anchors.fill: parent
        property int clicks: 0
        Repeater {
            model: 3
            Item {
                id: songRow
                required property int index
                y: 380 + index * 50; width: 900; height: 48
                MouseArea { anchors.fill: parent }
                Text { x: 60; width: 300; text: "Una canción cualquiera"; anchors.verticalCenter: parent.verticalCenter }
                MouseArea { objectName: "more" + songRow.index; x: 560; width: 32; height: 32; anchors.verticalCenter: parent.verticalCenter; onClicked: ++page.clicks }
            }
        }
        Item { id: stage; x: 40; y: 120; width: 120; height: 120; visible: false }
    }

    property var modelBefore
    function initTestCase() { modelBefore = Backend.Lyrics.model }
    function init() {
        Theme.reduceMotion = false; Theme.performanceMode = false; Theme.windowVisible = true; Theme.windowFocused = true
        const P = Backend.Player
        P.isPlaying = true; P.djActive = false; P.djSpeaking = false; P.mixing = false; P.contextTitle = ""
        P.trackBpm = 0; P.trackEnergy = -1; P.fxSpeed = 1; P.positionMs = 0; P.durationMs = 120000
        P.trackUri = "spotify:track:song" + Math.random()
        Backend.Lyrics.status = "none"
        Backend.Lyrics.model = song
        song.clear()
        stage.visible = false
        page.clicks = 0
        mouseMove(test, 5, 5)
    }
    function cleanupTestCase() { init(); Backend.Lyrics.model = modelBefore; Backend.Lyrics.status = "synced"; Backend.Player.positionMs = 113000; Backend.Player.durationMs = 261000; Backend.Player.trackUri = "spotify:track:mock" }
    function makeMascot(props) {
        const m = createTemporaryObject(mascotComponent, test, props || {})
        verify(m)
        m.oneShot = ""
        return m
    }
    function play(texts, from, step, energy, bpm) {
        for (const r of rows(texts, from, step)) song.append(r)
        Backend.Player.trackEnergy = energy
        Backend.Player.trackBpm = bpm
        Backend.Lyrics.status = "synced"
    }

    // --- what it feels like -----------------------------------------------------------------------
    function test_feelings_data() {
        return [
            { tag: "sad ballad", texts: sadSong, energy: 0.25, bpm: 70, minor: 1, want: "sad" },
            { tag: "sad, major key", texts: sadSong, energy: 0.3, bpm: 76, minor: -1, want: "sad" },
            { tag: "party", texts: partySong, energy: 0.9, bpm: 128, minor: 0, want: "euphoric" },
            { tag: "party without data", texts: partySong, energy: -1, bpm: 0, minor: 0, want: "happy" },
            { tag: "love", texts: tenderSong, energy: 0.35, bpm: 78, minor: -1, want: "tender" },
            { tag: "rage", texts: angrySong, energy: 0.93, bpm: 150, minor: 1, want: "intense" },
            { tag: "dark", texts: darkSong, energy: 0.4, bpm: 88, minor: 1, want: "mysterious" },
            { tag: "street", texts: streetSong, energy: 0.65, bpm: 92, minor: 1, want: "urban" },
            { tag: "instrumental, calm", texts: [], energy: 0.2, bpm: 66, minor: 0, want: "melancholic" },
            { tag: "nothing known", texts: [], energy: -1, bpm: 0, minor: 0, want: "calm" }
        ]
    }
    function test_feelings(row) { compare(feel(row.texts, row.energy, row.bpm, row.minor), row.want) }
    function test_a_sad_song_is_never_a_party() {
        for (let e = -1; e <= 1; e += 0.1)
            for (const bpm of [0, 64, 96, 128, 170])
                for (const minor of [-1, 0, 1])
                    for (const pace of [0, 7])
                        verify(!["happy", "euphoric"].includes(feel(sadSong, e, bpm, minor, { pace: pace })), e + "/" + bpm + "/" + minor)
    }
    function test_no_raving_without_knowing_the_energy() {
        for (const t of [partySong, angrySong]) verify(!["euphoric", "intense"].includes(feel(t, -1, 140, 0)))
    }
    function test_hysteresis() {
        const calm = { calm: 0.5, sad: 0.3 }, sad = { calm: 0.4, sad: 0.6 }, close = { calm: 0.4, sad: 0.45 }
        let s = Brain.settleFeeling({ now: "" }, calm, 0, false)
        compare(s.now, "calm")
        s = Brain.settleFeeling(s, close, 1000, false)
        s = Brain.settleFeeling(s, close, 20000, false)
        compare(s.now, "calm")                                 // too close to call: she does not waver
        s = Brain.settleFeeling(s, sad, 21000, false)
        compare(s.now, "calm")
        s = Brain.settleFeeling(s, sad, 24000, false)
        compare(s.now, "calm")
        s = Brain.settleFeeling(s, sad, 27500, false)
        compare(s.now, "sad")
        compare(Brain.settleFeeling({ now: "calm", rival: "", since: 0 }, sad, 5, true).now, "sad")    // the song changed part
    }

    // --- when she sings -----------------------------------------------------------------------------
    function test_sings_choruses_and_listens_to_verses() {
        const p = Brain.songPlan(rows(sadSong, 10000, 4000), 60000, null)
        compare(p.lines.map(l => l.cue === "sing"), [false, false, false, true, true, false, false, false, true, true])
        verify(p.lines.some(l => l.cue === "murmur"))
        verify(p.lines.every(l => l.key === undefined))         // the words are gone once read
        compare(Brain.cueAt(p, 0).cue, "music")
        compare(Brain.cueAt(p, 22500).cue, "sing")
        compare(Brain.cueAt(p, 22000 - Brain.LEAD - 400).cue === "sing", false)
        compare(Brain.cueAt(p, 22000 - 300).cue, "sing")        // she gets ready before the line
        compare(Brain.cueAt(p, 22000 - 300).v, "")
        compare(Brain.cueAt(p, 38800).cue, "music")             // «♪»
        compare(Brain.cueAt(p, 38800).v, "")
    }
    function test_loud_parts_count_without_a_chorus() {
        const texts = ["Abro la ventana del cuarto", "Miro los barcos del puerto", "Cuento las luces de enfrente", "Grito tu nombre al viento", "Rompo la noche cantando", "Vuelvo despacio a la cama"]
        const wave = { low: [], mid: [], high: [] }
        for (let i = 0; i < 256; ++i) { const v = i >= 128 && i < 210 ? 0.9 : 0.3; wave.low.push(v); wave.mid.push(v); wave.high.push(v) }
        const p = Brain.songPlan(rows(texts, 0, 5000), 30000, wave)
        compare(p.lines.map(l => l.cue === "sing"), [false, false, false, true, true, false])
        verify(Brain.songPlan(rows(texts, 0, 5000), 30000, null).lines.every(l => l.cue !== "sing"))
    }
    function test_nothing_to_sing() {
        compare(Brain.cueAt(null, 5000).cue, "")
        const p = Brain.songPlan(rows(["♪", "", "(Instrumental)", "..."], 0, 4000), 20000, null)
        for (let t = 0; t < 20000; t += 500) { compare(Brain.cueAt(p, t).v, ""); verify(Brain.cueAt(p, t).cue !== "sing") }
    }
    function test_special_strips_are_earned() {
        compare(Brain.singStrip("sad", { long: false }, 0, 0), "sing_sad")
        compare(Brain.singStrip("sad", { long: true }, 0, 0), "sing_sad_tear")
        compare(Brain.singStrip("urban", null, 3, 0), "sing_rap_flex")
        for (const f in Brain.feelings) {
            for (const s of Brain.feelings[f].sing) verify(Sheets.states[s], s)
            for (const v of "aeiou") verify(Sheets.mouths.names.includes(Brain.feelings[f].lips + "." + v))
            for (const style in Brain.dances) for (const s of Brain.stepsFor(f, style, false, "music")) verify(Sheets.states[s], s)
        }
    }

    // --- the lips ------------------------------------------------------------------------------------
    function vowels(text, language) { return Lips.syllables(text, language).map(s => s.v).join("") }
    function test_syllables() {
        compare(vowels("Baila, que la fiesta empieza", "es"), "aaeaeaeea")
        compare(vowels("La marea se queda", "es"), "aaeaeea")
        compare(vowels("I love the way you move", "en").length, 6)
        compare(vowels("Não vou chorar", "es"), "aoooa")
        verify(vowels("夜の海", "es").length === 3)
        verify(vowels("Я тебя люблю", "es").length >= 3)
        verify(Lips.syllables("mamá", "es")[1].shut)
        verify(Lips.syllables("Vete, ya", "es")[2].gap)
        compare(Lips.languageOf("I know you will be on my side and the rest is gone"), "en")
        compare(Lips.languageOf("Yo sé que tú no te vas de la casa"), "es")
        verify(Lips.isVoiceless("♪ ♪"))
        verify(!Lips.isVoiceless("¡Oh!"))
    }
    function test_lips_fill_the_line_and_stop() {
        const p = Lips.plan("Adiós, mi casa vacía", 1000, 3600, "es")
        verify(p.end > 1000 + 2400 && p.end <= 4600)
        for (let i = 1; i < p.steps.length; ++i) verify(p.steps[i].at >= p.steps[i - 1].at)
        compare(p.steps[p.steps.length - 1].v, "m")
        const slow = Lips.plan("Ya voy", 0, 20000, "es")        // a long gap after two words is music
        verify(slow.end < 2500)
        const quick = Lips.plan("Rapidísimo que no me alcanza nadie en la carretera", 0, 1500, "es")
        verify(quick.end <= 1500)
        compare(Lips.shape("loud", "a", -1), "loud.a")
        compare(Lips.shape("loud", "a", 0.05), "said.a")
        compare(Lips.shape("said", "m", 0.5), "")
    }

    // --- all together ---------------------------------------------------------------------------------
    function test_she_sings_on_time() {
        play(sadSong, 1000, 4000, 0.25, 70)
        const m = makeMascot()
        tryCompare(m, "feeling", "sad", 1000)
        Backend.Player.positionMs = 2000
        tryCompare(m, "pose", "mope", 1000)
        tryCompare(m, "shown", "mope", 1500)
        Backend.Player.positionMs = 12300                       // 700 ms before the first chorus line
        tryVerify(() => m.singing, 500)
        verify(m.pose.startsWith("sing_sad"))
        tryVerify(() => m.shown.startsWith("sing_sad") && m.phase === "loop", 1600)
        const mouths = new Set()
        Backend.Player.positionMs = 13000
        const t0 = Date.now()
        while (Date.now() - t0 < 2800) { Backend.Player.positionMs = 13000 + Date.now() - t0; wait(60); mouths.add(m.lips) }
        verify(mouths.size >= 4, [...mouths].join(" "))
        for (const s of mouths) verify(s === "" || s.startsWith("hurt.") || s.startsWith("soft."), s)
        Backend.Player.positionMs = 29500                       // «♪»
        tryVerify(() => !m.singing, 500)
        tryCompare(m, "shown", "mope", 2000)
        compare(m.lips, "")
    }
    function test_party_sings_big() {
        play(partySong, 1000, 3000, 0.92, 128)
        Backend.Player.positionMs = 10500
        const m = makeMascot()
        tryCompare(m, "feeling", "euphoric", 1000)
        tryVerify(() => m.shown === "sing_euphoric" && m.phase === "loop", 2500)
        Backend.Player.positionMs = 20000                       // the empty line
        tryVerify(() => m.shown.startsWith("hype"), 2500)
    }
    function test_no_singing_in_economy_modes() {
        play(partySong, 1000, 3000, 0.92, 128)
        Backend.Player.positionMs = 10500
        const m = makeMascot()
        Theme.reduceMotion = true
        wait(150)
        verify(!m.singing && !m.singer.mouthing && !m.tick.running)
        compare(m.lips, "")
        Theme.reduceMotion = false
        Theme.performanceMode = true
        wait(50)
        verify(!m.singer.mouthing && !m.tick.running && !m.singer.active)
        compare(m.shown, "idle")
    }

    // --- out of the way ----------------------------------------------------------------------------------
    function covers(m, name) {
        const b = findChild(page, name), p = b.mapToItem(m, 0, 0), body = m.veli.x + m.bodyInset
        return p.x < body + m.bodyWidth && p.x + b.width > body
    }
    function test_stands_clear_of_controls_and_text() {
        const m = makeMascot()
        wait(50)
        verify(!covers(m, "more1"))
        m.veli.x = 545
        verify(covers(m, "more1"))
        m.tidyAt = 0
        verify(m.tidy(Date.now()))
        tryVerify(() => m.physical === "" && !covers(m, "more1"), 2500)
        verify(m.veli.x > 60 + 200 || m.veli.x + m.box < 60)    // nor over the title
    }
    function test_leaves_before_the_cursor_arrives() {
        const m = makeMascot()
        m.veli.x = 500                                          // beside the buttons
        m.survey()
        verify(!m.makeWay(300, 480))
        verify(m.makeWay(566, 480))
        tryVerify(() => m.physical === "" && m.veli.x + m.box < 560 || m.veli.x > 592, 2500)
    }
    function test_clicks_reach_what_is_behind() {
        const m = makeMascot()
        m.veli.x = 576 - m.box / 2                               // right on top of the buttons
        mouseClick(test, 576, 455)
        compare(page.clicks, 1)
        verify(m.physical !== "grabbed")
        const hit = findChild(m, "veliHit")                     // the corner of her frame is not her
        verify(!hit.contains(Qt.point(2, 2)))
        verify(hit.contains(Qt.point(hit.width / 2, hit.height / 2)))
    }

    // --- the stage ------------------------------------------------------------------------------------------
    function test_lives_on_the_stage_while_it_is_there() {
        stage.visible = true
        const m = makeMascot({ guestSpot: stage })
        tryVerify(() => m.onStage && m.veli.parent === stage, 500)
        compare(m.veli.y, stage.height - m.box)
        stage.x = 300                                           // moves with the page, with nobody watching it
        compare(m.veli.mapToItem(test, 0, 0).x, 300 + m.veli.x)
        stage.x = 40
        wait(750)
        stage.visible = false
        tryVerify(() => !m.onStage && m.veli.parent === m && m.physical === "", 2500)
        compare(m.veli.y, m.barY)
        stage.visible = true
        tryVerify(() => m.physical === "fly", 500)
        tryVerify(() => m.onStage && m.veli.y === stage.height - m.box, 2500)
    }
    function test_stage_scrolled_away_costs_nothing() {
        stage.visible = true
        const m = makeMascot({ guestSpot: stage })
        tryVerify(() => m.onStage, 500)
        const y = stage.y
        stage.y = -200
        m.look()
        verify(m.unseen && !m.tick.running && !m.singer.mouthing)
        stage.y = y
        tryVerify(() => !m.unseen && m.tick.running, 1500)
        compare(m.veli.y, stage.height - m.box)
        Theme.reduceMotion = true                               // no flights: she is simply there, or here
        stage.visible = false
        tryVerify(() => !m.onStage && m.veli.y === m.barY, 200)
        stage.visible = true
        tryVerify(() => m.onStage, 200)
        verify(!m.tick.running)
    }
    function test_stage_lost_and_absent() {
        const m = makeMascot({ guestSpot: null })
        wait(50)
        compare(m.veli.parent, m)
        const spot = Qt.createQmlObject("import QtQuick; Item { x: 40; y: 100; width: 120; height: 120 }", page)
        m.guestSpot = spot
        tryVerify(() => m.onStage, 2500)
        spot.destroy()
        tryVerify(() => !m.onStage && m.veli.parent === m && m.veli.y === m.barY, 2500)
        verify(m.veli.visible)
    }
    function test_dragged_off_the_stage_she_stays_out() {
        stage.visible = true
        const m = makeMascot({ guestSpot: stage })
        tryVerify(() => m.onStage, 500)
        const hit = findChild(m, "veliHit")
        mousePress(hit, hit.width / 2, hit.height / 2)
        compare(m.pose, "grabbed")
        compare(m.veli.parent, m)
        mouseMove(test, 420, 300)
        mouseMove(test, 440, 300)
        mouseRelease(test, 440, 300)
        tryVerify(() => m.physical === "" && m.veli.y === m.barY, 3000)
        verify(!m.onStage)
        stage.visible = false
        wait(20)
        stage.visible = true
        tryVerify(() => m.onStage, 3000)
    }
}
