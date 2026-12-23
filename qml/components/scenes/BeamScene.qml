import QtQuick
import "../../theme"

// «Proyector»: a film projector burns behind the cover, in a dark room full of haze. Its lens looks
// out over the rim and throws a beam of fine threads, each with the colours of the strip of the art it
// crossed; every thread plays its own note, a beat opens the iris and a crest of light runs out.
// The pointer is where it aims: the lens rides round the rim toward it and the beam, heavier, follows.
//   slots -> slide (the art as light) -> air (volumetric beams, small) -> frame (lens, beam, floor, dust, film).
// Everything that moves is a uniform copied on Theme.v6.stepped() or on the pointer's own steps
// (LightPointer); at rest nothing repaints.
Scene {
    id: scene
    objectName: "beamScene"

    // ---- the room, in sides of the cover
    readonly property real floorGap: 0.10          // from the art down to the floor line
    readonly property real eyeHeight: 0.30         // the camera over that line
    readonly property real cameraFar: 3.4
    readonly property real lampFar: 1.35           // behind the art; nearer = wider beam
    readonly property int airWidth: 512            // widest the air is drawn, px
    readonly property int slideSize: 256
    readonly property int noiseSize: 256
    readonly property int wakeMs: 700
    readonly property int restMs: 1100

    property real wake: live ? 1 : 0
    Behavior on wake {
        enabled: Theme.interactionAllowed && Theme.motion.scale > 0
        NumberAnimation { duration: scene.live ? scene.wakeMs : scene.restMs; easing.type: Easing.InOutQuad }
    }

    property real stirred: 0                       // turns the pointer added to the drift of the haze
    readonly property real flow: Theme.v6.flow + stirred
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d spots: Qt.vector4d(0, 0, 0, 0)
    property vector4d low: Qt.vector4d(0, 0, 0, 0)
    property vector4d middle: Qt.vector4d(0, 0, 0, 0)
    property vector4d high: Qt.vector4d(0, 0, 0, 0)
    function notes(from) {                         // four steps of the spectrum, four bands each
        const b = Theme.v7.bands, k = Theme.v6.bandGain / 4
        const at = i => k * ((b[i] || 0) + (b[i + 1] || 0) + (b[i + 2] || 0) + (b[i + 3] || 0))
        return Qt.vector4d(at(from), at(from + 4), at(from + 8), at(from + 12))
    }
    property real lean: 0                          // the voice, slow enough to be the weight of a lamp
    Connections {
        target: Theme.v6
        enabled: scene.live
        function onStepped() {
            const v = Theme.v6
            scene.tones = v.tones
            scene.pulse = Qt.vector4d(v.swell, v.kick, v.bass, 0)
            scene.waves = v.waves
            scene.low = scene.notes(0)
            scene.middle = scene.notes(16)
            scene.high = scene.notes(32)
            scene.spots = v.spots
            scene.lean += (v.tones.y - scene.lean) * 0.04
        }
    }

    // ---- the projector: a lens that rides round the rim and a beam that follows it, both with weight
    readonly property var k: Theme.lights
    readonly property real u: Math.max(1, coverRect.width)
    readonly property point mid: Qt.point(coverRect.x + coverRect.width / 2, coverRect.y + coverRect.height / 2)
    readonly property real side: Math.max(-1, Math.min(1, (width / 2 - mid.x) / Math.max(1, width / 4)))
    // Where it looks when nobody moves it: over the side of the room with more air.
    readonly property int facing: side < -0.1 ? -1 : 1
    readonly property real homeSeat: facing * (k.seatMid + (k.seatSide - k.seatMid) * Math.abs(side))
    readonly property real homeAim: facing * (k.aimMid + (k.aimSide - k.aimMid) * Math.abs(side))
    property real seat: homeSeat                   // radians from the top, clockwise: where on the rim
    property real aim: homeAim                     // and where the beam goes
    property real throwAt: k.throwRest             // how far its picture is, sides of the cover
    property real iris: k.irisRest
    property real _seatV: 0
    property real _aimV: 0
    property real _irisV: 0
    property real held: 0                          // 0 on its own, 1 following the pointer
    readonly property point lens: lensAt(seat)
    onHomeSeatChanged: if (held === 0 && !live) seat = homeSeat
    onHomeAimChanged: if (held === 0 && !live) aim = homeAim
    function lensAt(turn) {
        const x = Math.sin(turn), y = -Math.cos(turn)
        const r = coverCorner > 0.48 * u ? 0.5 : Math.min(k.rimMost, 0.5 / Math.max(Math.abs(x), Math.abs(y)))
        return Qt.point(mid.x + x * u * (r + k.lensOut), mid.y + y * u * (r + k.lensOut))
    }
    function near(from, to) {                      // the short way round
        const d = (to - from) % (2 * Math.PI)
        return from + (d > Math.PI ? d - 2 * Math.PI : d < -Math.PI ? d + 2 * Math.PI : d)
    }
    function drive(dt) {
        if (dt <= 0) {                             // motion was switched off: back to the still frame
            seat = homeSeat; aim = homeAim; iris = k.irisRest; throwAt = k.throwRest
            _seatV = _aimV = _irisV = held = 0
            return
        }
        const v = Theme.v6
        const follow = pointer.here && (pointer.idle < k.patience || !live) || !live && held > 0.5 ? 1 : 0
        held += (follow - held) * (1 - Math.exp(-dt / (follow ? k.takeTau : k.leaveTau)))
        let toSeat = homeSeat + live * (k.swaySeat * Math.sin(6.2831853 * flow * 0.7))
        let toAim = homeAim + live * (k.swayAim * Math.sin(6.2831853 * flow * 1.1) + k.leanAim * facing * (lean - 0.4))
        let toThrow = k.throwRest
        if (held > 0.004) {
            const px = pointer.at.x - mid.x, py = pointer.at.y - mid.y, far = Math.hypot(px, py) / u
            // Under the cover are its title and its controls: the lens stays on the other three sides.
            let on = Math.atan2(px, -py)
            if (Math.abs(on) > k.seatMost)
                on = (Math.abs(px) < 0.3 * u ? Math.sign(seat) : Math.sign(px)) * k.seatMost
            const dx = pointer.at.x - lens.x, dy = pointer.at.y - lens.y, reach = Math.hypot(dx, dy) / u
            if (far > 0.12)
                toSeat += (on - toSeat) * held
            if (reach > 0.12 && far > 0.5)
                toAim += (near(toAim, Math.atan2(dx, -dy)) - toAim) * held
            toThrow += (Math.max(k.throwLeast, Math.min(k.throwMost, reach)) - toThrow) * held
        }
        _seatV += ((toSeat - seat) * k.seatTurn * k.seatTurn - 2 * k.seatRatio * k.seatTurn * _seatV) * dt
        seat += _seatV * dt
        _aimV += ((near(aim, toAim) - aim) * k.aimTurn * k.aimTurn - 2 * k.aimRatio * k.aimTurn * _aimV) * dt
        aim += _aimV * dt
        throwAt += (toThrow - throwAt) * (1 - Math.exp(-dt / k.throwTau))
        const wide = Math.min(1, k.irisRest + (live ? k.irisKick * v.kick + k.irisBass * v.bass : 0) + k.irisHeat * pointer.heat)
        _irisV += ((wide - iris) * k.irisTurn * k.irisTurn - 2 * k.irisRatio * k.irisTurn * _irisV) * dt
        iris += _irisV * dt
        stirred = (stirred + dt * k.stirFlow * pointer.heat) % 1000
        pointer.hold = !live && Math.abs(_aimV) + Math.abs(_seatV) + Math.abs(near(aim, toAim) - aim) > k.still
    }
    LightPointer {
        id: pointer
        anchors.fill: parent
        live: scene.live
        onStepped: dt => scene.drive(dt)
    }

    // ---- one cover to the next: two photographs of the art, crossed in the slide
    property real turn: 0
    property bool second: false
    property bool lit: false                       // the first cover is there from the start, not out of black
    Behavior on turn { enabled: scene.lit; NumberAnimation { duration: Theme.motion.coverFade; easing.type: Easing.InOutQuad } }
    onArtChanged: load()
    Component.onCompleted: if (!lit) load()        // the binding may have loaded it already
    function load() {
        if (!art)
            return
        const back = second ? photoA : photoB
        back.sourceItem = art
        back.scheduleUpdate()
        second = !second
        turn = second ? 1 : 0
        lit = true
    }
    onLiveChanged: {                               // the window may have dropped it while hidden
        const photo = second ? photoB : photoA
        if (live && photo.sourceItem)
            photo.scheduleUpdate()
    }
    ShaderEffectSource {
        id: photoA
        visible: false; live: false; mipmap: true; smooth: true
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }
    ShaderEffectSource {
        id: photoB
        visible: false; live: false; mipmap: true; smooth: true
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }

    ShaderEffect {
        id: noiseField
        width: scene.noiseSize; height: scene.noiseSize
        visible: false; blending: false
        fragmentShader: "shaders/beam_noise.frag.qsb"
    }
    ShaderEffectSource {
        id: noiseMap
        sourceItem: noiseField
        visible: false; live: false; smooth: true
        wrapMode: ShaderEffectSource.Repeat
        textureSize: Qt.size(scene.noiseSize, scene.noiseSize)
    }

    component Pass: ShaderEffect {
        readonly property var noise: noiseMap
        readonly property real flow: scene.flow
        readonly property real wake: scene.wake
        readonly property real dark: scene.dark
        readonly property real u: Math.max(1, scene.coverRect.width)
        readonly property real cx: scene.coverRect.x + scene.coverRect.width / 2
        readonly property real cy: scene.coverRect.y + scene.coverRect.height / 2
        readonly property real floorY: scene.coverRect.y + scene.coverRect.height + scene.floorGap * u
        readonly property real open: scene.wake * (0.08 * scene.pulse.z + 0.30 * scene.pulse.y + 0.14 * scene.pulse.x)
        readonly property vector4d cover: Qt.vector4d(scene.coverRect.x, scene.coverRect.y, scene.coverRect.width, scene.coverRect.height)
        readonly property vector4d room: Qt.vector4d(scene.width, scene.height, floorY, scene.coverCorner)
        // The light behind the art, opposite to where the lens aims: its shafts swing with the beam.
        readonly property vector4d lamp: Qt.vector4d(
            cx - u * ((0.16 + 0.30 * Math.abs(scene.side)) * Math.sin(scene.aim) + 0.10 * Math.sin(6.2831853 * flow * 0.31)),
            cy + u * (0.34 * Math.cos(scene.aim) - 0.06 - 0.08 * Math.cos(6.2831853 * flow * 0.23)),
            u * (scene.lampFar - 0.3 * (1 - Math.abs(scene.side))) * (1 - Math.min(0.55, open)), u * scene.cameraFar)
        readonly property vector4d cam: Qt.vector4d(cx - 0.05 * scene.side * u, floorY - scene.eyeHeight * u,
                                                    scene.presence, scene.turn)
        readonly property vector4d lens: Qt.vector4d(scene.lens.x, scene.lens.y, scene.aim, scene.iris)
        readonly property vector4d fan: Qt.vector4d(
            Math.max(Theme.lights.fanLeast, Theme.lights.fanMost - Theme.lights.fanNarrow * scene.throwAt) * (1 + Theme.lights.fanIris * (scene.iris - Theme.lights.irisRest)),
            0.75 + 0.35 * scene.wake * scene.pulse.x, pointer.heat, scene.throwAt * u)
        readonly property vector4d hand: Qt.vector4d(pointer.light.x, pointer.light.y, pointer.push.x, pointer.push.y)
        readonly property vector4d tones: scene.tones
        readonly property vector4d pulse: Qt.vector4d(scene.pulse.x * scene.wake, scene.pulse.y * scene.wake, scene.pulse.z * scene.wake, Screen.devicePixelRatio)
        readonly property vector4d low: scene.low
        readonly property vector4d middle: scene.middle
        readonly property vector4d high: scene.high
        readonly property vector4d waves: scene.waves
        readonly property vector4d spots: scene.spots
        readonly property vector4d quietA: scene.quietA
        readonly property vector4d quietB: scene.quietB
        readonly property vector4d quietC: scene.quietC
        readonly property real quietLum: scene.quietLum
        readonly property point airStep: Qt.point(1 / airMap.textureSize.width, 1 / airMap.textureSize.height)
        readonly property color colorA: scene.colorA
        readonly property color colorB: scene.colorB
        readonly property color pop: scene.pop
        readonly property color ground: scene.groundNow
        blending: false
    }
    property color colorA: Theme.trio.a
    property color colorB: Theme.trio.b
    property color pop: Theme.trio.pop
    property color groundNow: ground
    Behavior on colorA { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on colorB { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on pop { ColorAnimation { duration: Theme.motion.coverFade } }
    Behavior on groundNow { ColorAnimation { duration: Theme.motion.coverFade } }

    Pass {
        id: slidePass
        width: scene.slideSize; height: scene.slideSize
        visible: false
        readonly property var slotA: photoA
        readonly property var slotB: photoB
        fragmentShader: "shaders/beam_slide.frag.qsb"
    }
    ShaderEffectSource {
        id: slideMap
        sourceItem: slidePass
        visible: false; smooth: true; mipmap: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(scene.slideSize, scene.slideSize)
    }
    Pass {
        id: airPass
        width: scene.width; height: scene.height
        visible: false
        readonly property var slide: slideMap
        fragmentShader: "shaders/beam_air.frag.qsb"
    }
    ShaderEffectSource {
        id: airMap
        readonly property real shrink: Math.min(0.5, scene.airWidth / Math.max(1, scene.width))
        sourceItem: airPass
        visible: false; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(Math.max(1, Math.round(scene.width * shrink)), Math.max(1, Math.round(scene.height * shrink)))
    }
    Pass {
        id: cleanPass
        width: scene.width; height: scene.height
        visible: false
        readonly property var raw: airMap
        fragmentShader: "shaders/beam_clean.frag.qsb"
    }
    ShaderEffectSource {
        id: cleanMap
        mipmap: true
        sourceItem: cleanPass
        visible: false; smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: airMap.textureSize
    }
    Pass {
        anchors.fill: parent
        readonly property var slide: slideMap
        readonly property var air: cleanMap
        readonly property var slotA: photoA
        readonly property var slotB: photoB
        fragmentShader: "shaders/beam.frag.qsb"
    }
}
