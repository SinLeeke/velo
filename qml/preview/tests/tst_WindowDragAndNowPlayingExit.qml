import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views"
import "../../components/window"
import "../../components/queue"

// Verifies:
// 1. Free points across the 56 px top strip are unobstructed for window dragging on every
//    library page (Inicio, playlist, album, artist, search, settings) and Now Playing, with the
//    sidebar open/collapsed/drawer, with QueuePanel and NowPlayingSidePanel open, and with
//    Inicio scrolled down; controls stay clickable and never drag.
// 2. Now Playing's exit button sits to the right of the traffic lights, centered in the 56 px
//    strip, with >= 32 px clearance from the green light, >= 40 px click target, downward arrow
//    icon, Spanish tooltip/accessible name, clear of Windows buttons, and Esc still exits.
TestCase {
    id: test
    name: "WindowDragAndNowPlayingExit"
    when: windowShown
    width: 1100
    height: 680

    Component {
        id: libraryHarnessC
        Item {
            id: host
            property string controlsStyle: Backend.Settings.windowControls === "windows" ? "windows" : "mac"
            property alias library: lib
            property alias queuePanel: queue
            property alias titleBar: bar

            Library {
                id: lib
                anchors.fill: parent
                queueInset: queue.opened ? queue.width : 0
            }
            QueuePanel {
                id: queue
                z: 2
                anchors.topMargin: Theme.stage.strip
                bottomInset: lib.bottomReserve
                maxWidth: host.width - Theme.size.sidebarMin - Theme.resize.minPage
            }
            TitleBar {
                id: bar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Theme.px(56)
                z: 4
                controlsStyle: host.controlsStyle
                hitTestRoot: host
                systemMoveEnabled: false
                trailingReserve: lib.titleTrailingReserve
            }
        }
    }

    Component {
        id: nowPlayingHarnessC
        Item {
            id: host
            property string controlsStyle: Backend.Settings.windowControls === "windows" ? "windows" : "mac"
            property alias nowPlaying: np
            property alias queuePanel: queue
            property alias titleBar: bar

            NowPlaying {
                id: np
                anchors.fill: parent
                ownsCredits: false
                queueInset: queue.opened ? queue.width : 0
            }
            QueuePanel {
                id: queue
                z: 2
                anchors.topMargin: Theme.stage.strip
                onCover: true
                bottomInset: np.queueBottomReserve
                maxWidth: host.width - Theme.size.sidebarMin - Theme.resize.minPage
            }
            TitleBar {
                id: bar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Theme.px(56)
                z: 4
                controlsStyle: host.controlsStyle
                hitTestRoot: host
                systemMoveEnabled: false
                trailingReserve: np.titleTrailingReserve
            }
        }
    }

    Component {
        id: spyC
        SignalSpy {}
    }

    function init() {
        Theme.reduceMotion = true
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.zoom = 1.0
        Backend.Settings.windowControls = "mac"
        Backend.Settings.uiZoom = 1.0
        Backend.Settings.reduceMotion = true
        Backend.Settings.performanceMode = false
        Backend.Settings.showLyrics = true
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Backend.Desktop.lastWindowCommand = ""
        Backend.Library.loadHome()
    }

    function cleanup() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.zoom = 1.0
        Backend.Settings.windowControls = "mac"
        Backend.Settings.uiZoom = 1.0
        Backend.Settings.reduceMotion = false
        Backend.Desktop.lastWindowCommand = ""
    }

    function rectIn(item, ref) {
        const p = item.mapToItem(ref, 0, 0)
        return Qt.rect(p.x, p.y, item.width, item.height)
    }

    function verifyFreePoint(bar, x, y, label) {
        const blocker = bar.dragBlockerAt(x, y)
        const blockerDesc = blocker ? (blocker.objectName || blocker.toString()) : ""
        verify(blocker === null, label + " at (" + Math.round(x) + ", " + Math.round(y) + ") blocked by " + blockerDesc)
    }

    function verifyInteractivePoint(bar, x, y, label) {
        const blocker = bar.dragBlockerAt(x, y)
        verify(blocker !== null, label + " at (" + Math.round(x) + ", " + Math.round(y) + ") should not drag")
    }

    function test_free_strip_points_across_all_library_pages_and_panels() {
        const h = createTemporaryObject(libraryHarnessC, test, { width: 1100, height: 680 })
        verify(h !== null)
        const lib = h.library
        const bar = h.titleBar
        const queue = h.queuePanel
        const nav = findChild(lib, "libraryNavigation")
        const search = findChild(lib, "librarySearchBox")
        const lights = findChild(bar, "titleTrafficLights")
        verify(nav !== null && search !== null && lights !== null)
        compare(bar.height, Theme.px(56))

        // Wait for initial Inicio page and stage tabs.
        tryVerify(() => lib.pageKind === "home" && lib.currentPageItem !== null, 2000)
        wait(20)

        const homePointsCheck = (tag) => {
            const navR = rectIn(nav, bar)
            const searchR = rectIn(search, bar)
            const lightsRight = lights.x + lights.width + Theme.windowControls.trafficGap / 2
            const choice = findChild(lib.currentPageItem, "stageChoice")

            // Top band (above controls) and lower band (y=50, inside 56 px strip) across the width.
            verifyFreePoint(bar, (lightsRight + navR.x) / 2, 28, tag + " between lights and nav")
            verifyFreePoint(bar, navR.x + navR.width / 2, 50, tag + " below nav inside 56 px strip")
            verifyFreePoint(bar, searchR.x + searchR.width / 2, 52, tag + " below search inside 56 px strip")
            verifyFreePoint(bar, (navR.x + navR.width + searchR.x) / 2, 10, tag + " upper gap")

            if (choice && choice.visible && choice.enabled && choice.inStrip) {
                const choiceR = rectIn(choice, bar)
                if (choiceR.x > navR.x + navR.width + 6)
                    verifyFreePoint(bar, (navR.x + navR.width + choiceR.x) / 2, 28, tag + " gap nav->tabs")
                if (searchR.x > choiceR.x + choiceR.width + 6)
                    verifyFreePoint(bar, (choiceR.x + choiceR.width + searchR.x) / 2, 28, tag + " gap tabs->search")
                // Gap between the first two visible tabs inside StageSet's choice Row.
                const visibleTabs = []
                for (let i = 0; i < choice.children.length; ++i) {
                    const c = choice.children[i]
                    if (c && c.visible && c.width > 0 && c.height > 0)
                        visibleTabs.push(c)
                }
                verify(visibleTabs.length >= 2, tag + " has stage tabs")
                const t0 = rectIn(visibleTabs[0], bar)
                const t1 = rectIn(visibleTabs[1], bar)
                verifyInteractivePoint(bar, t0.x + t0.width / 2, t0.y + t0.height / 2, tag + " first tab")
                verifyFreePoint(bar, (t0.x + t0.width + t1.x) / 2, t0.y + t0.height / 2, tag + " gap between tabs")
            } else {
                verifyFreePoint(bar, (navR.x + navR.width + searchR.x) / 2, 28, tag + " middle gap")
            }

            // Interactive controls must still block dragging.
            verifyInteractivePoint(bar, lights.x + 6, lights.y + 6, tag + " red traffic light")
            verifyInteractivePoint(bar, navR.x + 12, navR.y + navR.height / 2, tag + " back button")
            verifyInteractivePoint(bar, navR.x + navR.width - 12, navR.y + navR.height / 2, tag + " forward button")
            verifyInteractivePoint(bar, searchR.x + searchR.width / 2, searchR.y + searchR.height / 2, tag + " search field")
        }

        // Inicio: sidebar collapsed, then docked open, then scrolled down.
        lib.sidebarOpen = false
        wait(20)
        homePointsCheck("home collapsed")

        lib.sidebarOpen = true
        wait(20)
        homePointsCheck("home sidebar open")

        const homeViewport = findChild(lib.currentPageItem, "homeCardViewport")
        verify(homeViewport !== null)
        homeViewport.contentY = homeViewport.originY + 320
        wait(20)
        verifyFreePoint(bar, 500, 28, "home scrolled center")
        verifyFreePoint(bar, 500, 50, "home scrolled lower strip")
        homeViewport.contentY = homeViewport.originY
        lib.sidebarOpen = false
        wait(20)

        // All required library pages: playlist, album, artist, search, settings.
        const routes = [
            { tag: "playlist", go: () => lib.navigate("playlist", "p1", "Juan"), kind: "playlist" },
            { tag: "album", go: () => lib.navigate("album", "al1", ""), kind: "album" },
            { tag: "artist", go: () => lib.navigate("artist", "a1", ""), kind: "artist" },
            { tag: "search", go: () => lib.showSearchResults("lumen"), kind: "search" },
            { tag: "settings", go: () => lib.navigate("settings", "", ""), kind: "settings" }
        ]
        for (const r of routes) {
            r.go()
            tryVerify(() => lib.pageKind === r.kind && lib.currentPageItem !== null && lib.currentPageItem.visible, 2000)
            wait(20)
            const navR = rectIn(nav, bar)
            const searchR = rectIn(search, bar)
            const midX = (navR.x + navR.width + searchR.x) / 2
            verifyFreePoint(bar, midX, 14, r.tag + " upper middle")
            verifyFreePoint(bar, midX, 28, r.tag + " center middle")
            verifyFreePoint(bar, midX, 50, r.tag + " lower strip")
            verifyInteractivePoint(bar, navR.x + 12, navR.y + navR.height / 2, r.tag + " back button")
            verifyInteractivePoint(bar, searchR.x + searchR.width / 2, searchR.y + searchR.height / 2, r.tag + " search box")
        }

        // Open QueuePanel: top strip above the docked queue must remain free.
        queue.open()
        wait(20)
        verifyFreePoint(bar, h.width - 80, 28, "above open queue panel")
        verifyFreePoint(bar, h.width - 80, 52, "lower strip above open queue panel")
        queue.close()
        wait(20)

        // Open NowPlayingSidePanel: top strip above the side panel must remain free.
        lib.sidePanelWanted = true
        wait(20)
        verifyFreePoint(bar, h.width - 80, 28, "above open side panel")
        verifyFreePoint(bar, h.width - 80, 52, "lower strip above open side panel")
        lib.sidePanelWanted = false
        wait(20)

        // Narrow window with floating sidebar drawer open: top strip remains free.
        h.width = 860
        wait(20)
        lib.libraryDrawer = true
        wait(20)
        verifyFreePoint(bar, 220, 28, "above floating drawer")
        verifyFreePoint(bar, 500, 28, "right of floating drawer")
        verifyFreePoint(bar, 500, 50, "lower strip with floating drawer")
        lib.libraryDrawer = false
    }

    function test_title_bar_drag_double_click_and_control_passthrough() {
        const h = createTemporaryObject(libraryHarnessC, test, { width: 1100, height: 680 })
        verify(h !== null)
        const lib = h.library
        const bar = h.titleBar
        const nav = findChild(lib, "libraryNavigation")
        const search = findChild(lib, "librarySearchBox")
        tryVerify(() => lib.pageKind === "home" && lib.currentPageItem !== null, 2000)
        wait(20)

        const moveSpy = createTemporaryObject(spyC, test, { target: bar, signalName: "systemMoveStarted" })
        const navR = rectIn(nav, bar)
        const searchR = rectIn(search, bar)
        const freeX = Math.round((navR.x + navR.width + searchR.x) / 2)

        // Dragging on a free spot calls startSystemMove() on the first try.
        mouseDrag(bar, freeX, 10, 24, 6, Qt.LeftButton)
        compare(moveSpy.count, 1, "drag on free spot starts system move")

        // Dragging inside the top 6 px resize border must not hijack resize.
        mouseDrag(bar, freeX, 2, 24, 6, Qt.LeftButton)
        compare(moveSpy.count, 1, "top resize edge stays reserved for resize")

        // Double-clicking on a free spot toggles maximize/restore.
        Backend.Desktop.lastWindowCommand = ""
        mouseDoubleClickSequence(bar, freeX, 10, Qt.LeftButton)
        compare(Backend.Desktop.lastWindowCommand, "toggleMaximize", "double-click on free spot maximizes/restores")

        // Clicking and dragging on SearchBox must focus it and never start a window move.
        const field = findChild(search, "librarySearchField")
        verify(field !== null)
        const fieldCenter = search.mapToItem(bar, search.width / 2, search.height / 2)
        mouseClick(bar, fieldCenter.x, fieldCenter.y, Qt.LeftButton)
        verify(field.activeFocus, "search field receives click")
        mouseDrag(bar, fieldCenter.x, fieldCenter.y, 24, 0, Qt.LeftButton)
        compare(moveSpy.count, 1, "dragging in search box does not move window")

        // Clicking a stage tab must switch troupe and never start a window move.
        const madeTab = findChild(lib.currentPageItem, "stageCast_made")
        if (madeTab && madeTab.visible) {
            const tabCenter = madeTab.mapToItem(bar, madeTab.width / 2, madeTab.height / 2)
            mouseClick(bar, tabCenter.x, tabCenter.y, Qt.LeftButton)
            compare(moveSpy.count, 1, "clicking stage tab does not move window")
        }
    }

    function test_now_playing_strip_free_and_exit_button_separation_data() {
        return [
            { tag: "940x560 mac", w: 940, h: 560, style: "mac" },
            { tag: "1100x680 mac", w: 1100, h: 680, style: "mac" },
            { tag: "1911x1027 mac", w: 1911, h: 1027, style: "mac" },
            { tag: "940x560 windows", w: 940, h: 560, style: "windows" },
            { tag: "1100x680 windows", w: 1100, h: 680, style: "windows" },
            { tag: "1911x1027 windows", w: 1911, h: 1027, style: "windows" }
        ]
    }

    function test_now_playing_strip_free_and_exit_button_separation(d) {
        Backend.Settings.windowControls = d.style
        const h = createTemporaryObject(nowPlayingHarnessC, test, { width: d.w, height: d.h })
        verify(h !== null)
        const np = h.nowPlaying
        const bar = h.titleBar
        const queue = h.queuePanel
        wait(20)

        const closeBtn = findChild(np, "npCloseButton")
        const toolPill = findChild(np, "npToolPill")
        const lights = findChild(bar, "titleTrafficLights")
        const winButtons = findChild(bar, "titleWindowButtons")
        verify(closeBtn !== null && toolPill !== null && lights !== null && winButtons !== null)

        // Click zone >= 40 px, downward chevron icon (never X), Spanish tooltip & accessible name.
        verify(closeBtn.width >= 40, d.tag + " width >= 40")
        verify(closeBtn.height >= 40, d.tag + " height >= 40")
        verify(String(closeBtn.iconSource).indexOf("expand_more.svg") >= 0, d.tag + " uses expand_more.svg")
        verify(String(closeBtn.iconSource).indexOf("close.svg") < 0, d.tag + " does not use close.svg")
        compare(closeBtn.text, qsTr("Volver a la biblioteca"))
        compare(closeBtn.Accessible.name, qsTr("Volver a la biblioteca"))

        // Vertically centered in the 56 px strip and clear of the 6 px top resize edge.
        const btnR = rectIn(closeBtn, bar)
        const pillR = rectIn(toolPill, bar)
        verify(btnR.y >= 6, d.tag + " clear of top resize edge")
        verify(btnR.y + btnR.height <= bar.height, d.tag + " fits inside top strip")
        const btnCenterY = btnR.y + btnR.height / 2
        verify(Math.abs(btnCenterY - bar.height / 2) <= 2, d.tag + " centered vertically in top strip")

        if (d.style === "mac") {
            const lightsR = rectIn(lights, bar)
            const greenVisualRight = lightsR.x + lightsR.width
            const greenHitRight = greenVisualRight + Theme.windowControls.trafficGap / 2
            verify(btnR.x - greenVisualRight >= 32, d.tag + " >= 32 px from green light visual edge")
            verify(btnR.x - greenHitRight >= 32, d.tag + " >= 32 px from green light hit edge")
            verify(btnR.x + btnR.width + 32 <= pillR.x, d.tag + " clear of tool pill")
        } else {
            const winR = rectIn(winButtons, bar)
            verify(btnR.x >= Theme.space.lg, d.tag + " inset from left edge")
            verify(btnR.x + btnR.width + 32 <= pillR.x, d.tag + " clear of tool pill")
            verify(btnR.x + btnR.width + 32 <= winR.x, d.tag + " far from Windows window buttons")
        }

        // Free points in the 56 px Now Playing strip (including y=50, below old 44 px height).
        const midX = (btnR.x + btnR.width + pillR.x) / 2
        verifyFreePoint(bar, midX, 28, d.tag + " Now Playing center free")
        verifyFreePoint(bar, midX, 50, d.tag + " Now Playing lower strip free")
        verifyInteractivePoint(bar, btnR.x + btnR.width / 2, btnR.y + btnR.height / 2, d.tag + " close button")
        verifyInteractivePoint(bar, pillR.x + pillR.width / 2, pillR.y + pillR.height / 2, d.tag + " tool pill")

        // QueuePanel open over Now Playing must not cover the 56 px strip.
        queue.open()
        wait(20)
        verifyFreePoint(bar, midX, 50, d.tag + " Now Playing with queue open")
        queue.close()
    }

    function test_now_playing_escape_and_exit_button_close() {
        const h = createTemporaryObject(nowPlayingHarnessC, test, { width: 1100, height: 680 })
        verify(h !== null)
        const np = h.nowPlaying
        const bar = h.titleBar
        const closeBtn = findChild(np, "npCloseButton")
        const closeSpy = createTemporaryObject(spyC, test, { target: np, signalName: "closeRequested" })
        wait(20)

        // Clicking the exit button emits closeRequested without dragging.
        const moveSpy = createTemporaryObject(spyC, test, { target: bar, signalName: "systemMoveStarted" })
        const center = closeBtn.mapToItem(bar, closeBtn.width / 2, closeBtn.height / 2)
        mouseClick(bar, center.x, center.y, Qt.LeftButton)
        compare(closeSpy.count, 1, "exit button closes Now Playing")
        compare(moveSpy.count, 0, "clicking exit button does not drag window")

        // Pressing Esc still exits Now Playing.
        np.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(closeSpy.count, 2, "Escape closes Now Playing")
    }
}
