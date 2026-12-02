import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../components/library"
import "../../components"
import "../../theme"

TestCase {
    id: test
    name: "P5b"
    when: windowShown
    visible: true
    width: 750
    height: 450
    Item { id: host; width: 750; height: 450 }
    Component { id: artistComponent; ArtistPage { width: host.width; height: host.height; artistId: "p5b-artist" } }
    Component { id: searchComponent; SearchPage { width: host.width; height: host.height } }
    Component { id: profileComponent; ProfilePage { width: host.width; height: host.height } }
    Component { id: toastComponent; Toast { width: 400 } }
    property bool reducedBefore

    function init() { reducedBefore = Theme.reduceMotion; Theme.reduceMotion = true }
    function cleanup() { Theme.reduceMotion = reducedBefore }

    function test_artist_radio_and_dj() {
        Backend.Library.openArtist("p5b-artist")
        const page = createTemporaryObject(artistComponent, host)
        wait(0)
        const radio = findChild(page, "artistRadioButton")
        const dj = findChild(page, "artistDjButton")
        verify(radio && dj, "Radio and DJ sit beside Seguir")
        compare(radio.Accessible.name.indexOf("Radio de"), 0)
        if (dj.enabled) {
            dj.clicked()
            compare(Backend.Actions.lastDjRequest, Backend.Library.currentTitle)
        }
        const pinned = findChild(page, "artistPinnedTitle")
        verify(pinned && !pinned.pinned, "the pinned name waits until the header scrolls away")
    }

    function test_search_indicator_follows_the_chip() {
        Backend.Library.search("p5b")
        const page = createTemporaryObject(searchComponent, host)
        tryCompare(Backend.Library, "searchLoading", false)
        const bar = findChild(page, "searchCategoryIndicator")
        verify(bar)
        if (!bar.visible) skip("no results in the mock for this query")
        const x0 = bar.x
        Backend.Library.setSearchType("artist")
        wait(0)
        verify(bar.x !== x0, "the indicator slides to the selected chip")
        Backend.Library.setSearchType("all")
    }

    function test_profile_ring_and_counts_land_on_the_real_value() {
        Backend.Library.openProfile("")
        const page = createTemporaryObject(profileComponent, host)
        verify(findChild(page, "profileAccentRing"))
        tryCompare(page, "ready", true)
        // Reducir movimiento: no rolling, the real counts at once.
        if (Backend.Library.profileFollowers >= 0) compare(Math.round(page.followersShown), Backend.Library.profileFollowers)
    }

    function test_toast_swipe_short_springs_back_long_dismisses() {
        const toast = createTemporaryObject(toastComponent, test)
        toast.show("hola", "", "notice")
        verify(toast.shown)
        const swipe = findChild(toast, "toastSwipe")
        verify(swipe)
        const y = toast.height / 2
        mousePress(toast, 40, y)
        for (let i = 1; i <= 10; ++i) mouseMove(toast, 40 + i * Theme.p5b.swipe / 5, y)
        verify(swipe.active)
        mouseRelease(toast, 40 + Theme.p5b.swipe * 2, y)
        tryCompare(toast, "shown", false)
    }
}
