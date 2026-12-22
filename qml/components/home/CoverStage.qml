import QtQuick
import QtQuick.Controls.impl
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../glass"
import "../library"

// Inicio's stage: the shortcuts stand in an arc on the polished floor, the first one in front and
// the others receding to both sides, turned to it. It is a ring: ‹ ›, the arrow keys, a drag or a
// horizontal wheel turn it (the vertical wheel is the page's). One click opens any of them, wherever
// it stands. The pointer moves each cover by its depth, and the one under it steps forward.
// Everything is a transform over covers of one size; at rest nothing runs.
Item {
    id: stage
    property alias model: covers.model
    property real hero: 240                        // side of the cover in front
    property real middle: width / 2                // x of the front
    property bool effectsAllowed: true
    readonly property int count: Math.min(covers.count, Theme.home.quickCount)
    readonly property bool ring: count >= 6
    readonly property real floorAt: hero           // y of the floor
    property int front: 0                          // unbounded: 9 is one turn and one more
    property real position: front
    property real entrance: 1
    property int hotIndex: -1
    readonly property bool moving: position !== front || entry.running || Math.abs(look - lookTo) > 0.002
    signal opened(Item piece, string kind, string objectId)
    signal focused()

    implicitHeight: hero + Theme.px(58)
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Acceso rápido")

    function around(d) { return ring ? ((d % count) + count * 1.5) % count - count / 2 : d }
    function turn(by) { turned = true; front = ring ? front + by : Math.max(0, Math.min(count - 1, front + by)) }
    function face(index) { front += Math.round(around(index - front)) }
    // The rows arrive one by one: decided once they are all here.
    onCountChanged: Qt.callLater(settleFront)
    function settleFront() { if (!ring) front = Math.max(0, Math.floor((count - 1) / 2)); else if (entrance === 0 || !turned) front = 0 }
    property bool turned: false
    // Each step takes the same share of what is left: the arc closes at the edges by itself.
    function reach(a) { return hero * 0.955 * (1 - Math.pow(Theme.stage.arcRatio, a)) / (1 - Theme.stage.arcRatio) }

    Behavior on position {
        enabled: stage.effectsAllowed && !drag.active
        SpringAnimation { spring: Theme.stage.arcSpring.spring; damping: Theme.stage.arcSpring.damping; epsilon: 0.0015 }
    }
    // The covers walk in from the dark, the front one first.
    function enter() {
        if (!effectsAllowed || Theme.stage.arcEnter <= 0) { entrance = 1; return }
        entry.restart()
    }
    NumberAnimation { id: entry; target: stage; property: "entrance"; from: 0; to: 1; duration: Theme.stage.arcEnter + 4 * Theme.stage.arcStep }
    onEffectsAllowedChanged: if (!effectsAllowed) { entry.stop(); entrance = 1 }

    HoverHandler { id: pointer; enabled: stage.effectsAllowed }
    readonly property real lookTo: pointer.hovered && Theme.stage.parallax > 0 ? Math.max(-1, Math.min(1, 2 * pointer.point.position.x / Math.max(1, width) - 1)) : 0
    property real look: lookTo
    Behavior on look { enabled: stage.effectsAllowed; SpringAnimation { spring: Theme.stage.lookSpring.spring; damping: Theme.stage.lookSpring.damping; epsilon: 0.002 } }

    DragHandler {
        id: drag
        target: null
        yAxis.enabled: false
        property int from: 0
        onActiveChanged: {
            if (active) { from = stage.front; return }
            stage.position = Qt.binding(() => stage.front)
        }
        onActiveTranslationChanged: {
            if (!active) return
            const steps = -activeTranslation.x / (stage.hero * 0.8)
            stage.position = from + steps
            stage.front = Math.round(from + steps)
        }
    }
    WheelHandler {
        orientation: Qt.Horizontal
        property real sum: 0
        onWheel: event => {
            sum += event.angleDelta.x
            if (Math.abs(sum) >= 120) { stage.turn(sum > 0 ? -1 : 1); sum = 0 }
        }
    }

    Repeater {
        id: covers
        delegate: T.AbstractButton {
            id: piece
            objectName: "homeQuickTile" + index
            required property int index
            required property string kind
            required property string objectId
            required property string name
            required property string imageUrl
            required property string uri
            readonly property string label: kind === "liked" ? qsTr("Tus me gusta") : name
            readonly property string role: kind === "artist" ? qsTr("Artista") : kind === "album" ? qsTr("Álbum") : qsTr("Playlist")
            readonly property real off: stage.around(index - stage.position)
            readonly property real away: Math.abs(off)
            readonly property real near: Math.pow(Theme.stage.arcRatio, away)       // its size, 1 in front
            readonly property bool present: index < Theme.home.quickCount
            readonly property real come: {
                const span = Theme.stage.arcEnter + 4 * Theme.stage.arcStep
                const t = span <= 0 ? 1 : Math.max(0, Math.min(1, (stage.entrance * span - Math.min(4, away) * Theme.stage.arcStep) / Math.max(1, Theme.stage.arcEnter)))
                return 1 - Math.pow(1 - t, 4)
            }
            property real rise: hovered || visualFocus ? 1 : 0
            Behavior on rise { enabled: stage.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
            readonly property real drift: -stage.look * (Theme.stage.parallaxFar + (Theme.stage.parallaxNear - Theme.stage.parallaxFar) * near)

            visible: present && fade > 0.01
            readonly property real fade: come * (stage.ring ? Math.max(0, Math.min(1, (stage.count / 2 - away) * 2)) : 1)
            opacity: fade
            z: 100 - away * 10 + rise
            width: stage.hero
            height: stage.hero
            x: stage.middle - width / 2 + (off < 0 ? -1 : 1) * stage.reach(away) * (0.72 + 0.28 * come) + drift
            y: stage.floorAt - height + (1 - come) * Theme.px(70)
            hoverEnabled: true
            HoverHandler { id: under }
            focusPolicy: Qt.TabFocus
            text: label
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2").arg(label).arg(role)
            onActiveFocusChanged: if (activeFocus) { stage.face(index); stage.focused() }
            Keys.onLeftPressed: stage.turn(-1)
            Keys.onRightPressed: stage.turn(1)
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: stage.opened(art, kind, objectId)
            // The hit area is the cover as it is seen, not its full-size box.
            containmentMask: QtObject {
                function contains(point: point): bool {
                    const half = piece.width * piece.near / 2 * (piece.away > 0.5 ? 0.92 : 1)
                    return Math.abs(point.x - piece.width / 2) <= half && point.y >= piece.height - piece.height * piece.near && point.y <= piece.height
                }
            }
            contentItem: Item {
                Item {
                    id: body
                    width: parent.width
                    height: parent.height
                    transformOrigin: Item.Bottom
                    scale: piece.near * (1 + 0.035 * piece.rise) * (piece.down ? Theme.feel.pressScaleWide : 1)
                    transform: Rotation {
                        origin.x: body.width / 2
                        origin.y: body.height * 0.6
                        axis { x: 0; y: 1; z: 0 }
                        angle: -Theme.stage.arcTurn * Math.max(-1, Math.min(1, piece.off)) * (1 - 0.55 * piece.rise)
                    }
                    CoverPiece {
                        id: art
                        width: body.width
                        height: body.height
                        source: piece.imageUrl
                        heart: piece.kind === "liked"
                        portrait: piece.kind === "artist"
                        fallback: piece.kind === "artist" ? Qt.resolvedUrl("../../icons/person.svg") : Qt.resolvedUrl("../../icons/library_music.svg")
                        decode: stage.hero
                        lift: Theme.px(12) * piece.rise
                        y: -lift
                        shade: Math.min(0.62, 0.15 * piece.away) * (1 - 0.8 * piece.rise)
                        gloss: piece.rise
                        // Where the pointer is on the cover as it is seen, which is `near` times its full size.
                        glossAt: under.hovered
                            ? Qt.point((under.point.position.x / Math.max(1, piece.width) - 0.5) / piece.near + 0.5,
                                       (under.point.position.y / Math.max(1, piece.height) - 1) / piece.near + 1)
                            : Qt.point(0.5, 0.2)
                        // The one in front breathes with the music.
                        glow: piece.away < 0.5 ? 0.5 + 0.5 * Theme.v6.bass : 0
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -Theme.px(5)
                        visible: piece.visualFocus
                        radius: art.cornerRadius + Theme.px(5)
                        color: Theme.library.clearPaint
                        border.width: Theme.stroke.focus / Math.max(0.4, piece.near)
                        border.color: Theme.focusRing
                    }
                    HoverPlayButton {
                        objectName: "homeQuickPlay"
                        overlayLensEnabled: false
                        size: "lg"
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: Theme.space.md
                        anchors.bottomMargin: Theme.space.md + art.lift
                        uri: piece.uri
                        name: piece.label
                        shown: piece.hovered || piece.visualFocus
                    }
                }
                // Its name stands on the floor in front of it.
                Column {
                    id: words
                    readonly property real lead: Math.max(0, 1 - piece.away)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: stage.floorAt + Theme.px(14)
                    width: Math.max(piece.width * piece.near * 0.94, piece.away < 0.6 ? piece.width * 1.1 : 0)
                    opacity: piece.away > 2.6 ? 0 : 1 - 0.18 * piece.away
                    spacing: Theme.space.xxs
                    LibraryLabel {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: piece.label
                        font.pixelSize: words.lead > 0.5 ? Theme.type.heading : Theme.type.body
                        font.weight: words.lead > 0.5 ? Font.ExtraBold : Theme.type.semibold
                        font.letterSpacing: words.lead > 0.5 ? -0.02 * Theme.type.heading : 0
                    }
                    LibraryLabel {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: piece.role
                        opacity: words.lead
                        font.pixelSize: Theme.type.caption
                        color: Theme.textSecondary
                    }
                }
            }
        }
    }
}
