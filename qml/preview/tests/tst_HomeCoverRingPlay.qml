import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/home"
import "../../components/library"

// Verifies that the front cover play button in CoverRing (and home shelf cards) fits completely
// inside its cover with equal right and bottom margins (~4 % of cover side, min 10 px) across
// small, default and wide window sizes.
TestCase {
    id: test
    name: "HomeCoverRingPlay"
    width: 1100
    height: 680
    visible: true
    when: windowShown

    Component {
        id: homeComponent
        HomePage {}
    }

    property bool savedReduceMotion: false
    property bool savedPerf: false
    property bool savedFocused: false
    property bool savedVisible: false
    property bool savedPauseInBackground: false
    property real savedZoom: 1
    property real savedSide: 72
    property bool savedSignedIn: true
    property bool savedPremium: true
    property bool savedCanControl: true

    function init() {
        savedReduceMotion = Theme.reduceMotion
        savedPerf = Theme.performanceMode
        savedFocused = Theme.windowFocused
        savedVisible = Theme.windowVisible
        savedPauseInBackground = Theme.pauseInBackground
        savedZoom = Theme.zoom
        savedSide = Theme.stage.side
        savedSignedIn = Backend.Account.signedIn
        savedPremium = Backend.Account.isPremium
        savedCanControl = Backend.Player.canControl

        Theme.pauseInBackground = false
        Theme.reduceMotion = true
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.zoom = 1
        Theme.stage.side = Theme.stage.dock
        Backend.Account.signedIn = true
        Backend.Account.isPremium = true
        Backend.Player.canControl = true
    }

    function cleanup() {
        Theme.reduceMotion = savedReduceMotion
        Theme.performanceMode = savedPerf
        Theme.windowFocused = savedFocused
        Theme.windowVisible = savedVisible
        Theme.pauseInBackground = savedPauseInBackground
        Theme.zoom = savedZoom
        Theme.stage.side = savedSide
        Backend.Account.signedIn = savedSignedIn
        Backend.Account.isPremium = savedPremium
        Backend.Player.canControl = savedCanControl
    }

    function verifyFrontPlayFitsCover(home, label) {
        const ring = findChild(home, "home_quickGrid")
        verify(ring !== null, label + ": CoverRing not found")
        tryVerify(() => ring.frontPiece !== null, 2000, label + ": frontPiece not ready")
        const tile = findChild(home, "homeQuickTile" + ring.frontIndex)
        verify(tile !== null && tile.art !== null, label + ": front tile or art not found")

        let play = null
        tryVerify(() => {
            play = findChild(tile, "homeQuickPlay")
            return play !== null && play.visible && play.width > 0 && tile.art.width > 0
        }, 2000, label + ": front play button not ready")

        const art = tile.art
        const artTL = art.mapToItem(home, 0, 0)
        const artBR = art.mapToItem(home, art.width, art.height)
        const playTL = play.mapToItem(home, 0, 0)
        const playBR = play.mapToItem(home, play.width, play.height)

        const artSide = artBR.x - artTL.x
        const rightMargin = artBR.x - playBR.x
        const bottomMargin = artBR.y - playBR.y
        const expectedMargin = Math.max(10, Math.round(artSide * 0.04))

        verify(playTL.x >= artTL.x, label + ": play button overflows left edge")
        verify(playTL.y >= artTL.y, label + ": play button overflows top edge")
        verify(playBR.x <= artBR.x, label + ": play button overflows right edge (rightMargin=" + rightMargin + ")")
        verify(playBR.y <= artBR.y, label + ": play button overflows bottom edge (bottomMargin=" + bottomMargin + ")")
        verify(rightMargin >= 9.5, label + ": rightMargin below 10 px (" + rightMargin + ")")
        verify(bottomMargin >= 9.5, label + ": bottomMargin below 10 px (" + bottomMargin + ")")
        verify(Math.abs(rightMargin - bottomMargin) <= 1.0,
               label + ": rightMargin (" + rightMargin + ") differs from bottomMargin (" + bottomMargin + ")")
        verify(Math.abs(rightMargin - expectedMargin) <= 1.5,
               label + ": rightMargin (" + rightMargin + ") differs from expected (" + expectedMargin + ")")
    }

    function test_front_cover_play_button_fits_inside_cover_at_all_sizes() {
        const home = createTemporaryObject(homeComponent, test, { width: 940, height: 560 })
        verify(home !== null, "failed to create HomePage")
        const sizes = [
            { w: 940, h: 560 },
            { w: 1100, h: 680 },
            { w: 1911, h: 1027 }
        ]
        for (const s of sizes) {
            const label = s.w + "x" + s.h
            home.width = s.w
            home.height = s.h
            wait(0)
            verifyFrontPlayFitsCover(home, label)

            // Advancing the ring brings another cover to the front; its play button must also fit.
            home.arc.turn(1)
            wait(0)
            verifyFrontPlayFitsCover(home, label + " after turn")
        }
    }

    function test_shelf_card_play_button_fits_inside_cover() {
        const home = createTemporaryObject(homeComponent, test, { width: 1100, height: 680 })
        verify(home !== null)
        wait(50)
        const card = findChild(home, "homeFirstPlaylistCard")
        verify(card !== null && card.artItem !== null)
        card.forceActiveFocus(Qt.TabFocusReason)
        tryVerify(() => card.playShown, 1000)

        let play = null
        tryVerify(() => {
            play = findChild(card, "mediaCardPlay")
            return play !== null && play.visible && play.width > 0
        }, 2000)

        const art = card.artItem
        const artTL = art.mapToItem(home, 0, 0)
        const artBR = art.mapToItem(home, art.width, art.height)
        const playTL = play.mapToItem(home, 0, 0)
        const playBR = play.mapToItem(home, play.width, play.height)

        verify(playTL.x >= artTL.x)
        verify(playTL.y >= artTL.y)
        verify(playBR.x <= artBR.x)
        verify(playBR.y <= artBR.y)
    }
}
