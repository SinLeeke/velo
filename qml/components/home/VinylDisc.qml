import QtQuick
import "../../theme"
import "vinyl.js" as Vinyl

// A record (glass/shaders/disc.frag): the item is the disc itself; its light, its edge and its
// reflection are drawn outside its bounds. It holds no clock: the host turns it (`spin`).
Item {
    id: disc
    property url cover
    property bool heart: false
    property string words: ""                      // which list: gives the pressing
    property color toneA: Theme.light.a
    property color toneB: Theme.light.b
    property real spin: 0
    property real speed: 1
    property real pulse: 0
    property real halo: 0
    property real mirror: 0
    property real floorAt: height                  // the floor, from the top of the disc
    property real turnLight: 0
    property real groove: 0.8
    property real needle: 0
    property real trail: 0
    property real decode: Theme.px(96)
    readonly property int labelPx: Math.max(1, Math.ceil(decode * Math.max(1, Screen.devicePixelRatio)))
    readonly property real around: Math.round(width * 0.18)
    readonly property real under: mirror > 0 ? Math.round(width * 0.46) : around
    // The colours of a cover that has just been read come in; they never jump.
    Behavior on toneA { enabled: disc.visible && Theme.motion.scale > 0; ColorAnimation { duration: Math.max(1, Theme.motion.base) } }
    Behavior on toneB { enabled: disc.visible && Theme.motion.scale > 0; ColorAnimation { duration: Math.max(1, Theme.motion.base) } }
    Image {
        id: label
        visible: false
        source: disc.heart ? "" : disc.cover
        sourceSize: Qt.size(disc.labelPx, disc.labelPx)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
    }
    ShaderEffect {
        x: -disc.around
        y: -disc.around
        width: disc.width + 2 * disc.around
        height: disc.height + disc.around + disc.under
        property var source: label
        property real spin: disc.spin
        property real speed: disc.speed
        property real pulse: disc.pulse
        property real hasArt: label.status === Image.Ready ? 1 : 0
        property real style: Vinyl.style(disc.words)
        property real seed: Vinyl.seed(disc.words)
        property real halo: disc.halo
        property real mirror: disc.mirror
        property real floorY: disc.around + disc.floorAt
        property real turnLight: disc.turnLight
        property real groove: disc.groove
        property real needle: disc.needle
        property real trail: disc.trail
        property real heart: disc.heart ? 1 : 0
        property real dark: Theme.dark ? 1 : 0
        property real rad: disc.width / 2 - 1
        property size itemSize: Qt.size(width, height)
        property point mid: Qt.point(disc.around + disc.width / 2, disc.around + disc.height / 2)
        property color toneA: disc.toneA
        property color toneB: disc.toneB
        property color pop: Theme.accentFill
        fragmentShader: Qt.resolvedUrl("../glass/shaders/disc.frag.qsb")
    }
}
