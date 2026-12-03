import QtQuick
import QtQuick.Effects
import "../../theme"

// V6: soft halo in the cover's own colour that breathes with the music (Theme.v6.bass, the one
// shared envelope over the visualizer's bands). Place it behind the art with the art's rect and
// corner radius. One RectangularShadow (SDF quad) with a fixed blur: only opacity and scale
// change per frame. With Theme.v6.live false (pause, Modo rendimiento, Reducir movimiento,
// background) it rests at `rest` alpha and nothing is evaluated.
RectangularShadow {
    id: glow
    objectName: "beatGlow"

    // 0..1 multiplier of the reaction (1 = full Theme.v6 amplitude).
    property real strength: 1
    property real rest: Theme.v6.glowRest
    property real peak: Theme.v6.glowPeak
    readonly property real level: visible && Theme.v6.live ? Theme.v6.bass * strength : 0

    blur: Theme.v6.glowBlurNp
    spread: 0
    color: Theme.v6.glowColor
    opacity: rest + (peak - rest) * level
    scale: 1 + Theme.v6.glowBreath * level
}
