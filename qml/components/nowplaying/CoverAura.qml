import QtQuick
import Velo.Backend
import "../../theme"

// The album's own reactive: light that leaves the sleeve along its whole outline (square or
// circle) and follows the full spectrum, in the cover's two blending colours, with beats and
// peaks in the one that stands out (Theme.trio). shaders/aura.frag draws it in one pass.
// Everything that moves comes from Theme.v6 (the shared music clock); nothing runs at rest.
//  - Paused or with the visualizer still: it folds back to a quiet halo (`strength`, `wake`).
//  - Reducir movimiento: only the halo.
ShaderEffect {
    id: aura
    objectName: "npCoverAura"

    property real artSize: 0
    property real artCorner: 0
    property string shape: "wave"          // "bars" | "wave", the user's visualizer shape
    property real reach: 0                 // how far the light goes past the sleeve, px

    readonly property bool live: Theme.v6.live
    property real wake: live ? 1 : 0       // 0 = quiet halo, 1 = following the music
    Behavior on wake {
        enabled: Theme.interactionAllowed
        NumberAnimation { duration: Math.max(1, Theme.motion.slow); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
    }

    // ---- uniforms (names match the shader)
    readonly property size itemSize: Qt.size(width, height)
    readonly property real artHalf: artSize / 2
    readonly property real corner: Math.max(1, Math.min(artCorner, artHalf))
    readonly property real gain: Theme.v6.spectrumGain * wake
    readonly property real bars: shape === "bars" ? 1 : 0
    readonly property real flow: Theme.v6.flow
    readonly property real energy: Theme.v6.bass * wake
    readonly property real strength: 0.55 + 0.45 * wake
    readonly property vector4d waves: Theme.v6.waves
    property color colorA: Theme.trio.a
    property color colorB: Theme.trio.b
    property color pop: Theme.trio.pop
    Behavior on colorA { enabled: aura.visible && Theme.motion.coverFade > 0; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on colorB { enabled: aura.visible && Theme.motion.coverFade > 0; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on pop { enabled: aura.visible && Theme.motion.coverFade > 0; ColorAnimation { duration: Theme.motion.coverFade } }

    readonly property var bands: Theme.v7.bands
    function pack(offset: int): vector4d {
        return Qt.vector4d(bands[offset] || 0, bands[offset + 1] || 0,
                           bands[offset + 2] || 0, bands[offset + 3] || 0)
    }
    readonly property vector4d bins0: pack(0)
    readonly property vector4d bins1: pack(4)
    readonly property vector4d bins2: pack(8)
    readonly property vector4d bins3: pack(12)
    readonly property vector4d bins4: pack(16)
    readonly property vector4d bins5: pack(20)
    readonly property vector4d bins6: pack(24)
    readonly property vector4d bins7: pack(28)
    readonly property vector4d bins8: pack(32)
    readonly property vector4d bins9: pack(36)
    readonly property vector4d bins10: pack(40)
    readonly property vector4d bins11: pack(44)

    width: artSize + 2 * reach
    height: width
    fragmentShader: Qt.resolvedUrl("shaders/aura.frag.qsb")
    Accessible.ignored: true
}
