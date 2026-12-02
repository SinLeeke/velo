import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"
import "../../components/home"
import "../../components/queue"

TestCase {
    id: test
    name: "P5c"
    when: windowShown
    visible: true
    width: 1180
    height: 760

    Rectangle { id: ground; anchors.fill: parent; color: Theme.bg; z: -1 }

    Component { id: artistComponent; ArtistPage { width: test.width; height: test.height; artistId: "a1" } }
    Component { id: cardComponent; MediaCard { x: 40; y: 40; width: Theme.library.cardWidth; title: "Atlas de agua"; subtitle: "Lumen Fiel"; uri: "spotify:album:al1" } }
    Component { id: shelfCardComponent; HomeShelfCard { x: 260; y: 40; width: Theme.library.cardWidth; title: "Discover Weekly"; subtitle: "Spotify"; uri: "spotify:playlist:made1" } }
    Component { id: podcastComponent; PodcastPage { width: test.width; height: 420; showId: "s1" } }
    Component { id: queueComponent; QueuePanel { height: test.height } }
    Component { id: playlistComponent; TrackListPage { width: test.width; height: 420; playlistId: "p1" } }

    property var savedPopular: []
    property var savedTracks: []
    property var savedQueue: []
    property string savedKind: ""
    property string savedTitle: ""
    property string savedSubtitle: ""

    function snapshotModel(m) {
        const out = []
        for (let i = 0; i < m.count; ++i)
            out.push(JSON.parse(JSON.stringify(m.get(i))))
        return out
    }
    function restoreModel(m, rows) {
        m.clear()
        for (const r of rows) m.append(r)
    }

    function initTestCase() {
        savedPopular = snapshotModel(Backend.Library.artistPopular)
        savedTracks = snapshotModel(Backend.Library.tracks)
        savedQueue = snapshotModel(Backend.Player.queue)
        savedKind = Backend.Library.currentKind
        savedTitle = Backend.Library.currentTitle
        savedSubtitle = Backend.Library.currentSubtitle
    }

    function init() {
        Theme.mode = "dark"
        Theme.palette = "velo"
        Theme.zoom = 1
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.pauseInBackground = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = true
        Backend.Account.signedIn = true
        Backend.Account.isPremium = true
        Backend.Player.canControl = true
        Backend.Player.isPlaying = true
        Backend.Player.hasSession = true
        Backend.Player.djAvailable = true
        Backend.Player.djActive = false
        Backend.Player.queueEditable = true
        Backend.Player.queueStatus = "ready"
        Backend.Player.queueError = ""
        Backend.Player.contextUri = ""
        Backend.Actions.djRequestState = ""
        Backend.Actions.djRequestLabel = ""
        Backend.Actions.djRequestDelay = 60
        Backend.Library.loading = false
        Backend.Library.loadError = ""
        Backend.Library.mixCurrent = false
        restoreModel(Backend.Library.artistPopular, savedPopular)
        restoreModel(Backend.Library.tracks, savedTracks)
        restoreModel(Backend.Player.queue, savedQueue)
    }

    function cleanupTestCase() {
        restoreModel(Backend.Library.artistPopular, savedPopular)
        restoreModel(Backend.Library.tracks, savedTracks)
        restoreModel(Backend.Player.queue, savedQueue)
        Backend.Library.currentKind = savedKind
        Backend.Library.currentTitle = savedTitle
        Backend.Library.currentSubtitle = savedSubtitle
        Backend.Actions.djRequestState = ""
        Backend.Actions.djRequestLabel = ""
        Backend.Actions.djRequestDelay = 600
        Theme.mode = "system"
        Theme.palette = "velo"
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowFocused = true
    }

    function lum(c) {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }
    function ratio(a, b) {
        const la = lum(a), lb = lum(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }

    // 1) Artista «Populares»: números que cuentan (reproducciones) al aparecer, una sola vez.
    function test_artist_popular_counts_once_and_respects_reduced_motion() {
        Backend.Library.artistPopular.clear()
        const plays = [1284900, 842100, 531040, 319800, 198420, 102300]
        for (let i = 0; i < plays.length; ++i) {
            Backend.Library.artistPopular.append({
                trackId: "pop" + i, uri: "spotify:track:pop" + i,
                title: "Canción " + i, artist: "Lumen Fiel", album: "Atlas de agua",
                durationMs: 210000, imageUrl: "", liked: false,
                artistId: "a1", albumId: "al1", addedLabel: "", playCount: plays[i]
            })
        }
        Backend.Library.openArtist("a1")
        const page = createTemporaryObject(artistComponent, test)
        verify(page !== null)
        const list = findChild(page, "artistPopularList")
        verify(list !== null)
        list.forceLayout()
        tryVerify(() => list.itemAtIndex(0) !== null)
        const firstRow = list.itemAtIndex(0)
        const label = findChild(firstRow, "trackPlayCount")
        verify(label !== null && label.visible)
        tryCompare(firstRow, "displayedPlayCount", plays[0], 2000)
        verify(label.text.length >= 7)

        // One-shot: collapsing/expanding or re-Triggering does NOT reset to 0 for already counted rows.
        page.popularExpanded = true
        wait(30)
        compare(firstRow.displayedPlayCount, plays[0])
        page.popularExpanded = false
        wait(30)
        compare(firstRow.displayedPlayCount, plays[0])

        // Reduced motion: lands immediately on final value with zero roll.
        Theme.reduceMotion = true
        const pageReduced = createTemporaryObject(artistComponent, test, { artistId: "a2" })
        const listReduced = findChild(pageReduced, "artistPopularList")
        listReduced.forceLayout()
        tryVerify(() => listReduced.itemAtIndex(0) !== null)
        compare(listReduced.itemAtIndex(0).displayedPlayCount, plays[0])
    }

    // 2) MediaCard: elevación al pasar el mouse (sombra + leve subida), coherente con el peek de Inicio sin romperlo.
    function test_media_card_elevation_and_home_peek_intact() {
        const card = createTemporaryObject(cardComponent, test)
        const shelf = createTemporaryObject(shelfCardComponent, test)
        verify(card !== null && shelf !== null)

        const lift = findChild(card, "mediaCardLift")
        const shadow = findChild(card, "mediaCardShadow")
        verify(lift !== null && shadow !== null)
        compare(lift.y, 0)
        compare(shadow.opacity, 0)

        card.forceActiveFocus(Qt.TabFocusReason)
        tryVerify(() => lift.y < -1, 1200)
        tryCompare(shadow, "opacity", 1, 1000)
        compare(card.scale, 1)

        // Reduced motion / performanceMode turns off lift & shadow cleanly.
        Theme.reduceMotion = true
        tryCompare(lift, "y", 0, 800)
        verify(!shadow.visible)
        Theme.reduceMotion = false

        // HomeShelfCard (P5a) keeps its own peek without double card-lift.
        verify(!shelf.hoverElevation)
        shelf.forceActiveFocus(Qt.TabFocusReason)
        verify(shelf.peeking)
        tryVerify(() => shelf.artLift.y < -1, 1200)
    }

    // 3) PodcastPage: cascada de lo visible, esqueletos, cabecera coherente.
    function test_podcast_skeletons_cascade_and_header() {
        Backend.Library.currentKind = "show"
        Backend.Library.currentTitle = "Historias de sobremesa"
        Backend.Library.currentSubtitle = "Radio Faro"
        Backend.Library.tracks.clear()
        Backend.Library.loading = true

        const page = createTemporaryObject(podcastComponent, test)
        verify(page !== null)
        const skeletons = findChild(page, "podcastSkeletons")
        verify(skeletons !== null && skeletons.visible)
        tryVerify(() => Theme.skeleton.users > 0)
        verify(Theme.skeleton.running)

        // Pauses in background and performanceMode.
        Theme.windowFocused = false
        verify(!Theme.skeleton.running)
        Theme.windowFocused = true
        Theme.performanceMode = true
        verify(!Theme.skeleton.running)
        Theme.performanceMode = false

        // Data arrives: skeletons hide, episodes cascade in, compact header pins on scroll.
        Backend.Library.loading = false
        for (let i = 0; i < 12; ++i) {
            Backend.Library.tracks.append({
                trackId: "ep" + i, uri: "spotify:episode:ep" + i,
                title: "Episodio " + i, artist: "Historias de sobremesa", album: "Radio Faro",
                durationMs: 1800000, imageUrl: "", liked: false, artistId: "", albumId: "", addedLabel: "2 oct 2026"
            })
        }
        verify(!skeletons.visible)
        const view = page.listView
        tryVerify(() => view.contentHeight > view.height)
        const compact = findChild(page, "podcastCompactHeader")
        verify(compact !== null && !compact.pinned)
        view.positionViewAtEnd()
        tryCompare(compact, "pinned", true)
        view.positionViewAtBeginning()
        tryCompare(compact, "pinned", false)
    }

    // 4) Cola: sección «Autoplay» separada para filas con rol fromAutoplay + explicación corta.
    function test_queue_autoplay_section_and_explanation() {
        // Default mock queue already includes fromAutoplay rows.
        verify(savedQueue.length >= 3)
        let hasAuto = false, hasManual = false
        for (const r of savedQueue) {
            if (r.fromAutoplay === true) hasAuto = true
            else if (r.fromAutoplay === false) hasManual = true
        }
        verify(hasAuto && hasManual, "Player.qml mock carries both manual and fromAutoplay test rows")

        Theme.reduceMotion = true
        const q = createTemporaryObject(queueComponent, test)
        q.open()
        const list = findChild(q, "queueList")
        list.forceLayout()
        tryVerify(() => list.itemAtIndex(0) !== null)

        const nextTitle = findChild(q, "queueNextTitle")
        verify(nextTitle !== null && nextTitle.visible)

        const autoTitle = findChild(q, "queueAutoplayTitle")
        const autoSub = findChild(q, "queueAutoplaySubtitle")
        verify(autoTitle !== null && autoTitle.visible)
        verify(autoSub !== null && autoSub.visible)
        compare(autoTitle.text, qsTr("Autoplay"))
        compare(autoSub.text, qsTr("Canciones parecidas para que no pare la música"))

        // When all rows are fromAutoplay, "A continuación" hides so no empty section sits above Autoplay.
        Backend.Player.queue.clear()
        Backend.Player.queue.append({
            trackId: "aonly", uri: "spotify:track:aonly", title: "Eco lejano", artist: "Lumen Fiel",
            album: "Atlas", durationMs: 200000, imageUrl: "", liked: false, artistId: "a1", albumId: "al1", fromAutoplay: true
        })
        list.forceLayout()
        tryCompare(nextTitle, "visible", false)
        tryVerify(() => findChild(q, "queueAutoplayTitle") !== null && findChild(q, "queueAutoplayTitle").visible)
    }

    // 5) Playlist: botón «DJ de esta playlist» (mini-halo solo activo) + cabecera inmersiva y contraste.
    function test_playlist_dj_button_halo_and_immersive_header() {
        Backend.Library.openPlaylist("p1")
        for (let i = 0; i < 10; ++i) {
            Backend.Library.tracks.append({
                trackId: "x" + i, uri: "spotify:track:x" + i, title: "Tema " + i, artist: "Lumen Fiel",
                album: "Atlas", durationMs: 195000, imageUrl: "", liked: false, artistId: "a1", albumId: "al1",
                addedLabel: "hoy", bpm: 0, camelotKey: ""
            })
        }
        const page = createTemporaryObject(playlistComponent, test)
        verify(page !== null)

        const djBtn = findChild(page, "playlistDjButton")
        const halo = findChild(page, "playlistDjHalo")
        verify(djBtn !== null && djBtn.visible)
        verify(halo !== null)
        // Idle at rest: halo is neither visible nor breathing.
        verify(!halo.breathing)
        compare(halo.opacity, 0)

        // Clicking triggers Backend.Actions.startDjForPlaylist(playlistId): buscando -> sonando.
        mouseClick(djBtn)
        compare(Backend.Actions.lastDjPlaylistId, "p1")
        compare(Backend.Actions.djRequestState, "buscando")
        tryCompare(Backend.Actions, "djRequestState", "sonando", 1500)
        verify(djBtn.active)
        verify(halo.breathing)

        // Stops breathing in background, paused, reduceMotion, and performanceMode.
        Theme.windowFocused = false
        verify(!halo.breathing)
        Theme.windowFocused = true
        verify(halo.breathing)
        Theme.reduceMotion = true
        verify(!halo.breathing)
        Theme.reduceMotion = false
        Theme.performanceMode = true
        verify(!halo.breathing)
        Theme.performanceMode = false
        Backend.Player.isPlaying = false
        verify(!halo.breathing)
        Backend.Player.isPlaying = true

        // Hidden on albums and Liked Songs.
        Backend.Library.currentKind = "album"
        verify(!djBtn.visible)
        Backend.Library.currentKind = "liked"
        verify(!djBtn.visible)
        Backend.Library.currentKind = "playlist"
        verify(djBtn.visible)

        // Immersive playlist header collapses into compact bar on scroll.
        const list = page.listView
        const bar = findChild(page, "mixCompactHeader")
        tryVerify(() => list.contentHeight > list.height)
        list.positionViewAtEnd()
        tryCompare(bar, "pinned", true)
        list.positionViewAtBeginning()
        tryCompare(bar, "pinned", false)

        // Contrast check across all 6 presets dark/light for new secondary/tertiary labels.
        for (const mode of ["dark", "light"]) {
            for (const preset of Theme.palettes) {
                const c = Theme.paletteColors(preset, mode === "dark")
                verify(ratio(Qt.color(c.textTertiary), Qt.color(c.surface1)) >= 4.5, preset + " " + mode)
                verify(ratio(Qt.color(c.accent), Qt.color(c.surface1)) >= 4.5, preset + " " + mode + " accent")
            }
        }
    }
}
