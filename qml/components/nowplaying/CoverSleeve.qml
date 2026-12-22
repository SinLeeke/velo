import QtQuick

// The sleeve while the album is alive: the cover without the shards that are in the air
// (shaders/sleeve.frag). At rest it is the cover, whole.
ShaderEffect {
    required property CoverMatter matter
    property Item art

    readonly property real artHalf: matter.artHalf
    readonly property real corner: matter.corner
    readonly property real grid: matter.grid
    readonly property real sheet: 0
    readonly property real count: 0
    readonly property real flow: matter.flow
    readonly property real wake: matter.give
    readonly property real dark: matter.dark
    readonly property real turn: matter.turn
    readonly property real reach: matter.reach
    readonly property real below: matter.below
    readonly property real unit: matter.unit
    readonly property vector2d aim: Qt.vector2d(0, 0)
    readonly property vector4d tones: matter.tones
    readonly property vector4d pulse: matter.pulse
    readonly property vector4d waves: matter.waves
    readonly property vector4d spots: matter.spots
    readonly property color colorA: matter.colorA
    readonly property color colorB: matter.colorB
    readonly property color pop: matter.pop

    fragmentShader: Qt.resolvedUrl("shaders/sleeve.frag.qsb")
    Accessible.ignored: true
}
