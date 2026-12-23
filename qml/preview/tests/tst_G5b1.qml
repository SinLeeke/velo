import QtQuick
import QtQuick.Controls.Basic
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components"
import "../../components/controls"
import "../../components/library"
import "../../components/nowplaying"

TestCase {
    id: test
    name: "G5b1"
    when: windowShown
    visible: true
    width: 850
    height: 670

    Component {
        id: controls
        Column {
            x: 60
            y: 60
            spacing: 12
            property alias primary: primary
            property alias icon: icon
            property alias play: play
            property alias slider: slider
            property alias toggle: toggle
            property alias segmented: segmented
            property alias tabs: tabs
            LibraryButton { id: primary; variant: "primary"; text: "Play" }
            IconButton { id: icon; variant: "glass"; text: "Icon" }
            LibraryPlayButton { id: play; text: "Play" }
            VToggle { id: toggle }
            VSlider { id: slider; value: 0.5 }
            VSegmented {
                id: segmented
                model: [{ value: "a", label: "A" }, { value: "b", label: "Long label" }]
                current: "a"
                onActivated: value => current = value
            }
            StageTabs { id: tabs; onTabSelected: tab => currentTab = tab }
        }
    }
    Component {
        id: menuComponent
        LibraryMenu {
            seedActions: false
            Action { text: "One" }
            Action { text: "Two" }
            Action { text: "Three" }
        }
    }
    Component { id: sortComponent; SortMenu {} }

    function init() {
        Theme.glass.managedByWindow = false
        Theme.glass.settingEnabled = true
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
    }
    function cleanup() {
        Theme.reduceMotion = false
        Theme.glass.settingEnabled = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.windowFocused = true
    }
    function test_buttons_data() {
        return [{ tag: "glass", awake: true, moves: true },
                { tag: "flat", pref: "settingEnabled", value: false, awake: false, moves: false },
                { tag: "contrast", pref: "forceHighContrast", value: true, awake: false, moves: false },
                { tag: "performance", pref: "performanceMode", value: true, awake: false, moves: false },
                { tag: "reduced", pref: "reduceMotion", value: true, awake: true, moves: false },
                { tag: "background", pref: "windowFocused", value: false, awake: true, moves: false }]
    }
    function test_buttons(data) {
        if (data.pref)
            (data.pref in Theme.glass ? Theme.glass : Theme)[data.pref] = data.value
        const scene = createTemporaryObject(controls, test)
        verify(scene)
        for (const control of [scene.primary, scene.icon, scene.play]) {
            const lens = findChild(control, "glassLens")
            verify(lens)
            compare(lens.awake, data.awake)
            compare(lens.moves, data.moves)
            if (data.moves) {
                mousePress(control)
                tryVerify(() => control.scale < 0.98)      // it sinks
                mouseRelease(control)
            }
        }
    }
    function test_held_knobs() {
        const scene = createTemporaryObject(controls, test)
        verify(scene)
        for (const [control, name] of [[scene.toggle, "toggleLens"], [scene.slider, "sliderLens"]]) {
            const lens = findChild(control, name)
            verify(lens)
            compare(lens.awake, false)
            mousePress(control)
            tryCompare(lens, "awake", true)
            tryVerify(() => lens.parent.scale > 1.4)
            mouseRelease(control)
            tryCompare(lens, "awake", false)
        }
    }
    function test_travel() {
        const scene = createTemporaryObject(controls, test)
        verify(scene)
        for (const [control, select] of [[scene.segmented, () => scene.segmented.pick(1)],
                                        [scene.tabs, () => scene.tabs.select("queue")]]) {
            const lens = findChild(control, "travelLens")
            verify(lens)
            compare(lens.awake, false)
            select()
            tryCompare(lens, "awake", true)
            tryCompare(lens, "awake", false)
        }
        Theme.reduceMotion = true
        scene.segmented.pick(0)
        compare(findChild(scene.segmented, "travelLens").awake, false)
    }
    function test_menu_data() {
        return [{ tag: "library", component: menuComponent }, { tag: "sort", component: sortComponent }]
    }
    function test_menu(data) {
        const menu = createTemporaryObject(data.component, test, { parent: test, x: 36, y: 36 })
        verify(menu)
        menu.open()
        tryCompare(menu, "opened", true)
        const highlight = menu.travelHighlight
        verify(highlight)
        const first = data.tag === "sort" ? 1 : 0
        menu.currentIndex = first
        tryCompare(highlight, "shown", true)
        tryCompare(findChild(highlight, "travelLens"), "awake", false)
        menu.currentIndex = first + 1
        tryCompare(findChild(highlight, "travelLens"), "awake", true)
        tryCompare(findChild(highlight, "travelLens"), "awake", false)
        menu.close()
        tryCompare(menu, "visible", false)
        menu.open()
        tryCompare(menu, "opened", true)
        tryCompare(menu.entrance.item, "scale", 1)
        compare(menu.entrance.item.opacity, 1)
        menu.close()
        tryCompare(menu, "visible", false)
    }
}
