import QtQuick
import "../../theme"
import "../../theme/trio.js" as Trio
import "bubbles.js" as Bubbles

// «Cristal»: the sound leaves the cover as liquid glass that one can touch. Seven masses with weight
// (bubbles.js) roam round it in front of a sea of light with the cover's colours, which they bend
// (shaders/glass_body.frag); each is dyed with a colour of the song, and where two melt the dyes mix.
//  - Music: the bass swells them, the voice stretches them, a beat pushes those near where it strikes,
//    the treble runs along their edges in the colour that stands out.
//  - Pointer: it parts and drags what it crosses, cuts the necks when it goes fast, and carries a lamp.
//    Pressed on a mass it takes it: drag, throw, join it to another, pull until it snaps, shake it
//    apart. Held on an empty spot it calls them. Both handlers are passive and under everything, so a
//    control, the lyrics or the window's own drag never lose an event; the host asks `grabbed` before
//    it takes a press for a click on the background.
//  - In pause the pointer wakes it; left alone it thickens to a stop (Theme.bubbles.restAfter + restIn)
//    and nothing is drawn again. Without motion the pointer does nothing.
GlassWorld {
    id: scene
    objectName: "glassScene"

    readonly property var feel: Theme.bubbles.feel
    readonly property bool mayMove: visible && Theme.interactionAllowed && Theme.motion.scale > 0
    property bool awake: false                  // the pointer has stirred it, and it has not come to rest yet
    property real idle: 0                       // s since the last reason to move
    property real lived: 0                      // s of motion since it was laid out
    readonly property bool moving: mayMove && (live || awake)
    property bool grabbed: false                // a mass is, or was in this same press, in the hand
    property int over: -1                       // the mass under the pointer
    readonly property var glass: Bubbles.make()

    // ---- what the shaders read
    property matrix4x4 atA
    property matrix4x4 atB
    property matrix4x4 atC
    property matrix4x4 atD
    property matrix4x4 asA
    property matrix4x4 asB
    property matrix4x4 asC
    property matrix4x4 asD
    property vector4d hand: Qt.vector4d(0, 0, 0, 0)
    property vector4d ring: Qt.vector4d(0, 0, 1, 0)
    // How little colour the cover has: a grey room is told by its light and shadow instead.
    readonly property real plain: 1 - Math.max(0, Math.min(1, (Math.max(Trio.lch(inkA).c, Trio.lch(inkB).c) - 0.02) / 0.05))

    // Functions, not properties: while the cover's rect is changing a binding may still be the old one.
    function half() { return Math.max(1, coverRect.width / 2) }
    function midX() { return coverRect.x + coverRect.width / 2 }
    function midY() { return coverRect.y + coverRect.height / 2 }
    // The room in the units of bubbles.js.
    function room(thick) {
        const w = wake
        return { left: -midX() / half(), right: (width - midX()) / half(), top: -midY() / half(), bottom: (height - midY()) / half(),
                 lean: Math.max(-0.6, Math.min(0.6, (width - 2 * midX()) / Math.max(1, width))), round: coverCorner > 0.8 * half(),
                 roam: roam, flow: flow, wake: w, jelly: music.x * w, voice: music.y * w, waves: waves, spots: spots, thick: thick }
    }
    function publish() {
        const m = Bubbles.pack(glass, midX(), midY(), half()), r = glass.ring
        atA = m.at[0]; atB = m.at[1]; atC = m.at[2]; atD = m.at[3]
        asA = m.as[0]; asB = m.as[1]; asC = m.as[2]; asD = m.as[3]
        ring = Qt.vector4d(midX() + r.x * half(), midY() + r.y * half(), r.age, r.amp)
    }
    // The room changed its shape. Still, it is laid out again; else the masses find their way.
    function relay() {
        if (coverRect.width <= 0 || width <= 0)
            return
        if (mayMove && glass.placed && lived > 0.6)      // before that the view is still finding its own layout
            poke()
        else
            Bubbles.place(glass, room(0), feel)
        if (!moving)
            publish()
    }
    onCoverRectChanged: relay()
    onWidthChanged: relay()
    onHeightChanged: relay()
    onLiveChanged: if (!live) poke()
    onMayMoveChanged: if (!mayMove) { awake = false; letGo() }
    Component.onCompleted: relay()

    function poke() {
        if (!mayMove)
            return
        idle = 0
        awake = true
    }
    FrameAnimation {
        running: scene.moving
        onTriggered: scene.tick(Math.min(0.05, frameTime))
    }
    function tick(dt) {
        const t = Theme.bubbles
        lived += dt
        idle = live || finger.active ? 0 : idle + dt
        const calm = Math.max(0, Math.min(1, (idle - t.restAfter) / t.restIn))
        const h = glass.hand, here = pointerOn ? 1 : 0
        h.on = pointerOn
        h.x = (pointer.x - midX()) / half()
        h.y = (pointer.y - midY()) / half()
        h.down = finger.active
        Bubbles.step(glass, dt * (1 - calm * calm), room(5 * calm), feel)
        const k = 1 - Math.exp(-dt / t.handTau)
        hand = Qt.vector4d(pointer.x, pointer.y, hand.z + (here - hand.z) * k, hand.w + ((finger.active ? 1 : 0) - hand.w) * k)
        publish()
        over = pointerOn ? Bubbles.pick(glass, h.x, h.y, 0.06) : -1
        if (!live && idle >= t.restAfter + t.restIn)
            awake = false
    }

    // ---- the pointer
    property point pointer: Qt.point(0, 0)
    readonly property bool pointerOn: mayMove && (finger.active || air.hovered)
    onPointerOnChanged: { if (pointerOn) hand = Qt.vector4d(pointer.x, pointer.y, hand.z, hand.w); poke() }
    function aim(at) {
        const p = scene.mapFromItem(null, at.x, at.y)
        if (p.x === pointer.x && p.y === pointer.y)
            return
        pointer = p
        poke()
    }
    // Over the whole window, lyrics and controls included: it only looks. It has to hang from an
    // ancestor of them all, because only one item under the pointer is hovered, and its ancestors.
    HoverHandler {
        id: air
        parent: scene.Window.contentItem ?? scene
        enabled: scene.mayMove
        onPointChanged: scene.aim(point.scenePosition)
    }
    Component.onDestruction: air.parent = scene
    // A press reaches it only where no control or text took it.
    PointHandler {
        id: finger
        acceptedButtons: Qt.LeftButton
        enabled: scene.mayMove
        onActiveChanged: active ? scene.seize() : scene.letGo()
        onPointChanged: if (active) scene.aim(point.scenePosition)
    }
    HoverHandler {
        enabled: scene.mayMove
        cursorShape: scene.grabbed && finger.active ? Qt.ClosedHandCursor : scene.over >= 0 ? Qt.OpenHandCursor : Qt.ArrowCursor
    }
    function seize() {
        aim(finger.point.scenePosition)
        poke()
        grabbed = Bubbles.grab(glass, (pointer.x - midX()) / half(), (pointer.y - midY()) / half())
    }
    function letGo() {
        Bubbles.release(glass, feel)
        poke()
        letGoSoon.restart()
    }
    // After the release has gone through everyone: the host still asks about this press.
    Timer { id: letGoSoon; interval: 0; onTriggered: if (!finger.active) scene.grabbed = false }

    BubblePass {
        id: seaPass
        scene: scene
        blending: false                          // alpha is a distance here
        fragmentShader: Qt.resolvedUrl("shaders/glass_sea.frag.qsb")
    }
    // A source of its own, not `layer`: on a hidden item the layer sometimes stayed black.
    ShaderEffectSource {
        id: seaPrint
        visible: false
        sourceItem: seaPass
        hideSource: true
        smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.ceil(scene.width / scene.seaScale)), Math.max(1, Math.ceil(scene.height / scene.seaScale)))
    }
    BubblePass {
        scene: scene
        readonly property Item sea: seaPrint
        fragmentShader: Qt.resolvedUrl("shaders/glass_body.frag.qsb")
    }
}
