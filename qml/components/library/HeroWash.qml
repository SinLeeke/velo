import QtQuick
import "../../theme"

// The song's light behind a page header (playlist, album, Tus me gusta, artist). It takes the two
// colours that rule the whole app (Theme.light), never the header's own cover: one song, one light.
// It fades out at every side, so it is a glow and not a box. Static; nothing runs at rest.
Item {
    id: wash
    property real radius: Theme.radius.lg
    Accessible.ignored: true
    ShaderEffect {
        anchors.fill: parent
        property real strength: Theme.library.heroWash
        property real radius: wash.radius
        property real hold: 0.12
        property real sides: 0.22
        property size size: Qt.size(width, height)
        property color colorA: Theme.light.a
        property color colorB: Theme.light.b
        fragmentShader: Qt.resolvedUrl("shaders/herowash.frag.qsb")
    }
}
