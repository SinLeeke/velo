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
        GreetingStore.reset()
    }

    function cleanup() {
        Backend.Account.displayName = savedName
        Backend.Account.signedIn = savedSignedIn
        Theme.reduceMotion = savedReduceMotion
        Theme.performanceMode = savedPerf
        Theme.windowFocused = savedFocused
        Theme.windowVisible = savedVisible
        Theme.pauseInBackground = savedPauseInBackground
        GreetingStore.reset()
    }

    function test_four_slots_titles_and_optional_name() {
        const home = createTemporaryObject(homeComponent, test)
        verify(home !== null)

        // 1) Madrugada (00:00–04:59): alternates between "¿Madrugando?" and "¿Todavía en pie?"
        Backend.Account.displayName = ""
        GreetingStore.reset()
        home.updateGreeting(new Date(2026, 11, 1, 2, 30), () => 0.0)
        compare(home.greeting, qsTr("¿Madrugando?"))
        verify(home.greetingPhrase !== "")

        // Repaint in the same slot keeps the exact same title and phrase
        const firstDawnPhrase = home.greetingPhrase
        home.updateGreeting(new Date(2026, 11, 1, 4, 59), () => 0.9)
        compare(home.greeting, qsTr("¿Madrugando?"))
        compare(home.greetingPhrase, firstDawnPhrase)

        // Next Madrugada slot alternates to "¿Todavía en pie?" and adds optional displayName
        home.updateGreeting(new Date(2026, 11, 2, 0, 15), () => 0.4)
        compare(home.greeting, qsTr("¿Todavía en pie?"))
        Backend.Account.displayName = "Juan"
        compare(home.greeting, qsTr("¿Todavía en pie, %1?").arg("Juan"))

        // 2) Mañana (05:00–11:59)
        home.updateGreeting(new Date(2026, 11, 2, 8, 0), () => 0.2)
        compare(home.greeting, qsTr("Buenos días, %1").arg("Juan"))
        Backend.Account.displayName = ""
        compare(home.greeting, qsTr("Buenos días"))

        // 3) Tarde (12:00–19:59)
        Backend.Account.displayName = "Lucía"
        home.updateGreeting(new Date(2026, 11, 2, 15, 45), () => 0.5)
        compare(home.greeting, qsTr("Buenas tardes, %1").arg("Lucía"))
        Backend.Account.signedIn = false
        compare(home.greeting, qsTr("Buenas tardes"))
        Backend.Account.signedIn = true

        // 4) Noche (20:00–23:59)
        Backend.Account.displayName = "Juan"
        home.updateGreeting(new Date(2026, 11, 2, 22, 10), () => 0.1)
        compare(home.greeting, qsTr("Buenas noches, %1").arg("Juan"))
        Backend.Account.displayName = "   "
        compare(home.greeting, qsTr("Buenas noches"))
    }

    function test_monday_and_friday_phrases_and_no_repeat() {
        // 2026-11-30 is Monday (getDay() === 1); 2026-12-01 is Tuesday (getDay() === 2)
        const mondayMorning = new Date(2026, 10, 30, 9, 0)
        const tuesdayMorning = new Date(2026, 11, 1, 9, 0)
        compare(mondayMorning.getDay(), 1)
        compare(tuesdayMorning.getDay(), 2)

        const mondayPool = GreetingStore.phrasesFor(mondayMorning)
        const tuesdayPool = GreetingStore.phrasesFor(tuesdayMorning)
        const mondayOnly = qsTr("Que la música haga la mitad del trabajo.")
        verify(mondayPool.indexOf(mondayOnly) >= 0)
        compare(tuesdayPool.indexOf(mondayOnly), -1)
        GreetingStore.reset()
        GreetingStore.refresh(mondayMorning, () => 0.99)
        compare(GreetingStore.phrase, mondayOnly)

        // 2026-12-04 is Friday (getDay() === 5); 2026-12-03 is Thursday (getDay() === 4)
        const fridayNight = new Date(2026, 11, 4, 21, 30)
        const thursdayNight = new Date(2026, 11, 3, 21, 30)
        compare(fridayNight.getDay(), 5)
        compare(thursdayNight.getDay(), 4)

        const fridayPool = GreetingStore.phrasesFor(fridayNight)
        const thursdayPool = GreetingStore.phrasesFor(thursdayNight)
        const fridayOnly = qsTr("Sube el volumen sin culpa.")
        verify(fridayPool.indexOf(fridayOnly) >= 0)
        compare(thursdayPool.indexOf(fridayOnly), -1)
        GreetingStore.reset()
        GreetingStore.refresh(fridayNight, () => 0.99)
        compare(GreetingStore.phrase, fridayOnly)

        // Never repeats the last seen phrase when advancing to a new slot of the same pool
        GreetingStore.reset()
        GreetingStore.refresh(new Date(2026, 11, 1, 14, 0), () => 0.0)
        const firstAfternoon = GreetingStore.phrase
        GreetingStore.refresh(new Date(2026, 11, 2, 14, 0), () => 0.0)
        verify(GreetingStore.phrase !== firstAfternoon)
    }

    function test_reduce_motion_has_zero_displacement_and_hover_scale() {
        Theme.reduceMotion = true
        const home = createTemporaryObject(homeComponent, test)
        verify(home !== null)

        // Greeting and shelves must not displace vertically under reduceMotion
        compare(home.greetingItem.titleShiftY, 0)
        compare(home.greetingItem.phraseShiftY, 0)
        const shelf = findChild(home, "home_quickGrid")
        compare(shelf.transform[0].y, 0)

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
