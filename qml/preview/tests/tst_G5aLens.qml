import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../components/controls" as Controls
import "../../components/library" as Lib
import "../../components/glass" as Glass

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
            Glass.GlassBackdrop {   // ambient pools + shared texture the clear lenses bend
                anchors.fill: parent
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
                uri: "spotify:track:g5a"   // playable: its glass play disc shows on hover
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
        Backend.Player.canControl = true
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

    // G5a-2: a glass control shows its lens at rest (bent, lit rim, static); a card's cover does not.
    function test_rest_shows_glass_controls() {
        setGlass(true)
        const s = makeScene()
        for (const b of [s.accent, s.plain]) {
            const lens = lensOf(b)
            tryVerify(() => lens.awake && !lens._moving(lens._hx), 3000)
            const fx = findChild(b, "glassLensEffect")
            tryVerify(() => fx.visible)                    // the backdrop's shared texture is there
            compare(fx.strength, Theme.g5.restStrength)
            verify(fx.refraction > 0)
            verify(findChild(b, "buttonRelief"))          // its edge and volume: ButtonBody
            compare(fx.halfSize.height, b.height / 2)      // no swell at rest
            compare(b.scale, 1)
        }
        const cardLens = lensOf(s.card)
        tryVerify(() => !cardLens.awake, 3000)
        compare(findChild(s.card, "glassLensEffect"), null)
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
        const resting = fx.refraction
        tryVerify(() => Math.abs(b.scale - Theme.g5.hoverScale) < 0.003, 2000)
        tryVerify(() => fx.halfSize.height > b.height / 2 + 1)   // swollen past its bounds
        verify(fx.refraction > resting)
        mouseMove(s, 4, s.height - 4)
        tryVerify(() => !lens._moving(lens._hx) && !lens._moving(lens._hy), 3000)   // settled back to rest
        compare(b.scale, 1)
        verify(lens.awake)                         // a resting glass control keeps its (static) lens
    }

    // The piece sinks under the finger and the light gathers there; it comes back when let go.
    function test_press_sinks_and_lights() {
        setGlass(true)
        const s = makeScene()
        const b = s.accent
        const lens = lensOf(b)
        mouseMove(b, b.width / 3, b.height / 2)
        mousePress(b, b.width / 3, b.height / 2)
        tryVerify(() => b.scale < 0.99, 2000)
        verify(b.scale > 0.85)
        tryVerify(() => findChild(b, "buttonRelief").press > 0.9)
        const fx = findChild(b, "glassLensEffect")
        tryVerify(() => lens._press > 0.5)
        if (Qt.platform.pluginName !== "offscreen")
            tryVerify(() => fx.glow > 0.5 * Theme.g5.pressLight)
        mouseRelease(b, b.width / 3, b.height / 2)
        tryVerify(() => fx.glow < 0.01 * Theme.g5.pressLight + 0.001, 2000)
        tryVerify(() => b.scale > 0.99, 2000)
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
        verify(!lens.moves)
        mouseMove(b, b.width / 2, b.height / 2)
        mousePress(b, b.width / 2, b.height / 2)
        wait(50)
        // Without Glass / in Modo rendimiento: no lens. With Reducir movimiento or in the
        // background the resting glass stays (static, like GlassSurface), but nothing swells.
        compare(lens.awake, data.glass && data.pref !== "performanceMode")
        if (lens.awake)
            compare(findChild(b, "glassLensEffect").halfSize.height, b.height / 2)
        else
            compare(findChild(b, "glassLensEffect"), null)
        verify(b.scale < 1)                       // LibraryButton's settle, as before
        mouseRelease(b, b.width / 2, b.height / 2)
        mouseMove(s.card, s.card.width / 2, s.card.width / 3)
        wait(50)
        verify(!lensOf(s.card).awake)
    }

    // Window lost mid-hover: the swell drops at once; the resting glass stays.
    function test_background_drops_the_swell() {
        setGlass(true)
        const s = makeScene()
        const lens = lensOf(s.plain)
        mouseMove(s.plain, s.plain.width / 2, s.plain.height / 2)
        tryVerify(() => lens._hx > 0.5)
        Theme.windowFocused = false
        compare(lens._x, 0)
        verify(lens.awake)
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
