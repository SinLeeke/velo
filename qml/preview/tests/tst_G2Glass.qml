import QtCore
import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components"
import "../../components/dj"
import "../../components/glass"
import "../../components/library"

// G2: iOS-style Glass theme — setting + Ajustes preview, shared low-res backdrop, cropped zone
// blur on sidebar/playerBar/menus/dialogs/DjPanel/Toast/scrollHeader, off in Modo rendimiento,
// static without music or in background, solid in High Contrast, intact in Reducir movimiento,
// zero running animations at rest, and light/dark window captures.
TestCase {
    id: test
    name: "G2Glass"
    when: windowShown
    visible: true
    width: 1180
    height: 720

    // Captures go to the temp folder, not a path tied to one machine.
    readonly property string shots: StandardPaths.writableLocation(StandardPaths.TempLocation).toString().replace(/^file:\/{2,3}/, "") + "/"
    readonly property url blurArt: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png")
    readonly property url coverArt: Qt.resolvedUrl("../../mock/assets/cover_teal.png")

    property string savedTheme: "dark"
    property string savedColorTheme: "velo"
    property bool savedHasSession: false
    property bool savedIsPlaying: false
    property string savedBlurUrl: ""
    property string savedCoverUrl: ""
    property string savedTitle: ""
    property string savedArtist: ""

    Component {
        id: libraryHostComponent
        Item {
            id: libHost
            width: test.width
            height: test.height
            property alias library: lib
            property alias toast: hostToast
            property alias djPanel: hostDj
            property alias dialog: hostDialog
            Views.Library {
                id: lib
                anchors.fill: parent
            }
            Toast {
                id: hostToast
                objectName: "testGlassToast"
            }
            DjPanel {
                id: hostDj
            }
            LibraryDialog {
                id: hostDialog
                title: "Detalles"
                LibraryLabel { text: "Contenido de prueba" }
            }
        }
    }

    Component {
        id: settingsComponent
        SettingsPage {
            width: test.width
            height: test.height
        }
    }

    function initTestCase() {
        Qt.application.organizationName = "VeloG2GlassTests"
        Qt.application.organizationDomain = "velo.test"
        savedTheme = Backend.Settings.theme
        savedColorTheme = Backend.Settings.colorTheme
        savedHasSession = Backend.Player.hasSession
        savedIsPlaying = Backend.Player.isPlaying
        savedBlurUrl = String(Backend.Player.blurUrl)
        savedCoverUrl = String(Backend.Player.coverUrl)
        savedTitle = Backend.Player.title
        savedArtist = Backend.Player.artist
    }

    function init() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Settings.glassEnabled = false
        Backend.Settings.performanceMode = false
        Backend.Settings.reduceMotion = false
        Backend.Settings.coverBlur = true
        Backend.Settings.tintUi = true
        Backend.Settings.colorTheme = "velo"
        Backend.Settings.playerBarVisualizer = "off"
        Backend.Settings.mascotEnabled = false
        Theme.glass.managedByWindow = false
        Theme.glass.settingEnabled = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = false
        Theme.mode = "dark"
        Theme.palette = "velo"
        Backend.Player.hasSession = true
        Backend.Player.isPlaying = false
        Backend.Player.blurUrl = blurArt
        Backend.Player.coverUrl = coverArt
        Backend.Player.title = "Midnight City"
        Backend.Player.artist = "M83"
        Backend.Visualizer.running = false
    }

    function cleanup() {
        Backend.Settings.glassEnabled = false
        Backend.Settings.performanceMode = false
        Backend.Settings.reduceMotion = false
        Backend.Settings.colorTheme = savedColorTheme
        Backend.Settings.theme = savedTheme
        Theme.glass.managedByWindow = false
        Theme.glass.settingEnabled = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = savedIsPlaying
        Theme.mode = "system"
        Theme.palette = "velo"
        Backend.Player.hasSession = savedHasSession
        Backend.Player.isPlaying = savedIsPlaying
        Backend.Player.blurUrl = savedBlurUrl
        Backend.Player.coverUrl = savedCoverUrl
        Backend.Player.title = savedTitle
        Backend.Player.artist = savedArtist
    }

    function shoot(item, file) {
        let done = false
        verify(item.grabToImage(r => {
            verify(r.saveToFile(shots + file))
            done = true
        }))
        tryVerify(() => done, 3000)
    }

    function collectRunningAnimations(rootObj) {
        const running = []
        const seen = new Set()
        function walk(obj, path) {
            if (!obj || seen.has(obj))
                return
            seen.add(obj)
            // QtQuick Animation instances expose running, paused, loops, restart and stop.
            if (typeof obj.restart === "function" && typeof obj.stop === "function"
                    && "running" in obj && "loops" in obj && obj.running === true) {
                running.push(path + ":" + (obj.objectName || obj.toString()))
            }
            const kids = obj.children
            if (kids) {
                for (let i = 0; i < kids.length; ++i)
                    walk(kids[i], path + "/c" + i)
            }
            const res = obj.resources
            if (res) {
                for (let i = 0; i < res.length; ++i)
                    walk(res[i], path + "/r" + i)
            }
            if ("item" in obj && obj.item)
                walk(obj.item, path + "/item")
            if ("background" in obj && obj.background)
                walk(obj.background, path + "/bg")
            if ("contentItem" in obj && obj.contentItem)
                walk(obj.contentItem, path + "/ci")
        }
        walk(rootObj, "root")
        return running
    }

    function collectGlassCaptures(rootObj) {
        const all = []
        const seen = new Set()
        function walk(obj) {
            if (!obj || seen.has(obj))
                return
            seen.add(obj)
            if (obj.objectName === "glassBackdropCapture" || obj.objectName === "glassSharedBackdropSource")
                all.push(obj)
            const kids = obj.children
            if (kids)
                for (let i = 0; i < kids.length; ++i) walk(kids[i])
            const res = obj.resources
            if (res)
                for (let i = 0; i < res.length; ++i) walk(res[i])
            if ("item" in obj && obj.item)
                walk(obj.item)
            if ("background" in obj && obj.background)
                walk(obj.background)
        }
        walk(rootObj)
        return all
    }

    function test_settings_row_and_theme_preview() {
        const page = createTemporaryObject(settingsComponent, test)
        verify(page)
        wait(50)
        page.scrollTo("appearance")
        wait(Theme.motion.slow + 200)

        const row = findChild(page, "settingsGlassRow")
        const toggle = findChild(page, "settingsGlassToggle")
        const picker = findChild(page, "colorThemePicker")
        verify(row && row.visible)
        verify(toggle && toggle.visible)
        verify(picker)
        compare(picker.preview.glass, false)

        // Hovering the Glass toggle previews Glass in ThemePreview before applying.
        mouseMove(toggle, toggle.width / 2, toggle.height / 2)
        tryCompare(picker.preview, "glass", true)
        compare(Backend.Settings.glassEnabled, false)

        // Clicking enables Backend.Settings.glassEnabled and keeps ThemePreview in Glass mode.
        mouseClick(toggle)
        compare(Backend.Settings.glassEnabled, true)
        compare(Theme.glass.enabled, true)
        mouseMove(page, 4, page.height - 4)
        tryCompare(picker, "peekGlass", -1)
        compare(picker.preview.glass, true)

        // Combines with light, dark and every color preset.
        for (const mode of ["dark", "light"]) {
            Theme.mode = mode
            for (const preset of Theme.palettes) {
                Theme.palette = preset
                verify(Theme.glass.enabled)
                verify(Theme.glass.regular.tint.a > 0.7)
            }
        }
    }

    function test_surfaces_share_backdrop_and_crop_zones() {
        Backend.Settings.glassEnabled = true
        const host = createTemporaryObject(libraryHostComponent, test)
        verify(host)
        wait(120)

        const backdrop = findChild(host.library, "libraryGlassBackdrop")
        const sidebar = findChild(host.library, "librarySidebar")
        const bar = findChild(host.library, "libraryPlayerBar")
        const scrollHeader = findChild(host.library, "pageScrollHeader")
        verify(backdrop && sidebar && bar && scrollHeader)

        // Single shared reduced-resolution backdrop source (live only while the lava moves).
        verify(backdrop.sharedSource !== null)
        compare(backdrop.sharedSource.live, backdrop.lavaMoving)
        compare(backdrop.sharedSource.textureSize.width, Math.round(backdrop.width * Theme.glass.captureScale))

        // G5a-4: sidebar and player bar lie over the lava lamp: their tint over the live lava,
        // no capture of their own (the lava is already as soft as a blur).
        const sideGlass = sidebar.glassSurface
        const barGlass = bar.glassSurface
        verify(sideGlass.visible && sideGlass.overLava && !sideGlass.blurActive)
        verify(barGlass.visible && barGlass.overLava && !barGlass.blurActive)
        compare(sideGlass.blurLoader.active, false)
        compare(barGlass.blurLoader.active, false)
        // The light on the sheet draws its edge (sheet.frag), not a line all the way round.
        for (const sheet of [sideGlass, barGlass])
            verify(findChild(sheet, "glassSheetLight").visible && !findChild(sheet, "glassSpecularBorder").visible)

        // Closed popups, dialogs, toasts and unscrolled header allocate ZERO blur loaders.
        const accountMenu = findChild(sidebar, "accountMenu")
        verify(accountMenu && accountMenu.background)
        compare(accountMenu.background.blurLoader.active, false)
        compare(host.dialog.background.blurLoader.active, false)
        compare(host.djPanel.background.blurLoader.active, false)
        compare(findChild(host.toast, "toastGlassSurface").blurLoader.active, false)
        compare(scrollHeader.visible, false)
        compare(findChild(scrollHeader, "pageScrollHeaderGlass").blurLoader.active, false)

        // Opening Toast, LibraryMenu, LibraryDialog and DjPanel shows their Glass (G5a-4: a tint
        // over the live lava, which is their whole backdrop).
        host.toast.show("Conexión restaurada", "", "notice")
        tryVerify(() => findChild(host.toast, "toastGlassSurface").overLava)

        accountMenu.open()
        tryVerify(() => accountMenu.opened && accountMenu.background.overLava)
        accountMenu.close()

        host.djPanel.openFrom(bar, true)
        tryVerify(() => host.djPanel.opened && host.djPanel.background.overLava)
        host.djPanel.close()

        host.dialog.open()
        tryVerify(() => host.dialog.opened && host.dialog.background.overLava)
        host.dialog.close()

        host.toast.dismiss()
    }

    function test_scroll_header_pins_on_scroll() {
        Backend.Settings.glassEnabled = true
        const host = createTemporaryObject(libraryHostComponent, test)
        verify(host)
        host.library.navigate("liked", "", "")
        tryCompare(host.library, "pageKind", "liked")
        tryCompare(Backend.Library, "loading", false, 2000)
        wait(80)
        host.library.syncActiveScroller()
        const scroller = host.library.activeScroller
        verify(scroller)

        const scrollHeader = findChild(host.library, "pageScrollHeader")
        const headerGlass = findChild(scrollHeader, "pageScrollHeaderGlass")
        compare(scrollHeader.visible, false)
        compare(headerGlass.blurActive, false)

        const oldContentHeight = scroller.contentHeight
        if (scroller.contentHeight < scroller.height + Theme.glass.scrollHeaderThreshold + 120)
            scroller.contentHeight = scroller.height + Theme.glass.scrollHeaderThreshold + 240
        scroller.contentY = scroller.originY + Theme.glass.scrollHeaderThreshold + 40
        tryVerify(() => scrollHeader.visible && scrollHeader.opacity > 0.99, 1500)
        verify(headerGlass.blurActive)
        compare(findChild(scrollHeader, "pageScrollHeaderTitle").text, "Tus me gusta")

        scroller.contentY = scroller.originY
        scroller.contentHeight = oldContentHeight
        tryCompare(scrollHeader, "visible", false, 1500)
        compare(headerGlass.blurActive, false)
    }

    function test_performance_mode_reduced_motion_high_contrast_and_idle_zero_animations() {
        Backend.Settings.glassEnabled = true
        const host = createTemporaryObject(libraryHostComponent, test)
        verify(host)
        // Wait for HomePage's one-shot staggered shelf entrance to finish (same 1600 ms as tst_P5a).
        wait(1800)

        const backdrop = findChild(host.library, "libraryGlassBackdrop")
        const sideGlass = findChild(host.library, "sidebarGlassSurface")
        const barGlass = findChild(host.library, "playerBarGlassSurface")

        // 1) At rest without music: blur is static (zero live Glass captures) and zero animations run.
        compare(Theme.playing, false)
        compare(Theme.glass.liveBlur, false)
        const captures = collectGlassCaptures(host)
        verify(captures.length >= 1)          // G5a-4: the shared source; the chrome lies over the lava
        compare(captures.filter(c => c.live).length, 0)
        // One-shot entrances may still be finishing on a busy computer; a loop never would.
        let anims = collectRunningAnimations(host)
        for (let i = 0; anims.length > 0 && i < 20; ++i) {
            wait(250)
            anims = collectRunningAnimations(host)
        }
        verify(anims.length === 0, "Running animations at rest: " + anims.join(", "))

        // 2) Unfocused background freezes liveBlur even while music plays.
        Theme.playing = true
        Theme.windowFocused = false
        compare(Theme.glass.liveBlur, false)
        compare(collectGlassCaptures(host).filter(c => c.live).length, 0)
        const revBefore = backdrop.revision
        backdrop.requestRefresh()
        compare(backdrop.revision, revBefore)
        Theme.windowFocused = true
        Theme.playing = false

        // 3) Reducir movimiento keeps Glass active (Glass itself does not animate).
        Theme.reduceMotion = true
        compare(Theme.glass.enabled, true)
        compare(Theme.glass.canBlur, true)
        verify(sideGlass.overLava && barGlass.overLava)
        Theme.reduceMotion = false

        // 4) System High Contrast falls back to solid opaque surfaces without blur shaders.
        Theme.glass.forceHighContrast = true
        compare(Theme.glass.enabled, true)
        compare(Theme.glass.canBlur, false)
        compare(sideGlass.solidFallback, true)
        compare(sideGlass.blurLoader.active, false)
        compare(barGlass.blurLoader.active, false)
        compare(findChild(sideGlass, "glassSpecularBorder").visible, false)
        compare(findChild(sideGlass, "glassSheetLight").visible, false)
        compare(sideGlass.effectiveFill.a, 1)
        Theme.glass.forceHighContrast = false
        tryVerify(() => sideGlass.overLava && barGlass.overLava)

        // 5) Modo rendimiento turns Glass completely OFF (falls back to standard solid surfaces, zero FBOs).
        Theme.performanceMode = true
        compare(Theme.glass.enabled, false)
        for (const sheet of [sideGlass, barGlass]) {
            verify(!sheet.blurActive && !sheet.overLava)
            compare(sheet.effectiveFill.a, 1)
            compare(findChild(sheet, "glassSheetLight").visible, false)
        }
        compare(backdrop.sharedSource, null)
        Theme.performanceMode = false
        tryVerify(() => Theme.glass.enabled && sideGlass.overLava)
    }

    function test_capture_glass_dark_and_light() {
        Backend.Settings.glassEnabled = true
        Theme.reduceMotion = true
        Theme.palette = "cobalto"
        Backend.Settings.colorTheme = "cobalto"

        const host = createTemporaryObject(libraryHostComponent, test)
        verify(host)

        Theme.mode = "dark"
        host.toast.show("Glass activo en modo oscuro", "", "notice")
        wait(250)
        shoot(host, "G2-glass-oscuro.png")

        Theme.mode = "light"
        host.toast.show("Glass activo en modo claro", "", "notice")
        wait(250)
        shoot(host, "G2-glass-claro.png")
        host.toast.dismiss()
    }
}
