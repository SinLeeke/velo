import QtQuick
import "../../theme"

// «Materia»: the cover crystallises. A crown of long quartz grows from under its rim, each crystal
// with a piece of the picture inside, lit from its foot by what escapes from behind; more of it closes
// the room like a geode. shaders/matter.vert places them, matter.frag is the quartz, matter_spark.frag
// the stars at their tips and the splinters of each beat.
//  - Music: the light climbs inside each one as high as its part is loud (the long ones hear the bass,
//    the middle ones the voice, the small the treble); a beat shoots out those it strikes and runs
//    along them in the colour that stands out; the treble leaps from tip to tip.
//  - Pointer (LightPointer): a magnet. They turn to it like filings, light up near it and ring like glass
//    when it brushes them. It also wakes them while paused, and they come to rest by themselves.
//  - A new song: they draw back under the cover and grow again out of the new one.
GlassWorld {
    id: world
    objectName: "matterScene"

    readonly property int shards: 102
    readonly property int splinters: 54          // as in matter.vert
    readonly property var k: Theme.lights

    // ---- growth
    property real growth: 0
    property bool grown: false
    onPrintedChanged: if (printed && !grown) grow()
    onNowChanged: if (grown) grow()
    Timer { interval: world.k.growAnyway; running: !world.grown; onTriggered: world.grow() }     // there may be no cover at all
    function grow() {
        const first = !grown
        grown = true
        regrow.stop()
        if (Theme.motion.scale <= 0 || !visible) {
            growth = 1
            return
        }
        retreat.duration = first ? 0 : k.retreatMs
        regrow.start()
    }
    SequentialAnimation {
        id: regrow
        NumberAnimation { id: retreat; target: world; property: "growth"; to: 0; easing.type: Easing.InCubic }
        NumberAnimation { target: world; property: "growth"; to: 1; duration: world.k.growMs; easing.type: Easing.Linear }
    }

    // ---- the pointer
    property vector4d hand: Qt.vector4d(-1e4, -1e4, -1e4, -1e4)
    property vector4d touchA: Qt.vector4d(0, 0, 9, 0)      // x, y, age in seconds, strength
    property vector4d touchB: Qt.vector4d(0, 0, 9, 0)
    property vector4d touchC: Qt.vector4d(0, 0, 9, 0)
    property int _slot: 0
    property point _touched: Qt.point(-1e4, -1e4)
    function aged(t, dt) { return t.w <= 0 ? t : Qt.vector4d(t.x, t.y, t.z + dt, t.z + dt > k.ringLife ? 0 : t.w) }
    function feel(dt) {
        hand = Qt.vector4d(pointer.light.x, pointer.light.y, pointer.heavy.x, pointer.heavy.y)
        if (dt <= 0) {
            touchA = touchB = touchC = Qt.vector4d(0, 0, 9, 0)
            return
        }
        touchA = aged(touchA, dt); touchB = aged(touchB, dt); touchC = aged(touchC, dt)
        const gone = Math.hypot(pointer.at.x - _touched.x, pointer.at.y - _touched.y)
        if (pointer.here && pointer.idle < 0.05 && gone > k.touchEvery * coverRect.width) {
            _touched = pointer.at
            const t = Qt.vector4d(pointer.at.x, pointer.at.y, 0, Math.max(k.touchLeast, pointer.heat))
            if (_slot === 0) touchA = t
            else if (_slot === 1) touchB = t
            else touchC = t
            _slot = (_slot + 1) % 3
        }
        roam = (roam + dt * k.stirRoam * pointer.heat) % 64
        flow = (flow + dt * k.stirFlow * pointer.heat) % 1000
    }
    LightPointer {
        id: pointer
        anchors.fill: parent
        live: world.live
        onStepped: dt => world.feel(dt)
    }

    component Quartz: GlassPass {
        scene: world
        readonly property vector4d hand: world.hand
        readonly property vector4d feel: Qt.vector4d(pointer.near, pointer.heat, world.growth, 0)
        readonly property vector4d touchA: world.touchA
        readonly property vector4d touchB: world.touchB
        readonly property vector4d touchC: world.touchC
    }
    Quartz {
        id: light
        readonly property Item sea: world.now    // not read at this stage
        vertexShader: Qt.resolvedUrl("shaders/matter_room.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter_room.frag.qsb")
    }
    ShaderEffectSource {
        id: lightPrint
        visible: false
        sourceItem: light
        hideSource: true
        smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.ceil(world.width / world.seaScale)), Math.max(1, Math.ceil(world.height / world.seaScale)))
    }
    Quartz {
        stage: 1
        readonly property Item sea: lightPrint
        vertexShader: Qt.resolvedUrl("shaders/matter_room.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter_room.frag.qsb")
    }
    Quartz {
        shards: world.shards
        readonly property Item sea: lightPrint
        mesh: GridMesh { resolution: Qt.size(1, 4 * world.shards - 1) }
        vertexShader: Qt.resolvedUrl("shaders/matter.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter.frag.qsb")
    }
    Quartz {
        stage: 2
        shards: world.shards
        mesh: GridMesh { resolution: Qt.size(1, 4 * (world.shards + world.splinters) - 1) }
        vertexShader: Qt.resolvedUrl("shaders/matter.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/matter_spark.frag.qsb")
    }
}
