import QtQuick
import Velo.Backend as Backend
import "../../theme"

// G5a-4: the lava lamp (shaders/lava.frag). Big blurred blobs in up to four tones of the playing
// cover (around the accent without music) drift and melt into one another; the colours crossfade
// on a song change. While music plays they breathe with it: the visualizer's bass (Theme.v6.bass,
// already smoothed: quick rise, slow fall) swells and lifts the blobs and pushes them a little.
//  - Cost: drawn at 1/Theme.g5.lavaScale of its size and scaled up (the low resolution is the
//    blur); its time is a UniformAnimator (render thread); the pulse is one uniform. No Timer, no
//    JS of its own per frame.
//  - Still (paused where it was) without music, without motion, off screen or in the background.
//  - Every pixel is held to a luminance bound (`lum`: a ceiling in dark mode, a floor in light),
//    so the text over it keeps its contrast.
ShaderEffect {
    id: lava
    objectName: "glassLava"

    property real lum: Theme.g5.ambientLum
    property real amount: Theme.g5.lavaAmount
    property real react: Theme.g5.lavaReact          // how much the bass moves it
    property color ground: Theme.bg
    property bool allowMotion: true                  // e.g. NowPlaying's «mover el fondo»

    readonly property bool moving: visible && Backend.Player.isPlaying && allowMotion
        && Theme.motion.scale > 0 && Theme.windowVisible && Theme.windowFocused
    // Not gated on playing: the bass itself falls back slowly when the music stops.
    readonly property real pulse: Theme.motion.scale > 0 && allowMotion ? Theme.v6.bass * react : 0
    property real phase: 0
    readonly property real aspect: width / Math.max(1, height)
    readonly property real dark: Theme.dark ? 1 : 0
    // Up to four tones of the cover (heaviest first), each held to the bound.
    readonly property var tones: {
        const src = []
        if (Backend.Player.hasSession && Backend.Settings.coverBlur)
            for (const c of Theme.cover.colors.slice(0, 4))
                src.push(Qt.color(c))
        if (src.length === 0)
            for (const dh of Theme.g5.lavaAccentHues)
                src.push(Qt.hsla(((Theme.accent.hslHue + dh) % 1 + 1) % 1, Theme.accent.hslSaturation, 0.5, 1))
        while (src.length < 4)
            src.push(src[src.length % Math.max(1, src.length)])
        const hueOf = c => c.hslHue >= 0 ? c.hslHue : Theme.accent.hslHue
        return src.map(c => Theme.g5.toneAt(hueOf(c), c.hslSaturation, lava.lum))
    }
    property color c0: tones[0]
    property color c1: tones[1]
    property color c2: tones[2]
    property color c3: tones[3]
    readonly property bool blends: visible && Theme.motion.scale > 0
    Behavior on c0 { enabled: lava.blends; ColorAnimation { duration: Theme.g5.lavaBlend; easing.type: Easing.InOutSine } }
    Behavior on c1 { enabled: lava.blends; ColorAnimation { duration: Theme.g5.lavaBlend; easing.type: Easing.InOutSine } }
    Behavior on c2 { enabled: lava.blends; ColorAnimation { duration: Theme.g5.lavaBlend; easing.type: Easing.InOutSine } }
    Behavior on c3 { enabled: lava.blends; ColorAnimation { duration: Theme.g5.lavaBlend; easing.type: Easing.InOutSine } }

    visible: width > 0 && height > 0
    layer.enabled: visible
    layer.smooth: true
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width / Theme.g5.lavaScale)),
                               Math.max(1, Math.ceil(height / Theme.g5.lavaScale)))
    fragmentShader: Qt.resolvedUrl("shaders/lava.frag.qsb")

    // Every motion in the shader is a whole number of turns of `phase`: the loop is seamless.
    // Stopped (no animation at rest) when it should be still; the phase it reached is kept from
    // the clock at start and stop (two events, nothing per frame), so it resumes where it was.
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
        id: drift
        objectName: "glassLavaDrift"
        target: lava
        uniform: "phase"
        from: lava.phase
        to: lava.phase + 2 * Math.PI
        duration: Theme.g5.lavaPeriod
        loops: Animation.Infinite
        running: lava.moving
    }
}
