import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../library"
import ".."

// «Hecho para ti»: a row of doors on the polished floor. One is open, a poster of its mix; the rest
// wait shut and open under the pointer. The DJ, when there is one, has the first. A door is one Tab
// stop: the arrows go along the row; Enter, or a click on any door, opens its list.
FocusScope {
    id: doors
    property alias model: list.model
    readonly property alias count: list.count
    property bool dj: false
    property bool effectsAllowed: true
    property bool inView: true
    property bool steady: true                       // the page is not scrolling under the pointer
    property real unit: 1
    property bool seen: true
    signal opened(Item piece, string playlistId)
    signal menuRequested(Item piece, var entry, real x, real y)

    readonly property int all: list.count + (dj ? 1 : 0)
    readonly property int first: dj ? -1 : 0
    readonly property real tall: Math.round(Theme.scenes.doorTall * unit)
    readonly property real gap: Theme.scenes.doorGap
    readonly property real wideMin: tall * Theme.scenes.doorOpen
    readonly property real slit: Math.round(Math.max(Theme.scenes.doorSlit, Math.min(Theme.scenes.doorSlitMax * unit,
        (width - wideMin - gap * (all - 1)) / Math.max(1, all - 1))))
    readonly property real wide: Math.max(wideMin, Math.min(tall * Theme.scenes.doorOpenMax, width - (all - 1) * (slit + gap)))
    readonly property real whole: wide + (all - 1) * (slit + gap)
    // The open one. Until someone chooses, what plays; else the first mix.
    property int chosen: -2
    readonly property int playing: { list.count; Backend.Player.contextUri; return at(Backend.Player.contextUri) }
    readonly property int front: chosen >= first && chosen < list.count ? chosen : playing >= 0 ? playing : list.count > 0 ? 0 : -1
    readonly property bool moving: arrive.running || shiftNow !== shift || (frontDoor !== null && frontDoor.moving)
    readonly property SceneDoor frontDoor: front < 0 ? djDoor.item : list.count > front ? list.itemAt(front) : null
    readonly property url light: front >= 0 && frontDoor ? frontDoor.art : ""
    readonly property rect lampSpot: {
        const mid = (front - first) * (slit + gap) + wide * 0.56 - shift
        return Qt.rect(mid - wide * 0.62, tall * 0.10, wide * 1.24, tall * 0.84)
    }
    function at(uri) {
        if (uri === "") return -1
        for (let i = 0; i < list.count; ++i) { const d = list.itemAt(i); if (d && d.uri === uri) return i }
        return -1
    }
    height: tall * (1 + Theme.scenes.doorFoot)
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Hecho para ti")

    // More doors than room: the row slides just enough for the open one to stand whole.
    readonly property real spill: Math.max(0, whole - width)
    property real slide: 0
    readonly property real shift: Math.max(0, Math.min(spill, slide))
    function bring() {
        const from = (front - first) * (slit + gap)
        slide = Math.max(Math.min(slide, from), from + wide - width, 0)
    }
    onFrontChanged: bring()
    onSpillChanged: bring()
    property real shiftNow: shift
    Behavior on shiftNow { enabled: doors.effectsAllowed; SpringAnimation { spring: Theme.scenes.doorSpring.spring; damping: Theme.scenes.doorSpring.damping; epsilon: 0.2 } }

    function step(by) {
        const to = Math.max(first, Math.min(list.count - 1, front + by)), next = to < 0 ? djDoor.item : list.itemAt(to)
        if (next) next.forceActiveFocus(Qt.TabFocusReason)    // the one that takes the focus opens
    }

    // They come in one after another, shut, and the first one opens.
    property real entrance: 0
    function come() {
        if (!seen || entrance > 0 || arrive.running) return
        if (effectsAllowed && Theme.scenes.enter > 0) arrive.restart()
        else entrance = 1
    }
    onSeenChanged: come()
    onEffectsAllowedChanged: if (!effectsAllowed && arrive.running) { arrive.stop(); entrance = 1 }
    Component.onCompleted: { come(); bring() }
    NumberAnimation { id: arrive; target: doors; property: "entrance"; from: 0.001; to: 1; duration: Theme.scenes.enter }
    function arrival(order) {
        const t = Math.max(0, Math.min(1, entrance * 2.3 - Math.min(order, 9) * 0.13))
        return 1 - Math.pow(1 - t, 4)
    }

    // The pointer rests on a door for a breath and it opens; the wheel moving doors under it does not.
    property int pointed: -2
    HoverHandler {
        id: hand
        property point last
        onHoveredChanged: if (hovered) last = point.scenePosition
        onPointChanged: {
            const still = point.scenePosition.x === last.x && point.scenePosition.y === last.y
            last = point.scenePosition
            if (!still && hovered && doors.steady && doors.pointed > -2 && doors.pointed !== doors.front && !hold.running) hold.start()
        }
    }
    Timer { id: hold; interval: Theme.scenes.hoverHold; onTriggered: if (doors.pointed > -2 && doors.steady) doors.chosen = doors.pointed }
    WheelHandler {
        enabled: doors.spill > 0
        orientation: Qt.Horizontal
        onWheel: event => doors.slide = Math.max(0, Math.min(doors.spill, doors.slide - event.angleDelta.x))
    }
    WheelHandler {
        acceptedModifiers: Qt.ShiftModifier
        property real sum: 0
        onWheel: event => { sum += event.angleDelta.y; if (Math.abs(sum) >= 120) { doors.chosen = Math.max(doors.first, Math.min(list.count - 1, doors.front + (sum > 0 ? -1 : 1))); sum = 0 } }
    }

    // The light in the open one drifts and its record turns only while music plays.
    property real phase: 0.6
    property real spin: 0
    FrameAnimation {
        running: doors.inView && doors.effectsAllowed && Theme.v6.live
        onTriggered: {
            doors.phase = (doors.phase + 2 * Math.PI * frameTime * 1000 / Theme.scenes.doorDrift) % (2 * Math.PI)
            if (doors.playing >= 0) doors.spin = (doors.spin + 2 * Math.PI * frameTime * 1000 / Theme.scenes.doorTurn) % (2 * Math.PI)
        }
    }

    component Door: SceneDoor {
        required property int place
        effectsAllowed: doors.effectsAllowed
        tall: doors.tall; slit: doors.slit; wide: doors.wide; unit: doors.unit
        open: doors.front === place && doors.entrance > 0.30
        arrived: doors.arrival(place - doors.first)
        phase: doors.front === place ? doors.phase : 0.6
        focusPolicy: doors.front === place || activeFocus ? Qt.TabFocus : Qt.NoFocus
        onHoveredChanged: {
            if (hovered) doors.pointed = place
            else if (doors.pointed === place) { doors.pointed = -2; hold.stop() }
        }
        onActiveFocusChanged: if (activeFocus) doors.chosen = place
        Keys.onLeftPressed: doors.step(-1)
        Keys.onRightPressed: doors.step(1)
    }
    Item {
        width: doors.width + (doors.spill > 0 ? Theme.stage.right : 0)
        height: parent.height
        clip: doors.spill > 0
        Row {
            x: -doors.shiftNow
            spacing: doors.gap
            Loader {
                id: djDoor
                active: doors.dj
                visible: active
                sourceComponent: DjCard {
                    property int place: -1
                    effectsAllowed: doors.effectsAllowed
                    tall: doors.tall; slit: doors.slit; wide: doors.wide; unit: doors.unit
                    inView: doors.inView
                    open: doors.front === place && doors.entrance > 0.30
                    arrived: doors.arrival(0)
                    phase: doors.front === place ? doors.phase : 0.6
                    focusPolicy: doors.front === place || activeFocus ? Qt.TabFocus : Qt.NoFocus
                    onHoveredChanged: {
                        if (hovered) doors.pointed = place
                        else if (doors.pointed === place) { doors.pointed = -2; hold.stop() }
                    }
                    onActiveFocusChanged: if (activeFocus) doors.chosen = place
                    Keys.onLeftPressed: doors.step(-1)
                    Keys.onRightPressed: doors.step(1)
                }
            }
            Repeater {
                id: list
                delegate: Door {
                    id: mix
                    required property int index
                    required property string playlistId
                    required property string name
                    required property string description
                    required property string imageUrl
                    objectName: "sceneDoor" + index
                    place: index
                    art: imageUrl
                    title: name
                    note: description.replace(/<[^>]*>/g, "")
                    uri: "spotify:playlist:" + playlistId
                    spin: playingHere ? doors.spin : 0.4
                    onClicked: doors.opened(mix.spot, playlistId)
                    onMenuRequested: (x, y) => doors.menuRequested(mix, { kind: "playlist", uri: uri, name: name, owned: false }, x, y)
                }
            }
        }
    }
    // Only when they do not all fit.
    Row {
        visible: doors.spill > 0
        anchors.right: parent.right
        y: -height - Theme.scenes.titleGap
        spacing: Theme.px(4)
        IconButton { text: qsTr("Ver más a la izquierda"); iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg"); flipIcon: true; enabled: doors.front > doors.first; focusPolicy: Qt.NoFocus; onClicked: doors.chosen = doors.front - 1 }
        IconButton { text: qsTr("Ver más a la derecha"); iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg"); enabled: doors.front < doors.count - 1; focusPolicy: Qt.NoFocus; onClicked: doors.chosen = doors.front + 1 }
    }
}
