import QtQuick
import "../../theme"

// «Aurora»: curtains of light hang in the night behind the cover, over dark water; the same light as
// the «Aurora» of the player bar, grown to the size of the room. They burn in two colours of the cover
// along the spectrum, bass in the middle of the sky; a beat runs along their foot in the third colour.
// The pointer lifts the cloth like a hand, drags it along and makes it burn higher.
//   folds (where each column of the room crosses each curtain, one line per crossing) -> sky (all the rest).
// Everything that moves is a uniform copied on Theme.v6.stepped() or on the pointer's own steps
// (LightPointer); at rest nothing repaints.
Scene {
    id: scene
    objectName: "auroraScene"

    readonly property real floorGap: 0.10          // from the art down to the water, sides of the cover
    readonly property real past: 1.25              // the folds are kept this far past the edges: the cloth moves
    readonly property int slideSize: 256
    readonly property int wakeMs: 900
    readonly property int restMs: 1100

    property real wake: live ? 1 : 0
    Behavior on wake {
        enabled: Theme.interactionAllowed && Theme.motion.scale > 0
        NumberAnimation { duration: scene.live ? scene.wakeMs : scene.restMs; easing.type: Easing.InOutQuad }
    }

    property real stirred: 0                       // turns the pointer added to the drift of the cloth
    readonly property real flow: Theme.v6.flow + stirred
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d low: Qt.vector4d(0, 0, 0, 0)
    property vector4d middle: Qt.vector4d(0, 0, 0, 0)
    property vector4d high: Qt.vector4d(0, 0, 0, 0)
    // Four steps of the spectrum, four bands each. A curtain has no weight but it takes its time: it
    // lights up at once and goes out slowly.
    function notes(from, was) {
        const b = Theme.v7.bands, k = Theme.v6.bandGain / 4
        const at = (i, old) => {
            const now = k * ((b[i] || 0) + (b[i + 1] || 0) + (b[i + 2] || 0) + (b[i + 3] || 0))
            return old + (now - old) * (now > old ? 0.22 : 0.045)
        }
        return Qt.vector4d(at(from, was.x), at(from + 4, was.y), at(from + 8, was.z), at(from + 12, was.w))
    }
    Connections {
        target: Theme.v6
        enabled: scene.live
        function onStepped() {
            const v = Theme.v6
            scene.tones = v.tones
            scene.pulse = Qt.vector4d(v.swell, v.kick, v.bass, 0)
            scene.waves = v.waves
            scene.low = scene.notes(0, scene.low)
            scene.middle = scene.notes(16, scene.middle)
            scene.high = scene.notes(32, scene.high)
        }
    }

    LightPointer {
        id: pointer
        anchors.fill: parent
        live: scene.live
        onStepped: dt => { if (dt > 0) scene.stirred = (scene.stirred + dt * Theme.lights.stirFlow * pointer.heat) % 1000 }
    }

    // ---- one cover to the next: two photographs of the art, crossed in the water
    property real turn: 0
    property bool second: false
    property bool lit: false                       // the first cover is there from the start, not out of black
    Behavior on turn { enabled: scene.lit; NumberAnimation { duration: Theme.motion.coverFade; easing.type: Easing.InOutQuad } }
    onArtChanged: load()
    Component.onCompleted: if (!lit) load()        // the binding may have loaded it already
    function load() {
        if (!art)
            return
        const back = second ? photoA : photoB
        back.sourceItem = art
        back.scheduleUpdate()
        second = !second
        turn = second ? 1 : 0
        lit = true
    }
    onLiveChanged: {                               // the window may have dropped it while hidden
        const photo = second ? photoB : photoA
        if (live && photo.sourceItem)
            photo.scheduleUpdate()
    }
    ShaderEffectSource {
        id: photoA
        visible: false; live: false; mipmap: true; smooth: true
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }
    ShaderEffectSource {
        id: photoB
        visible: false; live: false; mipmap: true; smooth: true
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }

    component Pass: ShaderEffect {
        readonly property real flow: scene.flow
        readonly property real wake: scene.wake
        readonly property real dark: scene.dark
        readonly property vector4d cover: Qt.vector4d(scene.coverRect.x, scene.coverRect.y, scene.coverRect.width, scene.coverRect.height)
        readonly property vector4d room: Qt.vector4d(scene.width, scene.height,
            scene.coverRect.y + scene.coverRect.height * (1 + scene.floorGap), scene.coverCorner)
        readonly property vector4d cam: Qt.vector4d(scene.presence, scene.turn, scene.past, Screen.devicePixelRatio)
        readonly property vector4d tones: scene.tones
        readonly property vector4d pulse: Qt.vector4d(scene.pulse.x, scene.pulse.y, scene.pulse.z, pointer.heat)
        readonly property vector4d low: scene.low
        readonly property vector4d middle: scene.middle
        readonly property vector4d high: scene.high
        readonly property vector4d waves: scene.waves
        readonly property vector4d hand: Qt.vector4d(pointer.heavy.x, pointer.heavy.y, pointer.near, pointer.push.x)
        readonly property vector4d quietA: scene.quietA
        readonly property vector4d quietB: scene.quietB
        readonly property vector4d quietC: scene.quietC
        readonly property real quietLum: scene.quietLum
        readonly property color colorA: scene.colorA
        readonly property color colorB: scene.colorB
        readonly property color pop: scene.pop
        readonly property color ground: scene.groundNow
        blending: false
    }
    property color colorA: Theme.trio.a
    property color colorB: Theme.trio.b
    property color pop: Theme.trio.pop
    property color groundNow: ground
    Behavior on colorA { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on colorB { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on pop { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on groundNow { ColorAnimation { duration: Theme.motion.coverFade } }

    Pass {
        id: foldsPass
        width: Math.max(1, Math.round(scene.width * scene.past)); height: 20     // SHEETS * TURNS
        visible: false
        fragmentShader: "shaders/aurora_folds.frag.qsb"
    }
    ShaderEffectSource {
        id: foldsMap
        sourceItem: foldsPass
        visible: false; smooth: false                // two crossings must not be blended into a third
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(foldsPass.width, foldsPass.height)
    }
    Pass {
        anchors.fill: parent
        readonly property var folds: foldsMap
        readonly property var slotA: photoA
        readonly property var slotB: photoB
        fragmentShader: "shaders/aurora_sky.frag.qsb"
    }
}
