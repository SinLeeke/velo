import QtQuick
import "../../theme"

// Colour behind a page header (playlist, album, Tus me gusta, artist): the cover's own hues, or
// the theme's blend while there is no cover. Static; nothing runs at rest.
Item {
    id: wash
    property url artSource
    property real radius: Theme.radius.lg
    Accessible.ignored: true
    Image {
        id: texels
        visible: false
        asynchronous: true
        smooth: true
        sourceSize: Qt.size(2, 1)
        fillMode: Image.Stretch
        source: wash.visible ? wash.artSource : ""
    }
    ShaderEffect {
        anchors.fill: parent
        property var source: texels
        property real strength: Theme.library.heroWash
        property real art: texels.status === Image.Ready ? 1 : 0
        Behavior on art { enabled: Theme.motion.base > 0; NumberAnimation { duration: Theme.motion.base } }
        property real radius: wash.radius
        property real hold: 0.30
        property real sides: 0
        property size size: Qt.size(width, height)
        property color colorA: Theme.blendA
        property color colorB: Theme.blendB
        fragmentShader: Qt.resolvedUrl("shaders/herowash.frag.qsb")
    }
}
