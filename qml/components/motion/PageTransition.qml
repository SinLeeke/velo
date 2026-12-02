import QtQuick
import "../../theme"

Item {
    id: host
    property Item item: null
    property int direction: 1
    readonly property bool entering: arrive.running
    readonly property bool moving: depart.running || entering
    readonly property bool motionAllowed: Theme.p5b.move
    property var shifts: []
    signal swapRequested()
    signal settled()

    function begin(sign) {
        clearCascade()
        arrive.stop()
        if (motionAllowed && item) {
            // An exit in the same direction can deliver the latest request at its original deadline.
            if (depart.running && direction === sign) return
            depart.stop()
            direction = sign
            depart.start()
        } else {
            swapRequested()
            settle()
        }
    }

    function settle() {
        clearCascade()
        x = 0
        scale = 1
        opacity = 1
        settled()
    }

    onMotionAllowedChanged: {
        if (motionAllowed || !moving) return
        const needsSwap = depart.running
        depart.stop()
        arrive.stop()
        if (needsSwap) swapRequested()
        settle()
    }

    ParallelAnimation {
        id: depart
        NumberAnimation { target: host; property: "opacity"; to: 0; duration: Theme.pageTransition.exitMs; easing.type: Easing.InQuad }
        NumberAnimation { target: host; property: "x"; to: -host.direction * Theme.pageTransition.travel; duration: Theme.pageTransition.exitMs; easing.type: Easing.InQuad }
        NumberAnimation { target: host; property: "scale"; to: Theme.pageTransition.exitScale; duration: Theme.pageTransition.exitMs }
        onFinished: {
            // Swap shared backend models only after the old pixels have disappeared.
            host.swapRequested()
            host.x = host.direction * Theme.pageTransition.travel
            arrive.start()
        }
    }
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: host; property: "opacity"; to: 1; duration: Theme.pageTransition.enterMs; easing.type: Easing.OutCubic }
        NumberAnimation { target: host; property: "scale"; to: 1; duration: Theme.pageTransition.enterMs; easing.type: Easing.OutCubic }
        NumberAnimation {
            target: host; property: "x"; to: 0; duration: Theme.pageTransition.enterMs
            easing.type: Easing.OutBack; easing.overshoot: Theme.pageTransition.overshoot
        }
        onFinished: host.settle()
    }

    // A cached view has already played its populate transition. Add a temporary translation
    // to the visible rows/sections, preserving each delegate's own transforms and bindings.
    function revealVisible(view) {
        if (!view || !entering || shifts.length) return
        const rows = []
        function consider(item) {
            if (!item.visible || item.width <= 0 || item.height <= 0) return
            const p = item.mapToItem(view, 0, 0)
            if (p.y < view.height && p.y + item.height > 0 && p.x < view.width && p.x + item.width > 0)
                rows.push({ item: item, x: p.x, y: p.y })
        }
        for (const child of view.contentItem.children) {
            if (!(view instanceof ListView) && !(view instanceof GridView) && child instanceof Column) {
                for (const section of child.children) consider(section)
            } else consider(child)
        }
        rows.sort((a, b) => a.y - b.y || a.x - b.x)
        for (let i = 0; i < Math.min(rows.length, Theme.pageTransition.cascadeLimit); ++i) {
            const shift = shiftComponent.createObject(host, { order: i })
            rows[i].item.transform.push(shift)
            shifts.push(shift)
            shift.reveal.start()
        }
    }
    function clearCascade() {
        for (const shift of shifts) {
            shift.reveal.stop()
            shift.y = 0
            shift.destroy()
        }
        shifts = []
    }
    Component {
        id: shiftComponent
        Translate {
            id: offset
            required property int order
            y: Theme.pageTransition.cascadeRise
            property SequentialAnimation reveal: SequentialAnimation {
                PauseAnimation { duration: offset.order * Theme.pageTransition.cascadeStep }
                NumberAnimation { target: offset; property: "y"; to: 0; duration: Theme.motion.instant; easing.type: Easing.OutCubic }
            }
        }
    }
}
