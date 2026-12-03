import QtCore
import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components"
import "../../components/home"
import "../../components/library"

// P5a: Ajustes (colour theme cards + live preview, sliding index, spring switches, Veli cameo,
// empty search), Inicio (time-of-day wash, peek), Login (logo, lights that stop in the
// background, Veli), EmptyState. Captures go to .orquestar/logs/P5a-*.png.
TestCase {
    id: test
    name: "P5a"
    when: windowShown
    visible: true
    width: 1100
    height: 820

    // Captures go to the temp folder, not a path tied to one machine.
    readonly property string shots: StandardPaths.writableLocation(StandardPaths.TempLocation).toString().replace(/^file:\/{2,3}/, "") + "/"
    Component { id: settingsComponent; SettingsPage { width: test.width; height: test.height } }
    Component { id: homeComponent; HomePage { width: test.width; height: test.height } }
    // Captures: the page over the window ground, as in the app.
    Component { id: settingsShot; Rectangle { width: test.width; height: test.height; color: Theme.bg; property alias page: sp; SettingsPage { id: sp; anchors.fill: parent } } }
    Component { id: homeShot; Rectangle { width: test.width; height: test.height; color: Theme.bg; property alias page: hp; HomePage { id: hp; anchors.fill: parent } } }
    Component { id: loginComponent; Views.Login { width: test.width; height: test.height } }
    Component { id: emptyComponent; EmptyState { mood: "sad"; title: "Error"; message: "Algo"; actionText: "Reintentar"; error: true } }
    Rectangle { id: ground; anchors.fill: parent; color: Theme.bg; z: -1 }

    function init() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.mode = "dark"
        Backend.Settings.colorTheme = "velo"
        Theme.palette = "velo"
        Backend.Settings.mascotEnabled = false
    }
    function cleanup() {
        Theme.mode = "system"
        Theme.palette = "velo"
        Backend.Settings.colorTheme = "velo"
        Backend.Settings.mascotEnabled = false
        Theme.windowFocused = true
    }

    function lum(c) {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }
    function ratio(a, b) {
        const la = lum(a), lb = lum(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    function mix(a, b, t) { return { r: a.r * (1 - t) + b.r * t, g: a.g * (1 - t) + b.g * t, b: a.b * (1 - t) + b.b * t } }
    function shoot(item, file) {
        let done = false
        verify(item.grabToImage(r => { r.saveToFile(shots + file); done = true }))
        tryVerify(() => done, 3000)
    }

    // ---------------------------------------------------------------- Ajustes
    function openAppearance() {
        const page = createTemporaryObject(settingsComponent, test)
        verify(page)
        wait(50)
        page.scrollTo("appearance")
        wait(Theme.motion.slow + 400)
        return page
    }
    function test_theme_cards_preview_on_hover_and_apply_on_click() {
        const page = openAppearance()
        const picker = findChild(page, "colorThemePicker")
        verify(picker)
        for (const name of Theme.palettes) verify(findChild(page, "colorTheme_" + name))
        const card = findChild(page, "colorTheme_cobalto")
        mouseMove(card, card.width / 2, card.height / 2)
        tryCompare(picker, "peek", "cobalto")
        compare(picker.preview.palette, "cobalto")
        compare(Backend.Settings.colorTheme, "velo")           // hover only previews
        mouseClick(card)
        compare(Backend.Settings.colorTheme, "cobalto")
        compare(card.Accessible.role, Accessible.RadioButton)
        mouseMove(page, 5, page.height - 5)
        tryCompare(picker, "peek", "")
        compare(picker.preview.palette, "cobalto")
    }
    function test_theme_cards_keyboard() {
        const page = openAppearance()
        const picker = findChild(page, "colorThemePicker")
        const first = findChild(page, "colorTheme_velo")
        first.forceActiveFocus(Qt.TabFocusReason)
        compare(picker.peek, "velo")
        keyClick(Qt.Key_Right)
        compare(picker.peek, "cobalto")
        keyClick(Qt.Key_Return)
        compare(Backend.Settings.colorTheme, "cobalto")
    }
    function test_mode_hover_previews_mode() {
        const page = openAppearance()
        const picker = findChild(page, "colorThemePicker")
        picker.peekMode = "light"
        compare(picker.preview.dark, false)
        picker.peekMode = ""
        compare(picker.preview.dark, Theme.dark)
    }
    function test_index_plate_follows_the_section() {
        const page = openAppearance()
        const plate = findChild(page, "settingsIndexIndicator")
        verify(plate && plate.visible)
        tryVerify(() => plate.target && plate.target.sectionKey === page.selectedSection, 1500)
        tryVerify(() => Math.abs(plate.y - (findChild(page, "settingsIndex").y + plate.target.y)) < 1, 2000)
    }
    function test_veli_waves_in_the_row_when_enabled_then_freezes() {
        const page = openAppearance()
        const loader = findChild(page, "mascotPreview")
        verify(loader && !loader.active)
        Backend.Settings.mascotEnabled = true
        verify(loader.item)
        const m = loader.item.mascot
        compare(m.oneShot, "wave")
        tryVerify(() => !m.live, 4000)                      // still after the wave
    }
    function test_spring_switch_toggles() {
        const page = openAppearance()
        const t = findChild(page, "mascotEnabledToggle")
        t.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Space)
        compare(Backend.Settings.mascotEnabled, true)
        verify(findChild(t, "springKnob"))
        keyClick(Qt.Key_Space)
        compare(Backend.Settings.mascotEnabled, false)
    }
    function test_empty_search_shows_veli_thinking() {
        const page = createTemporaryObject(settingsComponent, test)
        const field = findChild(page, "settingsSearch")
        field.text = "zzzxq"
        const empty = findChild(page, "settingsEmpty")
        tryVerify(() => empty.active && empty.item)
        compare(findChild(empty.item, "emptyStateVeli").pose, "think")
        const action = findChild(empty.item, "emptyStateAction")
        action.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Return)
        compare(field.text, "")
    }
    function test_capture_settings_two_presets() {
        const shot = createTemporaryObject(settingsShot, test)
        wait(50)
        shot.page.scrollTo("appearance")
        wait(Theme.motion.slow + 400)
        shoot(shot, "P5a-ajustes-velo-oscuro.png")
        mouseMove(findChild(shot, "colorTheme_lavanda"), 20, 20)
        wait(100)
        shoot(shot, "P5a-ajustes-hover-lavanda.png")
        mouseMove(shot, 5, shot.height - 5)
        Theme.mode = "light"
        Theme.palette = "atardecer"; Backend.Settings.colorTheme = "atardecer"
        wait(200)
        shoot(shot, "P5a-ajustes-atardecer-claro.png")
    }

    // ---------------------------------------------------------------- Inicio
    function test_wash_contrast_every_preset_mode_and_slot() {
        for (const mode of ["dark", "light"]) {
            Theme.mode = mode
            for (const name of Theme.palettes) {
                const c = Theme.paletteColors(name, mode === "dark")
                for (const slot of ["dawn", "morning", "afternoon", "night"]) {
                    const ground = mix(Qt.color(c.bg), Qt.color(Theme.p5a.wash[slot]), Theme.p5a.washAlpha[slot])
                    for (const t of ["textTertiary", "textSecondary", "accent"])
                        verify(ratio(Qt.color(c[t]), ground) >= 4.5, name + " " + mode + " " + slot + " " + t)
                }
                const lit = mix(Qt.color(c.bg), Qt.color(c.accent), Theme.p5a.lightAlpha)
                verify(ratio(Qt.color(c.textTertiary), lit) >= 4.5, "login light " + name + " " + mode)
            }
        }
    }
    function test_wash_follows_the_slot_and_never_loops() {
        const home = createTemporaryObject(homeComponent, test)
        home.updateGreeting(new Date(2026, 11, 2, 8, 0), () => 0.2)
        const wash = findChild(home, "homeWash")
        compare(wash.slot, "morning")
        tryCompare(findChild(home, "homeWash_morning"), "opacity", 1)
        home.updateGreeting(new Date(2026, 11, 2, 22, 0), () => 0.2)
        compare(wash.slot, "night")
        tryCompare(findChild(home, "homeWash_night"), "opacity", 1, 2000)
        tryCompare(findChild(home, "homeWash_morning"), "visible", false, 2000)
    }
    function test_capture_home_two_slots() {
        Backend.Account.signedIn = true
        const shot = createTemporaryObject(homeShot, test)
        shot.page.updateGreeting(new Date(2026, 11, 2, 8, 0), () => 0.2)
        wait(1600)
        shoot(shot, "P5a-inicio-manana-oscuro.png")
        shot.page.updateGreeting(new Date(2026, 11, 2, 2, 0), () => 0.2)
        wait(1400)
        shoot(shot, "P5a-inicio-madrugada-oscuro.png")
        Theme.mode = "light"
        shot.page.updateGreeting(new Date(2026, 11, 2, 22, 0), () => 0.2)
        wait(1400)
        shoot(shot, "P5a-inicio-noche-claro.png")
    }
    function test_shelf_peek_lifts_cover_and_grows_play() {
        Backend.Account.signedIn = true
        const home = createTemporaryObject(homeComponent, test)
        wait(1200)
        let card = null
        const stack = [home]
        while (stack.length && !card) {
            const it = stack.pop()
            if (it.artLift !== undefined && it.playDisc !== undefined && it.visible && it.width > 0) card = it
            else for (let i = 0; i < it.children.length; ++i) stack.push(it.children[i])
            if (it.contentItem && it.contentItem !== it && it instanceof Flickable) stack.push(it.contentItem)
        }
        if (!card) skip("no shelf card in the mock")
        verify(card.playDisc !== null || !card.playable)
        card.forceActiveFocus(Qt.TabFocusReason)
        verify(card.peeking)
        tryVerify(() => card.artLift.y < -1, 1500)
        Theme.reduceMotion = true
        verify(!card.peeking)
        tryCompare(card.artLift, "y", 0, 1500)
    }

    // ---------------------------------------------------------------- Login
    function test_login_lights_stop_in_background_and_veli_reacts() {
        const login = createTemporaryObject(loginComponent, test)
        login.reveal(true)
        verify(findChild(login, "veloLogo"))
        const lights = findChild(login, "loginLights")
        verify(lights.running)
        Theme.windowFocused = false
        verify(!lights.running)
        Theme.windowFocused = true
        Theme.performanceMode = true
        verify(!lights.running)
        Theme.performanceMode = false
        const veli = findChild(login, "loginVeli")
        compare(veli.pose, "")
        login.errorMessage = "No se pudo"
        compare(veli.pose, "sad")
        wait(900)
        shoot(login, "P5a-login.png")
    }

    // ---------------------------------------------------------------- EmptyState
    function test_empty_state_accessible_and_action() {
        const e = createTemporaryObject(emptyComponent, test)
        compare(e.Accessible.role, Accessible.AlertMessage)
        verify(e.Accessible.name.indexOf("Error") === 0)
        let hit = 0
        e.actionRequested.connect(() => ++hit)
        mouseClick(findChild(e, "emptyStateAction"))
        compare(hit, 1)
        Theme.performanceMode = true
        verify(!findChild(e, "emptyStateVeli").mascot.live)
        Theme.performanceMode = false
    }
}
