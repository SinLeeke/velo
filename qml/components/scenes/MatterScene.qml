import QtQuick

// «Materia»: the cover crystallises. A crown of long quartz grows from under its rim, each crystal
// with a piece of the picture inside, lit by what escapes from behind (shaders/matter.vert places
// them, matter.frag is the quartz); more of it closes the room like a geode. A beat shoots out those it strikes and runs along them in the
// colour that stands out; the long ones hear the bass, the middle ones the voice, the small the treble.
GlassWorld {
    id: scene
    objectName: "matterScene"

    readonly property int shards: 102

    GlassPass {
        id: light
        scene: scene
        readonly property Item sea: scene.now    // not read at this stage
        vertexShader: Qt.resolvedUrl("shaders/matter_room.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter_room.frag.qsb")
    }
    ShaderEffectSource {
        id: lightPrint
        visible: false
        sourceItem: light
        hideSource: true
        smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.ceil(scene.width / scene.seaScale)), Math.max(1, Math.ceil(scene.height / scene.seaScale)))
    }
    GlassPass {
        scene: scene
        stage: 1
        readonly property Item sea: lightPrint
        vertexShader: Qt.resolvedUrl("shaders/matter_room.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter_room.frag.qsb")
    }
    GlassPass {
        scene: scene
        shards: scene.shards
        readonly property Item sea: lightPrint
        mesh: GridMesh { resolution: Qt.size(1, 4 * scene.shards - 1) }
        vertexShader: Qt.resolvedUrl("shaders/matter.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter.frag.qsb")
    }
}
