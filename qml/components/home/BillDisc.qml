import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../../theme/trio.js" as Trio
import "../glass"

// A song's record behind its sleeve, in the cover's own two lights (glass/shaders/disc.frag). It turns
// only while that song sounds, from where it stopped.
Item {
    id: record
    property url source
    property real decode: 128
    property bool sounding: false
    property bool effectsAllowed: true
    property bool seen: true
    readonly property var lights: {
        const p = sampler.palette
        if (!p) return { a: Theme.light.a, b: Theme.light.b }
        const w = Trio.world(Trio.pick(p, Theme.light.pop), true)
        return { a: w.lightA, b: w.lightB }
    }
    CoverSampler { id: sampler; source: record.source }
    Image {
        id: label
        visible: false
        source: record.source
        sourceSize: Qt.size(Math.ceil(record.decode * Math.max(1, Screen.devicePixelRatio)), Math.ceil(record.decode * Math.max(1, Screen.devicePixelRatio)))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
    }
    ShaderEffect {
        id: disc
        anchors.fill: parent
        property var source: label
        property real spin: 0
        property real pulse: record.sounding && record.seen && Theme.v6.live ? Theme.v6.bass : 0
        property real hasArt: label.status === Image.Ready ? 1 : 0
        property real side: Math.max(1, width) * Math.max(1, Screen.devicePixelRatio)
        property color lightA: record.lights.a
        property color lightB: record.lights.b
        fragmentShader: Qt.resolvedUrl("../glass/shaders/disc.frag.qsb")
        FrameAnimation {
            running: record.sounding && record.visible && record.seen && record.effectsAllowed && Theme.v6.live && Backend.Player.isPlaying
            onTriggered: disc.spin = (disc.spin + 2 * Math.PI * frameTime * 1000 / Theme.stage.recordTurn) % (2 * Math.PI)
        }
    }
}
