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

    // The room behind Now Playing (scenes/SceneStage).
    function roomStage(scene) {
        Backend.Player.coverUrl = Qt.resolvedUrl("../../mock/assets/cover_teal.png")
        Backend.Visualizer.enabled = true
        Backend.Visualizer.scene = scene
        Backend.Visualizer.bands = Array(48).fill(0.7)
        Backend.Visualizer.running = true
        const view = createTemporaryObject(stageComponent, tests)
        tryVerify(() => view.coverArt.hasArt)
        return view
    }

    function test_every_scene_lives_and_rests_data() {
        const rows = []
        for (const scene of ["fluid", "glass", "beam", "matter"])
            rows.push({ tag: scene, scene: scene })
        return rows
    }
    function test_every_scene_lives_and_rests(d) {
        const view = roomStage(d.scene), room = view.stage
        tryVerify(() => room.covering, 5000)
        const scene = room.front.item
        tryVerify(() => scene.live)
        compare(scene.artReady, true)
        // The scene knows where the art rests and where the text is.
        const at = view.coverArt.mapToItem(room, 0, 0)
        fuzzyCompare(scene.coverRect.x, at.x, 1)
        fuzzyCompare(scene.coverRect.y, at.y, 1)
        compare(scene.coverRect.width, view.coverArt.width)
        verify(scene.quietA.z > 0 && scene.quietC.z > 0)
        for (const [owner, prop, off] of [[Backend.Player, "isPlaying", false], [Theme, "windowVisible", false],
                                         [Theme, "reduceMotion", true]]) {
            owner[prop] = off
            verify(!scene.live, prop)
            owner[prop] = !off
            tryVerify(() => scene.live)
        }
        Theme.performanceMode = true
        tryVerify(() => !room.front && !room.active, 3000, "Modo rendimiento: no scene at all")
        Theme.performanceMode = false
        Backend.Visualizer.scene = "fluid"
    }

    function test_calm_and_the_visualizer_switch_leave_no_scene() {
        const view = roomStage("calm")
        verify(!view.stage.active)
        Backend.Visualizer.scene = "fluid"
        tryVerify(() => view.stage.covering, 5000)
        Backend.Visualizer.scene = "beam"
        tryVerify(() => view.stage.covering && view.stage.front.name === "beam", 5000)
        Backend.Visualizer.enabled = false
        tryVerify(() => !view.stage.active)
        Backend.Visualizer.enabled = true
        Backend.Visualizer.scene = "unknown"
        wait(30)
        verify(!view.stage.active)
        Backend.Visualizer.scene = "fluid"
    }
}
