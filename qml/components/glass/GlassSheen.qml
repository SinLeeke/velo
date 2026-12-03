import QtQuick
import "../../theme"

// G3: the Glass look of a control. No blur of its own (the panel behind is already frosted):
// a translucent white frost, a 1 px edge, and a light catch at the top that brightens on hover
// and press. Draws nothing without Glass (or in high contrast). Opacity only; it never follows
// the pointer, so Reducir movimiento keeps it as is.
//  rest: "none" (ghost: only while hot) | "frost" (chips, search, secondary) | "glint" (primary,
//        toggles: light catch only, the control keeps its own fill)
Item {
    id: sheen
    property real radius: height / 2
    property string rest: "none"
    property bool hot: false            // hovered
    property bool down: false           // pressed
    property bool hoverFrost: true      // false: the control has its own hover fill (primary)
    property bool edge: true            // false: the control already draws a border
    readonly property bool lit: hot || down
    visible: Theme.g3.glass
    enabled: false

    Rectangle {   // resting frost
        anchors.fill: parent
        radius: sheen.radius
        color: Theme.g3.controlFill
        border.width: sheen.edge ? Theme.stroke.hairline : 0
        border.color: Theme.g3.edge
        opacity: sheen.rest === "frost" && !(sheen.lit && sheen.hoverFrost) ? 1 : 0
    }
    Rectangle {   // hover / press frost
        anchors.fill: parent
        radius: sheen.radius
        color: Theme.g3.controlHover
        border.width: sheen.edge ? Theme.stroke.hairline : 0
        border.color: Theme.g3.edge
        opacity: sheen.lit && sheen.hoverFrost ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, sheen.lit ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
    Rectangle {   // light catch: brightest at the top edge, gone above the label's middle
        objectName: "glassSheenCatch"
        anchors.fill: parent
        anchors.margins: Theme.stroke.hairline
        radius: Math.max(0, sheen.radius - Theme.stroke.hairline)
        opacity: sheen.down ? 1 : sheen.hot ? 0.8 : sheen.rest !== "none" ? 0.5 : 0
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.g3.sheen }
            GradientStop { position: 0.35; color: Theme.library.clearPaint }
        }
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, sheen.lit ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
}
