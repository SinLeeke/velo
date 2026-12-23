import QtQuick
import "../../theme"

// «Proyector»: the cover is a film projector burning in a dark room full of haze.
//   slots -> slide (the art as light) -> air (volumetric beams, small) -> frame (floor, dust, film).
// Everything that moves is a uniform copied on Theme.v6.stepped(); at rest nothing repaints.
Scene {
    id: scene
    objectName: "beamScene"

    // ---- the room, in sides of the cover
    readonly property real floorGap: 0.10          // from the art down to the floor line
    readonly property real eyeHeight: 0.30         // the camera over that line
    readonly property real cameraFar: 3.4
    readonly property real lampFar: 1.35           // behind the art; nearer = wider beam
    readonly property int airWidth: 512            // widest the air is drawn, px
    readonly property int slideSize: 256
    readonly property int noiseSize: 256
    readonly property int wakeMs: 700
    readonly property int restMs: 1100

    property real wake: live ? 1 : 0
    Behavior on wake {
        enabled: Theme.interactionAllowed && Theme.motion.scale > 0
        NumberAnimation { duration: scene.live ? scene.wakeMs : scene.restMs; easing.type: Easing.InOutQuad }
    }

    property real flow: Theme.v6.flow
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d spots: Qt.vector4d(0, 0, 0, 0)
    property vector4d low: Qt.vector4d(0, 0, 0, 0)
    property vector4d middle: Qt.vector4d(0, 0, 0, 0)
    property vector4d high: Qt.vector4d(0, 0, 0, 0)
    function notes(from) {                         // four steps of the spectrum, four bands each
        const b = Theme.v7.bands, k = Theme.v6.bandGain / 4
        const at = i => k * ((b[i] || 0) + (b[i + 1] || 0) + (b[i + 2] || 0) + (b[i + 3] || 0))
        return Qt.vector4d(at(from), at(from + 4), at(from + 8), at(from + 12))
    }
    property real lean: 0                          // the voice, slow enough to be the weight of a lamp
    Connections {
        target: Theme.v6
        enabled: scene.live
        function onStepped() {
            const v = Theme.v6
            scene.tones = v.tones
            scene.pulse = Qt.vector4d(v.swell, v.kick, v.bass, 0)
            scene.waves = v.waves
            scene.low = scene.notes(0)
            scene.middle = scene.notes(16)
            scene.high = scene.notes(32)
            scene.spots = v.spots
            scene.lean += (v.tones.y - scene.lean) * 0.04
        }
    }

    // ---- one cover to the next: two photographs of the art, crossed in the slide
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

    ShaderEffect {
        id: noiseField
        width: scene.noiseSize; height: scene.noiseSize
        visible: false; blending: false
        fragmentShader: "shaders/beam_noise.frag.qsb"
    }
    ShaderEffectSource {
        id: noiseMap
        sourceItem: noiseField
        visible: false; live: false; smooth: true
        wrapMode: ShaderEffectSource.Repeat
        textureSize: Qt.size(scene.noiseSize, scene.noiseSize)
    }

    component Pass: ShaderEffect {
        readonly property var noise: noiseMap
        readonly property real flow: scene.flow
        readonly property real wake: scene.wake
        readonly property real dark: scene.dark
        readonly property real u: Math.max(1, scene.coverRect.width)
        readonly property real cx: scene.coverRect.x + scene.coverRect.width / 2
        readonly property real cy: scene.coverRect.y + scene.coverRect.height / 2
        readonly property real floorY: scene.coverRect.y + scene.coverRect.height + scene.floorGap * u
        readonly property real open: scene.wake * (0.08 * scene.pulse.z + 0.30 * scene.pulse.y + 0.14 * scene.pulse.x)
        readonly property real side: Math.max(-1, Math.min(1, (scene.width / 2 - cx) / Math.max(1, scene.width / 4)))
        readonly property vector4d cover: Qt.vector4d(scene.coverRect.x, scene.coverRect.y, scene.coverRect.width, scene.coverRect.height)
        readonly property vector4d room: Qt.vector4d(scene.width, scene.height, floorY, scene.coverCorner)
        readonly property vector4d lamp: Qt.vector4d(
            cx - u * (0.48 * side + 0.22 * Math.sin(6.2831853 * flow * 0.31) + scene.wake * 0.30 * (scene.lean - 0.4)),
            cy - u * (0.10 + 0.10 * Math.cos(6.2831853 * flow * 0.23)),
            u * (scene.lampFar - 0.3 * (1 - Math.abs(side))) * (1 - Math.min(0.55, open)), u * scene.cameraFar)
        readonly property vector4d cam: Qt.vector4d(cx - 0.05 * side * u, floorY - scene.eyeHeight * u,
                                                    scene.presence, scene.turn)
        readonly property vector4d tones: scene.tones
        readonly property vector4d pulse: Qt.vector4d(scene.pulse.x * scene.wake, scene.pulse.y * scene.wake, scene.pulse.z * scene.wake, Screen.devicePixelRatio)
        readonly property vector4d low: scene.low
        readonly property vector4d middle: scene.middle
        readonly property vector4d high: scene.high
        readonly property vector4d waves: scene.waves
        readonly property vector4d spots: scene.spots
        readonly property vector4d quietA: scene.quietA
        readonly property vector4d quietB: scene.quietB
        readonly property vector4d quietC: scene.quietC
        readonly property real quietLum: scene.quietLum
        readonly property point airStep: Qt.point(1 / airMap.textureSize.width, 1 / airMap.textureSize.height)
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
        id: slidePass
        width: scene.slideSize; height: scene.slideSize
        visible: false
        readonly property var slotA: photoA
        readonly property var slotB: photoB
        fragmentShader: "shaders/beam_slide.frag.qsb"
    }
    ShaderEffectSource {
        id: slideMap
        sourceItem: slidePass
        visible: false; smooth: true; mipmap: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }
    Pass {
        id: airPass
        width: scene.width; height: scene.height
        visible: false
        readonly property var slide: slideMap
        fragmentShader: "shaders/beam_air.frag.qsb"
    }
    ShaderEffectSource {
        id: airMap
        readonly property real shrink: Math.min(0.5, scene.airWidth / Math.max(1, scene.width))
        sourceItem: airPass
        visible: false; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.round(scene.width * shrink)), Math.max(1, Math.round(scene.height * shrink)))
    }
    Pass {
        id: cleanPass
        width: scene.width; height: scene.height
        visible: false
        readonly property var raw: airMap
        fragmentShader: "shaders/beam_clean.frag.qsb"
    }
    ShaderEffectSource {
        id: cleanMap
        mipmap: true
        sourceItem: cleanPass
        visible: false; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: airMap.textureSize
    }
    Pass {
        anchors.fill: parent
        readonly property var slide: slideMap
        readonly property var air: cleanMap
        fragmentShader: "shaders/beam.frag.qsb"
    }
}
