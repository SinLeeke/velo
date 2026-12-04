import QtQuick
import QtQuick.Controls.impl
import ".."
import "../../theme"
import "../glass"

// shuffle · previous · play/pause disc · next · repeat (repeat_one when repeatMode == 2).
// Active toggles get the soft pill behind them (ref_06); hover shows a pillHover disc.
// G5a-3: Liquid Glass — shuffle + previous and next + repeat each share one glass (GlassGroup,
// beneath the row), the play disc is its own lens.
Item {
    id: root
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    property bool playing: false
    property bool shuffle: false
    property int repeatMode: 0
    property bool canControl: true

    signal playPauseClicked()
    signal previousClicked()
    signal nextClicked()
    signal shuffleClicked()
    signal repeatClicked()

    component TransportButton: IconButton {
        id: transportButton
        glassLensEnabled: false
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        NowPlayingToolTip { button: transportButton }
        anchors.verticalCenter: parent.verticalCenter
        enabled: root.canControl
        iconSize: Theme.icon.transport
        ink: Theme.cover.ink
        inkDisabled: Theme.cover.inkFaint
        hoverFill: Theme.cover.pillHover
        activeFill: Theme.cover.pill
        activeRadius: Theme.radius.md
    }

    readonly property bool animatable: visible && Window.window !== null && Window.window.visible
        && Window.window.visibility !== Window.Minimized && Theme.motion.scale > 0

    GlassGroup { objectName: "npGlassLeft"; members: [npShuffle, npPrev] }
    GlassGroup { objectName: "npGlassRight"; members: [npNext, npRepeat] }

    Row {
        id: row
        anchors.fill: parent
        spacing: Theme.space.xl

        TransportButton {
            id: npShuffle
            objectName: "npShuffleButton"
            text: qsTr("Aleatorio")
            iconSource: Qt.resolvedUrl("../../icons/shuffle.svg")
            active: root.shuffle
            ink: Theme.library.clearPaint
            activeInk: Theme.library.clearPaint
            inkDisabled: Theme.library.clearPaint
            Accessible.checkable: true      // a toggle: Accessible.checked follows `active`
            property bool morphReady: false
            Component.onCompleted: morphReady = true
            onActiveChanged: if (morphReady && root.animatable) npShuffleFlip.restart()
            onClicked: root.shuffleClicked()
            Item {
                anchors.fill: parent
                IconImage {
                    id: npShuffleGlyph
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("../../icons/shuffle.svg")
                    sourceSize: Qt.size(npShuffle.iconSize, npShuffle.iconSize)
                    color: !npShuffle.enabled ? Theme.cover.inkFaint : Theme.cover.ink
                    transform: Scale {
                        id: npShuffleScale
                        origin.x: npShuffleGlyph.width / 2
                        origin.y: npShuffleGlyph.height / 2
                    }
                    SequentialAnimation {
                        id: npShuffleFlip
                        NumberAnimation { target: npShuffleScale; property: "yScale"; from: 1; to: -0.45; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                        NumberAnimation { target: npShuffleScale; property: "yScale"; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Theme.space.xxs
                    width: Theme.v5.activeDotSize
                    height: width
                    radius: width / 2
                    color: Theme.cover.ink
                    opacity: npShuffle.active ? 1 : 0
                    scale: npShuffle.active ? 1 : Theme.feel.dotFrom
                    visible: opacity > 0
                    Behavior on opacity { enabled: root.animatable; OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    Behavior on scale { enabled: root.animatable; ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                }
            }
        }
        TransportButton {
            id: npPrev
            objectName: "npPrevButton"
            text: qsTr("Anterior")
            iconSource: Qt.resolvedUrl("../../icons/skip_previous.svg")
            transform: Translate {
                x: npPrev.pressed && root.animatable ? -Theme.v5.transportNudge : 0
                Behavior on x { enabled: root.animatable; NumberAnimation { duration: Math.max(1, npPrev.pressed ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            }
            onClicked: root.previousClicked()
        }
        PlayDisc {
            anchors.verticalCenter: parent.verticalCenter
            enabled: root.canControl
            playing: root.playing
            onClicked: root.playPauseClicked()
        }
        TransportButton {
            id: npNext
            objectName: "npNextButton"
            text: qsTr("Siguiente")
            iconSource: Qt.resolvedUrl("../../icons/skip_next.svg")
            transform: Translate {
                x: npNext.pressed && root.animatable ? Theme.v5.transportNudge : 0
                Behavior on x { enabled: root.animatable; NumberAnimation { duration: Math.max(1, npNext.pressed ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            }
            onClicked: root.nextClicked()
        }
        TransportButton {
            id: npRepeat
            objectName: "npRepeatButton"
            text: root.repeatMode === 0 ? qsTr("Repetir")
                : root.repeatMode === 1 ? qsTr("Repetir canción") : qsTr("Desactivar repetición")
            iconSource: root.repeatMode === 2 ? Qt.resolvedUrl("../../icons/repeat_one.svg") : Qt.resolvedUrl("../../icons/repeat.svg")
            active: root.repeatMode > 0
            ink: Theme.library.clearPaint
            activeInk: Theme.library.clearPaint
            inkDisabled: Theme.library.clearPaint
            Accessible.checkable: true
            Accessible.description: root.repeatMode === 0 ? qsTr("Repetición desactivada")
                                  : root.repeatMode === 1 ? qsTr("Repitiendo la lista") : qsTr("Repitiendo la canción")
            property int lastMode: root.repeatMode
            onRepeatModeMarkerChanged: {
                if (repeatModeMarker !== lastMode && root.animatable) {
                    if (repeatModeMarker === 1) npRepeatSpin.restart()
                    else if (repeatModeMarker === 2) pop()
                }
                lastMode = repeatModeMarker
            }
            readonly property int repeatModeMarker: root.repeatMode
            onClicked: root.repeatClicked()
            Item {
                anchors.fill: parent
                transform: Rotation {
                    id: npRepeatRot
                    origin.x: npRepeat.width / 2
                    origin.y: npRepeat.height / 2
                }
                NumberAnimation {
                    id: npRepeatSpin
                    target: npRepeatRot
                    property: "angle"
                    from: -Theme.v5.morphSpinDeg
                    to: 0
                    duration: Math.max(1, Theme.motion.base)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.motion.easeOut
                }
                IconImage {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("../../icons/repeat.svg")
                    sourceSize: Qt.size(npRepeat.iconSize, npRepeat.iconSize)
                    color: !npRepeat.enabled ? Theme.cover.inkFaint : Theme.cover.ink
                    readonly property bool shown: root.repeatMode !== 2
                    opacity: shown ? 1 : 0
                    scale: shown ? 1 : Theme.v5.morphFromScale
                    visible: opacity > 0
                    Behavior on opacity { enabled: root.animatable; OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    Behavior on scale { enabled: root.animatable; ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                }
                IconImage {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("../../icons/repeat_one.svg")
                    sourceSize: Qt.size(npRepeat.iconSize, npRepeat.iconSize)
                    color: !npRepeat.enabled ? Theme.cover.inkFaint : Theme.cover.ink
                    readonly property bool shown: root.repeatMode === 2
                    opacity: shown ? 1 : 0
                    scale: shown ? 1 : Theme.v5.morphFromScale
                    visible: opacity > 0
                    Behavior on opacity { enabled: root.animatable; OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    Behavior on scale { enabled: root.animatable; ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Theme.space.xxs
                    width: Theme.v5.activeDotSize
                    height: width
                    radius: width / 2
                    color: Theme.cover.ink
                    opacity: npRepeat.active ? 1 : 0
                    scale: npRepeat.active ? 1 : Theme.feel.dotFrom
                    visible: opacity > 0
                    Behavior on opacity { enabled: root.animatable; OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    Behavior on scale { enabled: root.animatable; ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                }
            }
        }
    }
}
