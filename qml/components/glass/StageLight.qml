import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../../theme/trio.js" as Trio

// The lamp of the library's room (shaders/stage.frag): it stands behind what the page puts on stage
// (`focusRect`) and glides there when the page changes; `level` is its dimmer; `horizon` draws the
// polished floor. Costs and rules are LavaLamp's: 1/8 of the window scaled up with a dither, time on
// the render thread (UniformAnimator), still without music, without motion or in the background.
ShaderEffect {
    id: lamp
    objectName: "glassLava"
    property rect focusRect: Qt.rect(width * 0.25, height * 0.2, width * 0.5, height * 0.4)
    property real level: 1
    property real shift: 0                           // px down, at once (the page scrolls)
    property real horizon: -1                        // y of the floor; < 0 = none
    property bool allowMotion: true
    property real beams: 0                           // spotlights over the stage (0-1)
    property real aside: 0                           // px the front has moved aside
    property real openLum: Theme.stage.lampOpen
    property color ground: Theme.bg

    readonly property bool moving: visible && Backend.Player.isPlaying && allowMotion
        && Theme.motion.scale > 0 && Theme.windowVisible && Theme.windowFocused
    readonly property real pulse: Theme.motion.scale > 0 && allowMotion ? Theme.v6.bass * Theme.g5.lavaReact : 0
    property real phase: 0.9
    readonly property real aspect: width / Math.max(1, height)
    readonly property real dark: Theme.dark ? 1 : 0
    readonly property real lum: Theme.light.page
    readonly property real open: openLum
    property color c0: Theme.light.a
    property color c1: Theme.light.b
    readonly property real gold: Trio.warmth(Trio.lch(c0).h) * Math.min(1, Trio.lch(c0).c / 0.05)

    // It glides; a resize or the first page places it at once.
    property bool settled: false
    component Glide: Behavior { enabled: lamp.settled && Theme.stage.lampMove > 0; NumberAnimation { duration: Theme.stage.lampMove; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut } }
    property real cx: (focusRect.x + focusRect.width / 2) / Math.max(1, width)
    property real cy: (focusRect.y + focusRect.height / 2) / Math.max(1, height)
    property real ex: Math.max(0.05, focusRect.width / 2 / Math.max(1, height))
    property real ey: Math.max(0.05, focusRect.height / 2 / Math.max(1, height))
    property real amount: level
    property real beam: beams
    readonly property real sway: aside / Math.max(1, height)
    property real floorAmt: horizon >= 0 ? 1 : 0
    property real _line: 0                           // stays while the floor fades
    onHorizonChanged: if (horizon >= 0) _line = horizon
    readonly property real floorY: (_line + shift) / Math.max(1, height)
    Glide on cx {}
    Glide on cy {}
    Glide on ex {}
    Glide on ey {}
    Glide on floorAmt {}
    Glide on beam {}
    // Not on the first frames: the room is lit from where it is.
    Component.onCompleted: Qt.callLater(() => { settled = true })
    readonly property vector4d spot: Qt.vector4d(cx, cy + shift / Math.max(1, height), ex, ey)

    visible: width > 0 && height > 0
    layer.enabled: visible
    layer.smooth: true
    layer.format: ShaderEffectSource.RGBA16F
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width / Theme.stage.lampScale)), Math.max(1, Math.ceil(height / Theme.stage.lampScale)))
    layer.effect: ShaderEffect {
        readonly property size texel: Qt.size(Theme.stage.lampScale / Math.max(1, width), Theme.stage.lampScale / Math.max(1, height))
        fragmentShader: Qt.resolvedUrl("shaders/lavafinish.frag.qsb")
    }
    fragmentShader: Qt.resolvedUrl("shaders/stage.frag.qsb")

    property double _since: 0
    property real _from: 0
    onMovingChanged: {
        if (moving) {
            _from = phase
            _since = Date.now()
        } else if (_since > 0) {
            phase = (_from + 2 * Math.PI * (Date.now() - _since) / Theme.g5.lavaPeriod) % (2 * Math.PI)
            _since = 0
        }
    }
    UniformAnimator {
        objectName: "glassLavaDrift"
        target: lamp
        uniform: "phase"
        from: lamp.phase
        to: lamp.phase + 2 * Math.PI
        duration: Theme.g5.lavaPeriod
        loops: Animation.Infinite
        running: lamp.moving
    }
}
