import QtQuick
import "../../theme"

// G5a: Liquid Glass lens. A rounded pane of glass laid over a control: under the pointer it
// swells (width and height on two springs that wobble out of phase, like a drop), bends what lies
// beneath most at its rim, magnifies the middle a little, splits the colours slightly and lights
// its rim; pressed, it bends more and lights up around the press. One shader
// (shaders/glasslens.frag.qsb, scripts/build_shaders.ps1); optics and springs after liquid-glass (MIT).
//
//   Button (clear glass: the middle stays clear, the control draws itself; only the rim bends):
//     GlassLens { id: lens; anchors.fill: parent; radius: parent.radius
//                 hot: control.hovered; down: control.down; pressAt: Qt.point(control.pressX, control.pressY) }
//     scale: lens.allowed ? lens.hostScale : <the control's own press>   // optional: press grows it
//   Cover (cards, rows, avatars): the whole lens shows the picture, bent; the glass keeps its bounds.
//     GlassLens { anchors.fill: art; radius: art.cornerRadius; image: artSource; swell: false; hot: …; down: … }
//
// Cost: nothing at rest. The lens exists only while pointed at, pressed or settling (a Loader);
// it redraws only while a spring moves. Clear glass takes ONE snapshot of what lies beneath when it
// wakes (live and recursive rendering never run every frame). Off, and the control looks as it
// always did, without Glass, in high contrast, Modo rendimiento, Reducir movimiento or with the
// window in the background (Theme.g5.lens).
Item {
    id: lens
    objectName: "glassLens"

    property bool hot: false                 // pointed at
    property bool down: false                // pressed
    property real radius: Math.min(width, height) / 2
    property url image: ""                   // a picture laid exactly over the lens; empty = clear glass
    property size imageSize: Qt.size(_decode(width), _decode(height))   // = LibraryArtwork's, so it comes from the cache
    property bool swell: true                // false: the glass keeps its bounds (cards, covers)
    property point pressAt: Qt.point(width / 2, height / 2)   // where the press light starts (lens coordinates)
    property real refraction: Theme.g5.refraction             // rim pull at full strength, x the short side

    readonly property bool allowed: Theme.g5.lens && visible && width > 0 && height > 0
    // Bind the control's scale to this (hover 1.04, press 1.08, capped at Theme.g5.maxGrow per side).
    property real hostScale: !allowed ? 1
        : Math.min(down ? Theme.g5.pressScale : hot ? Theme.g5.hoverScale : 1,
                   1 + 2 * Theme.g5.maxGrow / Math.max(1, width, height))
    readonly property bool awake: loader.active
    readonly property Item effect: loader.item ? loader.item.effect : null

    property real _hx: allowed && (hot || down) ? 1 : 0
    property real _hy: allowed && (hot || down) ? 1 : 0
    property real _press: allowed && down ? 1 : 0
    Behavior on _hx { enabled: lens.allowed; SpringAnimation { spring: Theme.g5.hoverX.spring; damping: Theme.g5.hoverX.damping; epsilon: Theme.g5.epsilon } }
    Behavior on _hy { enabled: lens.allowed; SpringAnimation { spring: Theme.g5.hoverY.spring; damping: Theme.g5.hoverY.damping; epsilon: Theme.g5.epsilon } }
    Behavior on _press { enabled: lens.allowed; SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon } }
    Behavior on hostScale { enabled: lens.allowed; SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon } }

    function _decode(side) {
        const step = Theme.library.artDecodeStep
        return Math.max(step, Math.ceil(side / step) * step) * Screen.devicePixelRatio
    }
    function _moving(v) { return Math.abs(v) > 0.001 }

    Loader {
        id: loader
        anchors.fill: parent
        active: lens.allowed && (lens.hot || lens.down || lens._moving(lens._hx) || lens._moving(lens._hy)
                                 || lens._moving(lens._press) || lens._moving(lens.hostScale - 1))
        sourceComponent: Item {
            id: glass
            readonly property alias effect: shader
            readonly property bool clear: lens.image.toString() === ""
            readonly property real pad: lens.swell ? Theme.g5.maxGrow + 2 : 0
            readonly property real grow: lens.swell ? Math.min(lens.height * Theme.g5.grow, Theme.g5.maxGrow) : 0
            readonly property real side: Math.min(lens.width, lens.height)
            property rect captureRect: Qt.rect(0, 0, 1, 1)
            property bool captured: false

            // Clear glass: what lies beneath, once, as the lens wakes (the lens is still invisible).
            ShaderEffectSource {
                id: beneath
                objectName: "glassLensBeneath"
                sourceItem: glass.clear ? glass.Window.contentItem : null
                sourceRect: glass.captureRect
                textureSize: Qt.size(Math.max(1, Math.ceil(glass.captureRect.width * Screen.devicePixelRatio)),
                                     Math.max(1, Math.ceil(glass.captureRect.height * Screen.devicePixelRatio)))
                recursive: true     // the window holds this lens; a single still frame, never live
                live: false
                hideSource: false
                visible: false
                // The lens draws nothing until the frame is taken, so it never shows in it.
                onScheduledUpdateCompleted: glass.captured = true
            }
            Image {
                id: picture
                visible: false
                source: lens.image
                sourceSize: lens.imageSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
            }
            Component.onCompleted: {
                const root = glass.Window.contentItem
                if (!glass.clear || !root)
                    return
                const p = lens.mapToItem(root, -pad, -pad)
                captureRect = Qt.rect(p.x, p.y, lens.width + 2 * pad, lens.height + 2 * pad)
                Qt.callLater(beneath.scheduleUpdate)
            }

            ShaderEffect {
                id: shader
                objectName: "glassLensEffect"
                x: -glass.pad
                y: -glass.pad
                width: lens.width + 2 * glass.pad
                height: lens.height + 2 * glass.pad
                visible: glass.clear || picture.status === Image.Ready
                fragmentShader: Qt.resolvedUrl("shaders/glasslens.frag.qsb")
                readonly property real energy: glass.clear && !glass.captured ? 0 : Math.max(0, lens._hx)
                property var source: glass.clear ? beneath : picture
                property size itemSize: Qt.size(width, height)
                property size halfSize: Qt.size(lens.width / 2 + glass.grow * lens._hx, lens.height / 2 + glass.grow * lens._hy)
                property rect sourceRect: glass.clear ? Qt.rect(0, 0, width, height)
                                                      : Qt.rect(glass.pad, glass.pad, lens.width, lens.height)
                // Corners grow with the glass: a pill stays a pill.
                property real radius: lens.radius * halfSize.height / Math.max(1, lens.height / 2)
                property real refraction: lens.refraction * glass.side * energy * (1 + 0.25 * lens._press)
                property real band: Theme.g5.band * glass.side
                property real magnify: Theme.g5.magnify * energy * (1 + 0.5 * lens._press)
                property real dispersion: Theme.g5.dispersion
                property real fill: glass.clear ? 0 : 1
                property real strength: Math.min(1, energy)
                property real rimLight: Theme.g5.rimLight * Math.min(1, energy)
                property real glow: energy > 0 ? Theme.g5.pressLight * Math.max(0, Math.min(1, lens._press)) : 0
                property point glowAt: Qt.point(lens.pressAt.x + glass.pad, lens.pressAt.y + glass.pad)
                property real glowRadius: Theme.g5.pressLightSize * Math.max(lens.width, lens.height)
            }
        }
    }
}
