import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../glass"

// Filter chip (pill): artist discography types, search result types (F2). Selected = accent
// soft fill with accent ink; idle = surface2. Keyboard focus draws the focus ring.
T.Button {
    id: chip
    property bool glassLensEnabled: true
    property bool travellingSelection: false
    property bool selected: false
    readonly property bool live: enabled && (hovered || down)
    implicitHeight: Theme.library.chipHeight
    implicitWidth: measure.advanceWidth + leftPadding + rightPadding
    leftPadding: Theme.space.lg
    rightPadding: Theme.space.lg
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    opacity: enabled ? 1 : Theme.library.disabledOpacity
    checkable: false
    Accessible.role: Accessible.RadioButton
    Accessible.checkable: true
    Accessible.checked: selected
    Accessible.name: text
    // Space activates the focused chip (T.Button), ahead of any window Shortcut.
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    TextMetrics { id: measure; text: chip.text; font.family: Theme.family; font.pixelSize: Theme.type.caption; font.weight: Theme.type.semibold }
    // Press: the chip settles at once (scale) and springs back on release (Theme.button).
    // Selection crossfades the neutral and the accent fills (opacity, fast), the ink too (two
    // labels, accent over neutral); hover fades its fill (instant in, fast out). Opacity and
    // scale only.
    // Consumers may bind `scale` themselves (Inicio's quick tiles); the press then stays theirs.
    property real pressFactor: 1
    // G5a-2: with Glass the chip is a Liquid Glass lens (bent, lit rim at rest; swells under the
    // pointer); the press grows it instead of settling it.
    scale: chipLens.moves ? chipLens.hostScale : pressFactor
    onDownChanged: {
        release.stop()
        if (down || !Theme.button.springs) pressFactor = down ? Theme.feel.pressScale : 1
        else release.start()
    }
    SpringAnimation { id: release; target: chip; property: "pressFactor"; to: 1; spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
    readonly property bool hoverShown: live && !selected
    background: Item {
        Rectangle {   // idle fill (Glass: GlassSheen frost instead)
            anchors.fill: parent
            visible: !Theme.g3.glass
            radius: height / 2
            color: Theme.surface2
            opacity: chip.selected ? 0 : 1
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        Rectangle {   // hover fill
            anchors.fill: parent
            visible: !Theme.g3.glass
            radius: height / 2
            color: Theme.surface3
            opacity: chip.hoverShown ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, chip.hoverShown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        Rectangle {   // selected fill
            visible: !chip.travellingSelection
            anchors.fill: parent
            radius: height / 2
            color: Theme.accentSoft
            opacity: chip.selected && !chip.travellingSelection ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        Item {
            visible: !chip.travellingSelection
            anchors.fill: parent
            GlassSheen {
                anchors.fill: parent
                rest: chip.selected ? "glint" : "frost"
                hoverFrost: !chip.selected
                hot: chip.hoverShown
                down: chip.down
            }
        }
        GlassLens {
            id: chipLens
            visible: chip.glassLensEnabled
            anchors.fill: parent
            radius: height / 2
            rest: true
            hot: chip.hovered && chip.enabled
            down: chip.down
            pressAt: Qt.point(chip.pressX, chip.pressY)
        }
        Rectangle {   // keyboard focus ring
            anchors.fill: parent
            radius: height / 2
            visible: chip.visualFocus
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
    }
    contentItem: Item {
        implicitWidth: idleInk.implicitWidth
        implicitHeight: idleInk.implicitHeight
        LibraryLabel {
            id: idleInk
            anchors.fill: parent
            text: chip.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            opacity: chip.selected ? 0 : 1
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        LibraryLabel {
            anchors.fill: parent
            text: chip.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Theme.accent
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            opacity: chip.selected ? 1 : 0
            Accessible.ignored: true
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
    }
}
