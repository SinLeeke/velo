import QtQuick
import QtQuick.Controls.impl
import "../../theme"

// A cover as an object on the stage (shaders/record.frag): its shadow, the song's light leaking from
// behind, its reflection in the floor and the light that slides over it. The item is the cover
// itself; what surrounds it is drawn outside its bounds. One quad, still at rest.
Item {
    id: piece
    property url source
    property url fallback: Qt.resolvedUrl("../../icons/library_music.svg")
    property bool heart: false               // «Tus me gusta»: the song's two colours and a heart
    property bool portrait: false
    property real cornerRadius: Math.max(Theme.px(8), width * 0.055)
    property real shade: 0
    property real mirror: 0.34
    property real glow: 0.5
    property real gloss: 0
    property point glossAt: Qt.point(0.5, 0.2)
    property real lift: 0
    property real edge: 0                    // px of its side that is seen (< 0: at the left)
    property real sweep: 2                   // where the band of light that runs over it is (0-1; outside = none)
    property bool bareHeart: false           // the host draws the heart itself
    property real decode: Theme.px(300)
    readonly property url wantedSource: piece.heart ? "" : piece.source
    readonly property int decodePx: Math.max(1, Math.ceil((piece.decode > 0 ? piece.decode : Theme.px(64)) * Math.max(1, Screen.devicePixelRatio)))
    // Double-buffered hidden images keep the previous texture visible while a larger decode or new
    // URL loads asynchronously, avoiding any fallback flicker and releasing the old texture on swap.
    property Item shown: imgA
    property Item pending: null
    property bool _ready: false
    readonly property int status: shown.status
    readonly property bool ready: shown.status === Image.Ready || (pending === null && shown.status === Image.Error) || heart || source.toString() === ""
    readonly property size activeSourceSize: shown.sourceSize
    readonly property size requestedSourceSize: Qt.size(decodePx, decodePx)

    function standby() { return shown === imgA ? imgB : imgA }
    function commitPending() {
        if (!pending) return
        if (pending.status === Image.Ready) {
            const old = shown
            shown = pending
            pending = null
            old.source = ""
        } else if (pending.status === Image.Error) {
            const failed = pending
            pending = null
            if (String(failed.source) !== String(shown.source)) shown.source = ""
            failed.source = ""
        }
    }
    function syncImage() {
        const want = String(wantedSource)
        if (want === "") {
            pending = null
            imgA.source = ""
            imgB.source = ""
            return
        }
        if (String(shown.source) === want && shown.sourceSize.width === decodePx && shown.sourceSize.height === decodePx) {
            if (pending) {
                const drop = pending
                pending = null
                drop.source = ""
            }
            return
        }
        if (shown.status !== Image.Ready) {
            if (pending) {
                const drop = pending
                pending = null
                drop.source = ""
            }
            shown.source = ""
            shown.sourceSize = Qt.size(decodePx, decodePx)
            shown.source = wantedSource
            return
        }
        const next = standby()
        pending = null
        next.source = ""
        next.sourceSize = Qt.size(decodePx, decodePx)
        pending = next
        next.source = wantedSource
        commitPending()
    }
    onWantedSourceChanged: if (_ready) syncImage()
    onDecodePxChanged: if (_ready) syncImage()
    Component.onCompleted: { _ready = true; syncImage() }

    Image {
        id: imgA
        objectName: "coverImageA"
        visible: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
        onStatusChanged: piece.commitPending()
    }
    Image {
        id: imgB
        objectName: "coverImageB"
        visible: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
        onStatusChanged: piece.commitPending()
    }
    ShaderEffect {
        readonly property real side: Math.round(piece.width * 0.34)
        readonly property real foot: Math.round(piece.width * (piece.mirror > 0 ? 0.50 : 0.30) + 2 * piece.lift)
        x: -side; y: -side
        width: piece.width + 2 * side
        height: piece.height + side + foot
        visible: piece.width > 0
        property var source: piece.shown
        property size itemSize: Qt.size(width, height)
        property vector4d art: Qt.vector4d(side, side, piece.width, piece.height)
        property real radius: piece.portrait ? piece.width / 2 : piece.cornerRadius
        property real shade: piece.shade
        property real mirror: piece.mirror
        property real glow: piece.glow
        property real gloss: piece.gloss
        property point glossAt: piece.glossAt
        property real hasArt: piece.shown.status === Image.Ready && !piece.heart ? 1 : 0
        property real dark: Theme.dark ? 1 : 0
        property real lift: piece.lift
        property real edge: piece.edge
        property real sweep: piece.sweep
        property color colorA: piece.heart ? Theme.blendA : Theme.surface3
        property color colorB: piece.heart ? Theme.blendB : Theme.surface2
        property color light: Theme.light.a
        fragmentShader: Qt.resolvedUrl("shaders/record.frag.qsb")
    }
    IconImage {
        anchors.centerIn: parent
        visible: piece.heart ? !piece.bareHeart : piece.shown.status !== Image.Ready
        source: piece.heart ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : piece.fallback
        sourceSize: Qt.size(Math.round(piece.width * 0.36), Math.round(piece.width * 0.36))
        color: piece.heart ? Theme.blendInk : Theme.textSecondary
        opacity: 1 - 0.6 * piece.shade
    }
}
