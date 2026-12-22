import QtQuick
import QtCore
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

TestCase {
    id: test
    name: "V7Captures"
    when: windowShown
    visible: true
    width: 1440
    height: 900
    Component { id: library; Views.Library { anchors.fill: parent } }
    Component { id: stage; Views.NowPlaying { anchors.fill: parent } }

    function initTestCase() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Player.isPlaying = true
        Backend.Visualizer.running = true
        Backend.Settings.showLyrics = true
        Backend.Settings.coverBlur = true
        Backend.Lyrics.status = "synced"
        Backend.Settings.drift = false
        Theme.palette = "ambar"
    }
    function applyPalette() {
        Theme.setCoverPalette({
            base: Backend.Player.paletteBase, glow: Backend.Player.paletteGlow,
            veilDark: Backend.Player.paletteVeilDark, veilLight: Backend.Player.paletteVeilLight,
            inkDark: Backend.Player.paletteInkDark, inkLight: Backend.Player.paletteInkLight,
            veilDarkOpacity: Backend.Player.paletteVeilDarkOpacity, veilLightOpacity: Backend.Player.paletteVeilLightOpacity,
            scrimDarkOpacity: Backend.Player.paletteScrimDarkOpacity, scrimLightOpacity: Backend.Player.paletteScrimLightOpacity,
            colors: Backend.Player.paletteColors
        })
    }
    function test_capture_data() {
        const rows = []
        for (const mode of ["dark", "light"])
            for (const glass of [false, true])
                for (const bar of [false, true])
                    rows.push({tag: [bar ? "barra" : "reproduciendo", mode, glass ? "glass" : "plano"].join("-"),
                               mode, glass, bar})
        return rows
    }
    function test_capture(data) {
        Theme.mode = data.mode
        applyPalette()
        Backend.Settings.glassEnabled = data.glass
        Backend.Settings.playerBarVisualizer = data.mode === "dark" ? "wave" : "bars"
        const view = createTemporaryObject(data.bar ? library : stage, test)
        verify(view)
        compare(Theme.glass.enabled, data.glass)
        if (data.bar) {
            const bar = findChild(view, "libraryPlayerBar")
            const signal = findChild(bar, "playerBarViz")
            tryVerify(() => signal.item !== null)
            const p = signal.mapToItem(bar.glassSurface, 0, 0)
            verify(p.y > 0 && p.y + signal.height < bar.glassSurface.height)
            verify(p.x >= bar.glassSurface.radius)
            verify(p.x + signal.width <= bar.glassSurface.width - bar.glassSurface.radius)
        } else {
            tryVerify(() => view.coverArt.hasArt)
            verify(findChild(view, "npRightStage").visible)
        }
        waitForRendering(view)
        wait(400)
        if (Qt.platform.pluginName === "windows") {
            const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
                .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
            const image = grabImage(view)
            compare(image.width, 1440)
            image.save(temp + "/velo-v7-" + data.tag + ".png")
        }
    }

    function test_spectrum_rests_data() {
        return [{tag: "reducido", pref: "reduceMotion", rest: true},
                {tag: "rendimiento", pref: "performanceMode", rest: true},
                {tag: "segundo-plano", pref: "windowFocused", rest: false},
                {tag: "oculta", pref: "windowVisible", rest: false}]
    }
    function test_spectrum_rests(data) {
        const oldBands = Backend.Visualizer.bands
        const oldPref = Theme[data.pref]
        const oldKeep = Backend.Settings.performanceKeepVisualizer
        const oldPause = Theme.pauseInBackground
        try {
            Backend.Settings.performanceKeepVisualizer = true
            // Losing the focus only rests it with «Pausar en segundo plano» on.
            Theme.pauseInBackground = true
            Theme[data.pref] = !data.rest
            Backend.Visualizer.bands = [0.2, 0.4, 0.6, 0.8]
            compare(Theme.v7.bands[0], 0.2)
            Theme[data.pref] = data.rest
            Backend.Visualizer.bands = [1, 1, 1, 1]
            compare(Theme.v7.bands[0], 0.2)
            verify(!Theme.v7.live)
            Theme[data.pref] = !data.rest
            compare(Theme.v7.bands[0], 1)
        } finally {
            Backend.Visualizer.bands = oldBands
            Theme[data.pref] = oldPref
            Backend.Settings.performanceKeepVisualizer = oldKeep
            Theme.pauseInBackground = oldPause
        }
    }
}
