import QtQuick
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../glass"
import "../library"
import "../flight"
import ".."

// «Recomendado para ti» as a crate of records to dig through: the sleeves stand one behind another, the
// first one shows whole and of the rest their top edge. Passing one tips it over towards you, turning
// as it falls, and the next is there; going back lifts it again. All of it reads one number
// (`position`), so a drag, the arrows, the ruler or a click on any edge move the same thing and any of
// them can cut in. At the right, what the first one is and three things to do with it.
Item {
    id: crate
    property var model: null
    property int count: 0
    property real place: 0
    property real tall: 680
    property bool effectsAllowed: true
    signal focused(Item piece)

    readonly property bool near: place < tall + Theme.bill.near && place + height > -Theme.bill.near
    readonly property bool seen: place < tall && place + height > 0
    property int front: 0
    property real position: front
    readonly property int frontIndex: Math.max(0, Math.min(count - 1, front))
    onCountChanged: if (front >= count) front = Math.max(0, count - 1)
    readonly property bool turning: Math.abs(position - front) > 0.004
    readonly property bool stirring: seen && (turning || entry.running)
    function turn(by) { go(front + by) }
    // Past the last one the whole crate riffles back to the first.
    function go(to) { front = count < 1 ? 0 : to >= count ? 0 : to < 0 ? count - 1 : to }
    Behavior on position {
        enabled: crate.effectsAllowed && !drag.active && !ruler.pressed
        SpringAnimation { spring: Theme.bill.flipSpring.spring; damping: Theme.bill.flipSpring.damping; epsilon: 0.002 }
    }

    readonly property bool wide: width >= Theme.stage.splitAt
    readonly property real sleeve: Math.round(Math.min((height - Theme.px(56)) * 0.68, width * (wide ? Theme.bill.crateSide : 0.42)))
    readonly property real floorY: height - Theme.px(52)
    readonly property real middle: sleeve * 0.5 + Theme.px(wide ? 44 : 10)
    implicitHeight: Math.max(Theme.bill.crateMin, Math.min(Theme.bill.crateMax, tall * Theme.bill.crateShare))

    property bool loaded: false
    onNearChanged: if (near) loaded = true
    property bool arrived: false
    property real entrance: arrived ? 1 : 0
    readonly property bool due: count > 0 && place < tall * Theme.bill.seenAt
    onDueChanged: arrive()
    Component.onCompleted: { if (near) loaded = true; arrive() }
    function arrive() {
        if (!due || arrived) return
        arrived = true
        if (effectsAllowed && Theme.bill.enter > 0) entry.restart()
    }
    onEffectsAllowedChanged: if (!effectsAllowed && entry.running) entry.complete()
    NumberAnimation { id: entry; target: crate; property: "entrance"; from: 0; to: 1; duration: Math.max(1, Theme.bill.enter) }
    function part(from, span) {
        const t = Math.max(0, Math.min(1, (entrance - from) / span))
        return 1 - Math.pow(1 - t, 4)
    }

    // ---- the song in front, live from the model
    readonly property var current: sleeves.count > frontIndex ? sleeves.itemAt(frontIndex) : null
    readonly property var currentSong: current ? current.song : null
    function rise(d) { return sleeve * 0.56 * (1 - Math.exp(-d / 6.2)) }      // how high the edge of the d-th looks out
    property int pointed: -1                                                 // an edge under the pointer
    function under(x, y) {      // by their places at rest, so a sleeve that comes up hides none
        const lx = x - middle + sleeve / 2, up = floorY - sleeve - y
        if (lx < -Theme.px(6) || lx > sleeve + Theme.px(14)) return -1
        if (up <= 0) return y <= floorY + Theme.px(4) ? frontIndex : -1
        for (let d = 1; d < Math.min(count - frontIndex, Theme.bill.crateDepth); ++d)
            if (up <= rise(d)) return frontIndex + d
        return up <= rise(Theme.bill.crateDepth) + Theme.px(8) ? Math.min(count - 1, frontIndex + Theme.bill.crateDepth - 1) : -1
    }
    function play() { if (current) current.play() }
    function openMenu(index, piece, x, y) {
        const one = sleeves.itemAt(index)
        if (!one) return
        menu.active = true
        menu.item.fill(one)
        menu.item.openAt(piece, x, y)
    }
    Loader { id: menu; active: false; sourceComponent: TrackMenu { objectName: "billCrateMenu" } }

    BillGlow {
        x: -Theme.px(116)
        y: -Theme.px(70)
        width: crate.sleeve * 3.4
        height: parent.height + Theme.px(120)
        visible: crate.near && crate.loaded
        opacity: crate.part(0.1, 0.6)
        readonly property int low: Math.max(0, Math.min(crate.count - 1, Math.floor(crate.position)))
        readonly property int high: Math.min(crate.count - 1, low + 1)
        function art(i) { const one = sleeves.count > i ? sleeves.itemAt(i) : null; return crate.loaded && one ? one.imageUrl : "" }
        source: art(low)
        other: art(high)
        turn: Math.max(0, Math.min(1, crate.position - low))
        floorAt: (crate.floorY - y) / Math.max(1, height)
        center: Qt.point((crate.middle + crate.sleeve * 0.16 - x) / Math.max(1, width), (crate.floorY - crate.sleeve * 0.72 - y) / Math.max(1, height))
        reach: Qt.size(crate.sleeve * 1.30, crate.sleeve * 0.98)
        pulse: crate.current && crate.current.sounding && crate.seen && Theme.v6.live ? Theme.v6.bass : 0
    }

    // ---- the crate
    Item {
        id: box
        objectName: "billCrate"
        width: crate.wide ? crate.middle + crate.sleeve * 0.86 : crate.middle + crate.sleeve * 0.62
        height: parent.height
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: crate.currentSong ? qsTr("%1, %2, recomendada %3 de %4").arg(crate.currentSong.title).arg(crate.currentSong.artist).arg(crate.frontIndex + 1).arg(crate.count) : ""
        Accessible.description: qsTr("Intro reproduce; las flechas pasan las fundas")
        property bool ring: false
        onActiveFocusChanged: { ring = activeFocus && (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason); if (ring) crate.focused(crate) }
        property int focusReason: Qt.OtherFocusReason
        Keys.onLeftPressed: crate.turn(-1)
        Keys.onRightPressed: crate.turn(1)
        Keys.onReturnPressed: crate.play()
        Keys.onEnterPressed: crate.play()
        Keys.onSpacePressed: crate.play()
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home) { crate.go(0); event.accepted = true }
            else if (event.key === Qt.Key_End) { crate.go(crate.count - 1); event.accepted = true }
            else if (Nav.isContextMenuKey(event)) { crate.openMenu(crate.frontIndex, box, crate.middle, crate.floorY - crate.sleeve / 2); event.accepted = true }
        }

        Repeater {
            id: sleeves
            model: crate.model
            delegate: Item {
                id: one
                required property int index
                required property var model
                readonly property var song: model
                readonly property string uri: model.uri || ""
                readonly property string title: model.title || ""
                readonly property string artist: model.artist || ""
                readonly property string imageUrl: model.imageUrl || ""
                readonly property string artistId: model.artistId || ""
                readonly property string albumId: model.albumId || ""
                readonly property string artistsJson: model.artistsJson || ""
                readonly property int durationMs: model.durationMs || 0
                property bool liked: model.liked === true
                signal addToPlaylistRequested(string uri)
                readonly property bool playingHere: uri !== "" && uri === Backend.Player.trackUri
                readonly property bool sounding: playingHere && Backend.Player.isPlaying
                function play() {
                    if (playingHere) { Backend.Player.playPause(); return }
                    if (imageUrl !== "") SongFlight.launch(cover, imageUrl, uri, false)
                    Backend.Library.playRecommendedTrack(index)
                }
                Connections {
                    target: Backend.Actions
                    function onSavedChanged(uri, saved) { if (uri === one.uri) one.liked = saved }
                }

                // How far behind the first (negative: tipping over, -1 = gone).
                readonly property real off: index - crate.position
                readonly property real behind: Math.max(0, off)
                readonly property real fall: Math.max(0, Math.min(1, -off))
                readonly property real walk: crate.part(0.06 + 0.035 * Math.min(12, Math.max(0, index - crate.frontIndex)), 0.5)
                readonly property bool here: off > -1 && off < Theme.bill.crateDepth + 1
                property real pulled: crate.pointed === index && index !== crate.frontIndex && !crate.turning ? 1 : 0
                Behavior on pulled { enabled: crate.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
                // No two records in a crate stand quite straight.
                readonly property real lean: (((index * 37) % 11) / 11 - 0.5) * 2.6 * Math.min(1, behind)
                readonly property real nudge: (((index * 53) % 13) / 13 - 0.5) * crate.sleeve * 0.055 * Math.min(1, behind)
                visible: here && crate.near && walk > 0.01
                width: crate.sleeve
                height: crate.sleeve
                x: crate.middle - width / 2 + nudge + behind * crate.sleeve * 0.0035 - fall * crate.sleeve * 0.16
                y: crate.floorY - height - crate.rise(behind) - Theme.bill.pull * pulled + (1 - walk) * crate.sleeve * 0.5 + fall * fall * crate.sleeve * 0.12
                z: 1000 - index
                scale: Math.max(0.55, 1 - 0.013 * behind)
                rotation: lean * (1 - pulled) - 13 * fall * fall
                transformOrigin: Item.Bottom
                opacity: walk * Math.max(0, Math.min(1, (Theme.bill.crateDepth + 1 - off) * 0.6)) * (1 - Math.max(0, Math.min(1, (fall - 0.62) / 0.36)))
                transform: Rotation {
                    origin.x: one.width / 2
                    origin.y: one.height
                    axis { x: 1; y: 0; z: 0 }
                    angle: -96 * one.fall * (0.35 + 0.65 * one.fall)
                }
                Loader {
                    // The record of the one in front looks out at its side and goes back in before it moves.
                    readonly property real out: Math.max(0, Math.min(1, 1 - Math.abs(one.off) * 3.2)) * one.walk
                    active: crate.loaded && crate.near && Math.abs(one.off) < 0.32
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.95
                    height: width
                    x: (parent.width - width) / 2 + crate.sleeve * 0.36 * (1 - Math.pow(1 - out, 3))
                    sourceComponent: BillDisc {
                        source: one.imageUrl
                        decode: Math.ceil(crate.sleeve * 0.38 / 32) * 32
                        sounding: one.sounding
                        effectsAllowed: crate.effectsAllowed
                        seen: crate.seen
                    }
                }
                readonly property real shade: Math.min(0.55, 0.05 * Math.min(2, behind) + 0.030 * behind) * (1 - 0.9 * pulled)
                readonly property real gloss: Math.max(pulled, fall * 0.8, hover.hovered && crate.pointed === index ? 0.6 : 0)
                readonly property point glossAt: crate.pointed === index && hover.hovered
                    ? Qt.point((hover.point.position.x - x) / Math.max(1, width), (hover.point.position.y - y) / Math.max(1, height)) : Qt.point(0.5, 0.1)
                readonly property real corner: Math.max(Theme.px(8), width * 0.055)
                Image {
                    id: cover
                    anchors.fill: parent
                    visible: false
                    readonly property int decode: Math.ceil(crate.sleeve * Math.max(1, Screen.devicePixelRatio) / 64) * 64
                    source: crate.loaded && one.here ? one.imageUrl : ""
                    sourceSize: Qt.size(decode, decode)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    mipmap: true
                    smooth: true
                }
                component Face: ShaderEffect {
                    property var source: cover
                    property size itemSize: Qt.size(width, height)
                    property vector4d art: Qt.vector4d(-x, -y, one.width, one.height)
                    property real radius: one.corner
                    property real shade: one.shade
                    property real gloss: one.gloss
                    property point glossAt: one.glossAt
                    property real hasArt: cover.status === Image.Ready ? 1 : 0
                    property real dark: Theme.dark ? 1 : 0
                    property color colorA: Theme.surface3
                    property color colorB: Theme.surface2
                }
                // Whole, with its shadow and its reflection, for the one in front and the next.
                Loader {
                    anchors.fill: parent
                    active: one.here && one.off < 1.02
                    sourceComponent: Item {
                        Face {
                            readonly property real side: Math.round(one.width * 0.34)
                            x: -side; y: -side
                            width: one.width + 2 * side
                            height: one.height + side + Math.round(one.height * 0.50)
                            property real mirror: 0.36 * (1 - Math.min(1, one.behind * 1.2)) * (1 - one.fall)
                            property real glow: 0
                            property real lift: 0
                            property color light: Theme.light.a
                            fragmentShader: Qt.resolvedUrl("../glass/shaders/record.frag.qsb")
                        }
                        IconImage {
                            anchors.centerIn: parent
                            visible: cover.status !== Image.Ready
                            source: Qt.resolvedUrl("../../icons/music_note.svg")
                            sourceSize: Qt.size(Math.round(one.width * 0.36), Math.round(one.width * 0.36))
                            color: Theme.textSecondary
                        }
                    }
                }
                // The rest, only as far down as they can be seen.
                Loader {
                    active: one.here && one.off >= 1.02
                    sourceComponent: Face {
                        x: -Math.round(one.width * 0.13); y: x
                        width: one.width - 2 * x
                        height: Math.round(one.height * 0.46) - y
                        fragmentShader: Qt.resolvedUrl("shaders/sleeve.frag.qsb")
                    }
                }
            }
        }
        Rectangle {
            x: crate.middle - crate.sleeve / 2 - Theme.px(5)
            y: crate.floorY - crate.sleeve - Theme.px(5)
            width: crate.sleeve + Theme.px(10)
            height: width
            z: 2000
            visible: box.ring
            radius: Theme.px(18)
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
        HoverHandler {
            id: hover
            cursorShape: crate.pointed >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPointChanged: crate.pointed = hovered && !drag.active ? crate.under(point.position.x, point.position.y) : -1
            onHoveredChanged: if (!hovered) crate.pointed = -1
        }
        TapHandler {
            onTapped: point => {
                const at = crate.under(point.position.x, point.position.y)
                box.forceActiveFocus(Qt.MouseFocusReason)
                if (at < 0) return
                if (at === crate.frontIndex) crate.play(); else crate.go(at)
            }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => { const at = crate.under(point.position.x, point.position.y); if (at >= 0) crate.openMenu(at, box, point.position.x, point.position.y) }
        }
        // By hand: pulling the first one towards you (down or left) tips it over; the other way lifts the last.
        DragHandler {
            id: drag
            target: null
            property real from: 0
            onActiveChanged: {
                if (active) { from = crate.position; crate.pointed = -1; return }
                const speed = centroid.velocity.x * -0.7 + centroid.velocity.y * 0.7
                const to = Math.round(crate.position + Math.max(-0.45, Math.min(0.45, speed / 900)))
                crate.front = Math.max(0, Math.min(crate.count - 1, to))
                crate.position = Qt.binding(() => crate.front)
            }
            onActiveTranslationChanged: {
                if (!active) return
                const by = (activeTranslation.y - activeTranslation.x) / (crate.sleeve * 0.75)
                crate.position = Math.max(-0.12, Math.min(crate.count - 0.80, from + by))
            }
        }
        WheelHandler {
            orientation: Qt.Horizontal
            acceptedModifiers: Qt.NoModifier
            property real sum: 0
            onWheel: event => { sum += event.angleDelta.x; if (Math.abs(sum) >= 90) { crate.turn(sum > 0 ? -1 : 1); sum = 0 } }
        }
        WheelHandler {
            acceptedModifiers: Qt.ShiftModifier
            property real sum: 0
            onWheel: event => { sum += event.angleDelta.y || event.angleDelta.x; if (Math.abs(sum) >= 90) { crate.turn(sum > 0 ? -1 : 1); sum = 0 } }
        }
        // The name of the edge pointed at, over the sleeve that came up.
        Rectangle {
            id: tag
            readonly property Item of: crate.pointed >= 0 && crate.pointed !== crate.frontIndex && sleeves.count > crate.pointed ? sleeves.itemAt(crate.pointed) : null
            property string words: ""
            onOfChanged: if (of) words = of.title
            z: 3000
            width: Math.min(crate.sleeve, tagText.implicitWidth + 2 * Theme.px(13))
            height: Theme.px(32)
            radius: Theme.px(11)
            x: crate.middle - width / 2
            y: Math.max(-Theme.px(30), (of ? crate.floorY - crate.sleeve - crate.rise(of.behind) - Theme.bill.pull : crate.floorY - crate.sleeve) - height - Theme.px(8))
            color: Theme.surface2
            opacity: of ? 0.97 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Math.max(1, Theme.motion.instant) } }
            LibraryLabel { id: tagText; x: Theme.px(13); width: parent.width - 2 * x; anchors.verticalCenter: parent.verticalCenter; text: tag.words; font.weight: Theme.type.semibold }
        }
    }

    // ---- what the first one is
    Column {
        id: info
        x: crate.wide ? box.width + Theme.px(28) : box.width
        width: parent.width - x
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height - crate.floorY - Theme.px(6)
        spacing: Theme.space.md
        opacity: crate.part(0.30, 0.5)
        transform: Translate { y: (1 - info.opacity) * Theme.px(26) }
        // The title turns with the sleeves: the one that leaves drops with it, the next comes from behind.
        Item {
            id: titles
            width: parent.width
            height: Math.round(titleSize * 2.24)
            readonly property real titleSize: Math.round(Math.max(Theme.px(30), Math.min(Theme.px(92), crate.width * 0.052)))
            Repeater {
                model: 2
                delegate: Text {
                    id: line
                    required property int index
                    // Two lines take turns: even and odd places of the crate.
                    readonly property int spot: { const low = Math.floor(crate.position); return (((low % 2) + 2) % 2) === index ? low : low + 1 }
                    readonly property real off: spot - crate.position
                    readonly property Item of: spot >= 0 && sleeves.count > spot ? sleeves.itemAt(spot) : null
                    readonly property string words: of ? of.title : ""
                    width: titles.width
                    height: titles.height
                    verticalAlignment: Text.AlignBottom
                    text: words
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    lineHeight: 0.90
                    font.family: Theme.family
                    font.weight: Font.Black
                    font.pixelSize: titles.titleSize
                    font.letterSpacing: -titles.titleSize * 0.04
                    renderType: Text.CurveRendering
                    color: of && of.playingHere ? Theme.accent : Theme.text
                    opacity: Math.max(0, 1 - Math.abs(off) * 2.2)
                    visible: opacity > 0.01
                    transform: Translate { y: line.off < 0 ? -line.off * Theme.px(54) : -line.off * Theme.px(26) }
                }
            }
        }
        LibraryLabel {
            width: parent.width
            text: crate.current ? qsTr("%1 · %2:%3").arg(crate.current.artist).arg(Math.floor(crate.current.durationMs / 60000)).arg(("0" + Math.floor(crate.current.durationMs / 1000) % 60).slice(-2)) : ""
            color: Theme.textSecondary
            font.pixelSize: Theme.type.title
            opacity: Math.max(0, 1 - 1.6 * Math.abs(crate.position - crate.front))
        }
        Item { width: 1; height: Theme.px(2) }
        Row {
            id: deeds
            spacing: Theme.space.sm
            readonly property string fit: info.width >= Theme.px(520) ? "lg" : "md"
            readonly property bool tight: playIt.implicitWidth + like.labelRoom + like.implicitHeight + queue.labelRoom + queue.implicitHeight + more.width + 3 * spacing > info.width
            LibraryButton {
                id: playIt
                objectName: "billCratePlay"
                primary: true
                size: deeds.fit
                iconSource: crate.current && crate.current.sounding ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                text: crate.current && crate.current.sounding ? qsTr("Pausar") : qsTr("Reproducir")
                onClicked: crate.play()
                onActiveFocusChanged: if (visualFocus) crate.focused(crate)
            }
            LibraryButton {
                id: like
                objectName: "billCrateLike"
                variant: "secondary"
                size: deeds.fit
                iconOnly: deeds.tight
                readonly property bool on: crate.current !== null && crate.current.liked
                iconSource: on ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : Qt.resolvedUrl("../../icons/favorite.svg")
                text: on ? qsTr("Te gusta") : qsTr("Me gusta")
                Accessible.checkable: true
                Accessible.checked: on
                onClicked: if (crate.current) Backend.Actions.setSaved(crate.current.uri, !crate.current.liked)
            }
            LibraryButton {
                id: queue
                objectName: "billCrateQueue"
                variant: "secondary"
                size: deeds.fit
                iconOnly: deeds.tight
                property string told: ""
                readonly property bool done: crate.current !== null && told === crate.current.uri && told !== ""
                iconSource: done ? Qt.resolvedUrl("../../icons/check.svg") : Qt.resolvedUrl("../../icons/queue_music.svg")
                text: done ? qsTr("En la cola") : qsTr("A la cola")
                Timer { id: forget; interval: Theme.bill.told; onTriggered: queue.told = "" }
                onClicked: {
                    if (!crate.current) return
                    Backend.Library.addToQueue(crate.current.uri)
                    told = crate.current.uri
                    forget.restart()
                }
            }
            IconButton {
                id: more
                objectName: "billCrateMore"
                anchors.verticalCenter: parent.verticalCenter
                text: crate.current ? qsTr("Opciones de %1").arg(crate.current.title) : ""
                toolTip: qsTr("Más opciones")
                iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
                onClicked: crate.openMenu(crate.frontIndex, more, 0, more.height)
            }
        }
        Item { width: 1; height: Theme.px(4) }
        // The ruler: one mark per record; pressing or dragging anywhere riffles to it.
        Row {
            width: parent.width
            visible: crate.count > 1
            spacing: Theme.space.sm
            IconButton {
                id: before
                objectName: "billCrateBack"
                variant: "glass"
                text: qsTr("Anterior")
                iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg")
                flipIcon: true
                onClicked: crate.turn(-1)
            }
            Item {
                id: ruler
                objectName: "billCrateRuler"
                width: Math.min(parent.width - before.width - after.width - tally.width - 3 * parent.spacing, crate.count * Theme.px(26))
                height: before.height
                readonly property bool pressed: scrub.pressed
                readonly property real pitch: width / Math.max(1, crate.count)
                property real at: -1
                activeFocusOnTab: false
                Accessible.role: Accessible.Slider
                Accessible.name: qsTr("Recomendada %1 de %2").arg(crate.frontIndex + 1).arg(crate.count)
                Accessible.onIncreaseAction: crate.turn(1)
                Accessible.onDecreaseAction: crate.turn(-1)
                Repeater {
                    model: crate.count
                    delegate: Rectangle {
                        required property int index
                        readonly property real close: Math.max(0, 1 - Math.abs(index - crate.position))
                        readonly property real mouse: ruler.at < 0 ? 0 : Math.max(0, 1 - Math.abs((index + 0.5) * ruler.pitch - ruler.at) / Math.max(1, 2.4 * ruler.pitch))
                        width: Math.max(2, Math.min(Theme.px(4), ruler.pitch * 0.45))
                        height: Math.round(ruler.height * (0.26 + 0.50 * close + 0.20 * mouse * (1 - close)))
                        radius: width / 2
                        x: (index + 0.5) * ruler.pitch - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: close > 0.5 ? Theme.accent : Theme.textSecondary
                        opacity: 0.55 + 0.45 * Math.max(close, mouse)
                    }
                }
                MouseArea {
                    id: scrub
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    function spot(x) { return Math.max(0, Math.min(crate.count - 1, x / Math.max(1, ruler.pitch) - 0.5)) }
                    property bool dragged: false
                    property real start: 0
                    onPressed: mouse => { start = mouse.x; dragged = false }
                    onPositionChanged: mouse => {
                        ruler.at = mouse.x
                        if (!pressed) return
                        if (!dragged && Math.abs(mouse.x - start) < Theme.px(4)) return
                        dragged = true
                        crate.position = spot(mouse.x)
                        crate.front = Math.round(crate.position)
                    }
                    onReleased: mouse => { const to = Math.round(spot(mouse.x)); Qt.callLater(() => { crate.front = to; crate.position = Qt.binding(() => crate.front) }) }
                    onCanceled: crate.position = Qt.binding(() => crate.front)
                    onExited: ruler.at = -1
                }
            }
            IconButton {
                id: after
                objectName: "billCrateNext"
                variant: "glass"
                text: qsTr("Siguiente")
                iconSource: Qt.resolvedUrl("../../icons/chevron_right.svg")
                onClicked: crate.turn(1)
            }
            LibraryLabel {
                id: tally
                anchors.verticalCenter: parent.verticalCenter
                width: Math.ceil(implicitWidth)
                text: qsTr("%1 de %2").arg(crate.frontIndex + 1).arg(crate.count)
                color: Theme.textSecondary
                font.weight: Theme.type.semibold
                font.features: Theme.tabularFeatures
            }
        }
    }
}
