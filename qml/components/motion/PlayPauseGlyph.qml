import QtQuick
import QtQuick.Shapes
import QtQuick.Controls.impl
import "../../theme"

// The play / pause glyph of every round play button. The triangle does not swap for the bars: it
// splits down the middle and its two halves become them (and back). At rest it is the plain icon;
// the drawn shape only exists for the `base` ms of the change. Reversible halfway.
// Any other icon (or Reducir movimiento, Modo rendimiento, a hidden button) just changes.
Item {
    id: glyph
    property url source
    property int size: Theme.icon.md
    property color color: Theme.text
    readonly property bool morphing: change.running
    property string kind: ""          // what is drawn: "play", "pause" or "" (any other icon)
    property real t: 0                // 0 triangle, 1 bars
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    Component.onCompleted: show(false)
    onSourceChanged: show(true)
    function show(animate) {
        const name = source.toString()
        const next = name.endsWith("/pause_fill.svg") ? "pause" : name.endsWith("/play_arrow_fill.svg") ? "play" : ""
        const target = next === "pause" ? 1 : 0
        const morph = animate && kind !== "" && next !== "" && kind !== next
            && visible && Theme.motion.base > 0 && Theme.windowVisible
        kind = next
        change.stop()
        if (morph) {
            change.to = target
            change.start()
        } else t = target
    }
    NumberAnimation {
        id: change
        target: glyph
        property: "t"
        duration: Theme.motion.base
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeInOut
    }

    IconImage {
        anchors.centerIn: parent
        visible: !change.running
        source: glyph.source
        sourceSize: Qt.size(glyph.size, glyph.size)
        color: glyph.color
    }
    Loader {
        anchors.fill: parent
        active: change.running
        sourceComponent: Shape {
            id: drawing
            preferredRendererType: Shape.CurveRenderer
            // The icons' own points on their 960 grid, triangle -> bars. A round stroke gives both
            // their soft corners: radius 40 in the triangle, 80 (half a bar) at the end.
            function at(triangle, bars) { return (triangle + (bars - triangle) * glyph.t) * width / 960 }
            component Half: ShapePath {
                fillColor: glyph.color
                strokeColor: glyph.color
                strokeWidth: drawing.at(80, 160)
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap
            }
            Half {
                startX: drawing.at(360, 319); startY: drawing.at(273, 280)
                PathLine { x: drawing.at(524, 321); y: drawing.at(377, 280) }
                PathLine { x: drawing.at(524, 321); y: drawing.at(583, 680) }
                PathLine { x: drawing.at(360, 319); y: drawing.at(687, 680) }
                PathLine { x: drawing.at(360, 319); y: drawing.at(273, 280) }
            }
            Half {
                startX: drawing.at(520, 639); startY: drawing.at(375, 280)
                PathLine { x: drawing.at(684, 641); y: drawing.at(479, 280) }
                PathLine { x: drawing.at(684, 641); y: drawing.at(481, 680) }
                PathLine { x: drawing.at(520, 639); y: drawing.at(585, 680) }
                PathLine { x: drawing.at(520, 639); y: drawing.at(375, 280) }
            }
        }
    }
}
