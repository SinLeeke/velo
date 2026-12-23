import QtQuick

// One full-size effect of «Cristal»: every uniform of shaders/bubble.glsl.
GlassPass {
    readonly property matrix4x4 atA: scene.atA
    readonly property matrix4x4 atB: scene.atB
    readonly property matrix4x4 atC: scene.atC
    readonly property matrix4x4 atD: scene.atD
    readonly property matrix4x4 asA: scene.asA
    readonly property matrix4x4 asB: scene.asB
    readonly property matrix4x4 asC: scene.asC
    readonly property matrix4x4 asD: scene.asD
    readonly property vector4d hand: scene.hand
    readonly property vector4d ring: scene.ring
    readonly property real plain: scene.plain
    vertexShader: Qt.resolvedUrl("shaders/glass.vert.qsb")
}
