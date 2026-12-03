import QtQuick
import "../../theme"
import "../motion"
import "../glass"

// Elapsed · track · −remaining. G5a-3 style: a straight capsule, a white pill thumb at the head
// (GlassThumb: with Glass it clears into a lens that bends the track while dragged) and, while
// playing, a band of light running along the played part (TrackSheen, render-thread animator;
// still in pause, Reducir movimiento and the background). Replaces the drifting wave.
// Click or drag to seek; Player.seek is called once, on release.
Item {
    id: root


    property int positionMs: 0
    property int durationMs: 0
    property bool playing: false
    signal seekRequested(int ms)

    readonly property bool onScreen: Window.window !== null && Window.visibility !== Window.Minimized
                                     && Window.visibility !== Window.Hidden
    // The light runs along the played part while playing (TrackSheen also needs Theme.g5.sheen).
    readonly property bool sheenMoving: playing && !dragging && onScreen && sheen.running

    property bool dragging: false
    property real dragFraction: 0
    readonly property real fraction: dragging ? dragFraction
                                   : durationMs > 0 ? Math.max(0, Math.min(1, positionMs / durationMs)) : 0
    readonly property int shownMs: Math.round(fraction * durationMs)

    implicitHeight: Theme.size.iconButton - Theme.space.sm
    // T4: where the track starts (and, mirrored, ends): the time column plus its gap. The volume
    // row under it lines its own track up with this one.
    readonly property real trackInset: track.x

    activeFocusOnTab: true
    // Focus taken with the mouse shows no ring (like Control.visualFocus); Tab shows it.
    property bool mouseFocus: false
    onActiveFocusChanged: if (!activeFocus) mouseFocus = false
    // QAccessibleValueInterface reads these properties from the slider item.
    readonly property int value: shownMs
    readonly property int minimumValue: 0
    readonly property int maximumValue: Math.max(0, durationMs)
    readonly property int stepSize: Theme.sliderInput.seekStepMs

    function requestSeek(ms) {
        if (enabled && durationMs > 0 && !dragging)
            seekRequested(Math.max(minimumValue, Math.min(maximumValue, Math.round(ms))))
    }
    Keys.onPressed: event => {
        if (!enabled || durationMs <= 0 || dragging || event.modifiers !== Qt.NoModifier)
            return
        switch (event.key) {
        case Qt.Key_Right: case Qt.Key_Up: requestSeek(value + stepSize); break
        case Qt.Key_Left: case Qt.Key_Down: requestSeek(value - stepSize); break
        case Qt.Key_PageUp: requestSeek(value + Theme.sliderInput.seekPageMs); break
        case Qt.Key_PageDown: requestSeek(value - Theme.sliderInput.seekPageMs); break
        case Qt.Key_Home: requestSeek(minimumValue); break
        case Qt.Key_End: requestSeek(maximumValue); break
        default: return
        }
        event.accepted = true
    }
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius.xs
        color: Theme.library.clearPaint
        border.width: Theme.stroke.focus
        border.color: Theme.cover.ink
        visible: root.activeFocus && !root.mouseFocus
        // Focus ring: instant on purpose (keyboard feedback must not lag).
    }

    function format(ms) {
        const s = Math.max(0, Math.floor(ms / 1000))
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = s % 60
        const ss = (sec < 10 ? "0" : "") + sec
        return h > 0 ? h + ":" + (m < 10 ? "0" : "") + m + ":" + ss : m + ":" + ss
    }

    TextMetrics {
        id: timeWidth
        font: elapsed.font
        text: root.durationMs >= 3600000 ? "−0:00:00" : "−00:00"
    }

    Text {
        id: elapsed
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: timeWidth.advanceWidth
        text: root.format(root.shownMs)
        color: Theme.coverInkSecondary
        font.family: Theme.family
        font.pixelSize: Theme.type.micro
        font.weight: Theme.type.medium
        font.features: Theme.tabularFeatures
        horizontalAlignment: Text.AlignLeft
    }

    Text {
        id: remaining
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: timeWidth.advanceWidth
        text: "−" + root.format(root.durationMs - root.shownMs)
        color: Theme.coverInkSecondary
        font: elapsed.font
        horizontalAlignment: Text.AlignRight
    }

    Item {
        id: track
        anchors.left: elapsed.right
        anchors.right: remaining.left
        anchors.leftMargin: Theme.space.md
        anchors.rightMargin: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        height: Theme.g5.thumbHeight

        readonly property real headX: Math.round(width * root.fraction)
        readonly property bool pointerActive: root.enabled && root.durationMs > 0 && (seekHover.hovered || root.dragging)
        readonly property real previewFraction: root.dragging ? root.dragFraction
            : Math.max(0, Math.min(1, seekHover.point.position.x / Math.max(1, width)))
        readonly property int previewMs: Math.round(previewFraction * root.durationMs)

        HoverHandler { id: seekHover }

        Rectangle {
            id: npPreview
            objectName: "npSeekPreview"
            readonly property bool shown: track.pointerActive
            visible: shown || opacity > 0
            opacity: shown ? 1 : 0
            z: 4
            width: npPreviewText.implicitWidth + 2 * Theme.v5.seekPreviewPadH
            height: npPreviewText.implicitHeight + 2 * Theme.v5.seekPreviewPadV
            x: Math.max(0, Math.min(track.width - width, track.previewFraction * track.width - width / 2))
            y: -height - Theme.space.xxs
            radius: Theme.radius.xs
            color: Theme.cover.pillHover
            Accessible.ignored: true
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, npPreview.shown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
            Text {
                id: npPreviewText
                anchors.centerIn: parent
                text: root.format(track.previewMs)
                color: Theme.cover.ink
                font.family: Theme.family
                font.pixelSize: Theme.type.micro
                font.weight: Theme.type.semibold
                font.features: Theme.tabularFeatures
                Accessible.ignored: true
            }
        }

        // Unplayed rest of the track.
        Rectangle {
            id: unplayedRest
            x: track.headX
            width: track.width - x
            height: Theme.g5.track
            radius: height / 2
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.cover.inkFaint
            transform: Scale {
                origin.y: unplayedRest.height / 2
                yScale: track.pointerActive ? 1.5 : 1
                Behavior on yScale { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            }
        }

        // A-N4: while the bar is locked (DJ Livi speaks, nothing to seek) the track dims.
        opacity: root.enabled ? 1 : Theme.library.disabledOpacity
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }

        // Played part: the ink a little dimmed, so the running light reads brighter over it.
        Item {
            id: played
            objectName: "seekPlayed"
            width: track.headX
            height: Theme.g5.track
            anchors.verticalCenter: parent.verticalCenter
            transform: Scale {
                origin.y: played.height / 2
                yScale: track.pointerActive ? Theme.v5.seekHoverScale : 1
                Behavior on yScale { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
            }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.cover.ink
                opacity: sheen.running ? Theme.g5.playedDim : 1
                Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast) } }
            }
            TrackSheen {
                id: sheen
                anchors.fill: parent
                span: track.width
                playing: root.playing && !root.dragging
                color: Theme.cover.ink
                strength: 0.6
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -Theme.space.sm
            anchors.bottomMargin: -Theme.space.sm
            enabled: root.enabled && root.durationMs > 0
            preventStealing: true
            function fractionAt(x) { return Math.max(0, Math.min(1, x / track.width)) }
            onPressed: mouse => {
                root.mouseFocus = true
                root.forceActiveFocus(Qt.MouseFocusReason)
                root.dragFraction = fractionAt(mouse.x)
                root.dragging = true
            }
            onPositionChanged: mouse => { if (root.dragging) root.dragFraction = fractionAt(mouse.x) }
            onReleased: mouse => {
                root.dragFraction = fractionAt(mouse.x)
                root.seekRequested(Math.round(root.dragFraction * root.durationMs))
                root.dragging = false
            }
            onCanceled: root.dragging = false
        }
    }

    // The head: a white pill (with Glass a lens while dragged). Outside `track`, so the lens can bend it.
    GlassThumb {
        objectName: "seekThumb"
        track: track
        held: root.dragging
        x: track.x + track.headX - width / 2
        anchors.verticalCenter: parent.verticalCenter
        opacity: track.opacity
    }

    Accessible.role: Accessible.Slider
    Accessible.name: qsTr("Progreso de la canción")
    Accessible.focusable: enabled && durationMs > 0
    Accessible.description: qsTr("%1 de %2").arg(format(value)).arg(format(maximumValue))
    Accessible.onIncreaseAction: requestSeek(value + stepSize)
    Accessible.onDecreaseAction: requestSeek(value - stepSize)
}
