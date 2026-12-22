import QtQuick
import "../../theme"

// G5a: Liquid Glass lens. A rounded pane of glass laid over a control: it bends what lies beneath
// most at its rim, magnifies the middle a little, splits the colours slightly and lights its rim.
// Under the pointer it swells (width and height on two springs that wobble out of phase, like a
// drop); pressed, it bends more and lights up around the press. One shader
// (shaders/glasslens.frag.qsb, scripts/build_shaders.ps1); optics and springs after liquid-glass (MIT).
//
//   Glass control (clear glass: the control draws its own middle; the rim bends the window backdrop):
//     GlassLens { id: lens; anchors.fill: parent; radius: parent.radius; rest: true
//                 hot: control.hovered; down: control.down; pressAt: Qt.point(control.pressX, control.pressY) }
//     scale: lens.moves ? lens.hostScale : <the control's own press>   // optional: press grows it
//   Over a cover (a play disc on a card): `image` = the cover, `imageRect` = where it lies in the
//     lens's coordinates; `clearMiddle` keeps the disc's own fill in the middle.
//   A cover itself (cards, rows, avatars): `image: artSource; swell: false` (the whole lens shows it, bent).
//
// Cost: one quad, static at rest; it redraws only while a spring moves. Clear glass samples the
// window backdrop's shared low-res texture (GlassBackdrop.sharedSource): no capture of its own.
// `rest`: the glass shows at rest (bent, lit rim) wherever Glass shows (Theme.g5.glass), also with
// Reducir movimiento or in the background, as GlassSurface does. Without `rest` it exists only while
// pointed at, pressed or settling. Springs only with motion allowed (Theme.g5.lens). Without Glass,
// in high contrast or Modo rendimiento: nothing, the control looks as it always did.
Item {
    id: lens
    objectName: "glassLens"

    property bool hot: false                 // pointed at
    property bool down: false                // pressed
    property bool rest: false                // shows at rest too (glass controls)
    property real radius: Math.min(width, height) / 2
    property url image: ""                   // a picture to bend; empty = the window backdrop
    property Item texture: null              // or any texture provider (a ShaderEffectSource of a slider's track)
    property rect imageRect: Qt.rect(0, 0, width, height)   // where the picture lies, lens coordinates
    property size imageSize: Qt.size(_decode(imageRect.width), _decode(imageRect.height))   // = LibraryArtwork's: from the cache
    property bool clearMiddle: image.toString() === "" && !texture   // true: only the rim shows the bent picture
    property bool swell: true                // false: the glass keeps its bounds (cards, covers)
    property point pressAt: Qt.point(width / 2, height / 2)   // where the press light starts (lens coordinates)
    property real refraction: Theme.g5.refraction             // rim pull at full strength, x the short side
    property real magnify: Theme.g5.magnify                   // centre magnification at full strength
    property real rimLight: Theme.g5.rimLight

    readonly property bool shows: Theme.g5.glass && visible && width > 0 && height > 0
    readonly property bool moves: shows && Theme.g5.lens
    readonly property bool allowed: moves   // compatibility (G5a)
    // Bind the control's scale to this while `moves` (hover 1.04, press 1.08, capped at Theme.g5.maxGrow per side).
    property real hostScale: !moves ? 1
        : Math.min(down ? Theme.g5.pressScale : hot ? Theme.g5.hoverScale : 1,
                   1 + 2 * Theme.g5.maxGrow / Math.max(1, width, height))
    readonly property bool awake: loader.active
    readonly property Item effect: loader.item ? loader.item.effect : null

    property real _hx: moves && (hot || down) ? 1 : 0
    property real _hy: moves && (hot || down) ? 1 : 0
    property real _press: moves && down ? 1 : 0
    Behavior on _hx { enabled: lens.moves; SpringAnimation { spring: Theme.g5.hoverX.spring; damping: Theme.g5.hoverX.damping; epsilon: Theme.g5.epsilon } }
    Behavior on _hy { enabled: lens.moves; SpringAnimation { spring: Theme.g5.hoverY.spring; damping: Theme.g5.hoverY.damping; epsilon: Theme.g5.epsilon } }
    Behavior on _press { enabled: lens.moves; SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon } }
    Behavior on hostScale { enabled: lens.moves; SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon } }

    function _decode(side) {
        const step = Theme.library.artDecodeStep
        return Math.max(step, Math.ceil(side / step) * step) * Screen.devicePixelRatio
    }
    function _moving(v) { return Math.abs(v) > 0.001 }
    // What the glass draws: the springs, or rest at once when motion stops mid-way.
    readonly property real _x: moves ? _hx : 0
    readonly property real _y: moves ? _hy : 0
    readonly property real _p: moves ? _press : 0
    function _findBackdrop() {
        const w = lens.Window.window
        if (!w)
            return null
        if (w.glassBackdrop)
            return w.glassBackdrop
        const stack = [w.contentItem]
        while (stack.length > 0) {
            const it = stack.pop()
            if (!it || !it.visible)
                continue
            if (it.objectName === "libraryGlassBackdrop")
                return it
            for (let i = 0; it.children && i < it.children.length; ++i)
                stack.push(it.children[i])
        }
        return null
    }

    Loader {
        id: loader
        anchors.fill: parent
        active: lens.shows && (lens.rest || (lens.moves && (lens.hot || lens.down || lens._moving(lens._hx)
                               || lens._moving(lens._hy) || lens._moving(lens._p) || lens._moving(lens.hostScale - 1))))
        sourceComponent: Item {
            id: glass
            readonly property alias effect: shader
            readonly property bool clear: lens.image.toString() === "" && !lens.texture
            readonly property real pad: lens.swell ? Theme.g5.maxGrow + 2 : 0
            readonly property real grow: lens.swell ? Math.min(lens.height * Theme.g5.grow, Theme.g5.maxGrow) : 0
            readonly property real side: Math.min(lens.width, lens.height)
            property Item backdrop: null
            readonly property Item backdropSource: backdrop ? backdrop.sharedSource : null
            // Where the backdrop lies in the shader's coordinates. shortcut: refreshed when the lens
            // wakes, resizes or the backdrop changes, not on every scroll step (the ambient is smooth);
            // follow scrolling here if a lens ever sits over sharp backdrop detail.
            property rect backdropRect: Qt.rect(0, 0, 1, 1)
            function place() {
                if (!glass.clear)
                    return
                if (!backdrop)
                    backdrop = lens._findBackdrop()
                if (!backdrop)
                    return
                const p = backdrop.mapToItem(shader, 0, 0)
                backdropRect = Qt.rect(p.x, p.y, backdrop.width, backdrop.height)
            }
            Component.onCompleted: Qt.callLater(place)
            Connections {
                target: lens
                function onHotChanged() { glass.place() }
                function onWidthChanged() { Qt.callLater(glass.place) }
                function onHeightChanged() { Qt.callLater(glass.place) }
            }
            Connections {
                target: glass.backdrop
                ignoreUnknownSignals: true
                function onRevisionChanged() { glass.place() }
            }
            Image {
                id: picture
                visible: false
                source: lens.texture ? "" : lens.image
                sourceSize: lens.imageSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
            }

            ShaderEffect {
                id: shader
                objectName: "glassLensEffect"
                x: -glass.pad
                y: -glass.pad
                width: lens.width + 2 * glass.pad
                height: lens.height + 2 * glass.pad
                visible: glass.clear ? glass.backdropSource !== null : lens.texture !== null || picture.status === Image.Ready
                fragmentShader: Qt.resolvedUrl("shaders/glasslens.frag.qsb")
                readonly property real energy: Math.max(lens.rest ? Theme.g5.restStrength : 0, lens._x)
                property var source: lens.texture ? lens.texture : glass.clear ? glass.backdropSource : picture
                property size itemSize: Qt.size(width, height)
                property size halfSize: Qt.size(lens.width / 2 + glass.grow * lens._x, lens.height / 2 + glass.grow * lens._y)
                property rect sourceRect: glass.clear ? glass.backdropRect
                    : Qt.rect(lens.imageRect.x + glass.pad, lens.imageRect.y + glass.pad, lens.imageRect.width, lens.imageRect.height)
                // Corners grow with the glass: a pill stays a pill.
                property real radius: lens.radius * halfSize.height / Math.max(1, lens.height / 2)
                property real refraction: lens.refraction * glass.side * energy * (1 + 0.25 * lens._p)
                property real band: Theme.g5.band * glass.side
                property real magnify: lens.magnify * energy * (1 + 0.5 * lens._p)
                property real dispersion: Theme.g5.dispersion
                property real fill: lens.clearMiddle ? 0 : 1
                property real strength: Math.min(1, energy)
                property real rimLight: lens.rimLight * Math.min(1, energy * energy)   // at rest an ember, lit under the pointer
                property real glow: Theme.g5.pressLight * Math.max(0, Math.min(1, lens._p))
                property point glowAt: Qt.point(lens.pressAt.x + glass.pad, lens.pressAt.y + glass.pad)
                property real glowRadius: Theme.g5.pressLightSize * Math.max(lens.width, lens.height)
            }
        }
    }
}
