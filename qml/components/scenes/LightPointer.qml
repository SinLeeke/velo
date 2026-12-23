import QtQuick
import "../../theme"

// The pointer as something that weighs, for the scenes made of light («Proyector», «Materia»).
//  - It only listens: a HoverHandler on the window's own item, so it also hears the pointer over the
//    lyrics and the controls, and never takes a click, a drag or the wheel from them.
//  - It steps with the music's clock while there is one and with its own while paused, and stops by
//    itself once all it pushed is still again (`busy` false): then nothing repaints.
//  - Off with Reducir movimiento, Modo rendimiento and the window hidden (Theme.motion.scale).
Item {
    id: root

    property bool live: false
    readonly property bool allowed: Theme.motion.scale > 0 && visible && Window.window !== null
    readonly property bool here: allowed && hover.hovered
    property bool busy: false
    property bool hold: false                    // the scene still moves something of its own: not yet
    property real idle: 1000                     // seconds since it last moved
    property point at: Qt.point(0, 0)            // where it is, in this item's px
    property vector2d light: Qt.vector2d(0, 0)   // two followers: a light one ...
    property vector2d heavy: Qt.vector2d(0, 0)   // ... and one that weighs; both overshoot and come back
    property vector2d push: Qt.vector2d(0, 0)    // how far it drags the air with it, px
    property real heat: 0                        // 0..1: how much it stirred the room lately
    property real near: 0                        // 0..1: it is in the room
    signal stepped(real dt)

    readonly property var k: Theme.lights
    property vector2d _lightV: Qt.vector2d(0, 0)
    property vector2d _heavyV: Qt.vector2d(0, 0)
    property vector2d _pushV: Qt.vector2d(0, 0)
    property point _last: Qt.point(0, 0)
    property bool _fresh: true                   // the next place it is seen at is no movement

    HoverHandler {
        id: hover
        parent: root.Window.contentItem
        enabled: root.allowed
        onHoveredChanged: {
            root._fresh = root._fresh || !hovered
            root.wake()
        }
        onPointChanged: if (hovered) {
            const p = root.mapFromItem(null, point.scenePosition.x, point.scenePosition.y)
            if (p.x === root.at.x && p.y === root.at.y)
                return
            root.at = p
            if (root._fresh) {
                root._fresh = false
                root._last = p
                if (root.near < 0.02)            // it comes in: nothing flies across the window to meet it
                    root.light = root.heavy = Qt.vector2d(p.x, p.y)
            }
            root.idle = 0
            root.wake()
        }
    }
    onAllowedChanged: if (!allowed) {
        busy = false
        heat = near = 0
        push = _pushV = _lightV = _heavyV = Qt.vector2d(0, 0)
        _fresh = true
        stepped(0)
    }
    function wake() { if (allowed) busy = true }

    Connections {
        target: Theme.v6
        enabled: root.live && root.allowed
        function onStepped() { root.step(Math.min(0.05, Theme.v6.clock.frameTime)) }
    }
    FrameAnimation {
        running: root.allowed && root.busy && !(root.live && Theme.v6.clock.running)
        onTriggered: root.step(Math.min(0.05, frameTime))
    }

    // A spring of `turn` rad/s and damping ratio `ratio`, one step.
    function pull(value, speed, target, turn, ratio, dt) {
        const v = speed.plus(target.minus(value).times(turn * turn).minus(speed.times(2 * ratio * turn)).times(dt))
        return { v: v, x: value.plus(v.times(dt)) }
    }
    function step(dt) {
        if (dt <= 0)
            return
        const target = Qt.vector2d(at.x, at.y)
        const speed = here ? Qt.vector2d(at.x - _last.x, at.y - _last.y).times(1 / dt) : Qt.vector2d(0, 0)
        _last = at
        idle += dt
        near += ((here ? 1 : 0) - near) * (1 - Math.exp(-dt / k.nearTau))
        const fast = Math.min(1, speed.length() / k.fastAt)
        heat = Math.max(heat * Math.exp(-dt / k.heatTau), heat + (fast - heat) * (1 - Math.exp(-dt / k.heatRise)))
        let s = pull(light, _lightV, target, k.lightTurn, k.lightRatio, dt)
        light = s.x; _lightV = s.v
        s = pull(heavy, _heavyV, target, k.heavyTurn, k.heavyRatio, dt)
        heavy = s.x; _heavyV = s.v
        let shove = speed.times(k.shove)
        if (shove.length() > k.shoveMost)
            shove = shove.times(k.shoveMost / shove.length())
        s = pull(push, _pushV, shove, k.pushTurn, k.pushRatio, dt)
        push = s.x; _pushV = s.v
        if (heat < k.still && Math.abs(near - (here ? 1 : 0)) < k.still && push.length() + _pushV.length() * 0.1 < 1
                && heavy.minus(target).length() < 1.2 && _heavyV.length() < 9 && _lightV.length() < 9 && !hold) {
            heat = 0
            near = here ? 1 : 0
            push = _pushV = _lightV = _heavyV = Qt.vector2d(0, 0)
            light = heavy = target
            busy = false
        }
        stepped(dt)
    }
}
