import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../library"

// One of Inicio's shortcuts as an object: a piece of glass with its own mechanism inside
// (glass/shaders/charm.frag) and its name under it. The mechanism runs while it is pointed at, and
// goes on with the music while what it does is on.
T.AbstractButton {
    id: charm
    property int kind: 0                           // charm.frag: 0 heart, 1 drops, 2 strands, 3 call
    property real unit: 1
    property bool toggles: false
    property bool on: false
    property bool effectsAllowed: true
    property real come: 1                          // 0-1: its entrance
    readonly property real k: Math.max(0.94, Math.min(1.35, unit))
    readonly property int glassW: Math.round(Theme.vinyl.charmW * k)
    readonly property int glassH: Math.round(Theme.vinyl.charmH * k)
    implicitWidth: Math.max(glassW, label.implicitWidth)
    implicitHeight: glassH + Theme.px(6) + label.implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    opacity: Math.min(1, come * 1.5)
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.checkable: toggles
    Accessible.checked: toggles && on
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    HoverHandler { id: under }
    contentItem: Item {
        Item {
            id: body
            width: charm.glassW
            height: charm.glassH
            anchors.horizontalCenter: parent.horizontalCenter
            property real rise: charm.hovered || charm.visualFocus ? 1 : 0
            property real press: charm.down ? 1 : 0
            property real lit: charm.on ? 1 : 0
            Behavior on rise { enabled: charm.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
            Behavior on press { enabled: charm.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
            Behavior on lit { enabled: charm.effectsAllowed && Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.motion.slow); easing.type: Easing.OutCubic } }
            transform: Translate { y: -Theme.px(3) * body.rise + Theme.px(34) * (1 - charm.come) }
            scale: (1 + 0.035 * body.rise) * (1 - (1 - Theme.feel.pressScale) * body.press) * (0.86 + 0.14 * charm.come)
            ShaderEffect {
                id: glass
                x: -Theme.vinyl.charmPad
                y: -Theme.vinyl.charmPad
                width: body.width + 2 * Theme.vinyl.charmPad
                height: body.height + 2 * Theme.vinyl.charmPad
                property real kind: charm.kind
                property real phase: charm.kind === 1 ? 0.35 : 0
                property real on: body.lit
                property real hot: Math.max(0, Math.min(1, body.rise))
                property real down: Math.max(0, body.press)
                property real dark: Theme.dark ? 1 : 0
                property real radius: Theme.vinyl.charmRadius * charm.k
                property real glyph: Theme.vinyl.charmGlyph * charm.k
                property real pad: Theme.vinyl.charmPad
                property size itemSize: Qt.size(width, height)
                property point look: under.hovered && charm.effectsAllowed
                    ? Qt.point(2 * under.point.position.x / Math.max(1, charm.width) - 1, 2 * Math.min(1, under.point.position.y / Math.max(1, charm.glassH)) - 1)
                    : Qt.point(0, -0.3)
                property color lightA: Theme.light.a
                property color lightB: Theme.light.b
                property color pop: Theme.accentFill
                property color ink: Theme.text
                property color line: Theme.glass.effectiveHighContrast ? Theme.controlBorder : Theme.vinyl.charmLine
                fragmentShader: Qt.resolvedUrl("../glass/shaders/charm.frag.qsb")
                // Pointed at it runs; left alone it finishes its turn and stops where it began.
                readonly property real home: charm.kind === 1 ? 0.35 : 0
                readonly property bool runs: charm.visible && charm.effectsAllowed && Theme.motion.scale > 0
                    && (charm.hovered || charm.visualFocus || phase !== home || (charm.on && Theme.v6.live && Backend.Player.isPlaying))
                FrameAnimation {
                    running: glass.runs
                    onTriggered: {
                        const turn = 2 * Math.PI, next = glass.phase + turn * Math.min(0.1, frameTime) * 1000 / Theme.vinyl.charmTurn
                        const crossed = glass.phase < glass.home + turn && next >= glass.home + turn
                        const stays = charm.hovered || charm.visualFocus || (charm.on && Theme.v6.live && Backend.Player.isPlaying)
                        glass.phase = crossed ? (stays ? next - turn : glass.home) : next
                    }
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Theme.px(4)
                visible: charm.visualFocus
                radius: Theme.vinyl.charmRadius * charm.k + Theme.px(4)
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
        }
        LibraryLabel {
            id: label
            anchors.bottom: parent.bottom
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: charm.text
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            color: charm.on ? Theme.accent : charm.hovered ? Theme.text : Theme.textSecondary
            opacity: charm.come * charm.come * charm.come
            Accessible.ignored: true
        }
    }
}
