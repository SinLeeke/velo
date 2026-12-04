import QtQuick
import QtTest
import QtCore
import Velo.Backend
import "../../theme"
import "../../views" as Views

TestCase {
    id: test
    name: "VZ2Spectrum"
    when: windowShown
    visible: true
    width: 1100
    height: 680

    property var restore
    property Item view
    Component {
        id: playing
        Views.NowPlaying { width: test.width; height: test.height; ownsCredits: false }
    }

    function set(target, values) {
        for (const key of Object.keys(values)) {
            const previous = target[key]
            restore.push(() => { target[key] = previous })
            target[key] = values[key]
        }
    }
    function init() {
        restore = []
        set(Theme, { windowVisible: true, windowFocused: true, playing: true,
                     reduceMotion: false, performanceMode: false, palette: "velo" })
        set(Theme.glass, { managedByWindow: false, forceHighContrast: false, settingEnabled: false })
        set(Theme.cover, { colors: ["#2E6F86", "#7CC9E6", "#B6A27A", "#14323D"] })
        set(Settings, { performanceMode: false, performanceKeepVisualizer: true,
                        showLyrics: false, tintUi: true, coverBlur: true, drift: true })
        set(Player, { hasSession: true, isPlaying: true, canControl: true, volume: 85,
                      title: "Marea de cobalto", artist: "Lumen Fiel",
                      coverUrl: Qt.resolvedUrl("../../mock/assets/cover_teal.png"),
                      blurUrl: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png"),
                      durationMs: 220000, positionMs: 64000 })
        const levels = Array.from({ length: 48 }, (_, i) => {
            const peaks = 0.68 * Math.exp(-Math.pow((i - 10) / 6, 2))
                        + 0.53 * Math.exp(-Math.pow((i - 34) / 5, 2))
            return 0.10 + peaks + 0.12 * Math.pow(Math.cos(i * 0.82), 2)
        })
        set(Visualizer, { enabled: true, band: true, style: "normal",
                          shape: "wave", bands: levels, running: true })
    }
    function cleanup() {
        if (view) {
            view.destroy()
            tryCompare(test, "view", null)
        }
        while (restore.length > 0)
            restore.pop()()
    }
    function makePlaying() {
        view = playing.createObject(test)
        verify(view)
        return view
    }

    function test_freezes_data() {
        const view = makePlaying()
        const spectrum = findChild(view, "npSpectrum")
        verify(spectrum)
        for (const [target, key, stopped] of [[Player, "isPlaying", false],
                                              [Theme, "reduceMotion", true],
                                              [Theme, "performanceMode", true],
                                              [Theme, "windowFocused", false],
                                              [Theme, "windowVisible", false]]) {
            const before = spectrum.bins0
            const playingValue = target[key]
            target[key] = stopped
            Visualizer.bands = Array(48).fill(before.x + 0.1)
            compare(spectrum.bins0, before, key)
            target[key] = playingValue
            verify(spectrum.bins0.x > before.x, key)
            compare(spectrum.bins11.x, spectrum.bins0.x)
        }
    }

    function test_modes_data() {
        const rows = []
        for (const mode of ["dark", "light"])
            for (const glass of [false, true])
                for (const shape of ["bars", "wave"])
                    rows.push({ tag: mode + "-" + (glass ? "glass" : "plain") + "-" + shape,
                                mode, glass, shape })
        return rows
    }
    function test_modes(data) {
        set(Theme, { mode: data.mode })
        set(Settings, { glassEnabled: data.glass })
        Theme.glass.settingEnabled = data.glass
        Visualizer.shape = data.shape

        const view = makePlaying()
        const spectrum = findChild(view, "npSpectrum")
        const slot = findChild(view, "vizBandSlot")
        verify(spectrum)
        compare(spectrum.shape, data.shape)
        compare(spectrum.maxHeight, 72)
        compare(view.height - slot.y - spectrum.spectrumBase, 24)
        compare(spectrum.source, data.glass ? findChild(view, "npLava") : null)
        if (data.glass) {
            compare(spectrum.sourceRect, Qt.rect(0, -slot.y, view.width, view.height))
            verify(spectrum.source.layer.enabled)
        }

        if (Qt.platform.pluginName === "windows") {
            wait(550)
            const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
                .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
            const path = temp + "/velo-vz2-" + data.tag + ".png"
            let saved = undefined
            verify(view.grabToImage(result => { saved = result.saveToFile(path) }))
            tryVerify(() => saved !== undefined)
            verify(saved, path)
        }
    }
}
