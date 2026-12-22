import QtQuick
import "../../theme"

// «Fluido»: ink and liquid light. A small fluid simulation on the GPU: the cover breathes ink out,
// stained with the colour the art has at each point of its outline; every beat pushes a plume out
// of it and lays a glowing thread that the plume folds. It travels, curls and mixes until it fills
// the room, and fluid.frag lights it as a thick, wet liquid the cover floats on.
//
// Per step (on the music's clock, Theme.v6.stepped):
//   room:  the slow currents and the masses the ink fades towards            (flowGrid)
//   water: force → press ×3 → project: speed, vorticity, pressure            (flowGrid)
//   ink:   carried by the water: two pigments, heat of the hits, light       (inkGrid)
//   skin:  its relief                                                        (inkGrid)
// Every layer is a ShaderEffectSource that draws only when asked (live: false): without steps
// nothing is drawn again and the last frame stays as a still. `recursive` keeps each one's last
// picture readable while the next is drawn.
Scene {
    id: scene

    // The grids are fixed (the picture stretches a hair with the window): resizing keeps the ink.
    readonly property size flowGrid: Qt.size(192, 120)
    readonly property size inkGrid: Qt.size(864, 540)
    readonly property real stepMin: 0.0115         // s: 60 and 75 Hz step every frame, 120 and 144 every other
    readonly property real stepMax: 0.034          // s: a late frame does not tear the water
    readonly property real settleTime: 2.2         // s to come to rest when the music stops ...
    readonly property real wakeTime: 0.7           // ... and to flow again
    readonly property real floodTime: 1.6          // s a new cover takes to spill over the last one
    readonly property real stirMax: 1.4            // heights/s the pointer can push at
    // The host's bound, worked out on greys for the faintest text. By night a saturated ink needs a
    // hair more; by day the colour of the controls (trio.pop) wants a brighter ground than the text.
    readonly property real textLum: quietLum * (dark > 0.5 ? 0.95 : 1.55)
    // The window's own buttons and the way back live in this corner, outside the host's zones.
    readonly property vector4d nook: Qt.vector4d(0, 0, Theme.space.lg + Theme.size.iconButton,
                                                 Theme.size.titleBar + Theme.size.iconButton - Theme.space.sm)

    // ---- places, in heights of the room (fluid.glsl)
    readonly property real aspect: height > 0 ? width / height : 1
    readonly property real corner: Math.max(0.001, Math.min(coverCorner, coverRect.width / 2)) / Math.max(1, height)
    readonly property vector4d cover: inHeights(Qt.vector4d(coverRect.x, coverRect.y, coverRect.width, coverRect.height))
    function inHeights(z) {
        const k = 1 / Math.max(1, height)
        return z.z > 0 ? Qt.vector4d((z.x + z.z / 2) * k, (z.y + z.w / 2) * k, z.z / 2 * k, z.w / 2 * k)
                       : Qt.vector4d(0, 0, 0, 0)
    }

    // ---- what the shaders hear, copied per step: Theme.v6 drops to 0 the moment the music stops,
    // and the liquid must come to rest from where it was.
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d spots: Qt.vector4d(0, 0, 0, 0)
    property vector4d stir: Qt.vector4d(0, 0, 0, 0)     // pointer: place and speed
    property vector4d drag: Qt.vector4d(0, 0, 0, 0)     // speed of the cover xy, pointer z, flood w
    property real spin: 0.21
    property real dt: 0
    property real still: 1
    property real seed: 1
    property real tick: 0

    // ---- colours. A new cover's spread from it with the ink it spills (`sweep` 0..1: how far the
    // new ones got; the old ones are still beyond). Paused, they just crossfade.
    property color tintA: Theme.trio.a
    property color tintB: Theme.trio.b
    property color tintPop: Theme.trio.pop
    property color lastA: tintA
    property color lastB: tintB
    property color lastPop: tintPop
    property real sweep: 1
    property bool spreads: false
    property bool byNight: Theme.dark
    readonly property var trio: Theme.trio
    // One palette arrives as several changes, and so does a layout: both wait for the event loop
    // (timers and not Qt.callLater, which would still call a scene that is being taken away).
    onTrioChanged: recolorSoon.restart()
    Timer { id: recolorSoon; interval: 0; onTriggered: scene.recolor() }
    Timer { id: pourSoon; interval: 0; onTriggered: scene.pour() }
    function recolor() {
        const a = Theme.trio.a, b = Theme.trio.b, pop = Theme.trio.pop
        if (Qt.colorEqual(a, tintA) && Qt.colorEqual(b, tintB) && Qt.colorEqual(pop, tintPop))
            return
        const fades = visible && Theme.motion.coverFade > 0 && byNight === Theme.dark
        byNight = Theme.dark
        if (sweep > 0.5 || !fades) {
            lastA = fades ? tintA : a
            lastB = fades ? tintB : b
            lastPop = fades ? tintPop : pop
        }
        tintA = a
        tintB = b
        tintPop = pop
        spreads = live
        if (fades)
            spreading.restart()
        else
            sweep = 1
        repour()
    }
    NumberAnimation {
        id: spreading
        target: scene
        property: "sweep"
        from: 0
        to: 1
        duration: Theme.motion.coverFade * (scene.spreads ? 2.2 : 1)
        easing.type: scene.spreads ? Easing.OutQuad : Easing.InOutQuad   // the front slows down as it opens
    }

    // ---- the clock
    property real pending: 0
    property real flood: 0
    property bool poured: false          // the room has been drawn from `seed` and can start flowing
    property point lastCover: Qt.point(cover.x, cover.y)
    property point lastPointer: Qt.point(-1, -1)

    Connections {
        target: Theme.v6
        enabled: scene.live
        function onStepped() {
            const v = Theme.v6, seconds = v.clock.frameTime
            scene.tones = v.tones
            scene.pulse = Qt.vector4d(v.swell, v.kick, v.bass, v.flowSpeed)
            scene.waves = v.waves
            scene.spots = v.spots
            scene.spin = v.flow
            scene.still = Math.max(0, scene.still - seconds / scene.wakeTime)
            scene.advance(seconds)
        }
    }
    // The music stopped: the liquid thickens, comes to rest and this clock stops with it.
    FrameAnimation {
        objectName: "fluidSettle"
        running: !scene.live && scene.still < 1 && scene.visible && Theme.motion.scale > 0
        onTriggered: {
            const fade = Math.exp(-frameTime / 0.35), a = scene.tones, b = scene.pulse, w = scene.waves
            const age = frameTime / Theme.v6.waveLife
            scene.tones = a.times(fade)
            scene.pulse = b.times(fade)
            scene.waves = Qt.vector4d(Math.min(1, w.x + age), Math.min(1, w.y + age), Math.min(1, w.z + age), 1)
            scene.still = Math.min(1, scene.still + frameTime / scene.settleTime)
            scene.advance(frameTime)
        }
    }
    function advance(seconds) {
        pending += Math.max(0.004, seconds)
        if (pending < stepMin)
            return
        dt = Math.min(stepMax, pending)
        pending = 0
        if (seed > 0 && poured)
            seed = 0
        flood = Math.max(0, flood - dt / floodTime)
        const p = pointer.point.position, k = 1 / Math.max(1, height)
        const at = Qt.point(p.x * k, p.y * k), stirred = pointer.hovered && lastPointer.x >= 0
        const push = v => Math.max(-stirMax, Math.min(stirMax, v / dt))
        stir = Qt.vector4d(at.x, at.y, stirred ? push(at.x - lastPointer.x) : 0, stirred ? push(at.y - lastPointer.y) : 0)
        lastPointer = pointer.hovered ? at : Qt.point(-1, -1)
        drag = Qt.vector4d(push(cover.x - lastCover.x), push(cover.y - lastCover.y),
                           Math.min(1, 4 * Math.hypot(stir.z, stir.w)), flood)
        lastCover = Qt.point(cover.x, cover.y)
        redraw()
    }
    function redraw() {
        tick = 1 - tick
        for (const layer of [roomLayer, forceLayer, press1, press2, press3, waterLayer, inkLayer, skinLayer])
            layer.scheduleUpdate()
    }
    HoverHandler { id: pointer; enabled: scene.live }

    // Pours the room at once, as if it had been flowing: the first picture, and the only one
    // while nothing moves (paused, Reducir movimiento). Until it flows it follows its cover.
    function pour() {
        if (seed <= 0)
            return
        poured = false
        lastCover = Qt.point(cover.x, cover.y)
        redraw()
    }
    function repour() { if (seed > 0) pourSoon.restart() }
    onCoverChanged: repour()
    onAspectChanged: repour()
    Component.onCompleted: {
        // Held, not bound: when recolor() looks they must still be the last cover's.
        tintA = lastA = Theme.trio.a
        tintB = lastB = Theme.trio.b
        tintPop = lastPop = Theme.trio.pop
        byNight = Theme.dark
        pour()
    }
    // A new cover spills over what the last one left. Between two covers the images may be
    // missing for a moment: the shaders keep the last ones at hand and `hasArt` says so.
    property Item heldArt: null
    property Item heldBlur: null
    onArtChanged: if (art) {
        if (live && heldArt)
            flood = 1
        heldArt = art
    }
    onBlurChanged: {
        if (blur)
            heldBlur = blur
        repour()
    }

    component Layer: ShaderEffectSource {
        live: false
        recursive: true
        visible: false
        hideSource: true
        format: ShaderEffectSource.RGBA16F
        textureSize: scene.flowGrid
    }
    component Pass: ShaderEffect {
        property real tick: scene.tick
        property size flowCell: Qt.size(1 / scene.flowGrid.width, 1 / scene.flowGrid.height)
        property size inkCell: Qt.size(1 / scene.inkGrid.width, 1 / scene.inkGrid.height)
        width: scene.flowGrid.width
        height: scene.flowGrid.height
        blending: false
        visible: false
    }
    component Step: Pass {
        property real dt: scene.dt
        property real spin: scene.spin
        property real aspect: scene.aspect
        property real corner: scene.corner
        property real still: scene.still
        property real seed: scene.seed
        property real hasArt: scene.blur ? 1 : 0
        property vector4d cover: scene.cover
        property vector4d tones: scene.tones
        property vector4d pulse: scene.pulse
        property vector4d waves: scene.waves
        property vector4d spots: scene.spots
        property vector4d stir: scene.stir
        property vector4d drag: scene.drag
        property vector4d calmA: scene.inHeights(scene.quietA)
        property vector4d calmB: scene.inHeights(scene.quietB)
        property vector4d calmC: scene.inHeights(scene.quietC)
        property color tintA: scene.tintA
        property color tintB: scene.tintB
        vertexShader: Qt.resolvedUrl("shaders/fluid_step.vert.qsb")
    }
    component Press: Pass {
        property real first: 0
        property Item waterMap: null
        fragmentShader: Qt.resolvedUrl("shaders/fluid_press.frag.qsb")
    }

    Step { id: currents; fragmentShader: Qt.resolvedUrl("shaders/fluid_room.frag.qsb") }
    Layer { id: roomLayer; sourceItem: currents }
    Step {
        id: force
        property Item flowMap: waterLayer
        fragmentShader: Qt.resolvedUrl("shaders/fluid_force.frag.qsb")
    }
    Layer { id: forceLayer; sourceItem: force }
    Press { id: pressA; first: 1; waterMap: forceLayer }
    Layer { id: press1; sourceItem: pressA }
    Press { id: pressB; waterMap: press1 }
    Layer { id: press2; sourceItem: pressB }
    Press { id: pressC; waterMap: press2 }
    Layer { id: press3; sourceItem: pressC }
    Pass { id: project; property Item waterMap: press3; fragmentShader: Qt.resolvedUrl("shaders/fluid_project.frag.qsb") }
    Layer { id: waterLayer; sourceItem: project }
    Step {
        id: pigment
        width: scene.inkGrid.width
        height: scene.inkGrid.height
        property Item flowMap: waterLayer
        property Item inkMap: inkLayer
        property Item roomMap: roomLayer
        property Item blur: scene.heldBlur
        fragmentShader: Qt.resolvedUrl("shaders/fluid_ink.frag.qsb")
    }
    Layer {
        id: inkLayer
        objectName: "fluidInk"
        sourceItem: pigment
        textureSize: scene.inkGrid
        onScheduledUpdateCompleted: scene.poured = true
    }
    Pass {
        id: relief
        width: scene.inkGrid.width
        height: scene.inkGrid.height
        property Item inkMap: inkLayer
        property Item skinMap: skinLayer
        fragmentShader: Qt.resolvedUrl("shaders/fluid_skin.frag.qsb")
    }
    Layer { id: skinLayer; sourceItem: relief; textureSize: scene.inkGrid }

    ShaderEffect {
        objectName: "fluidFace"
        anchors.fill: parent
        property Item inkMap: inkLayer
        property Item skinMap: skinLayer
        property Item art: scene.heldArt
        property real aspect: scene.aspect
        property real corner: scene.corner
        property real dark: scene.dark
        property real quietLum: scene.textLum
        property real hasArt: scene.artReady && scene.art ? 1 : 0
        property real unit: Screen.devicePixelRatio
        property size inkCell: Qt.size(1 / scene.inkGrid.width, 1 / scene.inkGrid.height)
        property size roomSize: Qt.size(width, height)
        property vector4d cover: scene.cover
        property vector4d quietA: scene.quietA
        property vector4d quietB: scene.quietB
        // Up to the window's edge: its buttons may be there too.
        property vector4d quietC: scene.quietC.z > 0 ? Qt.vector4d(scene.quietC.x, 0, width - scene.quietC.x, scene.quietC.y + scene.quietC.w)
                                                     : scene.quietC
        property vector4d quietD: scene.nook
        property vector4d tones: scene.tones
        property vector4d pulse: scene.pulse
        property color tintA: scene.tintA
        property color tintB: scene.tintB
        property color tintPop: scene.tintPop
        property color lastA: scene.lastA
        property color lastB: scene.lastB
        property color lastPop: scene.lastPop
        property real sweep: scene.sweep
        property real spreads: scene.spreads ? 1 : 0
        property color ground: scene.ground
        vertexShader: Qt.resolvedUrl("shaders/fluid.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/fluid.frag.qsb")
    }
}
