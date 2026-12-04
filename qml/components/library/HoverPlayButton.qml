import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../glass"

// G3 (C): the round accent play disc that comes in over a row's or card's art while it is
// pointed at or keyboard-focused (`shown`): a short slide + fade and a spring scale
// (Theme.g3.playFrom → 1). If that context already plays it offers pause instead. Not a Tab
// stop: Enter still opens the row and the context menu holds the rest. Plays with the existing
// Library.playContext; a host with its own way to play sets `selfPlays: false` and answers
// `playRequested` (MediaCard: song flight, tracks open as links).
// Motion off (Reducir movimiento, Modo rendimiento, hidden window): it just appears.
LibraryPlayButton {
    id: disc
    glassLensEnabled: false
    property bool overlayLensEnabled: true
    objectName: "hoverPlay"
    property string uri: ""
    property string name: ""
    property bool shown: false
    property bool selfPlays: true
    // G5a-2: with Glass the disc's rim is a Liquid Glass lens. Over a cover, give the cover and
    // where it lies in the disc's coordinates: the rim bends the cover itself (playground pull).
    property url lensImage: ""
    property rect lensImageRect: Qt.rect(0, 0, width, height)
    signal playRequested()
    readonly property bool here: uri !== "" && Backend.Player.contextUri === uri
    readonly property bool pauses: here && Backend.Player.isPlaying
    readonly property bool canStart: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
    readonly property bool moves: Theme.motion.scale > 0
    focusPolicy: Qt.NoFocus
    text: pauses ? qsTr("Pausar") : qsTr("Reproducir %1").arg(name)
    iconSource: pauses ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
    readonly property bool hasAction: uri !== "" || !selfPlays
    enabled: shown && hasAction && canStart
    visible: hasAction && opacity > 0
    opacity: shown ? (canStart ? 1 : Theme.library.disabledOpacity) : 0
    Behavior on opacity {
        enabled: disc.moves
        OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    }
    property real pop: shown ? 1 : Theme.g3.playFrom
    Behavior on pop {
        enabled: disc.moves
        SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
    }
    transform: [
        Translate {
            y: disc.shown ? 0 : Theme.g3.playShift
            Behavior on y {
                enabled: disc.moves
                NumberAnimation { duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        },
        Scale { origin.x: disc.width / 2; origin.y: disc.height / 2; xScale: disc.pop; yScale: disc.pop }
    ]
    GlassSheen {
        parent: disc.background
        anchors.fill: parent
        visible: Theme.g3.glass && !disc.overlayLensEnabled
        radius: height / 2
        rest: "glint"
        hot: disc.hovered && disc.enabled
        down: disc.down
    }
    GlassLens {
        id: overlayLens
        parent: disc.background
        visible: disc.overlayLensEnabled
        anchors.fill: parent
        radius: height / 2
        rest: true
        image: disc.lensImage
        imageRect: disc.lensImageRect
        clearMiddle: true
        hot: disc.hovered && disc.enabled
        down: disc.down
        pressAt: Qt.point(disc.pressX, disc.pressY)
    }
    scale: overlayLens.moves ? overlayLens.hostScale : pressFactor
    onClicked: {
        if (pauses || here) Backend.Player.playPause()
        else if (selfPlays) Backend.Library.playContext(uri)
        else playRequested()
    }
}
