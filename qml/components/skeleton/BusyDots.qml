import QtQuick
import "../../theme"

// "Working on it" mark for busy buttons (LibraryButton, LibraryPlayButton `busy`): three dots
// whose opacity walks left to right. Opacity only; runs only while shown with motion allowed,
// otherwise the three dots sit still at mid strength.
Row {
    id: dots
    property color color: Theme.text
    property real phase: 0
    readonly property bool moving: visible && Theme.windowVisible && !Theme.reduceMotion && !Theme.performanceMode
    spacing: Theme.space.xs
    Accessible.ignored: true
    Repeater {
        model: 3
        delegate: Rectangle {
            required property int index
            width: Theme.space.sm - Theme.space.xxs
            height: width
            radius: width / 2
            color: dots.color
            opacity: dots.moving ? 0.35 + 0.65 * Math.max(0, 1 - Math.abs(dots.phase * 4 - 0.5 - index) / 1.5) : 0.6
        }
    }
    NumberAnimation on phase {
        running: dots.moving
        from: 0; to: 1; duration: 900; loops: Animation.Infinite
    }
}
