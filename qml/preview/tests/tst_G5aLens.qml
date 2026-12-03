import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../components/controls" as Controls
import "../../components/library" as Lib

// G5a: the Liquid Glass lens (GlassLens) on its two references, VButton and MediaCard. Nothing at
// rest; wakes under the pointer, springs, sleeps again once settled; off (and the old press back)
// without Glass, with Reducir movimiento, in Modo rendimiento or with the window in the background.
// With the windows platform it also saves %TEMP%/velo-g5a-<mode>-<glass>-<state>.png.
TestCase {
    id: test
    name: "G5aLens"
    when: windowShown
    visible: true
    width: 760
    height: 340

    readonly property url coverArt: Qt.resolvedUrl("../../mock/assets/cover_teal.png")
    readonly property url greenArt: Qt.resolvedUrl("../../mock/assets/cover_green.png")
    readonly property url blurArt: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png")

    Component {
        id: sceneComponent
        Rectangle {
            width: test.width
            height: test.height
            color: Theme.bg
            property alias accent: accentButton
            property alias plain: plainButton
            property alias card: mediaCard
            Image {   // the page's cover wash, as GlassBackdrop paints it
                anchors.fill: parent
                source: Theme.g3.glass ? test.blurArt : ""
                fillMode: Image.PreserveAspectCrop
                opacity: Theme.glass.pageWashOpacity
            }
            Column {
                x: 32; y: 32
                spacing: 10
                Repeater {
                    model: 4
                    Text {
                        text: "Velo · Liquid Glass · 0123456789 · cuenta y reproducción"
                        color: Theme.textSecondary
                        font.pixelSize: 15
                    }
                }
            }
            Row {
                x: 32; y: 170
                spacing: 20
                Controls.VButton { id: accentButton; kind: "accent"; text: "Iniciar sesión con Spotify"; anchors.verticalCenter: parent.verticalCenter }
                Controls.VButton { id: plainButton; text: "Reconectar"; anchors.verticalCenter: parent.verticalCenter }
            }
            Lib.MediaCard {
                id: mediaCard
                x: 540; y: 24
                title: "Midnight City"
                subtitle: "M83"
                artSource: test.coverArt
            }
        }
    }

    function init() {
        Backend.Settings.performanceMode = false
        Theme.glass.managedByWindow = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.palette = "lavanda"
    }
    function cleanup() {
        setGlass(false)
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowFocused = true
        Theme.mode = "system"
        Theme.palette = "velo"
    }
    function setGlass(on) {
        Backend.Settings.glassEnabled = on
        Theme.glass.settingEnabled = on
    }
    function makeScene() {
        const s = createTemporaryObject(sceneComponent, test)
        verify(s)
        mouseMove(s, 2, s.height - 2)    // the pointer starts on the page, away from the glass
        waitForRendering(s)
        return s
    }
    function lensOf(item) { return findChild(item, "glassLens") }

    function test_rest_draws_nothing() {
        setGlass(true)
        const s = makeScene()
        for (const it of [s.accent, s.plain, s.card]) {
            const lens = lensOf(it)
            verify(lens.allowed)
            tryVerify(() => !lens.awake, 3000)
            compare(findChild(it, "glassLensEffect"), null)
        }
        compare(s.accent.scale, 1)
    }

    function test_hover_swells_then_sleeps() {
        setGlass(true)
        const s = makeScene()
        const b = s.plain
        const lens = lensOf(b)
        mouseMove(b, b.width / 2, b.height / 2)
        tryVerify(() => lens.awake)
        const fx = findChild(b, "glassLensEffect")
        verify(fx)
        compare(fx.fill, 0)                        // clear glass: the button draws its own middle
        tryVerify(() => Math.abs(b.scale - Theme.g5.hoverScale) < 0.003, 2000)
        tryVerify(() => fx.halfSize.height > b.height / 2 + 1)   // swollen past its bounds
        // The software backend (offscreen) never takes the snapshot: the clear lens then draws nothing.
        if (Qt.platform.pluginName !== "offscreen")
            tryVerify(() => fx.refraction > 0)
        else
            compare(fx.refraction, 0)
        mouseMove(s, 4, s.height - 4)
        tryVerify(() => !lens.awake, 3000)         // settled: unloaded, nothing redraws
        compare(b.scale, 1)
    }

    function test_press_grows_and_lights() {
        setGlass(true)
        const s = makeScene()
        const b = s.accent
        const lens = lensOf(b)
        mouseMove(b, b.width / 3, b.height / 2)
        mousePress(b, b.width / 3, b.height / 2)
        tryVerify(() => b.scale > Theme.g5.hoverScale + 0.01, 2000)
        verify(b.scale <= 1 + 2 * Theme.g5.maxGrow / b.width + 1e-6)
        const fx = findChild(b, "glassLensEffect")
        tryVerify(() => lens._press > 0.5)
        if (Qt.platform.pluginName !== "offscreen")
            tryVerify(() => fx.glow > 0.5 * Theme.g5.pressLight)
        mouseRelease(b, b.width / 3, b.height / 2)
        tryVerify(() => fx.glow < 0.01 * Theme.g5.pressLight + 0.001, 2000)
    }

    function test_card_bends_its_cover() {
        setGlass(true)
        const s = makeScene()
        const card = s.card
        const lens = lensOf(card)
        verify(!lens.swell)
        mouseMove(card, card.width / 2, card.width / 3)
        tryVerify(() => lens.awake)
        const fx = findChild(card, "glassLensEffect")
        compare(fx.fill, 1)                        // the whole cover, bent
        tryVerify(() => fx.visible, 2000)          // its picture comes from the cache
        compare(fx.halfSize.width, lens.width / 2)  // a card's glass keeps its bounds
        tryVerify(() => fx.refraction > 0.5 * lens.refraction * Math.min(lens.width, lens.height))
    }

    function test_off_keeps_todays_press_data() {
        return [{ tag: "sin-glass", glass: false },
                { tag: "reducir-movimiento", glass: true, pref: "reduceMotion", value: true },
                { tag: "rendimiento", glass: true, pref: "performanceMode", value: true },
                { tag: "segundo-plano", glass: true, pref: "windowFocused", value: false }]
    }
    function test_off_keeps_todays_press(data) {
        setGlass(data.glass)
        if (data.pref)
            Theme[data.pref] = data.value
        const s = makeScene()
        const b = s.plain
        const lens = lensOf(b)
        verify(!lens.allowed)
        mouseMove(b, b.width / 2, b.height / 2)
        mousePress(b, b.width / 2, b.height / 2)
        wait(50)
        verify(!lens.awake)
        compare(findChild(b, "glassLensEffect"), null)
        verify(b.scale < 1)                       // LibraryButton's settle, as before
        mouseRelease(b, b.width / 2, b.height / 2)
        mouseMove(s.card, s.card.width / 2, s.card.width / 3)
        wait(50)
        verify(!lensOf(s.card).awake)
    }

    // Window lost mid-hover: the lens drops at once.
    function test_background_drops_the_lens() {
        setGlass(true)
        const s = makeScene()
        const lens = lensOf(s.plain)
        mouseMove(s.plain, s.plain.width / 2, s.plain.height / 2)
        tryVerify(() => lens.awake)
        Theme.windowFocused = false
        verify(!lens.awake)
        compare(s.plain.scale, s.plain.pressFactor)
    }

    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-g5a-" + name + ".png")
    }
    function test_captures_data() {
        return [{ tag: "oscuro-glass", mode: "dark", glass: true },
                { tag: "claro-glass", mode: "light", glass: true },
                { tag: "oscuro-plano", mode: "dark", glass: false },
                { tag: "claro-plano", mode: "light", glass: false }]
    }
    function test_captures(data) {
        Theme.mode = data.mode
        setGlass(data.glass)
        const s = makeScene()
        // Shader effects draw only with the windows platform (offscreen is software).
        if (Qt.platform.pluginName !== "windows")
            return
        wait(400)
        capture(s, data.tag + "-reposo")
        mouseMove(s.accent, s.accent.width * 0.3, s.accent.height / 2)
        wait(120)
        capture(s, data.tag + "-hover-boton")      // mid-swell
        mouseMove(s.card, s.card.width * 0.4, s.card.width * 0.35)
        wait(900)
        capture(s, data.tag + "-hover-tarjeta")
        mousePress(s.card, s.card.width * 0.4, s.card.width * 0.35)
        wait(350)
        capture(s, data.tag + "-presionado-tarjeta")
        mouseRelease(s.card, s.card.width * 0.4, s.card.width * 0.35)
        mouseMove(s.accent, s.accent.width * 0.3, s.accent.height / 2)
        mousePress(s.accent, s.accent.width * 0.3, s.accent.height / 2)
        wait(350)
        capture(s, data.tag + "-presionado")
        mouseRelease(s.accent, s.accent.width * 0.3, s.accent.height / 2)
    }
}
