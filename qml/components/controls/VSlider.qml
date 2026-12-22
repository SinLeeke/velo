import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../glass"

// Horizontal slider (ref_02: green fill, dark track, vertical bar knob). Arrow keys step,
// Home/End jump (built into T.Slider). Bind `value`; write it back from onMoved.
// `text` is the accessible name and must be a qsTr() string.
T.Slider {
    id: control

    property string text: ""

    implicitWidth: Theme.size.coverMax
    implicitHeight: Math.max(Theme.size.iconButton, Theme.size.minimumHitTarget)
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    padding: 0

    Accessible.name: text
    Accessible.role: Accessible.Slider
    opacity: enabled ? 1 : Theme.library.disabledOpacity
    Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }

    background: Item {
        id: track
        readonly property real headX: control.handle.x + control.handle.width / 2
        x: control.leftPadding
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: control.availableWidth
        height: Theme.control.sliderKnobHeight

        Rectangle {   // remaining track: controlBorder, >= 3:1 on the card (WCAG 1.4.11)
            anchors.verticalCenter: parent.verticalCenter
            x: track.headX
            width: parent.width - x
            height: Theme.stroke.progress
            radius: height / 2
            color: Theme.controlBorder
        }
        Rectangle {   // filled part
            anchors.verticalCenter: parent.verticalCenter
            width: track.headX
            height: Theme.stroke.progress
            radius: height / 2
            color: control.enabled ? Theme.accentFill : Theme.textDisabled
        }
    }

    handle: Item {
        id: knob
        readonly property bool clear: Theme.g5.lens && control.pressed
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: Theme.g5.thumbWidth
        height: Theme.g5.thumbHeight
        property real heldScale: clear ? Theme.g5.thumbHeldScale : 1
        scale: Theme.g5.glass ? (Theme.g5.lens ? heldScale : 1)
                             : control.pressed ? Theme.feel.knobGrow : 1
        Behavior on heldScale {
            enabled: Theme.g5.lens
            SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon }
        }
        Behavior on scale {
            enabled: !Theme.g5.glass
            ScaleAnimator { duration: Math.max(1, control.pressed ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        Rectangle {   // keyboard focus
            anchors.fill: parent
            anchors.margins: -2 * Theme.stroke.focus
            radius: height / 2
            visible: control.visualFocus
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
        ButtonBody {   // a pearl in both finishes, as GlassThumb
            anchors.fill: parent
            fillA: control.enabled ? Theme.g5.thumbFill : Theme.textDisabled
            fillB: fillA
            shade: Theme.relief.pearlShade
            rim: Theme.g5.thumbEdge
            hot: control.hovered || control.pressed
            opacity: knob.clear && !control.visualFocus ? 0 : 1
            Behavior on opacity {
                enabled: Theme.g5.lens
                OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
        ShaderEffectSource {
            id: trackPicture
            sourceItem: knob.clear || lens.awake ? track : null
            live: knob.clear
            visible: false
        }
        GlassLens {
            id: lens
            objectName: "sliderLens"
            anchors.fill: parent
            texture: trackPicture
            imageRect: Qt.rect(track.x - knob.x, track.y - knob.y, track.width, track.height)
            refraction: Theme.g5.sliderRefraction
            magnify: 0
            rimLight: Theme.g5.thumbRim
            down: knob.clear
        }
    }
}
