import QtQuick
import "../../theme"

// Loading plate: one block in the shape of the content that is coming (art, a text line, a
// button). The shine that crosses it is not an animation of its own: every plate reads the
// window's single clock (Theme.skeleton.phase) and lights up as the diagonal sweep passes its
// centre, so all plates together read as one sweep. Opacity only; when the clock is off
// (background, Reducir movimiento, Modo rendimiento) the plate is a static block.
Rectangle {
    id: plate
    property real shineStrength: 1      // 0 keeps this plate static (e.g. a plate under other plates)
    radius: Theme.radius.sm
    color: Theme.skeleton.fill
    Accessible.ignored: true

    // Centre in window coordinates, normalised along the leaning diagonal. Measured again on
    // every pass of the clock (cheap, ~once per 2 s), so plates that move with layout follow.
    readonly property real sweepOffset: {
        Theme.skeleton.pass
        const win = plate.Window.window
        if (!win || !visible) return 0
        const c = plate.mapToItem(null, width / 2, height / 2)
        const span = Math.max(1, win.width + Theme.skeleton.tilt * win.height)
        return (c.x + Theme.skeleton.tilt * c.y) / span
    }

    Rectangle {
        anchors.fill: parent
        radius: plate.radius
        color: Theme.skeleton.shine
        opacity: Theme.skeleton.running ? Theme.skeleton.shineAt(plate.sweepOffset) * plate.shineStrength : 0
        visible: opacity > 0
    }

    // The shared clock runs only while at least one plate is visible.
    property bool counted: false
    function count(on) {
        if (on === counted) return
        counted = on
        Theme.skeleton.users += on ? 1 : -1
    }
    onVisibleChanged: count(visible)
    Component.onCompleted: count(visible)
    Component.onDestruction: count(false)
}
