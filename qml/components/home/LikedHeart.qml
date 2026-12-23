import QtQuick
import Velo.Backend as Backend
import "../../theme"

// «Tus me gusta» has no picture: a heart of liquid glass stands in front of its sleeve
// (glass/shaders/heart.frag). It beats with the bass while it is the one in front.
ShaderEffect {
    id: heart
    property bool awake: false                     // in front, or pointed at
    property bool moves: true
    property real rise: 0
    property real shade: 0
    property real lean: 0
    property real phase: 1.1
    property real beat: awake ? Math.max(Theme.v6.bass, 0.55 * rise) : 0.55 * rise
    property real side: width * Math.max(1, Screen.devicePixelRatio)
    property color lightA: Theme.blendA
    property color lightB: Theme.blendB
    property color ink: Theme.vinyl.milk
    fragmentShader: Qt.resolvedUrl("../glass/shaders/heart.frag.qsb")
    readonly property bool flows: visible && awake && moves && Theme.v6.live && Backend.Player.isPlaying
    FrameAnimation { running: heart.flows; onTriggered: heart.phase = (heart.phase + 2 * Math.PI * frameTime * 1000 / Theme.vinyl.heartTurn) % (2 * Math.PI) }
}
