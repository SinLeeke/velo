import QtCore
import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/window"

TestCase {
    id: test
    name: "AJ1"
    when: windowShown
    visible: true
    width: 1280
    height: 780

    Component {
        id: scene
        Rectangle {
            width: test.width
            height: test.height
            color: Theme.bg
            property alias library: library
            Views.Library { id: library; anchors.fill: parent }
            TitleBar {
                width: parent.width
                height: library.titleInset
                controlsStyle: Backend.Settings.windowControls
                trailingReserve: library.titleTrailingReserve
            }
        }
    }

    function makeScene(width) {
        const item = createTemporaryObject(scene, test, { width: width })
        verify(item)
        item.library.openSettings("")
        tryVerify(() => item.library.currentPageItem && item.library.currentPageItem.isSettingsPage)
        return item
    }

    function test_search_geometry_data() {
        return [{ tag: "1100", size: 1100 }, { tag: "800", size: 800 }]
    }
    function test_search_geometry(data) {
        const item = makeScene(data.size)
        const lib = item.library
        const box = lib.searchBox
        const crumb = findChild(lib, "libraryCrumb")
        for (const sidebar of [Theme.size.sidebarMin, Theme.size.sidebarMax]) {
            lib.sidebarDragWidth = sidebar
            for (const timer of [0, 120]) {
                lib.titleTimerWidth = timer
                verify(Math.abs(box.x + box.width / 2 - data.size / 2) <= 0.5)
                verify(box.x >= lib.searchLeftBare - 0.5)
                verify(!crumb.visible || crumb.x + crumb.width + Theme.searchBox.gap <= box.x + 0.5)
                verify(box.x + box.width <= lib.searchRight + 0.5)
            }
        }
    }

    function test_find_moved_settings() {
        const page = makeScene(1100).library.currentPageItem
        const field = findChild(page, "settingsSearch")
        for (const [query, section] of [["privacidad", "account"], ["crossfade", "playback"],
                 ["Veli", "appearance"], ["kbps", "equalizer"], ["accesibilidad", "performance"],
                 ["proxy", "proxy"], ["atajos", "shortcuts"], ["logo", "about"]]) {
            field.text = query
            verify(page.sectionShown(section), query)
        }
        field.text = ""
        compare(page.shownSections, page.sectionIndex.length)
        waitForPolish(page)
        let lastY = -1
        for (const entry of page.sectionIndex) {
            const y = page.sectionItem(entry.key).y
            verify(y > lastY, entry.key)
            lastY = y
        }
    }

    function capture(item, name) {
        const path = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation)
            .toString().replace(/^file:\/{2,3}/, "")) + "/velo-aj1-" + name + ".png"
        waitForPolish(item)
        wait(Theme.motion.slow + 100)
        let saved = false
        verify(item.grabToImage(result => { saved = result.saveToFile(path) }))
        tryVerify(() => saved, 5000, path)
    }

    function test_captures() {
        if (Qt.platform.pluginName !== "windows")
            skip("Native Windows captures")
        const mode = Theme.mode
        const controls = Backend.Settings.windowControls
        const setting = Backend.Settings.theme
        const hasSession = Backend.Player.hasSession
        const audioReady = Backend.Account.audioReady
        try {
            Backend.Settings.windowControls = "windows"
            Backend.Player.hasSession = false
            Backend.Account.audioReady = true
            const item = makeScene(1280)
            const page = item.library.currentPageItem
            const viewport = findChild(page, "settingsViewport")
            for (const [theme, label] of [["dark", "oscuro"], ["light", "claro"]]) {
                Backend.Settings.theme = theme
                Theme.mode = theme
                viewport.contentY = 0
                capture(item, label + "-arriba")
                page.scrollTo("appearance")
                capture(item, label + "-medio")
                page.scrollTo("about")
                capture(item, label + "-acerca")
            }
            viewport.contentY = 0
            for (const width of [1100, 800]) {
                item.width = width
                capture(item, "barra-" + width)
            }
        } finally {
            Theme.mode = mode
            Backend.Settings.windowControls = controls
            Backend.Settings.theme = setting
            Backend.Player.hasSession = hasSession
            Backend.Account.audioReady = audioReady
        }
    }
}
