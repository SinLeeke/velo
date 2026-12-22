import QtQuick
import "../../theme"

// What the album's matter needs to know, worked out once for the three effects that draw it
// (CoverSleeve and the CoverAura layers). Everything that moves comes from Theme.v6 (the shared
// music clock); at rest nothing here changes, so nothing is drawn again.
Item {
    id: matter
    objectName: "npCoverMatter"

    property real artSize: 0
    property real artCorner: 0
    property real loose: 1                 // 0..1 from the host: the sleeve flies in whole
    readonly property bool live: Theme.v6.live

    property real wake: live ? 1 : 0       // 0 = whole sleeve, 1 = following the music
    Behavior on wake {
        enabled: Theme.interactionAllowed && Theme.motion.scale > 0
        NumberAnimation {
            duration: matter.live ? Theme.aura.wakeMs : Theme.aura.settleMs
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeInOut
        }
    }

    // ---- uniforms (names match shaders/matter.glsl)
    readonly property real artHalf: artSize / 2
    readonly property real corner: Math.max(1, Math.min(artCorner, artHalf))
    readonly property real grid: Math.round(Math.max(Theme.aura.gridMin, Math.min(Theme.aura.gridMax, artSize / Theme.aura.shard)))
    // Room the host leaves around the art's centre and under the art, px: text starts there.
    property real sideRoom: Infinity
    property real belowRoom: Infinity
    readonly property real reach: Math.max(1, Math.min(artSize * Theme.aura.reach, Theme.aura.reachMax,
                                                       (sideRoom - artHalf) / Theme.aura.fadeEnd))
    readonly property real below: Math.max(1, Math.min(Theme.aura.below, belowRoom))
    readonly property real unit: Screen.devicePixelRatio
    readonly property real dark: Theme.dark ? 1 : 0
    readonly property real flow: Theme.v6.flow
    readonly property real give: wake * loose
    // Copied per step, not bound: Theme.v6 drops to 0 the moment the music stops, and what is in
    // the air must come home from where it was (`wake` brings it), not jump.
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d spots: Qt.vector4d(0, 0, 0, 0)
    Connections {
        target: Theme.v6
        function onStepped() {
            const v = Theme.v6
            matter.tones = v.tones
            matter.pulse = Qt.vector4d(v.swell, v.kick, v.bass, v.flowSpeed)
            matter.waves = v.waves
            matter.spots = v.spots
        }
    }

    property color colorA: Theme.trio.a
    property color colorB: Theme.trio.b
    property color pop: Theme.trio.pop
    readonly property bool fades: visible && Theme.motion.coverFade > 0
    Behavior on colorA { enabled: matter.fades; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on colorB { enabled: matter.fades; ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on pop { enabled: matter.fades; ColorAnimation { duration: Theme.motion.coverFade } }

    // While one cover becomes the next (0..1; 1 at rest), the matter is both.
    property real turn: 1
    property Item art: null
    property Item artBefore: null
}
