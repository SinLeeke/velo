import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/queue" as Queue

TestCase {
    id: test
    name: "G4Panels"
    when: windowShown
    visible: true
    width: 1440
    height: 900

    Component {
        id: scene
        Item {
            anchors.fill: parent
            property alias library: library
            property alias queue: queue
            Views.Library {
                id: library
                anchors.fill: parent
                sidePanelWanted: true
                queueInset: queue.opened ? queue.width : 0
            }
            Queue.QueuePanel { id: queue; bottomInset: library.bottomReserve }
        }
    }

    function init() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Backend.Lyrics.status = "synced"
        Backend.Settings.performanceMode = false
        Theme.performanceMode = false
        Theme.reduceMotion = true
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.glass.managedByWindow = false
        Theme.glass.forceHighContrast = false
    }
    function cleanup() {
        setGlass(false)
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowFocused = true
        Theme.mode = "system"
    }
    function setGlass(enabled) {
        Backend.Settings.glassEnabled = enabled
        Theme.glass.settingEnabled = enabled
    }
    function makeScene() {
        const item = createTemporaryObject(scene, test)
        verify(item)
        tryCompare(item.library.sidePanel, "shown", true)
        return item
    }
    function checkChrome(surface) {
        compare(surface.material, "chrome")
        verify(surface.backdrop && surface.captureTarget === surface.backdrop)
        tryCompare(surface, "blurActive", true)
        const blur = findChild(surface.blurLoader, "glassMultiEffect")
        verify(blur.maskEnabled && surface.radius > 0)
        compare(blur.contrast, Theme.g3.chrome.contrast)
        compare(blur.brightness, Theme.g3.chrome.brightness)
        compare(surface.effectiveLive, false)
    }
    function sheen(control) {
        const light = findChild(control, "glassSheenCatch")
        verify(light)
        return light.parent
    }
    function test_panels_and_controls() {
        setGlass(true)
        const item = makeScene()
        const lib = item.library
        const panel = findChild(lib, "sidePanelSurface")
        const fx = findChild(panel, "sidePanelFx")
        const lyrics = findChild(panel, "sidePanelLyrics")
        for (const surface of [panel, fx, lyrics])
            checkChrome(surface)
        for (const name of ["sidePanelHeart", "fxReset", "fxPreset_normal", "sidePanelOpenQueue"])
            verify(sheen(findChild(panel, name)).visible, name)
        for (const name of ["fxSpeedSlider", "fxReverbSlider"]) {
            const slider = findChild(fx, name)
            verify(sheen(slider.handle).visible && sheen(slider.background).visible, name)
        }
        Theme.windowFocused = false
        compare(fx.effectiveLive, false)
        Theme.windowFocused = true
        Theme.performanceMode = true
        for (const surface of [panel, fx, lyrics]) {
            verify(!surface.blurLoader.active)
            compare(surface.effectiveFill, surface.neutralColor)
        }
        compare(lyrics.effectiveFill, Theme.cover.veil)
        compare(fx.effectiveFill, Theme.surface2)
        verify(!sheen(findChild(fx, "fxSpeedSlider").handle).visible)
        Theme.performanceMode = false
        item.queue.open()
        const queue = findChild(item.queue, "queuePanelSurface")
        checkChrome(queue)
        const tab = findChild(queue, "queueTabRecents")
        compare(sheen(tab).rest, "frost")
        mouseClick(tab)
        tryCompare(sheen(tab), "rest", "glint")
        Theme.glass.forceHighContrast = true
        verify(!queue.blurLoader.active && !sheen(tab).visible)
        setGlass(false)
        compare(queue.effectiveFill, Theme.surface1)
        item.queue.onCover = true
        compare(queue.effectiveFill, Qt.rgba(Theme.cover.veil.r, Theme.cover.veil.g,
                                            Theme.cover.veil.b, Theme.queue.coverAlpha))
    }
    function test_captures_data() {
        return [
            { tag: "oscuro-glass", mode: "dark", glass: true },
            { tag: "oscuro-plano", mode: "dark", glass: false },
            { tag: "claro-glass", mode: "light", glass: true },
            { tag: "claro-plano", mode: "light", glass: false }
        ]
    }
    function capture(item, name) {
        waitForRendering(item, 150)
        const path = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(path + "/velo-g4-" + name + ".png")
    }
    function test_captures(data) {
        Theme.mode = data.mode
        setGlass(data.glass)
        const item = makeScene()
        // Keep the Windows render with working shader effects in the temp directory.
        if (Qt.platform.pluginName === "offscreen")
            return
        wait(500)
        capture(item, data.tag + "-reproduciendo")
        const flick = findChild(item.library.sidePanel, "sidePanelFlick")
        const fx = findChild(flick, "sidePanelFx")
        flick.contentY = Math.min(fx.y, Math.max(0, flick.contentHeight - flick.height))
        wait(150)
        capture(item, data.tag + "-tarjetas")
        item.queue.open()
        tryCompare(item.library.sidePanel, "shown", false)
        wait(200)
        capture(item, data.tag + "-cola")
        item.anchors.fill = undefined
        item.width = 375
        item.height = test.height
        item.queue.selectTab(1)
        wait(150)
        capture(item, data.tag + "-recientes-375")
    }
}
