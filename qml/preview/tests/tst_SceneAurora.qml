import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/scenes"

// «Aurora»: it lives with the music, comes to rest when it stops, and at rest nothing is drawn.
TestCase {
    id: tests
    name: "SceneAurora"
    width: 640
    height: 400
    visible: true
    when: windowShown

    function palette(base, glow, dark, light, colors) {
        return { base: base, glow: glow, veilDark: dark, veilLight: light, inkDark: "#FFFFFF", inkLight: "#000000", colors: colors,
                 veilDarkOpacity: 0.4, veilLightOpacity: 0.4, veilDarkMovingOpacity: 0.8, veilLightMovingOpacity: 0.6,
                 blobDarkMovingOpacity: 0.1, blobLightMovingOpacity: 0.8, scrimDarkOpacity: 0.7, scrimLightOpacity: 0.3 }
    }
    readonly property var warm: palette("#EEAEC2", "#EEAEC2", "#430923", "#FF9FC2", ["#EEAEC2", "#383432", "#A6969A"])
    readonly property var cold: palette("#2E414F", "#6A7281", "#00274B", "#6FCEFF", ["#111A21", "#2E414F", "#666E7D"])
    // Two covers.
    Rectangle { id: coverA; width: 64; height: 64; color: "#EEAEC2"; opacity: 0.99 }
    Rectangle { id: coverB; width: 64; height: 64; color: "#2E414F"; opacity: 0.99 }

    Component {
        id: sceneComponent
        AuroraScene {
            anchors.fill: parent
            live: Theme.v6.live
            art: coverA
            artReady: true
            coverRect: Qt.rect(60, 40, 180, 180)
            coverCorner: 16
            quietA: Qt.vector4d(30, 240, 240, 150)
            quietB: Qt.vector4d(320, 50, 300, 340)
        }
    }

    // A kick at 120 bpm, so that the music's clock never settles.
    property real t: 0
    FrameAnimation {
        running: Theme.v6.live
        onTriggered: {
            tests.t += frameTime
            const hit = Math.exp(-((tests.t * 2) % 1) * 5), bands = []
            for (let i = 0; i < 48; ++i)
                bands.push(0.1 + 0.8 * hit * Math.exp(-i / 10) + 0.15 * Math.abs(Math.sin(i + tests.t * 3)))
            Backend.Visualizer.bands = bands
        }
    }
    SignalSpy { id: frames; signalName: "frameSwapped" }
    SignalSpy { id: steps; signalName: "pulseChanged" }

    function play(on) {
        Backend.Player.isPlaying = on
        Theme.playing = on
        Backend.Visualizer.running = on
    }
    function init() {
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Theme.windowFocused = true
        Theme.windowVisible = true
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.tintUi = true
        Theme.setCoverPalette(warm)
        play(true)
    }
    function cleanup() {
        play(false)
        Theme.windowVisible = true
        Theme.reduceMotion = false
    }
    function make() {
        const scene = createTemporaryObject(sceneComponent, tests)
        verify(scene)
        steps.target = scene
        steps.clear()
        return scene
    }
    // Nothing steps and the window presents no frame for a while.
    function checkRests(scene) {
        frames.target = tests.Window.window
        verify(frames.valid)
        wait(300)          // what was already on its way
        steps.clear()
        frames.clear()
        wait(600)
        compare(steps.count, 0)
        compare(frames.count, 0)
    }

    function test_1_lives_with_the_music() {
        const scene = make()
        verify(scene.live)
        tryVerify(() => steps.count > 10, 3000)
        tryCompare(scene, "wake", 1, 3000)
        tryVerify(() => scene.pulse.z > 0, 2000)
    }

    function test_2_rests_and_wakes() {
        const scene = make()
        tryCompare(scene, "wake", 1, 3000)
        play(false)
        verify(!scene.live)
        verify(scene.wake > 0.5)        // it settles, it does not cut
        tryCompare(scene, "wake", 0, 4000)
        checkRests(scene)
        play(true)
        tryVerify(() => steps.count > 5, 3000)
        tryCompare(scene, "wake", 1, 3000)
    }

    function test_3_still_picture_without_motion() {
        Theme.reduceMotion = true
        const scene = make()
        verify(!scene.live)
        compare(scene.wake, 0)
        checkRests(scene)
    }

    function test_4_rests_while_hidden() {
        const scene = make()
        tryCompare(scene, "wake", 1, 3000)
        Theme.windowVisible = false
        verify(!scene.live)
        tryCompare(scene, "wake", 0, 4000)
        steps.clear()
        wait(300)
        compare(steps.count, 0)
        Theme.windowVisible = true
        tryVerify(() => steps.count > 5, 3000)
    }

    function test_5_new_song_crosses() {
        const scene = make()
        wait(Theme.motion.coverFade + 300)      // its own first picture is in
        const color = String(scene.colorA), turn = scene.turn
        Theme.setCoverPalette(cold)
        scene.art = coverB
        compare(String(scene.colorA), color)     // no jump
        tryVerify(() => scene.turn > 0.05 && scene.turn < 0.95, 1000)
        verify(String(scene.colorA) !== color)
        tryVerify(() => scene.turn === (turn > 0.5 ? 0 : 1), 3000)
    }
}
