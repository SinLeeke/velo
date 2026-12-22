import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Templates as T
import QtQuick.Controls.impl
import "../../theme"
import "../skeleton"
import "../glass"

// Text button of the library world: sidebar entries (selected = the blend wash), ghost actions,
// and the primary accent action (Reproducir, Iniciar sesión).
// F1 variants (`variant`, or `primary: true`): "primary" accent fill · "secondary" a PillFrame
// (tinted, rimmed, round ends; `iconOnly` folds it to its glyph and the label moves to a tooltip,
// for narrow action rows) · "ghost" no fill until hover (default, as before). `size`: "sm" | "md" | "lg"
// (Theme.button; md is the size it always had). `busy`: the label gives way to three dots and
// presses are ignored (enabled is bound to !busy unless the consumer binds `enabled` itself).
// Disabled: no hover/press fill, accent dropped from primary, whole control at
// Theme.library.disabledOpacity. Keyboard focus (visualFocus only, never on mouse press):
// accent border on neutral fills; on the accent fill an inset accentInk ring so the indicator
// is surrounded by accent on both sides (>= 3:1 in both modes, see Theme.library.focusOnAccent).
T.Button {
    id: control
    property url iconSource
    property bool glassLensEnabled: kind !== "ghost"
    property bool primary: false
    property bool selected: false
    property string variant: "ghost"                  // "primary" | "secondary" | "ghost"
    property string size: "md"                        // "sm" | "md" | "lg"
    property bool busy: false
    property bool iconOnly: false
    property string toolTip: text                    // shown while folded
    property Component glyph: null                    // drawn in place of iconSource (iconSize square)
    readonly property bool pill: kind === "secondary"
    // How much wider the button is with its label than folded (action rows decide what to fold).
    readonly property real labelRoom: measure.advanceWidth + spacing + 2 * openPadding + iconSize - implicitHeight
    readonly property real openPadding: Theme.button.padding[size] || Theme.space.lg
    property color restFill: Theme.library.clearPaint
    readonly property string kind: primary ? "primary" : variant
    readonly property bool accentFill: kind === "primary"
    readonly property bool dimmed: !enabled && !busy
    readonly property bool hasIcon: iconSource.toString() !== "" || glyph !== null
    readonly property int iconSize: Theme.button.icon[size] || Theme.icon.md
    readonly property bool live: enabled && (hovered || down)
    enabled: !busy
    implicitHeight: Theme.button.height[size] || Theme.size.titleBar
    implicitWidth: iconOnly ? implicitHeight : measure.advanceWidth + leftPadding + rightPadding + (hasIcon ? iconSize + spacing : 0)
    leftPadding: iconOnly ? (implicitHeight - iconSize) / 2 : openPadding
    rightPadding: leftPadding
    spacing: Theme.space.sm
    font.pixelSize: Theme.button.font[size] || Theme.type.body
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    opacity: dimmed ? Theme.library.disabledOpacity : 1
    Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
    Accessible.name: text
    Accessible.description: busy ? qsTr("Cargando") : ""
    // Space activates the focused button (T.Button), ahead of any window Shortcut.
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    // M1b: Enter activates the focused button too (Space already does), as in dialogs.
    Keys.onReturnPressed: if (enabled) clicked()
    Keys.onEnterPressed: if (enabled) clicked()
    TextMetrics { id: measure; text: control.text; font.family: Theme.family; font.pixelSize: control.font.pixelSize; font.weight: Theme.type.semibold }
    // Press: the button settles at once (scale; wide buttons a little less, so it reads the
    // same) and springs back on release (Theme.button). Hover and selection: their fills fade in
    // over the resting one (opacity: hover instant in, fast out; selection fast). Transform and
    // opacity only; the ink changes at once.
    readonly property bool hoverShown: live && (accentFill || !selected)
    // Consumers may bind `scale` themselves (Inicio's quick tiles); the press then stays theirs.
    property real pressFactor: 1
    scale: lens.moves ? lens.hostScale : pressFactor
    onDownChanged: {
        release.stop()
        if (down || !Theme.button.springs)
            pressFactor = down ? (width > Theme.size.coverMin ? Theme.feel.pressScaleWide : Theme.feel.pressScale) : 1
        else
            release.start()
    }
    SpringAnimation { id: release; target: control; property: "pressFactor"; to: 1; spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
    background: Rectangle {
        radius: control.pill ? height / 2 : Theme.button.radius[control.size] || Theme.radius.md
        // G3: with Glass the primary is translucent accent and a secondary rests on frost.
        color: control.accentFill ? (control.dimmed ? Theme.surface3 : Theme.g3.glass ? Theme.g3.primaryFill : Theme.accentFill)
             : control.restFill
        PillFrame {
            anchors.fill: parent
            visible: control.pill && (!Theme.g3.glass || control.selected)
            hot: control.hoverShown
            selected: control.selected
        }
        Rectangle {   // selected fill
            anchors.fill: parent
            radius: parent.radius
            visible: !control.pill
            color: Theme.selection
            opacity: control.selected && !control.accentFill ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        Rectangle {   // hover / pressed fill (Glass, neutral kinds: GlassSheen frost instead)
            anchors.fill: parent
            visible: !control.pill && (control.accentFill || !Theme.g3.glass)
            radius: parent.radius
            color: control.accentFill ? Theme.accentFillHover : Theme.surface3
            opacity: control.hoverShown ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, control.hoverShown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        GlassSheen {
            anchors.fill: parent
            radius: parent.radius
            rest: control.accentFill && !control.dimmed ? "glint" : control.kind === "secondary" ? "frost" : "none"
            hoverFrost: !control.accentFill
            hot: control.hoverShown
            down: control.down
        }
        GlassLens {
            id: lens
            anchors.fill: parent
            radius: parent.radius
            rest: true
            hot: control.hovered && control.enabled
            down: control.down
            pressAt: Qt.point(control.pressX, control.pressY)
            visible: control.glassLensEnabled
        }
        Rectangle {   // keyboard focus ring on neutral fills
            anchors.fill: parent
            radius: parent.radius
            visible: control.visualFocus && !control.accentFill
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: Theme.stroke.focus
            radius: parent.radius - Theme.stroke.focus
            visible: control.visualFocus && control.accentFill && control.enabled
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.library.focusOnAccent
        }
    }
    property color ink: dimmed ? Theme.textSecondary : accentFill ? Theme.accentFillInk : selected ? (pill ? Theme.blendInk : Theme.blendText) : Theme.text
    readonly property color glyphInk: enabled && !accentFill && !selected ? (pill ? Theme.blendText : Theme.textSecondary) : ink
    Loader {
        active: control.iconOnly && control.hovered && !control.down
        sourceComponent: ToolTip {
            parent: control
            visible: true
            delay: Theme.interactionAllowed ? Theme.tip.delay : 0
            text: control.toolTip
            padding: Theme.space.sm
            y: -height - Theme.space.sm
            background: SortMenu.PopoverBackground {}
            contentItem: LibraryLabel { text: control.toolTip; font.pixelSize: Theme.type.caption }
        }
    }
    contentItem: Item {
        implicitWidth: content.implicitWidth
        implicitHeight: content.implicitHeight
        Row {
            id: content
            anchors.fill: parent
            spacing: control.spacing
            // Busy: the label keeps its place (no width change) and fades out under the dots.
            opacity: control.busy ? 0 : 1
            Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            IconImage {
                visible: control.hasIcon && control.glyph === null
                anchors.verticalCenter: parent.verticalCenter
                source: control.iconSource
                sourceSize: Qt.size(control.iconSize, control.iconSize)
                color: control.glyphInk
            }
            Loader {
                active: control.glyph !== null
                visible: active
                width: control.iconSize; height: width
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: control.glyph
            }
            LibraryLabel {
                visible: !control.iconOnly
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, control.width - control.leftPadding - control.rightPadding
                       - (control.hasIcon ? control.iconSize + control.spacing : 0))
                text: control.text
                color: control.ink
                font.pixelSize: control.font.pixelSize
                font.weight: Theme.type.semibold
            }
        }
        Loader {
            anchors.centerIn: parent
            active: control.busy
            sourceComponent: BusyDots { color: control.ink }
        }
    }
}
