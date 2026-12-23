import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/scenes"

// «Fluido»: it lives with the music, comes to rest when it stops, and at rest nothing is drawn.
TestCase {
    id: tests
    name: "SceneFluid"
    width: 640
    height: 400
    visible: true
    when: windowShown

    readonly property var warm: ({"base": "#EEAEC2", "glow": "#EEAEC2", "veilDark": "#430923", "veilLight": "#FF9FC2", "inkDark": "#FFFFFF", "inkLight": "#000000", 
        "colors": ["#EEAEC2", "#383432", "#514E4D", "#777172", "#A6969A"], 
        "veilDarkOpacity": 0.43137254901960786, "veilLightOpacity": 0.4196078431372549, "veilDarkMovingOpacity": 0.8, "veilLightMovingOpacity": 0.5725490196078431, 
        "blobDarkMovingOpacity": 0.1568627450980392, "blobLightMovingOpacity": 0.8509803921568627, "scrimDarkOpacity": 0.6274509803921569, "scrimLightOpacity": 0.34509803921568627})
    readonly property var cold: ({"base": "#2E414F", "glow": "#6A7281", "veilDark": "#00274B", "veilLight": "#6FCEFF", "inkDark": "#FFFFFF", "inkLight": "#000000", 
        "colors": ["#111A21", "#2E414F", "#666E7D", "#ADAAA5", "#E6E4DF"], 
        "veilDarkOpacity": 0.3137254901960784, "veilLightOpacity": 0.5372549019607843, "veilDarkMovingOpacity": 0.8, "veilLightMovingOpacity": 0.615686274509804, 
        "blobDarkMovingOpacity": 0.01568627450980392, "blobLightMovingOpacity": 0.8509803921568627, "scrimDarkOpacity": 0.7411764705882353, "scrimLightOpacity": 0.2235294117647059})

    Component {
        id: sceneComponent
        FluidScene {
            anchors.fill: parent
            live: Theme.v6.live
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
    SignalSpy { id: steps; signalName: "tickChanged" }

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
        Theme.reduceMotion = false
    }
    // The offscreen platform (how the whole suite runs) draws no shaders, so no layer ever reports
    // its picture: there the test answers for it. With `-platform windows` the real one is waited for.
    readonly property bool draws: GraphicsInfo.api !== GraphicsInfo.Software
    function waitPoured(scene) {
        if (draws) {
            tryCompare(scene, "poured", true)
        } else {
            wait(50)        // the pours still queued
            scene.poured = true
        }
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
        steps.clear()
        frames.target = tests.Window.window
        verify(frames.valid)
        wait(300)          // what was already on its way
        frames.clear()
        wait(600)
        compare(steps.count, 0)
        compare(frames.count, 0)
        verify(!findChild(scene, "fluidSettle").running)
    }

    function test_1_lives_with_the_music() {
        const scene = make()
        verify(scene.live)
        waitPoured(scene)
        tryVerify(() => steps.count > 10, 3000)
        tryCompare(scene, "still", 0, 3000)
        compare(scene.seed, 0)          // it flows from what it was: the past is not poured again
        verify(scene.dt >= scene.stepMin && scene.dt <= scene.stepMax)
        verify(scene.tones.x > 0)
    }

    function test_2_step_is_bounded() {
        const scene = make()
        waitPoured(scene)
        play(false)
        tryCompare(scene, "still", 1, 6000)
        scene.pending = 0               // what the last frame left short of a step
        steps.clear()
        scene.advance(0.007)            // 144 Hz: every other frame
        compare(steps.count, 0)
        scene.advance(0.007)
        compare(steps.count, 1)
        fuzzyCompare(scene.dt, 0.014, 0.0001)
        scene.advance(0.5)              // a hitch does not tear the water
        fuzzyCompare(scene.dt, scene.stepMax, 0.0001)
    }

    function test_3_rests_and_wakes() {
        const scene = make()
        waitPoured(scene)
        tryCompare(scene, "still", 0, 4000)
        play(false)
        verify(!scene.live)
        verify(scene.still < 0.2)       // it settles, it does not cut
        tryCompare(scene, "still", 1, 6000)
        checkRests(scene)
        play(true)
        tryVerify(() => steps.count > 5, 3000)
        tryCompare(scene, "still", 0, 3000)
        compare(scene.seed, 0)
    }

    function test_4_still_picture_without_motion() {
        Theme.reduceMotion = true
        const scene = make()
        verify(!scene.live)
        waitPoured(scene)
        compare(scene.seed, 1)
        checkRests(scene)
        scene.coverRect = Qt.rect(80, 40, 180, 180)     // it follows its cover, once
        tryVerify(() => steps.count === 1, 2000)
        waitPoured(scene)
        checkRests(scene)
    }

    function test_5_new_song_spreads() {
        const scene = make()
        waitPoured(scene)
        tryCompare(scene, "still", 0, 4000)
        const before = String(scene.tintA)
        Theme.setCoverPalette(cold)
        tryVerify(() => scene.sweep < 1, 1000)
        compare(String(scene.lastA), before)
        verify(String(scene.tintA) !== before)
        tryCompare(scene, "sweep", 1, 4000)
        compare(scene.seed, 0)
    }

    function test_6_resize_keeps_the_ink() {
        const scene = make()
        waitPoured(scene)
        tryCompare(scene, "still", 0, 4000)
        scene.anchors.fill = undefined
        scene.width = 480
        scene.height = 400
        wait(50)
        compare(scene.seed, 0)
        const ink = findChild(scene, "fluidInk")
        compare(ink.textureSize, scene.inkGrid)
    }
}
