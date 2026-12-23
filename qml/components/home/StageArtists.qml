import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../library"

// Your artists, as drops of one liquid (shaders/drops.frag): round faces joined by glass necks. The
// one under the pointer swells and gives its name; a click goes to the artist.
Item {
    id: drops
    property var people: []                        // [{ objectId, name, imageUrl }]
    property real unit: 1
    property bool effectsAllowed: true
    property int hot: -1
    signal opened(string artistId)
    signal focused()
    readonly property int count: Math.min(people.length, Theme.stage.drops.length)
    readonly property string named: count > 0 ? people[Math.max(0, Math.min(count - 1, hot))].name : ""
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Tus artistas")

    readonly property real field: height - caption.height - Theme.px(6)
    // In a box of 1.5 x 1: x, y and radius of each drop (Theme.stage.drops).
    readonly property real side: Math.min(field, width / 1.5)
    function spot(i) {
        if (i >= count) return Qt.vector4d(0, 0, 0, 0)
        const d = Theme.stage.drops[i], swell = i === hot ? 1.10 : 1
        return Qt.vector4d(width - 1.5 * side + d[0] * side, (field - side) / 2 + d[1] * side, d[2] * side * swell, 1)
    }
    ShaderEffect {
        id: liquid
        readonly property real rim: Theme.px(6)
        anchors.fill: parent
        anchors.margins: -Theme.px(20)
        visible: drops.count > 0
        property size itemSize: Qt.size(width, height)
        property real join: drops.side * 0.20
        property real dark: Theme.dark ? 1 : 0
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        function grown(v) { return v.w < 0.5 ? v : Qt.vector4d(v.x + Theme.px(20), v.y + Theme.px(20), v.z + rim, 1) }
        component Swell: Behavior { enabled: drops.effectsAllowed; PropertyAnimation { duration: Theme.motion.base; easing.type: Easing.OutBack } }
        property vector4d d0: grown(drops.spot(0))
        property vector4d d1: grown(drops.spot(1))
        property vector4d d2: grown(drops.spot(2))
        property vector4d d3: grown(drops.spot(3))
        property vector4d d4: grown(drops.spot(4))
        Swell on d0 {}
        Swell on d1 {}
        Swell on d2 {}
        Swell on d3 {}
        Swell on d4 {}
        fragmentShader: Qt.resolvedUrl("../glass/shaders/drops.frag.qsb")
    }
    Repeater {
        model: drops.count
        delegate: T.AbstractButton {
            id: face
            objectName: "stageArtist" + index
            required property int index
            readonly property var who: drops.people[index]
            readonly property vector4d at: drops.spot(index)
            readonly property real rest: Theme.stage.drops[index][2] * drops.side
            x: at.x - rest
            y: at.y - rest
            width: 2 * rest
            height: width
            scale: at.z / Math.max(1, rest) * (down ? Theme.feel.pressScale : 1)
            Behavior on scale { enabled: drops.effectsAllowed; NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutBack } }
            hoverEnabled: true
            focusPolicy: Qt.TabFocus
            text: who ? who.name : ""
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2").arg(text).arg(qsTr("Artista"))
            onHoveredChanged: if (hovered) drops.hot = index; else if (drops.hot === index) drops.hot = -1
            onActiveFocusChanged: { if (activeFocus) { drops.hot = index; drops.focused() } else if (drops.hot === index) drops.hot = -1 }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: drops.opened(who.objectId)
            contentItem: Item {
                LibraryArtwork {
                    anchors.fill: parent
                    portrait: true
                    source: face.who ? face.who.imageUrl : ""
                    fallback: Qt.resolvedUrl("../../icons/person.svg")
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Theme.px(3)
                    visible: face.visualFocus
                    radius: width / 2
                    color: Theme.library.clearPaint
                    border.width: Theme.stroke.focus
                    border.color: Theme.focusRing
                }
            }
        }
    }
    Column {
        id: caption
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: parent.width
        LibraryLabel {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: drops.hot < 0 ? qsTr("Tus artistas") : drops.named
            font.weight: Theme.type.bold
            font.pixelSize: Math.round(Theme.type.body * Math.min(1.35, Math.max(1, drops.unit)))
        }
    }
}
