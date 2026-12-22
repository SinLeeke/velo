import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/library" as Lib

// G3: Glass that reads as glass (clean corners, chrome material, Glass controls), the top bar's
// search box centered on the window, the pinned header flush with the page, and the hover play
// disc of sidebar rows, cards and Inicio shortcuts. Also saves 1440 px captures (dark/light,
// with and without Glass) to %TEMP%/velo-g3-*.png.
TestCase {
    id: test
    name: "G3Glass"
    when: windowShown
    visible: true
    width: 1440
    height: 900

    readonly property url blurArt: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png")
    readonly property url coverArt: Qt.resolvedUrl("../../mock/assets/cover_teal.png")

    Component {
        id: libraryComponent
        Views.Library { width: test.width; height: test.height }
    }
    Component {
        id: chipComponent
        Lib.LibraryChip { text: "Playlists" }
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
        Theme.reduceMotion = true
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = false
        Theme.palette = "lavanda"
        Backend.Player.hasSession = true
        Backend.Player.canControl = true
        Backend.Player.isPlaying = false
        Backend.Player.contextUri = ""
        Backend.Player.blurUrl = blurArt
        Backend.Player.coverUrl = coverArt
        Backend.Player.title = "Midnight City"
        Backend.Player.artist = "M83"
        Backend.Library.lastPlayedContext = ""
    }
    function cleanup() {
        Backend.Settings.glassEnabled = false
        Theme.glass.settingEnabled = false
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.mode = "system"
        Theme.palette = "velo"
        Backend.Player.contextUri = ""
        Backend.Player.isPlaying = false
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

    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-g3-" + name + ".png")
    }

    function test_capture_data() {
        return [
            { tag: "oscuro-glass", mode: "dark", glass: true },
            { tag: "claro-glass", mode: "light", glass: true },
            { tag: "oscuro-plano", mode: "dark", glass: false },
            { tag: "claro-plano", mode: "light", glass: false }
        ]
    }
    function test_capture(data) {
        Theme.mode = data.mode
        setGlass(data.glass)
        const lib = makeLibrary()
        wait(1800)
        // Hover a sidebar row and a shelf card so the Glass controls and play discs show.
        const row = findChild(lib, "sidebarEntry1")
        if (row) mouseMove(row, row.width / 2, row.height / 2)
        wait(300)
        capture(lib, data.tag)
        lib.syncActiveScroller()
        const scroller = lib.activeScroller
        verify(scroller)
        scroller.contentY = scroller.originY + Theme.glass.scrollHeaderThreshold + 120
        wait(400)
        capture(lib, data.tag + "-scroll")
    }

    // A: the cover bloom behind the chrome never shows outside its rounded corners.
    function test_chrome_corners_are_clean() {
        Theme.mode = "dark"
        setGlass(true)
        const lib = makeLibrary()
        const side = findChild(lib, "sidebarGlassSurface")
        const bar = findChild(lib, "playerBarGlassSurface")
        compare(side.material, "chrome")
        compare(bar.material, "chrome")
        tryVerify(() => side.overLava)     // G5a-4: tint over the live lava lamp
        wait(600)
        const img = grabImage(lib)
        const p = side.mapToItem(lib, 0, 0)
        // Just inside the bounding box but outside the radius (top-left and bottom-left corners)
        // against the plain window ground a little further out: same colour, no cover pixels.
        const ground = img.pixel(1, Math.round(p.y + side.height / 2))
        for (const pt of [[p.x + 1, p.y + 1], [p.x + 1, p.y + side.height - 2]]) {
            const c = img.pixel(Math.round(pt[0]), Math.round(pt[1]))
            verify(Math.abs(c.r - ground.r) + Math.abs(c.g - ground.g) + Math.abs(c.b - ground.b) < 0.12,
                   "corner " + pt + " " + c + " vs ground " + ground)
        }
    }

    // A: Glass controls change look (frost + light catch) and stand down without Glass or in Modo rendimiento.
    function test_glass_controls() {
        setGlass(true)
        const chip = createTemporaryObject(chipComponent, test)
        // One body, two finishes (ButtonBody): a lens with Glass, a satin piece without it, and a
        // plain bordered pill in Modo rendimiento.
        const relief = () => findChild(chip, "buttonRelief")
        compare(relief().glass, 1)
        Theme.performanceMode = true
        verify(!Theme.g3.glass)
        tryVerify(() => relief() === null)
        Theme.performanceMode = false
        setGlass(false)
        tryVerify(() => relief() !== null && relief().glass === 0)
    }

    // B: the search box is centered on the window, whatever the page or the sidebar's width.
    function test_search_centered_on_window() {
        const lib = makeLibrary()
        const box = lib.searchBox
        verify(Math.abs(box.x + box.width / 2 - lib.width / 2) <= 1)
        const before = Qt.rect(box.x, box.y, box.width, box.height)
        lib.sidebarDragWidth = Theme.size.sidebarMin
        wait(0)
        compare(box.x, before.x)
        compare(box.width, before.width)
        lib.sidebarDragWidth = -1
        lib.navigate("albums", "", "")
        tryCompare(lib, "pageKind", "albums")
        compare(box.x, before.x)
        compare(box.width, before.width)
    }

    // B: the pinned header is flush with the scroller's clip and its title with the page's edge.
    function test_pinned_header_flush() {
        setGlass(true)
        const lib = makeLibrary()
        wait(600)
        lib.navigate("liked", "", "")        // G5a-4: Inicio pins nothing
        tryCompare(lib, "pageKind", "liked")
        wait(600)
        lib.syncActiveScroller()
        const scroller = lib.activeScroller
        scroller.contentHeight = Math.max(scroller.contentHeight, scroller.height * 4)
        scroller.contentY = scroller.originY + Theme.glass.scrollHeaderThreshold + 120
        tryCompare(lib, "scrollHeaderPinned", true)
        const header = findChild(lib, "pageScrollHeader")
        const p = scroller.mapToItem(lib, 0, 0)
        compare(header.x, p.x)
        compare(header.y, p.y)
        compare(header.width, scroller.width)
        const title = findChild(header, "pageScrollHeaderTitle")
        const page = lib.currentPageItem.mapToItem(lib, 0, 0)
        verify(Math.abs(title.mapToItem(lib, 0, 0).x - (page.x > p.x ? page.x : p.x + Theme.space.lg)) <= 1)
    }

    // C: hovering a sidebar row shows its play disc; it plays the row's context, or pauses it.
    function test_sidebar_hover_play() {
        const lib = makeLibrary()
        tryVerify(() => findChild(lib, "sidebarEntry1") !== null)
        let row = null, index = 0
        for (; index < 12; ++index) {
            row = findChild(lib, "sidebarEntry" + index)
            if (row && !row.isDj && row.uri !== "") break
        }
        verify(row && row.uri !== "", "a sidebar row with a uri")
        const disc = findChild(row, "sidebarHoverPlay")
        verify(disc, "disc in the row")
        compare(disc.opacity, 0)
        mouseMove(row, row.width / 2, row.height / 2)
        tryCompare(disc, "opacity", 1)   // Reducir movimiento: no slide, it just appears
        verify(disc.visible && disc.enabled, "disc " + disc.visible + " " + disc.enabled + " " + disc.shown)
        mouseClick(disc)
        compare(Backend.Library.lastPlayedContext, row.uri)
        Backend.Player.contextUri = row.uri
        Backend.Player.isPlaying = true
        compare(disc.text, qsTr("Pausar"))
        mouseClick(disc)
        compare(Backend.Player.isPlaying, false)
    }

    // C: Inicio's shortcuts get the same disc.
    function test_quick_tile_hover_play() {
        const lib = makeLibrary()
        const tile = findChild(lib, "homeQuickTile0")
        verify(tile)
        tryVerify(() => tile.visible && tile.width > 0)
        const disc = findChild(tile, "homeQuickPlay")
        mouseMove(tile, tile.width / 4, tile.height / 2)
        tryCompare(disc, "opacity", 1)
        mouseClick(disc)
        compare(Backend.Library.lastPlayedContext, tile.uri)
    }
}
