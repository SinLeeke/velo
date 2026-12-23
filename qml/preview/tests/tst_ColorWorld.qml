import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../theme/trio.js" as Trio
import "../../components/glass"

// One song, one light: every colour of the app comes out of a trio, and a song change crosses to
// the next one. The numbers for the whole wheel live in scripts/check_contrast.py.
TestCase {
    id: test
    name: "ColorWorld"
    when: windowShown
    width: 600
    height: 400

    readonly property var gold: ({ base: "#EDAF33", glow: "#EDAF33", colors: ["#EDAF33", "#E7DED0", "#C08A47", "#795941", "#1F1A12"] })
    readonly property var red: ({ base: "#DC292A", glow: "#DC292A", colors: ["#DC292A", "#000000", "#68251A", "#C6744A"] })

    Component { id: bodyC; ButtonBody { width: 120; height: 40 } }

    function init() {
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.mode = "dark"
        Theme.palette = "lavanda"
        Theme.tintUi = true
        Backend.Player.hasSession = false
    }
    function cleanup() {
        Theme.palette = "velo"
        Theme.mode = "system"
        Backend.Player.hasSession = false
    }
    function wear(p) {
        const full = { veilDark: "#201008", veilLight: "#F0E0C8", inkDark: "#FFFFFF", inkLight: "#000000" }
        for (const k in p) full[k] = p[k]
        Theme.setCoverPalette(full)
        Backend.Player.hasSession = true
    }
    function ratio(a, b) { return Trio.ratio(a, b) }

    function test_every_preset_reads_data() {
        const rows = []
        for (const name of ["velo", "cobalto", "atardecer", "grafito", "lavanda", "ambar"])
            for (const mode of ["dark", "light"]) rows.push({ tag: name + " " + mode, name: name, mode: mode })
        return rows
    }
    function test_every_preset_reads(d) {
        Theme.palette = d.name
        Theme.mode = d.mode
        for (const ground of [Theme.bg, Theme.surface1, Theme.surface2, Theme.surface3]) {
            for (const ink of [Theme.text, Theme.textSecondary, Theme.textTertiary, Theme.accent, Theme.blendText])
                verify(ratio(ink, ground) >= 4.5, d.tag + " " + ink + " on " + ground)
            verify(ratio(Theme.controlBorder, ground) >= 3)
        }
        verify(ratio(Theme.accentFillInk, Theme.accentFill) >= 4.5)
        verify(ratio(Theme.blendInk, Theme.blendA) >= 4.5 && ratio(Theme.blendInk, Theme.blendB) >= 4.5)
    }
    // A dark yellow is brown: the grounds of a gold song carry almost no colour, its light all of it.
    function test_gold_is_light_not_ground() {
        wear(gold)
        tryVerify(() => Theme.light.gold > 0.9, 3000)
        verify(Trio.lch(Theme.bg).c < 0.015 && Trio.lch(Theme.bg).l < 0.17)
        verify(Trio.lch(Theme.light.a).c > 0.10 && Trio.lch(Theme.light.a).l > 0.6)
        verify(Trio.lch(Theme.blendA).l > 0.7)
        wear(red)
        tryVerify(() => Theme.light.gold < 0.6, 3000)
    }
    function test_a_song_change_crosses() {
        wear(gold)
        tryVerify(() => Qt.colorEqual(Theme.accent, Theme._p.accent), 3000)
        const before = String(Theme.light.a)
        wear(red)
        compare(String(Theme.light.a), before, "it leaves from the song before")
        wait(Theme.motion.songFade / 2)
        verify(String(Theme.light.a) !== before && !Qt.colorEqual(Theme.light.a, Theme._p.lightA), "half way")
        tryVerify(() => Qt.colorEqual(Theme.light.a, Theme._p.lightA), 3000)
    }
    function test_mode_and_preset_change_at_once() {
        const dark = String(Theme.bg)
        Theme.mode = "light"
        verify(String(Theme.bg) !== dark && Qt.colorEqual(Theme.bg, Theme._p.bg))
        Theme.palette = "ambar"
        verify(Qt.colorEqual(Theme.accent, Theme._p.accent))
    }
    function test_modo_rendimiento_the_song_changes_at_once() {
        Theme.performanceMode = true
        compare(Theme.motion.songFade, 0)
        wear(gold)
        verify(Qt.colorEqual(Theme.light.a, Theme._p.lightA))
    }
    // The button body: calm at rest, lit when pointed at, a plain bordered piece in Modo rendimiento.
    function test_button_body_states() {
        const b = createTemporaryObject(bodyC, test)
        const fx = () => findChild(b, "buttonRelief")
        verify(fx() && fx().glow < 0.5 && fx().hot === 0)
        b.hot = true
        tryCompare(fx(), "hot", 1)
        b.hot = false
        tryCompare(fx(), "hot", 0)
        b.kind = "primary"
        compare(fx().glow, 1)
        b.kind = "ghost"
        tryVerify(() => fx() === null)
        b.kind = "secondary"
        Theme.performanceMode = true
        tryVerify(() => fx() === null)
    }
}
