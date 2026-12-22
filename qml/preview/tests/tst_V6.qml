import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/fx"
import "../../components/motion"
import "../../views" as Views

TestCase {
    id: tests
    name: "V6"
    width: 1100
    height: 720
    visible: true
    when: windowShown

    Component { id: cardComponent; FxCard { width: 300 } }
    Component { id: glowComponent; BeatGlow {} }
    Component { id: stageComponent; Views.NowPlaying { anchors.fill: parent } }

    function init() {
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Backend.Player.remote = false
        Backend.Player.djSpeaking = false
        Backend.Player.isPlaying = true
        Backend.Player.resetFx()
        Backend.Visualizer.running = false
        Theme.windowFocused = true
        Theme.windowVisible = true
        Theme.playing = true
        Theme.reduceMotion = false
        Theme.performanceMode = false
    }

    function cleanup() {
        Backend.Visualizer.running = false
        Backend.Player.resetFx()
    }

    function test_presets_sliders_and_reset() {
        const card = createTemporaryObject(cardComponent, tests)
        const speed = findChild(card, "fxSpeedSlider")
        const reverb = findChild(card, "fxReverbSlider")
        compare(speed.from, 0.70)
        compare(speed.to, 1.25)
        for (const [key, rate, wet] of [["slowedReverb", 0.8, 0.45], ["normal", 1, 0],
                                       ["slowed", 0.85, 0], ["nightcore", 1.15, 0]]) {
            const chip = findChild(card, "fxPreset_" + key)
            mouseClick(chip)
            verify(chip.selected)
            compare(speed.value, rate)
            compare(reverb.value, wet)
        }
        speed.forceActiveFocus()
        keyClick(Qt.Key_Right)
        fuzzyCompare(Backend.Player.fxSpeed, 1.16, 0.00001)
        reverb.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(Backend.Player.fxReverb, 0.01)
        mouseClick(findChild(card, "fxReset"))
        compare(speed.value, 1)
        compare(reverb.value, 0)
    }

    function test_unavailable() {
        const card = createTemporaryObject(cardComponent, tests)
        Backend.Player.djSpeaking = true
        verify(!card.available)
        verify(findChild(card, "fxUnavailable").visible)
        Backend.Player.djSpeaking = false
        Backend.Player.remote = true
        verify(!findChild(card, "fxSpeedSlider").enabled)
        verify(!findChild(card, "fxReverbSlider").enabled)
        verify(!findChild(card, "fxPreset_nightcore").enabled)
    }

    function test_shared_beat_and_rest() {
        const glow = createTemporaryObject(glowComponent, tests)
        Backend.Visualizer.bands = [0, 0, 0, 0]
        Backend.Visualizer.running = true
        Backend.Visualizer.bands = [1, 1, 1, 1]
        tryVerify(() => glow.level > 0)
        compare(glow.level, Theme.v6.bass)
        verify(Theme.v6.kick > 0)
        // Focus only matters with «Pausar en segundo plano» on.
        Theme.windowFocused = false
        verify(Theme.v6.live)
        Theme.windowFocused = true
        Theme.pauseInBackground = true
        for (const [owner, prop, off] of [[Theme, "windowFocused", false], [Theme, "windowVisible", false],
                                         [Theme, "performanceMode", true], [Theme, "reduceMotion", true],
                                         [Backend.Player, "isPlaying", false], [Backend.Visualizer, "running", false]]) {
            owner[prop] = off
            verify(!Theme.v6.live, prop)
            verify(!Theme.v6.clock.running, prop)
            compare(glow.level, 0)
            compare(Theme.v6.kick, 0)
            owner[prop] = !off
            tryVerify(() => glow.level > 0)
        }
        Theme.pauseInBackground = false
        Backend.Visualizer.bands = [0, 0, 0, 0]
        tryCompare(Theme.v6.clock, "running", false)
        compare(glow.level, 0)
        compare(Theme.v6.kick, 0)
    }

    function test_stage_effects_follow_player() {
        Theme.reduceMotion = true
        const stage = createTemporaryObject(stageComponent, tests)
        const button = findChild(stage, "npFxButton")
        const popup = findChild(stage, "npFxPopup")
        verify(button.visible)
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        tryCompare(popup, "opened", true)
        const card = popup.contentItem
        mouseClick(findChild(card, "fxPreset_slowedReverb"))
        compare(Backend.Player.fxReverb, 0.45)
        Backend.Player.remote = true
        verify(findChild(card, "fxUnavailable").visible)
        keyClick(Qt.Key_Escape)
        tryCompare(popup, "opened", false)
    }

    // The album made of matter: a stage with a cover, following `bands`.
    function matterStage(bands) {
        Backend.Player.coverUrl = Qt.resolvedUrl("../../mock/assets/cover_teal.png")
        Backend.Visualizer.enabled = true
        Backend.Visualizer.bands = Array(48).fill(0)
        Backend.Visualizer.running = true
        const stage = createTemporaryObject(stageComponent, tests)
        tryVerify(() => stage.coverArt.hasArt)
        Backend.Visualizer.bands = bands
        return stage
    }

    function test_matter_hears_every_register_data() {
        return [{ tag: "bass", from: 0, to: 12, tone: "x" }, { tag: "voice", from: 12, to: 30, tone: "y" },
                { tag: "treble", from: 30, to: 48, tone: "z" }]
    }
    function test_matter_hears_every_register(d) {
        const stage = matterStage(Array.from({ length: 48 }, (_, i) => i >= d.from && i < d.to ? 0.7 : 0))
        const matter = findChild(stage, "npCoverMatter")
        tryCompare(matter, "wake", 1)
        tryVerify(() => matter.pulse.x > 0.2, 3000, "the rim lets go")
        verify(Math.min(matter.waves.x, matter.waves.y, matter.waves.z) < 1, "the entrance strikes the rim")
        for (const tone of ["x", "y", "z"])
            compare(matter.tones[tone] > 0.3, tone === d.tone, tone)
        verify(findChild(stage, "npCoverAura").visible)
    }

    function test_matter_rests_whole_data() {
        return [{ tag: "paused", owner: Backend.Player, prop: "isPlaying", off: false },
                { tag: "hidden", owner: Theme, prop: "windowVisible", off: false },
                { tag: "reduceMotion", owner: Theme, prop: "reduceMotion", off: true },
                { tag: "performance", owner: Theme, prop: "performanceMode", off: true }]
    }
    function test_matter_rests_whole(d) {
        const stage = matterStage(Array(48).fill(0.7))
        const matter = findChild(stage, "npCoverMatter")
        tryCompare(matter, "wake", 1)
        tryVerify(() => matter.pulse.x > 0.2)
        d.owner[d.prop] = d.off
        if (d.tag === "paused")
            verify(matter.pulse.x > 0.2, "what is in the air comes home from where it was")
        tryCompare(matter, "wake", 0)
        verify(stage.coverArt.hasArt)
        const aura = findChild(stage, "npCoverAura")      // gone altogether in Modo rendimiento
        verify(!aura || !aura.visible, "nothing in the air")
        verify(!Theme.v6.clock.running)
        const flow = matter.flow
        Backend.Visualizer.bands = Array(48).fill(0.2)
        wait(60)
        compare(matter.flow, flow)
        compare(matter.wake, 0)
        d.owner[d.prop] = !d.off
    }

    function test_matter_leaves_with_the_visualizer() {
        const stage = matterStage(Array(48).fill(0.7))
        verify(findChild(stage, "npCoverAura"))
        Backend.Visualizer.enabled = false
        tryVerify(() => !findChild(stage, "npCoverAura"))
        compare(stage.coverArt.looseness, 0)
        verify(stage.coverArt.hasArt)
        Backend.Visualizer.enabled = true
    }
}
