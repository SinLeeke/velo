import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "sheets.js" as Sheets

// V2: Veli, Velo's pixel-art mascot, living inside the window (Ajustes · mascotEnabled; the host
// Loader is inactive while it is off). She walks on the top edge of the player bar (floorY),
// reacts to the player, the DJ and the library, and can be picked up with the mouse.
// One Timer plays the sprite strips (qml/icons/mascot, sheets.js from gen_veli.py) and runs her
// idle "brain"; movement uses render-thread Animators. Cost control: nothing runs with the
// window minimized or hidden, in the background when effects pause there, after a long time
// unfocused or asleep (she freezes, zero timers), and in Modo rendimiento (still idle pose).
// Reducir movimiento: no walking or falling; poses change without interpolation.
Item {
    id: root
    // Where her feet rest (top edge of the player bar) and the highest point she can be carried to.
    property real floorY: height
    property real ceilingY: 0

    readonly property int pixelScale: Math.max(1, Math.round(2 * Theme.zoomFactor))
    readonly property real box: Sheets.frameSize * pixelScale
    readonly property real restY: floorY - box
    readonly property real maxX: Math.max(0, width - box)

    readonly property bool reduced: Theme.reduceMotion
    readonly property bool still: Theme.performanceMode
    // Asleep for long, or unfocused for long: frozen until something wakes her.
    property bool dozed: false
    readonly property bool live: visible && Theme.windowVisible && Theme.interactionAllowed && !still && !dozed

    // What she is doing. physical (grabbed | fall | fly) beats a one-shot reaction, which beats
    // the mood (talk, think, sad, sleep, listen/dance); when idle, the wander activity (walk | sit).
    property string physical: ""
    property string oneShot: ""
    property string activity: ""
    property bool asleep: false
    property string mood: "listen"
    property bool facingLeft: false
    readonly property bool offline: Backend.Settings.playbackStatus === "error"
                                    || Backend.Settings.playbackStatus === "reconnecting"
    readonly property string base: {
        const P = Backend.Player
        if (P.djActive && P.djSpeaking) return "talk"
        if (Backend.Actions.djRequestState === "buscando") return "think"
        if (offline) return "sad"
        if (asleep) return "sleep"
        if (P.isPlaying && P.hasSession) return typeof P.energy === "number" ? (P.energy >= 0.6 ? "dance" : "listen") : mood
        return "idle"
    }
    readonly property string pose: still ? "idle" : physical || oneShot || (base !== "idle" ? base : activity || "idle")
    readonly property var sheet: Sheets.states[pose]
    property int frame: 0
    onPoseChanged: frame = 0

    // Clock for the brain (ms); pausedAt = when the music stopped, 0 while it plays.
    property real pausedAt: Backend.Player.isPlaying ? 0 : Date.now()
    property real blurredAt: 0
    property real asleepAt: 0
    property real hoverSince: 0
    property int sitLoops: 0
    readonly property bool night: new Date().getHours() < 6

    readonly property alias veli: veli
    readonly property alias tick: tick
    readonly property alias falling: falling
    readonly property alias walker: walker

    function play(name) {
        if (still || physical !== "") return
        wake()
        stopWalk()
        activity = ""
        oneShot = name
        frame = 0
    }
    function wake() { asleep = false; dozed = false; asleepAt = 0 }
    function clampX(x) { return Math.max(0, Math.min(maxX, x)) }
    function stopWalk() { if (walker.running) walker.stop(); if (activity === "walk") activity = "" }
    function walkTo(x) {
        if (reduced || still || physical !== "") return
        const to = clampX(x), dist = Math.abs(to - veli.x)
        if (dist < pixelScale * 4) return
        facingLeft = to < veli.x
        activity = "walk"
        walker.from = veli.x
        walker.to = to
        walker.duration = Math.round(dist / (22 * pixelScale) * 1000)
        walker.restart()
    }
    function flyHop() {
        if (reduced || still) return
        const to = clampX(veli.x + (Math.random() < 0.5 ? -1 : 1) * (40 + Math.random() * 80) * pixelScale)
        facingLeft = to < veli.x
        activity = ""
        physical = "fly"
        hopX.from = veli.x; hopX.to = to
        hopUp.from = restY; hopUp.to = Math.max(ceilingY, restY - 22 * pixelScale)
        hopDown.from = hopUp.to; hopDown.to = restY
        hop.restart()
    }
    // Everything back on the floor at once (window hidden, motion off).
    function settle() {
        walker.stop(); falling.stop(); hop.stop()
        if (physical === "fall" || physical === "fly" || physical === "grabbed") physical = ""
        if (activity === "walk") activity = ""
        veli.rotation = 0
        veli.x = clampX(veli.x)
        veli.y = restY
    }

    // --- one clock -----------------------------------------------------------------------
    // Plays the strip at its fps. With Reducir movimiento it only holds a reaction pose (or waits
    // out a hover) for a moment, then returns to rest.
    Timer {
        id: tick
        interval: root.reduced ? 1500 : Math.round(1000 / root.sheet.fps)
        repeat: true
        running: root.live && (!root.reduced || root.oneShot !== "" || hit.containsMouse)
        onTriggered: root.step()
    }
    function step() {
        const now = Date.now()
        if (hit.containsMouse && !hit.pressed) {
            if (!hoverSince) hoverSince = now
            else if (now - hoverSince > 1400) { hoverSince = 0; stepAside() }
        } else hoverSince = 0
        if (reduced) { oneShot = ""; return }
        if (!Theme.windowFocused) {
            if (!blurredAt) blurredAt = now
            else if (now - blurredAt > 45000 && physical === "") { stopWalk(); activity = ""; asleep = true; frame = 0; dozed = true; return }
        } else blurredAt = 0
        if (!asleep && pausedAt > 0 && now - pausedAt > (night ? 30000 : 90000) && physical === "" && oneShot === "")
            { stopWalk(); activity = ""; asleep = true; asleepAt = now }
        if (asleep && asleepAt > 0 && now - asleepAt > 120000 && pose === "sleep") { frame = 0; dozed = true; return }
        if (physical === "grabbed" && now - hit.lastMove > 90) veli.rotation = 0
        if (frame + 1 < sheet.frames) { frame++; return }
        if (!sheet.loop) { if (pose === oneShot) oneShot = ""; return }
        frame = 0
        loopDone()
    }
    // Idle brain: after each idle loop she may walk, sit on the edge, hop up flying or yawn.
    function loopDone() {
        if (pose === "sit" && --sitLoops <= 0) { activity = ""; return }
        if (pose !== "idle") return
        const r = Math.random()
        if (r < (night ? 0.14 : 0.04)) play("yawn")
        else if (r < 0.22) walkTo(veli.x + (Math.random() < 0.5 ? -1 : 1) * (60 + Math.random() * 220) * pixelScale)
        else if (r < 0.28) { activity = "sit"; sitLoops = 3 + Math.floor(Math.random() * 4) }
        else if (r < 0.31) flyHop()
    }
    function stepAside() {
        const away = veli.x + box / 2 < width / 2 ? 1 : -1
        let to = clampX(veli.x + away * 1.6 * box)
        if (Math.abs(to - veli.x) < box) to = clampX(veli.x - away * 1.6 * box)
        if (reduced) { veli.x = to; return }
        walkTo(to)
    }

    // --- reactions -----------------------------------------------------------------------
    Connections {
        target: Backend.Player
        ignoreUnknownSignals: true
        function onTrackUriChanged() {
            if (!Backend.Player.isPlaying) return
            root.mood = root.mood === "listen" ? "dance" : "listen"
            root.play("surprise")
        }
        function onIsPlayingChanged() { if (Backend.Player.isPlaying) root.wake() }
        function onLikedChanged() { if (Backend.Player.liked) root.play("celebrate") }
        function onDjSpeakingChanged() { root.wake() }
        function onError() { root.play("sad") }
    }
    Connections {
        target: Backend.Actions
        ignoreUnknownSignals: true
        function onSavedChanged(uri, saved) { if (saved) root.play("celebrate") }
        function onDjRequestStateChanged() {
            const s = Backend.Actions.djRequestState
            if (s === "buscando") root.wake()
            else if (s === "sonando") root.play("celebrate")
            else if (s === "error" || s === "sin_resultados") root.play("sad")
        }
    }
    Connections {
        target: Theme
        function onWindowFocusedChanged() { if (Theme.windowFocused) { root.blurredAt = 0; root.dozed = false } }
    }
    onLiveChanged: if (!live) settle()
    onReducedChanged: if (reduced) settle()
    onRestYChanged: if (physical === "") veli.y = restY
    // First size known: start a little right of centre; later resizes only keep her inside.
    property bool placed: false
    onMaxXChanged: { if (!placed && maxX > 0) { placed = true; veli.x = Math.round(maxX * 0.62) } else veli.x = clampX(veli.x) }

    // --- the bird ------------------------------------------------------------------------
    Item {
        id: veli
        objectName: "veli"
        width: root.box
        height: root.box
        y: root.restY
        transformOrigin: Item.Top
        Accessible.role: Accessible.Graphic
        Accessible.name: qsTr("Veli")
        Accessible.ignored: root.physical !== "grabbed"
        Behavior on rotation { enabled: !root.reduced; RotationAnimator { duration: 140; easing.type: Easing.OutQuad } }

        Item {
            anchors.fill: parent
            clip: true
            Image {
                // The strip mirrors as a whole, so frame i sits at the other end when facing left.
                x: -(root.facingLeft ? root.sheet.frames - 1 - root.frame : root.frame) * root.box
                // Sitting rests on the edge with the legs hanging below it (pivot from the sheet).
                y: root.pose === "grabbed" ? 0 : (46 - root.sheet.pivot[1]) * root.pixelScale
                width: root.sheet.frames * root.box
                height: root.box
                source: Qt.resolvedUrl("../../icons/mascot/" + root.pose + ".png")
                smooth: false
                mipmap: false
                mirror: root.facingLeft
            }
        }
        MouseArea {
            id: hit
            objectName: "veliHit"
            // Only the bird's body takes the mouse, never the empty corners of the frame.
            x: 10 * root.pixelScale
            y: 10 * root.pixelScale
            width: 28 * root.pixelScale
            height: 37 * root.pixelScale
            hoverEnabled: !root.still
            preventStealing: true
            cursorShape: root.physical === "grabbed" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real offX: 0
            property real offY: 0
            property real pressAt: 0
            property real lastMove: 0
            property real lastX: 0
            property real vx: 0
            property bool moved: false
            onPressed: mouse => {
                root.wake()
                walker.stop(); falling.stop(); hop.stop()
                root.oneShot = ""
                root.activity = ""
                const p = mapToItem(root, mouse.x, mouse.y)
                offX = p.x - veli.x; offY = p.y - veli.y
                pressAt = lastMove = Date.now(); lastX = p.x; vx = 0; moved = false
                root.physical = "grabbed"
            }
            onPositionChanged: mouse => {
                if (!pressed || root.physical !== "grabbed") return
                const p = mapToItem(root, mouse.x, mouse.y), now = Date.now()
                if (Math.abs(p.x - offX - veli.x) + Math.abs(p.y - offY - veli.y) > 3) moved = true
                veli.x = root.clampX(p.x - offX)
                veli.y = Math.max(root.ceilingY, Math.min(root.restY, p.y - offY))
                const dt = Math.max(1, now - lastMove) / 1000
                vx = 0.6 * ((p.x - lastX) / dt) + 0.4 * vx
                lastX = p.x; lastMove = now
                // Hanging from the head, the body lags behind the motion.
                if (!root.reduced) veli.rotation = Math.max(-14, Math.min(14, vx * 0.012))
            }
            onReleased: root.drop()
            onCanceled: root.drop()
        }
    }

    function drop() {
        if (physical !== "grabbed") return
        const click = !hit.moved && Date.now() - hit.pressAt < 350
        const vx = Date.now() - hit.lastMove > 90 ? 0 : hit.vx
        veli.rotation = 0
        const h = restY - veli.y
        if (reduced || h < 2) {
            veli.y = restY
            physical = ""
            play(click ? "chirp" : "land")
            return
        }
        physical = "fall"
        const g = 2600 * pixelScale / 2, t = Math.sqrt(2 * h / g)
        if (Math.abs(vx) > 40) facingLeft = vx < 0
        fallY.from = veli.y; fallY.to = restY; fallY.duration = Math.round(t * 1000)
        fallX.from = veli.x; fallX.to = clampX(veli.x + vx * t * 0.5); fallX.duration = fallY.duration
        const bounce = Math.min(5 * pixelScale, h * 0.06)
        bounceUp.from = restY; bounceUp.to = restY - bounce
        bounceDown.from = restY - bounce; bounceDown.to = restY
        falling.restart()
    }

    XAnimator { id: walker; target: veli; easing.type: Easing.Linear; onFinished: if (root.activity === "walk") root.activity = "" }
    SequentialAnimation {
        id: falling
        ParallelAnimation {
            YAnimator { id: fallY; target: veli; easing.type: Easing.InQuad }
            XAnimator { id: fallX; target: veli; easing.type: Easing.OutQuad }
        }
        YAnimator { id: bounceUp; target: veli; duration: 110; easing.type: Easing.OutQuad }
        YAnimator { id: bounceDown; target: veli; duration: 110; easing.type: Easing.InQuad }
        onFinished: { root.physical = ""; root.play("land") }
    }
    SequentialAnimation {
        id: hop
        ParallelAnimation {
            XAnimator { id: hopX; target: veli; duration: 900; easing.type: Easing.InOutSine }
            SequentialAnimation {
                YAnimator { id: hopUp; target: veli; duration: 450; easing.type: Easing.OutQuad }
                YAnimator { id: hopDown; target: veli; duration: 450; easing.type: Easing.InQuad }
            }
        }
        onFinished: { root.physical = ""; root.play("land") }
    }
    Component.onCompleted: play("wave")
}
