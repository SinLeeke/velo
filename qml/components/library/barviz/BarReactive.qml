import QtQuick
import Velo.Backend as Backend
import "../../../theme"
import "barmodes.js" as BarModes

// The player bar's reactives: the music as light inside the bar's glass, born on the rail of the
// progress. One quad per mode (shaders/<mode>.frag) over a small memory on the GPU (state.frag:
// levels, thrown crests, waves), so nothing is worked out per frame in JS beyond copying uniforms.
//
// It knows nothing of its host: fill the pane with it, under the controls, and say where the rail
// is. It cuts itself to the pane's rounded shape, stays near its foot when the pane grows, and
// keeps the ink over it readable (`inkLeft`, `inkRight`: where the texts end and the tools begin).
//
// It draws only while music sounds. When it stops, the light settles for a moment and stays as a
// still; Reducir movimiento and Modo rendimiento show that still from the start; «off» is nothing.
Item {
    id: root

    property string mode: "off"
    property bool active: true                  // false: not even the still
    property real radius: Theme.glass.radiusLg
    property real railX: Theme.barViz.railInset
    property real railWidth: width - 2 * railX
    property real railY: height - Theme.barViz.railFoot
    property real progress: 0                   // 0..1
    property real inkLeft: 0
    property real inkRight: width
    // A sample that plays its own music (Ajustes) instead of the song.
    property bool sample: false
    property bool sampleMoves: false
    property real detail: 1                     // size of what is drawn (a sample draws smaller)

    readonly property bool ready: active && visible && width > 0 && height > 0
    readonly property string wanted: ready ? BarModes.known(mode) : "off"
    readonly property bool shown: front.item !== null || back.item !== null
    readonly property bool sounding: sample ? sampleMoves && Theme.effectsAllowed && Theme.motion.scale > 0 : Theme.v6.live
    readonly property bool live: shown && sounding && hush < Theme.barViz.hush
    readonly property bool stirring: live || (shown && !sample && still < 1 && Theme.motion.scale > 0)
    readonly property real unit: 1 / (Theme.zoomFactor * detail)      // px to the shaders' px

    Accessible.ignored: true

    // ---- modes: the new one fades in over the last
    property string frontMode: "off"
    property string backMode: "off"
    property real mix: 1
    onWantedChanged: change()
    Component.onCompleted: { thumb = progress; change() }
    function change() {
        if (wanted === frontMode)
            return
        backMode = Theme.barViz.swap > 0 && ready ? frontMode : "off"
        const wasDark = frontMode === "off" && backMode === "off"
        frontMode = wanted
        if (wasDark && wanted !== "off")
            start()
        if (Theme.barViz.swap > 0 && ready)
            swapping.restart()
        else
            mix = 1
    }
    // Nothing was being remembered: from rest, or, for a sample, from the middle of its music.
    function start() {
        fresh = 1
        still = sample ? 0 : 1
        thumb = progress
        gain = 0
        if (sample) {
            const m = hearSample(0.25)
            dt = 0.25
            hear(m)
        }
        memoryLayer.scheduleUpdate()
    }
    NumberAnimation {
        id: swapping
        target: root
        property: "mix"
        from: 0
        to: 1
        duration: Theme.barViz.swap
        easing.type: Easing.InOutQuad
        onFinished: root.backMode = "off"
    }

    // ---- what the shaders hear, kept here: Theme.v6 drops to 0 the moment the music stops, and
    // the light must settle from where it was.
    property vector4d tones: Qt.vector4d(0, 0, 0, 0)
    property vector4d pulse: Qt.vector4d(0, 0, 0, 0)     // swell, kick, bass
    property vector4d waves: Qt.vector4d(1, 1, 1, 1)
    property vector4d flow: Qt.vector4d(7, 0, 0, 0)
    property real still: 1
    property real hush: 0                                // seconds without a sound
    property real thumb: 0
    property real tug: 0
    property real dt: 0
    property real fresh: 1
    property real lastKick: 0
    property real sampleTime: 0.35

    onProgressChanged: if (!stirring) thumb = progress
    onSoundingChanged: hush = 0
    Connections {                                        // a sound after a long silence
        target: Theme.v6
        enabled: root.shown && !root.sample && root.hush > 0
        function onStepped() { if (Theme.v6.tones.w > 0.01) root.hush = 0 }
    }
    FrameAnimation {
        objectName: "barReactiveClock"
        running: root.stirring
        onTriggered: root.step(Math.min(0.05, Math.max(0.001, frameTime)))
    }

    function step(seconds) {
        const v = Theme.barViz, playing = live
        dt = seconds
        fresh = 0
        if (playing) {
            hear(sample ? hearSample(seconds) : Theme.v6)
            hush = tones.w > 0.01 ? 0 : hush + seconds
            still = Math.max(0, still - seconds / v.wake)
        } else {
            const fade = Math.exp(-seconds / v.fade), age = seconds / Theme.v6.waveLife, w = waves
            tones = tones.times(fade)
            pulse = pulse.times(fade)
            waves = Qt.vector4d(Math.min(1, w.x + age), Math.min(1, w.y + age), Math.min(1, w.z + age), 1)
            still = Math.min(1, still + seconds / v.settle)
        }
        const calm = 1 - 0.7 * still
        flow = Qt.vector4d((flow.x + seconds * calm) % 5000, (flow.y + seconds * (0.15 + 1.5 * tones.x) * calm) % 5000,
                           (flow.z + seconds * (0.15 + 1.4 * tones.y) * calm) % 5000, (flow.w + seconds * (0.1 + 1.6 * tones.z) * calm) % 5000)
        const before = thumb, gap = progress - thumb
        thumb = Math.abs(gap) < 0.0004 ? progress : progress - gap * Math.exp(-seconds / v.follow)
        tug = Math.max(-v.tugMax, Math.min(v.tugMax, (thumb - before) * railWidth / Math.max(1, width) / seconds))
        // Only the jump of the kick pushes: held notes do not keep shoving the water.
        const hit = Math.max(0, pulse.y - lastKick)
        lastKick = pulse.y
        push = Qt.vector4d(playing ? Math.min(1, hit * 2.2) : 0, tug, tones.x, tones.z)
        if (!playing)
            gain = 0
        memoryLayer.scheduleUpdate()
    }
    function hear(m) {
        const b = sample ? sampleBands : Backend.Visualizer.bands
        tones = m.tones
        pulse = Qt.vector4d(m.swell, m.kick, m.bass, 0)
        waves = m.waves
        gain = sample ? 1 : Theme.v6.bandGain * Theme.v6.heard
        low = pack(b, 0)
        mid = pack(b, 16)
        high = pack(b, 32)
    }
    property vector4d push: Qt.vector4d(0, 0, 0, 0)
    property real gain: 0
    property matrix4x4 low
    property matrix4x4 mid
    property matrix4x4 high
    function pack(b, o) {
        const v = i => b && b[o + i] > 0 ? b[o + i] : 0
        return Qt.matrix4x4(v(0), v(1), v(2), v(3), v(4), v(5), v(6), v(7), v(8), v(9), v(10), v(11), v(12), v(13), v(14), v(15))
    }

    ShaderEffectSource {
        id: memoryLayer
        live: false
        recursive: true
        visible: false
        hideSource: true
        smooth: true
        format: ShaderEffectSource.RGBA16F
        textureSize: Qt.size(256, 2)
        sourceItem: ShaderEffect {
            width: 256
            height: 2
            visible: root.shown
            blending: false
            property var memory: memoryLayer
            property real dt: root.dt
            property real fresh: root.fresh
            property real gain: root.gain
            property vector4d rail: Qt.vector4d(root.railX / Math.max(1, root.width), (root.railX + root.railWidth) / Math.max(1, root.width),
                                                (root.railX + root.railWidth * root.thumb) / Math.max(1, root.width), root.width * root.unit)
            property vector4d push: root.push
            property matrix4x4 low: root.low
            property matrix4x4 mid: root.mid
            property matrix4x4 high: root.high
            fragmentShader: Qt.resolvedUrl("shaders/state.frag.qsb")
        }
    }

    // The song's colours are made for paint; as light they need their hue at full strength. A grey
    // cover stays grey.
    function vivid(c, power) {
        const top = Math.max(c.r, c.g, c.b, 0.001), f = v => top * Math.pow(v / top, power)
        return Qt.rgba(f(c.r), f(c.g), f(c.b), 1)
    }
    component Light: ShaderEffect {
        property string mode
        // Only the strip the light reaches, at the foot of the pane.
        width: root.width
        height: Math.min(root.height, root.height - root.railY + Theme.barViz.reach * root.detail)
        y: root.height - height
        readonly property real k: root.unit
        property var memory: memoryLayer
        property real dark: Theme.dark ? 1 : 0
        property real still: root.still
        property real fine: k / Math.max(1, Screen.devicePixelRatio)
        property vector4d pane: Qt.vector4d(root.width * k, root.height * k, (root.height - height) * k, root.radius * k)
        property vector4d rail: Qt.vector4d(root.railX * k, (root.railX + root.railWidth) * k, root.railY * k, (root.railX + root.railWidth * root.thumb) * k)
        property vector4d tones: root.tones
        property vector4d pulse: Qt.vector4d(root.pulse.x, root.pulse.y, root.pulse.z, Theme.barViz.unplayed)
        property vector4d flow: root.flow
        property vector4d waves: Qt.vector4d(root.waves.x, root.waves.y, root.waves.z, root.tug)
        property vector4d ink: Qt.vector4d(root.inkLeft * k, root.inkRight * k, Theme.barViz.inkBound, Theme.barViz.buttonBound)
        property color colorA: root.vivid(Theme.trio.a, Theme.barViz.vividA)
        property color colorB: root.vivid(Theme.trio.b, Theme.barViz.vividB)
        property color colorPop: root.vivid(Theme.trio.pop, Theme.barViz.vividPop)
        fragmentShader: Qt.resolvedUrl("shaders/" + mode + ".frag.qsb")
    }
    Loader {
        id: back
        anchors.fill: parent
        active: root.backMode !== "off"
        opacity: 1 - root.mix
        sourceComponent: Item { Light { mode: root.backMode } }
    }
    Loader {
        id: front
        anchors.fill: parent
        active: root.frontMode !== "off"
        opacity: root.mix
        sourceComponent: Item { Light { mode: root.frontMode } }
    }

    // ---- the sample's music: four on the floor, a voice that comes and goes, hats off the beat
    property var sampleBands: []
    QtObject {
        id: heardSample
        property vector4d tones: Qt.vector4d(0, 0, 0, 0)
        property vector4d waves: Qt.vector4d(1, 1, 1, 1)
        property real swell: 0
        property real kick: 0
        property real bass: 0
    }
    function hearSample(seconds) {
        const s = heardSample, before = sampleTime * 1.9, life = seconds / Theme.v6.waveLife
        sampleTime += seconds
        const t = sampleTime, turn = t * 1.9, beat = Math.exp(-(turn % 1) * 4.5), hat = Math.exp(-((turn + 0.5) % 1) * 6)
        const voice = 0.5 + 0.5 * Math.sin(t * 0.9 + 1), out = []
        for (let i = 0; i < 48; ++i) {
            const n = 0.5 + 0.5 * Math.sin(i * 12.99 + t * 3.1) * Math.sin(i * 4.1 + t * 1.7)
            out.push(0.10 * n + 0.95 * Math.exp(-Math.pow((i - 4) / 5, 2)) * (0.3 + 0.7 * beat)
                     + 0.75 * voice * Math.exp(-Math.pow((i - 20) / 8, 2)) * (0.35 + 0.5 * n)
                     + 0.7 * Math.exp(-Math.pow((i - 38) / 7, 2)) * (0.2 + 0.6 * hat))
        }
        sampleBands = out
        const w = [s.waves.x, s.waves.y, s.waves.z].map(a => Math.min(1, a + life))
        if (Math.floor(turn) !== Math.floor(before)) w[w.indexOf(Math.max(w[0], w[1], w[2]))] = 0
        s.waves = Qt.vector4d(w[0], w[1], w[2], 1)
        s.tones = Qt.vector4d(0.35 + 0.6 * beat, 0.25 + 0.6 * voice, 0.25 + 0.6 * hat, 0.8)
        s.swell = 0.5 + 0.2 * voice
        s.kick = beat
        s.bass = 0.3 + 0.6 * beat
        return s
    }
}
