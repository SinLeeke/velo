import QtQuick

// «Cristal»: the sound leaves the cover as liquid glass. A few big masses grow out of its rim,
// stretch, part and melt back in front of a sea of light with the cover's colours, which they bend
// (shaders/glass_body.frag). The bass swells them like jelly, the voice stretches them and carries
// them round, the treble runs along their edges in the colour that stands out.
GlassWorld {
    id: scene
    objectName: "glassScene"

    readonly property int seaScale: 3            // the light behind is drawn this much smaller

    GlassPass {
        id: seaPass
        scene: scene
        vertexShader: Qt.resolvedUrl("shaders/glass.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/glass_sea.frag.qsb")
    }
    // A source of its own, not `layer`: on a hidden item the layer sometimes stayed black.
    ShaderEffectSource {
        id: seaPrint
        visible: false
        sourceItem: seaPass
        hideSource: true
        smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.ceil(scene.width / scene.seaScale)), Math.max(1, Math.ceil(scene.height / scene.seaScale)))
    }
    GlassPass {
        scene: scene
        readonly property Item sea: seaPrint
        vertexShader: Qt.resolvedUrl("shaders/glass.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/glass_body.frag.qsb")
    }
}
