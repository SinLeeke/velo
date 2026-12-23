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
}
