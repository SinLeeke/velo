import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../dj"
import "../library"

// The DJ on Inicio's stage: a sphere of the song's light (shaders/orb.frag), what it says and «Pedir».
// Touching the sphere starts it or, when it is on, changes its mood.
Item {
    id: dj
    property real unit: 1
    property bool effectsAllowed: true
    readonly property bool on: Backend.Player.djActive
    readonly property string says: on && Backend.Player.djLine !== "" ? Backend.Player.djLine : on ? qsTr("Sigo contigo. ¿Cambiamos de onda?") : qsTr("¿Qué te pongo hoy?")
    readonly property real ball: Math.round(Math.min(Theme.px(76) * unit, width * 0.40))
    signal focused()
    implicitHeight: Math.max(ball, words.implicitHeight)
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("DJ")

    DjPanel { id: panel }
    T.AbstractButton {
        id: sphere
        objectName: "stageDj"
        width: dj.ball
        height: width
        anchors.verticalCenter: parent.verticalCenter
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        text: dj.on ? qsTr("Cambiar de onda") : qsTr("Escuchar al DJ")
        Accessible.name: text
        Accessible.role: Accessible.Button
        onActiveFocusChanged: if (activeFocus) dj.focused()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        onClicked: dj.on ? Backend.Actions.djNextSegment() : Backend.Actions.startDj()
        scale: down ? Theme.feel.pressScale : 1
        Behavior on scale { enabled: dj.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon } }
        background: Item {
            ShaderEffect {
                id: light
                anchors.centerIn: parent
                width: parent.width / 0.60          // the shader's R: the rest of the quad is its glow
                height: width
                property real phase: 0.7
                property real awake: dj.on ? 1 : 0
                property real voice: Backend.Player.djSpeaking && dj.effectsAllowed ? 1 : 0
                property real hot: sphere.hovered || sphere.visualFocus ? 1 : 0
                property real dark: Theme.dark ? 1 : 0
                property real side: width * Screen.devicePixelRatio
                property color lightA: Theme.light.a
                property color lightB: Theme.light.b
                property color pop: Theme.accentFill
                fragmentShader: Qt.resolvedUrl("../glass/shaders/orb.frag.qsb")
                component Ease: Behavior { enabled: dj.effectsAllowed; NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutCubic } }
                Ease on awake {}
                Ease on voice {}
                Ease on hot {}
                readonly property bool stirs: dj.visible && dj.effectsAllowed && Theme.v6.live && (Backend.Player.isPlaying || sphere.hovered || Backend.Player.djSpeaking)
                property double since: 0
                onStirsChanged: {
                    if (stirs) { since = Date.now(); return }
                    phase = (phase + 2 * Math.PI * (Date.now() - since) / Theme.stage.orbTurn) % (2 * Math.PI)
                }
                UniformAnimator { target: light; uniform: "phase"; from: light.phase; to: light.phase + 2 * Math.PI; duration: Theme.stage.orbTurn; loops: Animation.Infinite; running: light.stirs }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Theme.px(4)
                visible: sphere.visualFocus
                radius: width / 2
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
        }
    }
    Column {
        id: words
        x: dj.ball + Theme.px(18)
        width: Math.max(0, dj.width - x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.px(3)
        LibraryLabel {
            width: parent.width
            text: qsTr("DJ")
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            color: Theme.textSecondary
        }
        LibraryLabel {
            objectName: "stageDjLine"
            width: parent.width
            text: dj.says
            wrapMode: Text.Wrap
            maximumLineCount: 3
            font.pixelSize: Math.round(Theme.type.body * Math.min(1.35, Math.max(1, dj.unit)))
            font.weight: Theme.type.bold
            lineHeight: 1.04
        }
        Item { width: 1; height: Theme.px(3) }
        LibraryButton {
            id: ask
            objectName: "stageDjAsk"
            size: "sm"
            variant: "secondary"
            text: qsTr("Pedir")
            Accessible.name: qsTr("Pedirle algo al DJ")
            onActiveFocusChanged: if (activeFocus) dj.focused()
            onClicked: panel.toggleFrom(ask, false)
        }
    }
}
