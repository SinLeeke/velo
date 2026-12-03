import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

// G5a-2: Inicio with Glass, at the size of the user's capture, nothing playing (as they tried
// it) and with a cover playing; a card pointed at so its glass play disc shows. With the windows
// platform it saves %TEMP%/velo-g5a2-<mode>-<state>.png. Also: the backdrop's ambient pools are
// there with Glass and gone without it.
TestCase {
    id: test
    name: "G5a2Captures"
    when: windowShown
    visible: true
    width: 1105
    height: 683

    readonly property url blurArt: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png")
    readonly property url coverArt: Qt.resolvedUrl("../../mock/assets/cover_teal.png")

    Component {
        id: libraryComponent
        Views.Library { width: test.width; height: test.height }
    }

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
        Theme.playing = false
        Theme.palette = "velo"
        Backend.Player.canControl = true
        Backend.Player.isPlaying = false
        Backend.Player.contextUri = ""
        Backend.Library.lastPlayedContext = ""
    }
    function cleanup() {
        setGlass(false)
        Theme.mode = "system"
        Backend.Player.hasSession = false
        Backend.Player.blurUrl = ""
    }
    function setGlass(on) {
        Backend.Settings.glassEnabled = on
        Theme.glass.settingEnabled = on
    }
    function makeLibrary(playing) {
        Backend.Player.hasSession = playing
        Backend.Player.blurUrl = playing ? blurArt : ""
        Backend.Player.coverUrl = playing ? coverArt : ""
        Backend.Player.title = playing ? "Midnight City" : ""
        Backend.Player.artist = playing ? "M83" : ""
        const lib = createTemporaryObject(libraryComponent, test)
        verify(lib)
        tryCompare(lib, "pageKind", "home")
        return lib
    }
    function pools(item) {
        const found = []
        const stack = [item]
        while (stack.length) {
            const it = stack.pop()
            if (it.objectName === "glassAmbientPool")
                found.push(it)
            for (let i = 0; it.children && i < it.children.length; ++i)
                stack.push(it.children[i])
        }
        return found
    }

    function test_ambient_pools() {
        setGlass(true)
        let lib = makeLibrary(false)
        const lit = () => pools(lib).filter(p => p.on && p.visible)
        compare(lit().length, 3)            // sidebar, page, player bar
        // G5a-3: each pool stays inside its footprint (no tint in the window margins).
        for (const p of lit()) {
            verify(p.x >= 0 && p.y >= 0, "pool at " + p.x + "," + p.y)
            verify(p.x + p.width <= lib.width + 0.5 && p.y + p.height <= lib.height + 0.5)
        }
        // Luminance bounded: dark pools stay darker than ambientLum.
        Theme.mode = "dark"
        for (const p of lit())
            verify(Theme.g5.relLum(p.tone) <= Theme.g5.ambientLum + 1e-4, "pool " + p.tone)
        Theme.mode = "light"
        for (const p of lit())
            verify(Theme.g5.relLum(p.tone) >= Theme.g5.ambientLum - 1e-4, "pool " + p.tone)
        setGlass(false)
        compare(lit().length, 0)
    }

    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-g5a2-" + name + ".png")
    }
    function test_captures_data() {
        return [{ tag: "oscuro-quieto", mode: "dark", playing: false },
                { tag: "claro-quieto", mode: "light", playing: false },
                { tag: "oscuro-sonando", mode: "dark", playing: true },
                { tag: "claro-sonando", mode: "light", playing: true }]
    }
    function test_captures(data) {
        if (Qt.platform.pluginName !== "windows")
            skip("Glass shaders draw only with the windows platform")
        Theme.mode = data.mode
        setGlass(true)
        const lib = makeLibrary(data.playing)
        wait(1800)
        capture(lib, data.tag)
        // Point at the second card of the first shelf: its glass play disc comes in.
        const arts = []
        const stack = [lib]
        while (stack.length) {
            const it = stack.pop()
            if (it.objectName === "mediaCardArt" && it.visible)
                arts.push(it)
            for (let i = 0; it.children && i < it.children.length; ++i)
                stack.push(it.children[i])
        }
        if (arts.length > 1) {
            arts.sort((a, b) => a.mapToItem(lib, 0, 0).x - b.mapToItem(lib, 0, 0).x)
            const art = arts[1]
            mouseMove(art, art.width * 0.5, art.height * 0.5)
            wait(900)
            capture(lib, data.tag + "-hover")
        }
    }
}
