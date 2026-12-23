import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/window"
import "../../components/controls"
import "../../components/nowplaying"

// Light ↔ dark floods the window from the button (components/window/ThemeReveal.qml): the theme
// flips once, under the photo; asking again halfway turns round without a second photo; nothing is
// left running. The pixels are checked only where there is a GPU (qmltestrunner -platform windows).
Item {
    id: stage
    width: 640; height: 420

    Item {
        id: scene
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: Theme.dark ? "#101014" : "#F4F4F8" }
        Item { id: button; x: 580; y: 10; width: 34; height: 34 }
        ToolPill { id: pill; x: 20; y: 60; onThemeClicked: Backend.Settings.theme = Theme.dark ? "light" : "dark" }
        VSegmented {
            id: choice
            x: 20; y: 120
            name: "Tema"
            model: [{ value: "light", label: "Claro" }, { value: "dark", label: "Oscuro" }]
            current: Backend.Settings.theme
        }
        ThemeReveal { id: reveal; anchors.fill: parent; z: 10; source: scene; crossfade: fade }
        SnapshotFade { id: fade; anchors.fill: parent; z: 9; source: scene }
    }
    SignalSpy { id: opened; target: reveal; signalName: "opened" }
    SignalSpy { id: finished; target: reveal; signalName: "finished" }

    TestCase {
        name: "ThemeReveal"
        when: windowShown
        readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
        property int flips: 0
        property bool hidden: true          // the photo was over the window whenever the theme flipped

        function init() {
            Theme.reduceMotion = false; Theme.performanceMode = false; Theme.playing = true
            Theme.windowVisible = true; Theme.windowFocused = true
            Theme.palette = "lavanda"; Theme.mode = "dark"; Backend.Settings.theme = "dark"
            reveal.supported = true
            flips = 0; hidden = true
            opened.clear(); finished.clear()
        }
        function cleanup() {
            reveal.settle()
            Theme.reduceMotion = false; Theme.performanceMode = false
            Theme.revealFrom = null; Theme.palette = "velo"; Theme.mode = "system"
            Backend.Settings.theme = "dark"
            stage.width = 640
        }
        // What Main.applyTheme does.
        function ask(mode) {
            Backend.Settings.theme = mode
            reveal.run(() => {
                const before = Theme.dark
                Theme.mode = Backend.Settings.theme
                if (Theme.dark === before) return               // the setting, not the colours
                flips += 1
                hidden = hidden && reveal.effect.visible && reveal.effect.cover === 1 && Theme.flipping
            }, mode === "dark", button)
        }
        function atRest() {
            compare(reveal.phase, "idle")
            verify(!reveal.effect.visible)
            verify(!reveal.clock.running)
            compare(reveal.effect.photo.sourceItem, null)       // the texture is gone
            verify(!Theme.flipping)
        }

        function test_floods_from_the_button_and_leaves_nothing() {
            ask("light")
            compare(reveal.phase, "shoot")
            verify(Theme.dark)                                  // the photo is of the old theme
            tryCompare(opened, "count", 1, 3000)
            verify(!Theme.dark)                                 // ready before it starts to open
            compare(flips, 1)
            verify(hidden)
            compare(reveal.effect.origin, Qt.point(597, 27))
            compare(reveal.effect.dawn, 1)
            tryCompare(finished, "count", 1, 3000)
            compare(flips, 1)
            atRest()
            ask("dark")
            tryCompare(finished, "count", 2, 4000)
            compare(reveal.effect.dawn, 0)
            verify(Theme.dark)
            atRest()
        }

        function test_asked_back_halfway_returns_with_the_same_photo() {
            ask("light")
            tryCompare(opened, "count", 1, 3000)
            const seed = reveal.effect.seed
            wait(50)
            ask("dark")
            compare(reveal.phase, "back")
            verify(reveal.effect.t > 0 && reveal.effect.t < 1, "turns round where it was: " + reveal.effect.t)
            verify(!Theme.dark)                                 // flips only once the liquid is home
            wait(20)
            ask("light")                                        // and a third time
            compare(reveal.phase, "open")
            ask("dark")
            tryCompare(finished, "count", 1, 3000)
            compare(reveal.effect.seed, seed)                   // never photographed again
            verify(Theme.dark)
            verify(hidden)
            compare(flips, 2)
            atRest()
        }

        function test_change_of_mind_before_it_moves() {
            ask("light")
            ask("dark")
            verify(Theme.dark)
            compare(opened.count, 0)
            atRest()
        }

        function test_asked_again_when_it_is_already_home() {
            ask("light")
            tryCompare(opened, "count", 1, 3000)
            ask("dark")
            tryVerify(() => reveal.leaving, 3000)
            ask("light")
            tryCompare(opened, "count", 2, 3000)
            verify(!Theme.dark)
            tryVerify(() => reveal.phase === "idle", 3000)
            verify(!Theme.dark)
            atRest()
        }

        function test_same_side_keeps_the_setting() {
            ask("light")
            tryCompare(opened, "count", 1, 3000)
            Backend.Settings.theme = "system"
            reveal.run(() => { flips += 10 }, false, null)      // "system" while Windows is light
            compare(flips, 11)                                  // applied at once, nothing restarts
            compare(reveal.phase, "open")
        }

        function test_interrupted_lands_on_what_was_asked_data() {
            return [
                { tag: "resized before the flip", when: 0, act: () => { stage.width = 600 } },
                { tag: "resized while it opens", when: 1, act: () => { stage.width = 600 } },
                { tag: "reduce motion", when: 1, act: () => { Theme.reduceMotion = true } },
                { tag: "performance mode", when: 1, act: () => { Theme.performanceMode = true } },
                { tag: "window hidden", when: 1, act: () => { Theme.windowVisible = false } }
            ]
        }
        function test_interrupted_lands_on_what_was_asked(d) {
            ask("light")
            if (d.when)
                tryCompare(opened, "count", 1, 3000)
            d.act()
            verify(!Theme.dark)
            compare(flips, 1)
            atRest()
        }

        function test_only_with_motion_and_a_gpu() {
            verify(reveal.ready)
            Theme.reduceMotion = true
            verify(!reveal.ready)
            Theme.reduceMotion = false
            Theme.performanceMode = true
            verify(!reveal.ready)
            Theme.performanceMode = false
            reveal.supported = false
            verify(!reveal.ready)
        }

        function test_the_buttons_say_where_it_is_born() {
            const tool = pill.themeButton
            mouseClick(tool)
            compare(Backend.Settings.theme, "light")
            reveal.run(() => { Theme.mode = "light" }, false, tool)
            tryCompare(opened, "count", 1, 3000)
            compare(reveal.effect.origin, tool.mapToItem(reveal, tool.width / 2, tool.height / 2))
            compare(reveal.glyph, tool.contentItem)             // its sun or moon takes part
            tryCompare(finished, "count", 1, 3000)
            compare(tool.contentItem.rotation, 0)
            compare(tool.contentItem.scale, 1)

            opened.clear()                                      // the segment chosen in Ajustes
            Theme.mode = "dark"
            verify(choice.selectedItem)
            reveal.run(() => { Theme.mode = "light" }, false, choice)
            tryCompare(opened, "count", 1, 3000)
            const at = choice.selectedItem.mapToItem(reveal, choice.selectedItem.width / 2, choice.selectedItem.height / 2)
            compare(reveal.effect.origin, Qt.point(at.x, at.y))
        }

        function test_wave_colours() {
            function hue(c) { return c.hslHue * 360 }
            Theme.tintUi = true
            const covers = Theme.cover.colors, base = Theme.cover.base, glow = Theme.cover.glow
            Theme.cover.colors = ["#9A9A9A", "#3A3A3A"]; Theme.cover.base = "#9A9A9A"; Theme.cover.glow = "#636363"
            const vivid = c => c.hslSaturation > 0.25
            tryVerify(() => vivid(Theme.reveal.tones().a) && vivid(Theme.reveal.tones().b), 3000)   // a grey cover: never a grey wave
            Theme.cover.colors = ["#DC292A", "#68251A"]; Theme.cover.base = "#DC292A"; Theme.cover.glow = "#C6744A"
            tryVerify(() => { const h = hue(Theme.reveal.tones().a); return h < 30 || h > 340 }, 3000)   // a red one: its own
            compare(Theme.reveal.tones().pop, Theme.trio.pop)
            Theme.cover.colors = covers; Theme.cover.base = base; Theme.cover.glow = glow
        }

        function test_pixels() {
            if (!gpu) skip("needs a GPU")
            const luma = (img, x, y) => 0.3 * img.red(x, y) + 0.59 * img.green(x, y) + 0.11 * img.blue(x, y)
            for (const mode of ["light", "dark"]) {
                const fresh = mode === "light" ? v => v > 200 : v => v < 60, old = mode === "light" ? v => v < 60 : v => v > 200
                opened.clear(); finished.clear()
                ask(mode)
                tryCompare(reveal, "phase", "hold", 2000)
                verify(old(luma(grabImage(scene), 200, 300)), mode + ": the photo covers the flip")
                tryCompare(opened, "count", 1, 3000)
                reveal.halting = true; reveal.clock.stop()
                reveal.effect.seed = 0.37                       // the same edge every time
                reveal.effect.t = 0.5; wait(40)
                let img = grabImage(scene)
                verify(fresh(luma(img, 597, 27)), mode + ": the button already shows the new theme")
                verify(old(luma(img, 6, 414)), mode + ": the far corner still shows the old one")
                reveal.effect.t = 1; wait(40)
                img = grabImage(scene)
                for (const p of [[6, 414], [6, 6], [320, 210], [634, 414]])
                    verify(fresh(luma(img, p[0], p[1])), mode + ": nothing left at " + p)
                reveal.halting = false
                reveal.settle()
                atRest()
            }
        }
    }
}
