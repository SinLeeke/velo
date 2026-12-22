import QtQuick
import "../../theme"

// G5a-3: one Liquid Glass body behind a group of icon buttons (docs: ButtonGroup). Pointing at
// any member swells the whole body; pressing one lights it. One lens per group: the members keep
// their own hover discs, never a lens of their own (no lens inside a lens). Declare it BEFORE the
// buttons' container, as its sibling or in any ancestor (not inside a Row/Column: they would lay
// it out); it covers the visible members' rects plus `pad`:
//   GlassGroup { members: [shuffleBtn, prevBtn] }
// Without Glass it is the same capsule in satin (glass/ButtonBody). The light follows the pointer
// across the whole capsule; a member that is on sits in its own well (IconButton `active`).
Item {
    id: group
    objectName: "glassGroup"
    property var members: []                 // buttons with `hovered` / `down`
    property real pad: Theme.g5.groupPad
    readonly property alias lens: lens
    readonly property var shown: members.filter(m => m && m.visible)
    readonly property bool hot: shown.some(m => m.enabled && m.hovered)
    readonly property bool down: shown.some(m => m.down)
    // The members' union in our parent's coordinates (their own press scale left out). The
    // stamp makes the binding follow layout moves two levels up (Row inside a Column).
    readonly property rect area: {
        const host = group.parent
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (const m of shown) {
            const p = m.parent
            void (m.x + m.y + m.width + m.height + p.x + p.y + p.width
                  + (p.parent ? p.parent.x + p.parent.y + p.parent.width : 0))
            const o = p.mapToItem(host, m.x, m.y)
            x0 = Math.min(x0, o.x); y0 = Math.min(y0, o.y)
            x1 = Math.max(x1, o.x + m.width); y1 = Math.max(y1, o.y + m.height)
        }
        void (host ? host.width + host.height : 0)
        return isFinite(x0) ? Qt.rect(x0, y0, x1 - x0, y1 - y0) : Qt.rect(0, 0, 0, 0)
    }
    visible: shown.length > 0
    x: area.x - pad
    y: area.y - pad
    width: area.width + 2 * pad
    height: area.height + 2 * pad
    ButtonBody {
        anchors.fill: parent
        hot: group.hot
        down: false                          // one member sinks, not the whole capsule
        pointerArea: group.parent
        lens: lens
    }
    GlassLens {
        id: lens
        z: -1                          // the bent light lies under the piece
        anchors.fill: parent
        radius: height / 2
        rest: true
        rimLight: 0
        hot: group.hot
        down: group.down
    }
}
