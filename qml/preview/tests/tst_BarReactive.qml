import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"
import "../../components/library/barviz"
import "../../components/library/barviz/barmodes.js" as BarModes

// The player bar's reactives: one list of modes, a clock that only runs with the music, and a
// light that keeps to its rail.
TestCase {
    id: test
    name: "BarReactive"
    when: windowShown
    visible: true
    width: 1000
    height: 700

    Component { id: light; BarReactive { width: 920; height: 86; radius: 28 } }
    Component { id: pickers; BarModePicker { width: 520 } }
    Component { id: settings; SettingsPage { width: 1000; height: 700 } }

    function init() {
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        play(true)
    }
    function cleanup() { play(false) }
    function play(on) {
        Theme.playing = on
        Backend.Player.isPlaying = on
        Backend.Visualizer.running = on
    }
    function clock(item) { return findChild(item, "barReactiveClock") }

    function test_modes() {
        compare(BarModes.modes, ["off", "bars", "wave", "liquid", "aurora", "comet"])
        const seen = {}
        let mode = "off"
        for (let i = 0; i < BarModes.modes.length; ++i) {
            verify(!seen[mode])
            seen[mode] = true
            verify(BarModes.label(mode) !== "")
            mode = BarModes.next(mode)
        }
        compare(mode, "off")
        compare(BarModes.known("nebula"), "off")
        compare(BarModes.next("nebula"), "bars")
    }

    function test_every_mode_draws_and_moves_data() { return BarModes.modes.slice(1).map(mode => ({ tag: mode, mode: mode })) }
    function test_every_mode_draws_and_moves(data) {
        const item = createTemporaryObject(light, test, { mode: data.mode, progress: 0.4 })
        verify(item.shown)
        verify(clock(item).running)
        tryVerify(() => item.still === 0, 3000)
        const at = item.flow.x
        tryVerify(() => item.flow.x > at)
        fuzzyCompare(item.thumb, 0.4, 0.001)
    }

    function test_off_and_hidden_cost_nothing() {
        const item = createTemporaryObject(light, test, { mode: "off" })
        verify(!item.shown)
        verify(!clock(item).running)
        item.mode = "nebula"
        verify(!item.shown)
        item.mode = "comet"
        tryVerify(() => clock(item).running)
        item.visible = false
        tryVerify(() => !item.shown && !clock(item).running)
        item.visible = true
        tryVerify(() => clock(item).running)
        item.active = false
        tryVerify(() => !item.shown && !clock(item).running)
    }

    function test_pause_settles_and_sleeps() {
        const item = createTemporaryObject(light, test, { mode: "liquid", progress: 0.2 })
        tryVerify(() => item.still === 0, 3000)
        play(false)
        verify(clock(item).running)                    // it comes to rest, not to a halt
        verify(item.still < 1)
        tryVerify(() => !clock(item).running, 4000)
        compare(item.still, 1)
        verify(item.shown)                             // and stays as a still
        item.progress = 0.7                            // that follows the thumb without a clock
        compare(item.thumb, 0.7)
        verify(!clock(item).running)
        play(true)
        tryVerify(() => item.still === 0, 3000)
    }

    function test_quiet_modes_show_a_still_data() { return [{ tag: "reduce", reduce: true }, { tag: "performance", reduce: false }] }
    function test_quiet_modes_show_a_still(data) {
        if (data.reduce) Theme.reduceMotion = true
        else Theme.performanceMode = true
        const item = createTemporaryObject(light, test, { mode: "aurora", progress: 0.5 })
        verify(item.shown)
        wait(120)
        verify(!clock(item).running)
        compare(item.still, 1)
        item.mode = "wave"                             // and changes at once
        compare(item.mix, 1)
        compare(item.backMode, "off")
    }

    function test_swap_crosses() {
        const item = createTemporaryObject(light, test, { mode: "bars" })
        tryCompare(item, "mix", 1)
        item.mode = "wave"
        compare(item.frontMode, "wave")
        compare(item.backMode, "bars")
        tryVerify(() => item.mix > 0 && item.mix < 1)
        tryCompare(item, "backMode", "off")
        compare(item.mix, 1)
        item.mode = "off"
        tryVerify(() => !item.shown)
    }

    function test_jump_glides() {
        const item = createTemporaryObject(light, test, { mode: "comet", progress: 0.1 })
        tryVerify(() => item.still === 0, 3000)
        item.progress = 0.8
        verify(item.thumb < 0.8)
        tryVerify(() => item.thumb === 0.8, 3000)
    }

    function test_picker_shows_every_name_whole_data() { return [{ tag: "wide", w: 640 }, { tag: "narrow", w: 320 }, { tag: "tiny", w: 170 }] }
    function test_picker_shows_every_name_whole(data) {
        const picker = createTemporaryObject(pickers, test, { width: data.w, current: "wave" })
        let last = -1
        for (const mode of BarModes.modes) {
            const tile = findChild(picker, "barMode" + BarModes.tag(mode))
            verify(tile, mode)
            compare(tile.text, BarModes.label(mode))
            verify(tile.x >= 0 && tile.x + tile.width <= picker.width)
            verify(tile.contentItem.children[0].implicitWidth <= tile.width - 2 * Theme.space.md - Theme.icon.sm)
            compare(tile.Accessible.checked, mode === "wave")
            compare(findChild(tile, "barReactiveClock").running, false)     // stills until pointed at
            last = tile.y
        }
        verify(last > 0)
    }
    function test_picker_picks() {
        const picker = createTemporaryObject(pickers, test, { current: "off" })
        const spy = createTemporaryQmlObject("import QtTest; SignalSpy { signalName: 'activated' }", test)
        spy.target = picker
        const tile = findChild(picker, "barModeComet")
        mouseClick(tile)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "comet")
        findChild(picker, "barModeBars").forceActiveFocus(Qt.TabFocusReason)
        verify(findChild(findChild(picker, "barModeBars"), "barReactiveClock").running)
        keyClick(Qt.Key_Right)
        verify(findChild(picker, "barModeWave").activeFocus)
        keyClick(Qt.Key_Return)
        compare(spy.count, 2)
        compare(spy.signalArguments[1][0], "wave")
    }
    function test_settings_row_writes_the_mode() {
        const before = Backend.Settings.playerBarVisualizer
        const page = createTemporaryObject(settings, test)
        const picker = findChild(page, "barModePicker")
        verify(picker)
        picker.activated("aurora")
        compare(Backend.Settings.playerBarVisualizer, "aurora")
        compare(picker.chosen, "aurora")
        Backend.Settings.playerBarVisualizer = before
    }
}
