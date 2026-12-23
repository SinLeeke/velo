import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

// G5a-4: the lava lamp behind the window (one continuous picture: it follows every resize, its
// time runs on the render thread and stops while paused / without motion / in the background),
// the shortcuts' play disc on their thumbnail, and Inicio pinning no greeting card. With the
// windows platform it saves %TEMP%/velo-g5a4-*.png.
TestCase {
    id: test
    name: "G5a4"
    when: windowShown
    visible: true
    width: 1100
    height: 683

    Component { id: libraryComponent; Views.Library { width: test.width; height: test.height } }
    Component { id: nowPlayingComponent; Views.NowPlaying { width: test.width; height: test.height; ownsCredits: false } }

    readonly property var songs: [
        { title: "Midnight City", veilDark: "#14323D", veilLight: "#D7E8EE", inkDark: "#FFFFFF", inkLight: "#000000", base: "#2E6F86", glow: "#7CC9E6", colors: ["#2E6F86", "#7CC9E6", "#B6A27A", "#14323D"] },
        { title: "Sunset Lover", veilDark: "#3A1410", veilLight: "#F6DCCB", inkDark: "#FFFFFF", inkLight: "#000000", base: "#C2452D", glow: "#F0A040", colors: ["#C2452D", "#F0A040", "#7A2E5C", "#E8C27A"] }
    ]

    function init() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Settings.performanceMode = false
        Backend.Settings.coverBlur = true
        Backend.Settings.tintUi = false
        Backend.Settings.mascotEnabled = false
        Theme.glass.managedByWindow = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.palette = "velo"
        Backend.Player.canControl = true
        Backend.Player.isPlaying = true
        Backend.Player.hasSession = true
        setGlass(true)
    }
    function cleanup() {
        setGlass(false)
        Theme.mode = "system"
        test.width = 1100
        test.height = 683
        Theme.cover.colors = []
    }
    function setGlass(on) {
        Backend.Settings.glassEnabled = on
        Theme.glass.settingEnabled = on
    }
    function makeLibrary() {
        const lib = createTemporaryObject(libraryComponent, test)
        verify(lib)
        tryCompare(lib, "pageKind", "home")
        return lib
    }

    function test_lava_fills_the_window_after_resizes() {
        const lib = makeLibrary()
        const lava = findChild(lib, "glassLava")
        verify(lava.visible)
        for (const [w, h] of [[800, 600], [1240, 760], [905, 640]]) {
            test.width = w
            test.height = h
            wait(20)
            compare(lava.width, w)
            compare(lava.height, h)
            compare(lava.layer.textureSize, Qt.size(Math.ceil(w / Theme.g5.lavaScale), Math.ceil(h / Theme.g5.lavaScale)))
        }
        // The chrome over it draws its tint on the live lava: no stale capture to resize.
        const bar = findChild(lib, "playerBarGlassSurface")
        verify(bar.overLava)
        compare(bar.blurLoader.active, false)
    }

    function test_lava_moves_only_while_it_should() {
        const lib = makeLibrary()
        const lava = findChild(lib, "glassLava"), drift = findChild(lava, "glassLavaDrift")
        const still = () => !drift.running || drift.paused
        tryCompare(drift, "paused", false, 1000)
        verify(drift.running)
        Backend.Player.isPlaying = false
        verify(still())
        Backend.Player.isPlaying = true
        verify(!still())
        Theme.windowFocused = false
        verify(still())
        Theme.windowFocused = true
        Theme.reduceMotion = true
        verify(still())
        Theme.reduceMotion = false
        Theme.performanceMode = true
        compare(lava.visible, false)
    }

    function test_lava_tones_follow_the_cover() {
        const lib = makeLibrary()
        const lava = findChild(lib, "glassLava")
        const settled = () => Qt.colorEqual(Theme.light.a, Theme._p.lightA)
        Theme.setCoverPalette(songs[0])
        tryVerify(settled, 3000)
        const first = String(lava.c0)
        Theme.setCoverPalette(songs[1])
        tryVerify(() => settled() && String(lava.c0) !== first, 3000)
        Backend.Player.hasSession = false          // no music: the preset's two
        tryVerify(() => settled() && Qt.colorEqual(lava.c0, Theme.light.a) && Qt.colorEqual(lava.c1, Theme.light.b), 3000)
    }

    // Reacts to the music through one uniform (the smoothed bass), only with motion.
    function test_lava_breathes_with_the_bass() {
        const lib = makeLibrary()
        const lava = findChild(lib, "glassLava")
        Theme.v6.bass = 0.8
        verify(lava.pulse > 0.3)
        Theme.reduceMotion = true
        compare(lava.pulse, 0)
        Theme.reduceMotion = false
        Theme.v6.bass = 0
    }

    // Reproduciendo: the same lava, brighter (its bound comes from the cover's secondary ink).
    function test_now_playing_lava_keeps_the_ink_readable_data() {
        return [{ tag: "oscuro", mode: "dark" }, { tag: "claro", mode: "light" }]
    }
    function test_now_playing_lava_keeps_the_ink_readable(data) {
        Theme.mode = data.mode
        Theme.setCoverPalette(songs[0])            // the inks of this mode, as Main.qml does
        Backend.Player.durationMs = 200000
        const np = createTemporaryObject(nowPlayingComponent, test)
        const lava = findChild(np, "npLava")
        verify(lava && lava.visible)
        if (data.mode === "dark") verify(lava.lum > Theme.g5.ambientLum, "brighter than the Library: " + lava.lum)
        else verify(lava.lum < Theme.g5.ambientLum, "deeper than the Library: " + lava.lum)
        const ink = Theme.coverInkSecondary
        // Whatever the hue, the light under the room's text is held at this luminance.
        const y = lava.lum, v = y <= 0.0031308 ? y * 12.92 : 1.055 * Math.pow(y, 1 / 2.4) - 0.055
        for (const c of [Qt.rgba(v, v, v, 1)]) {
            const comp = Qt.rgba(ink.r * ink.a + c.r * (1 - ink.a), ink.g * ink.a + c.g * (1 - ink.a), ink.b * ink.a + c.b * (1 - ink.a), 1)
            const a = Theme.g5.relLum(comp) + 0.05, b = Theme.g5.relLum(c) + 0.05
            verify(Math.max(a, b) / Math.min(a, b) >= 4.5, "tone " + c + " ratio " + Math.max(a, b) / Math.min(a, b))
        }
        compare(findChild(np, "npBackground").visible, false)
    }

    function test_shortcut_disc_on_its_thumbnail() {
        const lib = makeLibrary()
        const tile = findChild(lib, "homeQuickTile0")
        verify(tile)
        mouseMove(tile, tile.width - 10, tile.height / 2)
        const disc = findChild(tile, "homeQuickPlay")
        tryCompare(disc, "shown", true)
        verify(disc.x >= 0 && disc.x + disc.width <= Theme.home.quickTile, "disc x " + disc.x)
    }

    function test_home_pins_no_greeting() {
        const lib = makeLibrary()
        tryVerify(() => lib.activeScroller !== null)
        lib.activeScroller.contentY = 600
        wait(100)
        compare(lib.scrollHeaderPinned, false)
    }

    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-g5a4-" + name + ".png")
    }
    function test_captures_data() {
        return [{ tag: "oscuro", mode: "dark" }, { tag: "claro", mode: "light" }]
    }
    function test_captures(data) {
        if (Qt.platform.pluginName !== "windows")
            skip("shaders draw only with the windows platform")
        Theme.mode = data.mode
        test.width = 1100; test.height = 683
        const lib = makeLibrary()
        tryVerify(() => lib.activeScroller !== null)
        lib.activeScroller.contentY = 0
        for (let i = 0; i < songs.length; ++i) {
            Theme.cover.colors = songs[i].colors
            Backend.Player.title = songs[i].title
            wait(Theme.g5.lavaBlend + 400)
            capture(lib, "lava-" + data.tag + "-cancion" + (i + 1))
        }
        // After resizes (the old patch came back here), then at 800 px scrolled.
        test.width = 1100; test.height = 683; wait(50)
        test.width = 860; wait(50)
        test.width = 1100; wait(400)
        capture(lib, "inicio-1100-" + data.tag + "-redimensionado")
        test.width = 800; wait(400)
        capture(lib, "inicio-800-" + data.tag)
        lib.activeScroller.contentY = 420
        wait(400)
        capture(lib, "inicio-800-" + data.tag + "-scroll")
        lib.activeScroller.contentY = 0
        wait(200)
        const tile = findChild(lib, "homeQuickTile0")
        mouseMove(tile, tile.width - 10, tile.height / 2)
        wait(700)
        capture(lib, "inicio-800-" + data.tag + "-acceso-hover")
        // Reproduciendo, with each song, the bass up.
        test.width = 1100
        Backend.Player.durationMs = 200000
        const np = createTemporaryObject(nowPlayingComponent, test)
        for (let i = 0; i < songs.length; ++i) {
            Theme.cover.colors = songs[i].colors
            Backend.Player.title = songs[i].title
            Theme.v6.bass = i === 0 ? 0 : 0.8
            wait(Theme.g5.lavaBlend + 600)
            capture(np, "lava-reproduciendo-" + data.tag + "-cancion" + (i + 1) + (i === 0 ? "" : "-graves"))
        }
        Theme.v6.bass = 0
    }
}
