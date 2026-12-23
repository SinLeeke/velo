import QtQuick
import QtTest
import "../../theme"
import "../../components"
import "../../components/library"
import "../../components/skeleton"

// F1: color presets, button scale and press spring, busy state, skeletons with one shared clock.
TestCase {
    id: test
    name: "F1"
    when: windowShown
    visible: true
    width: 900
    height: 600

    LibraryButton { id: button; x: 40; y: 40; text: qsTr("Guardar") }
    LibraryPlayButton { id: play; x: 240; y: 40; text: qsTr("Reproducir") }
    IconButton { id: icon; x: 320; y: 40; text: qsTr("Aleatorio") }
    LibraryChip { id: chip; x: 400; y: 40; text: qsTr("Álbumes") }
    SignalSpy { id: clicks; target: button; signalName: "clicked" }
    Component {
        id: plates
        Column {
            y: 200
            Skeleton { width: 200; height: 40 }
            SkeletonText { width: 200; lines: 2 }
            SkeletonRow { width: 600 }
        }
    }
    Component { id: label; LibraryLabel { text: qsTr("Canción") } }

    function init() {
        Theme.palette = "velo"; Theme.mode = "dark"; Theme.zoom = 1
        Theme.performanceMode = false; Theme.reduceMotion = false
        Theme.windowVisible = true; Theme.windowFocused = true
        button.busy = false; clicks.clear()
    }
    function cleanup() {
        Theme.palette = "velo"; Theme.zoom = 1
        Theme.performanceMode = false; Theme.reduceMotion = false; Theme.windowFocused = true
    }

    // The colours come out of the preset's trio (tst_ColorWorld, check_contrast.py).
    function test_presets_switch() {
        const dark = String(Theme.accent)
        verify(Theme.bg.hslLightness < 0.08)
        Theme.mode = "light"
        const velo = String(Theme.accent)
        verify(velo !== dark && Theme.surface1.hslLightness > 0.96)
        Theme.palette = "cobalto"
        verify(String(Theme.accent) !== velo)
        compare(Theme.accentSoft.a, 0.10, "accentSoft follows the preset accent")
        Theme.palette = "nope"
        compare(String(Theme.accent), velo, "unknown preset falls back to velo")
        for (const name of Theme.palettes) verify(Theme.paletteLabels[name] !== undefined, name)
    }

    function test_sizes_keep_hit_target_and_old_defaults() {
        compare(button.implicitHeight, Theme.size.titleBar)
        compare(play.implicitWidth, Theme.size.iconButton)
        compare(icon.implicitWidth, Theme.size.iconButton)
        for (const zoom of [0.75, 1, 1.5]) {
            Theme.zoom = zoom
            for (const s of ["sm", "md", "lg"]) {
                verify(Theme.button.height[s] >= Theme.size.minimumHitTarget, s + " at " + zoom)
                verify(Theme.button.play[s] >= Theme.size.minimumHitTarget, "play " + s + " at " + zoom)
            }
        }
        Theme.zoom = 1
        button.size = "lg"; compare(button.implicitHeight, Theme.button.height.lg)
        button.size = "md"
        play.size = "lg"; compare(play.width, Theme.button.play.lg); play.size = "sm"
    }

    function test_press_is_instant_and_springs_back() {
        for (const control of [button, play, icon, chip]) {
            mousePress(control)
            compare(control.scale, Theme.feel.pressScale, "instant press")
            mouseRelease(control)
            verify(control.scale < 1, "springs back, not a jump")
            tryCompare(control, "scale", 1, 2000)
        }
        Theme.performanceMode = true
        mousePress(button); mouseRelease(button)
        compare(button.scale, 1, "no spring without motion")
    }

    function test_busy_ignores_presses_and_keeps_width() {
        const width = button.width
        button.busy = true
        compare(button.enabled, false)
        compare(button.opacity, 1, "busy is not dimmed like disabled")
        mouseClick(button); compare(clicks.count, 0)
        compare(button.width, width)
        button.busy = false
        mouseClick(button); compare(clicks.count, 1)
    }

    function test_skeletons_share_one_clock_and_stop() {
        const before = Theme.skeleton.users
        const group = createTemporaryObject(plates, test)
        // Skeleton + 2 text lines + the row's plates.
        verify(Theme.skeleton.users >= before + 3)
        verify(Theme.skeleton.running)
        tryVerify(() => Theme.skeleton.phase > 0, 2000)
        const shine = group.children[0].children[0]
        tryVerify(() => shine.opacity > 0.5, 3000, "the sweep lights the plate")
        Theme.windowFocused = false
        verify(!Theme.skeleton.running); compare(Theme.skeleton.phase, 0)
        compare(shine.opacity, 0, "static block when the clock stops")
        Theme.windowFocused = true; verify(Theme.skeleton.running)
        Theme.reduceMotion = true; verify(!Theme.skeleton.running)
        Theme.reduceMotion = false; Theme.performanceMode = true; verify(!Theme.skeleton.running)
        Theme.performanceMode = false
        group.visible = false
        compare(Theme.skeleton.users, before)
        verify(!Theme.skeleton.running || before > 0)
        group.destroy(); wait(0)
        compare(Theme.skeleton.users, before)
    }

    function test_skeleton_measures_match_content() {
        const text = createTemporaryObject(label, test)
        const group = createTemporaryObject(plates, test)
        const lines = group.children[1]
        compare(lines.lineHeight, Math.ceil(text.implicitHeight))
        compare(group.children[2].height, Theme.size.trackRow)
        group.children[2].compact = true
        compare(group.children[2].height, Theme.trackList.compactRow)
    }
}
