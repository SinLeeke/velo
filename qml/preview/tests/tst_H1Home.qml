import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/home"
import "../../components/library"

TestCase {
    id: test
    name: "H1Home"
    width: 900
    height: 620
    visible: true
    when: windowShown

    Component {
        id: homeComponent
        HomePage {
            width: test.width
            height: test.height
        }
    }

    property string savedName: ""
    property bool savedSignedIn: true
    property bool savedReduceMotion: false
    property bool savedPerf: false
    property bool savedFocused: false
    property bool savedVisible: false
    property bool savedPauseInBackground: false

    function init() {
        savedName = Backend.Account.displayName
        savedSignedIn = Backend.Account.signedIn
        savedReduceMotion = Theme.reduceMotion
        savedPerf = Theme.performanceMode
        savedFocused = Theme.windowFocused
        savedVisible = Theme.windowVisible
        savedPauseInBackground = Theme.pauseInBackground
        Theme.pauseInBackground = false
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Backend.Account.signedIn = true
        Backend.Account.displayName = "Juan"
    }

    function cleanup() {
        Backend.Account.displayName = savedName
        Backend.Account.signedIn = savedSignedIn
        Theme.reduceMotion = savedReduceMotion
        Theme.performanceMode = savedPerf
        Theme.windowFocused = savedFocused
        Theme.windowVisible = savedVisible
        Theme.pauseInBackground = savedPauseInBackground
    }

    // No greeting: the big title is the name of the piece in front, and says what it is.
    function test_title_is_the_piece_in_front() {
        const home = createTemporaryObject(homeComponent, test)
        verify(home !== null)
        const ring = findChild(home, "home_quickGrid"), title = findChild(home, "stageTitle"), meta = findChild(home, "stageMeta")
        tryVerify(() => ring.frontPiece !== null)
        tryCompare(title, "text", ring.frontPiece.name)
        verify(meta.text.startsWith(ring.frontPiece.type))
        home.arc.turn(1)
        tryCompare(title, "text", ring.frontPiece.name)
    }


    function test_reduce_motion_has_zero_displacement_and_hover_scale() {
        Theme.reduceMotion = true
        const home = createTemporaryObject(homeComponent, test)
        verify(home !== null)

        // The stage and the shelves are in place from the first frame under reduceMotion.
        const ring = findChild(home, "home_quickGrid")
        compare(ring.entrance, 1)
        compare(ring.position, ring.front)

        wait(50)             // the column is laid out
        const card = findChild(home, "homeFirstPlaylistCard")
        verify(card !== null)
        card.forceActiveFocus(Qt.TabFocusReason)
        mouseMove(card, card.width / 2, card.height / 2)
        tryCompare(card, "hovered", true)
        compare(card.scale, 1)

        // With motion enabled, hover lifts to 1.02 and press settles to 0.98
        Theme.reduceMotion = false
        mouseMove(home, 2, 2)
        mouseMove(card, card.width / 2, card.height / 2)
        tryCompare(card, "hovered", true)
        tryCompare(card, "scale", Theme.h1.shelfHoverScale)
        mousePress(card, card.width / 2, card.height / 2)
        tryCompare(card, "scale", Theme.h1.shelfPressScale)
        mouseRelease(card, card.width / 2, card.height / 2)
    }
}
