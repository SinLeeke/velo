import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../controls"
import "../glass"
import "../library"

// V6 «Efectos»: playback speed («slowed»: pitch and tempo drop together, like a vinyl) and
// reverb, with four presets and a reset. Contents only (no card fill): the host draws the
// surface (side panel card, Now Playing popup). Neutral library tokens, so it reads on
// surface1/2 and on Glass.
// Contract (Backend.Player, Rust): fxSpeed (0.7–1.25, 1 = normal), fxReverb (0–1), fxAvailable,
// setFxSpeed(v), setFxReverb(v), resetFx(). An older backend without the methods shows nothing
// (`supported` false; the host hides the card); fxAvailable false greys the controls out with
// the reason.
Column {
    id: root
    objectName: "fxCard"

    readonly property bool supported: typeof Backend.Player.setFxSpeed === "function"
        && typeof Backend.Player.setFxReverb === "function" && typeof Backend.Player.resetFx === "function"
    readonly property bool available: supported && Backend.Player.fxAvailable === true
    readonly property real speed: supported && isFinite(Backend.Player.fxSpeed) ? Number(Backend.Player.fxSpeed) : 1
    readonly property real reverb: supported && isFinite(Backend.Player.fxReverb) ? Number(Backend.Player.fxReverb) : 0
    readonly property bool isNormal: Math.abs(speed - 1) < Theme.v6.fxMatch && reverb < Theme.v6.fxMatch

    function presetLabel(key) {
        switch (key) {
        case "slowed": return qsTr("Slowed")
        case "slowedReverb": return qsTr("Slowed + reverb")
        case "nightcore": return qsTr("Nightcore")
        default: return qsTr("Normal")
        }
    }
    function isPreset(p) {
        return Math.abs(speed - p.speed) < Theme.v6.fxMatch && Math.abs(reverb - p.reverb) < Theme.v6.fxMatch
    }
    function applyPreset(p) {
        if (!available)
            return
        Backend.Player.setFxSpeed(p.speed)
        Backend.Player.setFxReverb(p.reverb)
    }
    // Spanish decimals: "0,85×", "35 %".
    function speedText(v) { return qsTr("%1×").arg(v.toFixed(2).replace(".", ",")) }
    function reverbText(v) { return qsTr("%1 %").arg(Math.round(v * 100)) }

    spacing: Theme.space.md
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Efectos")

    Item {
        width: parent.width
        height: Math.max(heading.implicitHeight, reset.implicitHeight)
        Text {
            id: heading
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Efectos")
            color: Theme.text
            font.family: Theme.family
            font.pixelSize: Theme.type.body
            font.weight: Theme.type.bold
            Accessible.role: Accessible.Heading
        }
        LibraryButton {
            id: reset
            objectName: "fxReset"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            size: "sm"
            text: qsTr("Restablecer")
            enabled: root.available && !root.isNormal
            onClicked: Backend.Player.resetFx()
        }
    }

    Flow {
        width: parent.width
        spacing: Theme.space.xs
        Repeater {
            model: Theme.v6.fxPresets
            delegate: LibraryChip {
                required property var modelData
                objectName: "fxPreset_" + modelData.key
                text: root.presetLabel(modelData.key)
                selected: root.isPreset(modelData)
                enabled: root.available
                onClicked: root.applyPreset(modelData)
            }
        }
    }

    component ValueRow: Item {
        property alias label: name.text
        property alias value: amount.text
        width: parent ? parent.width : 0
        height: name.implicitHeight
        Text {
            id: name
            color: Theme.textSecondary
            font.family: Theme.family
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
        }
        Text {
            id: amount
            anchors.right: parent.right
            color: Theme.text
            font.family: Theme.family
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            font.features: Theme.tabularFeatures
        }
    }

    component FxSlider: VSlider {
        id: slider
        GlassSheen {
            parent: slider.background
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Theme.stroke.progress
            rest: "glint"
            hot: slider.hovered
            down: slider.pressed
            hoverFrost: false
        }
        GlassSheen {
            parent: slider.handle
            anchors.fill: parent
            radius: width / 2
            rest: "glint"
            hot: slider.hovered
            down: slider.pressed
            hoverFrost: false
        }
    }

    Column {
        width: parent.width
        spacing: 0
        ValueRow { label: qsTr("Velocidad"); value: root.speedText(root.speed) }
        FxSlider {
            id: speedSlider
            objectName: "fxSpeedSlider"
            width: parent.width
            text: qsTr("Velocidad")
            Accessible.description: qsTr("Más lento baja también el tono, como un vinilo")
            from: Theme.v6.fxSpeedMin
            to: Theme.v6.fxSpeedMax
            stepSize: Theme.v6.fxSpeedStep
            enabled: root.available
            onMoved: Backend.Player.setFxSpeed(value)
            // The backend owns the value; while held the slider owns it (no echo jumps).
            Binding on value { value: root.speed; when: !speedSlider.pressed; restoreMode: Binding.RestoreNone }
        }
    }

    Column {
        width: parent.width
        spacing: 0
        ValueRow { label: qsTr("Reverb"); value: root.reverbText(root.reverb) }
        FxSlider {
            id: reverbSlider
            objectName: "fxReverbSlider"
            width: parent.width
            text: qsTr("Reverb")
            from: 0
            to: 1
            stepSize: Theme.v6.fxReverbStep
            enabled: root.available
            onMoved: Backend.Player.setFxReverb(value)
            Binding on value { value: root.reverb; when: !reverbSlider.pressed; restoreMode: Binding.RestoreNone }
        }
    }

    Text {
        objectName: "fxUnavailable"
        visible: root.supported && !root.available
        width: parent.width
        wrapMode: Text.Wrap
        text: Backend.Player.remote ? qsTr("Los efectos están disponibles al reproducir en este dispositivo.")
              : Backend.Player.djSpeaking ? qsTr("Los efectos vuelven cuando termine de hablar Livi.")
              : qsTr("Reproduce música con el motor de audio de Velo para usar efectos.")
        color: Theme.textSecondary
        font.family: Theme.family
        font.pixelSize: Theme.type.caption
    }
}
