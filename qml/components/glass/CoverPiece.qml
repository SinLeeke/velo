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
    property real decode: Theme.px(300)
    readonly property int status: picture.status
    readonly property bool ready: drawn || picture.status === Image.Error || heart || source.toString() === ""

    // A picture asked for again at another size stays on show until the new one is here.
    property bool held: false
    readonly property bool drawn: picture.status === Image.Ready || (held && picture.status === Image.Loading)
    onSourceChanged: held = false
    Image {
        id: picture
        retainWhileLoading: true
        onStatusChanged: if (status === Image.Ready) piece.held = true; else if (status !== Image.Loading) piece.held = false
        visible: false
        source: piece.heart ? "" : piece.source
        sourceSize: Qt.size(piece.decode * Screen.devicePixelRatio, piece.decode * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
    }
    ShaderEffect {
        readonly property real side: Math.round(piece.width * 0.34)
        readonly property real foot: Math.round(piece.width * (piece.mirror > 0 ? 0.50 : 0.30) + 2 * piece.lift)
        x: -side; y: -side
        width: piece.width + 2 * side
        height: piece.height + side + foot
        visible: piece.width > 0
        property var source: picture
        property size itemSize: Qt.size(width, height)
        property vector4d art: Qt.vector4d(side, side, piece.width, piece.height)
        property real radius: piece.portrait ? piece.width / 2 : piece.cornerRadius
        property real shade: piece.shade
        property real mirror: piece.mirror
        property real glow: piece.glow
        property real gloss: piece.gloss
        property point glossAt: piece.glossAt
        property real hasArt: piece.drawn && !piece.heart ? 1 : 0
        property real dark: Theme.dark ? 1 : 0
        property real lift: piece.lift
        property color colorA: piece.heart ? Theme.blendA : Theme.surface3
        property color colorB: piece.heart ? Theme.blendB : Theme.surface2
        property color light: Theme.light.a
        fragmentShader: Qt.resolvedUrl("shaders/record.frag.qsb")
    }
    IconImage {
        anchors.centerIn: parent
        visible: piece.heart || !piece.drawn
        source: piece.heart ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : piece.fallback
        sourceSize: Qt.size(Math.round(piece.width * 0.36), Math.round(piece.width * 0.36))
        color: piece.heart ? Theme.blendInk : Theme.textSecondary
        opacity: 1 - 0.6 * piece.shade
    }
}
