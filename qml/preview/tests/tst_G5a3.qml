import QtQuick
import QtTest
import QtCore
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/library"
import "../../components/nowplaying"
import "../../components/glass"

// G5a-3: the card's play disc stays on the cover (bottom left) at any width; the new slider
// style (pill thumb, light along the played part) and its Liquid Glass version (the thumb clears
// into a lens while held); the player's controls in glass groups. With the windows platform it
// saves %TEMP%/velo-g5a3-<view>-<mode>-<state>.png (Inicio at 1100 and 800 px, Reproduciendo).
TestCase {
    id: test
    name: "G5a3"
    when: windowShown
    visible: true
    width: 1100
    height: 683

    readonly property url blurArt: Qt.resolvedUrl("../../mock/assets/cover_teal_blur.png")
    readonly property url coverArt: Qt.resolvedUrl("../../mock/assets/cover_teal.png")

    Component { id: cardComponent; MediaCard { title: "Álbum de prueba"; uri: "spotify:album:g5a3" } }
    Component { id: seekComponent; SeekBar { x: 40; y: 40; width: 500; durationMs: 100000; positionMs: 40000; playing: true } }
    Component { id: transportComponent; TransportControls { x: 40; y: 120 } }
    Component { id: libraryComponent; Views.Library { width: test.width; height: test.height } }
    Component {
        id: nowPlayingComponent
        Item {
            width: test.width; height: test.height
            GlassBackdrop { anchors.fill: parent }
            Views.NowPlaying { anchors.fill: parent; ownsCredits: false }
        }
    }

    function init() {
        Backend.Account.signedIn = true
        Backend.Account.audioReady = true
        Backend.Settings.performanceMode = false
        Backend.Settings.coverBlur = true
        Backend.Settings.tintUi = false
        Backend.Settings.mascotEnabled = false
        Backend.Settings.showLyrics = false
        Theme.glass.managedByWindow = false
        Theme.glass.forceHighContrast = false
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.palette = "velo"
        Backend.Player.canControl = true
        Backend.Player.isPlaying = true
        Backend.Player.durationMs = 200000
        Backend.Player.positionMs = 74000
    }
    function cleanup() {
        setGlass(false)
        Theme.mode = "system"
        test.width = 1100
        Backend.Player.hasSession = false
        Backend.Player.blurUrl = ""
    }
    function setGlass(on) {
        Backend.Settings.glassEnabled = on
        Theme.glass.settingEnabled = on
    }
    function find(item, name) {
        const stack = [item]
        while (stack.length) {
            const it = stack.pop()
            if (it.objectName === name)
                return it
            for (let i = 0; it.children && i < it.children.length; ++i)
                stack.push(it.children[i])
        }
        return null
    }

    // ---- Bug 2: the disc sits inside the cover, bottom left, however narrow the card.
    function test_card_disc_stays_on_the_cover_data() { return [{ tag: "wide", w: 200 }, { tag: "narrow", w: 120 }] }
    function test_card_disc_stays_on_the_cover(data) {
        const card = createTemporaryObject(cardComponent, test, { x: 300, y: 80, width: data.w })
        mouseMove(card)
        tryCompare(card, "playShown", true)
        const play = find(card, "mediaCardPlay"), art = find(card, "mediaCardArt")
        const slot = play.parent             // its Loader: the place, without the entrance motion
        const o = slot.mapToItem(art, 0, 0)
        verify(o.x >= 0 && o.y >= 0, "disc at " + o.x + "," + o.y + " in " + art.width + "x" + art.height)
        verify(o.x + slot.width <= art.width + 0.5 && o.y + slot.height <= art.height + 0.5, "disc " + o.x + "," + o.y + " " + play.width + " in " + art.width + "x" + art.height)
        verify(o.x < art.width / 2, "disc on the left")
    }

    // ---- New slider style: pill thumb always; light along the played part while playing.
    function test_slider_thumb_is_a_pill_without_glass() {
        const seek = createTemporaryObject(seekComponent, test)
        const thumb = find(seek, "seekThumb"), pill = find(thumb, "glassThumbPill")
        verify(thumb.visible)
        mousePress(seek, seek.width * 0.4, seek.height / 2)
        verify(seek.dragging)
        compare(thumb.clear, false)          // no Glass: the pill stays a pill
        compare(pill.opacity, 1)
        mouseRelease(seek, seek.width * 0.4, seek.height / 2)
    }
    function test_slider_thumb_clears_into_a_lens_with_glass() {
        setGlass(true)
        const seek = createTemporaryObject(seekComponent, test)
        const thumb = find(seek, "seekThumb"), pill = find(thumb, "glassThumbPill")
        mousePress(seek, seek.width * 0.4, seek.height / 2)
        verify(thumb.clear)
        tryCompare(pill, "opacity", 0, 1500)
        tryVerify(() => thumb.grow > 1.3, 1500)
        mouseRelease(seek, seek.width * 0.4, seek.height / 2)
        tryCompare(pill, "opacity", 1, 1500)
        tryCompare(thumb, "grow", 1, 2000)
    }
    function test_sheen_stops_in_background_and_reduced_motion() {
        const seek = createTemporaryObject(seekComponent, test)
        const sweep = findChild(seek, "trackSheenSweep")
        tryCompare(sweep, "running", true, 1000)
        Theme.windowFocused = false
        compare(sweep.running, false)
        Theme.windowFocused = true
        compare(sweep.running, true)
        Theme.reduceMotion = true
        compare(sweep.running, false)
    }

    // ---- Controls: shuffle+previous and next+repeat share one glass each, only with Glass.
    function test_transport_groups() {
        const t = createTemporaryObject(transportComponent, test)
        const left = find(t, "npGlassLeft"), right = find(t, "npGlassRight")
        verify(left.visible && right.visible)     // satin capsules without Glass
        setGlass(true)
        verify(left.visible && right.visible)
        const shuffle = find(t, "npShuffleButton"), prev = find(t, "npPrevButton")
        const a = shuffle.mapToItem(t, 0, 0), b = prev.mapToItem(t, prev.width, prev.height)
        verify(left.x <= a.x && left.y <= a.y && left.x + left.width >= b.x && left.y + left.height >= b.y)
        mouseMove(prev)
        tryCompare(left, "hot", true)
        compare(right.hot, false)
    }

    function capture(item, name) {
        const temp = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.TempLocation).toString())
            .replace(/^file:\/\//, "").replace(/^\/(?=[A-Za-z]:)/, "")
        grabImage(item).save(temp + "/velo-g5a3-" + name + ".png")
    }
    function playSession() {
        Backend.Player.hasSession = true
        Backend.Player.blurUrl = blurArt
        Backend.Player.coverUrl = coverArt
        Backend.Player.title = "Midnight City"
        Backend.Player.artist = "M83"
    }
    function test_captures_data() {
        return [{ tag: "inicio-1100-oscuro", view: "home", w: 1100, mode: "dark" },
                { tag: "inicio-1100-claro", view: "home", w: 1100, mode: "light" },
                { tag: "inicio-800-oscuro", view: "home", w: 800, mode: "dark" },
                { tag: "reproduciendo-oscuro", view: "np", w: 1100, mode: "dark" },
                { tag: "reproduciendo-claro", view: "np", w: 1100, mode: "light" }]
    }
    function test_captures(data) {
        if (Qt.platform.pluginName !== "windows")
            skip("Glass shaders draw only with the windows platform")
        Theme.mode = data.mode
        test.width = data.w
        setGlass(true)
        playSession()
        const view = createTemporaryObject(data.view === "home" ? libraryComponent : nowPlayingComponent, test)
        verify(view)
        wait(1800)
        capture(view, data.tag + "-reposo")
        if (data.view === "home") {
            const art = find(view, "mediaCardArt")
            if (art) {
                mouseMove(art, art.width * 0.5, art.height * 0.5)
                wait(900)
                capture(view, data.tag + "-hover")
            }
        }
        // Drag the progress thumb: the lens bends the track under it.
        const seek = find(view, data.view === "home" ? "playerBarSeek" : "npSeekBar")
        verify(seek)
        mousePress(seek, seek.width * 0.37, seek.height / 2)
        mouseMove(seek, seek.width * 0.45, seek.height / 2)
        wait(60)
        mouseMove(seek, seek.width * 0.5, seek.height / 2)
        wait(500)
        capture(view, data.tag + "-arrastrando")
        mouseRelease(seek, seek.width * 0.5, seek.height / 2)
    }
}
