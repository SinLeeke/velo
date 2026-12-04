import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import QtQuick.Effects
import "../theme"
import "library"
import "glass"

// Generic icon-only button (Material Symbols Rounded SVG tinted by IconImage, no shader).
// Defaults suit the neutral library world; the Now Playing surface passes cover.* colors.
// `text` is the accessible name and must be a qsTr() string; it is also the tooltip shown on
// hover or keyboard focus (Windows convention for icon-only buttons). `toolTip: ""` hides it.
// `toggle: true` when `active` is an on/off state (shuffle, repeat, lyrics): screen readers
// then announce it as a toggle button, pressed or not.
// F1: `size` "sm" (default, as it was) | "md" | "lg" follows Theme.button.height, so an icon
// button lines up with a LibraryButton of the same size; the glyph keeps `iconSize`.
T.AbstractButton {
    id: control

    property bool glassLensEnabled: true
    property url iconSource
    property int iconSize: Theme.icon.md
    property color ink: Theme.text
    property color inkDisabled: Theme.textDisabled
    property color hoverFill: Theme.surface2
    property color restFill: Theme.library.clearPaint   // e.g. the always-on disc of the close button
    property bool active: false                     // toggled state (shuffle, repeat, lyrics)
    property bool toggle: false                     // `active` is an on/off state (accessibility)
    property color activeFill: Theme.accentSoft
    property color activeInk: ink
    property real fillRadius: height / 2            // hover disc
    property real activeRadius: fillRadius          // active state may use a rounded square
    property string toolTip: text
    property string size: "sm"

    implicitWidth: Theme.button.height[size] || Math.max(Theme.size.iconButton, Theme.size.minimumHitTarget)
    implicitHeight: implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    padding: 0

    Accessible.name: text
    Accessible.role: Accessible.Button
    Accessible.checkable: toggle || checkable
    Accessible.checked: toggle ? active : checked

    // Space activates the focused button (T.AbstractButton), ahead of any window Shortcut.
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    // Specific handlers on consumers (e.g. mute) get first refusal. A generic handler avoids
    // firing both an inherited Return signal handler and the consumer's own action.
    Keys.onPressed: event => {
        if (enabled && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            clicked()
            event.accepted = true
        }
    }

    // Press: the button settles at once (scale) and springs back on release (Theme.button).
    // Hover: the hover fill crossfades with the resting one (opacity: instant in, fast out).
    // Transform and opacity only.
    readonly property bool hot: !active && enabled && (hovered || pressed)
    // Consumers may bind `scale` themselves (Inicio's quick tiles); the press then stays theirs.
    property real pressFactor: 1
    scale: lens.moves ? lens.hostScale : pressFactor
    onPressedChanged: {
        if (pressed) tipSuppressed = true   // v0.9.2, see below
        release.stop()
        if (pressed || !Theme.button.springs) pressFactor = pressed ? Theme.feel.pressScale : 1
        else release.start()
    }
    SpringAnimation { id: release; target: control; property: "pressFactor"; to: 1; spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
    // C6: a short pop of the glyph (1 → likePop → 1, `base` in total), e.g. when a song is saved.
    function pop() { glyphUnpop.stop(); glyphToggle.stop(); glyphPop.restart() }
    // Regla 7: a toggle (`toggle: true`) confirms with its glyph: a small pop when it turns ON,
    // a shrink without overshoot when it turns OFF. Not on first load, not when motion is off.
    function unpop() { glyphPop.stop(); glyphToggle.stop(); glyphUnpop.restart() }
    property bool ready: false
    Component.onCompleted: ready = true
    onActiveChanged: {
        if (!toggle || !ready || !visible || Theme.motion.scale <= 0) return
        if (active) { glyphPop.stop(); glyphUnpop.stop(); glyphToggle.restart() }
        else unpop()
    }

    // v0.9.2: after a press the tooltip stays away until the pointer leaves (a click that flips
    // the theme changed its text mid-crossfade and the bubble showed up torn at the edge).
    property bool tipSuppressed: false
    onHoveredChanged: if (!hovered) tipSuppressed = false

    // Tooltip: built only while the pointer or the keyboard focus is on the button (none in
    // long lists at rest). T.ToolTip waits Theme.tip.delay
    // before showing; a press hides it. Opacity only, no timer of ours.
    Loader {
        active: control.visible && Theme.windowVisible && control.toolTip !== "" && control.enabled && !control.pressed
                && !control.tipSuppressed
                && (control.hovered || control.visualFocus)
        sourceComponent: T.ToolTip {
            objectName: "iconToolTip"
            parent: control
            visible: true
            delay: Theme.interactionAllowed ? Theme.tip.delay : 0
            text: control.toolTip
            width: Math.min(Theme.tip.maxWidth, implicitWidth)
            x: Math.round((control.width - width) / 2)
            y: -height - Theme.tip.gap
            padding: Theme.tip.padding
            margins: Theme.space.xs          // kept inside the window; flips under the button near the top edge
            closePolicy: T.Popup.NoAutoClose
            enter: Transition { OpacityAnimator { from: 0; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            exit: null
            contentItem: LibraryLabel {
                text: control.toolTip
                wrapMode: Text.Wrap
                font.pixelSize: Theme.type.caption
                font.weight: Theme.type.semibold
            }
            background: Rectangle {
                color: Theme.surface2
                radius: Theme.radius.md
                RectangularShadow {
                    z: -1
                    anchors.fill: parent
                    radius: parent.radius
                    offset.y: Theme.elevation.popover.offsetY
                    blur: Theme.elevation.popover.blur
                    spread: Theme.elevation.popover.spread
                    color: Theme.elevation.popoverShadow
                }
            }
        }
    }

    background: Item {
        Rectangle {   // resting / active fill
            anchors.fill: parent
            radius: control.active ? control.activeRadius : control.fillRadius
            color: control.active ? control.activeFill : control.restFill
            opacity: control.hot ? 0 : 1
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, control.hot ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        Rectangle {   // hover fill (Glass: GlassSheen below instead)
            anchors.fill: parent
            visible: !Theme.g3.glass
            radius: control.fillRadius
            color: control.hoverFill
            opacity: control.hot ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, control.hot ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        GlassSheen {
            anchors.fill: parent
            radius: control.active ? control.activeRadius : control.fillRadius
            rest: control.active ? "glint" : "none"
            hot: control.hot
            down: control.pressed && control.enabled
        }
        GlassLens {
            id: lens
            anchors.fill: parent
            radius: control.active ? control.activeRadius : control.fillRadius
            rest: true
            hot: control.hovered && control.enabled
            down: control.down
            pressAt: Qt.point(control.pressX, control.pressY)
            visible: control.glassLensEnabled && control.opacity > 0
        }
        Rectangle {   // keyboard focus ring
            anchors.fill: parent
            visible: control.visualFocus
            radius: control.active ? control.activeRadius : control.fillRadius
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: control.ink
        }
    }

    contentItem: Item {
        IconImage {
            id: glyph
            anchors.centerIn: parent
            source: control.iconSource
            sourceSize: Qt.size(control.iconSize, control.iconSize)
            color: !control.enabled ? control.inkDisabled
                 : control.active ? control.activeInk
                 : control.ink
        }
        SequentialAnimation {
            id: glyphToggle
            ScaleAnimator { target: glyph; from: 1; to: Theme.feel.togglePop; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            ScaleAnimator { target: glyph; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        SequentialAnimation {
            id: glyphUnpop
            ScaleAnimator { target: glyph; from: 1; to: Theme.feel.unpopScale; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            ScaleAnimator { target: glyph; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        SequentialAnimation {
            id: glyphPop
            ScaleAnimator { target: glyph; from: 1; to: Theme.feel.likePop; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            ScaleAnimator { target: glyph; to: 1; duration: Math.max(1, Theme.motion.base - Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
        }
    }
}
