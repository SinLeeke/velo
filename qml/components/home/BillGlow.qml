import QtQuick
import "../../theme"

// The light of one cover, or of two while one takes over from the other, on the wall and the floor
// behind a piece (shaders/glow.frag). It owns a tiny copy of each picture; at rest it does not repaint.
Item {
    id: glow
    property url source
    property url other
    property real turn: 0
    property real pulse: 0
    property real level: 1
    property real floorAt: 0.8
    property point center: Qt.point(0.5, 0.4)
    property size reach: Qt.size(300, 200)
    component Small: Image {
        visible: false
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
        readonly property real lod: Math.max(0, Math.log2(Math.max(8, implicitWidth) / 8))
    }
    Small { id: one; source: glow.source }
    Small { id: two; source: glow.other }
    ShaderEffect {
        anchors.fill: parent
        property var source: one
        property var other: two
        property real turn: glow.turn
        property real hasA: one.status === Image.Ready ? 1 : 0
        property real hasB: two.status === Image.Ready ? 1 : 0
        property real lodA: one.lod
        property real lodB: two.lod
        property real dark: Theme.dark ? 1 : 0
        property real pulse: glow.pulse
        property real floorAt: glow.floorAt
        property real level: glow.level * (Theme.highContrast ? 0.4 : 1)
        property size itemSize: Qt.size(width, height)
        property point center: glow.center
        property size reach: glow.reach
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        fragmentShader: Qt.resolvedUrl("shaders/glow.frag.qsb")
    }
}
