import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/glass"
import "../../components/home"
import "../../components/library"

// Regression tests for Inicio's stage:
//  1) The vinyl record stays behind its own sleeve (parented inside ownerPiece.body at z < art.z)
//     across normal turns, rapid consecutive turns, interrupted animations, cast swaps and artists.
//  2) Covers decode at their real on-screen size * Screen.devicePixelRatio with smooth + mipmap,
//     upgrade small -> large without flickering, and keep distant covers smaller to save memory.
TestCase {
    id: test
    name: "HomeStageQuality"
    when: windowShown
    visible: true
    width: 1100
    height: 700

    readonly property url tealArt: Backend.Player.coverUrl
    readonly property url greenArt: Qt.resolvedUrl("../../mock/assets/cover_green.png")
    readonly property real dpr: Math.max(1, Screen.devicePixelRatio)

    Component {
        id: ringComponent
        CoverRing {
            width: 1100
            height: 640
            hero: 320
            middle: width / 2
            floorAt: height - 80
            effectsAllowed: true
        }
    }
    Component {
        id: pieceComponent
        CoverPiece {
            width: 430
            height: 430
            source: test.tealArt
            decode: 128
        }
    }
    Component {
        id: fanComponent
        StageFan {
            width: 380
            height: 240
            unit: 1.62
            title: qsTr("Después")
            action: qsTr("Saltar a esta canción")
        }
    }
    Component {
        id: artistsComponent
        StageArtists {
            width: 300
            height: 230
            unit: 1.5
        }
    }
    Component {
        id: stageSetComponent
        StageSet {
            width: 1911
            height: 1027
            effectsAllowed: false
        }
    }

    function init() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.mode = "dark"
        Theme.zoom = 1.0
        Theme.stage.side = Theme.stage.dock
    }

    function cleanup() {
        Theme.reduceMotion = false
        Theme.performanceMode = false
        Theme.mode = "system"
        Theme.zoom = 1.0
    }

    function makeCast(prefix) {
        return [
            { kind: "playlist", objectId: prefix + "0", name: "Uno", by: "Juan", type: "Playlist", imageUrl: String(tealArt), uri: "spotify:playlist:" + prefix + "0" },
            { kind: "album", objectId: prefix + "1", name: "Dos", by: "Lumen", type: "Álbum", imageUrl: String(greenArt), uri: "spotify:album:" + prefix + "1" },
            { kind: "liked", objectId: "", name: "Tus me gusta", by: "", type: "Colección", imageUrl: "", uri: "spotify:user:juan:collection" },
            { kind: "artist", objectId: prefix + "3", name: "Artista", by: "", type: "Artista", imageUrl: String(tealArt), uri: "spotify:artist:" + prefix + "3" },
            { kind: "album", objectId: prefix + "4", name: "Cuatro", by: "Iria", type: "Álbum", imageUrl: String(greenArt), uri: "spotify:album:" + prefix + "4" },
            { kind: "playlist", objectId: prefix + "5", name: "Cinco", by: "Spotify", type: "Playlist", imageUrl: String(tealArt), uri: "spotify:playlist:" + prefix + "5" }
        ]
    }

    function coverBuffers(cp) {
        const a = findChild(cp, "coverImageA")
        const b = findChild(cp, "coverImageB")
        verify(a && b, "CoverPiece must expose its double-buffered cover images")
        return [a, b]
    }

    function findCoverPiece(item) {
        const stack = [item]
        while (stack.length > 0) {
            const cur = stack.pop()
            if (!cur) continue
            if (cur.activeSourceSize !== undefined && cur.requestedSourceSize !== undefined) return cur
            if (cur.children) {
                for (let i = 0; i < cur.children.length; ++i) stack.push(cur.children[i])
            }
            if (cur.contentItem && cur.contentItem !== cur) stack.push(cur.contentItem)
        }
        return null
    }

    function assertRecordBehindOwner(ring, record, context) {
        if (!record.visible) return
        verify(ring.ownerPiece !== null, context + ": visible record must have an owner piece")
        compare(record.parent, ring.ownerPiece.body, context + ": record must be parented inside its sleeve body")
        verify(record.z < ring.ownerPiece.art.z, context + ": record z must be strictly behind its cover art")
    }

    function test_record_always_behind_cover_during_turn() {
        const ring = createTemporaryObject(ringComponent, test, { cast: makeCast("a") })
        verify(ring)
        const record = findChild(ring, "stageRecord")
        verify(record)
        tryVerify(() => record.visible && ring.drawn > 0.99, 2500)

        const tile0 = findChild(ring, "homeQuickTile0")
        verify(tile0)
        assertRecordBehindOwner(ring, record, "rest")
        const recRight = record.mapToItem(ring, record.width, 0).x
        const artRight = tile0.art.mapToItem(ring, tile0.art.width, 0).x
        verify(recRight > artRight, "record must emerge past the right edge of its cover")

        ring.turn(1)
        let sawMidTurn = false
        for (let step = 0; step < 120; ++step) {
            if (ring.position > 0.15 && ring.position < 0.85) sawMidTurn = true
            assertRecordBehindOwner(ring, record, "turn step " + step)
            if (!ring.moving && ring.frontIndex === 1 && ring.drawn > 0.99) break
            wait(16)
        }
        verify(sawMidTurn, "expected intermediate frames while turning")
        tryVerify(() => record.visible && ring.frontIndex === 1 && ring.drawn > 0.99, 2500)
        const tile1 = findChild(ring, "homeQuickTile1")
        compare(ring.recordOwner, 1)
        compare(record.parent, tile1.body)
        verify(record.z < tile1.art.z)
    }

    function test_record_rapid_turns_interruption_and_artist_switch() {
        const ring = createTemporaryObject(ringComponent, test, { cast: makeCast("b") })
        verify(ring)
        const record = findChild(ring, "stageRecord")
        verify(record)
        // Interrupt as soon as the record begins sliding out.
        tryVerify(() => ring.drawn > 0.02, 1500)
        assertRecordBehindOwner(ring, record, "mid-show")

        ring.turn(1)
        wait(25)
        assertRecordBehindOwner(ring, record, "rapid-1")
        ring.turn(1)
        wait(25)
        assertRecordBehindOwner(ring, record, "rapid-2")
        ring.turn(1) // index 3 is an artist: no vinyl sleeve
        for (let step = 0; step < 100; ++step) {
            assertRecordBehindOwner(ring, record, "rapid-to-artist " + step)
            if (!ring.moving && ring.frontIndex === 3) break
            wait(16)
        }
        tryVerify(() => !ring.moving && ring.frontIndex === 3, 2500)
        compare(ring.drawn, 0)
        verify(!record.visible, "artist cover must not display a vinyl record")

        ring.turn(1) // index 4 is an album
        for (let step = 0; step < 120; ++step) {
            assertRecordBehindOwner(ring, record, "artist-to-album " + step)
            if (!ring.moving && ring.frontIndex === 4 && ring.drawn > 0.99) break
            wait(16)
        }
        tryVerify(() => record.visible && ring.frontIndex === 4 && ring.drawn > 0.99, 2500)
        const tile4 = findChild(ring, "homeQuickTile4")
        compare(ring.recordOwner, 4)
        compare(record.parent, tile4.body)
        verify(record.z < tile4.art.z)
    }

    function test_record_hidden_during_cast_swap() {
        const ring = createTemporaryObject(ringComponent, test, { cast: makeCast("c") })
        verify(ring)
        const record = findChild(ring, "stageRecord")
        verify(record)
        tryVerify(() => record.visible && ring.drawn > 0.99, 2500)

        ring.front = 1
        wait(20)
        ring.swap(() => {
            ring.cast = makeCast("d")
            ring.front = 0
        })
        let sawEntering = false
        for (let step = 0; step < 160; ++step) {
            assertRecordBehindOwner(ring, record, "swap step " + step)
            if (ring.entrance < 0.95) {
                sawEntering = true
                verify(!record.visible, "record must stay hidden while new cast enters")
            }
            if (!ring.moving && ring.entrance === 1 && ring.drawn > 0.99) break
            wait(16)
        }
        verify(sawEntering)
        tryVerify(() => record.visible && ring.frontIndex === 0 && ring.drawn > 0.99, 2500)
        compare(record.parent, findChild(ring, "homeQuickTile0").body)
    }

    function test_cover_piece_upgrades_small_to_large_without_flicker() {
        const cp = createTemporaryObject(pieceComponent, test)
        verify(cp)
        tryCompare(cp, "status", Image.Ready, 3000)
        const smallPx = Math.ceil(128 * dpr)
        compare(cp.activeSourceSize.width, smallPx)

        let droppedReady = false
        cp.statusChanged.connect(() => {
            if (cp.status !== Image.Ready) droppedReady = true
        })

        cp.decode = 448
        const largePx = Math.ceil(448 * dpr)
        tryVerify(() => cp.activeSourceSize.width >= largePx, 3000)
        verify(!droppedReady, "CoverPiece must keep Image.Ready without flickering during small->large upgrade")
        compare(cp.status, Image.Ready)

        const imgs = coverBuffers(cp)
        let activeCount = 0
        for (const img of imgs) {
            verify(img.smooth, "CoverPiece images must enable smooth")
            verify(img.mipmap, "CoverPiece images must enable mipmap")
            if (String(img.source) !== "") activeCount += 1
        }
        compare(activeCount, 1, "inactive buffer must clear its source after swap to avoid extra memory")
    }

    function test_cover_ring_hero_and_side_decode_sizes_at_1911x1027() {
        const set = createTemporaryObject(stageSetComponent, test)
        verify(set)
        // Flush initial Rows Qt.callLater batches before installing the test cast.
        wait(50)
        const ring = set.ring
        verify(ring)
        // Build a 10-item cast so the grand 1911x1027 layout is active (hero ~ 424-430 px).
        const ten = makeCast("e").concat(makeCast("f").slice(0, 4))
        set._cast = JSON.stringify(ten)
        set.cast = ten
        verify(set.hero >= 400, "expected maximized hero >= 400 px, got " + set.hero)

        const center = findChild(ring, "homeQuickTile0")
        const nearSide = findChild(ring, "homeQuickTile1")
        const farSide = findChild(ring, "homeQuickTile3")
        verify(center && nearSide && farSide)

        tryCompare(center.art, "status", Image.Ready, 3000)
        const expectedHeroPx = Math.ceil(set.hero * dpr)
        verify(center.art.activeSourceSize.width >= expectedHeroPx,
               "center cover decode (" + center.art.activeSourceSize.width + ") must cover hero*dpr (" + expectedHeroPx + ")")
        verify(nearSide.art.decode >= set.hero * ring.places.size[1],
               "near side cover must cover its displayed width")
        verify(farSide.art.decode < center.art.decode,
               "distant side covers must decode smaller than hero to save memory")
        for (const img of coverBuffers(center.art)) {
            verify(img.smooth)
            verify(img.mipmap)
        }
    }

    function test_stage_fan_and_artists_decode_sizes_and_mipmap() {
        const fan = createTemporaryObject(fanComponent, test, {
            songs: [
                { name: "Uno", by: "Lumen", imageUrl: String(tealArt), uri: "spotify:track:1" },
                { name: "Dos", by: "Iria", imageUrl: String(greenArt), uri: "spotify:track:2" },
                { name: "Tres", by: "Bosque", imageUrl: String(tealArt), uri: "spotify:track:3" },
                { name: "Cuatro", by: "Sol", imageUrl: String(greenArt), uri: "spotify:track:4" }
            ]
        })
        verify(fan)
        verify(fan.side > 120, "maximized fan card side should exceed legacy 120 px, got " + fan.side)
        const card0 = findChild(fan, "stageFan0")
        verify(card0)
        const cp = findCoverPiece(card0)
        verify(cp)
        tryCompare(cp, "status", Image.Ready, 3000)
        const expectedFanPx = Math.ceil(fan.side * dpr)
        verify(cp.activeSourceSize.width >= expectedFanPx,
               "StageFan decode (" + cp.activeSourceSize.width + ") must cover side*dpr (" + expectedFanPx + ")")
        for (const img of coverBuffers(cp)) {
            verify(img.smooth)
            verify(img.mipmap)
        }

        const artists = createTemporaryObject(artistsComponent, test, {
            people: [
                { objectId: "a1", name: "Lumen", imageUrl: String(tealArt) },
                { objectId: "a2", name: "Bosque", imageUrl: String(greenArt) }
            ]
        })
        verify(artists)
        const face0 = findChild(artists, "stageArtist0")
        verify(face0)
        const artImg = findChild(face0, "artworkImage")
        verify(artImg, "StageArtists must render via LibraryArtwork image")
        verify(artImg.smooth, "StageArtists LibraryArtwork must enable smooth")
        verify(artImg.mipmap, "StageArtists LibraryArtwork must enable mipmap")
    }
}
