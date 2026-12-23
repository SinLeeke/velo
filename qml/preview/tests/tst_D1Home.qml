import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../components/library"

TestCase {
    id: test
    name: "D1Home"
    width: 800
    height: 540
    visible: true
    when: windowShown

    ListModel { id: emptyModel }
    ListModel {
        id: cachedMixes
        ListElement { mixId: "cached"; name: "Mix"; description: ""; imageUrl: "" }
    }
    Component { id: pageComponent; HomePage { anchors.fill: parent } }

    function test_hidden_mixes_do_not_hide_the_loading_skeleton() {
        const library = Backend.Library
        const modelNames = ["quickAccess", "madeForYou", "recent", "savedAlbums", "playlists",
            "topArtists", "topTracks", "recommendedTracks", "forYou"]
        const originalModels = modelNames.map(name => library[name])
        const originalAvailability = library.forYouAvailable
        const originalStatus = library.madeForYouStatus
        const originalDj = Backend.Player.djAvailable
        try {
            for (const name of modelNames)
                library[name] = emptyModel
            library.forYou = cachedMixes
            library.forYouAvailable = false
            library.madeForYouStatus = "loading"
            Backend.Player.djAvailable = false

            const page = createTemporaryObject(pageComponent, test)
            verify(page !== null)
            const mixes = findChild(page, "home_mixList")
            compare(mixes.count, 1)
            compare(mixes.visible, false)
            compare(findChild(page, "homeSkeleton").visible, true,
                "Home is loading and has no visible content")
        } finally {
            for (let i = 0; i < modelNames.length; ++i)
                library[modelNames[i]] = originalModels[i]
            library.forYouAvailable = originalAvailability
            library.madeForYouStatus = originalStatus
            Backend.Player.djAvailable = originalDj
        }
    }
}
