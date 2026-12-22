import QtQuick

// One full-size effect of a GlassWorld: every uniform of shaders/glass.glsl.
ShaderEffect {
    required property GlassWorld scene
    property real stage: 0
    property real shards: 0
    readonly property real unit: Screen.devicePixelRatio
    readonly property real corner: scene.coverCorner
    readonly property real roam: scene.roam
    readonly property real flow: scene.flow
    readonly property real wake: scene.wake
    readonly property real dark: scene.dark
    readonly property real turn: scene.turn
    readonly property real hasArt: scene.printed ? 1 : 0
    readonly property real quietLum: scene.quietLum
    readonly property vector2d area: Qt.vector2d(scene.width, scene.height)
    readonly property vector4d cover: Qt.vector4d(scene.coverRect.x, scene.coverRect.y, scene.coverRect.width, scene.coverRect.height)
    readonly property vector4d music: scene.music
    readonly property vector4d beat: scene.beat
    readonly property vector4d waves: scene.waves
    readonly property vector4d spots: scene.spots
    readonly property vector4d quietA: scene.quietA
    readonly property vector4d quietB: scene.quietB
    readonly property vector4d quietC: scene.quietC
    readonly property vector4d quietD: scene.quietD
    readonly property color ground: scene.inkGround
    readonly property color colorA: scene.inkA
    readonly property color colorB: scene.inkB
    readonly property color pop: scene.inkPop
    readonly property Item artNow: scene.now
    readonly property Item artBefore: scene.before
    anchors.fill: parent
    Accessible.ignored: true
}
