import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Templates as T
import QtQuick.Controls.impl
import "../../theme"
import "../skeleton"
import "../glass"
import "../motion"

// Round accent play/pause disc of the library player bar.
// Disabled: neutral disc, no hover, whole control at Theme.library.disabledOpacity.
// Keyboard focus (visualFocus only): ring inset by Theme.stroke.focus in
// Theme.library.focusOnAccent, so accent surrounds it on both sides (>= 3:1 in both modes).
// `text` is the accessible name and must be a qsTr() string.
// Play and pause become each other (PlayPauseGlyph).
// F1: `size` "sm" (player bar, default, as it was) | "md" | "lg" (big play of page headers),
// Theme.button.play; `busy` swaps the glyph for three dots and ignores presses.
T.AbstractButton {
    id: control
    property bool glassLensEnabled: true
    property string glassLensName: "glassLens"
    property url iconSource
    property string size: "sm"
    property bool busy: false
    property int iconSize: Theme.button.playIcon[size] || Theme.icon.md
    readonly property bool dimmed: !enabled && !busy
    readonly property bool live: enabled && (hovered || pressed)
    enabled: !busy
    implicitWidth: Theme.button.play[size] || Theme.size.iconButton
    implicitHeight: implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    padding: 0
    opacity: dimmed ? Theme.library.disabledOpacity : 1
    Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
    Accessible.name: text
    Accessible.role: Accessible.Button
    Accessible.description: busy ? qsTr("Cargando") : ""
    // Space activates the focused disc; the window's Space shortcut must not take it first (P1-3).
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    ToolTip {
        parent: control
        visible: control.enabled && control.hovered && !control.pressed && control.text !== ""
        delay: Theme.dj.tipDelay
        text: control.text
        padding: Theme.space.sm
        y: -height - Theme.space.sm
        background: SortMenu.PopoverBackground {}
        contentItem: LibraryLabel { text: control.text }
    }
    // Press: the disc settles at once (scale) and springs back on release (Theme.button). Hover:
    // the lighter fill fades in over the accent (opacity: instant in, fast out). Transform and
    // opacity only.
    // Consumers may bind `scale` themselves (Inicio's quick tiles); the press then stays theirs.
    property real pressFactor: 1
    scale: lens.moves ? lens.hostScale : pressFactor
    onDownChanged: {
        release.stop()
        if (down || !Theme.button.springs) pressFactor = down ? Theme.feel.pressScale : 1
        else release.start()
    }
    SpringAnimation { id: release; target: control; property: "pressFactor"; to: 1; spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
    background: Rectangle {
        radius: height / 2
        color: control.dimmed ? Theme.surface3 : Theme.accentFill
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.accentHover
            opacity: control.live ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, control.live ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        GlassLens {
            id: lens
            anchors.fill: parent
            radius: parent.radius
            rest: true
            hot: control.hovered && control.enabled
            down: control.down
            pressAt: Qt.point(control.pressX, control.pressY)
            objectName: control.glassLensEnabled ? control.glassLensName : ""
            visible: control.glassLensEnabled
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: Theme.stroke.focus
            radius: height / 2
            visible: control.visualFocus && control.enabled
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.library.focusOnAccent
        }
    }
    contentItem: Item {
        PlayPauseGlyph {
            anchors.centerIn: parent
            source: control.iconSource
            size: control.iconSize
            color: control.dimmed ? Theme.textSecondary : Theme.accentFillInk
            opacity: control.busy ? 0 : 1
        }
        Loader {
            anchors.centerIn: parent
            active: control.busy
            sourceComponent: BusyDots { color: Theme.accentFillInk }
        }
    }
}
