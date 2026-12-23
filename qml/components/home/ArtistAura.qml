import QtQuick
import "../../theme"

// The liquid an artist stands in (glass/shaders/aura.frag): the item is the portrait's own box.
Item {
    id: aura
    property real open: 0
    property real phase: 0.8
    property real pulse: 0
    property color toneA: Theme.light.a
    property color toneB: Theme.light.b
    readonly property real around: Math.round(width * Theme.vinyl.auraRoom)
    ShaderEffect {
        visible: aura.open > 0.004
        x: -aura.around
        y: -aura.around
        width: aura.width + 2 * aura.around
        height: aura.height + aura.around + Math.round(aura.width * 0.46)
        property real phase: aura.phase
        property real open: aura.open
        property real pulse: aura.pulse
        property real dark: Theme.dark ? 1 : 0
        property real rad: aura.width / 2
        property real floorY: aura.around + aura.height
        property real mirror: 0.38
        property size itemSize: Qt.size(width, height)
        property point mid: Qt.point(aura.around + aura.width / 2, aura.around + aura.height / 2)
        property color toneA: aura.toneA
        property color toneB: aura.toneB
        fragmentShader: Qt.resolvedUrl("../glass/shaders/aura.frag.qsb")
    }
}
