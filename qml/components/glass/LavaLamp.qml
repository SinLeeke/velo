import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../../theme/trio.js" as Trio

// The light behind the app (shaders/lava.frag): the trio's two blending colours (Theme.light: the
// playing cover's, or the preset's) as big soft lamps that drift, bend and melt into one another
// and fall to the ground. While music plays they breathe with it: the visualizer's bass
// (Theme.v6.bass, already smoothed: quick rise, slow fall) swells and brightens them.
//  - Cost: drawn at 1/Theme.g5.lavaScale of its size (the low resolution is the blur) and scaled
//    up with a dither (shaders/lavafinish.frag); its time is a FrameAnimation;
//    the pulse is one uniform. No Timer, no JS of its own per frame.
//  - Still (paused where it was) without music, without motion, off screen or in the background.
//  - The luminance bends towards a bound (`lum`: a ceiling in dark mode, a floor in light), so the
//    text over it keeps its contrast. `pageRect`, if set, is where page text lies: outside it
//    only glass covers the light, which may then burn up to `openLum`.
ShaderEffect {
    id: lava
    objectName: "glassLava"

    property real lum: Theme.g5.ambientLum
    property real openLum: lum
    property rect pageRect: Qt.rect(0, 0, 0, 0)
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
    readonly property real open: openLum
    readonly property vector4d page: Qt.vector4d(pageRect.x / Math.max(1, width), pageRect.y / Math.max(1, height),
                                                 pageRect.width / Math.max(1, width), pageRect.height / Math.max(1, height))
    // They cross to the next song's with every other colour of the app (Theme).
    property color c0: Theme.light.a
    property color c1: Theme.light.b

    readonly property real gold: Trio.goldness(c0, c1)

    visible: width > 0 && height > 0
    layer.enabled: visible
    layer.smooth: true
    layer.format: ShaderEffectSource.RGBA16F
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width / Theme.g5.lavaScale)),
                               Math.max(1, Math.ceil(height / Theme.g5.lavaScale)))
    layer.effect: ShaderEffect {
        readonly property size texel: Qt.size(Theme.g5.lavaScale / Math.max(1, width), Theme.g5.lavaScale / Math.max(1, height))
        fragmentShader: Qt.resolvedUrl("shaders/lavafinish.frag.qsb")
    }
    fragmentShader: Qt.resolvedUrl("shaders/lava.frag.qsb")

    // Every motion in the shader is a whole number of turns of `phase`: the loop is seamless.
    // Stopped (no animation at rest) when it should be still; it goes on from where it was.
    // Not a UniformAnimator: Qt 6.10 crashed once in one whose shader went away while it ran.
    FrameAnimation {
        objectName: "glassLavaDrift"
        running: lava.moving
        onTriggered: lava.phase = (lava.phase + 2 * Math.PI * frameTime * 1000 / Theme.g5.lavaPeriod) % (2 * Math.PI)
    }
}
