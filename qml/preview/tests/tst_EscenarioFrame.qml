import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views

// Escenario: the frame holds at every width. The island's buttons never overlap, never leave it and
// leave for «…» in one fixed order; the side bar's pieces keep their axis, open and put away.
TestCase {
    id: test
    name: "EscenarioFrame"
    when: windowShown
    visible: true
    width: 1920; height: 1080
    Component { id: view; Views.Library {} }
    property var lib: null
    readonly property var extras: ["playerBarLyrics", "playerBarQueue", "playerBarDevices", "playerBarEffects", "playerBarMix"]

    function init() {
        Backend.Account.signedIn = true; Backend.Account.audioReady = true
        Backend.Player.hasSession = true; Backend.Player.canControl = true; Backend.Player.contextUri = "spotify:playlist:p1"
        Backend.Player.djActive = false
        Theme.reduceMotion = true
        lib = createTemporaryObject(view, test, { width: 1920, height: 1080 })
        verify(lib)
        lib.sidebarOpen = false
        wait(50)
    }
    function cleanup() { Theme.reduceMotion = false; Backend.Player.contextUri = "" }
    function box(item, host) { const p = item.mapToItem(host, 0, 0); return Qt.rect(p.x, p.y, item.width, item.height) }
    function seen(item) { for (let i = item; i; i = i.parent) if (!i.visible) return false; return item.opacity > 0 && item.width > 0 }
    function overlap(a, b) { return a.x < b.x + b.width - 0.5 && b.x < a.x + a.width - 0.5 && a.y < b.y + b.height - 0.5 && b.y < a.y + a.height - 0.5 }

    function test_islandHolds_data() {
        return [{ tag: "put away", open: false, dj: false }, { tag: "open", open: true, dj: false }, { tag: "dj on", open: false, dj: true }]
    }
    function test_islandHolds(d) {
        lib.sidebarOpen = d.open
        Backend.Player.djActive = d.dj
        const bar = findChild(lib, "libraryPlayerBar")
        const names = ["playerBarTrack", "playerBarLike", "playerBarShuffle", "playerBarPlay", "playerBarRepeat"].concat(extras).concat(["playerBarVolume", "playerBarMore"])
        let last = 99
        for (let w = 1920; w >= 940; w -= 20) {
            lib.width = w
            lib.height = Math.round(w * 0.6)
            wait(0)
            const boxes = []
            for (const n of names) {
                const item = findChild(bar, n)
                verify(item, n)
                if (seen(item)) boxes.push({ n: n, r: box(item, bar) })
            }
            for (let i = 0; i < boxes.length; ++i) {
                const r = boxes[i].r
                verify(r.x >= 0 && r.x + r.width <= bar.width + 0.5 && r.y >= 0 && r.y + r.height <= bar.height, w + ": " + boxes[i].n + " fuera de la isla")
                for (let k = i + 1; k < boxes.length; ++k) verify(!overlap(r, boxes[k].r), w + ": " + boxes[i].n + " sobre " + boxes[k].n)
            }
            // The fixed order: whoever is gone, all after it are gone too; and none comes back.
            const shown = extras.map(n => seen(findChild(bar, n)))
            verify(shown.indexOf(false) < 0 || shown.lastIndexOf(true) < shown.indexOf(false), w + ": orden " + shown)
            const count = shown.filter(v => v).length
            verify(count <= last, w + ": vuelve un botón")
            last = count
            // The island never covers the side bar nor leaves the window.
            const side = findChild(lib, "librarySidebar")
            verify(bar.x >= side.x + side.width && bar.x + bar.width <= lib.width, w + ": isla " + bar.x + " " + bar.width)
        }
    }
    function test_inSightAtRest() {
        for (const w of [1100, 940]) {
            lib.width = w; lib.height = w === 1100 ? 680 : 560
            wait(0)
            const bar = findChild(lib, "libraryPlayerBar")
            for (const n of ["playerBarLike", "playerBarShuffle", "playerBarRepeat", "playerBarLyrics", "playerBarQueue", "playerBarDevices", "playerBarVolume", "playerBarPosition", "playerBarDuration"])
                verify(seen(findChild(bar, n)), w + ": falta " + n)
        }
    }
    function test_railAxis() {
        lib.width = 1100; lib.height = 680
        const side = findChild(lib, "librarySidebar")
        const axis = Theme.stage.dock / 2
        const pieces = ["sidebarLiked", "sidebarEntry0", "sidebarEntry1", "accountMenuButton", "sidebarDjButton", "themeButton", "openSettingsButton", "sidebarFoldButton"]
        wait(0)
        for (const n of pieces) {
            const r = box(findChild(side, n), side)
            fuzzyCompare(r.x + r.width / 2, axis, 1.01, n)
        }
        // The foot is a block of its own: the list ends above it.
        const list = findChild(side, "sidebarPlaylists"), foot = findChild(side, "sidebarFoot")
        verify(list.y + list.height <= foot.y + 0.5)
        // Open: same rows, same axis for their covers, and the row of equal buttons fills the width.
        lib.sidebarOpen = true
        wait(0)
        compare(side.rail, false)
        const row = ["sidebarDjButton", "themeButton", "openSettingsButton", "sidebarFoldButton"].map(n => box(findChild(side, n), side))
        for (let i = 1; i < row.length; ++i) { fuzzyCompare(row[i].width, row[0].width, 0.01); fuzzyCompare(row[i].y, row[0].y, 0.01); verify(!overlap(row[i], row[i - 1])) }
        verify(lib.toggleRail !== undefined)
        lib.toggleRail()
        compare(lib.sidebarOpen, false)
    }
    // ---- Inicio's stage: nothing over anything, nothing cut, nothing under the island.
    function test_stageHolds_data() {
        return [{ tag: "1100x680", w: 1100, h: 680, open: false, all: true }, { tag: "940x560", w: 940, h: 560, open: false, all: false },
                { tag: "1100x680 open", w: 1100, h: 680, open: true, all: false }, { tag: "1366x768 open", w: 1366, h: 768, open: true, all: true },
                { tag: "1600x900", w: 1600, h: 900, open: false, all: true }, { tag: "1920x1080", w: 1920, h: 1080, open: false, all: true },
                { tag: "1920x1080 open", w: 1920, h: 1080, open: true, all: true }]
    }
    function test_stageHolds(d) {
        Backend.Player.djAvailable = true
        const names = ["Iria Sol", "Nadia Cruz", "Mar de Fondo"]
        if (Backend.Library.topArtists.count < 5) for (const n of names) Backend.Library.topArtists.append({ artistId: n, name: n, imageUrl: "" })
        lib.width = d.w; lib.height = d.h
        lib.sidebarOpen = d.open
        wait(120)
        const home = lib.currentPageItem, set = home.arc
        const bar = findChild(lib, "libraryPlayerBar"), side = findChild(lib, "librarySidebar")
        const parts = [], floor = box(bar, lib).y, search = findChild(lib, "librarySearch")
        const add = (n, item) => { if (item && seen(item)) parts.push({ n: n, r: box(item, lib) }) }
        add("dj", findChild(set, "stageDjZone")); add("artists", findChild(set, "stageArtists")); add("lyric", findChild(set, "stageLyric"))
        add("resume", findChild(set, "stageResume")); add("next", findChild(set, "stageNext"))
        add("title", findChild(set, "stageTitle")); add("meta", findChild(set, "stageMeta")); add("actions", findChild(set, "stageActions")); add("choice", findChild(set, "stageChoice"))
        for (const n of ["dj", "next", "title", "actions", "choice"].concat(d.all ? ["artists", "lyric", "resume"] : [])) verify(parts.some(p => p.n === n), "falta " + n)
        // The covers, as they are seen.
        let covers = 0
        for (let i = 0; i < Theme.stage.pool; ++i) {
            const piece = findChild(set, "homeQuickTile" + i)
            if (!piece || !piece.visible || piece.opacity < 0.5) continue
            const b = box(piece, lib), k = piece.near
            parts.push({ n: "cover" + i, cover: true, r: Qt.rect(b.x + b.width * (1 - k) / 2, b.y + b.height * (1 - k), b.width * k, b.height * k) })
            ++covers
        }
        verify(covers >= 7, "pocas carátulas: " + covers)
        for (let i = 0; i < parts.length; ++i) {
            const a = parts[i]
            verify(a.r.x >= side.x + side.width && a.r.x + a.r.width <= lib.width && a.r.y >= 0, a.n + " se corta " + a.r)
            verify(a.r.y + a.r.height <= floor + 0.5, a.n + " bajo la isla " + a.r)
            for (let k = i + 1; k < parts.length; ++k) {
                const b = parts[k]
                if (a.cover && b.cover) continue        // planes of depth
                verify(!overlap(a.r, b.r), a.n + " sobre " + b.n + " " + a.r + " " + b.r)
            }
        }
        const guest = findChild(set, "stageGuest")
        compare(guest.visible, d.all)
        if (d.all) { const g = box(guest, lib); for (const o of parts) if (!o.cover) verify(!overlap(g, o.r), "invitado sobre " + o.n) }
    }
    function test_stagePlays() {
        lib.width = 1100; lib.height = 680
        wait(120)
        const set = lib.currentPageItem.arc, piece = findChild(set, "homeQuickTile0")
        Backend.Player.contextUri = ""
        Backend.Library.lastPlayedContext = ""
        let disc = null
        tryVerify(() => (disc = findChild(piece, "homeQuickPlay")) !== null && disc.enabled && disc.opacity === 1)
        mouseClick(disc)
        compare(Backend.Library.lastPlayedContext, piece.entry.uri)
    }
    function test_stageCastAndTurn() {
        lib.width = 1100; lib.height = 680
        wait(120)
        const set = lib.currentPageItem.arc, title = findChild(set, "stageTitle")
        const first = title.text
        set.turn(1)
        tryVerify(() => title.text !== first)
        set.turn(-1)
        tryCompare(title, "text", first)
        // Another company.
        const tab = findChild(set, "stageCast_artists")
        mouseClick(tab)
        tryCompare(set, "troupe", "artists")
        for (const one of set.cast) compare(one.kind, "artist")
        mouseClick(findChild(set, "stageCast_all"))
        tryCompare(set, "troupe", "all")
        // A click brings a piece to the front; the one in front opens.
        const other = findChild(set, "homeQuickTile1")
        mouseClick(other, other.width / 2, other.height * (1 - other.near / 2))
        tryCompare(set.ring, "frontIndex", 1)
        wait(Application.styleHints.mouseDoubleClickInterval + 60)
        opened.target = set
        mouseClick(other, other.width / 2, other.height / 2)
        compare(opened.count, 1)
    }
    SignalSpy { id: opened; signalName: "opened" }
}
