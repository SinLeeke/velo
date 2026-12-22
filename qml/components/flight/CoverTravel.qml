import QtQuick
import "../../theme"
import "../glass"

// The cover of a list travels between the place it was picked from and the front of its page. The
// flyer already has its final size and only moves by transform, on the render thread; its two axes
// ease differently, so the trip is a curve. `origin` is hidden meanwhile and remembered for the way back.
Item {
    id: travel
    property Item origin: null               // a CoverPiece-like item: `source`, `heart`, `portrait`
    property string art: ""                  // the picture on its way (the page shows it until Rust sends its own)
    // Until it has landed and the sleeve it becomes has its picture (`awaited`): never a blank.
    property Item awaited: null
    readonly property bool running: armed || trip.running || (awaited !== null && !awaited.ready)
    property bool armed: false
    signal landed()
    enabled: false

    function spot(item) {
        const a = item.mapToItem(travel, 0, 0), b = item.mapToItem(travel, item.width, 0)
        return { x: a.x, y: a.y, side: Math.max(1, Math.abs(b.x - a.x)) }
    }
    property Item hiddenItem: null           // where it left from (or goes back to) stays empty meanwhile
    function hide(item) {
        if (hiddenItem) hiddenItem.opacity = 1
        hiddenItem = item
        if (item) item.opacity = 0
    }
    function start(piece, from, to, side) {
        trip.stop()
        flyer.source = piece.source
        flyer.heart = piece.heart === true
        flyer.width = side
        moveX.from = from.x; moveX.to = to.x
        moveY.from = from.y; moveY.to = to.y
        grow.from = from.side / side; grow.to = to.side / side
        flyer.x = from.x; flyer.y = from.y; flyer.scale = grow.from
        armed = true
        if (flyer.ready) launch()
        else patience.restart()
    }
    // It leaves once its picture is decoded (at once when it comes from the cache).
    function launch() {
        if (!armed) return
        armed = false
        hide(leaving)
        trip.start()
    }
    property Item leaving: null
    Timer { id: patience; interval: 120; onTriggered: travel.launch() }
    function go(piece, to) {
        awaited = null
        art = String(piece.source)
        origin = piece
        leaving = piece
        start(piece, spot(piece), { x: to.x, y: to.y, side: to.width }, to.width)
    }
    function back(sleeve) {
        const home = origin
        origin = null
        if (!home) return
        leaving = home
        awaited = null
        start(sleeve, spot(sleeve), spot(home), sleeve.width)
    }
    CoverPiece {
        id: flyer
        visible: travel.running && !travel.armed
        onReadyChanged: if (ready) travel.launch()
        height: width
        transformOrigin: Item.TopLeft
        decode: Theme.stage.sleeveMax * 0.75
        cornerRadius: Theme.stage.sleeveRadius
    }
    ParallelAnimation {
        id: trip
        XAnimator { id: moveX; target: flyer; duration: Math.max(1, Theme.stage.travel); easing.type: Easing.OutQuint }
        YAnimator { id: moveY; target: flyer; duration: Math.max(1, Theme.stage.travel); easing.type: Easing.InOutCubic }
        ScaleAnimator { id: grow; target: flyer; duration: Math.max(1, Theme.stage.travel); easing.type: Easing.InOutCubic }
        onFinished: { travel.hide(null); travel.landed() }
    }
}
