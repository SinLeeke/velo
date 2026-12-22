import QtQuick
import "../../theme"

// The body of every secondary control that must read as a button on a plain page: action pills
// (LibraryButton variant "secondary"), genre and filter chips, Mezclar. A wash of the theme's
// blend with a rim of the same hue; chosen = the two blending colours melting into each other.
// The third colour stays with what plays (the round play disc). Opacity-only transitions.
Rectangle {
    id: frame
    property bool selected: false
    property bool hot: false
    radius: height / 2
    color: Theme.pill.fill
    border.width: Theme.stroke.hairline
    border.color: hot ? Theme.pill.borderHover : Theme.pill.border
    Accessible.ignored: true
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.pill.fillHover
        border.width: parent.border.width
        border.color: parent.border.color
        opacity: frame.hot && !frame.selected ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, frame.hot ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.blendA }
            GradientStop { position: 1; color: Theme.blendB }
        }
        opacity: frame.selected ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
}
