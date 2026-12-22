import QtQuick
import "../../theme"
import "../library"
import "envelopes.js" as Envelope

Rectangle {
    id: chart
    required property var recipe
    required property var dataA
    required property var dataB
    required property int lengthA
    required property int lengthB
    readonly property color volumeInk: Theme.m3c.volume
    readonly property color eqInk: Theme.m3c.eq
    readonly property color filterInk: Theme.m3c.filter
    property var previous: []
    property var targetCurves: []
    property real progress: 1
    color: Theme.bg; radius: Theme.radius.md
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Cruce de %1 segundos. A sale, B entra.").arg(Math.round(recipe.durationMs / 100) / 10)

    function interpolate(oldValues, values, p) {
        if (!oldValues.length || p >= 1) return values
        return values.map((line,k) => line.map((v,i) =>
            v === null || oldValues[k][i] === null ? v : oldValues[k][i] + (v-oldValues[k][i])*p))
    }
    function retarget() {
        if (!recipe) return
        const current = interpolate(previous, targetCurves, progress)
        tween.stop()
        previous = current
        targetCurves = Envelope.sample(recipe)
        if (current.length && Theme.p5b.move) { progress = 0; tween.start() }
        else progress = 1
        drawing.requestPaint()
    }
    onRecipeChanged: if (drawing) retarget()
    Component.onCompleted: retarget()
    NumberAnimation { id: tween; target: chart; property: "progress"; to: 1; duration: Theme.motion.base; easing.type: Easing.OutCubic }
    onProgressChanged: drawing.requestPaint()
    onDataAChanged: if (drawing) drawing.requestPaint()
    onDataBChanged: if (drawing) drawing.requestPaint()
    onVolumeInkChanged: if (drawing) drawing.requestPaint()
    onEqInkChanged: if (drawing) drawing.requestPaint()
    onFilterInkChanged: if (drawing) drawing.requestPaint()

    Canvas {
        id: drawing
        anchors.fill: parent
        anchors.margins: Theme.space.sm
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (!chart.recipe || !chart.targetCurves.length) return
            const curves = chart.interpolate(chart.previous, chart.targetCurves, chart.progress)
            const laneHeight = height/2
            const colors = [chart.volumeInk,chart.eqInk,chart.filterInk]
            for (let lane = 0; lane < 2; ++lane) {
                const top = lane*laneHeight + 4, bottom = (lane+1)*laneHeight - 5
                const mid = (top+bottom)/2, amp = (bottom-top)/2
                const data = lane === 0 ? chart.dataA : chart.dataB
                const wave = data ? data.waveform : null
                const length = lane === 0 ? chart.lengthA : chart.lengthB
                const start = lane === 1 ? chart.recipe.startBMs
                    : chart.recipe.startAMs > 0 ? chart.recipe.startAMs : Math.max(0,length-chart.recipe.durationMs)
                if (wave && length > 0) {
                    const bands = [wave.low,wave.mid,wave.high]
                    for (let band = 0; band < 3; ++band) {
                        const values = bands[band]
                        if (!values || !values.length) continue
                        ctx.fillStyle = [chart.volumeInk, Theme.textTertiary, chart.eqInk][band]
                        ctx.globalAlpha = [0.40,0.54,0.77][band]
                        for (let x = 0; x < width; x += 3) {
                            const t = x/width, time = start + t*chart.recipe.durationMs
                            if (time > length) continue
                            const sample = time/length*(values.length-1)
                            const index = Math.floor(sample)
                            const peak = values[index] + (values[Math.min(index+1,values.length-1)]-values[index])*(sample-index)
                            const h = amp*peak*curves[lane][Math.round(t*120)]
                            ctx.fillRect(x,mid-h,2,2*h)
                        }
                    }
                }
                ctx.globalAlpha = 1
                for (let family = 0; family < 3; ++family) {
                    const line = curves[family*2+lane]
                    if (line[0] === null) continue
                    ctx.strokeStyle = colors[family]
                    ctx.lineWidth = family === 0 ? 2.4 : 1.6
                    ctx.beginPath()
                    for (let i = 0; i < line.length; ++i) {
                        const x = i*width/(line.length-1), y = bottom-line[i]*(bottom-top)
                        if (i === 0) ctx.moveTo(x,y); else ctx.lineTo(x,y)
                    }
                    ctx.stroke()
                }
            }
        }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter; anchors.left: drawing.left; anchors.right: drawing.right
        height: 1; color: Theme.hairline
    }
}
