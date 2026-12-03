import QtQuick
import "../../theme"

// G5a-3: the progress bar's live detail (replaces the drifting wave). A soft band of light runs
// along the played part while music plays, once every Theme.g5.sheenPeriod ms. Fill the PLAYED
// part with it: the band crosses the whole track (`span`, so a growing played part never restarts
// it) and shows only where it is clipped in. One XAnimator: it runs on the render thread at the
// screen's refresh rate (no Timer, no JS per frame, no geometry rebuilt). Off (and gone, fading)
// in pause, Reducir movimiento, Modo rendimiento and the background (`running`, Theme.g5.sheen).
Item {
    id: sheen
    objectName: "trackSheen"
    property bool playing: false
    property real span: width                 // the whole track's width
    property color color: "#FFFFFF"
    property real strength: Theme.g5.sheenAlpha   // the band's peak alpha
    readonly property bool running: playing && Theme.g5.sheen && visible && span > 0
    clip: true
    Rectangle {
        id: glint
        objectName: "trackSheenGlint"
        width: Math.max(Theme.g5.sheenMin, sheen.span * Theme.g5.sheenShare)
        height: sheen.height
        x: -width
        opacity: sheen.running ? 1 : 0
        Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast) } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(sheen.color.r, sheen.color.g, sheen.color.b, 0) }
            GradientStop { position: 0.5; color: Qt.rgba(sheen.color.r, sheen.color.g, sheen.color.b, sheen.strength) }
            GradientStop { position: 1; color: Qt.rgba(sheen.color.r, sheen.color.g, sheen.color.b, 0) }
        }
    }
    XAnimator {
        id: sweep
        objectName: "trackSheenSweep"
        target: glint
        from: -glint.width
        to: sheen.span
        duration: Theme.g5.sheenPeriod
        loops: Animation.Infinite
        running: sheen.running
        easing.type: Easing.InOutSine
    }
    // A new track width: restart so the sweep spans it (the played part growing does not).
    onSpanChanged: if (sweep.running) sweep.restart()
}
