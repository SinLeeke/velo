import QtQuick
import QtQuick.Effects
import "../../theme"

// A pane of Liquid Glass that floats over the page (the island, the dock, the drawer): it bends and
// frosts the light of the room (GlassBackdrop.sharedSource, live and cheap) and the page itself
// (`page`, captured only over `region`, at half size).
//  - The capture is live only while something under it moves: stir(ms) keeps it awake that long
//    (the host calls it on scroll and page changes); `busy` holds it. At rest nothing is captured.
//  - `region` is a fixed rectangle in the page's coordinates that contains every size the pane takes,
//    so growing and shrinking never captures again.
//  - Without Glass, in Modo rendimiento or in high contrast: a plain solid pane with an edge.
Item {
    id: pane
    property Item backdrop: null            // GlassBackdrop
    property Item page: null                // what scrolls under it (never an ancestor of the pane)
    property rect region: Qt.rect(0, 0, 0, 0)
    property point at: Qt.point(x, y)       // the pane's place in the page's coordinates
    property real radius: Theme.stage.islandRadius
    property bool busy: false
    property real strength: 1
    property real tint: Theme.stage.tint
    property real glint: 0
    property point glintAt: Qt.point(width / 2, 0)
    property bool shadowed: true
    readonly property bool clear: Theme.g3.glass && backdrop !== null && backdrop.sharedSource !== null
    readonly property bool seesPage: clear && page !== null && region.width > 0 && region.height > 0

    function stir(ms) {
        if (!seesPage) return
        quiet.interval = Math.max(quiet.running ? quiet.interval : 0, ms)
        quiet.restart()
    }
    Timer { id: quiet; interval: 0; onTriggered: { interval = 0; shot.scheduleUpdate() } }
    onRegionChanged: stir(200)
    onSeesPageChanged: stir(1200)

    RectangularShadow {
        anchors.fill: parent
        visible: pane.shadowed && Theme.relief.drawn
        radius: pane.radius
        offset.y: Theme.px(14)
        blur: Theme.px(44)
        spread: -Theme.px(8)
        color: Theme.stage.shadow
    }
    ShaderEffectSource {
        id: shot
        visible: false
        width: pane.region.width
        height: pane.region.height
        sourceItem: pane.seesPage ? pane.page : null
        sourceRect: pane.region
        textureSize: Qt.size(Math.max(1, Math.round(pane.region.width * Theme.stage.captureScale)), Math.max(1, Math.round(pane.region.height * Theme.stage.captureScale)))
        mipmap: true
        smooth: true
        live: pane.seesPage && pane.visible && (pane.busy || quiet.running)
    }
    ShaderEffect {
        anchors.fill: parent
        visible: pane.clear && width > 0 && height > 0
        property var room: pane.backdrop ? pane.backdrop.sharedSource : null
        property var page: shot
        property size itemSize: Qt.size(width, height)
        property real radius: pane.radius
        property real band: Theme.stage.bevel
        property real bend: Theme.stage.bend
        property real blur: Theme.stage.frost
        property real lod: 2.2
        property real dark: Theme.dark ? 1 : 0
        property real cap: Theme.stage.cap
        property color tint: Theme.glass.baseTint
        property real tintAlpha: pane.tint
        property real strength: pane.strength
        property real hasPage: pane.seesPage ? 1 : 0
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        property vector4d glint: Qt.vector4d(pane.glintAt.x, pane.glintAt.y, pane.glint, Theme.px(180))
        readonly property real rw: pane.backdrop ? Math.max(1, pane.backdrop.width) : 1
        readonly property real rh: pane.backdrop ? Math.max(1, pane.backdrop.height) : 1
        property vector4d inRoom: Qt.vector4d(pane.at.x / rw, pane.at.y / rh, width / rw, height / rh)
        property vector4d inPage: Qt.vector4d((pane.at.x - pane.region.x) / Math.max(1, pane.region.width), (pane.at.y - pane.region.y) / Math.max(1, pane.region.height),
                                              width / Math.max(1, pane.region.width), height / Math.max(1, pane.region.height))
        fragmentShader: Qt.resolvedUrl("shaders/liquid.frag.qsb")
    }
    Rectangle {
        anchors.fill: parent
        visible: !pane.clear
        radius: pane.radius
        color: Theme.glass.enabled ? Theme.glass.solidFill : Theme.surface2
        border.width: Theme.relief.drawn ? 0 : Theme.stroke.hairline
        border.color: Theme.controlBorder
    }
    ShaderEffect {   // the same lit edge, in satin
        anchors.fill: parent
        visible: !pane.clear && Theme.relief.drawn && width > 2 && height > 2
        property size itemSize: Qt.size(width, height)
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        property real radius: pane.radius
        property real glass: 0
        property real dark: Theme.dark ? 1 : 0
        property real strength: 0.8
        fragmentShader: Qt.resolvedUrl("shaders/sheet.frag.qsb")
    }
}
