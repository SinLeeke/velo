import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../components"
import "../../components/library"
import "../../components/nowplaying"
import "../../theme"
import "../../views" as Views

TestCase {
    id: test
    name: "A1Motion"
    when: windowShown
    visible: true
    width: 1100
    height: 760

    Component { id: menuComponent; LibraryMenu { seedUri: "spotify:track:test" } }
    Component { id: toastComponent; Toast {} }
    Component { id: libraryComponent; Views.Library { width: test.width; height: test.height } }
    Component { id: discComponent; PlayDisc { playing: true } }
    Component { id: visualizerComponent; VisualizerBand { gain: 0.75 } }

    property var savedState

    function init() {
        savedState = [Theme.reduceMotion, Theme.performanceMode, Theme.pauseInBackground,
                      Theme.windowFocused, Theme.playing, Backend.Player.isPlaying]
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.pauseInBackground = false
        Backend.Player.isPlaying = false
    }

    function cleanup() {
        Theme.reduceMotion = savedState[0]
        Theme.performanceMode = savedState[1]
        Theme.pauseInBackground = savedState[2]
        Theme.windowFocused = savedState[3]
        Theme.playing = savedState[4]
        Backend.Player.isPlaying = savedState[5]
    }

    function test_menu_entrance_when_paused() {
        const menu = createTemporaryObject(menuComponent, test)
        menu.popup(test, 20, 60)
        verify(menu.opened)
        verify(menu.entrance.running)
        menu.close()
    }

    function test_cache_evicts_after_last_entrance() {
        const lib = createTemporaryObject(libraryComponent, test)
        for (const kind of ["search", "artist", "albums", "artists", "profile", "liked", "settings"]) {
            lib.navigate(kind, "", "")
            tryCompare(lib, "pageKind", kind)
        }
        verify(lib.pageCache.search)
        tryVerify(() => !("search" in lib.pageCache))   // oldest family goes after the entrance
        verify(lib.pageCache.home)                        // Home is the root of history: never evicted
        compare(Object.keys(lib.pageCache).length, 7)
        lib.goBack()
        tryCompare(lib, "currentPageItem", lib.pageCache.tracks)
    }

    function test_halo_stops_in_performance_mode_and_background() {
        Theme.playing = true
        Theme.windowFocused = true
        const disc = createTemporaryObject(discComponent, test)
        verify(disc.haloOn)
        Theme.performanceMode = true
        verify(!disc.haloOn)
        Theme.performanceMode = false
        Theme.pauseInBackground = true
        Theme.windowFocused = false
        verify(!disc.haloOn)
    }

    function test_visualizer_reduces_gain_and_disables_interpolation() {
        const band = createTemporaryObject(visualizerComponent, test)
        verify(band.interpolate)
        compare(band.displayGain, band.gain)
        Theme.reduceMotion = true
        verify(!band.interpolate)
        fuzzyCompare(band.displayGain, 0.3, 0.001)
    }
}
