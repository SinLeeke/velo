import QtQuick
import "../../theme"
import "../glass"

// Segmented choice (ref_02: "Normal | Circular"). One tab stop; Left/Right (mirrored in RTL),
// Home and End change the choice.
// model: [{ value: "bars", label: qsTr("Barras") }, ...]; `current` is the selected value.
// Emits activated(value); the owner writes it to its setting (the control does not own state).
// Accessibility: the control is a group named `name`; each segment is a radio button with its
// checked state and a press action, so screen readers list and pick the options.
FocusScope {
    id: root

    property var model: []
    property string current: ""
    property string name: ""            // accessible name (qsTr)
    signal activated(string value)

    readonly property int currentIndex: {
        for (let i = 0; i < model.length; ++i)
            if (model[i].value === current)
                return i
        return -1
    }
    readonly property string currentLabel: currentIndex >= 0 ? model[currentIndex].label : ""
    readonly property Item selectedItem: track.selectedSeg   // where a theme change is born (ThemeReveal)
    property bool mouseFocus: false

    implicitWidth: track.implicitWidth
    implicitHeight: Theme.size.iconButton
    activeFocusOnTab: true

    Accessible.name: name
    Accessible.role: Accessible.Grouping
    Accessible.description: currentLabel

    function pick(i) {
        if (i >= 0 && i < model.length && model[i].value !== current) {
            track.armed = true
            activated(model[i].value)
        }
    }
    // Left/Right follow the reading direction (Row mirrors under LayoutMirroring).
    readonly property int forward: LayoutMirroring.enabled ? -1 : 1

    Keys.onLeftPressed: pick(Math.max(0, Math.min(model.length - 1, currentIndex - forward)))
    Keys.onRightPressed: pick(Math.max(0, Math.min(model.length - 1, currentIndex + forward)))
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) { pick(0); event.accepted = true }
        else if (event.key === Qt.Key_End) { pick(model.length - 1); event.accepted = true }
    }
    onActiveFocusChanged: if (!activeFocus) mouseFocus = false

    component TravelLens: GlassLens {
        objectName: "travelLens"
        readonly property bool travelling: Math.abs(x - targetX) > Theme.g5.epsilon
                                        || Math.abs(width - targetWidth) > Theme.g5.epsilon
                                        || Math.abs(y - targetY) > Theme.g5.epsilon
        property real targetX: x
        property real targetY: y
        property real targetWidth: width
        hot: travelling
        visible: Theme.g5.lens && travelling
        refraction: Theme.g5.slideRefraction
        magnify: Theme.g5.slideMagnify
    }

    // A groove with one raised piece in it: the choice in force, in the two blending colours.
    Item {
        id: track
        anchors.fill: parent
        implicitWidth: row.implicitWidth + 2 * Theme.space.xs
        readonly property real radius: height / 2
        ButtonBody {
            anchors.fill: parent
            kind: "well"
            fillA: Theme.relief.groove
            fillB: fillA
            rim: Theme.controlBorder
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: root.activeFocus && !root.mouseFocus
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }

        // One selected pill under the labels, with a lens only while travelling.
        property bool armed: false
        readonly property Item selectedSeg: root.currentIndex >= 0 && root.currentIndex < repeater.count ? repeater.itemAt(root.currentIndex) : null
        Rectangle {
            id: pill
            visible: track.selectedSeg !== null
            readonly property real targetX: row.x + (track.selectedSeg ? track.selectedSeg.x : 0)
            readonly property real targetWidth: track.selectedSeg ? track.selectedSeg.width : 0
            property real glassX: targetX
            x: Theme.g5.glass && Theme.g5.lens ? glassX : targetX
            y: row.y
            width: targetWidth
            height: row.height
            radius: height / 2
            color: Theme.library.clearPaint
            ButtonBody { anchors.fill: parent; kind: "chosen" }
            Behavior on glassX {
                enabled: track.armed && Theme.g5.lens
                SpringAnimation {
                    spring: Theme.g5.slide.spring
                    damping: Theme.g5.slide.damping
                    epsilon: Theme.g5.epsilon
                }
            }
            Behavior on x {
                enabled: track.armed && !Theme.g5.glass
                XAnimator { duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
            }
            Behavior on width {
                enabled: track.armed && Theme.g5.lens
                SpringAnimation {
                    spring: Theme.g5.slide.spring
                    damping: Theme.g5.slide.damping
                    epsilon: Theme.g5.epsilon
                }
            }
            TravelLens {
                width: pill.width
                x: 0
                height: pill.height
                radius: pill.radius
                targetX: pill.targetX - pill.x
                targetWidth: pill.targetWidth
            }
        }

        Row {
            id: row
            anchors.fill: parent
            anchors.margins: Theme.space.xs
            spacing: 0

            Repeater {
                id: repeater
                model: root.model
                delegate: Rectangle {
                    id: seg
                    required property var modelData
                    required property int index
                    readonly property bool selected: modelData.value === root.current

                    width: label.implicitWidth + 2 * Theme.space.lg
                    height: row.height
                    radius: height / 2
                    // The selected fill is the sliding pill above; segments only show hover.
                    color: !selected && mouse.containsMouse ? Theme.hairline : Theme.library.clearPaint

                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.label
                    Accessible.checkable: true
                    Accessible.checked: selected
                    Accessible.onPressAction: root.pick(index)

                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: seg.modelData.label
                        font.family: Theme.family
                        font.pixelSize: Theme.type.body
                        font.weight: seg.selected ? Theme.type.semibold : Theme.type.medium
                        color: seg.selected ? Theme.blendInk : Theme.textSecondary
                        Accessible.ignored: true
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: { root.mouseFocus = true; root.forceActiveFocus() }
                        onClicked: root.pick(seg.index)
                    }
                }
            }
        }
    }
}
