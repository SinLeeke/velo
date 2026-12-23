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
    // G5a-4: the ambient is now one lava lamp behind the whole window (see tst_G5a4).
    function test_ambient_lava() {
        setGlass(true)
        const lib = makeLibrary(false)
        const lava = findChild(lib, "glassLava")
        verify(lava && lava.visible)
        Theme.mode = "dark"
        // The shader holds the light at this bound under the page (check_contrast.py solves the
        // inks against it); behind the glass of the frame it may burn more.
        compare(lava.lum, Theme.light.page)
        verify(lava.pageRect.width > 0 && lava.open > lava.lum)
        Theme.mode = "light"
        compare(lava.lum, Theme.light.page)
        verify(lava.open < lava.lum)
        // Without Glass the same light stays, still; Modo rendimiento paints the plain ground.
        setGlass(false)
        verify(lava.visible && !lava.moving)
        Theme.performanceMode = true
        compare(lava.visible, false)
        Theme.performanceMode = false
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
