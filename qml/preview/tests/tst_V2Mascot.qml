import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/library" as LibraryComponents
import "../../components/mascot"

// V2: Veli, the in-window mascot. Off = Loader inactive (nothing runs); reacts to the mock
// backend; drag → grabbed → fall → land; Reducir movimiento never moves her; minimized = stopped.
TestCase {
    id: test
    name: "V2Mascot"
    when: windowShown
    visible: true
    width: 900
    height: 600

    Component { id: libraryComponent; Views.Library { width: test.width; height: test.height } }
    Component { id: mascotComponent; Mascot { width: test.width; height: test.height; floorY: 500; ceilingY: 40 } }
    Component { id: settingsComponent; LibraryComponents.SettingsPage { width: test.width; height: test.height } }

    function init() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Backend.Player.isPlaying = true
        Backend.Player.djActive = false
        Backend.Player.djSpeaking = false
        Backend.Actions.djRequestState = ""
        Backend.Lyrics.status = "none"          // the song itself is tst_VeliSong's
        Backend.Settings.mascotEnabled = false
    }
    function cleanup() {
        Backend.Lyrics.status = "synced"
        Theme.reduceMotion = false
        Backend.Settings.mascotEnabled = false
        Backend.Actions.djRequestState = ""
        Backend.Player.djActive = false
        Backend.Player.djSpeaking = false
    }
    function mascotLoader(lib) {
        for (const child of lib.children)
            if (child instanceof Loader && String(child.source).indexOf("Mascot.qml") >= 0) return child
        return null
    }
    function makeMascot() {
        const m = createTemporaryObject(mascotComponent, test)
        verify(m)
        m.oneShot = ""     // skip the opening wave
        return m
    }

    function test_off_by_default_and_loader_inactive() {
        const lib = createTemporaryObject(libraryComponent, test)
        verify(lib)
        const loader = mascotLoader(lib)
        verify(loader)
        verify(!loader.active)
        compare(loader.item, null)
        Backend.Settings.mascotEnabled = true
        tryVerify(() => loader.item !== null)
        verify(loader.item.tick.running)
        verify(loader.item.floorY > 0 && loader.item.floorY < lib.height)   // on the player bar
        Backend.Settings.mascotEnabled = false
        tryVerify(() => loader.item === null)
    }

    // The queue is docked over the right side: she hops to its left edge instead of hiding behind it.
    function test_the_queue_never_covers_her() {
        const lib = createTemporaryObject(libraryComponent, test)
        Backend.Settings.mascotEnabled = true
        const loader = mascotLoader(lib)
        tryVerify(() => loader.item !== null && loader.item.placed)
        const m = loader.item, veli = findChild(m, "veli")
        m.oneShot = ""
        veli.x = m.maxX
        lib.queueInset = 340
        const edge = () => m.mapToItem(lib, veli.x + veli.width, 0).x
        tryVerify(() => m.physical === "" && edge() <= lib.width - 340, 3000)
        lib.queueInset = 0
        Theme.reduceMotion = true
        veli.x = m.maxX
        lib.queueInset = 340
        verify(edge() <= lib.width - 340)      // Reducir movimiento: at once
        lib.queueInset = 0
    }

    function test_settings_toggle_updates_mascot_enabled() {
        const page = createTemporaryObject(settingsComponent, test)
        verify(page)
        const toggle = findChild(page.sectionItem("appearance"), "mascotEnabledToggle")
        verify(toggle)
        toggle.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(toggle, "activeFocus", true)
        compare(toggle.checked, false)
        keyClick(Qt.Key_Space)
        compare(Backend.Settings.mascotEnabled, true)
        keyClick(Qt.Key_Space)
        compare(Backend.Settings.mascotEnabled, false)
    }

    function test_states_follow_the_backend() {
        const m = makeMascot()
        compare(m.pose, "listen")
        Backend.Actions.djRequestState = "buscando"
        compare(m.pose, "think")
        Backend.Actions.djRequestState = "sonando"
        compare(m.pose, "celebrate")
        m.oneShot = ""
        Backend.Player.djActive = true
        Backend.Player.djSpeaking = true
        compare(m.pose, "talk")
        Backend.Player.djSpeaking = false
        Backend.Player.djActive = false
        Backend.Player.trackUri = Backend.Player.trackUri + "x"
        compare(m.pose, "surprise")
        tryCompare(m, "oneShot", "", 3000)      // one-shots end by themselves
        Backend.Actions.djRequestState = "error"
        compare(m.pose, "sad")
        m.oneShot = ""
        Backend.Player.liked = false
        Backend.Player.liked = true
        compare(m.pose, "celebrate")
        m.oneShot = ""
        Backend.Player.isPlaying = false
        compare(m.pose, "idle")
    }

    function test_drag_grab_fall_land() {
        const m = makeMascot()
        const hit = findChild(m, "veliHit")
        verify(hit)
        const y0 = m.veli.y
        compare(y0, m.restY)
        mousePress(hit, hit.width / 2, hit.height / 2)
        compare(m.pose, "grabbed")
        verify(!m.veli.Accessible.ignored)
        mouseMove(hit, hit.width / 2 + 10, hit.height / 2 - 80)
        mouseMove(hit, hit.width / 2 + 20, hit.height / 2 - 200)
        verify(m.veli.y < y0 - 100)
        verify(m.veli.y >= m.ceilingY)
        mouseRelease(hit, hit.width / 2 + 20, hit.height / 2 - 200)
        compare(m.pose, "fall")
        verify(m.falling.running)
        tryCompare(m, "pose", "land", 3000)
        compare(m.veli.y, m.restY)
        tryVerify(() => m.pose !== "land", 3000)
    }

    function test_click_chirps() {
        const m = makeMascot()
        Backend.Player.isPlaying = false
        mouseClick(findChild(m, "veliHit"))
        compare(m.pose, "chirp")
    }

    function test_reduced_motion_never_moves() {
        Theme.reduceMotion = true
        const m = makeMascot()
        const x0 = m.veli.x
        m.walkTo(x0 + 200)
        compare(m.veli.x, x0)
        verify(!m.walker.running)
        m.flyHop()
        compare(m.physical, "")
        const hit = findChild(m, "veliHit")
        mousePress(hit, hit.width / 2, hit.height / 2)
        mouseMove(hit, hit.width / 2, hit.height / 2 - 150)
        mouseRelease(hit, hit.width / 2, hit.height / 2 - 150)
        verify(!m.falling.running)
        compare(m.veli.y, m.restY)
        compare(m.pose, "land")
        compare(m.frame, 0)
        verify(m.tick.running)              // only to hold the pose
        tryCompare(m, "oneShot", "", 3000)
        verify(!m.tick.running)             // then zero timers
    }

    function test_minimized_or_performance_stops_everything() {
        const m = makeMascot()
        verify(m.tick.running)
        m.walkTo(m.veli.x - 200)
        verify(m.walker.running)
        Theme.windowVisible = false
        verify(!m.tick.running)
        verify(!m.walker.running)
        compare(m.veli.y, m.restY)
        Theme.windowVisible = true
        verify(m.tick.running)
        Theme.performanceMode = true
        verify(!m.tick.running)
        compare(m.pose, "idle")
        Theme.performanceMode = false
    }
}
