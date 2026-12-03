import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

TestCase {
    id: test
    name: "V6Captures"
    when: windowShown
    visible: true
    width: 1440
    height: 900
    Component { id: library; Views.Library { anchors.fill: parent } }
    Component { id: stage; Views.NowPlaying { anchors.fill: parent } }

    function initTestCase() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Backend.Settings.coverBlur = true
        Backend.Settings.showLyrics = true
        Backend.Lyrics.status = "synced"
        Theme.reduceMotion = true
    }

    function applyCoverPalette() {
        Theme.setCoverPalette({
            base: Backend.Player.paletteBase, glow: Backend.Player.paletteGlow,
            veilDark: Backend.Player.paletteVeilDark, veilLight: Backend.Player.paletteVeilLight,
            inkDark: Backend.Player.paletteInkDark, inkLight: Backend.Player.paletteInkLight,
            colors: Backend.Player.paletteColors
        })
    }

    function test_capture_data() {
        const rows = []
        for (const mode of ["dark", "light"]) {
            for (const glass of [false, true]) {
                for (const panel of [false, true]) {
                    const tag = [panel ? "panel" : "reproduciendo", mode, glass ? "glass" : "plano"].join("-")
                    rows.push({tag, mode, glass, panel})
                }
            }
        }
        return rows
    }

    function test_capture(data) {
        Theme.mode = data.mode
        applyCoverPalette()
        Backend.Settings.glassEnabled = data.glass
        const item = createTemporaryObject(data.panel ? library : stage, test)
        verify(item)
        if (data.panel) {
            item.sidePanelWanted = true
            const fx = findChild(item.sidePanel, "sidePanelFx")
            verify(item.sidePanel.shown && fx.visible)
            tryVerify(() => fx.y > findChild(item.sidePanel, "sidePanelCover").y)
            verify(fx.y + fx.height <= findChild(item.sidePanel, "sidePanelLyrics").y)
        } else {
            tryVerify(() => findChild(item, "npCover").hasArt)
            verify(findChild(item, "npFxButton").visible)
        }
        waitForRendering(item)
        wait(250)
        const path = StandardPaths.writableLocation(StandardPaths.TempLocation).toString()
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        const image = grabImage(item)
        compare(image.width, test.width)
        // Qt's offscreen software scene graph cannot draw the album's ShapePath.fillItem.
        // Keep the native render for visual review; both backends exercise the layout above.
        if (Qt.platform.pluginName !== "offscreen")
            image.save(decodeURIComponent(path) + "/velo-v6-" + data.tag + ".png")
    }
}
