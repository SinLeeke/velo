import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/library"
import "../../components/flight"

TestCase {
    id: test
    name: "V5"
    when: windowShown
    visible: true
    width: 1120
    height: 720

    readonly property url tealCover: Qt.resolvedUrl("../../mock/assets/cover_teal.png")
    readonly property url greenCover: Qt.resolvedUrl("../../mock/assets/cover_green.png")

    Component {
        id: libraryComponent
        Views.Library { width: test.width; height: test.height }
    }
    Component {
        id: barComponent
        LibraryPlayerBar { width: test.width; height: Theme.size.playerBar }
    }
    Component {
        id: npComponent
        Views.NowPlaying { width: test.width; height: test.height; ownsCredits: false }
    }
    Component {
        id: rowComponent
        TrackRow {
            width: 520
            index: 0
            uri: "spotify:track:v5-a"
            title: "Canción A"
            artist: "Artista A"
            album: "Álbum A"
            durationMs: 200000
            imageUrl: ""
            liked: false
            addedLabel: ""
            artistId: "a1"
            albumId: "al1"
            titleWidth: 240
        }
    }
    Component {
        id: cardComponent
        MediaCard {
            width: Theme.library.cardWidth
            title: "Estante V5"
            subtitle: "Mix"
            uri: "spotify:track:v5-card"
            playable: true
        }
    }

    function init() {
        test.height = 720
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.pauseInBackground = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = true
        Backend.Account.signedIn = true
        Backend.Player.hasSession = true
        Backend.Player.canControl = true
        Backend.Player.isPlaying = true
        Backend.Player.djSpeaking = false
        Backend.Player.remote = false
        Backend.Player.durationMs = 240000
        Backend.Player.positionMs = 60000
        Backend.Player.trackUri = "spotify:track:mock"
        Backend.Player.liked = false
        Backend.Settings.showLyrics = true
        Backend.Lyrics.status = "synced"
    }

    function cleanup() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.pauseInBackground = false
        Backend.Player.trackUri = "spotify:track:mock"
        Backend.Player.liked = true
        Backend.Settings.showLyrics = true
    }

    function make(comp, props) {
        const obj = createTemporaryObject(comp, test, props || {})
        verify(obj !== null)
        wait(0)
        return obj
    }

    function test_flight_starts_and_lands_on_player_bar() {
        const lib = make(libraryComponent)
        const bar = findChild(lib, "libraryPlayerBar")
        const flight = lib.songFlight
        verify(bar !== null && flight !== null)
        verify(flight.z < 50, "flight overlay stays below Veli z:50")

        // Without cover art: must NOT fly.
        const rowNoArt = createTemporaryObject(rowComponent, lib, { x: 420, y: 140, imageUrl: "" })
        rowNoArt.play()
        compare(flight.flying, false)

        // TrackRow with cover art: peels off, arcs and lands on the player bar tile.
        const row = createTemporaryObject(rowComponent, lib, {
            x: 560, y: 150, uri: "spotify:track:v5-1", imageUrl: tealCover.toString()
        })
        wait(10)
        row.play()
        compare(flight.flying, true)
        compare(flight.flightCount, 1)
        compare(flight.activeUri, "spotify:track:v5-1")

        const startDist = Math.hypot(flight.currentCenter.x - flight.p3.x,
                                     flight.currentCenter.y - flight.p3.y)
        verify(startDist > 120)

        tryCompare(flight, "flying", false, 2000)
        compare(flight.landedCount, 1)
        compare(bar.receivedFlights, 1)
        fuzzyCompare(flight.currentCenter.x, flight.p3.x, 1.0)
        fuzzyCompare(flight.currentCenter.y, flight.p3.y, 1.0)

        // MediaCard in a shelf also launches and lands on the bar.
        const card = createTemporaryObject(cardComponent, lib, {
            x: 680, y: 180, artSource: greenCover
        })
        wait(10)
        card.play()
        compare(flight.flying, true)
        tryCompare(flight, "flying", false, 2000)
        compare(flight.landedCount, 2)
        compare(bar.receivedFlights, 2)
    }

    function test_flight_redirection_mid_air_has_no_jump() {
        const lib = make(libraryComponent)
        const bar = findChild(lib, "libraryPlayerBar")
        const flight = lib.songFlight

        const rowA = createTemporaryObject(rowComponent, lib, {
            x: 720, y: 110, uri: "spotify:track:v5-first", imageUrl: tealCover.toString()
        })
        const rowB = createTemporaryObject(rowComponent, lib, {
            x: 300, y: 380, uri: "spotify:track:v5-second", imageUrl: greenCover.toString()
        })
        wait(10)

        rowA.play()
        compare(flight.flying, true)
        tryVerify(() => flight.progress > 0.16 && flight.progress < 0.65, 1000)

        const midPos = Qt.point(flight.currentCenter.x, flight.currentCenter.y)
        const midScale = flight.currentScale

        // Touch another song mid-flight: must redirect from live position/scale without jumping.
        rowB.play()
        compare(flight.flying, true)
        compare(flight.redirectCount, 1)
        compare(flight.activeUri, "spotify:track:v5-second")
        const jumpPx = Math.hypot(flight.currentCenter.x - midPos.x, flight.currentCenter.y - midPos.y)
        verify(jumpPx < 1.0, "expected zero jump on redirect, got " + jumpPx + " px")
        verify(Math.abs(flight.currentScale - midScale) < 0.02, "expected continuous scale on redirect")

        tryCompare(flight, "flying", false, 2000)
        compare(flight.landedCount, 1)
        verify(bar.receivedFlights >= 1)
        compare(String(bar.coverFront.source), String(greenCover))
    }

    function test_reduce_motion_no_flight() {
        Theme.reduceMotion = true
        Theme.performanceMode = false
        const lib = make(libraryComponent)
        const bar = findChild(lib, "libraryPlayerBar")
        const flight = lib.songFlight
        const row = createTemporaryObject(rowComponent, lib, {
            x: 500, y: 160, uri: "spotify:track:v5-rm", imageUrl: greenCover.toString()
        })
        wait(10)

        row.play()
        compare(flight.flying, false, "Reducir movimiento: sin vuelo espacial")
        compare(flight.flightCount, 0)
        compare(bar.reducedFades, 1, "Reducir movimiento: fundido suave en la barra")
    }

    function test_performance_mode_no_flight() {
        Theme.performanceMode = true
        Theme.reduceMotion = false
        const lib = make(libraryComponent)
        const bar = findChild(lib, "libraryPlayerBar")
        const flight = lib.songFlight
        const row = createTemporaryObject(rowComponent, lib, {
            x: 500, y: 160, uri: "spotify:track:v5-perf", imageUrl: tealCover.toString()
        })
        wait(10)

        row.play()
        compare(flight.flying, false, "Modo rendimiento: sin vuelo")
        compare(flight.flightCount, 0)
        compare(bar.reducedFades, 0)
        compare(bar.receivedFlights, 0)
    }

    function test_now_playing_lyrics_and_queue_tabs() {
        // «Siguiente» and the quality line are extras: they need a tall window (the album comes first).
        test.height = 1000
        Backend.Player.queue.clear()
        Backend.Player.queue.append({
            trackId: "v5q1", uri: "spotify:track:v5q1", title: "Próxima canción",
            artist: "Lumen Fiel", album: "Atlas", durationMs: 195000,
            imageUrl: "", liked: false, artistId: "a1", albumId: "al1"
        })
        Backend.Player.queue.append({
            trackId: "v5q2", uri: "spotify:track:v5q2", title: "Segunda en cola",
            artist: "Bosque Bajo", album: "Demos", durationMs: 210000,
            imageUrl: "", liked: false, artistId: "a2", albumId: "al2"
        })

        const np = make(npComponent)
        const tabs = findChild(np, "npStageTabs")
        const tabLyrics = findChild(np, "npTabLyrics")
        const tabQueue = findChild(np, "npTabQueue")
        const indicator = findChild(np, "npTabIndicator")
        const lyricsView = findChild(np, "npLyricsView")
        const stageQueue = findChild(np, "npStageQueue")
        const nextUp = findChild(np, "npNextUp")
        const quality = findChild(np, "trackInfoQuality")

        verify(tabs !== null && tabLyrics !== null && tabQueue !== null && indicator !== null)
        verify(lyricsView !== null && stageQueue !== null)
        verify(nextUp !== null && nextUp.visible)
        verify(quality !== null && quality.visible)
        compare(np.effectiveRightTab, "lyrics")
        compare(lyricsView.visible, true)

        // Switch to Cola via tab click: sliding indicator glides to second slot and queue appears.
        mouseClick(tabQueue)
        compare(np.rightTab, "queue")
        tryCompare(stageQueue, "opacity", 1, 1000)
        tryCompare(lyricsView, "opacity", 0, 1000)
        tryVerify(() => Math.abs(indicator.targetX - tabs.slotWidth) < 1, 500)

        // Switch back to Letra, then use the «Siguiente» pill to jump to Cola.
        mouseClick(tabLyrics)
        compare(np.rightTab, "lyrics")
        tryCompare(lyricsView, "opacity", 1, 1000)

        mouseClick(nextUp)
        compare(np.rightTab, "queue")
        tryCompare(stageQueue, "opacity", 1, 1000)
    }

    function test_like_triggers_particles_once_and_scrubber_preview() {
        const bar = make(barComponent)
        const likeBtn = findChild(bar, "playerBarLike")
        const burst = findChild(bar, "playerBarLikeBurst")
        const seek = findChild(bar, "playerBarSeek")
        const seekTrack = findChild(bar, "playerBarSeekTrack")
        const preview = findChild(bar, "playerBarSeekPreview")
        verify(likeBtn !== null && burst !== null && seek !== null && seekTrack !== null && preview !== null)

        Backend.Player.trackUri = "spotify:track:v5-heart"
        Backend.Player.liked = false
        compare(burst.burstCount, 0)

        // Liking triggers the burst exactly ONCE, even if Backend.Actions echoes savedChanged right after.
        mouseClick(likeBtn)
        compare(Backend.Player.liked, true)
        compare(burst.burstCount, 1)
        verify(burst.burstRunning)
        Backend.Actions.savedChanged("spotify:track:v5-heart", true)
        compare(burst.burstCount, 1, "duplicate backend echo must not fire a second particle burst")

        tryCompare(burst, "burstRunning", false, 1500)
        compare(burst.visible, false, "nothing keeps running after burst ends")

        // Unliking must NOT fire particles.
        mouseClick(likeBtn)
        compare(Backend.Player.liked, false)
        compare(burst.burstCount, 1)

        // Hovering the progress bar thickens the track and reveals the preview time bubble.
        mouseMove(seek, seek.width / 2, seek.height / 2)
        tryVerify(() => seekTrack.yFactor > 1.2, 500)
        tryCompare(preview, "opacity", 1, 500)
    }
}
