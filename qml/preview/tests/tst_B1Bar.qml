import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../components/library"
import "../../components/library/barviz/barmodes.js" as BarModes
import "../../theme"

// B1bar: the player bar's right side keeps the everyday buttons; the heart sits by the title and
// the rest lives in «Más». Narrow bars move optional buttons into «Más» instead of clipping.
TestCase {
    id: test
    name: "B1Bar"
    width: 1440
    height: 520
    visible: true
    when: windowShown

    Rectangle { anchors.fill: parent; color: Theme.bg }
    Component { id: barComponent; LibraryPlayerBar { height: Theme.size.playerBar; y: test.height - height } }

    function init() {
        Theme.reduceMotion = true
        Backend.Player.hasSession = true
        Backend.Player.canControl = true
        Backend.Player.djAvailable = true
        Backend.Settings.gapless = true
        Backend.Player.contextUri = "spotify:playlist:abc"
        Backend.Library.mixPlaying = false
    }
    function cleanup() {
        Backend.Player.contextUri = ""
        Backend.Player.djAvailable = true
        Theme.reduceMotion = false
    }
    function make(w) {
        const bar = createTemporaryObject(barComponent, test, {width: w, maxWidth: w})
        verify(bar !== null)
        wait(0)
        return bar
    }
    function rightOf(item, bar) { return item.mapToItem(bar, item.width, 0).x }
    function leftOf(item, bar) { return item.mapToItem(bar, 0, 0).x }
    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-b1bar-" + name + ".png")
    }

    function test_wide_bar_keeps_everyday_buttons_and_moves_the_rest() {
        const bar = make(1440)
        for (const name of ["playerBarLyrics", "playerBarQueue", "playerBarDevices", "playerBarEffects", "playerBarMix", "playerBarVolume", "playerBarMore"])
            verify(findChild(bar, name).visible, name)
        verify(!findChild(bar, "playerBarOutput").visible)
        verify(!findChild(bar, "playerBarDj").visible, "the DJ is started from the side bar")
        Backend.Player.djActive = true
        verify(findChild(bar, "playerBarDj").visible)
        Backend.Player.djActive = false
        for (const name of ["playerBarLyricsItem", "playerBarQueueItem", "playerBarDevicesItem"])
            verify(!findChild(bar, name).shown, name)
        for (const name of ["playerBarSidePanel", "playerBarOutputItem"])
            verify(findChild(bar, name).shown, name)
    }

    function test_heart_follows_the_title() {
        const bar = make(1440)
        const track = findChild(bar, "playerBarTrack")
        const like = findChild(bar, "playerBarLike")
        const shuffle = findChild(bar, "playerBarShuffle")
        verify(like.visible)
        verify(leftOf(like, bar) >= rightOf(track, bar))
        verify(rightOf(like, bar) < leftOf(shuffle, bar))
        Backend.Player.hasSession = false
        verify(!like.visible)
    }

    function test_narrow_bar_overflows_into_more_without_overlap_data() {
        return [{ tag: "760", w: 760 }, { tag: "1000", w: 1000 }, { tag: "1440", w: 1440 }]
    }
    function test_narrow_bar_overflows_into_more_without_overlap(data) {
        Backend.Library.mixPlaying = true
        const bar = make(data.w)
        const repeat = findChild(bar, "playerBarRepeat")
        const more = findChild(bar, "playerBarMore")
        const first = ["playerBarMix", "playerBarLyrics", "playerBarQueue", "playerBarDevices", "playerBarDj"]
            .map(n => findChild(bar, n)).filter(i => i.visible)
            .reduce((a, b) => leftOf(a, bar) < leftOf(b, bar) ? a : b)
        verify(repeat.visible, "the transport keeps shuffle/repeat")
        verify(rightOf(repeat, bar) <= leftOf(first, bar), "actions never run under the transport")
        verify(rightOf(more, bar) <= bar.width)
        // Every optional button is either on the bar or in «Más».
        for (const pair of [["playerBarLyrics", "playerBarLyricsItem"], ["playerBarQueue", "playerBarQueueItem"],
                            ["playerBarDevices", "playerBarDevicesItem"], ["playerBarMix", "playerBarMixItem"]])
            verify(findChild(bar, pair[0]).visible !== findChild(bar, pair[1]).shown, pair[0])
        if (data.w === 760)
            verify(findChild(bar, "playerBarMixItem").shown && !findChild(bar, "playerBarLyricsItem").shown, "Mezclar is the first to fall into «Más», Letra the last")
    }

    function test_more_menu_by_keyboard_and_output_panel() {
        const bar = make(1440)
        const more = findChild(bar, "playerBarMore")
        const menu = findChild(bar, "playerBarMoreMenu")
        const output = findChild(bar, "playerBarOutput").outputPopup
        compare(more.Accessible.role, Accessible.ButtonMenu)
        more.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Space)
        tryCompare(menu, "opened", true)
        verify(more.active)
        keyClick(Qt.Key_Escape)
        tryCompare(menu, "opened", false)
        mouseClick(more)
        tryCompare(menu, "opened", true)
        mouseClick(findChild(bar, "playerBarOutputItem"))
        tryCompare(output, "opened", true)
        verify(more.active)
        // The panel rises from «Más»; clicking it again folds the panel.
        verify(output.parent === more)
        mouseClick(more)
        tryCompare(output, "opened", false)
        compare(menu.opened, false)
    }

    function test_side_panel_and_visualizer_states_show_in_menu() {
        const bar = make(1440)
        bar.sidePanelActive = true
        const panel = findChild(bar, "playerBarSidePanel")
        compare(panel.active, true)
        compare(panel.Accessible.checked, true)
        const menu = findChild(bar, "playerBarMoreMenu")
        const menuItem = name => {
            for (let i = 0; i < menu.count; ++i) if (menu.itemAt(i) && menu.itemAt(i).objectName === name) return menu.itemAt(i)
            return null
        }
        for (const mode of BarModes.modes) {
            bar.setVisualizer(mode)
            for (const other of BarModes.modes) {
                const item = menuItem("playerBarMoreViz" + BarModes.tag(other))
                verify(item, other)
                compare(item.active, other === mode)
                compare(item.text, BarModes.label(other))
            }
        }
        bar.setVisualizer("off")
    }

    function test_capture() {
        const was = Theme.mode
        for (const mode of ["dark", "light"]) {
            Theme.mode = mode
            for (const w of [1440, 860]) {
                const bar = make(w)
                mouseClick(findChild(bar, "playerBarMore"))
                tryCompare(findChild(bar, "playerBarMoreMenu"), "opened", true)
                waitForRendering(bar)
                // the menu sits above «Más»
                const menu = findChild(bar, "playerBarMoreMenu")
                const more = findChild(bar, "playerBarMore")
                verify(Math.abs(menu.y + menu.height + Theme.space.sm) <= 1)
                capture(test.Window.window.contentItem, mode + "-" + w)
                menu.close()
                bar.destroy()
                wait(0)
            }
        }
        Theme.mode = was
    }
}
