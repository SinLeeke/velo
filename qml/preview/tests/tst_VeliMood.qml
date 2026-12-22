import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components"
import "../../components/settings"
import "../../components/mascot"
import "../../components/mascot/brain.js" as Brain
import "../../components/mascot/sheets.js" as Sheets

// Veli's judgement: which dance suits a song, that it lands on the beat, that a sad song never gets
// a party, how she reacts to the mouse and the volume, and that every economy mode still holds.
TestCase {
    id: test
    name: "VeliMood"
    when: windowShown
    visible: true
    width: 900
    height: 600

    Component { id: mascotComponent; Mascot { width: test.width; height: test.height; floorY: 500; ceilingY: 40 } }
    Component { id: emptyComponent; EmptyState { mood: "think"; title: "Nada" } }
    Component { id: cameoComponent; VeliCameo {} }

    function init() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        const P = Backend.Player
        P.isPlaying = true; P.djActive = false; P.djSpeaking = false; P.mixing = false
        P.trackBpm = 0; P.trackEnergy = -1; P.fxSpeed = 1; P.volume = 60
        P.trackUri = "spotify:track:mock"; P.positionMs = 113000
        Backend.Actions.djRequestState = ""
        Backend.Lyrics.status = "none"
        Backend.Settings.mascotEnabled = false
        mouseMove(test, 5, 5)                                   // the cursor is far from her
    }
    function cleanup() { init(); Backend.Lyrics.status = "synced"; Backend.Player.volume = 72 }
    function makeMascot() {
        const m = createTemporaryObject(mascotComponent, test)
        verify(m)
        m.oneShot = ""     // skip the opening wave
        return m
    }

    // --- choosing the dance ------------------------------------------------------------------
    function test_dance_for_song_data() {
        return [
            { tag: "sad ballad", energy: 0.2, bpm: 68, dance: "sway" },
            { tag: "sad but fast", energy: 0.25, bpm: 170, dance: "sway" },
            { tag: "slow and warm", energy: 0.45, bpm: 74, dance: "sway" },
            { tag: "acoustic", energy: 0.45, bpm: 104, dance: "groove" },
            { tag: "pop", energy: 0.68, bpm: 116, dance: "dance" },
            { tag: "rock", energy: 0.9, bpm: 104, dance: "headbang" },
            { tag: "electronic", energy: 0.92, bpm: 128, dance: "hype" },
            { tag: "energy only", energy: 0.9, bpm: 0, dance: "headbang" },
            { tag: "nothing known", energy: -1, bpm: 0, dance: "listen" },
            { tag: "tempo only", energy: -1, bpm: 140, dance: "listen" }
        ]
    }
    function test_dance_for_song(row) {
        compare(Brain.danceFor(row.energy, row.bpm, -1), row.dance)
        Backend.Player.trackBpm = row.bpm
        Backend.Player.trackEnergy = row.energy
        compare(makeMascot().pose, row.dance)
    }
    function test_never_euphoric_when_calm_or_unknown() {
        for (let bpm = 0; bpm <= 220; bpm += 10)
            for (let heard = -1; heard <= 1; heard += 0.1) {
                for (let e = 0; e < 0.56; e += 0.05)
                    verify(["sway", "groove"].includes(Brain.danceFor(e, bpm, heard)), e + "/" + bpm)
                // Without the song's energy, a loud bass alone is no reason for a party.
                verify(!["hype", "headbang"].includes(Brain.danceFor(-1, bpm, heard)))
            }
    }
    function test_live_pulse_stands_in_for_the_energy() {
        compare(Brain.danceFor(-1, 0, 0.15), "sway")
        compare(Brain.danceFor(-1, 0, 0.45), "groove")
        compare(Brain.danceFor(-1, 0, 0.95), "dance")
        compare(Brain.danceFor(0.9, 130, 0.05), "headbang")    // no low end: guitars, not a club
    }
    function test_program_steps_lyrics_and_dj() {
        verify(Brain.program("dance", false, false).includes("dance_spin"))
        verify(!Brain.program("dance", false, false).includes("sing"))
        verify(Brain.program("sway", false, true).includes("sing"))
        verify(!Brain.program("hype", false, true).includes("sing"))
        compare(Brain.program("groove", true, false)[0], "dj")
        verify(Brain.program("groove", true, false).includes("groove"))
        Backend.Player.djActive = true
        compare(makeMascot().pose, "dj")
    }
    function test_every_name_in_the_tables_has_a_strip() {
        const names = []
        for (const r of Brain.moods) if (r.pose) names.push(r.pose)
        for (const r of Brain.idles) names.push(r.pose || r.move)
        for (const k in Brain.reactions) names.push(Brain.reactions[k])
        for (const k in Brain.dances) for (const dj of [true, false]) names.push(...Brain.program(k, dj, true))
        for (const n of names.concat(["pet", "gaze", "grabbed", "fall", "idle"])) {
            const s = Sheets.states[n]
            verify(s, n)
            verify(s.still < s.frames && s.from < s.frames, n)
        }
    }

    // --- the beat ------------------------------------------------------------------------------
    function test_beat_folds_into_the_dance() {
        compare(Brain.beatMs("dance", 120), 500)
        compare(Brain.beatMs("sway", 140), 60000 / 70)       // half time: slow stays slow
        compare(Brain.beatMs("hype", 70), 60000 / 140)
        compare(Brain.beatMs("dance", 0), 60000 / 112)
        Backend.Player.trackBpm = 120
        Backend.Player.trackEnergy = 0.7
        const m = makeMascot()
        compare(m.beat, 500)
        Backend.Player.fxSpeed = 0.8                            // slowed: she slows down too
        fuzzyCompare(m.beat, 625, 0.01)
    }
    function test_phase_lock_converges_without_jumps() {
        const beat = 500
        let anchor = 0
        for (let k = 1; k <= 24; ++k) {
            const before = anchor
            anchor = Brain.lock(anchor, beat, k * beat + 180, 0.8)     // the song is 180 ms late
            verify(Math.abs(anchor - before) <= beat / 8 + 0.001)
        }
        verify(Math.abs(anchor - 180) < 8, "off by " + (anchor - 180))
        // Whatever the correction, a frame lasts between about half and one and a half times its due.
        verify(Brain.dueIn(0, 3, 80, 900) >= 44)
        verify(Brain.dueIn(5000, 3, 80, 900) <= 128)
    }
    function test_tempo_from_kicks() {
        const at = [], messy = []
        for (let i = 0; i < 9; ++i) { at.push(i * 480 + (i % 2) * 12); messy.push(i * i * 137) }
        fuzzyCompare(Brain.tempoOf(at), 125, 4)
        compare(Brain.tempoOf(messy), 0)
        compare(Brain.tempoOf([1, 2]), 0)
    }
    function test_strip_plays_at_the_songs_tempo() {
        Backend.Player.trackBpm = 150
        Backend.Player.trackEnergy = 0.7
        const m = makeMascot()
        tryCompare(m, "phase", "loop", 2000)
        let bars = 0
        m.barDone.connect(() => ++bars)
        tryVerify(() => bars === 1, 4000)
        const t0 = Date.now()
        tryVerify(() => bars === 3, 6000)
        const took = Date.now() - t0                            // two bars of four 400 ms beats
        verify(Math.abs(took - 3200) < 250, "took " + took)
    }
    function test_kick_pulls_the_hit() {
        Backend.Player.trackBpm = 120
        Backend.Player.trackEnergy = 0.7
        const m = makeMascot()
        m.anchor = 100000
        m.kicked(100000 + 500 + 100, 1)
        verify(m.anchor > 100000 && m.anchor < 100000 + 63)
        const a = m.anchor
        m.kicked(100000 + 500 + 150, 1)                         // the same hit, still ringing
        compare(m.anchor, a)
    }

    // --- changing her mind -----------------------------------------------------------------------
    function test_leaves_a_dance_through_its_way_out() {
        Backend.Player.trackBpm = 120
        Backend.Player.trackEnergy = 0.7
        const m = makeMascot()
        tryVerify(() => m.shown === "dance" && m.phase === "loop", 2000)
        Backend.Player.trackEnergy = 0.2
        compare(m.pose, "sway")
        compare(m.shown, "dance")
        compare(m.phase, "out")
        tryCompare(m, "shown", "sway", 1500)
        compare(m.phase, "in")
        tryCompare(m, "phase", "loop", 1500)
        // Being picked up does not wait for anything.
        m.physical = "grabbed"
        compare(m.shown, "grabbed")
    }
    function test_pause_stops_the_dance() {
        const m = makeMascot()
        Backend.Player.isPlaying = false
        compare(m.pose, "idle")
        tryCompare(m, "shown", "idle", 1500)
        m.pausedAt = Date.now() - 200000
        tryCompare(m, "pose", "sleep", 4000)
        Backend.Player.isPlaying = true
        compare(m.pose, "stretch")
    }
    function test_song_change_startles_only_when_skipped() {
        const m = makeMascot()
        m.step()
        m.leftSeen = 1500                                       // it was ending by itself
        Backend.Player.trackUri = "spotify:track:next"
        compare(m.oneShot, "")
        m.step()
        m.step()
        verify(m.leftSeen > 6000)
        Backend.Player.trackUri = "spotify:track:other"
        compare(m.oneShot, "surprise")
    }
    function test_mixing_and_volume() {
        const m = makeMascot()
        Backend.Player.mixing = true
        compare(m.pose, "mix")
        Backend.Player.mixing = false
        Backend.Player.volume = 95
        compare(m.pose, "ears")
        m.oneShot = ""
        Backend.Player.volume = 5
        compare(m.pose, "listen")                               // not twice in a row
        m.volumeAfter = 0
        Backend.Player.volume = 50
        compare(m.pose, "listen")
        Backend.Player.volume = 4
        compare(m.pose, "lean")
    }

    // --- the mouse ---------------------------------------------------------------------------------
    function test_petting() {
        const m = makeMascot()
        for (const x of [10, 40, 12, 44, 10]) m.strokedAt(x)
        compare(m.pose, "pet")
        m.petUntil = 0
        tryVerify(() => m.pose === "listen", 1500)
        const calm = Brain.newStroke()
        verify(!Brain.stroke(calm, 10, 0, 8))
        verify(!Brain.stroke(calm, 60, 100, 8))                 // just passing by
    }
    function test_looks_at_the_cursor() {
        Backend.Player.isPlaying = false
        const m = makeMascot()
        mouseMove(test, m.veli.x - 60, m.veli.y - 5)
        mouseMove(test, m.veli.x - 50, m.veli.y - 5)
        tryCompare(m, "pose", "gaze", 1000)
        verify(m.facingLeft)
        compare(Brain.gazeRow(100, 0), 0)
        compare(Brain.gazeRow(60, -70), 1)
        compare(Brain.gazeRow(5, -90), 2)
        m.attendUntil = 0                                       // the cursor stays there, still
        tryVerify(() => m.pose !== "gaze", 1000)
    }

    // --- cost ----------------------------------------------------------------------------------------
    function test_performance_mode_and_hidden_window() {
        Backend.Player.trackEnergy = 0.95
        Backend.Player.trackBpm = 128
        const m = makeMascot()
        compare(m.pose, "hype")
        Theme.performanceMode = true
        verify(!m.tick.running)
        compare(m.shown, "idle")
        const f = m.frame
        wait(200)
        compare(m.frame, f)
        Theme.performanceMode = false
        verify(m.tick.running)
        Theme.windowVisible = false
        verify(!m.tick.running)
    }
    function test_unfocused_for_long_freezes_then_wakes() {
        const m = makeMascot()
        Theme.windowFocused = false
        m.blurredAt = Date.now() - 60000
        if (m.live) m.step()
        else { m.asleep = m.dozed = m.blurNap = true }
        verify(!m.tick.running)
        Theme.windowFocused = true
        compare(m.pose, "stretch")
        verify(m.tick.running)
    }
    function test_reduced_motion_holds_one_frame() {
        Theme.reduceMotion = true
        Backend.Player.trackEnergy = 0.7
        const m = makeMascot()
        compare(m.shown, "dance")
        compare(m.frame, Sheets.states.dance.still)
        verify(!m.tick.running)
        const x = m.veli.x
        m.attend(-50, 0)
        m.strokedAt(10); m.strokedAt(60); m.strokedAt(10); m.strokedAt(60); m.strokedAt(10)
        compare(m.shown, "dance")
        Backend.Player.trackEnergy = 0.2                        // the pose follows, at once
        compare(m.shown, "sway")
        compare(m.veli.x, x)
    }

    // --- empty states and cameo ------------------------------------------------------------------------
    function test_empty_state_pose_is_opt_in() {
        const e = createTemporaryObject(emptyComponent, test)
        const veli = findChild(e, "emptyStateVeli")
        Backend.Settings.mascotEnabled = true
        compare(veli.pose, "think")                             // nobody asked for anything else
        e.mascotPose = "dj"
        compare(veli.pose, "dj")
        tryCompare(veli.mascot, "shown", "dj", 1500)            // through the way out of the other
        Backend.Settings.mascotEnabled = false
        compare(veli.pose, "think")
    }
    function test_cameo_shows_the_dances_on_hover_and_rests_after() {
        const c = createTemporaryObject(cameoComponent, test, { x: 300, y: 300 })
        const m = c.mascot
        m.oneShot = ""
        verify(!m.live)
        compare(m.shown, "idle")                                // not frozen in a half-finished pose
        Backend.Player.trackUri = "spotify:track:while-frozen"
        compare(m.shown, "idle")
        mouseMove(c, 20, 20)
        tryVerify(() => c.turn === 0 && m.live, 1000)
        compare(m.pose, "sway")
        m.barDone("sway")
        compare(m.pose, "groove")
        mouseMove(test, 10, 10)
        tryVerify(() => c.turn < 0 && !m.live, 1000)
        compare(m.shown, "idle")
    }
}
