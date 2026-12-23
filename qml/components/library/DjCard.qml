import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../dj"
import "../home"

// The DJ's door in «Hecho para ti»: the living sphere of the stage (glass/shaders/orb.frag) in the
// song's own light. Shut, a small one; open, it fills its side, says something and takes requests.
// Click: start the DJ or, when it is on, change its mood. Its loop runs only while music plays.
SceneDoor {
    id: card
    objectName: "homeDjCard"
    property bool inView: true
    readonly property bool live: Backend.Player.djActive
    readonly property string says: live && Backend.Player.djLine !== "" ? Backend.Player.djLine : live ? qsTr("Sigo contigo. ¿Cambiamos de onda?") : qsTr("¿Qué te pongo hoy?")
    open: true
    record: false
    playable: false
    toneA: Theme.light.a
    toneB: Theme.light.b
    title: qsTr("DJ")
    note: live ? qsTr("Cambiar de onda") : panel.voiceName
    Accessible.description: live ? panel.voiceName : qsTr("Escuchar al DJ")
    onClicked: live ? Backend.Actions.djNextSegment() : Backend.Actions.startDj()
    DjPanel { id: panel }

    ShaderEffect {
        id: orb
        readonly property real grown: Math.max(0, Math.min(1.04, card.bloom))
        readonly property real ball: card.slit * 0.70 + (card.tall * 0.60 - card.slit * 0.70) * grown
        width: ball / 0.60                        // the shader's R: the rest of the quad is its glow
        height: width
        x: card.width / 2 + (card.width / 2 - card.tall * 0.42) * grown - width / 2
        y: card.slit * 0.62 + (card.tall * 0.40 - card.slit * 0.62) * grown - height / 2
        property real phase: 0.7
        property real awake: card.live ? 1 : 0.35
        property real voice: Backend.Player.djSpeaking && card.effectsAllowed ? 1 : 0
        property real hot: card.warm
        property real dark: 1
        property real side: width * Screen.devicePixelRatio
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        property color pop: Theme.accentFill
        fragmentShader: Qt.resolvedUrl("../glass/shaders/orb.frag.qsb")
        component Ease: Behavior { enabled: card.effectsAllowed; NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutCubic } }
        Ease on awake {}
        Ease on voice {}
        FrameAnimation {
            running: card.visible && card.inView && card.effectsAllowed && Theme.v6.live
            onTriggered: orb.phase = (orb.phase + 2 * Math.PI * frameTime * 1000 / Theme.stage.orbTurn) % (2 * Math.PI)
        }
    }
    Column {
        id: talk
        visible: opacity > 0
        enabled: card.open
        opacity: Math.max(0, Math.min(1, (card.bloom - 0.55) / 0.4))
        x: Theme.px(24)
        y: card.tall - height - Theme.px(24)
        width: card.wide - 2 * x
        spacing: Theme.px(16)
        transform: Translate { y: Theme.px(14) * (1 - talk.opacity) }
        Text {
            readonly property real size: Math.round(Theme.scenes.doorName * 0.86 * card.unit)
            width: Math.max(Theme.px(150), card.wide - card.tall * 0.72 - Theme.px(30))
            text: card.says
            textFormat: Text.PlainText
            color: Theme.scenes.ink
            font.family: Theme.family
            font.pixelSize: size
            font.weight: Font.Black
            font.letterSpacing: Theme.stage.tight * size
            lineHeight: 0.96
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }
        Row {
            spacing: Theme.px(8)
            LibraryButton {
                variant: "primary"
                text: card.live ? qsTr("Cambiar de onda") : qsTr("Escuchar al DJ")
                onClicked: card.clicked()
            }
            LibraryButton {
                id: ask
                objectName: "homeDjRequest"
                variant: "secondary"
                text: qsTr("Pedir")
                Accessible.name: qsTr("Pedirle algo al DJ")
                onClicked: panel.toggleFrom(ask, false)
            }
        }
    }
}
