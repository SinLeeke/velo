import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import "../../../theme"
import "barmodes.js" as BarModes

// The bar's reactives to choose from: one small pane of the bar per mode, with its name and a still
// of the mode itself, in the colours of the moment. Under the pointer or with the keyboard on it,
// a sample plays (its own music; the song is not touched). As many columns as fit, never cut.
Grid {
    id: picker
    objectName: "barModePicker"
    property string current: "off"
    property string name: ""
    signal activated(string value)
    readonly property string chosen: BarModes.known(current)

    columns: Math.max(1, Math.min(3, Math.floor((width + spacing) / (Theme.barViz.tileMin + spacing))))
    readonly property real tileWidth: Math.min(Theme.barViz.tileMax, Math.floor((width - (columns - 1) * spacing) / columns))
    spacing: Theme.space.sm
    Accessible.role: Accessible.List
    Accessible.name: name

    Repeater {
        id: repeater
        model: BarModes.modes
        delegate: T.AbstractButton {
            id: tile
            required property string modelData
            required property int index
            readonly property bool selected: picker.chosen === modelData
            objectName: "barMode" + BarModes.tag(modelData)
            implicitWidth: picker.tileWidth
            implicitHeight: Theme.barViz.tileHeight
            hoverEnabled: true
            focusPolicy: Qt.StrongFocus
            text: BarModes.label(modelData)
            Accessible.role: Accessible.RadioButton
            Accessible.name: text
            Accessible.checkable: true
            Accessible.checked: selected
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onLeftPressed: step(-1)
            Keys.onRightPressed: step(1)
            Keys.onUpPressed: step(-picker.columns)
            Keys.onDownPressed: step(picker.columns)
            function step(by) {
                const next = repeater.itemAt(Math.max(0, Math.min(repeater.count - 1, index + by)))
                if (next) next.forceActiveFocus(Qt.TabFocusReason)
            }
            onClicked: if (!selected) picker.activated(modelData)

            scale: pressed && Theme.motion.scale > 0 ? Theme.feel.pressScale : 1
            Behavior on scale {
                enabled: Theme.button.springs
                SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
            }

            background: Rectangle {
                radius: Theme.radius.md
                color: Theme.dark ? Theme.bg : Theme.surface1
                BarReactive {
                    anchors.fill: parent
                    mode: tile.modelData
                    sample: true
                    sampleMoves: tile.hovered || tile.visualFocus
                    detail: Theme.barViz.tileDetail
                    radius: parent.radius
                    railX: Theme.space.md
                    railY: rail.y + rail.height / 2
                    progress: 0.6
                    inkLeft: label.x + label.implicitWidth + Theme.space.xs
                }
                Rectangle {
                    id: rail
                    x: Theme.space.md
                    y: parent.height - Theme.space.lg - height / 2
                    width: parent.width - 2 * x
                    height: Theme.stroke.focus
                    radius: height / 2
                    color: Theme.library.controlTrack
                    Rectangle { width: parent.width * 0.6; height: parent.height; radius: height / 2; color: Theme.accentFill }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.library.clearPaint
                    border.width: tile.selected ? Theme.stroke.focus : Theme.stroke.hairline
                    border.color: tile.selected ? Theme.accent : tile.hovered ? Theme.textSecondary : Theme.controlBorder
                }
                // Keyboard focus: an outer ring with a gap, so it never merges with the selection.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2 * Theme.stroke.focus
                    radius: parent.radius + 2 * Theme.stroke.focus
                    visible: tile.visualFocus
                    color: Theme.library.clearPaint
                    border.width: Theme.stroke.focus
                    border.color: Theme.focusRing
                }
            }
            contentItem: Item {
                Text {
                    id: label
                    x: Theme.space.md
                    y: Theme.space.sm
                    text: tile.text
                    font.family: Theme.family
                    font.pixelSize: Theme.type.caption
                    font.weight: tile.selected ? Theme.type.semibold : Theme.type.medium
                    color: Theme.text
                    Accessible.ignored: true
                }
                IconImage {
                    visible: tile.selected
                    x: parent.width - width - Theme.space.sm
                    y: Theme.space.sm
                    width: Theme.icon.sm
                    height: width
                    sourceSize: Qt.size(width, width)
                    source: Qt.resolvedUrl("../../../icons/check.svg")
                    color: Theme.accent
                }
            }
        }
    }
}
