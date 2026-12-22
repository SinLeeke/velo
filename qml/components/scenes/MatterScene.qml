import QtQuick

// «Materia»: the cover sheds shards of cut glass that orbit it through the dark room, each with its
// own piece of the picture (shaders/matter.vert places them, matter.frag is the glass). A beat
// throws those nearest to where it struck; the voice sways the orbit; the treble lights their edges.
GlassWorld {
    id: scene
    objectName: "matterScene"

    readonly property int seaScale: 3
    readonly property int shards: 110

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
