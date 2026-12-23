import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Templates as T
import Velo.Backend
import "../../theme"
import "../motion/morph.js" as Morph

// Cover art in two modes:
//  - square: rounded rect (Theme.radius.xl) lifted by a RectangularShadow (Theme.elevation.cover)
//  - circular: a perfect circle (T4, the user's request: it used to be a scalloped "cookie"),
//    used when Visualizer.style == "circular"
// The art is painted by a Shape whose ShapePath.fillItem samples the Image texture (Qt 6.8+),
// so the clipping costs no shader or layer: the circle is the same PathRectangle as the square
// with its radius at half the side (PathRectangle clamps it), so both modes share one path.
// The art is never touched by the music's effects: the room behind it reacts (scenes/SceneStage).
// T4: the art itself is a button (`artButton`, round in circular mode): a click, Enter or Space
// emits artClicked() (v0.9.2: NowPlaying toggles circle ↔ square). Clicks on the slot around the
// art fall through to whatever is behind.
//
// S1-NP:
//  - Cover change (a new song, the DJ's portrait ↔ the album art): two faces take turns. The new
//    image decodes in the hidden face; once ready it goes on top and fades in (OpacityAnimator,
//    Theme.motion.artFade) while settling artFadeZoom → 1 (ScaleAnimator, skipped when motion is
//    off). The old face stays opaque underneath until the fade ends, then lets its texture go.
//    R2: empty and failed URLs keep the last ready face until another image is ready. The host
//    clears retainEmpty when the session ends; no timer can discard a texture during a slow load.
//  - Card tilt: a HoverHandler over the art (hover only: it takes no clicks and does not block
//    window dragging) aims two spring-smoothed values (-1..1). They drive one projective
//    Matrix4x4 (perspective tilt, transform only), the sides of the block that show and the light
//    on its varnish. Springs stop once settled: nothing runs while the pointer is still or away.
//    Flat when `tiltEnabled` is false or Theme.motion.scale is 0.
//  - It is a thing and not a picture: the print lies under a block of polished acrylic. Its sides
//    (shaders/cover_edge.frag, under the faces) and its varnish (cover_face.frag, over them) mirror
//    the scene behind, `room`, drawn again a few px wide. At rest the lower side and the bevel show;
//    under the pointer the light grazes the ink's relief. With the music only the light lives: beats
//    run round the rim where they struck, the art never grows. Nothing covers the art but its bevel.
Item {
    id: root

    property url source
    property bool circular: false
    property bool tiltEnabled: true      // NowPlaying turns it off while the cover is flying
    property bool playing: Player.isPlaying
    property bool retainEmpty: true
    // The varnish and its rim share the bass envelope. Both rest during the flight.
    property bool reactive: true
    // What it mirrors: the scene behind (SceneStage) and where the art rests in it. null: the song's colours.
    property Item room: null
    property rect roomRect: Qt.rect(0, 0, 0, 0)
    readonly property real beat: reactive && Theme.v6.live ? Theme.v6.bass : 0
    // A face shows a decoded image (false while the first image loads, or with no image).
    readonly property bool hasArt: front.status === Image.Ready
    signal artClicked()
    property string artName: ""          // accessible name of the art button (qsTr from the host)
    // T4b: true while the press being delivered only closes a popup (the host knows): a click
    // that starts that way is not the cover's, until its release.
    property bool pressBlocked: false
    // T8: the art is a button only while its click does something visible (the host: a
    // visualizer is drawn). Off, it takes no press, no Tab stop and shows no hand cursor.
    property bool artEnabled: true
    readonly property alias artButton: artButton

    readonly property real artSize: Math.min(width, height)
    readonly property real artCorner: art.cornerRadius
    readonly property Item artImage: front && front.status === Image.Ready ? front.image : null

    // ------------------------------------------------------------ tilt
    readonly property bool interactionOn: visible && root.Window.window !== null && Theme.interactionAllowed
    readonly property bool tiltOn: tiltEnabled && Theme.motion.scale > 0 && interactionOn
    property real aimX: 0                // pointer, -1 (left) .. 1 (right), spring-smoothed
    property real aimY: 0                // pointer, -1 (top) .. 1 (bottom), spring-smoothed
    property real lift: 1                // 1 → Theme.motion.tiltLift while hovered
    property point spark: Qt.point(0, 0) // the pointer from the art's centre, px: where the varnish shines
    readonly property real hoverAmount: Theme.motion.tiltLift > 1
                                        ? Morph.clamp01((lift - 1) / (Theme.motion.tiltLift - 1)) : 0
    // Perspective tilt of the art (the point under the pointer sinks back), computed once per
    // spring step and shared by the drawn art and its button (T8: it was computed twice).
    readonly property matrix4x4 tiltMatrix: aimX === 0 && aimY === 0 ? Qt.matrix4x4()
        : Qt.matrix4x4(Morph.tilt(artSize / 2, artSize / 2, -aimY * Theme.motion.tiltMax,
                                  aimX * Theme.motion.tiltMax, Theme.motion.tiltPerspective))
    // G4 (ronda 2, «que siempre haga algo sea donde sea que ponga el mouse»): the aim is measured
    // from the art's centre in the hover zone's own (untransformed) coordinates and saturates at
    // the art's edge, so any point of the zone (the lifted rim, the ring around the circle, the
    // slop) tilts toward the side the pointer is on.
    function aim() {
        const on = tiltOn && hover.hovered
        const half = Math.max(1, artSize / 2)
        const cx = hoverZone.width / 2, cy = hoverZone.height / 2
        aimX = on ? Math.max(-1, Math.min(1, (hover.point.position.x - cx) / half)) : 0
        aimY = on ? Math.max(-1, Math.min(1, (hover.point.position.y - cy) / half)) : 0
        lift = on ? (artButton.pressed ? Theme.bubbles.coverPress : Theme.motion.tiltLift) : 1
        if (on)
            spark = Qt.point((hover.point.position.x - cx) / Theme.motion.tiltLift, (hover.point.position.y - cy) / Theme.motion.tiltLift)
    }
    onTiltOnChanged: aim()
    Behavior on aimX {
        enabled: root.tiltOn
        SpringAnimation { id: springX; spring: Theme.motion.tiltSpring; damping: Theme.motion.tiltDamping; epsilon: 0.002 }
    }
    Behavior on aimY {
        enabled: root.tiltOn
        SpringAnimation { id: springY; spring: Theme.motion.tiltSpring; damping: Theme.motion.tiltDamping; epsilon: 0.002 }
    }
    Behavior on lift {
        enabled: root.tiltOn
        SpringAnimation { id: springLift; spring: Theme.motion.tiltSpring; damping: Theme.motion.tiltDamping; epsilon: 0.0005 }
    }

    // ------------------------------------------------------------ the block
    // Where its back shows from its front: a little below at rest, and past the side that rises.
    readonly property vector2d back: Qt.vector2d(-aimX * artSize * Theme.bubbles.coverSwing,
                                                 artSize * Theme.bubbles.coverDepth - aimY * artSize * Theme.bubbles.coverSwing)
    readonly property bool mirrors: room !== null && room.visible && room.covering === true && roomRect.width > 0
    ShaderEffectSource {
        id: roomPrint
        visible: false
        sourceItem: root.mirrors ? root.room : null
        textureSize: Theme.bubbles.coverMirror
        smooth: true
    }
    component Slab: ShaderEffect {
        property real pad: 0
        readonly property real unit: Screen.devicePixelRatio
        readonly property real side: art.width
        readonly property real corner: art.cornerRadius
        readonly property real bevel: Math.max(Theme.px(4), art.width * Theme.bubbles.coverBevel)
        readonly property real dark: Theme.dark ? 1 : 0
        readonly property real turn: root.faceTurn
        readonly property real hasRoom: root.mirrors ? 1 : 0
        readonly property real hover: root.hoverAmount
        readonly property real bass: root.beat
        readonly property real flow: root.reactive ? Theme.v6.flow : 0
        readonly property vector2d back: root.back
        readonly property vector2d aim: Qt.vector2d(root.aimX, root.aimY)
        readonly property vector2d spark: Qt.vector2d(root.spark.x, root.spark.y)
        readonly property vector4d roomAt: root.mirrors
            ? Qt.vector4d((root.roomRect.x + root.roomRect.width / 2) / root.room.width, (root.roomRect.y + root.roomRect.height / 2) / root.room.height,
                          1 / root.room.width, 1 / root.room.height) : Qt.vector4d(0.5, 0.5, 0, 0)
        readonly property vector4d waves: root.reactive ? Theme.v6.waves : Qt.vector4d(1, 1, 1, 1)
        readonly property vector4d spots: Theme.v6.spots
        readonly property color colorA: Theme.trio.a
        readonly property color colorB: Theme.trio.b
        readonly property color pop: Theme.trio.pop
        readonly property Item artNow: root.front.image
        readonly property Item artBefore: (root.front === faceA ? faceB : faceA).image
        readonly property Item room: roomPrint
        visible: root.hasArt
        Accessible.ignored: true
    }
    // It crosses with the faces: they fade on the render thread, which tells nobody how far it is.
    property real faceTurn: 1
    NumberAnimation {
        id: faceCross
        target: root
        property: "faceTurn"
        from: 0
        to: 1
        duration: fade.duration
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeInOut
    }

    // Two shadows: the wide one of the room's light, and the dark one where the block nearly touches the
    // wall. Both slide away from the side that sinks; lifted, it lets go of the second.
    component Shade: RectangularShadow {
        anchors.fill: art
        radius: root.circular ? width / 2 : Theme.radius.xl
        scale: root.lift
    }
    Shade {
        readonly property var e: Theme.elevation.cover
        offset.x: root.back.x * 1.6
        offset.y: e.offsetY + (root.back.y - root.artSize * Theme.bubbles.coverDepth) * 1.6
        blur: e.blur * (1 + 0.25 * root.hoverAmount)
        spread: e.spread
        color: Qt.rgba(0, 0, 0, e.alpha)
    }
    Shade {
        readonly property var e: Theme.bubbles.coverContact
        offset.x: root.back.x * 1.15
        offset.y: root.back.y * 1.15 + Theme.px(2)
        blur: e.blur * (1 + 0.9 * root.hoverAmount)
        color: Qt.rgba(0, 0, 0, e.alpha * (1 - 0.35 * root.hoverAmount))
    }

    // ------------------------------------------------------------ faces (A/B crossfade)
    property Item front: faceA           // shown, or fading in on top
    property Item incoming: null         // hidden face decoding the next image
    function backFace() { return front === faceA ? faceB : faceA }
    function load() {
        if (fade.running)
            return                       // fadeDone() picks up the latest source
        const want = String(root.source)
        if (want === "" && retainEmpty && front.status === Image.Ready) {
            incoming = null
            return
        }
        if (!incoming && String(front.source) === want)
            return
        incoming = backFace()
        incoming.source = want
        Qt.callLater(tryFlip)
    }
    function tryFlip() {
        if (!incoming || (String(incoming.source) !== "" && incoming.status !== Image.Ready))
            return
        const old = front
        front = incoming
        incoming = null
        front.z = 2
        old.z = 1
        if (interactionOn && Theme.motion.artFade > 0 && old.status === Image.Ready && front.status === Image.Ready) {
            front.opacity = 0
            fade.target = front
            fade.duration = Theme.motion.artFade
            fade.start()
            faceCross.restart()
            if (Theme.motion.scale > 0) {
                front.scale = Theme.motion.artFadeZoom
                settle.target = front
                settle.duration = Theme.motion.artFade
                settle.start()
            }
        } else {
            faceCross.stop()
            faceTurn = 1
            front.opacity = 1
            front.scale = 1
            old.source = ""
        }
    }
    function fadeDone() {
        const old = backFace()
        if (old !== incoming)
            old.source = ""              // its texture is no longer shown
        load()
    }
    onSourceChanged: load()
    onRetainEmptyChanged: load()
    function finishEffects() {
        if (interactionOn && Theme.motion.scale > 0)
            return
        // Animators retain their render-thread value until stopped/completed.
        if (settle.running) settle.complete()
        if (fade.running) fade.complete()
        if (faceCross.running) faceCross.complete()
        springX.stop()
        springY.stop()
        springLift.stop()
        aim()
    }
    onInteractionOnChanged: finishEffects()
    Connections {
        target: Theme.motion
        function onScaleChanged() { root.finishEffects() }
    }
    Component.onCompleted: { faceA.source = root.source; front = faceA }

    OpacityAnimator {
        id: fade
        objectName: "artCrossfade"
        from: 0
        to: 1
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeInOut
        onFinished: root.fadeDone()
    }
    ScaleAnimator {
        id: settle
        to: 1
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeOut
    }

    // One face: the image (texture source only, never drawn directly) and the Shape that
    // paints it clipped to the rounded square or the circle.
    component Face: Item {
        id: face
        property alias source: image.source
        readonly property alias image: image
        readonly property alias status: image.status
        anchors.fill: parent
        visible: status === Image.Ready

        Image {
            id: image
            anchors.fill: parent
            visible: false
            sourceSize: Qt.size(Theme.nowPlaying.coverMax * Screen.devicePixelRatio, Theme.nowPlaying.coverMax * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            onStatusChanged: Qt.callLater(root.tryFlip)
        }
        // fillItem maps the texture at its decoded pixel size; scale it onto the art box.
        readonly property matrix4x4 textureFit: PlanarTransform.fromScale(
            width / Math.max(1, image.implicitWidth), height / Math.max(1, image.implicitHeight))

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                // The circle keeps the soft rim the cookie had.
                strokeColor: root.circular ? Theme.cover.pillHover : Theme.library.clearPaint
                strokeWidth: root.circular ? Theme.stroke.focus : -1
                fillItem: image
                fillTransform: face.textureFit
                PathRectangle { width: face.width; height: face.height; radius: art.cornerRadius }
            }
        }
    }

    Item {
        id: art
        anchors.centerIn: parent
        width: root.artSize
        height: root.artSize
        scale: root.lift
        // Perspective tilt + subtle pointer parallax: transform only, no offscreen layer.
        transform: [
            Matrix4x4 { matrix: root.tiltMatrix },
            Translate {
                x: root.aimX * Theme.v5.parallaxArt
                y: root.aimY * Theme.v5.parallaxArt
            }
        ]

        // Rounded square, or a circle (radius = half the side) in circular mode.
        readonly property real cornerRadius: root.circular ? width / 2 : Theme.radius.xl

        // Placeholder while the first image loads (and with no image at all).
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            visible: !root.hasArt
            ShapePath {
                strokeWidth: -1
                fillColor: Theme.cover.pill
                PathRectangle { width: art.width; height: art.height; radius: art.cornerRadius }
            }
        }

        Slab {
            anchors.fill: parent
            anchors.margins: -pad
            z: -1
            pad: Math.ceil(root.artSize * (Theme.bubbles.coverDepth + Theme.bubbles.coverSwing) * 1.1) + 2
            fragmentShader: Qt.resolvedUrl("shaders/cover_edge.frag.qsb")
        }
        Face { id: faceA }
        Face { id: faceB; opacity: 0 }

        Slab {
            anchors.fill: parent
            z: 3
            fragmentShader: Qt.resolvedUrl("shaders/cover_face.frag.qsb")
        }
    }

    // T4: the art is a button over the tilting art. Round in circular mode (containmentMask),
    // so a click on the ring around the circle is not the cover's. T4b: it carries the art's
    // own lift (scale) and perspective tilt, so its hit area is the art as drawn (the lifted rim
    // too); transforms only, no relayout. Keyboard: a Tab stop with a ring outside the art;
    // Enter or Space presses it. No motion of its own: the visualizer's shape change is the
    // feedback.
    // Untransformed zone around the art: hover positions stay stable while the art tilts. G4: it
    // covers the whole slot (in circular mode the visualizer ring too) and the art at its lifted
    // size plus Theme.motion.tiltSlop, so the lift never pulls the edge out from under the pointer
    // (which used to make it flicker or ignore the rim). The handler is always on (passive, it
    // costs nothing at rest): when the tilt comes back on (after the cover's flight, on restore)
    // `hovered` is already right, even if the pointer has not moved.
    Item {
        id: hoverZone
        anchors.centerIn: parent
        width: Math.max(root.width, root.artSize * Math.max(1, Theme.motion.tiltLift)) + 2 * Theme.motion.tiltSlop
        height: Math.max(root.height, root.artSize * Math.max(1, Theme.motion.tiltLift)) + 2 * Theme.motion.tiltSlop
        HoverHandler {
            id: hover
            onPointChanged: root.aim()
            onHoveredChanged: root.aim()
        }

        // The button lives in here: only one item under the pointer is hovered, and its ancestors. As
        // a sibling on top it took the pointer from the handler and the art answered at its rim only.
        T.AbstractButton {
            id: artButton
            objectName: "npCoverButton"
            anchors.centerIn: parent
            width: root.artSize
            height: root.artSize
            scale: root.lift
            transform: [
                Matrix4x4 { matrix: root.tiltMatrix },
                Translate {
                    x: root.aimX * Theme.v5.parallaxArt
                    y: root.aimY * Theme.v5.parallaxArt
                }
            ]
            enabled: root.artEnabled
            focusPolicy: Qt.TabFocus
            // T8: the only pointer hint of the cover's click (the user asked for no visible chrome):
            // the hand over the art itself (containmentMask: the circle, not the ring around it).
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            hoverEnabled: false               // the hover zone above drives the tilt
            text: root.artName
            Accessible.role: Accessible.Button
            Accessible.name: text
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            Keys.onReturnPressed: root.artClicked()
            Keys.onEnterPressed: root.artClicked()
            // Pointer: decided at the press (a press that closes a popup never toggles); Space also
            // presses it, never blocked.
            property bool armed: true
            onPressed: armed = !root.pressBlocked
            onPressedChanged: root.aim()      // it gives under the finger
            onClicked: if (armed) root.artClicked()
            containmentMask: QtObject {
                function contains(point: point): bool {
                    if (!root.circular)
                        return point.x >= 0 && point.y >= 0 && point.x <= artButton.width && point.y <= artButton.height
                    const r = artButton.width / 2, dx = point.x - r, dy = point.y - r
                    return dx * dx + dy * dy <= r * r
                }
            }
            background: Rectangle {
                readonly property real gap: Theme.nowPlayingClicks.focusGap + Theme.stroke.focus
                x: -gap
                y: -gap
                width: artButton.width + 2 * gap
                height: artButton.height + 2 * gap
                radius: root.circular ? width / 2 : Theme.radius.xl + gap
                visible: artButton.visualFocus
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.cover.ink
            }
        }
    }
}
