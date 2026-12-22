import QtQuick
import "../../theme"

// The body of every button: one piece with volume, in two finishes (shaders/relief.frag). With
// Glass a clear lens over the song's light; without it a satin piece with the same relief. Both are
// lit from above, gather the light of the song (Theme.light) under the pointer and sink when held.
//
//   kind   "primary"    the colour that stands out; one per view: what you press first
//          "secondary"  glass / satin: the rest of the actions
//          "chosen"     the two blending colours: the option in force
//          "ghost"      nothing until pointed at (icons in rows, tools inside a capsule)
//          "well"       sunk, lit from inside: what is on, inside a capsule
//          "field"      the same sunk piece, unlit: where something is typed
//          "tile"       a card that can be opened: flat and quiet until pointed at
//   lens   the control's GlassLens, if it has one: the body swells with it.
//
// Cost: one quad without a texture, still at rest; it redraws while the pointer moves over it or
// its press settles. In Modo rendimiento and in high contrast it is a plain Rectangle with a border.
Item {
    id: body
    property string kind: "secondary"
    property bool hot: false
    property bool down: false
    property bool dimmed: false
    property real radius: height / 2
    property Item lens: null
    property Item pointerArea: body                  // where the pointer is followed (GlassGroup: its row)
    property color fillA: Theme.relief.fill(kind, 0)
    property color fillB: Theme.relief.fill(kind, 1)
    property color shade: Theme.relief.shade(kind)
    // The standout piece keeps its own light: another hue inside it would only dirty it.
    property color lightA: kind === "primary" ? Theme.light.pop : Theme.light.a
    property color lightB: kind === "primary" ? Theme.light.pop : Theme.light.b
    property color rim: Theme.relief.rim(kind)       // the plain version's border
    property real depth: kind === "tile" ? 0.55 : 1
    readonly property bool drawn: Theme.relief.drawn
    // A wave of light crosses the piece once: something was just turned on.
    function burst() { if (drawn && visible && Theme.motion.scale > 0) wave.restart() }

    enabled: false

    property real _hot: hot || down ? 1 : 0
    property real _press: down ? 1 : 0
    property real _burst: 0
    Behavior on _hot { enabled: Theme.motion.scale > 0; NumberAnimation { duration: body.hot || body.down ? Theme.relief.lightIn : Theme.relief.lightOut; easing.type: Easing.OutCubic } }
    Behavior on _press { enabled: Theme.motion.scale > 0; NumberAnimation { duration: body.down ? Theme.relief.sinkIn : Theme.relief.sinkOut; easing.type: Easing.OutCubic } }
    NumberAnimation { id: wave; target: body; property: "_burst"; from: 0; to: 1; duration: Theme.relief.wave; onStopped: body._burst = 0 }

    readonly property bool ghost: kind === "ghost"
    readonly property point _at: {
        if (!follow.hovered)
            return _last
        const p = follow.point.position
        return pointerArea === body ? p : pointerArea.mapToItem(body, p.x, p.y)
    }
    property point _last: Qt.point(width / 2, height * 0.3)
    HoverHandler {
        id: follow
        parent: body.pointerArea
        enabled: body.drawn && body.visible
        onHoveredChanged: if (!hovered) body._last = body._at
        onPointChanged: if (hovered) body._last = body.pointerArea === body ? point.position : body.pointerArea.mapToItem(body, point.position.x, point.position.y)
    }

    Loader {
        anchors.fill: parent
        active: body.drawn && body.width > 0 && body.height > 0 && (!body.ghost || body._hot > 0.001)
        sourceComponent: Item {
            ShaderEffect {
                objectName: "buttonRelief"
                readonly property int pad: Theme.relief.pad
                readonly property real grow: body.lens && body.lens.swell ? Math.min(body.height * Theme.g5.grow, Theme.g5.maxGrow) : 0
                x: -pad; y: -pad
                width: body.width + 2 * pad
                height: body.height + 2 * pad
                opacity: body.ghost ? Math.min(1, body._hot) : 1
                property size itemSize: Qt.size(width, height)
                property size halfSize: Qt.size(body.width / 2 + grow * (body.lens ? body.lens._x : 0), body.height / 2 + grow * (body.lens ? body.lens._y : 0))
                property color fillA: body.fillA
                property color fillB: body.fillB
                property color lightA: body.lightA
                property color lightB: body.lightB
                property color shade: body.shade
                property point pointer: Qt.point(body._last.x + pad, body._last.y + pad)
                property size drop: Qt.size(Theme.relief.dropY, Theme.relief.dropBlur)
                property real radius: body.radius * halfSize.height / Math.max(1, body.height / 2)
                property real glass: Theme.g3.glass ? 1 : 0
                property real dark: Theme.dark ? 1 : 0
                property real hot: Math.min(1, body._hot)
                property real press: Math.min(1, body._press)
                property real well: body.kind === "well" || body.kind === "field" ? 1 : 0
                property real burst: body._burst
                property real depth: body.depth * (body.dimmed ? 0.4 : 1)
                property real glow: Theme.relief.glow(body.kind)
                fragmentShader: Qt.resolvedUrl("shaders/relief.frag.qsb")
            }
        }
    }
    Rectangle {
        visible: !body.drawn
        anchors.fill: parent
        radius: body.radius
        opacity: body.ghost ? body._hot : 1
        color: body.fillA
        border.width: body.ghost ? 0 : Theme.stroke.hairline
        border.color: body.rim
        gradient: body.fillA === body.fillB ? null : wash
        Gradient {
            id: wash
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: body.fillA }
            GradientStop { position: 1; color: body.fillB }
        }
        Rectangle {   // the plain version still answers to the pointer
            anchors.fill: parent
            radius: parent.radius
            visible: !body.ghost && body._hot > 0
            opacity: body._hot
            color: Theme.relief.plainHover
        }
    }
}
