import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../library"

// One door of «Hecho para ti» (shaders/door.frag): shut, a slit of its cover with its name up its
// side; open, a poster. Its width follows `bloom`, a spring that carries on from wherever it is; the
// springs are linear and alike, so the widths of a row of doors always add up to the same.
T.AbstractButton {
    id: door
    property url art
    property string title
    property string note
    property string uri: ""
    property bool owned: false
    property bool open: false
    property bool effectsAllowed: true
    property real tall: Theme.scenes.doorTall
    property real slit: Theme.scenes.doorSlit
    property real wide: tall * Theme.scenes.doorOpen
    property real unit: 1
    property bool record: true                       // the poster has its record and its words
    property bool playable: true
    property real spin: 0
    property real phase: 0.6
    property real arrived: 1                         // 0-1: it comes in
    property color toneA: Theme.blendA
    property color toneB: Theme.blendB
    readonly property bool playingHere: uri !== "" && uri === Backend.Player.contextUri
    readonly property bool moving: bloomSpring.running
    readonly property alias spot: spot
    default property alias extra: inside.data
    signal playRequested()
    signal menuRequested(real x, real y)

    property real bloom: open ? 1 : 0
    Behavior on bloom {
        enabled: door.effectsAllowed
        SpringAnimation { id: bloomSpring; spring: Theme.scenes.doorSpring.spring; damping: Theme.scenes.doorSpring.damping; epsilon: 0.0008 }
    }
    property real warm: hovered || visualFocus ? 1 : 0
    Behavior on warm { enabled: door.effectsAllowed; NumberAnimation { duration: door.warm > 0.5 ? Theme.motion.fast : Theme.motion.instant; easing.type: Easing.OutCubic } }

    width: Math.max(slit * 0.6, slit + (wide - slit) * bloom)
    height: tall * (1 + Theme.scenes.doorFoot)
    opacity: Math.min(1, arrived * 1.6)
    transform: Translate { y: (1 - door.arrived) * door.tall * 0.22 }
    hoverEnabled: true
    padding: 0
    text: title
    Accessible.role: Accessible.Button
    Accessible.name: note === "" ? title : qsTr("%1, %2").arg(title).arg(note)
    Accessible.description: qsTr("Abrir")
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    Keys.onPressed: event => {
        if (!event.accepted && Nav.isContextMenuKey(event)) { event.accepted = true; door.menuRequested(width / 2, tall / 2) }
    }
    HoverHandler { id: hand }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => door.menuRequested(point.position.x, point.position.y) }

    background: Item {
        Image {
            id: picture
            visible: false
            source: door.art
            sourceSize: Qt.size(side, side)
            readonly property int side: Math.ceil(door.tall / Theme.px(64)) * Theme.px(64) * Math.max(1, Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            retainWhileLoading: true
            mipmap: true
        }
        ShaderEffect {
            anchors.fill: parent
            property var source: picture
            property real open: door.bloom
            property real hot: Math.max(door.warm, door.playingHere ? 0.6 : 0)
            property real spin: door.spin
            property real phase: door.phase
            property real beat: door.playingHere && door.bloom > 0.5 ? Theme.v6.bass : 0
            property real hasArt: picture.status === Image.Ready ? 1 : 0
            property real gone: door.record ? 1 - spot.opacity : 1
            property real disc: door.record ? 1 : 0
            property real radius: Theme.scenes.doorRadius
            property real tall: door.tall
            property real dense: Math.log2(Math.max(2, picture.implicitWidth))
            property real dark: Theme.dark ? 1 : 0
            property real dpr: Screen.devicePixelRatio
            property size itemSize: Qt.size(width, height)
            property point point: Qt.point(hand.point.position.x, hand.point.position.y)
            property color toneA: door.toneA
            property color toneB: door.toneB
            fragmentShader: Qt.resolvedUrl("shaders/door.frag.qsb")
        }
        Rectangle {
            width: parent.width + Theme.px(8)
            height: door.tall + Theme.px(8)
            x: -Theme.px(4); y: -Theme.px(4)
            visible: door.visualFocus
            radius: Theme.scenes.doorRadius + Theme.px(4)
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
    }
    contentItem: Item {
        clip: door.bloom > 0.001 && door.bloom < 0.98
        // Where the cover is seen: it travels from here to its page.
        Item {
            id: spot
            readonly property url source: door.art
            width: door.tall; height: door.tall
            x: door.width - width
        }
        // What plays wears the colour that stands out, also shut.
        Rectangle {
            visible: door.playingHere && opacity > 0
            opacity: Math.max(0, 1 - 2.6 * door.bloom)
            width: Theme.px(9); height: width; radius: width / 2
            x: (door.width - width) / 2; y: Theme.px(16)
            color: Theme.accentFill
            border.width: Theme.px(2)
            border.color: Qt.rgba(0, 0, 0, 0.45)
        }
        // Up its side, while it is shut.
        LibraryLabel {
            visible: opacity > 0
            opacity: Math.max(0, 1 - 2.6 * door.bloom)
            width: door.tall - Theme.px(36)
            height: door.slit
            transformOrigin: Item.TopLeft
            rotation: -90
            x: (door.width - door.slit) / 2
            y: door.tall - Theme.px(18)
            verticalAlignment: Text.AlignVCenter
            text: door.title
            color: Theme.scenes.ink
            font.pixelSize: Math.round(Theme.type.title * Math.min(1.2, door.unit))
            font.weight: Font.ExtraBold
            font.letterSpacing: -0.2
        }
        Item {
            id: inside
            anchors.fill: parent
        }
        Column {
            id: words
            visible: door.record && opacity > 0
            opacity: Math.max(0, Math.min(1, (door.bloom - 0.55) / 0.4))
            x: Theme.px(24)
            width: door.wide - 2 * x - Theme.button.play.lg - Theme.px(18)
            anchors.bottom: parent.top
            anchors.bottomMargin: -door.tall + Theme.px(24)
            spacing: Theme.px(6)
            transform: Translate { y: Theme.px(14) * (1 - words.opacity) }
            Text {
                width: parent.width
                height: size * 2.05
                readonly property real size: Math.round(Theme.scenes.doorName * door.unit)
                text: door.title
                textFormat: Text.PlainText
                color: Theme.scenes.ink
                font.family: Theme.family
                font.pixelSize: size
                font.weight: Font.Black
                font.letterSpacing: Theme.stage.tight * size
                fontSizeMode: Text.Fit
                minimumPixelSize: Math.round(size * 0.55)
                lineHeight: 0.96
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                verticalAlignment: Text.AlignBottom
            }
            LibraryLabel {
                width: parent.width
                visible: text !== ""
                text: !door.playingHere ? door.note : door.note === "" ? qsTr("Sonando") : qsTr("Sonando · %1").arg(door.note)
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                color: Theme.scenes.inkSoft
                font.pixelSize: Theme.scenes.small(door.unit)
                font.weight: Theme.type.medium
            }
        }
        Loader {
            active: door.playable && door.bloom > 0.3
            x: door.width - width - Theme.px(20)
            y: door.tall - height - Theme.px(20)
            sourceComponent: HoverPlayButton {
                size: "lg"
                overlayLensEnabled: false
                uri: door.uri
                name: door.title
                shown: door.open && door.bloom > 0.6
                onPlayRequested: door.playRequested()
            }
        }
    }
}
