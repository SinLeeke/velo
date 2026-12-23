import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "sheets.js" as Sheets
import "brain.js" as Brain
import "lips.js" as Lips
import "perch.js" as Perch

// V2: Veli, Velo's pixel-art mascot, living inside the window (Ajustes · mascotEnabled; the host
// Loader is inactive while it is off). She walks on the top edge of the player bar (floorY), dances
// to the song on its beat, reacts to the player, the DJ, the library and the mouse, and can be
// picked up. What she does in each case is a row in brain.js; how it looks, a strip in sheets.js
// (gen_veli.py). This file only plays strips and moves her.
// The song: Singer.qml says what it feels like and when it is sung; she listens to it in a way of her
// own for each feeling, and sings the choruses and the loud parts with the lips on the words.
// Where she lives: on the bar, where she covers no control and as little text as possible, or in
// `guestSpot` (a place the page keeps for her) while it is on screen. Clicks go through her except on
// her body, and on her body too when there is a control under it.
// One Timer plays the strips (qml/icons/mascot) and runs her "brain"; movement uses render-thread
// Animators. Cost control: nothing runs with the window minimized or hidden, in the background when
// effects pause there, after a long time unfocused or asleep (she freezes, zero timers), and in
// Modo rendimiento (still idle pose). Reducir movimiento: no walking, falling or dancing; each pose
// is one held frame.
Item {
    id: root
    // Where her feet rest (top edge of the player bar) and the highest point she can be carried to.
    property real floorY: height
    property real ceilingY: 0
    // For illustrations (VeliCameo): a strip to hold instead of living, and whether the app's
    // events reach her at all.
    property string posed: ""
    property bool reactive: true
    // Optional: an Item of the page (Inicio's stage) she moves into while it is visible. Her feet rest
    // on its bottom edge. Null, hidden or destroyed = she lives on the bar.
    property Item guestSpot: null
    // What is behind her, to keep off its controls: the view that hosts the Loader by default.
    property Item scene: parent ? parent.parent : null

    readonly property int pixelScale: Math.max(1, Math.round(2 * Theme.zoomFactor))
    readonly property real box: Sheets.frameSize * pixelScale
    readonly property bool invited: guestSpot !== null && guestSpot.visible && guestSpot.width >= box && reactive
    property bool onStage: false           // she is inside guestSpot (a child of it: moves and scrolls with it)
    property bool strayed: false           // taken off the stage by hand: stays out until the next visit
    readonly property real barY: floorY - box
    readonly property real restY: onStage && guestSpot ? guestSpot.height - box : barY
    readonly property real maxX: Math.max(0, (onStage && guestSpot ? guestSpot.width : width) - box)

    readonly property bool reduced: Theme.reduceMotion
    readonly property bool still: Theme.performanceMode
    // Asleep for long, or unfocused for long: frozen until something wakes her.
    property bool dozed: false
    readonly property bool live: visible && Theme.windowVisible && Theme.interactionAllowed && !still && !dozed && !unseen
    // On the stage, but the page scrolled it out of the window: frozen, with a slow look now and then.
    property bool unseen: false
    function look() {
        const p = onStage && guestSpot ? guestSpot.mapToItem(root, 0, 0) : null
        unseen = p !== null && (p.y + guestSpot.height < 0 || p.y > height)
    }
    Timer { interval: 600; repeat: true; running: root.unseen && root.visible && Theme.windowVisible; onTriggered: root.look() }

    // --- what she is doing -------------------------------------------------------------------
    // physical (grabbed | fall | fly) beats a one-shot reaction, then being stroked, the cursor
    // nearby, and the mood (Brain.moods); when idle, the wander activity (walk | sit | preen…).
    property string physical: ""
    property string oneShot: ""
    property string activity: ""
    property bool petting: false
    property bool attending: false
    property bool asleep: false
    property bool facingLeft: false

    // The song: energy and tempo from the backend when it has them (the bridge may not yet).
    readonly property real energy: typeof Backend.Player.trackEnergy === "number" ? Backend.Player.trackEnergy : -1
    readonly property real bpm: typeof Backend.Player.trackBpm === "number" && Backend.Player.trackBpm > 0
                                ? Backend.Player.trackBpm * (Backend.Player.fxSpeed || 1) : 0
    property real heard: -1                // averaged live pulse, committed at the end of a bar
    property int bar: 0                    // position in the program below
    readonly property string style: Brain.danceFor(energy, bpm, heard)
    readonly property alias singer: singer
    Singer {
        id: singer
        style: root.style
        active: root.reactive && root.visible && Theme.windowVisible && !root.still
        timed: root.live && !root.reduced && Backend.Player.isPlaying
    }
    readonly property string feeling: singer.feeling
    readonly property string danceName: Brain.danceOf(feeling, style)
    readonly property bool singing: singer.cue === "sing" && !reduced
    property int singBar: 0
    property string singStrip: "sing"      // chosen when she starts and at the end of each bar, never halfway
    function pickSong() { singStrip = Brain.singStrip(feeling, singer.current, Math.max(0, singer.line), singBar) }
    onSingingChanged: if (singing) { singBar = 0; pickSong() }
    onFeelingChanged: { bar = 0; pickSong() }
    readonly property var program: Brain.stepsFor(feeling, style, Backend.Player.djActive === true, singer.cue)
    // The mouth of this instant ("" = the frame's own). Under her breath it is always small.
    property string lips: ""               // bound to mouthNow() once she is whole
    function mouthNow() {
        if (phase !== "loop" || !live || reduced) return ""
        if (!reactive) return shown.startsWith("sing") ? Lips.shape("said", "aa-e-o-aiuo"[Math.floor((frame - sheet.from) / 2) % 11].replace("-", ""), -1) : ""
        if (singer.cue === "sing" && shown.startsWith("sing")) return Lips.shape(Brain.feelings[feeling].lips, singer.v, singer.voice)
        return singer.cue === "murmur" && sheet.beats > 0 && !shown.startsWith("sing") ? Lips.shape("soft", singer.v, -1) : ""
    }
    readonly property bool offline: Backend.Settings.playbackStatus === "error"
                                    || Backend.Settings.playbackStatus === "reconnecting"
    readonly property string base: !reactive ? "idle" : Brain.moodFor({
        djSpeaking: Backend.Player.djActive && Backend.Player.djSpeaking,
        searching: Backend.Actions.djRequestState === "buscando",
        offline: offline, asleep: asleep, mixing: Backend.Player.mixing === true,
        playing: Backend.Player.isPlaying && Backend.Player.hasSession,
        step: singing ? singStrip : program[bar % program.length]
    })
    readonly property string pose: still ? posed || "idle"
        : physical || oneShot || posed || (petting ? "pet" : attending ? "gaze" : base !== "idle" ? base : activity || "idle")

    // --- what is on screen ---------------------------------------------------------------------
    // `pose` is the intention; `shown` follows it, leaving a strip through its own way out.
    property string shown: "idle"
    readonly property var sheet: Sheets.states[shown]
    property int frame: 0
    property string phase: "loop"          // in | loop | out
    signal barDone(string name)            // a loop came round
    onPoseChanged: show(pose)
    property int outEnd: 0                 // the last frame of a way out played backwards
    function show(next) {
        const to = Sheets.states[next]
        if (next === shown && phase !== "out") return
        const calm = live && !reduced && physical === "" && oneShot === ""
        if (calm && (sheet.from > 0 || sheet.to < sheet.frames) && sheet.family !== to.family) {
            if (phase === "out") return
            const cut = Brain.shortcut(sheet.family, to.family)
            if (cut >= 0 && to.family.startsWith("sing")) { enter(next, cut); return }
            if (phase === "loop") frame = cut < 0 && sheet.to < sheet.frames ? sheet.to - 1 : sheet.from
            outEnd = Math.max(0, cut)
            phase = "out"
            schedule(1000 / 16)
            return
        }
        enter(next)
    }
    function enter(name, at) {
        const related = Sheets.states[name].family === sheet.family && phase === "loop"
        const held = at === undefined && phase === "out" && Brain.shortcut(sheet.family, Sheets.states[name].family) >= 0
        shown = name
        if (reduced || !live) { phase = "loop"; frame = sheet.still; schedule(1500); return }
        phase = sheet.from > 0 && !related && !held ? "in" : "loop"
        frame = phase === "in" ? at || 0 : sheet.from
        if (phase === "loop") startLoop(related)
        else schedule(1000 / 14)
    }
    // Reducir movimiento and frozen illustrations: the strip's most telling frame.
    function hold() { shown = pose; phase = "loop"; frame = sheet.still }

    // Clock for the brain (ms); pausedAt = when the music stopped, 0 while it plays.
    property real pausedAt: Backend.Player.isPlaying ? 0 : Date.now()
    property real blurredAt: 0
    property bool blurNap: false
    property real asleepAt: 0
    property real hoverSince: 0
    property real shotAt: 0
    property real trackAt: 0
    property real petUntil: 0
    property real attendUntil: 0
    property real attendAfter: 0
    property real volumeAfter: 0
    property int gaze: 0
    property int sitLoops: 0
    property string lastIdle: ""
    property bool night: Brain.isNight(new Date().getHours())
    // Last known place in the song: tells a skip from a song that simply ended.
    property string uriSeen: ""
    property real leftSeen: Infinity

    readonly property alias veli: veli
    readonly property alias tick: tick
    readonly property alias falling: falling
    readonly property alias walker: walker

    function react(event) { play(Brain.reactions[event]) }
    function play(name) {
        if (still || physical !== "") return
        wake()
        stopWalk()
        activity = ""
        petting = attending = false
        shotAt = Date.now()
        if (oneShot === name) enter(name)      // the same reaction again starts over
        else oneShot = name
    }
    function wake() { asleep = false; dozed = false; blurNap = false; asleepAt = 0 }
    function wakeUp() { if (asleep) react("woke"); else wake() }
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
    function flyHop() { flyTo(clampX(veli.x + (Math.random() < 0.5 ? -1 : 1) * (40 + Math.random() * 80) * pixelScale)) }
    function flyTo(to) {
        if (reduced || still || physical !== "") return
        facingLeft = to < veli.x
        activity = ""
        physical = "fly"
        toStage = onStage
        hopX.duration = 900; hopUp.duration = hopDown.duration = 450
        hopX.from = veli.x; hopX.to = to
        hopUp.from = restY; hopUp.to = Math.max(ceilingY, restY - 22 * pixelScale)
        hopDown.from = hopUp.to; hopDown.to = restY
        hop.restart()
    }
    // The floor got shorter: a little (window resized) she shifts with it; a lot (the queue opened
    // where she was) she hops to the new edge.
    function keepInside() {
        if (veli.parent === root && onStage || physical === "fly" && toStage) return
        const to = clampX(veli.x)
        if (veli.x - to > box / 2 && live && !reduced && !still && physical === "") { stopWalk(); flyTo(to) }
        else if (physical === "fly") { if (hopX.to > maxX) { hop.stop(); physical = ""; veli.y = restY; veli.x = to } }
        else veli.x = to
    }
    // Everything back on the floor at once (window hidden, motion off).
    function settle() {
        walker.stop(); falling.stop(); hop.stop()
        if (physical === "fall" || physical === "fly" || physical === "grabbed") physical = ""
        if (activity === "walk") activity = ""
        veli.rotation = 0
        if (invited && !strayed) seat(true)
        else { if (veli.parent !== root) lift(); veli.x = clampX(veli.x); veli.y = restY }
    }

    // --- one clock -----------------------------------------------------------------------
    // Plays the strip: at its own fps, or on the song's beat if it is a dance. With Reducir
    // movimiento it only holds a reaction pose (or waits out a hover), then returns to rest.
    Timer {
        id: tick
        interval: 100
        repeat: true
        running: root.live && (!root.reduced || root.oneShot !== "" || hit.containsMouse)
        onTriggered: root.step()
    }
    function schedule(ms) { tick.interval = Math.max(16, Math.round(ms)) }

    // Metronome of the dances: `anchor` is when frame 0 (the hit) of the current bar fell, and
    // `count` the frames since. The song's kicks pull the anchor gently (Brain.lock).
    property real anchor: 0
    property int count: 0
    property real heardBpm: 0
    property var kicks: []
    property bool kickHigh: false
    readonly property real beat: Brain.beatMs(danceName, bpm > 0 ? bpm : heardBpm)
    readonly property real frameMs: sheet.beats > 0 ? beat * sheet.beats / (sheet.to - sheet.from) : 1000 / sheet.fps
    onBeatChanged: if (sheet.beats > 0 && phase === "loop") anchor = Date.now() - count * frameMs
    function startLoop(related) {
        if (sheet.beats > 0 && !related) {
            const now = Date.now(), n = sheet.to - sheet.from
            anchor = Brain.nearestBeat(anchor, beat, now)
            count = Math.floor((now - anchor) / frameMs)
            frame = sheet.from + (count + n) % n
        }
        next()
    }
    function next() { schedule(sheet.beats > 0 ? Brain.dueIn(anchor, count, frameMs, Date.now()) : frameMs) }
    Connections {
        target: Theme.v6
        enabled: root.live && !root.reduced && root.sheet.beats > 0
        function onKickChanged() {
            const k = Theme.v6.kick
            if (k < 0.25) root.kickHigh = false
            if (k < 0.4 || root.kickHigh) return
            root.kickHigh = true
            root.kicked(Date.now(), k)
        }
    }
    function kicked(now, strength) {
        if (kicks.length > 0 && now - kicks[kicks.length - 1] < 240) return
        kicks = kicks.concat([now]).slice(-9)
        if (bpm <= 0) heardBpm = Brain.tempoOf(kicks)
        const song = bpm > 0 ? bpm : heardBpm
        anchor = Brain.lock(anchor, song > 0 ? Math.min(beat, 60000 / song) : beat, now, strength)
    }
    // Loudness of the pulse over the last seconds, for songs whose energy is unknown.
    property real level: -1
    property real levelSince: 0
    function feel(now) {
        if (!Theme.v6.live) return
        const x = Math.min(1, 0.7 * Theme.v6.bass + 0.5 * Theme.v6.kick)
        if (level < 0) { level = x; levelSince = now }
        else level += (x - level) * Math.min(1, frameMs / 6000)
    }

    function step() {
        const now = Date.now()
        if (hit.containsMouse && !hit.pressed && !petting) {
            if (!hoverSince) hoverSince = now
            else if (now - hoverSince > 1800) { hoverSince = 0; stepAside() }
        } else hoverSince = 0
        if (reduced) { oneShot = ""; return }
        if (reactive && live && rests(now)) return
        if (petting && now > petUntil) petting = false
        if (attending && now > attendUntil) { attending = false; attendAfter = now + (base === "idle" ? 1500 : 12000) }
        if (physical === "grabbed" && now - hit.lastMove > 90) veli.rotation = 0
        if (uriSeen === Backend.Player.trackUri) leftSeen = Backend.Player.durationMs - Backend.Player.positionMs
        else uriSeen = Backend.Player.trackUri
        if (sheet.beats > 0) feel(now)
        if (reactive && Backend.Player.isPlaying) {
            singer.follow(now)
            if (!live) return
        }
        advance(now)
    }
    // Falls asleep after a while without music or focus, then freezes. True = nothing else to do.
    function rests(now) {
        if (!Theme.windowFocused) {
            if (!blurredAt) blurredAt = now
            else if (now - blurredAt > 45000 && physical === "" && oneShot === "") {
                stopWalk(); activity = ""; petting = attending = false
                blurNap = !asleep; asleep = true; dozed = true
                hold()
                return true
            }
        } else blurredAt = 0
        if (!asleep && pausedAt > 0 && now - pausedAt > (night ? 30000 : 90000) && physical === "" && oneShot === "")
            { stopWalk(); activity = ""; asleep = true; asleepAt = now }
        if (asleep && asleepAt > 0 && now - asleepAt > 120000 && shown === "sleep") { dozed = true; hold(); return true }
        return false
    }
    function advance(now) {
        if (phase === "out") {
            if (frame >= sheet.to - 1 && frame + 1 < sheet.frames) { frame++; schedule(1000 / 14) }      // its own way out
            else if (frame < sheet.to && frame > outEnd) { frame--; schedule(1000 / 16) }                    // the way in, backwards
            else enter(pose)
            return
        }
        if (phase === "in") {
            if (frame + 1 < sheet.from) { frame++; schedule(1000 / 14) }
            else { phase = "loop"; frame = sheet.from; startLoop(false) }
            return
        }
        if (shown === "gaze") { frame = gaze * 3 + (Math.random() < 0.07 ? 2 : 1); schedule(frameMs); return }
        const n = sheet.to - sheet.from
        if (sheet.beats > 0) {
            const due = Math.floor((now - anchor) / frameMs)
            count = due > count + 2 ? due : count + 1     // after a stall, jump to where the song is
            if (count >= n) {
                const bars = Math.floor(count / n)
                anchor += bars * n * frameMs
                count -= bars * n
                loopDone()
                if (phase !== "loop") return
            }
            frame = sheet.from + (count + n) % n
        } else if (frame + 1 < sheet.to) frame++
        else if (sheet.loop) { frame = sheet.from; loopDone(); if (phase !== "loop") return }
        else {                                            // a one-shot ends by itself
            if (shown === oneShot) oneShot = ""
            else if (shown === activity) activity = ""
            else enter(pose)
            return
        }
        next()
    }
    // The end of a bar or of a breath: the only moment she changes her mind.
    function loopDone() {
        const was = shown
        barDone(was)
        look()
        if (!live) return
        if (sheet.beats > 0 && reactive && posed === "") {
            const now = Date.now()
            if (energy < 0 && level >= 0 && now - levelSince > 4000 && Math.abs(level - heard) > 0.06) heard = level
            if (singing) { ++singBar; pickSong() }
            else if (was === program[bar % program.length]) bar = (bar + 1) % program.length
            singer.judge(false)
            tidy(now)
            return
        }
        if (was === "sit" && --sitLoops <= 0) { activity = ""; return }
        if (was !== "idle" || pose !== "idle" || !reactive) return
        if (tidy(Date.now())) return
        night = Brain.isNight(new Date().getHours())
        const row = Brain.idleFor(Math.random(), night, lastIdle)
        if (!row) { lastIdle = ""; return }
        lastIdle = row.pose || row.move
        if (row.pose) activity = row.pose
        else if (row.move === "sit") { sitLoops = 2 + Math.floor(Math.random() * 3); activity = "sit" }
        else if (row.move === "fly") flyHop()
        else walkTo(veli.x + (Math.random() < 0.5 ? -1 : 1) * (60 + Math.random() * 220) * pixelScale)
    }
    function stepAside() {
        if (onStage) return                // her own place: nothing under her
        const away = veli.x + box / 2 < width / 2 ? 1 : -1
        let to = clampX(veli.x + away * 1.6 * box)
        if (Math.abs(to - veli.x) < box) to = clampX(veli.x - away * 1.6 * box)
        goTo(freeSpot(to, veli.x + box / 2))
    }
    function goTo(to) {
        if (reduced || still || !live) { veli.x = to; return }
        // The walk only shows while nothing else is going on; dancing, she glides aside in a hop.
        if (base === "idle") walkTo(to)
        else flyTo(to)
    }

    // --- not in the way ----------------------------------------------------------------------
    // What the page has behind her strip over the bar, looked up now and then (never per frame).
    property var marks: []
    property real tidyAt: 0
    readonly property real bodyInset: 3 * pixelScale      // with her wings open
    readonly property real bodyWidth: 42 * pixelScale
    function survey() {
        tidyAt = Date.now()
        marks = scene && !onStage ? Perch.survey(scene, root, { x: 0, y: barY + 4 * pixelScale, w: width, h: box - 4 * pixelScale }, [root, root.parent]) : []
    }
    function freeSpot(x, avoid) { return clampX(Perch.best(marks, x, maxX, bodyInset, bodyWidth, avoid === undefined ? -1 : avoid)) }
    // Moves to a free place if she covers something and there is one. True = she is on her way.
    function tidy(now) {
        if (!reactive || onStage || physical !== "" || oneShot !== "" || hit.pressed || now - tidyAt < 4000) return false
        survey()
        const to = freeSpot(veli.x)
        if (Math.abs(to - veli.x) < 4 * pixelScale) return false
        goTo(to)
        return true
    }
    // The cursor goes for a control she is on (or next to): she is gone before it gets there.
    function makeWay(x, y) {
        if (!reactive || onStage || physical !== "" || hit.pressed) return false
        if (Date.now() - tidyAt > 1500) survey()
        const m = Perch.controlAt(marks, x, y, 14 * pixelScale)
        if (!m || m.x + m.w < veli.x + 4 * pixelScale || m.x > veli.x + box - 4 * pixelScale) return false
        const to = freeSpot(veli.x, m.x + m.w / 2)
        if (Math.abs(to - veli.x) < 4 * pixelScale) return false
        hoverSince = 0
        petting = attending = false
        if (reduced || still || !live) veli.x = to
        else flyTo(to)
        return true
    }

    // --- the stage -------------------------------------------------------------------------------
    onInvitedChanged: { strayed = false; moving.restart() }
    onGuestSpotChanged: moving.restart()
    Timer { id: moving; interval: 0; onTriggered: root.moveHouse() }
    readonly property real born: Date.now()
    property bool toStage: false           // where the flight or the fall in course ends
    function stageRest() { return guestSpot.mapToItem(root, (guestSpot.width - box) / 2, guestSpot.height - box) }
    // Out of guestSpot, into window coordinates, without moving on screen.
    function lift() {
        if (veli.parent === root) return
        const p = veli.parent ? veli.parent.mapToItem(root, veli.x, veli.y) : Qt.point(veli.x, barY)
        onStage = unseen = false
        veli.parent = root
        veli.x = p.x; veli.y = p.y
    }
    function seat(stage) {
        onStage = stage
        veli.parent = stage ? guestSpot : root
        veli.x = stage ? Math.round(maxX / 2) : clampX(veli.x)
        veli.y = restY
    }
    function moveHouse() {
        const wanted = invited && !strayed
        if (wanted === onStage && (veli.parent === root) === !onStage) return
        if (physical === "grabbed") return
        walker.stop(); falling.stop(); hop.stop()
        activity = ""; petting = attending = false
        if (physical !== "") physical = ""
        const away = onStage && !(guestSpot && guestSpot.visible)
        lift()
        // Her page is gone with her on it, or she has just been born: no journey to show.
        if (reduced || still || !live || away || Date.now() - born < 700) {
            if (!wanted) { survey(); veli.x = freeSpot(clampX(veli.x)) }
            seat(wanted)
            return
        }
        const end = wanted ? stageRest() : Qt.point(0, barY)
        if (!wanted) { survey(); end.x = freeSpot(clampX(veli.x)) }
        toStage = wanted
        physical = "fly"
        facingLeft = end.x < veli.x
        const time = Math.max(900, Math.min(1500, 1.5 * Math.hypot(end.x - veli.x, end.y - veli.y)))
        hopX.duration = time; hopUp.duration = 0.4 * time; hopDown.duration = 0.6 * time
        hopX.from = veli.x; hopX.to = end.x
        hopUp.from = veli.y; hopUp.to = Math.max(ceilingY, Math.min(veli.y, end.y) - 22 * pixelScale)
        hopDown.from = hopUp.to; hopDown.to = end.y
        hop.restart()
    }

    // --- the mouse near her ----------------------------------------------------------------
    // Looks at the cursor: as long as it moves when idle, one glance while calm music plays.
    property real cursorX: -1
    property real cursorY: -1
    function attend(dx, dy) {
        // Hover is reported again whenever the scene changes: only a cursor that moves counts.
        const now = Date.now(), cx = veli.x + dx, cy = veli.y + dy
        if (Math.abs(cx - cursorX) + Math.abs(cy - cursorY) < 1) return
        cursorX = cx; cursorY = cy
        if (makeWay(cx + box / 2, cy + box / 2) || reduced || !live || asleep || posed !== "" || physical !== "" || oneShot !== "" || petting) return
        const idle = base === "idle", calm = idle || base === "listen" || base === "sway" || base === "groove"
        if (!calm || (activity !== "" && activity !== "sit")) return
        if (!attending) {
            if (now < attendAfter) return
            attendUntil = now + (idle ? 2500 : 1300)
        } else if (idle) attendUntil = now + 2500
        gaze = Brain.gazeRow(dx, dy)
        if (Math.abs(dx) > 0.2 * box) facingLeft = dx < 0
        attending = true
    }
    property var strokes: Brain.newStroke()
    function strokedAt(x) {
        const now = Date.now()
        if (reduced || !live || posed !== "" || physical !== "" || !Brain.stroke(strokes, x, now, 4 * pixelScale)) return
        if (asleep) { wakeUp(); return }
        if (oneShot !== "") return
        hoverSince = 0
        petUntil = now + 1600
        stopWalk()
        petting = true
    }

    // --- reactions -----------------------------------------------------------------------
    Connections {
        target: Backend.Player
        enabled: root.reactive
        ignoreUnknownSignals: true
        function onTrackUriChanged() {
            const now = Date.now(), ended = root.leftSeen < 6000 || Backend.Player.mixing === true
            root.trackAt = now
            root.leftSeen = Infinity
            root.bar = 0
            root.heard = root.level = -1
            root.heardBpm = 0
            root.kicks = []
            // The next song already came liked: that is no news.
            if (root.oneShot === "celebrate" && now - root.shotAt < 300) root.oneShot = ""
            if (Backend.Player.isPlaying && !ended) root.react("skip")
        }
        function onIsPlayingChanged() { if (Backend.Player.isPlaying) root.wakeUp() }
        function onLikedChanged() { if (Backend.Player.liked && Date.now() - root.trackAt > 700) root.react("liked") }
        function onDjSpeakingChanged() { root.wake() }
        function onVolumeChanged() {
            const v = Backend.Player.volume, from = root.volumeSeen, now = Date.now()
            root.volumeSeen = v
            if (root.asleep || root.oneShot !== "" || now < root.volumeAfter) return
            const event = v >= 90 && from < 90 ? "loud" : v <= 10 && from > 10 ? "quiet" : ""
            if (event === "") return
            root.volumeAfter = now + 6000
            root.react(event)
        }
        function onError() { root.react("error") }
    }
    property int volumeSeen: 0
    Connections {
        target: Backend.Actions
        enabled: root.reactive
        ignoreUnknownSignals: true
        function onSavedChanged(uri, saved) { if (saved) root.react("saved") }
        function onDjRequestStateChanged() {
            const s = Backend.Actions.djRequestState
            if (s === "buscando") root.wake()
            else if (s === "sonando") root.react("found")
            else if (s === "error" || s === "sin_resultados") root.react("notFound")
        }
    }
    Connections {
        target: Theme
        function onWindowFocusedChanged() {
            if (!Theme.windowFocused || !root.reactive) return
            root.blurredAt = 0
            root.dozed = false
            if (root.blurNap && Backend.Player.isPlaying) root.wakeUp()     // she only dozed off waiting
        }
    }
    onLiveChanged: { if (!live) settle(); enter(pose) }
    onReducedChanged: { if (reduced) settle(); enter(pose) }
    onRestYChanged: if (physical === "") veli.y = restY
    // First size known: start a little right of centre; later resizes only keep her inside.
    property bool placed: false
    onMaxXChanged: {
        if (placed || maxX <= 0) { keepInside(); return }
        placed = true
        veli.x = Math.round(maxX * 0.62)
        if (reactive) arriving.restart()
    }
    Timer { id: arriving; interval: 0; onTriggered: if (!root.onStage) { root.survey(); veli.x = root.freeSpot(veli.x) } }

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
            // The cell is bigger than her box: air for wings, jumps and notes. Its floor line touches
            // the bar; sitting, the legs hang below the edge (pivot from the sheet; the stage has none).
            x: -Sheets.offX * root.pixelScale
            y: (root.shown === "grabbed" ? -Sheets.offY : 47 - (root.onStage ? 46 : root.sheet.pivot[1]) - Sheets.offY) * root.pixelScale
            width: Sheets.cell * root.pixelScale
            height: width
            VeliSprite {
                anchors.fill: parent
                name: root.shown
                frame: root.frame
                facingLeft: root.facingLeft
                lips: root.lips
            }
        }
        Item {
            // Only notices the cursor around her; never takes it from what is underneath.
            anchors.centerIn: parent
            width: 3.4 * root.box
            height: 2.8 * root.box
            HoverHandler {
                enabled: root.reactive && root.posed === ""
                onPointChanged: if (hovered) root.attend(point.position.x - parent.width / 2, point.position.y - parent.height / 2)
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
            // Her silhouette, not its frame: the clicks round her belong to what is behind.
            containmentMask: QtObject {
                function contains(p: point): bool {
                    const s = root.pixelScale, dx = (p.x - 14 * s) / (15 * s), dy = (p.y - 20 * s) / (18 * s)
                    return dx * dx + dy * dy <= 1
                }
            }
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
                const at = mapToItem(root, mouse.x, mouse.y)
                if (root.reactive && !root.onStage) {
                    root.survey()
                    if (Perch.controlAt(root.marks, at.x, at.y, 0)) { mouse.accepted = false; root.stepAside(); return }
                }
                root.wake()
                root.lift()
                walker.stop(); falling.stop(); hop.stop()
                root.oneShot = ""
                root.activity = ""
                root.petting = root.attending = false
                const p = mapToItem(root, mouse.x, mouse.y)
                offX = p.x - veli.x; offY = p.y - veli.y
                pressAt = lastMove = Date.now(); lastX = p.x; vx = 0; moved = false
                root.physical = "grabbed"
            }
            onPositionChanged: mouse => {
                if (!pressed) root.strokedAt(mouse.x)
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

    property string impact: "softLanding"
    function drop() {
        if (physical !== "grabbed") return
        const click = !hit.moved && Date.now() - hit.pressAt < 350
        const vx = Date.now() - hit.lastMove > 90 ? 0 : hit.vx
        veli.rotation = 0
        // Let go over her stage, she falls on it; anywhere else she stays on the bar until the next visit.
        const rest = invited ? stageRest() : null
        toStage = rest !== null && Math.abs(veli.x - rest.x) < 0.8 * box && veli.y < rest.y + 0.5 * box
        strayed = invited && !toStage
        const ground = toStage ? rest.y : barY, h = ground - veli.y
        if (reduced || h < 2) {
            if (toStage) seat(true)
            else veli.y = barY
            physical = ""
            react(click ? "click" : "softLanding")
            return
        }
        physical = "fall"
        const g = 2600 * pixelScale / 2, t = Math.sqrt(2 * h / g)
        if (Math.abs(vx) > 40) facingLeft = vx < 0
        fallY.from = veli.y; fallY.to = ground; fallY.duration = Math.round(t * 1000)
        fallX.from = veli.x; fallX.to = toStage ? rest.x : clampX(veli.x + vx * t * 0.5); fallX.duration = fallY.duration
        // From high up she flattens and rebounds inside the strip; from low down the fall bounces.
        impact = h > 3 * box ? "hardLanding" : "softLanding"
        const bounce = impact === "hardLanding" ? 0 : Math.min(5 * pixelScale, h * 0.06)
        bounceUp.duration = bounceDown.duration = bounce > 0 ? 110 : 0
        bounceUp.from = ground; bounceUp.to = ground - bounce
        bounceDown.from = ground - bounce; bounceDown.to = ground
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
        onFinished: { root.physical = ""; if (root.toStage && root.invited) root.seat(true); root.react(root.impact) }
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
        onFinished: {
            root.physical = ""
            if (root.toStage && root.invited && !root.onStage) root.seat(true)
            root.react("softLanding")
            root.moveHouse()
        }
    }
    Component.onCompleted: { lips = Qt.binding(mouthNow); volumeSeen = Backend.Player.volume; if (posed === "") react("hello"); else enter(pose) }
}
