import QtCore
import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

TestCase {
    id: test
    name: "G5b1Captures"
    when: windowShown
    visible: true
    width: 1120
    height: 720

    Component { id: libraryComponent; Views.Library { anchors.fill: parent } }

    function init() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Player.canControl = true
        Backend.Settings.performanceMode = false
        Backend.Settings.mascotEnabled = false
        Theme.glass.managedByWindow = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
    }
    function cleanup() {
        Backend.Library.setSidebarFilter("all")
        Backend.Settings.glassEnabled = false
        Theme.glass.settingEnabled = false
        Theme.mode = "system"
    }
    function test_captures_data() {
        return [{ tag: "oscuro-glass", mode: "dark", glass: true },
                { tag: "claro-glass", mode: "light", glass: true },
                { tag: "oscuro-plano", mode: "dark", glass: false },
                { tag: "claro-plano", mode: "light", glass: false }]
    }
    function capture(name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        const path = temp + "/velo-g5b1-" + name + ".png"
        let saved = false
        verify(test.Window.window.contentItem.grabToImage(result => { saved = result.saveToFile(path) }))
        tryVerify(() => saved, 5000, path)
    }
    function test_captures(data) {
        if (Qt.platform.pluginName !== "windows")
            skip("Native Windows captures")
        Theme.mode = data.mode
        Theme.glass.settingEnabled = data.glass
        Backend.Settings.glassEnabled = data.glass
        const lib = createTemporaryObject(libraryComponent, test)
        verify(lib)
        tryCompare(lib, "pageKind", "home")
        wait(1300)
        capture("inicio-" + data.tag)

        const filter = findChild(lib, "sidebarChip_playlist")
        verify(filter)
        mouseClick(filter)
        tryCompare(Backend.Library, "sidebarFilter", "playlist")
        lib.navigate("playlist", "p1", "")
        tryCompare(lib, "pageKind", "playlist")
        wait(620)
        capture("biblioteca-" + data.tag)

        const sort = findChild(lib, "sidebarSortButton")
        const menu = findChild(lib, "sidebarSortMenu")
        verify(sort && menu)
        mouseClick(sort)
        tryCompare(menu, "opened", true)
        mouseMove(menu.itemAt(1))
        wait(420)
        capture("menu-" + data.tag)
        menu.close()
        tryCompare(menu, "visible", false)

        lib.openSettings("performance")
        tryVerify(() => lib.currentPageItem && lib.currentPageItem.isSettingsPage)
        const page = lib.currentPageItem
        page.scrollTo("performance")
        wait(500)
        const toggles = page.sectionItem("performance")
        verify(toggles && findChild(toggles, "toggleLens"))
        capture("ajustes-" + data.tag)
    }
}
