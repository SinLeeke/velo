import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import "../glass"
import "../library"
import "../motion"

// L2: the DJ panel. Opened from the secondary affordance of DjCard («Pedir» on the art) and of
// DjButton (the chevron next to it). It holds:
//  - the request field («Pídele algo al DJ»; Enter -> Backend.Actions.djRequest(text)),
//  - one short state line from Actions.djRequestState / djRequestLabel,
//  - the moods (DjMoods -> Backend.Actions.startDjMood(key)),
//  - the voice chips (Settings.djVoice / djVoiceIds / djVoiceNames).
// Motion: it grows out of the button that opened it (transformOrigin on that side), scale
// Theme.djPanel.fromScale -> 1 + opacity over `enter`, ease-out, on render-thread Animators; it
// leaves shorter, ease-in. Reducir movimiento keeps only the fade; Modo rendimiento and a hidden or
// background window make both instant (Theme.motion.scale / djPanel.fade). The only loop is the
// «Buscando» dots: it runs while a request is searched with the panel open and motion on, and
// stops (dots back at rest) as soon as the state changes.
// Focus: the field takes it on open; Tab walks field -> moods (one stop, arrows inside) -> voices and wraps; Esc closes and gives the
// focus back to the button that opened the panel.
T.Popup {
    id: panel
    objectName: "djPanel"

    // The button that opened it: the panel hangs from it and grows out of it.
    property Item opener: null
    property bool above: false
    property bool alignRight: false

    readonly property string requestState: Backend.Actions.djRequestState
    readonly property string requestLabel: Backend.Actions.djRequestLabel
    readonly property bool searching: requestState === "buscando"
    readonly property string statusText: {
        switch (requestState) {
        case "buscando": return qsTr("Buscando…")
        case "sonando": return requestLabel !== "" ? qsTr("Sonando: %1").arg(requestLabel) : qsTr("Listo, ya suena.")
        case "sin_resultados": return qsTr("No encontré eso. Prueba con otro nombre.")
        case "error": return qsTr("No pude pedirlo. Prueba de nuevo.")
        default: return qsTr("Un artista, una canción, un género… o elige un ánimo.")
        }
    }
    readonly property var voiceIds: Backend.Settings.djVoiceIds || []
    readonly property var voiceNames: Backend.Settings.djVoiceNames || []
    readonly property string voiceName: {
        const i = voiceIds.indexOf(Backend.Settings.djVoice)
        if (Backend.Settings.djVoice === "auto") return qsTr("Voz automática")
        return i >= 0 && i < voiceNames.length ? voiceNames[i] : ""
    }
    // Entrance timing: scale only with full motion; Reducir movimiento keeps the fade alone.
    readonly property int enterScaleMs: Theme.djPanel.enter
    readonly property int enterFadeMs: Theme.djPanel.enter > 0 ? Theme.djPanel.enter : Theme.djPanel.fade
    readonly property bool dotsRunning: dots.running
    property alias field: field

    function openFrom(item, isAbove) {
        opener = item
        const overlay = item.T.Overlay.overlay
        const pos = item.mapToItem(overlay, 0, 0)
        const below = overlay.height - pos.y - item.height
        const fits = height + margins + Theme.djPanel.gap
        above = isAbove ? pos.y >= fits || pos.y > below : below < fits && pos.y > below
        alignRight = isAbove || pos.x + width + margins > overlay.width
        open()
    }
    function toggleFrom(item, isAbove) {
        if (visible) close()
        else openFrom(item, isAbove)
    }
    function send() {
        const text = field.text.trim()
        if (text === "") return
        Backend.Actions.djRequest(text)
        field.selectAll()
    }
    function focusVoice(i) {
        const n = voiceRepeater.count
        if (n === 0) return
        const chip = voiceRepeater.itemAt((i + n) % n)
        if (chip) chip.forceActiveFocus(Qt.TabFocusReason)
    }

    parent: opener
    width: opener && opener.Window.window
        ? Math.min(Theme.djPanel.width, opener.Window.window.width - 2 * margins) : Theme.djPanel.width
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset,
                             implicitContentHeight + topPadding + bottomPadding)
    x: alignRight && opener ? opener.width - width : 0
    y: above ? -height - Theme.djPanel.gap : (opener ? opener.height + Theme.djPanel.gap : 0)
    margins: Theme.djPanel.margin
    padding: Theme.djPanel.padding
    transformOrigin: above ? (alignRight ? T.Popup.BottomRight : T.Popup.BottomLeft)
                           : (alignRight ? T.Popup.TopRight : T.Popup.TopLeft)
    focus: true
    modal: false
    // Pressing its own button toggles it (no close-then-reopen); a press anywhere else closes it.
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent

    // Entrance on render-thread Animators once open (no `enter` Transition: it would hold `opened`
    // false and delay the focus hand-off), as components/motion/PopupEntrance.qml does.
    enter: null
    readonly property Item surface: contentItem ? contentItem.parent : null
    property ParallelAnimation entrance: ParallelAnimation {
        OpacityAnimator {
            target: panel.surface
            from: 0
            to: 1
            duration: Math.max(1, panel.enterFadeMs)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
        ScaleAnimator {
            target: panel.surface
            from: panel.enterScaleMs > 0 ? Theme.djPanel.fromScale : 1
            to: 1
            duration: Math.max(1, panel.enterScaleMs)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
    }
    // Exit: shorter, ease-in, from wherever the entrance got to. Fade only without motion.
    exit: PopupExitTransition {
        duration: Theme.djPanel.exit || Theme.djPanel.fade
        toScale: Theme.djPanel.exit > 0 ? Theme.djPanel.exitScale : 1
    }
    onAboutToShow: {
        if (surface) {
            surface.opacity = 1
            surface.scale = 1
        }
    }
    onOpened: {
        field.forceActiveFocus(Qt.PopupFocusReason)
        if (enterFadeMs > 0 && surface) entrance.restart()
    }
    // Both openers take click and keyboard focus; Popup restores it when dismissed.
    onAboutToHide: entrance.stop()

    background: GlassSurface {
        objectName: "djPanelSurface"
        material: "thick"
        radius: Theme.glass.enabled ? Theme.glass.radiusLg : Theme.radius.lg
        neutralColor: Theme.surface2
        neutralBorderWidth: Theme.stroke.hairline
        neutralBorderColor: Theme.hairline
        neutralShadow: true
        neutralShadowColor: Theme.library.popoverShadow
    }

    contentItem: Column {
        spacing: Theme.space.md
        Accessible.role: Accessible.Dialog
        Accessible.name: qsTr("Pedirle algo al DJ")

        // Header: the DJ glyph (its halo breathes while the DJ speaks, DjHalo gates) and the voice.
        Item {
            width: parent.width
            height: Math.max(Theme.djPanel.glyph * Theme.dj.pulseScale, headText.implicitHeight)
            DjHalo {
                anchors.centerIn: headGlyph
                width: Theme.djPanel.glyph * Theme.dj.pulseScale
                height: width
            }
            IconImage {
                id: headGlyph
                x: (Theme.djPanel.glyph * Theme.dj.pulseScale - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                source: Backend.Player.djActive ? Qt.resolvedUrl("../../icons/record_voice_over_fill.svg") : Qt.resolvedUrl("../../icons/record_voice_over.svg")
                sourceSize: Qt.size(Theme.djPanel.glyph, Theme.djPanel.glyph)
                color: Theme.accent
                Accessible.ignored: true
            }
            Column {
                id: headText
                anchors.left: parent.left
                anchors.leftMargin: Theme.djPanel.glyph * Theme.dj.pulseScale + Theme.space.sm
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                LibraryLabel {
                    width: parent.width
                    text: qsTr("DJ")
                    font.pixelSize: Theme.type.heading
                    font.weight: Theme.type.bold
                }
                LibraryLabel {
                    objectName: "djPanelVoice"
                    width: parent.width
                    visible: text !== ""
                    text: panel.voiceName
                    color: Theme.textSecondary
                    font.pixelSize: Theme.type.caption
                }
            }
        }

        LibraryField {
            id: field
            objectName: "djRequestField"
            width: parent.width
            placeholderText: qsTr("Pídele algo al DJ")
            accessibleName: qsTr("Pídele algo al DJ")
            Accessible.description: panel.statusText
            onAccepted: panel.send()
            Keys.onBacktabPressed: panel.focusVoice(-1)
        }

        // State line. The dots only exist while searching; their wave never runs at rest.
        Item {
            objectName: "djRequestStatus"
            width: parent.width
            height: status.implicitHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: panel.statusText
            Row {
                id: dotsRow
                anchors.verticalCenter: status.verticalCenter
                spacing: Theme.space.xxs
                visible: panel.searching
                Rectangle { id: d0; width: Theme.djPanel.dot; height: width; radius: width / 2; color: Theme.accent; opacity: Theme.djPanel.dotRest }
                Rectangle { id: d1; width: Theme.djPanel.dot; height: width; radius: width / 2; color: Theme.accent; opacity: Theme.djPanel.dotRest }
                Rectangle { id: d2; width: Theme.djPanel.dot; height: width; radius: width / 2; color: Theme.accent; opacity: Theme.djPanel.dotRest }
            }
            LibraryLabel {
                id: status
                objectName: "djRequestStatusText"
                x: dotsRow.visible ? dotsRow.width + Theme.space.sm : 0
                width: parent.width - x
                text: panel.statusText
                color: panel.requestState === "" ? Theme.textSecondary : Theme.text
                font.pixelSize: Theme.type.caption
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                Accessible.ignored: true
            }
            ParallelAnimation {
                id: dots
                running: panel.opened && panel.searching && Theme.windowFocused && Theme.djPanel.dotPulse > 0
                loops: Animation.Infinite
                SequentialAnimation {
                    OpacityAnimator { target: d0; from: Theme.djPanel.dotRest; to: 1; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    OpacityAnimator { target: d0; from: 1; to: Theme.djPanel.dotRest; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    PauseAnimation { duration: 2 * Theme.djPanel.dotStep }
                }
                SequentialAnimation {
                    PauseAnimation { duration: Theme.djPanel.dotStep }
                    OpacityAnimator { target: d1; from: Theme.djPanel.dotRest; to: 1; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    OpacityAnimator { target: d1; from: 1; to: Theme.djPanel.dotRest; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    PauseAnimation { duration: Theme.djPanel.dotStep }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 2 * Theme.djPanel.dotStep }
                    OpacityAnimator { target: d2; from: Theme.djPanel.dotRest; to: 1; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    OpacityAnimator { target: d2; from: 1; to: Theme.djPanel.dotRest; duration: Math.max(1, Theme.djPanel.dotPulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                }
                // A stopped wave leaves dots mid-pulse: put them back at rest.
                onRunningChanged: if (!running) Qt.callLater(panel.settleDots)
            }
        }

        DjMoods {
            objectName: "djMoods"
            width: parent.width
        }

        LibraryLabel {
            text: qsTr("Voz")
            color: Theme.textSecondary
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            Accessible.ignored: true
        }
        Flow {
            id: voices
            width: parent.width
            spacing: Theme.space.xs
            Accessible.role: Accessible.Grouping
            Accessible.name: qsTr("Voz del DJ")
            Repeater {
                id: voiceRepeater
                model: panel.voiceIds
                delegate: VoiceChip {
                    required property var modelData
                    required property int index
                    objectName: "djVoice_" + modelData
                    voiceId: modelData
                    text: index < panel.voiceNames.length ? panel.voiceNames[index] : modelData
                    Keys.onRightPressed: panel.focusVoice(index + 1)
                    Keys.onLeftPressed: panel.focusVoice(index - 1)
                    // Tab wraps inside the panel: after the last voice comes the field again.
                    Keys.onTabPressed: event => {
                        if (index === voiceRepeater.count - 1) field.forceActiveFocus(Qt.TabFocusReason)
                        else event.accepted = false
                    }
                }
            }
        }
    }

    function settleDots() {
        if (dots.running) return
        d0.opacity = Theme.djPanel.dotRest
        d1.opacity = Theme.djPanel.dotRest
        d2.opacity = Theme.djPanel.dotRest
    }

    // A voice as a radio chip (PillFrame, like every other choice): the chosen one is filled with
    // the two blending colours. Only the press settles (scale, instant in / fast out).
    component VoiceChip: T.AbstractButton {
        id: chip
        property string voiceId
        readonly property bool selected: Backend.Settings.djVoice === voiceId
        implicitHeight: Theme.djPanel.chipHeight
        implicitWidth: chipLabel.implicitWidth + 2 * Theme.djPanel.chipPadding
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        padding: 0
        Accessible.role: Accessible.RadioButton
        Accessible.name: text
        Accessible.checkable: true
        Accessible.checked: selected
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onClicked: {
            Backend.Settings.djVoice = voiceId
            if (voiceId !== "auto") Backend.Actions.previewDjVoice()   // hear who that is
        }
        scale: down && Theme.motion.scale > 0 ? Theme.feel.pressScale : 1
        Behavior on scale {
            ScaleAnimator { duration: Math.max(1, chip.down ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        background: PillFrame {
            selected: chip.selected
            hot: chip.hovered
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                visible: chip.visualFocus
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
        }
        contentItem: LibraryLabel {
            id: chipLabel
            text: chip.text
            color: chip.selected ? Theme.blendInk : Theme.text
            font.pixelSize: Theme.type.caption
            font.weight: chip.selected ? Theme.type.semibold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
