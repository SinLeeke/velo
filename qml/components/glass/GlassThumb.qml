import QtQuick
import "../../theme"

// G5a-3: Liquid Glass slider thumb (docs: Slider). At rest a white pill (restFrost 1); held, the
// pill clears into a lens that bends the track under it, grows (thumbHeldScale) and stretches
// along a fast drag, then springs back. Centre it on the slider's head:
//   GlassThumb { track: trackItem; held: slider.pressed; x: headX - width / 2; y: … }
// `track` is the item whose picture the lens bends; it must not contain the thumb (one
// ShaderEffectSource of it, live only while held). Without motion the pill just stays a pill.
Item {
    id: thumb
    objectName: "glassThumb"
    property Item track: null
    property bool held: false
    property bool hot: false
    width: Theme.g5.thumbWidth
    height: Theme.g5.thumbHeight
    readonly property bool moves: Theme.g5.lens && visible
    readonly property bool clear: held && moves

    // Stretch along the drag: velocity of x while held, spring back once it stops.
    property real stretch: 0
    property real _lastX: x
    property double _lastT: 0
    Behavior on stretch { enabled: thumb.moves; SpringAnimation { spring: Theme.g5.hoverX.spring; damping: Theme.g5.hoverX.damping; epsilon: Theme.g5.epsilon } }
    onXChanged: {
        const now = Date.now()
        if (clear && _lastT > 0) {
            const v = Math.abs(x - _lastX) / Math.max(8, now - _lastT)
            stretch = Math.min(Theme.g5.thumbStretchMax, v * Theme.g5.thumbStretch)
            settle.restart()
        }
        _lastX = x
        _lastT = now
    }
    onClearChanged: if (!clear) stretch = 0
    Timer { id: settle; interval: 70; onTriggered: thumb.stretch = 0 }

    property real grow: clear ? Theme.g5.thumbHeldScale : 1
    Behavior on grow { enabled: thumb.moves; SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon } }
    transform: Scale {
        origin.x: thumb.width / 2
        origin.y: thumb.height / 2
        xScale: thumb.grow * (1 + thumb.stretch)
        yScale: thumb.grow * (1 - 0.4 * thumb.stretch)
    }

    ButtonBody {   // the resting pill: a pearl, fading out as the glass clears
        objectName: "glassThumbPill"
        anchors.fill: parent
        fillA: Theme.g5.thumbFill
        fillB: fillA
        shade: Theme.relief.pearlShade
        rim: Theme.g5.thumbEdge
        hot: thumb.hot
        opacity: thumb.clear ? 0 : 1
        Behavior on opacity {
            enabled: thumb.moves
            OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
    ShaderEffectSource {
        id: trackPicture
        sourceItem: thumb.clear || lens.awake ? thumb.track : null
        live: thumb.clear
        hideSource: false
        visible: false
    }
    GlassLens {
        id: lens
        objectName: "glassThumbLens"
        anchors.fill: parent
        radius: height / 2
        texture: thumb.track ? trackPicture : null
        imageRect: thumb.track ? thumb.track.mapToItem(thumb, 0, 0, thumb.track.width, thumb.track.height)
                               : Qt.rect(0, 0, width, height)
        refraction: Theme.g5.thumbRefraction
        magnify: 0
        rimLight: Theme.g5.thumbRim
        swell: false
        hot: thumb.held
        down: thumb.held
    }
}
