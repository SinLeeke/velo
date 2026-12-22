import QtQuick
import QtQuick.Templates as T
import QtQuick.Window
import Velo.Backend as Backend
import "../../theme"
import "../library"

// One mood of the DJ: a tile whose three ribbons of light move the way that music does (sharp and
// fast for Energía, a slow swell for Relajo…; numbers in DjMoods). They move while the pointer or
// the keyboard rests on the tile, and while the mood plays; otherwise the drawing stands still.
T.AbstractButton {
    id: tile
    property string moodKey: ""
    property var look: ({})
    // Playing an album, an artist or a playlist afterwards ends the mood.
    readonly property bool selected: Backend.Actions.djMood === moodKey
        && (Backend.Actions.djRequestState === "buscando" || (Backend.Actions.djRequestState === "sonando"
            && !/^spotify:(playlist|album|artist|show|user|collection)/.test(Backend.Player.contextUri)))
    // Under the pointer or the focus it shows itself even in silence (that is when a mood is
    // chosen); the one playing moves with the music and stops with it.
    readonly property bool awake: (hovered || visualFocus ? Theme.interactionAllowed : selected && Theme.effectsAllowed)
        && visible && tile.Window.window !== null && Theme.motion.scale > 0 && Theme.windowFocused
    readonly property real turns: 200 * Math.PI
    objectName: "djMood_" + moodKey
    onAwakeChanged: {
        drift.stop()
        if (!awake) return
        drift.from = drawing.phase % turns
        drift.to = drift.from + turns
        drift.start()
    }
    hoverEnabled: true
    padding: 0
    Accessible.role: Accessible.RadioButton
    Accessible.name: text
    Accessible.checkable: true
    Accessible.checked: selected
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    onClicked: Backend.Actions.startDjMood(moodKey)
    scale: down && Theme.motion.scale > 0 ? Theme.feel.pressScale : 1
    Behavior on scale {
        ScaleAnimator { duration: Math.max(1, tile.down ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    }
    background: Item {
        ShaderEffect {
            id: drawing
            anchors.fill: parent
            property real phase: tile.look.start || 0
            property real lift: tile.hovered || tile.visualFocus || tile.selected ? 1 : 0
            Behavior on lift { enabled: Theme.motion.base > 0; NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutCubic } }
            property real freq: tile.look.freq
            property real amp: tile.look.amp
            property real sharp: tile.look.sharp || 0
            property real bounce: tile.look.bounce || 0
            property real tilt: tile.look.tilt || 0
            property real spread: tile.look.spread || 0
            property real gap: tile.look.gap || 0
            property real soft: tile.look.soft * Theme.zoomFactor
            property real radius: Theme.radius.md
            property real live: tile.selected ? 1 : 0
            property size size: Qt.size(width, height)
            property color colorA: Theme.blendA
            property color colorB: Theme.blendB
            property color light: Theme.blendInk
            property color accent: Theme.accent
            fragmentShader: Qt.resolvedUrl("shaders/mood.frag.qsb")
            // 100 turns of the first ribbon are whole turns of the other two: the loop has no seam.
            NumberAnimation {
                id: drift
                target: drawing
                property: "phase"
                duration: 1000 * tile.turns / Math.max(0.1, tile.look.speed)
                loops: Animation.Infinite
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: Theme.radius.md
            color: Theme.library.clearPaint
            border.width: tile.visualFocus || tile.selected ? Theme.stroke.focus : Theme.stroke.hairline
            border.color: tile.visualFocus ? Theme.focusRing : tile.selected ? Theme.accent : Theme.pill.border
        }
    }
    contentItem: Item {
        LibraryLabel {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: Theme.space.sm
            anchors.rightMargin: Theme.space.xs
            anchors.bottomMargin: Theme.space.xs
            text: tile.text
            color: Theme.blendInk
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            Accessible.ignored: true
        }
    }
}
