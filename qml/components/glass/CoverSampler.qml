import QtQuick
import "../../theme/trio.js" as Trio

// The colours of one cover, for the light of a list's page: `palette` = { base, glow, colors } (the
// shape Theme's trio takes), or null. The picture is drawn once into a tiny canvas and read once.
Canvas {
    id: sampler
    property url source
    property var palette: null
    readonly property string key: String(source)
    width: 28
    height: 28
    opacity: 0
    enabled: false
    renderStrategy: Canvas.Immediate
    renderTarget: Canvas.Image
    Accessible.ignored: true
    onKeyChanged: {
        if (key === "") { palette = null; return }
        loadImage(key)
        if (isImageLoaded(key)) requestPaint()
    }
    onImageLoaded: if (key !== "" && isImageLoaded(key)) requestPaint()
    onPaint: {
        if (key === "" || !isImageLoaded(key)) return
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.drawImage(key, 0, 0, width, height)
        const found = read(ctx.getImageData(0, 0, width, height).data)
        if (found) palette = found
    }
    // Pixels gather by hue (24 slices) or, without one, by lightness (3); vivid ones weigh more.
    function read(data) {
        const bins = []
        let all = 0
        for (let i = 0; i + 3 < data.length; i += 4) {
            if (data[i + 3] < 128) continue
            const c = Qt.rgba(data[i] / 255, data[i + 1] / 255, data[i + 2] / 255, 1), k = Trio.lch(c)
            const at = k.c < Trio.GREY || k.l < 0.16 ? 24 + Math.min(2, Math.floor(k.l * 3)) : Math.floor(k.h / 15) % 24
            const bin = bins[at] || (bins[at] = { r: 0, g: 0, b: 0, n: 0, w: 0, c: 0 })
            const weight = 0.12 + k.c * 6
            bin.r += c.r * weight; bin.g += c.g * weight; bin.b += c.b * weight
            bin.w += weight; bin.n += 1; bin.c += k.c
            all += 1
        }
        if (all === 0) return null
        const list = bins.filter(b => b).map(b => ({ color: Qt.rgba(b.r / b.w, b.g / b.w, b.b / b.w, 1), share: b.n / all, chroma: b.c / b.n }))
        const mass = b => b.share * (0.04 + b.chroma * 6)
        list.sort((a, b) => mass(b) - mass(a))
        // The hue that fills the cover, unless it has none; a small bright spot is not its light.
        const base = list.find(b => b.chroma >= Trio.GREY && b.share >= 0.04) || list[0]
        let glow = base, best = -1
        for (const b of list) {
            const vivid = b.share > 0.02 ? b.chroma * Math.pow(b.share, 0.6) : 0
            if (vivid > best) { best = vivid; glow = b }
        }
        return { base: base.color, glow: glow.color, colors: list.slice(0, 6).map(b => String(b.color)) }
    }
}
