import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import "../../theme"
import "."
import "flightMath.js" as FlightMath

// V5: single overlay layer in Library.qml (above pages, below Veli z:50) that flies the clicked
// song's cover along a parabolic/Bezier arc with spring landing into LibraryPlayerBar.coverTile.
//  - Reuses Qt's QQuickPixmapCache texture by matching LibraryArtwork's stepped decodeSize.
//  - Animates ONLY transform (Translate, Scale, Rotation) and opacity on a fixed-size item.
//  - Interruptible: clicking another song mid-flight starts from the exact current on-screen
//    position, scale and bank angle (zero jump), curving smoothly toward the bar.
//  - Reducir movimiento: no flight; asks the player bar for a gentle cover fade instead.
//  - Modo rendimiento / hidden or paused background: no flight, nothing runs.
Item {
    id: layer
    objectName: "songFlightLayer"
    enabled: false
    visible: flying

    property Item targetBar: null

    property bool flying: false
    property real progress: 0
    property int flightCount: 0
    property int redirectCount: 0
    property int landedCount: 0
    property string activeUri: ""
    property url activeCover: ""
    property bool circularStart: false
    property bool impactFired: false

    // Trajectory control points (layer coordinates) and scale/angle state.
    property point p0: Qt.point(0, 0)
    property point p1: Qt.point(0, 0)
    property point p2: Qt.point(0, 0)
    property real startScale: 1
    property real liftBoost: 0
    property real startAngle: 0
    property real bankPeak: 0
    property int sourceDecodeSide: Theme.size.trackRow

    readonly property real baseSize: Math.max(1, Theme.size.trackRow)
    readonly property alias flightImage: flightImage
    readonly property alias flyerItem: flyer

    readonly property bool windowShown: {
        const w = layer.Window.window
        return w !== null && w.visible && w.visibility !== Window.Minimized && w.visibility !== Window.Hidden
    }
    readonly property bool hostVisible: layer.parent ? layer.parent.visible : true
    readonly property bool flightAllowed: hostVisible && windowShown && Theme.interactionAllowed
                                          && !Theme.performanceMode && !Theme.reduceMotion

    // Target center & scale in layer coordinates. mapToItem() is not reactive, so a binding froze on
    // the pre-layout position (top-left corner): refresh on every launch and on resize instead.
    property rect targetRect: Qt.rect(0, 0, baseSize, baseSize)
    function refreshTarget() {
        targetRect = (!targetBar || !targetBar.coverTile)
            ? Qt.rect(Theme.space.lg, height - (Theme.size.playerBar + baseSize) / 2, baseSize, baseSize)
            : targetBar.coverTile.mapToItem(layer, 0, 0, targetBar.coverTile.width, targetBar.coverTile.height)
    }
    onWidthChanged: refreshTarget()
    onHeightChanged: refreshTarget()
    Component.onCompleted: refreshTarget()
    readonly property point p3: Qt.point(targetRect.x + targetRect.width / 2,
                                         targetRect.y + targetRect.height / 2)
    readonly property real endScale: Math.max(0.2, targetRect.width / baseSize)

    readonly property real springProgress: FlightMath.spring(
        progress, Theme.v5.flightSpringDamping, Theme.v5.flightSpringOmega, Theme.v5.flightSpringKick)
    readonly property point currentCenter: flying ? FlightMath.pointAt(p0, p1, p2, p3, springProgress) : p3
    readonly property real currentScale: {
        if (!flying)
            return endScale
        const t = FlightMath.clamp01(progress)
        const base = startScale + (endScale - startScale) * FlightMath.clamp01(springProgress)
        const arch = Math.sin(Math.PI * Math.pow(t, 0.75)) * liftBoost
        return Math.max(0.15, base * (1 + arch))
    }
    readonly property real currentAngle: {
        if (!flying)
            return 0
        const t = FlightMath.clamp01(progress)
        const carry = (1 - t) * (1 - t) * startAngle
        const bank = Math.sin(Math.PI * t) * bankPeak
        return carry + bank
    }
    readonly property real currentOpacity: {
        if (!flying)
            return 0
        // Fade cleanly in the final 10 % after the bar tile has already received the cover.
        return progress <= 0.9 ? 1 : FlightMath.clamp01((1 - progress) / 0.1)
    }

    function decodeSizeFor(side) {
        const step = Theme.library.artDecodeStep
        return Math.max(step, Math.ceil(Math.max(1, side) / step) * step) * Screen.devicePixelRatio
    }

    function cancelFlight() {
        flightAnim.stop()
        flying = false
        impactFired = false
        progress = 0
    }

    onFlightAllowedChanged: if (!flightAllowed && flying) cancelFlight()

    onProgressChanged: {
        if (flying && !impactFired && progress >= Theme.v5.flightImpactAt) {
            impactFired = true
            if (targetBar && typeof targetBar.receiveFlight === "function")
                targetBar.receiveFlight(activeCover, activeUri)
        }
    }

    function handleLaunch(sourceItem, coverSource, uri, circular) {
        if (!sourceItem || !coverSource || String(coverSource) === "")
            return
        if (!hostVisible || !windowShown || !Theme.interactionAllowed || Theme.performanceMode)
            return
        const w = layer.Window.window
        if (sourceItem.Window.window && w && sourceItem.Window.window !== w)
            return
        if (!targetBar || !targetBar.visible || !targetBar.coverTile)
            return

        // Reducir movimiento: no spatial flight; gentle opacity fade on the player bar cover.
        if (Theme.reduceMotion) {
            if (flying)
                cancelFlight()
            if (typeof targetBar.receiveReducedFade === "function")
                targetBar.receiveReducedFade(coverSource, uri)
            return
        }

        refreshTarget()
        const srcRect = sourceItem.mapToItem(layer, 0, 0, sourceItem.width, sourceItem.height)
        if (srcRect.width <= 0 || srcRect.height <= 0)
            return
        const srcCenter = Qt.point(srcRect.x + srcRect.width / 2, srcRect.y + srcRect.height / 2)
        const dst = p3

        if (flying && flightAnim.running) {
            // Mid-flight redirection: start from the exact live presentation state (zero jump).
            const livePos = currentCenter
            const liveScale = currentScale
            const liveAngle = currentAngle
            const ds = FlightMath.dSpring(progress, Theme.v5.flightSpringDamping,
                                          Theme.v5.flightSpringOmega, Theme.v5.flightSpringKick)
            const tang = FlightMath.tangentAt(p0, p1, p2, dst, springProgress)
            const vx = tang.x * ds
            const vy = tang.y * ds
            flightAnim.stop()

            const dist = Math.hypot(dst.x - livePos.x, dst.y - livePos.y)
            const arc = Math.max(Theme.v5.flightMinArc * 0.65,
                                 Math.min(Theme.v5.flightMaxArc * 0.75, dist * 0.22))
            const invKick = 1 / Math.max(1, 3 * Theme.v5.flightSpringKick)

            p0 = livePos
            p1 = Qt.point(livePos.x + vx * invKick * 0.5 + (srcCenter.x - livePos.x) * 0.22,
                          livePos.y + vy * invKick * 0.5 + (srcCenter.y - livePos.y) * 0.18 - arc)
            p2 = Qt.point(dst.x + (livePos.x - dst.x) * 0.22,
                          dst.y - Math.max(Theme.space.lg, arc * 0.55))
            startScale = liveScale
            liftBoost = (Theme.v5.flightLiftScale - 1) * 0.6
            startAngle = liveAngle
            bankPeak = Math.max(-Theme.v5.flightBankDeg,
                                Math.min(Theme.v5.flightBankDeg, (dst.x - livePos.x) / Math.max(1, width) * 14))
            circularStart = circular
            sourceDecodeSide = Math.round(srcRect.width)
            activeCover = coverSource
            activeUri = uri
            impactFired = false
            redirectCount += 1
            progress = 0
            flightAnim.duration = Math.max(1, Theme.v5.flightRedirectDuration)
            flightAnim.start()
            return
        }

        const dist = Math.hypot(dst.x - srcCenter.x, dst.y - srcCenter.y)
        const arc = Math.max(Theme.v5.flightMinArc, Math.min(Theme.v5.flightMaxArc, dist * 0.28))

        p0 = srcCenter
        // Peel upward and arc over the page before diving into the bottom-left player bar tile.
        p1 = Qt.point(srcCenter.x + (dst.x - srcCenter.x) * 0.22,
                      srcCenter.y - arc)
        p2 = Qt.point(dst.x + (srcCenter.x - dst.x) * 0.16,
                      dst.y - Math.max(Theme.space.xl, arc * 0.72))
        startScale = Math.max(0.2, srcRect.width / baseSize)
        liftBoost = Theme.v5.flightLiftScale - 1
        startAngle = 0
        bankPeak = Math.max(-Theme.v5.flightBankDeg,
                            Math.min(Theme.v5.flightBankDeg, (dst.x - srcCenter.x) / Math.max(1, width) * 16))
        circularStart = circular
        sourceDecodeSide = Math.round(srcRect.width)
        activeCover = coverSource
        activeUri = uri
        impactFired = false
        flightCount += 1
        progress = 0
        flying = true
        flightAnim.duration = Math.max(1, Theme.v5.flightDuration)
        flightAnim.start()
    }

    Connections {
        target: SongFlight
        function onLaunched(sourceItem, coverSource, uri, circular) {
            layer.handleLaunch(sourceItem, coverSource, uri, circular)
        }
    }

    NumberAnimation {
        id: flightAnim
        target: layer
        property: "progress"
        from: 0
        to: 1
        easing.type: Easing.Linear
        onFinished: {
            if (!layer.flying || layer.progress < 0.999)
                return
            if (!layer.impactFired && layer.targetBar && typeof layer.targetBar.receiveFlight === "function") {
                layer.impactFired = true
                layer.targetBar.receiveFlight(layer.activeCover, layer.activeUri)
            }
            layer.landedCount += 1
            layer.flying = false
        }
    }

    Item {
        id: flyer
        objectName: "songFlightFlyer"
        x: 0
        y: 0
        width: layer.baseSize
        height: layer.baseSize
        opacity: layer.currentOpacity
        transform: [
            Scale {
                origin.x: flyer.width / 2
                origin.y: flyer.height / 2
                xScale: layer.currentScale
                yScale: layer.currentScale
            },
            Rotation {
                origin.x: flyer.width / 2
                origin.y: flyer.height / 2
                angle: layer.currentAngle
            },
            Translate {
                x: layer.currentCenter.x - flyer.width / 2
                y: layer.currentCenter.y - flyer.height / 2
            }
        ]

        readonly property real cornerRadius: layer.circularStart
            ? (flyer.width / 2) * (1 - FlightMath.clamp01(layer.progress)) + Theme.radius.md * FlightMath.clamp01(layer.progress)
            : Theme.radius.md

        RectangularShadow {
            anchors.fill: parent
            radius: flyer.cornerRadius
            offset.y: Theme.elevation.raised.offsetY * 1.5
            blur: Theme.elevation.raised.blur * 1.4
            spread: Theme.elevation.raised.spread
            color: Qt.rgba(0, 0, 0, Theme.elevation.raised.alpha)
            opacity: Math.sin(Math.PI * FlightMath.clamp01(layer.progress))
        }

        // Single Image reusing Qt's QQuickPixmapCache texture from the source LibraryArtwork.
        Image {
            id: flightImage
            objectName: "songFlightImage"
            anchors.fill: parent
            visible: false
            source: layer.activeCover
            asynchronous: true
            sourceSize: Qt.size(layer.decodeSizeFor(layer.sourceDecodeSide),
                                layer.decodeSizeFor(layer.sourceDecodeSide))
            fillMode: Image.PreserveAspectCrop
            smooth: true
        }

        readonly property matrix4x4 textureFit: PlanarTransform.fromScale(
            width / Math.max(1, flightImage.implicitWidth),
            height / Math.max(1, flightImage.implicitHeight))

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: Theme.surface3
                PathRectangle { width: flyer.width; height: flyer.height; radius: flyer.cornerRadius }
            }
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, Theme.dark ? 0.16 : 0.28)
                strokeWidth: Theme.stroke.hairline
                fillItem: flightImage.status === Image.Ready ? flightImage : null
                fillColor: Theme.library.clearPaint
                fillTransform: flyer.textureFit
                PathRectangle { width: flyer.width; height: flyer.height; radius: flyer.cornerRadius }
            }
        }
    }
}
