import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../glass"
import "../motion"

// Play/pause on a clean round disc in the cover's standout colour (Theme.trio.pop) with a soft RectangularShadow and, only while
// music plays, a faint halo ring that breathes around it. The user asked for a plain circle or a
// design of our own instead of the scalloped "flower"; this is the own design: a quiet disc whose
// only ornament is the breathing ring (ambient, so it stops when paused/minimised/Modo rendimiento).
// Motion (opacity + scale only, all retargetable):
//  - press: the whole control settles to pressScale in `instant` (<= 90 ms), back in `fast`;
//  - hover (mouse only): lifts to hoverLift;
//  - play: the face pops (1 -> 1.1 -> 1) when playback starts;
//  - play <-> pause: the triangle splits into the two bars and back (PlayPauseGlyph).
T.AbstractButton {
    id: control

    property bool playing: false

    readonly property real popScale: Theme.feel.discPop
    readonly property real haloMaxScale: Theme.feel.haloMaxScale
    readonly property bool haloOn: playing && enabled && visible && Theme.effectsAllowed && Theme.windowFocused
        && Theme.motion.scale > 0 && Window.window !== null && Window.window.visible
        && Window.window.visibility !== Window.Minimized
    // V6: with the visualizer's bands flowing (Theme.v6.live) the disc thumps on the beat and
    // its ring follows the kick instead of the timed breath (same ring look, the music's clock).
    readonly property bool beatOn: haloOn && Theme.v6.live
    readonly property real kick: beatOn ? Theme.v6.kick : 0
    readonly property bool animatable: visible && Window.window !== null && Window.window.visible
        && Window.window.visibility !== Window.Minimized && Window.window.visibility !== Window.Hidden

    implicitWidth: Theme.size.playDisc
    implicitHeight: Theme.size.playDisc
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    padding: 0
    text: playing ? qsTr("Pausar") : qsTr("Reproducir")
    Accessible.name: text
    Accessible.role: Accessible.Button
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    NowPlayingToolTip { button: control }

    // Transform only: a mouse pointer lifts the disc (not touch or keyboard focus) and a press
    // settles it. Down is quick (instant), the way back a little slower (fast); retargets mid-way.
    // Interaction motion: it works also with the music paused (the leader's rule 1).
    HoverHandler {
        id: mouseHover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }
    // V6: the same spring as every IconButton/LibraryButton (Theme.button): down at once, back
    // with one small overshoot.
    // G5a-3: with Glass the lens owns hover and press (it grows instead of settling).
    scale: playLens.moves ? playLens.hostScale
        : pressed ? Theme.feel.pressScale : mouseHover.hovered && enabled ? Theme.feel.hoverLift : 1
    Behavior on scale {
        enabled: control.animatable && Theme.button.springs && !playLens.moves
        SpringAnimation {
            spring: control.pressed ? Theme.button.spring * 4 : Theme.button.spring
            damping: control.pressed ? 1 : Theme.button.damping
            epsilon: Theme.button.epsilon
        }
    }

    onPlayingChanged: if (playing && animatable && Theme.motion.scale > 0) facePop.restart()

    background: Item {
        Rectangle {
            objectName: "playBeatRing"
            anchors.fill: parent
            visible: control.beatOn
            radius: width / 2
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.trio.pop
            opacity: control.kick * Theme.v6.playRingPeak
            scale: 1 + control.kick * (control.haloMaxScale - 1)
        }

        // The face (disc + shadow + glyphs) owns the pop; the control itself owns press/hover.
        Item {
            id: face
            anchors.fill: parent
            // The same piece as every primary button (relief, light under the pointer, sinks), in
            // the room's own standout colour.
            ButtonBody {
                id: disc
                anchors.fill: parent
                scale: 1 + control.kick * Theme.v6.playKick
                kind: "primary"
                lens: playLens
                hot: mouseHover.hovered && control.enabled
                down: control.pressed
                dimmed: !control.enabled
                fillA: control.enabled ? Qt.tint(Theme.trio.pop, Qt.rgba(1, 1, 1, 0.12)) : Theme.cover.inkFaint
                fillB: control.enabled ? Theme.trio.pop : Theme.cover.inkFaint
                lightA: Theme.trio.pop
                lightB: Theme.trio.pop
                shade: Qt.rgba(0, 0, 0, control.enabled ? Theme.elevation.raised.alpha : 0)
                rim: Theme.trio.pop
                // G5a-3: Liquid Glass rim (bent backdrop, lit edge), swells under the pointer.
                GlassLens {
                    id: playLens
                    objectName: "npPlayLens"
                    z: -1
                    anchors.fill: parent
                    radius: width / 2
                    rest: true
                    rimLight: 0
                    hot: mouseHover.hovered && control.enabled
                    down: control.pressed
                    pressAt: Qt.point(control.pressX, control.pressY)
                }
            }
            // Keyboard focus: a ring just outside the disc, in the cover ink (never animated).
            Rectangle {
                anchors.fill: parent
                anchors.margins: -2 * Theme.stroke.focus
                visible: control.visualFocus
                radius: width / 2
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.cover.ink
            }
            SequentialAnimation {
                id: facePop
                ScaleAnimator { target: face; from: 1; to: control.popScale; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                ScaleAnimator { target: face; to: 1; duration: Math.max(1, Theme.motion.base - Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
            }
        }
    }

    contentItem: Item {
        PlayPauseGlyph {
            objectName: "playDiscGlyph"
            anchors.centerIn: parent
            source: control.playing ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
            size: Theme.icon.play
            color: Theme.trio.ink
        }
    }
}
