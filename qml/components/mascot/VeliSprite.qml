import QtQuick
import "../../theme"
import "sheets.js" as Sheets

// One frame of Veli: a cell of the strip `name`, with its mouth and the song's third colour painted
// in by the shader. Repaints only when one of these properties changes.
Item {
    id: sprite
    property string name: "idle"
    property int frame: 0
    property bool facingLeft: false
    // The mouth to show instead of the frame's own at rest ("said.a", "hurt.o"…; "" = at rest).
    property string lips: ""
    property color pop: Theme.trio.pop

    readonly property var sheet: Sheets.states[name]
    readonly property int shape: {
        const own = sheet.at[frame * 3 + 2]
        if (own === undefined) return -1          // between two strips
        return own < 0 || lips === "" ? own : Sheets.mouths.names.indexOf(lips)
    }

    Image {
        id: strip
        visible: false
        smooth: false
        mipmap: false
        source: Qt.resolvedUrl("../../icons/mascot/" + sprite.name + ".png")
    }
    Image {
        id: mouths
        visible: false
        smooth: false
        mipmap: false
        source: Qt.resolvedUrl("../../icons/mascot/mouths.png")
    }
    ShaderEffect {
        anchors.fill: parent
        readonly property var strip: strip
        readonly property var mouths: mouths
        readonly property real cell: Sheets.cell
        readonly property real frames: sprite.sheet.frames
        readonly property real frame: sprite.frame
        readonly property real mirror: sprite.facingLeft ? 1 : 0
        readonly property vector4d mouth: sprite.shape < 0 ? Qt.vector4d(-1, -1, 0, 0)
            : Qt.vector4d(sprite.sheet.at[sprite.frame * 3], sprite.sheet.at[sprite.frame * 3 + 1],
                          sprite.shape % Sheets.mouths.cols, Math.floor(sprite.shape / Sheets.mouths.cols))
        readonly property vector4d lips: Qt.vector4d(Sheets.mouths.w, Sheets.mouths.h, Sheets.mouths.cols, Sheets.mouths.rows)
        readonly property color pop: sprite.pop
        readonly property color popDeep: Qt.darker(sprite.pop, 1.5)
        readonly property color popLight: Qt.tint(sprite.pop, "#99FFFFFF")
        fragmentShader: Qt.resolvedUrl("shaders/veli.frag.qsb")
    }
}
