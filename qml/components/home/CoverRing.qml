import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../glass"
import "../library"
import "vinyl.js" as Vinyl

// The covers of Inicio's stage: a closed ring seen from the stalls. One stands in front, its record
// out of the sleeve; the others recede in planes (Theme.stage.ring), low and near first, then high and
// far, and come round behind it. The wheel, a drag, the arrows or a click bring any of them to the
// front; the one in front opens. A fixed pool of pieces reads `cast`, so changing the cast loads
// pictures, never components. All of it is transforms; at rest nothing runs.
//
// What it does when a cover arrives (Theme.vinyl), one movement: the sleeve leans, its record slides
// out past its place and comes back, with a push that dies away. If that list is the one that sounds
// it comes further out, the arm lands on it and the covers at its side make way. Pressing play sends
// it whole out of the sleeve before it settles. A record is always back in before the next comes out.
// An artist stands in a liquid instead of a sleeve; «Tus me gusta» has a heart.
Item {
    id: ring
    property var cast: []                          // [{ kind, objectId, name, by, imageUrl, uri }]
    property real hero: 240
    property real middle: width / 2
    property real floorAt: height
    property int planes: 4                         // at each side
    property var places: Theme.stage.ring
    property real unit: 1
    property bool effectsAllowed: true
    property bool wheelTurns: true
    readonly property int count: cast.length
    readonly property bool closed: count >= 5
    property int front: 0                          // unbounded: one more than the last is the first
    property real position: front
    property real entrance: 1
    property real look: 0
    readonly property int frontIndex: count > 0 ? ((front % count) + count) % count : 0
    readonly property var frontPiece: count > 0 ? cast[frontIndex] || null : null
    readonly property bool moving: position !== front || entry.running || outgo.running || tuck.running || leave.running
    // Quantized decode tiers follow each cover's real plane size without thrashing on resize
    // or spending hero-sized textures on small distant covers.
    function quantizeDecode(px) {
        const step = Math.max(32, Theme.px(64))
        return Math.max(step, Math.ceil(px / step) * step)
    }
    readonly property real heroDecode: quantizeDecode(hero)
    readonly property real nearDecode: quantizeDecode(hero * places.size[1])
    readonly property real farDecode: quantizeDecode(hero * places.size[2])
    readonly property real decodeSide: heroDecode
    Component.onCompleted: { syncRecord(); syncAura(); aim(speedGoal) }
    // Where the light goes with it: the front, drawn aside while the ring turns.
    readonly property real sway: Math.max(-1, Math.min(1, front - position)) * hero * 0.7
    signal opened(Item piece, var entry)
    signal menuRequested(Item piece, var entry, real x, real y)
    signal focused()

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Escenario")

    function around(d) { return closed ? ((d % count) + count * 1.5) % count - count / 2 : d }
    function turn(by) { front = closed ? front + by : Math.max(0, Math.min(count - 1, front + by)) }
    function face(index) { front += Math.round(around(index - front)) }
    // Between two places of the ring, `a` places from the front.
    function at(list, a) {
        const i = Math.min(list.length - 1, Math.floor(a)), j = Math.min(list.length - 1, i + 1), f = a - Math.floor(a)
        return list[i] + (list[j] - list[i]) * f * f * (3 - 2 * f) * 0.5 + (list[j] - list[i]) * f * 0.5
    }

    property bool snapping: false
    function snapPosition() {
        snapping = true
        position = Qt.binding(() => front)
        snapping = false
    }
    Behavior on position {
        enabled: ring.effectsAllowed && !drag.active && !ring.snapping
        SpringAnimation { spring: Theme.stage.arcSpring.spring; damping: Theme.stage.arcSpring.damping; epsilon: 0.0015 }
    }
    // They walk in from the dark, the front one first.
    function enter() {
        if (!effectsAllowed || Theme.vinyl.enter <= 0) { entrance = 1; return }
        entry.restart()
    }
    NumberAnimation { id: entry; target: ring; property: "entrance"; from: 0; to: 1; duration: Math.max(1, Theme.vinyl.enter) }
    // They come round to their places as they come in.
    readonly property real swirl: closed && entrance < 1 ? Theme.vinyl.enterSwirl * Math.pow(1 - entrance, 3) : 0

    // How fast it turns (-1..1), smoothed: covers have weight, they lean against the movement.
    property real pace: 0
    property real _was: position
    FrameAnimation {
        running: ring.effectsAllowed && (ring.position !== ring.front || ring.pace !== 0)
        onRunningChanged: if (running) ring._was = ring.position; else ring.pace = 0
        onTriggered: {
            const now = Math.max(-1, Math.min(1, (ring.position - ring._was) / Math.max(0.004, frameTime) / Theme.vinyl.pace))
            ring._was = ring.position
            ring.pace += (now - ring.pace) * Math.min(1, frameTime * 14)
            if (Math.abs(ring.pace) < 0.004 && ring.position === ring.front) ring.pace = 0
        }
    }
    // The company on stage goes out, `change` brings the next one, and it walks in.
    property real stay: 1
    property var change: null
    readonly property alias leaving: leave.running
    function swap(how) {
        change = how
        if (!effectsAllowed || Theme.vinyl.enter <= 0) { change(); snapPosition(); return }
        entry.stop()
        leave.restart()
    }
    SequentialAnimation {
        id: leave
        NumberAnimation { target: ring; property: "stay"; to: 0; duration: Theme.stage.recordHide; easing.type: Easing.InCubic }
        ScriptAction { script: { ring.entrance = 0; ring.stay = 1; ring.change(); ring.snapPosition(); ring.enter() } }
    }
    onEffectsAllowedChanged: {
        if (!effectsAllowed) {
            if (leave.running) { leave.stop(); if (change) change(); snapPosition() }
            entry.stop(); entrance = 1; stay = 1
            launching.stop(); launch = 0; flare = 0
            tipping.stop(); tip = 0
            aim(0)
        }
        syncRecord()
        syncAura()
    }

    DragHandler {
        id: drag
        target: null
        yAxis.enabled: false
        property int from: 0
        onActiveChanged: {
            if (active) { from = ring.front; return }
            ring.position = Qt.binding(() => ring.front)
        }
        onActiveTranslationChanged: {
            if (!active) return
            const steps = -activeTranslation.x / (ring.hero * 0.7)
            ring.position = ring.closed ? from + steps : Math.max(-0.3, Math.min(ring.count - 0.7, from + steps))
            ring.front = ring.closed ? Math.round(from + steps) : Math.max(0, Math.min(ring.count - 1, Math.round(from + steps)))
        }
    }
    WheelHandler {
        enabled: ring.wheelTurns && ring.count > 1
        property real sum: 0
        onWheel: event => {
            sum += Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y
            if (Math.abs(sum) >= 120) { ring.turn(sum > 0 ? -1 : 1); sum = 0 }
        }
    }

    // ---- the record of the one in front: parented inside its sleeve (z: -1) so it always stays
    // behind its own cover and never detaches or passes over another piece during fast turns.
    readonly property bool sleeved: !!frontPiece && frontPiece.kind !== "artist"
    readonly property bool settled: !drag.active && entrance >= 0.96 && stay === 1
        && !leave.running && Math.abs(position - front) < 0.26
    property int recordOwner: -1
    property string recordUri: ""
    readonly property Item ownerPiece: recordOwner >= 0 && recordOwner < count && recordOwner < pieces.count
        ? pieces.itemAt(recordOwner) : null
    readonly property var ownerEntry: recordOwner >= 0 && recordOwner < count ? cast[recordOwner] || null : null
    readonly property bool ownerMatches: !!ownerEntry && ownerEntry.kind !== "artist"
        && String(ownerEntry.uri || "") === recordUri
    readonly property bool wantRecord: sleeved && settled && recordOwner === frontIndex && ownerMatches
    property real drawn: 0                         // 0 in its sleeve, 1 out (it goes past and comes back)
    SequentialAnimation {
        id: outgo
        PauseAnimation { duration: Theme.vinyl.lead }
        SpringAnimation { target: ring; property: "drawn"; to: 1; spring: Theme.vinyl.weight.spring; damping: Theme.vinyl.weight.damping; epsilon: Theme.vinyl.weight.epsilon }
    }
    NumberAnimation { id: tuck; target: ring; property: "drawn"; to: 0; easing.type: Easing.InOutQuad; onFinished: ring.syncRecord() }
    function own(index, uri) {
        recordOwner = index
        recordUri = uri
        launching.stop()
        launch = 0
        flare = 0
    }
    function syncRecord() {
        const frontEntry = frontPiece || null, sleeve = frontEntry !== null && frontEntry.kind !== "artist"
        const frontUri = frontEntry ? String(frontEntry.uri || "") : ""
        // If the piece that owned the record was replaced or removed from the cast, tuck at once.
        if (recordOwner >= 0 && !ownerMatches) {
            outgo.stop(); tuck.stop()
            drawn = 0
            own(-1, "")
        }
        // Only hand the vinyl to the new front cover once it is fully tucked behind the old one.
        if (drawn <= 0.01 && (recordOwner !== frontIndex || recordUri !== frontUri)) own(sleeve ? frontIndex : -1, sleeve ? frontUri : "")
        // Worked out here: `wantRecord` may not have heard yet of what has just changed.
        const wants = () => sleeve && settled && recordOwner === frontIndex && recordUri === frontUri
        const goal = wants() ? 1 : 0
        if (!effectsAllowed || Theme.vinyl.tuck <= 0) {
            outgo.stop(); tuck.stop()
            drawn = goal
            if (drawn <= 0.01 && sleeve && (recordOwner !== frontIndex || recordUri !== frontUri)) {
                own(frontIndex, frontUri)
                drawn = wants() ? 1 : 0
            }
            return
        }
        if (goal === 1) {
            if (outgo.running || drawn === 1) return
            tuck.stop()
            outgo.start()
            tipping.restart()
            if (speedGoal === 0) { speed = Theme.vinyl.shove; aim(0) }
        } else {
            if (tuck.running) return
            outgo.stop()
            if (drawn === 0) return
            tuck.duration = Math.max(1, Math.round(Theme.vinyl.tuck * Math.min(1, 0.4 + 0.6 * Math.abs(drawn))))
            tuck.start()
        }
    }

    // ---- the list in front is the one that sounds: its record plays
    readonly property bool sounding: Vinyl.sounds(frontPiece, String(Backend.Player.contextUri), String(Backend.Player.trackUri)) && Backend.Player.hasSession
    property string asked: ""                      // pressed play here: it does not wait for Spotify's answer
    readonly property bool hosting: sounding || (asked !== "" && !!frontPiece && frontPiece.uri === asked)
    onSoundingChanged: if (sounding) asked = ""
    Timer { id: patience; interval: Theme.vinyl.launchWait; running: ring.asked !== ""; onTriggered: ring.asked = "" }
    readonly property real deckGoal: hosting && wantRecord ? 1 : 0
    property real deck: deckGoal
    Behavior on deck { enabled: ring.effectsAllowed && Theme.motion.scale > 0; SpringAnimation { spring: Theme.vinyl.settle.spring; damping: Theme.vinyl.settle.damping; epsilon: Theme.vinyl.settle.epsilon } }
    property real launch: 0                        // whole out of its sleeve
    property real flare: 0                         // and shining
    function throwOut(uri) {
        asked = uri
        if (!effectsAllowed || Theme.vinyl.launchOut <= 0 || !wantRecord) return
        launching.restart()
        tipping.restart()
        aim(Theme.vinyl.burst)
    }
    SequentialAnimation {
        id: launching
        ParallelAnimation {
            NumberAnimation { target: ring; property: "launch"; to: 1; duration: Math.max(1, Theme.vinyl.launchOut); easing.type: Easing.OutBack; easing.overshoot: 1.1 }
            NumberAnimation { target: ring; property: "flare"; to: 1; duration: Math.max(1, Theme.vinyl.launchOut); easing.type: Easing.OutQuad }
        }
        PauseAnimation { duration: Theme.vinyl.launchHold }
        ScriptAction { script: ring.aim(ring.speedGoal) }
        ParallelAnimation {
            NumberAnimation { target: ring; property: "launch"; to: 0; duration: Math.max(1, Theme.vinyl.launchBack); easing.type: Easing.InOutCubic }
            NumberAnimation { target: ring; property: "flare"; to: 0; duration: Math.max(1, Theme.vinyl.launchBack * 1.4); easing.type: Easing.InOutQuad }
        }
    }
    // The sleeve leans to let it out, and stands again.
    property real tip: 0
    SequentialAnimation {
        id: tipping
        NumberAnimation { target: ring; property: "tip"; to: 1; duration: Math.max(1, Theme.vinyl.tipIn); easing.type: Easing.OutCubic }
        NumberAnimation { target: ring; property: "tip"; to: 0; duration: Math.max(1, Theme.vinyl.tipOut); easing.type: Easing.InOutCubic }
    }
    // It speeds up and slows down with inertia; it stops where it is and goes on from there.
    property real speed: 0
    readonly property bool musical: effectsAllowed && Theme.v6.live && Backend.Player.isPlaying
    readonly property real speedGoal: !musical ? 0 : hosting ? 1 : Theme.vinyl.idle
    onSpeedGoalChanged: if (!launching.running || speedGoal === 0) aim(speedGoal)
    NumberAnimation { id: spinning; target: ring; property: "speed" }
    function aim(goal) {
        spinning.stop()
        if (!effectsAllowed || Theme.vinyl.spinUp <= 0) { speed = 0; return }
        if (speed === goal) return
        spinning.to = goal
        spinning.duration = goal > speed ? (goal > 1.5 ? Theme.vinyl.launchOut : Theme.vinyl.spinUp) : Theme.vinyl.spinDown
        spinning.easing.type = goal > speed ? Easing.InOutQuad : Easing.OutQuad
        spinning.start()
    }
    property real spin: 0.6
    FrameAnimation {
        running: ring.speed > 0.001 && ring.effectsAllowed && (record.visible || aura.visible)
        onTriggered: {
            ring.spin = (ring.spin + 2 * Math.PI * ring.speed * frameTime * 1000 / Theme.vinyl.turn) % (4 * Math.PI)
            if (aura.visible) aura.phase = (aura.phase + 2 * Math.PI * ring.speed * frameTime * 1000 / Theme.vinyl.auraTurn * 2) % (2 * Math.PI)
        }
    }
    // How far out it is, in covers, and the room that takes.
    readonly property real reach: drawn * (Theme.vinyl.show + Theme.vinyl.play * deck) + Math.min(1, drawn) * Theme.vinyl.launch * launch
    readonly property real makeWay: Theme.vinyl.room[0] + Theme.vinyl.room[1] * drawn + Theme.vinyl.room[2] * deck * Math.min(1, drawn) + Theme.vinyl.room[3] * launch * Math.min(1, drawn)
    readonly property real shift: -(makeWay - Theme.stage.recordRoom) * 0.62

    // With the music stopped its light goes down.
    property real alight: Backend.Player.isPlaying ? 1 : Theme.vinyl.ember
    Behavior on alight { enabled: ring.effectsAllowed && Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.vinyl.tipOut); easing.type: Easing.InOutQuad } }
    // The room's spotlights lean towards the record that plays.
    readonly property real lampTo: (0.34 * deck * Math.min(1, drawn) + 0.30 * flare) * hero

    // ---- an artist in front: the liquid opens round the portrait
    property int auraOwner: -1
    readonly property bool wantAura: !!frontPiece && frontPiece.kind === "artist" && settled && auraOwner === frontIndex
    readonly property real auraGoal: !wantAura ? 0 : hosting ? 1.7 : 1
    property real bloom: 0
    SpringAnimation { id: opening; target: ring; property: "bloom"; spring: Theme.vinyl.bloom.spring; damping: Theme.vinyl.bloom.damping; epsilon: Theme.vinyl.bloom.epsilon }
    NumberAnimation { id: closing; target: ring; property: "bloom"; to: 0; duration: Math.max(1, Theme.vinyl.tuck); easing.type: Easing.InOutQuad; onFinished: ring.syncAura() }
    function syncAura() {
        if (bloom <= 0.01 && auraOwner !== frontIndex) auraOwner = !!frontPiece && frontPiece.kind === "artist" ? frontIndex : -1
        opening.stop(); closing.stop()
        if (!effectsAllowed || Theme.vinyl.tuck <= 0) { bloom = auraGoal; return }
        if (auraGoal === 0) { if (bloom !== 0) closing.start(); return }
        opening.to = auraGoal
        opening.start()
        if (speedGoal === 0) { speed = Theme.vinyl.shove; aim(0) }
    }
    onAuraGoalChanged: syncAura()

    // ---- a cover at the sides, pointed at, lets its record be seen
    property int peekOwner: -1
    readonly property int peekWanted: pointed !== null && !pointed.first && pointed.kind !== "artist" && Math.abs(position - front) < 0.04 ? pointed.index : -1
    property real peek: 0
    Behavior on peek { enabled: ring.effectsAllowed && Theme.motion.scale > 0; SpringAnimation { spring: Theme.vinyl.leaf.spring; damping: Theme.vinyl.leaf.damping; epsilon: Theme.vinyl.leaf.epsilon } }
    function syncPeek() {
        if (peekWanted < 0) { peek = 0; return }
        if (peekOwner !== peekWanted && peek > 0.02 && effectsAllowed) { peek = 0; return }
        peekOwner = peekWanted
        peek = 1
    }
    onPeekWantedChanged: syncPeek()
    onPeekChanged: if (peek <= 0.02 && peekWanted >= 0 && peekOwner !== peekWanted) Qt.callLater(syncPeek)

    onFrontIndexChanged: { syncRecord(); syncAura() }
    onFrontPieceChanged: { syncRecord(); syncAura() }
    onSettledChanged: syncRecord()
    onCastChanged: { syncRecord(); syncAura() }
    onCountChanged: syncRecord()
    onDrawnChanged: if (drawn <= 0.01 && !outgo.running && !tuck.running) syncRecord()

    // A click that brought a piece to the front leaves it a moment to be opened by the second one,
    // which falls where the piece was.
    property int faced: -1
    property double facedAt: 0
    function press(index, art) {
        const quick = Date.now() - facedAt < Application.styleHints.mouseDoubleClickInterval
        const target = quick && faced >= 0 ? faced : index
        if (target === frontIndex && (quick || Math.abs(position - front) < 0.6)) { faced = -1; opened(pieces.itemAt(target).art, cast[target]); return }
        faced = index
        facedAt = Date.now()
        face(index)
    }

    property Item pointed: null
    Repeater {
        id: pieces
        model: Theme.stage.pool
        onCountChanged: ring.syncRecord()
        delegate: T.AbstractButton {
            id: piece
            objectName: "homeQuickTile" + index
            required property int index
            readonly property bool present: index < ring.count
            readonly property var entry: present ? ring.cast[index] || null : null
            readonly property string kind: entry ? entry.kind : ""
            readonly property string label: entry ? entry.name : ""
            readonly property string role: entry ? entry.type : ""
            readonly property real off: present ? ring.around(index - ring.position + ring.swirl) : 99
            readonly property real away: Math.abs(off)
            readonly property int hand: off < 0 ? -1 : 1
            readonly property real near: present ? ring.at(ring.places.size, away) : 0       // its size, 1 in front
            readonly property bool first: index === ring.frontIndex
            readonly property alias art: art
            readonly property alias body: body
            readonly property real pieceDecode: !piece.visible ? ring.farDecode
                : piece.first || piece.away < 0.75 ? ring.heroDecode
                : piece.away < 1.75 ? ring.nearDecode
                : ring.farDecode
            readonly property real come: {
                const span = Theme.vinyl.enter
                const t = span <= 0 ? 1 : Math.max(0, Math.min(1, (ring.entrance * span - Math.min(4, Math.abs(ring.around(index - ring.position))) * Theme.vinyl.enterStep) / Math.max(1, span - 4 * Theme.vinyl.enterStep)))
                return 1 - Math.pow(1 - t, 4)
            }
            property real rise: hovered || visualFocus ? 1 : 0
            Behavior on rise { enabled: ring.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }

            visible: present && fade > 0.01
            // Things, not ghosts: they are solid at once and the light finds them as they come.
            readonly property real lit: come * come * ring.stay
            readonly property real fade: Math.min(1, come * 5) * Math.max(0, Math.min(1, (ring.planes + 0.75 - away) * 1.6))
            opacity: fade * Math.min(1, ring.stay * 2)
            enabled: fade > 0.5
            z: 100 - away * 10
            width: ring.hero
            height: ring.hero
            // The record needs its room: what stands at its side makes way, and the group keeps its middle.
            readonly property real aside: ((hand > 0 ? ring.makeWay * ring.at(Theme.vinyl.yieldTo, away) * Math.min(1, away) : 0)
                                           + ring.shift * ring.at(Theme.vinyl.drift, away)) * ring.hero
            x: ring.middle - width / 2 + hand * ring.at(ring.places.x, away) * ring.hero * (0.72 + 0.28 * come) + aside
               - ring.look * (Theme.stage.parallaxFar + (Theme.stage.parallaxNear - Theme.stage.parallaxFar) * near)
            y: ring.floorAt - height - ring.at(ring.places.base, away) * ring.hero + (1 - come) * Theme.vinyl.enterRise * ring.hero + (1 - ring.stay) * Theme.px(26)
            hoverEnabled: true
            HoverHandler { id: under }
            onHoveredChanged: if (hovered) ring.pointed = piece; else if (ring.pointed === piece) ring.pointed = null
            // One Tab stop: the piece in front; the arrows turn the ring under it.
            focusPolicy: first ? Qt.TabFocus : Qt.NoFocus
            text: label
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2").arg(label).arg(role)
            Accessible.description: first ? qsTr("Abrir") : qsTr("Traer al frente")
            onActiveFocusChanged: if (activeFocus) ring.focused()
            function step(by) { ring.turn(by); Qt.callLater(() => { const next = pieces.itemAt(ring.frontIndex); if (next) next.forceActiveFocus(Qt.TabFocusReason) }) }
            Keys.onLeftPressed: step(-1)
            Keys.onRightPressed: step(1)
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onMenuPressed: ring.menuRequested(piece, entry, width / 2, height / 2)
            Keys.onPressed: event => { if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) { ring.menuRequested(piece, entry, width / 2, height / 2); event.accepted = true } }
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: ring.press(index, art)
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => ring.menuRequested(piece, piece.entry, point.position.x, point.position.y) }
            // The hit area is the cover as it is seen, not its full-size box.
            containmentMask: QtObject {
                function contains(point: point): bool {
                    const half = piece.width * piece.near / 2 * (piece.away > 0.5 ? 0.94 : 1)
                    return Math.abs(point.x - piece.width / 2) <= half && point.y >= piece.height - piece.height * piece.near && point.y <= piece.height
                }
            }
            contentItem: Item {
                Item {
                    id: body
                    width: parent.width
                    height: parent.height
                    transformOrigin: Item.Bottom
                    // The one in front breathes with the music.
                    scale: piece.near * (1 + 0.035 * piece.rise * (piece.first ? 0.4 : 1) + (piece.away < 0.5 ? Theme.stage.breath * Theme.v6.bass : 0)) * (piece.down ? Theme.feel.pressScaleWide : 1)
                    readonly property real turned: -piece.hand * ring.at(ring.places.turn, piece.away) * (1 - 0.55 * piece.rise) + Theme.vinyl.leanTurn * ring.pace
                    transform: [
                        Rotation {
                            origin.x: body.width / 2
                            origin.y: body.height * 0.6
                            axis { x: 0; y: 1; z: 0 }
                            angle: body.turned
                        },
                        Rotation { origin.x: body.width / 2; origin.y: body.height; angle: Theme.vinyl.lean * ring.pace * (0.5 + 0.5 * piece.near) }
                    ]
                    // The sleeve and what is on it: it leans by itself when its record leaves.
                    Item {
                    id: sleeve
                    anchors.fill: parent
                    readonly property bool lets: piece.index === ring.recordOwner
                    readonly property real turned: lets ? Theme.vinyl.tipTurn * ring.tip + Theme.vinyl.playTurn * ring.deck * Math.min(1, ring.drawn) : 0
                    transform: [
                        Rotation { origin.x: 0; origin.y: sleeve.height * 0.6; axis { x: 0; y: 1; z: 0 } angle: sleeve.turned },
                        Rotation { origin.x: 0; origin.y: sleeve.height; angle: sleeve.lets ? -Theme.vinyl.tip * ring.tip : 0 }
                    ]
                    CoverPiece {
                        id: art
                        width: body.width
                        height: body.height
                        source: piece.entry ? piece.entry.imageUrl : ""
                        heart: piece.kind === "liked"
                        bareHeart: true
                        portrait: piece.kind === "artist"
                        fallback: piece.kind === "artist" ? Qt.resolvedUrl("../../icons/person.svg") : Qt.resolvedUrl("../../icons/library_music.svg")
                        decode: piece.pieceDecode
                        lift: Theme.px(12) * piece.rise * (piece.first ? 0.4 : 1)
                        y: -lift
                        shade: 1 - (1 - ring.at(ring.places.shade, piece.away) * (1 - 0.8 * piece.rise)) * piece.lit
                        // Only what stands on the polished floor is mirrored in it.
                        mirror: 0.34 * Math.max(0, 1 - ring.at(ring.places.base, piece.away) * 5)
                        gloss: piece.rise
                        glossAt: under.hovered
                            ? Qt.point((under.point.position.x / Math.max(1, piece.width) - 0.5) / piece.near + 0.5,
                                       (under.point.position.y / Math.max(1, piece.height) - 1) / piece.near + 1)
                            : Qt.point(0.5, 0.2)
                        // «Tus me gusta» brings its own light, wherever it stands.
                        glow: piece.lit * (piece.away < 0.5 ? 0.5 + 0.5 * Theme.v6.bass : heart ? 0.45 : 0)
                        // A sleeve has a side, seen when it is turned; a portrait does not.
                        edge: portrait ? 0 : -Math.max(-1, Math.min(1, (body.turned + sleeve.turned) / 26)) * Theme.vinyl.card * width
                        sweep: 1.6 - 2.0 * piece.away
                    }
                    Loader {
                        active: piece.kind === "liked"
                        width: art.width * Theme.vinyl.heart
                        height: width
                        x: (art.width - width) / 2 + ring.look * Theme.px(4) * piece.near
                        y: art.y + (art.height - height) / 2
                        sourceComponent: LikedHeart {
                            awake: piece.away < 0.5
                            moves: ring.effectsAllowed
                            rise: Math.max(piece.rise, sleeve.lets ? Math.max(ring.tip, ring.flare) : 0)     // it leaps when it arrives
                            shade: art.shade
                            lean: ring.look
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -Theme.px(5)
                        visible: piece.visualFocus
                        radius: (art.portrait ? width / 2 : art.cornerRadius) + Theme.px(5)
                        color: Theme.library.clearPaint
                        border.width: Theme.stroke.focus / Math.max(0.4, piece.near)
                        border.color: Theme.focusRing
                    }
                    Loader {
                        // Keep the play disc wholly inside the cover's bottom-right corner (~4 % side, min 10 px).
                        readonly property real playInset: Math.max(10, Theme.px(10), Math.round(art.width * 0.04))
                        active: piece.away < 0.6 && piece.present
                        scale: Math.max(0.9, Math.min(1.4, ring.unit))
                        transformOrigin: Item.BottomRight
                        anchors.right: art.right
                        anchors.bottom: art.bottom
                        anchors.rightMargin: playInset
                        anchors.bottomMargin: playInset
                        sourceComponent: HoverPlayButton {
                            objectName: "homeQuickPlay"
                            overlayLensEnabled: false
                            size: "lg"
                            // Spotify calls «Tus me gusta» by another name while it sounds: with that one it offers to pause.
                            uri: !piece.entry ? "" : piece.kind === "liked" && ring.sounding && piece.first ? String(Backend.Player.contextUri) : piece.entry.uri
                            name: piece.label
                            shown: piece.away < 0.3
                            // A song is a link, not a context.
                            selfPlays: piece.kind !== "track"
                            onPlayRequested: Backend.Library.openLink(uri)
                            // Its own press already started it, or stopped it: the record answers.
                            onClicked: if (!Vinyl.sounds(piece.entry, wasContext, wasTrack)) ring.throwOut(piece.entry.uri)
                            property string wasContext: ""
                            property string wasTrack: ""
                            onPressed: { wasContext = String(Backend.Player.contextUri); wasTrack = String(Backend.Player.trackUri) }
                        }
                    }
                    }
                }
            }
        }
    }
    CoverDye {
        id: dye
        cover: ring.frontPiece ? ring.frontPiece.imageUrl : ""
        heart: !!ring.frontPiece && ring.frontPiece.kind === "liked"
    }
    VinylDisc {
        id: record
        objectName: "stageRecord"
        parent: ring.ownerPiece && ring.ownerPiece.body ? ring.ownerPiece.body : ring
        z: -1
        width: ring.hero * Theme.vinyl.disc
        height: width
        x: (ring.hero - width) / 2 + ring.reach * ring.hero
        y: (ring.hero - height) / 2 - (ring.ownerPiece ? ring.ownerPiece.art.lift : 0) - Theme.vinyl.hop * 0.7 * ring.launch * ring.hero
        visible: ring.ownerPiece !== null && ring.ownerPiece.visible && ring.drawn > 0.01 && ring.entrance > 0.5
        cover: ring.ownerEntry && ring.ownerEntry.kind !== "liked" ? ring.ownerEntry.imageUrl || "" : ""
        heart: !!ring.ownerEntry && ring.ownerEntry.kind === "liked"
        words: ring.recordUri
        // While it goes back its cover is no longer the one in front: it keeps its colours.
        Binding on toneA { when: ring.recordOwner === ring.frontIndex; value: dye.a; restoreMode: Binding.RestoreNone }
        Binding on toneB { when: ring.recordOwner === ring.frontIndex; value: dye.b; restoreMode: Binding.RestoreNone }
        decode: ring.quantizeDecode(ring.hero * 0.36)
        spin: ring.spin
        speed: ring.speed
        pulse: Theme.v6.bass
        halo: Math.min(1.5, 0.95 * ring.deck * ring.alight + 0.8 * ring.flare)
        scale: 1 + Theme.vinyl.hop * ring.launch
        mirror: 0.40
        floorAt: ring.hero - y
        turnLight: 0.35 * ring.look + 1.5 * (1 - Math.min(1, ring.drawn)) - 1.1 * ring.launch
        groove: arm.groove
        needle: arm.needle
        trail: arm.light * (0.75 + 0.25 * Theme.v6.bass)
    }
    Tonearm {
        id: arm
        objectName: "stageArm"
        parent: record.parent
        z: -0.5
        unit: ring.hero
        // It stands on the same deck as the record: it goes with it, never alone in the air.
        x: ring.hero * (0.5 + ring.reach - Math.min(1, ring.drawn) * Theme.vinyl.launch * ring.launch)
        y: ring.hero / 2
        visible: record.visible
        moves: ring.effectsAllowed
        present: ring.deckGoal > 0 && !launching.running
        playing: Backend.Player.isPlaying
        progress: here > 0 && Backend.Player.durationMs > 0 ? Backend.Player.positionMs / Backend.Player.durationMs : 0
        pulse: Theme.v6.bass
    }
    ArtistAura {
        id: aura
        objectName: "stageAura"
        readonly property Item owner: ring.auraOwner >= 0 && ring.auraOwner < ring.count && ring.auraOwner < pieces.count ? pieces.itemAt(ring.auraOwner) : null
        parent: owner && owner.body ? owner.body : ring
        z: -1
        width: ring.hero
        height: width
        visible: owner !== null && owner.visible && ring.bloom > 0.004 && ring.entrance > 0.5
        open: ring.bloom
        pulse: Theme.v6.bass
        Binding on toneA { when: ring.auraOwner === ring.frontIndex; value: dye.a; restoreMode: Binding.RestoreNone }
        Binding on toneB { when: ring.auraOwner === ring.frontIndex; value: dye.b; restoreMode: Binding.RestoreNone }
    }
    CoverDye {
        id: peekDye
        cover: peekDisc.entry ? peekDisc.entry.imageUrl : ""
        heart: !!peekDisc.entry && peekDisc.entry.kind === "liked"
    }
    VinylDisc {
        id: peekDisc
        objectName: "stagePeek"
        readonly property Item owner: ring.peekOwner >= 0 && ring.peekOwner < ring.count && ring.peekOwner < pieces.count ? pieces.itemAt(ring.peekOwner) : null
        readonly property var entry: ring.peekOwner >= 0 && ring.peekOwner < ring.count ? ring.cast[ring.peekOwner] || null : null
        readonly property int hand: owner ? owner.hand : 1
        parent: owner && owner.body ? owner.body : ring
        z: -1
        width: ring.hero * Theme.vinyl.disc
        height: width
        x: (ring.hero - width) / 2 + hand * Theme.vinyl.peek * ring.peek * ring.hero
        y: (ring.hero - height) / 2 - (owner ? owner.art.lift : 0)
        visible: owner !== null && owner.visible && ring.peek > 0.02
        cover: entry && entry.kind !== "liked" ? entry.imageUrl || "" : ""
        heart: !!entry && entry.kind === "liked"
        words: entry ? String(entry.uri || "") : ""
        toneA: peekDye.a
        toneB: peekDye.b
        decode: ring.quantizeDecode(ring.hero * 0.2)
        spin: 0.6 + hand * 1.4 * ring.peek
        turnLight: 0.6 * hand * (1 - ring.peek)
        halo: 0.65 * Math.min(1, ring.peek)
    }
    // The name of the piece under the pointer, over it. The one in front has the big title.
    Item {
        id: tag
        objectName: "stageTag"
        readonly property bool shown: ring.pointed !== null && !ring.pointed.first && Math.abs(ring.position - ring.front) < 0.5
        property string words: ""
        property real px: 0
        property real py: 0
        function take() {
            if (!shown) return
            const p = ring.pointed
            words = p.label
            px = p.x + p.width / 2
            py = p.y + p.height * (1 - p.near) - Theme.px(16)
        }
        onShownChanged: take()
        Connections { target: ring; function onPointedChanged() { tag.take() } }
        z: 300
        width: Math.min(Theme.px(260), tagText.implicitWidth + 2 * Theme.px(13))
        height: Theme.px(32)
        x: Math.round(Math.max(0, Math.min(ring.width - width, px - width / 2)))
        y: Math.round(Math.max(0, py - height))
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Math.max(1, Theme.motion.instant) } }
        Rectangle { anchors.fill: parent; radius: Theme.px(11); color: Theme.surface2; opacity: 0.96 }
        LibraryLabel { id: tagText; x: Theme.px(13); width: parent.width - 2 * x; anchors.verticalCenter: parent.verticalCenter; text: tag.words; font.weight: Theme.type.semibold }
    }
}
