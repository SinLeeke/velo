import QtQuick
import QtQuick.Controls.impl
import "../../theme"
import "../controls"
import "../glass"

// P5a: the Ajustes switch with a physical knob. Same track, colours, focus ring and a11y as
// VToggle; only the knob changes: it widens while pressed (toward the side it will go) and
// springs across with one small overshoot. Motion off (Reducir movimiento, Modo rendimiento,
// hidden window): it jumps. A spring per click, nothing in rest.
VToggle {
    id: control
    contentItem: Item {
        Item {
            id: knob
            objectName: "springKnob"
            readonly property real d: control.height - 2 * Theme.control.toggleKnobInset
            readonly property bool springs: Theme.button.springs
            height: d
            width: control.pressed && springs ? Math.round(d * Theme.p5a.knobStretch) : d
            y: Theme.control.toggleKnobInset
            x: control.checked ? control.width - width - Theme.control.toggleKnobInset : Theme.control.toggleKnobInset
            Behavior on x {
                enabled: knob.springs
                SpringAnimation { spring: Theme.p5a.indexSpring; damping: Theme.p5a.indexDamping; epsilon: 0.25 }
            }
            Behavior on width {
                enabled: knob.springs
                NumberAnimation { duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
            ButtonBody {   // a pearl, as in VToggle
                anchors.fill: parent
                fillA: Theme.textSecondary
                fillB: fillA
            }
            ButtonBody {
                anchors.fill: parent
                fillA: Theme.g5.thumbFill
                fillB: fillA
                shade: Theme.relief.pearlShade
                opacity: control.checked ? 1 : 0
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                }
            }
            // On is confirmed by shape too (VToggle, regla 7).
            IconImage {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("../../icons/check.svg")
                width: Math.round(knob.d * 0.7); height: width
                sourceSize: Qt.size(width, width)
                color: Theme.dark ? Theme.bg : Theme.accent
                opacity: control.checked ? 1 : 0
                scale: control.checked ? 1 : Theme.feel.dotFrom
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                Behavior on scale {
                    enabled: control.checked
                    ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
            }
        }
    }
}
