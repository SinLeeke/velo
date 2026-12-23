import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../flight"
import "../library"

// «Radios para ti»: a radio. Its stations are small records along a dial; the needle goes with the
// pointer, sticks a little at each one, and the one it is on grows, sends its waves across the room
// (shaders/dial.frag) and says its name. The one that plays stays tuned. The arrows move the needle,
// Enter or a click plays. Everything hangs from one number, `now`, on a spring.
FocusScope {
    id: dial
    property alias model: list.model
    readonly property alias count: list.count
    property bool effectsAllowed: true
    property bool inView: true
    property bool steady: true
    property bool seen: true
    property real unit: 1
    property real from: 0                            // the page's text runs from here
    property real room: width
    property color lightA: Theme.light.a
    property color lightB: Theme.light.b

    readonly property real pitch: Math.min(room / Math.max(1, count), Theme.scenes.dialPitchMax * unit)
    readonly property real middle: from + room / 2
    readonly property real start: middle - pitch * (count - 1) / 2
    readonly property real small: Math.min(pitch * 0.60, Theme.scenes.dialSmall * unit)
    readonly property real big: Math.min(Theme.scenes.dialBig * unit, pitch * 1.5)
    readonly property real crown: Theme.scenes.dialCrown * unit
    readonly property real under: Theme.scenes.dialScale * unit
    function bow(x) { const o = (x - middle) / (room / 2); return Theme.scenes.dialBow * unit * o * o }
    height: Theme.scenes.dialTall * unit

    // Which one it is on: under the pointer, else the one on the air, else where it was left.
    property int tuned: Math.max(0, Math.floor((count - 1) / 2))
    property bool touched: false
    onCountChanged: if (!touched || tuned >= count) tuned = Math.max(0, Math.floor((count - 1) / 2))
    readonly property Item station: count > tuned && tuned >= 0 ? list.itemAt(tuned) : null
    readonly property url light: station ? station.imageUrl : ""
    readonly property rect lampSpot: Qt.rect(start + tuned * pitch - from - big * 1.9, crown - big * 0.62, big * 3.8, big * 1.3)
    property real aim: tuned
    property real now: aim
    Behavior on now { enabled: dial.effectsAllowed; SpringAnimation { spring: Theme.scenes.dialSpring.spring; damping: Theme.scenes.dialSpring.damping; epsilon: 0.0008 } }
    readonly property real locked: Math.max(0, Math.min(1, 1.7 - 4.4 * Math.abs(now - Math.round(now))))
    readonly property int nearest: Math.max(0, Math.min(count - 1, Math.round(now)))
    readonly property bool moving: now !== aim || pulse.running || arrive.running
    function tune(index) { touched = true; tuned = Math.max(0, Math.min(count - 1, index)); aim = Qt.binding(() => dial.tuned) }

    // What Velo plays has no list when it is a radio: the last one started here is it, until a list,
    // or the DJ, takes over.
    property string onAirId: ""
    readonly property bool sounding: onAirId !== "" && Backend.Player.isPlaying
    function airing() { for (let i = 0; i < count; ++i) if (list.itemAt(i) && list.itemAt(i).mixId === onAirId) return i; return -1 }
    Connections {
        target: Backend.Player
        function onContextUriChanged() { if (Backend.Player.contextUri !== "") dial.onAirId = "" }
        function onDjActiveChanged() { if (Backend.Player.djActive) dial.onAirId = "" }
    }
    function play(index) {
        const s = list.itemAt(index)
        if (!s) return
        tune(index)
        if (onAirId === s.mixId) { Backend.Player.playPause(); return }
        SongFlight.launch(s.face, s.imageUrl, "", true)
        onAirId = s.mixId
        Backend.Library.playMix(s.mixId)
        send()
    }
    function send() { if (effectsAllowed) pulse.restart() }
    onNearestChanged: if (entrance >= 1 && inView) send()

    HoverHandler {
        id: hand
        property point last
        onPointChanged: {
            const still = point.scenePosition.x === last.x && point.scenePosition.y === last.y
            last = point.scenePosition
            if (!dial.steady || still || !hovered || dial.count === 0) return     // only a pointer that moves tunes
            const f = Math.max(-0.3, Math.min(dial.count - 0.7, (point.position.x - dial.start) / dial.pitch)), k = Math.round(f), d = f - k
            dial.touched = true
            dial.tuned = Math.max(0, Math.min(dial.count - 1, k))
            dial.aim = k + 1.7 * d * Math.abs(d)     // it holds on to each station, then lets go
        }
        onHoveredChanged: if (hovered) last = point.scenePosition; else { const a = dial.airing(); dial.tune(a >= 0 ? a : dial.tuned) }
    }
    WheelHandler {
        acceptedModifiers: Qt.ShiftModifier
        property real sum: 0
        onWheel: event => { sum += event.angleDelta.y; if (Math.abs(sum) >= 120) { dial.tune(dial.tuned + (sum > 0 ? -1 : 1)); sum = 0 } }
    }
    WheelHandler {
        orientation: Qt.Horizontal
        property real sum: 0
        onWheel: event => { sum += event.angleDelta.x; if (Math.abs(sum) >= 120) { dial.tune(dial.tuned + (sum > 0 ? -1 : 1)); sum = 0 } }
    }

    // It comes in: the scale draws itself and the needle runs the dial until it finds the station.
    property real entrance: 0
    function come() {
        if (!seen || entrance > 0 || arrive.running) return
        if (effectsAllowed && Theme.scenes.enter > 0) arrive.restart()
        else entrance = 1
    }
    onSeenChanged: come()
    onEffectsAllowedChanged: if (!effectsAllowed) { if (arrive.running) { arrive.stop(); entrance = 1 } pulse.stop(); ripple = 1 }
    Component.onCompleted: come()
    NumberAnimation { id: arrive; target: dial; property: "entrance"; from: 0.001; to: 1; duration: Theme.scenes.enter * 1.25; onFinished: dial.send() }
    readonly property real sweep: { const t = Math.min(1, entrance * 1.15); return 1 - Math.pow(1 - t, 3) }
    readonly property real needle: -0.45 + (now + 0.45) * sweep
    function arrival(i) { const t = Math.max(0, Math.min(1, entrance * 2.6 - i * 0.22)); return 1 - Math.pow(1 - t, 4) }

    property real ripple: 1
    NumberAnimation { id: pulse; target: dial; property: "ripple"; from: 0; to: 1; duration: Math.max(1, Theme.scenes.dialPulse); easing.type: Easing.OutQuad }
    property real phase: 0.4
    property real spin: 0
    FrameAnimation {
        running: dial.inView && dial.effectsAllowed && Theme.v6.live
        onTriggered: {
            dial.phase = (dial.phase + 2 * Math.PI * frameTime * 1000 / Theme.scenes.dialDrift) % (2 * Math.PI)
            if (dial.sounding) dial.spin = (dial.spin + 2 * Math.PI * frameTime * 1000 / Theme.scenes.doorTurn) % (2 * Math.PI)
        }
    }

    // Where the i-th stands: the tuned one takes its room and the rest make way.
    function near(i) { const d = (i - needle) * 1.25; return Math.exp(-d * d * 1.7) }
    function place(i) {
        const d = i - needle
        return start + i * pitch + Math.max(-1, Math.min(1, d * 1.2)) * (big - small) * 0.26 * (count > 1 ? 1 : 0)
    }

    ShaderEffect {
        anchors.fill: parent
        property real phase: dial.phase
        property real beat: dial.sounding ? Theme.v6.bass : 0.35 * Theme.v6.bass
        property real ripple: dial.ripple
        property real signal_: dial.locked * dial.sweep
        property real dark: Theme.dark ? 1 : 0
        property real unit: dial.unit
        property real drawn: Math.min(1, dial.entrance * 1.4)
        property size itemSize: Qt.size(width, height)
        property vector4d arc: Qt.vector4d(dial.middle, dial.crown, Theme.scenes.dialBow * dial.unit, dial.room / 2)
        property vector4d scale: Qt.vector4d(dial.under, dial.start, dial.pitch, dial.count)
        readonly property real nx: dial.start + dial.needle * dial.pitch
        property vector4d at: Qt.vector4d(nx, dial.crown + dial.bow(nx), dial.big / 2 * dial.near(dial.nearest), dial.crown + dial.under + Theme.px(32) * dial.unit)
        property color lightA: dial.lightA
        property color lightB: dial.lightB
        property color pop: Theme.accentFill
        property color ink: Theme.text
        fragmentShader: Qt.resolvedUrl("shaders/dial.frag.qsb")
    }

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Radios para ti")
    Repeater {
        id: list
        delegate: T.AbstractButton {
            id: one
            required property int index
            required property string mixId
            required property string name
            required property string imageUrl
            required property var model
            readonly property alias face: face
            readonly property real near: dial.near(index)
            readonly property real side: dial.small + (dial.big - dial.small) * near
            readonly property bool onAir: mixId === dial.onAirId && mixId !== ""
            readonly property string about: model.subtitle === "" ? qsTr("Inspirada en lo que escuchas") : qsTr("Radio · %1").arg(model.subtitle)
            readonly property real come: dial.arrival(index)
            objectName: "sceneStation" + index
            width: dial.big; height: dial.big
            x: dial.place(index) - width / 2
            y: dial.crown + dial.bow(x + width / 2) - height / 2 + (1 - come) * Theme.px(40)
            z: near
            opacity: Math.min(1, come * 1.5)
            text: name === "" ? qsTr("Radio para ti") : name
            hoverEnabled: true
            padding: 0
            focusPolicy: index === dial.tuned || activeFocus ? Qt.TabFocus : Qt.NoFocus
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2").arg(text).arg(about)
            Accessible.description: onAir && Backend.Player.isPlaying ? qsTr("Pausar") : qsTr("Reproducir %1").arg(text)
            onActiveFocusChanged: if (activeFocus) dial.tune(index)
            function step(by) { const next = list.itemAt(Math.max(0, Math.min(dial.count - 1, dial.tuned + by))); if (next) next.forceActiveFocus(Qt.TabFocusReason) }
            Keys.onLeftPressed: step(-1)
            Keys.onRightPressed: step(1)
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: dial.play(index)
            containmentMask: QtObject {
                function contains(point: point): bool { return Math.hypot(point.x - one.width / 2, point.y - one.height / 2) <= Math.max(one.side / 2, Theme.px(18)) }
            }
            contentItem: Item {
                Item {
                    id: face
                    anchors.centerIn: parent
                    width: one.side; height: width
                    scale: one.down ? Theme.feel.pressScaleWide : 1
                    Behavior on scale { enabled: dial.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon } }
                    Image {
                        id: picture
                        visible: false
                        source: one.imageUrl
                        readonly property int px: Math.ceil(dial.big * 0.72 / Theme.px(64)) * Theme.px(64) * Math.max(1, Screen.devicePixelRatio)
                        sourceSize: Qt.size(px, px)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        retainWhileLoading: true
                        mipmap: true
                    }
                    ShaderEffect {
                        anchors.centerIn: parent
                        width: parent.width * 1.7; height: width
                        property var source: picture
                        property real near: one.near
                        property real hot: one.hovered || one.visualFocus ? 1 : 0
                        property real spin: one.onAir ? dial.spin : 0
                        property real beat: one.onAir && dial.sounding ? Theme.v6.bass : 0
                        property real onAir: one.onAir ? 1 : 0
                        property real hasArt: picture.status === Image.Ready ? 1 : 0
                        property real side: width * Screen.devicePixelRatio
                        property real dense: Math.log2(Math.max(2, picture.implicitWidth))
                        property real dark: Theme.dark ? 1 : 0
                        property color toneA: Theme.blendA
                        property color toneB: Theme.blendB
                        property color pop: Theme.accentFill
                        fragmentShader: Qt.resolvedUrl("shaders/single.frag.qsb")
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -Theme.px(5)
                        visible: one.visualFocus
                        radius: width / 2
                        color: Theme.library.clearPaint
                        border.width: Theme.stroke.focus
                        border.color: Theme.focusRing
                    }
                }
                LibraryLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: one.height / 2 + one.side / 2 + Theme.px(9)
                    width: dial.pitch - Theme.px(10)
                    horizontalAlignment: Text.AlignHCenter
                    opacity: Math.max(0, 1 - 3 * one.near)
                    visible: opacity > 0
                    text: one.text
                    font.pixelSize: Theme.scenes.small(dial.unit)
                    font.weight: Theme.type.semibold
                }
            }
        }
    }
    // Play, on the shoulder of the tuned one.
    HoverPlayButton {
        id: go
        readonly property Item of: dial.count > 0 ? list.itemAt(dial.nearest) : null
        readonly property bool pausing: of !== null && of.onAir && Backend.Player.isPlaying
        objectName: "sceneDialPlay"
        z: 3
        size: "md"
        overlayLensEnabled: false
        selfPlays: false
        name: of ? of.text : ""
        text: pausing ? qsTr("Pausar") : qsTr("Reproducir %1").arg(name)
        iconSource: pausing ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
        shown: of !== null && dial.locked > 0.35 && dial.entrance >= 1
        x: of ? of.x + of.width / 2 + of.side * 0.36 - width / 2 : 0
        y: of ? of.y + of.height / 2 + of.side * 0.36 - height / 2 : 0
        onPlayRequested: dial.play(dial.nearest)
    }
    // What it is on. Between two stations there is nothing to say.
    Column {
        id: said
        readonly property Item of: go.of
        readonly property real on: of ? of.x + of.width / 2 : dial.middle
        component Line: LibraryLabel {                // centred on its station, as far as the page lets it
            width: Math.min(implicitWidth, dial.room)
            x: Math.max(dial.from, Math.min(dial.from + dial.room - width, said.on - width / 2))
        }
        y: dial.crown + dial.under + Theme.px(42) * dial.unit + (of ? dial.bow(of.x + of.width / 2) : 0) + Theme.px(8) * (1 - opacity)
        opacity: dial.locked * Math.max(0, Math.min(1, dial.entrance * 3 - 2))
        spacing: Theme.px(3)
        Line {
            text: said.of ? said.of.text : ""
            readonly property real big: Math.round(Theme.scenes.dialName * dial.unit)
            font.pixelSize: big
            font.weight: Font.Black
            font.letterSpacing: Theme.stage.tight * big
        }
        Line {
            text: !said.of ? "" : said.of.onAir ? qsTr("En el aire · %1").arg(said.of.about) : said.of.about
            color: said.of && said.of.onAir ? Theme.accent : Theme.textSecondary
            font.pixelSize: Theme.scenes.small(dial.unit)
            font.weight: Theme.type.medium
        }
    }
}
