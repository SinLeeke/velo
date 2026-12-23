import QtQuick
import "../../theme"
import "../glass"
import "vinyl.js" as Vinyl

// The two colours the record of a cover is pressed in (vinyl.js). It lives beside the record, not in
// it: a canvas under something hidden never paints. A cover seen before answers at once.
Item {
    id: dye
    property url cover
    property bool heart: false                     // «Tus me gusta»: the preset's two colours
    readonly property string key: heart ? "" : String(cover)
    property var tones: null
    readonly property color a: heart ? Theme.blendA : tones ? tones.a : Theme.light.a
    readonly property color b: heart ? Theme.blendB : tones ? tones.b : Theme.light.b
    width: 28
    height: 28
    function look() {
        tones = Vinyl.known[key] || null
        sampler.source = key === "" || tones ? "" : key
    }
    onKeyChanged: look()
    Component.onCompleted: look()
    CoverSampler {
        id: sampler
        onPaletteChanged: if (palette && dye.key !== "" && String(source) === dye.key) dye.tones = Vinyl.keep(dye.key, palette, Theme.accentFill)
    }
}
