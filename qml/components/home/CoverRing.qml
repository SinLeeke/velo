import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../glass"
import "../library"

// The covers of Inicio's stage: a closed ring seen from the stalls. One stands in front, its record
// out of the sleeve; the others recede in planes (Theme.stage.ring), low and near first, then high and
// far, and come round behind it. The wheel, a drag, the arrows or a click bring any of them to the
// front; the one in front opens. A fixed pool of pieces reads `cast`, so changing the cast loads
// pictures, never components. All of it is transforms; at rest nothing runs.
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
    readonly property var frontPiece: count > 0 ? cast[frontIndex] : null
    readonly property bool moving: position !== front || entry.running || out.running || leave.running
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
    Component.onCompleted: syncRecord()
    // Where the light goes with it: the front, drawn aside while the ring turns.
    readonly property real sway: Math.max(-1, Math.min(1, front - position)) * hero * 0.7
    readonly property real recordOut: Theme.stage.recordOut * hero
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
        if (!effectsAllowed || Theme.stage.arcEnter <= 0) { entrance = 1; return }
        entry.restart()
    }
    NumberAnimation { id: entry; target: ring; property: "entrance"; from: 0; to: 1; duration: Theme.stage.arcEnter + 4 * Theme.stage.arcStep }
    // The company on stage goes out, `change` brings the next one, and it walks in.
    property real stay: 1
    property var change: null
    readonly property alias leaving: leave.running
    function swap(how) {
        change = how
        if (!effectsAllowed || Theme.stage.arcEnter <= 0) { change(); snapPosition(); return }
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
        }
        syncRecord()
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
    readonly property bool sleeved: frontPiece !== null && frontPiece.kind !== "artist"
    readonly property bool settled: !drag.active && entrance === 1 && stay === 1
        && !entry.running && !leave.running && Math.abs(position - front) < 0.12
    property int recordOwner: -1
    property string recordUri: ""
    readonly property Item ownerPiece: recordOwner >= 0 && recordOwner < count && recordOwner < pieces.count
        ? pieces.itemAt(recordOwner) : null
    readonly property var ownerEntry: recordOwner >= 0 && recordOwner < count ? cast[recordOwner] : null
    readonly property bool ownerMatches: ownerEntry !== null && ownerEntry.kind !== "artist"
        && String(ownerEntry.uri || "") === recordUri
    readonly property bool wantRecord: sleeved && settled && recordOwner === frontIndex && ownerMatches
    property real drawn: 0
    NumberAnimation {
        id: out
        target: ring
        property: "drawn"
        easing.type: Easing.OutCubic
        onFinished: if (ring.drawn <= 0.01) ring.syncRecord()
    }
    function syncRecord() {
        const frontEntry = frontPiece
        const frontUri = frontEntry ? String(frontEntry.uri || "") : ""
        // If the piece that owned the record was replaced or removed from the cast, tuck at once.
        if (recordOwner >= 0 && !ownerMatches) {
            out.stop()
            drawn = 0
            recordOwner = -1
            recordUri = ""
        }
        // Only hand the vinyl to the new front cover once it is fully tucked behind the old one.
        if (drawn <= 0.01 && (recordOwner !== frontIndex || recordUri !== frontUri)) {
            if (frontEntry && frontEntry.kind !== "artist") {
                recordOwner = frontIndex
                recordUri = frontUri
            } else {
                recordOwner = -1
                recordUri = ""
            }
        }
        const goal = wantRecord ? 1 : 0
        if (!effectsAllowed || Theme.stage.recordShow <= 0) {
            out.stop()
            drawn = goal
            if (drawn <= 0.01 && frontEntry && frontEntry.kind !== "artist"
                    && (recordOwner !== frontIndex || recordUri !== frontUri)) {
                recordOwner = frontIndex
                recordUri = frontUri
                drawn = wantRecord ? 1 : 0
            }
            return
        }
        if (Math.abs(drawn - goal) < 0.001) {
            out.stop()
            drawn = goal
            return
        }
        if (out.running && out.to === goal) return
        const full = goal > 0.5 ? Theme.stage.recordShow : Theme.stage.recordHide
        const span = Math.abs(goal - drawn)
        out.stop()
        out.from = drawn
        out.to = goal
        out.duration = Math.max(1, Math.round(full * span))
        out.start()
    }
    onFrontIndexChanged: syncRecord()
    onFrontPieceChanged: syncRecord()
    onSettledChanged: syncRecord()
    onCastChanged: syncRecord()
    onCountChanged: syncRecord()
    onDrawnChanged: if (drawn <= 0.01 && !out.running) syncRecord()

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
            readonly property var entry: present ? ring.cast[index] : null
            readonly property string kind: entry ? entry.kind : ""
            readonly property string label: entry ? entry.name : ""
            readonly property string role: entry ? entry.type : ""
            readonly property real off: present ? ring.around(index - ring.position) : 99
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
                const span = Theme.stage.arcEnter + 4 * Theme.stage.arcStep
                const t = span <= 0 ? 1 : Math.max(0, Math.min(1, (ring.entrance * span - Math.min(4, away) * Theme.stage.arcStep) / Math.max(1, Theme.stage.arcEnter)))
                return 1 - Math.pow(1 - t, 4)
            }
            property real rise: hovered || visualFocus ? 1 : 0
            Behavior on rise { enabled: ring.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }

            visible: present && fade > 0.01
            readonly property real fade: come * Math.max(0, Math.min(1, (ring.planes + 0.75 - away) * 1.6))
            opacity: fade * ring.stay
            enabled: fade > 0.5
            z: 100 - away * 10
            width: ring.hero
            height: ring.hero
            // The record needs its room: what stands at its side makes way.
            readonly property real aside: hand > 0 ? Theme.stage.recordRoom * ring.hero * Math.min(1, away) : 0
            x: ring.middle - width / 2 + hand * ring.at(ring.places.x, away) * ring.hero * (0.72 + 0.28 * come) + aside
               - ring.look * (Theme.stage.parallaxFar + (Theme.stage.parallaxNear - Theme.stage.parallaxFar) * near)
            y: ring.floorAt - height - ring.at(ring.places.base, away) * ring.hero + (1 - come) * Theme.px(70) + (1 - ring.stay) * Theme.px(26)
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
                    transform: Rotation {
                        origin.x: body.width / 2
                        origin.y: body.height * 0.6
                        axis { x: 0; y: 1; z: 0 }
                        angle: -piece.hand * ring.at(ring.places.turn, piece.away) * (1 - 0.55 * piece.rise)
                    }
                    CoverPiece {
                        id: art
                        width: body.width
                        height: body.height
                        source: piece.entry ? piece.entry.imageUrl : ""
                        heart: piece.kind === "liked"
                        portrait: piece.kind === "artist"
                        fallback: piece.kind === "artist" ? Qt.resolvedUrl("../../icons/person.svg") : Qt.resolvedUrl("../../icons/library_music.svg")
                        decode: piece.pieceDecode
                        lift: Theme.px(12) * piece.rise * (piece.first ? 0.4 : 1)
                        y: -lift
                        shade: ring.at(ring.places.shade, piece.away) * (1 - 0.8 * piece.rise)
                        // Only what stands on the polished floor is mirrored in it.
                        mirror: 0.34 * Math.max(0, 1 - ring.at(ring.places.base, piece.away) * 5)
                        gloss: piece.rise
                        glossAt: under.hovered
                            ? Qt.point((under.point.position.x / Math.max(1, piece.width) - 0.5) / piece.near + 0.5,
                                       (under.point.position.y / Math.max(1, piece.height) - 1) / piece.near + 1)
                            : Qt.point(0.5, 0.2)
                        // «Tus me gusta» brings its own light, wherever it stands.
                        glow: piece.away < 0.5 ? 0.5 + 0.5 * Theme.v6.bass : heart ? 0.45 : 0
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
                            uri: piece.entry ? piece.entry.uri : ""
                            name: piece.label
                            shown: piece.away < 0.3
                            // A song is a link, not a context.
                            selfPlays: piece.kind !== "track"
                            onPlayRequested: Backend.Library.openLink(uri)
                        }
                    }
                }
            }
        }
    }
    Item {
        id: record
        objectName: "stageRecord"
        parent: ring.ownerPiece && ring.ownerPiece.body ? ring.ownerPiece.body : ring
        z: -1
        width: ring.hero * 0.95
        height: width
        x: (ring.hero - width) / 2 + ring.recordOut * ring.drawn
        y: (ring.hero - height) / 2 - (ring.ownerPiece ? ring.ownerPiece.art.lift : 0)
        visible: ring.ownerPiece !== null && ring.ownerPiece.visible && ring.drawn > 0.01 && ring.entrance > 0.5
        opacity: 1
        readonly property int labelDecodePx: Math.max(1, Math.ceil(ring.quantizeDecode(ring.hero * 0.38) * Math.max(1, Screen.devicePixelRatio)))
        Image {
            id: label
            visible: false
            source: ring.ownerEntry && ring.ownerEntry.kind !== "liked" ? ring.ownerEntry.imageUrl : ""
            sourceSize: Qt.size(record.labelDecodePx, record.labelDecodePx)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            mipmap: true
            smooth: true
        }
        ShaderEffect {
            id: disc
            anchors.fill: parent
            property var source: label
            property real spin: 0
            property real pulse: Theme.v6.bass
            property real hasArt: label.status === Image.Ready ? 1 : 0
            property real side: width * Math.max(1, Screen.devicePixelRatio)
            property color lightA: Theme.light.a
            property color lightB: Theme.light.b
            fragmentShader: Qt.resolvedUrl("../glass/shaders/disc.frag.qsb")
            readonly property bool turns: record.visible && ring.effectsAllowed && Theme.v6.live && Backend.Player.isPlaying
            // It stops where it is and goes on from there.
            FrameAnimation { running: disc.turns; onTriggered: disc.spin = (disc.spin + 2 * Math.PI * frameTime * 1000 / Theme.stage.recordTurn) % (2 * Math.PI) }
        }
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
