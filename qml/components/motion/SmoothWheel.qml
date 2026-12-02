import QtQuick
import "../../theme"

// Attach to the viewport, not its moving contentItem. Horizontal shelves forward
// vertical events to the same controller so every notch shares one destination.
WheelHandler {
    id: wheel
    readonly property Flickable viewport: parent instanceof Flickable ? parent
        : parent && parent.parent instanceof Flickable ? parent.parent : null
    property WheelHandler forwardTo: null
    property real step: Theme.library.wheelScroll
    readonly property real minimum: viewport ? viewport.originY - viewport.topMargin : 0
    readonly property real maximum: viewport ? Math.max(minimum,
        viewport.originY + viewport.contentHeight - viewport.height + viewport.bottomMargin) : 0
    readonly property int duration: Theme.reduceMotion || !Theme.interactionAllowed ? 0
        : Theme.performanceMode ? 80 : Theme.motion.base
    readonly property bool gliding: glide.running
    signal scrolled()

    target: null
    orientation: Qt.Vertical
    acceptedModifiers: Qt.NoModifier
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: event => handle(event)
    function clamp(value) { return Math.max(minimum, Math.min(maximum, value)) }
    function stop() { glide.stop() }
    function handle(event) {
        if (forwardTo) { forwardTo.handle(event); return }
        const pixels = event.pixelDelta.y
        const angle = event.angleDelta.y
        if (!viewport || (!pixels && !angle)) { event.accepted = false; return }
        const base = !pixels && gliding ? glide.to : viewport.contentY
        const destination = clamp(base - (pixels || angle / 120 * step))
        stop()
        viewport.cancelFlick()
        scrolled()
        if (pixels || !duration || Math.abs(destination - viewport.contentY) < 1) {
            viewport.contentY = destination
        } else {
            position = viewport.contentY
            glide.from = position
            glide.to = destination
            glide.start()
        }
        event.accepted = true
    }

    property real position: 0
    onPositionChanged: if (viewport) viewport.contentY = clamp(position)
    readonly property NumberAnimation glide: NumberAnimation {
        target: wheel
        property: "position"
        duration: wheel.duration
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeOut
    }
    readonly property Connections interruption: Connections {
        target: wheel.viewport
        function onContentYChanged() {
            if (wheel.gliding && Math.abs(wheel.viewport.contentY - wheel.clamp(wheel.position)) > 0.01)
                wheel.stop()
        }
        function onMovementStarted() { wheel.stop() }
    }
    onDurationChanged: if (gliding && !duration) glide.complete()
    onEnabledChanged: if (!enabled) stop()
}
