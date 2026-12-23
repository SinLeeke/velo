import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../glass"
import "../library"
import ".."

// «Tus playlists»: a crate of records seen from its near corner. The sleeves stand one behind another
// down to the back of the room; the one pointed at comes up out of the row, turns to you and says what
// it is, and those behind it make way. Click or Enter opens it, the arrows leaf through them.
// The row is `along(t)`, t sleeves deep; which one is up is `look`, on a spring: passing the pointer
// over them leafs through them all. Only the sleeves in sight exist.
FocusScope {
    id: crate
    property alias model: list.model
    readonly property alias count: list.count
    property bool effectsAllowed: true
    property bool inView: true
    property bool steady: true
    property bool seen: true
    property real unit: 1
    property color lightA: Theme.light.a
    property color lightB: Theme.light.b
    signal opened(Item piece, string playlistId, string owner)
    signal menuRequested(Item piece, var entry, real x, real y)

    readonly property real side: Math.round(Theme.scenes.crateSide * unit)
    readonly property real floorY: side * (1 + Theme.scenes.crateRise) + Theme.scenes.crateSky * unit
    height: floorY + side * 0.26
    readonly property real climb: side * Theme.scenes.crateClimb   // the floor, seen from above, rises to the back
    function floorAt(t) { return floorY - climb * (1 - size(t)) }
    readonly property int deep: Theme.scenes.crateDeep
    readonly property real back: Theme.scenes.crateBack          // how fast they shrink
    readonly property real near_: side * 0.51                    // the front one's middle
    readonly property real far_: Math.max(width * Theme.scenes.crateFar, side * 3)
    readonly property real half_: side * 0.5 * Math.cos(Theme.scenes.crateTurn * Math.PI / 180)
    readonly property real apart: side * Theme.scenes.crateGap
    function size(t) { return 1 / (1 + back * t) }
    function along(t) { return far_ - (far_ - near_) * size(t) }
    // Up, even a far one comes near enough to be seen.
    function risen(t) { return Math.max(size(t), Math.min(1, Theme.scenes.crateNear + 0.18 * size(t))) }

    // Until someone chooses: the one that plays, if it is near, else the first.
    property int chosen: -1
    readonly property int playing: { list.count; const uri = Backend.Player.contextUri; if (uri !== "") for (let i = 0; i < list.count; ++i) { const s = list.itemAt(i); if (s && s.uri === uri) return i } return -1 }
    readonly property int current: count === 0 ? -1 : chosen >= 0 && chosen < count ? chosen : Math.max(0, playing)
    readonly property var piece: current >= 0 && list.count > current ? list.itemAt(current) : null
    readonly property url light: piece ? piece.imageUrl : ""
    // The lamp: behind the row, never behind the words.
    readonly property rect lampSpot: { const x = along(current - first); return Qt.rect(x - side * 1.35, floorY - side * 0.90, side * 3.5, side * 0.80) }

    // More sleeves than the crate shows: it rolls to the one asked for.
    property int first: 0
    readonly property int last: Math.max(0, count - deep)
    onCurrentChanged: reach()
    onCountChanged: { first = Math.min(first, last); reach() }
    function reach() {
        if (current < 0) return
        if (current < first) first = current
        else if (current > first + deep - 1) first = Math.min(last, current - deep + 1)
    }
    property real roll: first
    property real look: current
    property real up: entrance >= 0.62 ? 1 : 0
    Behavior on roll { enabled: crate.effectsAllowed; SpringAnimation { spring: Theme.scenes.crateSpring.spring; damping: Theme.scenes.crateSpring.damping; epsilon: 0.001 } }
    Behavior on look { enabled: crate.effectsAllowed; SpringAnimation { spring: Theme.scenes.crateSpring.spring; damping: Theme.scenes.crateSpring.damping; epsilon: 0.001 } }
    Behavior on up { enabled: crate.effectsAllowed; SpringAnimation { spring: Theme.scenes.crateSpring.spring; damping: 0.30; epsilon: 0.001 } }
    readonly property bool moving: look !== current || roll !== first || arrive.running || up !== 1

    property real entrance: 0
    function come() {
        if (!seen || entrance > 0 || arrive.running) return
        if (effectsAllowed && Theme.scenes.enter > 0) arrive.restart()
        else entrance = 1
    }
    onSeenChanged: come()
    onEffectsAllowedChanged: if (!effectsAllowed && arrive.running) { arrive.stop(); entrance = 1 }
    Component.onCompleted: { come(); reach() }
    NumberAnimation { id: arrive; target: crate; property: "entrance"; from: 0.001; to: 1; duration: Theme.scenes.enter }
    function arrival(t) { const a = Math.max(0, Math.min(1, entrance * 2.6 - Math.min(t, 16) * 0.10)); return 1 - Math.pow(1 - a, 3) }

    // What lies under a point, as it stands when everything has settled: what one points at is what
    // one sees, and the one that is up keeps the pointer that is on it.
    function hit(px, py) {
        if (count === 0 || py > floorY + Theme.px(10)) return -1
        const t = current - first, k = risen(t), mid = along(t), wide = side * k * 0.5
        const top = floorAt(t) - side * (k + size(t) * Theme.scenes.crateRise)
        const before = t > 0 ? along(t - 1) + half_ * size(t - 1) : -1e9
        if (py >= top && px <= mid + wide && px >= mid - wide && (px > before || py < floorAt(t - 1) - side * size(t - 1))) return current
        const past = px > mid + wide, x = past ? px - apart * k : px     // what shows past the one that is up is the next
        const s = (far_ - x) / (far_ - near_ - half_)
        if (s <= 0) return -1
        const at = Math.max(past ? t + 1 : 0, Math.ceil((1 / s - 1) / back)), found = first + at
        if (found >= count || at > deep || py < floorAt(at) - side * size(at) - Theme.px(6)) return -1
        return px < near_ - half_ ? -1 : found
    }
    MouseArea {
        id: hand
        width: parent.width; height: crate.floorY + Theme.px(10)
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property int over: -1
        property point last
        // Only a pointer that moves chooses: the page or the keyboard may bring other sleeves under a still one.
        function look(mouse) {
            const at = mapToItem(null, mouse.x, mouse.y), still = at.x === last.x && at.y === last.y
            last = at
            over = crate.hit(mouse.x, mouse.y)
            if (over >= 0 && crate.steady && !still) crate.chosen = over
        }
        onPositionChanged: mouse => look(mouse)
        onPressed: mouse => { look(mouse); if (over < 0) mouse.accepted = false }
        onEntered: { last = mapToItem(null, mouseX, mouseY); over = crate.hit(mouseX, mouseY) }     // it may be the page that moved
        onExited: over = -1
        onClicked: mouse => {
            if (!crate.piece) return
            if (mouse.button === Qt.RightButton) crate.menuRequested(crate, crate.piece.entry, mouse.x, mouse.y)
            else crate.open()
        }
    }
    // The one that is up turns to the pointer that is on it.
    property real nod: hand.containsMouse && hand.over === current && current >= 0 ? Math.max(-1, Math.min(1, (hand.mouseX - mid) / Math.max(1, wide / 2))) : 0
    Behavior on nod { enabled: crate.effectsAllowed; SpringAnimation { spring: Theme.stage.lookSpring.spring * 2; damping: Theme.stage.lookSpring.damping; epsilon: 0.004 } }
    function open() { if (piece) opened(piece.art, piece.playlistId, piece.owner) }
    WheelHandler {
        acceptedModifiers: Qt.ShiftModifier
        property real sum: 0
        onWheel: event => { sum += event.angleDelta.y; if (Math.abs(sum) >= 120) { crate.leaf(sum > 0 ? -1 : 1); sum = 0 } }
    }
    WheelHandler {
        orientation: Qt.Horizontal
        property real sum: 0
        onWheel: event => { sum += event.angleDelta.x; if (Math.abs(sum) >= 120) { crate.leaf(sum > 0 ? -1 : 1); sum = 0 } }
    }
    function leaf(by) { chosen = Math.max(0, Math.min(count - 1, current + by)) }

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Tus playlists")
    Repeater {
        id: list
        delegate: T.AbstractButton {
            id: sleeve
            required property int index
            required property string playlistId
            required property string name
            required property string owner
            required property string imageUrl
            required property int trackCount
            readonly property string uri: "spotify:playlist:" + playlistId
            readonly property var entry: ({ kind: "playlist", uri: uri, name: name, owned: owner !== "" && owner === Backend.Account.displayName })
            readonly property Item art: body.item ? body.item.art : null
            readonly property string about: trackCount <= 0 ? owner : owner === "" ? qsTr("%n canciones", "", trackCount) : qsTr("%1 · %2").arg(owner).arg(qsTr("%n canciones", "", trackCount))
            readonly property bool inside: index >= crate.first - 2 && index < crate.first + crate.deep + 3
            objectName: index === 0 ? "homeFirstPlaylistCard" : "sceneSleeve" + index
            z: 1000 - index
            width: crate.side; height: crate.side
            // The scene takes the mouse for all of them (`hit`).
            containmentMask: QtObject { function contains(point: point): bool { return false } }
            text: name
            focusPolicy: index === crate.current || activeFocus ? Qt.TabFocus : Qt.NoFocus
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2").arg(name).arg(about)
            Accessible.description: qsTr("Abrir")
            onActiveFocusChanged: if (activeFocus) crate.chosen = index
            function step(by) { const next = list.itemAt(Math.max(0, Math.min(crate.count - 1, crate.current + by))); if (next) next.forceActiveFocus(Qt.TabFocusReason) }
            Keys.onLeftPressed: step(-1)
            Keys.onRightPressed: step(1)
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            Keys.onPressed: event => { if (!event.accepted && Nav.isContextMenuKey(event)) { event.accepted = true; crate.menuRequested(crate, entry, x + width / 2, y + height / 2) } }
            onClicked: { crate.chosen = index; crate.open() }

            readonly property real t: inside ? index - crate.roll : 99
            readonly property real k: crate.size(Math.max(-1, t))
            readonly property real off: inside ? index - crate.look : 99
            readonly property real lift: Math.max(0, 1 - Math.abs(off)) * crate.up
            readonly property real come: crate.arrival(Math.max(0, t))
            readonly property real grown: k + (crate.risen(Math.max(0, t)) - k) * lift
            x: crate.along(Math.max(-1, t)) + Math.max(0, Math.min(1, off)) * crate.apart * crate.risen(Math.max(0, crate.look - crate.roll)) * crate.up
               + (1 - come) * crate.side * 0.35 - width / 2
            y: crate.floorAt(Math.max(-1, t)) - height
            opacity: come * Math.max(0, Math.min(1, Math.min(t + 1, (crate.deep + 1 - t) * 0.6)))
            visible: inside && opacity > 0.005
            padding: 0
            contentItem: Item {
                Loader {
                    id: body
                    active: sleeve.inside
                    width: crate.side; height: width
                    scale: sleeve.grown
                    transformOrigin: Item.Bottom
                    transform: Rotation {
                        origin.x: body.width / 2
                        origin.y: body.height * 0.55
                        axis { x: 0; y: 1; z: 0 }
                        angle: Theme.scenes.crateTurn * (1 - 0.80 * sleeve.lift) + 9 * Math.exp(-Math.pow(sleeve.off - 1, 2)) * crate.up + Theme.stage.tilt * crate.nod * sleeve.lift
                    }
                    sourceComponent: Item {
                        readonly property alias art: art
                        CoverPiece {
                            id: art
                            width: crate.side; height: width
                            source: sleeve.imageUrl
                            decode: crate.side
                            cornerRadius: Theme.px(7) * crate.unit
                            lift: crate.side * Theme.scenes.crateRise * sleeve.lift * sleeve.k / sleeve.grown   // its foot stays behind the wall
                            y: -lift
                            glow: 0
                            shade: Math.min(0.62, 0.10 + 0.036 * Math.max(0, sleeve.t)) * (1 - sleeve.lift)
                            mirror: 0.30
                            gloss: sleeve.lift * (0.45 + 0.55 * Math.abs(crate.nod))
                            glossAt: Qt.point(0.5 + 0.5 * crate.nod, 0.28)
                        }
                        Rectangle {
                            anchors.fill: art
                            anchors.margins: -Theme.px(5)
                            visible: sleeve.visualFocus
                            radius: art.cornerRadius + Theme.px(5)
                            color: Theme.library.clearPaint
                            border.width: Theme.stroke.focus
                            border.color: Theme.focusRing
                        }
                    }
                }
            }
        }
    }
    // The crate itself, in front of their feet.
    ShaderEffect {
        z: 1500
        width: parent.width + Theme.stage.right
        height: parent.height
        readonly property real pad: 1.035
        readonly property int long_: Math.max(5, Math.min(crate.count, crate.deep))
        property real dark: Theme.dark ? 1 : 0
        property real glow: crate.mid
        property real drawn: Math.min(1, crate.entrance * 1.5)
        property size itemSize: Qt.size(width, height)
        property vector4d row: Qt.vector4d(crate.far_, crate.near_ + crate.half_ + Theme.px(7), Math.max(0, crate.near_ - crate.half_ - Theme.px(9)),
            Math.min(crate.along(long_) + crate.half_ * crate.size(long_) + crate.apart * 0.86, crate.far_ - Theme.px(60)))
        property vector4d wall: Qt.vector4d(crate.floorY + Theme.px(5), crate.climb, crate.side * Theme.scenes.crateWall, 0.86)
        property color lightA: crate.lightA
        property color lightB: crate.lightB
        property color ground: Theme.bg
        fragmentShader: Qt.resolvedUrl("shaders/crate.frag.qsb")
    }
    // What the one that is up is, beside its shoulder: at its right while there is room.
    readonly property real mid: along(look - roll)
    readonly property real wide: side * risen(Math.max(0, look - roll))
    Item {
        id: tag
        z: 2000
        readonly property bool after: crate.width - (crate.along(crate.current - crate.first) + crate.wide / 2) > Theme.px(300) * crate.unit
        readonly property real settled: Math.max(0, 1 - 2.4 * Math.abs(crate.look - crate.current))
        readonly property real gap: Theme.px(26) * crate.unit
        x: after ? crate.mid + crate.wide / 2 + gap : 0
        width: Math.max(0, after ? crate.width - x : crate.mid - crate.wide / 2 - gap)
        y: Theme.px(8) * crate.unit + Theme.px(10) * (1 - settled)
        height: words.height
        opacity: settled * Math.max(0, Math.min(1, crate.up))
        Column {
            id: words
            width: parent.width
            spacing: Theme.px(5)
            LibraryLabel {
                width: parent.width
                text: crate.piece ? crate.piece.name : ""
                height: Math.ceil(big * 1.2)
                verticalAlignment: Text.AlignVCenter
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Math.round(big * 0.6)
                horizontalAlignment: tag.after ? Text.AlignLeft : Text.AlignRight
                readonly property real big: Math.round(Theme.scenes.crateName * crate.unit)
                font.pixelSize: big
                font.weight: Font.Black
                font.letterSpacing: Theme.stage.tight * big
            }
            LibraryLabel {
                width: parent.width
                readonly property bool sounds: crate.piece !== null && crate.piece.uri === Backend.Player.contextUri
                text: !crate.piece ? "" : sounds ? qsTr("Sonando · %1").arg(crate.piece.about) : crate.piece.about
                horizontalAlignment: tag.after ? Text.AlignLeft : Text.AlignRight
                color: Theme.text                    // the lamp is near: a softer ink would not read
                font.pixelSize: Theme.scenes.small(crate.unit)
                font.weight: Theme.type.medium
            }
        }
    }
    HoverPlayButton {
        z: 2001
        size: "md"
        overlayLensEnabled: false
        uri: crate.piece ? crate.piece.uri : ""
        name: crate.piece ? crate.piece.name : ""
        shown: tag.settled > 0.6 && crate.up > 0.8
        x: crate.mid + crate.wide / 2 - width - Theme.px(10)
        readonly property real at: Math.max(0, crate.look - crate.roll)
        y: crate.floorAt(at) - crate.side * crate.size(at) * Theme.scenes.crateRise - height - Theme.px(10)
    }
    Row {
        visible: crate.count > crate.deep
        anchors.right: parent.right
        y: -height - Theme.scenes.titleGap
        spacing: Theme.px(4)
        IconButton { text: qsTr("Ver más a la izquierda"); iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg"); flipIcon: true; enabled: crate.current > 0; focusPolicy: Qt.NoFocus; onClicked: crate.leaf(-Theme.scenes.crateLeap) }
        IconButton { text: qsTr("Ver más a la derecha"); iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg"); enabled: crate.current < crate.count - 1; focusPolicy: Qt.NoFocus; onClicked: crate.leaf(Theme.scenes.crateLeap) }
    }
}
