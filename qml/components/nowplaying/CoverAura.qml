import QtQuick
import "../../theme"

// The album's own reactive: the shards of the cover that are in the air. The vertex shader places
// them (shaders/matter.vert); `sheet` picks those behind the sleeve (0), in front of it (1) or the
// fine dust around it (2). With the music stopped nothing is in the air and nothing is drawn.
ShaderEffect {
    id: aura
    objectName: "npCoverAura"

    required property CoverMatter matter
    property real sheet: 0
    readonly property Item art: matter.art
    readonly property Item artBefore: matter.artBefore ? matter.artBefore : matter.art

    readonly property real artHalf: matter.artHalf
    readonly property real corner: matter.corner
    readonly property real grid: matter.grid
    readonly property real count: sheet < 2 ? grid * grid : Theme.aura.dust
    readonly property real flow: matter.flow
    readonly property real wake: matter.give
    readonly property real dark: matter.dark
    readonly property real turn: matter.turn
    readonly property real reach: matter.reach
    readonly property real below: matter.below
    readonly property real unit: matter.unit
    property vector2d aim: Qt.vector2d(0, 0)
    readonly property vector4d tones: matter.tones
    readonly property vector4d pulse: matter.pulse
    readonly property vector4d waves: matter.waves
    readonly property vector4d spots: matter.spots
    readonly property color colorA: matter.colorA
    readonly property color colorB: matter.colorB
    readonly property color pop: matter.pop

    // The item is only an anchor: its size never changes, so the mesh is built once per grid.
    anchors.centerIn: parent
    width: 2
    height: 2
    visible: wake > 0
    mesh: GridMesh { resolution: Qt.size(1, 2 * aura.count - 1) }
    cullMode: ShaderEffect.BackFaceCulling
    vertexShader: Qt.resolvedUrl("shaders/matter.vert.qsb")
    fragmentShader: Qt.resolvedUrl("shaders/matter.frag.qsb")
    Accessible.ignored: true
}
