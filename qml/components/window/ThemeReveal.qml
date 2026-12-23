import QtQuick
import "../../theme"

// Light ↔ dark: the new theme is born in the button that asked for it and floods the window.
// Towards dark it is ink that falls; towards light, a dawn. Same system, two characters
// (shaders/reveal.frag).
//
//   run(apply, toDark, from)
//     1. shoot: `source` is drawn once into a texture (on the GPU, nothing is read back) while the
//        window still shows the old theme;
//     2. hold: that photo covers everything, a drop swells over the button (render thread, so it
//        moves even while the flip keeps the UI thread busy) and `apply()` flips the live theme
//        underneath. It opens only once the new theme has been on the scene for a few frames:
//        glass, lava and title bar included;
//     3. open: one UniformAnimator runs the clock 0 → 1; no JS, no bindings per frame;
//     4. done: photo, texture and effect are gone. Nothing runs or is kept at rest.
//
// Asked back halfway, the liquid returns to the button with the same photo and the old theme is
// put back under it; asked again, it turns round once more. No second photo, so nothing jumps.
// It takes no input: clicks and the native title-bar hit test see through it.
Item {
    id: root
    objectName: "themeReveal"

    property Item source: null           // what to photograph: the window's content item
    property var crossfade: null         // SnapshotFade: the two never play over each other

    readonly property bool running: phase !== "idle"
    property string phase: "idle"        // idle | shoot | hold | open | back
    property bool photoDark: false       // the theme in the photo
    property var apply: null
    property bool flipped: false         // the live theme under the photo is already the new one
    // The live theme is not the one asked for: it will be once the photo hides the flip.
    readonly property bool pending: phase === "back" || phase === "shoot" || (phase === "hold" && !flipped && !leaving)
    property int ticks: 0
    property Item glyph: null
    property Item asked: null
    // The software renderer has no shaders (qmltestrunner offscreen, a PC without a GPU).
    property bool supported: GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Null
                             && GraphicsInfo.api !== GraphicsInfo.Unknown
    // Main falls back to the crossfade when this says no.
    readonly property bool ready: Theme.reveal.on && supported && source !== null
        && width > 0 && height > 0

    // Steps, for tests and measurements.
    signal opened()
    signal finished()

    function run(change, toDark, from) {
        apply = change
        if (leaving) clear()                            // already back in the button: start afresh
        if (phase === "idle") {
            begin(from)
        } else if (phase === "shoot" || (phase === "hold" && !flipped)) {
            if (toDark === photoDark) settle()          // changed their mind before anything moved
        } else if (toDark === photoDark) {
            if (phase !== "back") turn(true)
        } else {
            change()                                    // same side ("dark" → "system"): keep the setting
            if (phase === "back") turn(false)
        }
    }

    function begin(from) {
        asked = from || null
        photoDark = Theme.dark
        flipped = false
        fx.ground = Theme.bg
        fx.seed = Math.random()
        fx.dawn = photoDark ? 1 : 0
        const tones = Theme.reveal.tones()
        fx.toneA = tones.a
        fx.toneB = tones.b
        fx.tonePop = tones.pop
        fx.gather = 0
        fx.t = 0
        fx.cover = 0
        shot.sourceItem = source
        fx.visible = true
        ticks = 0
        phase = "shoot"
        shot.scheduleUpdate()
        watchdog.restart()
    }

    // The button may have moved or changed (a segment is chosen by now), so it is asked late.
    function aim() {
        const item = asked && "selectedItem" in asked && asked.selectedItem ? asked.selectedItem : asked
        if (item && item.width > 0 && item.visible) {
            const at = item.mapToItem(root, item.width / 2, item.height / 2)
            fx.origin = Qt.point(Math.max(0, Math.min(width, at.x)), Math.max(0, Math.min(height, at.y)))
            fx.bud = Math.min(item.width, item.height) / 2
        } else {
            fx.origin = Qt.point(width / 2, height / 2)
            fx.bud = Theme.size.iconButton / 2
        }
        glyph = item && "iconSource" in item && item.contentItem ? item.contentItem : null
    }

    function hold() {
        if (phase !== "shoot") return
        aim()
        phase = "hold"
        fx.cover = 1
        ticks = 0
        swell.from = 0
        swell.to = 1
        swell.start()
        watchdog.restart()
    }

    function flip() {
        flipped = true
        if (crossfade && crossfade.visible) crossfade.finish()
        Theme.flipping = true
        apply()
        Theme.flipping = false
        watchdog.restart()                              // the flip itself does not count as waiting
    }

    function open() {
        phase = "open"
        watchdog.stop()
        run_.from = fx.t
        run_.to = 1
        run_.duration = Math.max(1, (photoDark ? Theme.reveal.dawn : Theme.reveal.ink) * (1 - fx.t))
        run_.start()
        if (glyph) {
            glyphTurn.restart()
            glyphGrow.restart()
        }
        opened()
    }

    // back: true returns to the button; false goes on to cover the window.
    function turn(back) {
        halting = true
        run_.stop()                                     // writes the clock it reached back to fx.t
        halting = false
        if (!back) { open(); return }
        phase = "back"
        run_.from = fx.t
        run_.to = 0
        run_.duration = Math.max(1, Theme.reveal.back * Math.sqrt(fx.t))
        run_.start()
    }
    property bool halting: false

    // The clock ran out: covered, or back in the button (the old theme returns under the photo).
    function arrived() {
        if (halting) return
        if (phase === "open") {
            clear()
        } else if (phase === "back") {
            flip()
            flipped = false
            phase = "hold"
            ticks = 0
            swell.from = 1                              // the drop sinks into the button
            swell.to = 0
            swell.start()
            watchdog.restart()
            leaving = true
        }
    }
    property bool leaving: false

    // Straight to the end, whatever it was doing: the live theme is the one last asked for.
    function settle() {
        if (phase === "idle") return
        const late = pending, change = apply
        clear()
        if (late && change) change()
    }

    function clear() {
        halting = true
        run_.stop(); swell.stop()
        halting = false
        glyphTurn.stop(); glyphGrow.stop()
        if (glyph) { glyph.rotation = 0; glyph.scale = 1 }
        glyph = null
        asked = null
        watchdog.stop()
        phase = "idle"
        leaving = false
        flipped = false
        fx.visible = false
        fx.cover = 0
        shot.sourceItem = null                         // frees the texture
        finished()
    }

    onWidthChanged: settle()                            // the photo no longer fits
    onHeightChanged: settle()
    Connections {
        target: Theme
        function onInteractionAllowedChanged() { if (!Theme.interactionAllowed) root.settle() }
        function onPerformanceModeChanged() { root.settle() }
        function onReduceMotionChanged() { root.settle() }
    }
    Connections {
        target: root.crossfade
        // Its photo already covers this one (a preset, zoom or view change).
        function onVisibleChanged() { if (root.crossfade.visible && root.phase !== "hold") root.settle() }
    }

    // Counts frames of the window: the photo is taken → it is on screen → flip → the new theme has
    // settled → open. (ShaderEffectSource.scheduledUpdateCompleted never arrives in Qt 6.10.)
    FrameAnimation {
        running: root.phase === "shoot" || root.phase === "hold"
        onTriggered: {
            root.ticks += 1
            if (root.phase === "shoot") {
                if (root.ticks > 1) root.hold()
            } else if (root.leaving) {
                if (root.ticks > Theme.reveal.settleFrames && !swell.running) root.clear()
            } else if (!root.flipped) {
                if (root.ticks > 1) { root.flip(); root.ticks = 0 }
            } else if (root.ticks > Theme.reveal.settleFrames && !swell.running) {
                root.open()
            }
        }
    }
    // A window that is not being painted (covered, minimised) never delivers the photo.
    Timer { id: watchdog; interval: Theme.reveal.giveUp; onTriggered: root.settle() }

    ShaderEffectSource {
        id: shot
        anchors.fill: parent
        visible: false
        live: false
        hideSource: false
        recursive: true                                  // the effect below hangs from `source` too
    }

    ShaderEffect {
        id: fx
        anchors.fill: parent
        visible: false
        property var photo: shot
        property real cover: 0
        property real gather: 0
        property real t: 0
        property real dawn: 0
        property real seed: 0
        property real bud: 0
        property real rim: Theme.reveal.rim
        property real push: Theme.reveal.push
        property real bend: Theme.reveal.bend
        property real glow: Theme.reveal.glow
        property real drop: Theme.reveal.drop
        property real wave: Theme.reveal.wave
        property size size: Qt.size(width, height)
        property point origin
        property color ground
        property color toneA
        property color toneB
        property color tonePop
        vertexShader: Qt.resolvedUrl("shaders/reveal.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/reveal.frag.qsb")
    }
    readonly property alias effect: fx

    UniformAnimator {
        id: swell
        target: fx
        uniform: "gather"
        duration: Math.max(1, Theme.reveal.gather)
    }
    UniformAnimator {
        id: run_
        target: fx
        uniform: "t"
        onFinished: root.arrived()
    }
    readonly property alias clock: run_

    // The sun or the moon comes up in the button as the liquid uncovers it.
    RotationAnimator {
        id: glyphTurn
        target: root.glyph
        from: Theme.reveal.glyphTurn
        to: 0
        duration: Math.max(1, Theme.reveal.glyph)
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeOut
    }
    ScaleAnimator {
        id: glyphGrow
        target: root.glyph
        from: Theme.reveal.glyphFrom
        to: 1
        duration: Math.max(1, Theme.reveal.glyph)
        easing.type: Easing.OutBack
        easing.overshoot: Theme.reveal.glyphOvershoot
    }
}
