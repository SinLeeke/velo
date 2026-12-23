import QtQuick
import "../../theme"
import "../../theme/trio.js" as Trio

// What «Cristal» and «Materia» share: how the music moves things that weigh, the colours as light, and
// the cover's picture kept long enough for one to cross into the next. Shaders read it through
// GlassPass. At rest (`live` false) `wake` runs down to 0 and nothing here changes any more.
Scene {
    id: scene

    readonly property int seaScale: 3            // the light behind is drawn this much smaller
    readonly property int printSide: 512         // px of the cover's print the glass looks at
    readonly property int wakeMs: 900
    readonly property int settleMs: 1500
    readonly property real jellySpring: 17       // rad/s ...
    readonly property real jellyDamping: 0.22    // ... and damping ratio: dense, it rings a few times
    readonly property real voiceTau: 0.30
    readonly property real roamRest: 0.013       // journeys per second
    readonly property real roamVoice: 0.022
    readonly property real roamSwell: 0.012
    readonly property real sparkRest: 0.05       // turns per second
    readonly property real sparkTreble: 0.55

    // ---- state that has inertia
    property real wake: live ? 1 : 0
    Behavior on wake {
        enabled: Theme.interactionAllowed && Theme.motion.scale > 0
        NumberAnimation { duration: scene.live ? scene.wakeMs : scene.settleMs; easing.type: Easing.InOutSine }
    }
    property real roam: 0.13
    property real flow: 0.2
    property real spark: 0
    property real jelly: 0
    property real jellyV: 0
    property real voice: 0
    property vector4d music: Qt.vector4d(0, 0, 0, 0)
    property vector4d beat: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d spots: Qt.vector4d(0, 0, 0, 0)
    Connections {
        target: Theme.v6
        enabled: scene.live
        function onStepped() {
            const v = Theme.v6, dt = Math.min(0.05, v.clock.frameTime)
            scene.jellyV += (scene.jellySpring * scene.jellySpring * (v.bass - scene.jelly)
                             - 2 * scene.jellyDamping * scene.jellySpring * scene.jellyV) * dt
            scene.jelly += scene.jellyV * dt
            scene.voice += (v.tones.y - scene.voice) * (1 - Math.exp(-dt / scene.voiceTau))
            scene.roam = (scene.roam + dt * (scene.roamRest + scene.roamVoice * scene.voice + scene.roamSwell * v.swell)) % 64
            scene.flow = (scene.flow + dt * v.flowSpeed) % 1000
            scene.spark = (scene.spark + dt * (scene.sparkRest + scene.sparkTreble * v.tones.z)) % 10
            scene.music = Qt.vector4d(scene.jelly, scene.voice, v.tones.z, v.swell)
            scene.beat = Qt.vector4d(v.kick, v.bass, v.tones.w, scene.spark)
            scene.waves = v.waves
            scene.spots = v.spots
        }
    }

    // ---- colours cross with the song
    // The blends are made to be read as ink; as light they need their colour back (a grey has none to
    // give back and stays grey), and two hues that are nearly one part a little, or nothing mixes.
    readonly property real chromaGain: dark ? 4.2 : 2.6
    readonly property real chromaMost: dark ? 0.18 : 0.13
    readonly property real hueApart: 24          // degrees
    readonly property var inks: {
        const a = Trio.lch(Theme.trio.a), b = Trio.lch(Theme.trio.b), gap = (b.h - a.h + 540) % 360 - 180
        const push = Math.max(0, hueApart - Math.abs(gap)) / 2 * (gap < 0 ? -1 : 1)
        return [asLight(a, -push), asLight(b, push)]
    }
    function asLight(k, push) {
        // A yellow in the dark is mud: it leans to amber, as it does in a real room.
        const amber = dark ? 16 * Math.max(0, 1 - Math.abs(k.h - 92) / 34) : 0
        return Trio.make(dark ? 0.68 : 0.74, Math.min(chromaMost, k.c * chromaGain), k.h + push - amber)
    }
    property color inkA: inks[0]
    property color inkB: inks[1]
    property color inkPop: Theme.trio.pop
    property color inkGround: scene.ground
    readonly property bool fades: visible && Theme.motion.coverFade > 0
    Behavior on inkA { enabled: scene.fades; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on inkB { enabled: scene.fades; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on inkPop { enabled: scene.fades; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on inkGround { enabled: scene.fades; ColorAnimation { duration: Theme.motion.coverFade } }

    // ---- the picture: a print of each cover, taken once, so the old one lasts while they cross
    component Print: ShaderEffectSource {
        live: false
        visible: false
        mipmap: true
        smooth: true
        textureSize: Qt.size(scene.printSide, scene.printSide)
        wrapMode: ShaderEffectSource.ClampToEdge
    }
    Print { id: printA }
    Print { id: printB }
    property Item now: printA
    property Item before: printA
    property real turn: 1
    property bool printed: false
    function take() {
        if (!art || !artReady)
            return
        const next = printed && now === printA ? printB : printA
        before = printed ? now : next
        now = next
        next.sourceItem = art
        next.scheduleUpdate()
        if (printed && fades) {
            turn = 0
            cross.restart()
        }
        printed = true
    }
    // A timer and not Qt.callLater, which may call a scene that is already gone.
    Timer { id: takeSoon; interval: 0; onTriggered: scene.take() }
    onArtChanged: takeSoon.restart()
    onArtReadyChanged: takeSoon.restart()
    onLiveChanged: if (live && printed) now.scheduleUpdate()     // the window may have dropped it while hidden
    NumberAnimation { id: cross; target: scene; property: "turn"; to: 1; duration: Theme.motion.coverFade; easing.type: Easing.InOutSine }
}
