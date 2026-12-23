import QtQuick
import QtTest
import "../../theme"
import "../../components/motion"
import "../../views" as Views

TestCase {
    id: test
    name: "T1PageTransition"
    when: windowShown
    visible: true
    width: 1100
    height: 760

    Component { id: library; Views.Library { anchors.fill: parent } }
    Component {
        id: sample
        PageTransition {
            id: host
            width: 200
            height: 96
            item: viewport
            property alias rows: rows
            Flickable {
                id: viewport
                anchors.fill: parent
                contentHeight: 192
                contentY: 48
                Column {
                    Repeater {
                        id: rows
                        model: 4
                        Rectangle { width: 200; height: 48 }
                    }
                }
            }
            onEnteringChanged: if (entering) revealVisible(viewport)
        }
    }
    property var saved: ({})

    function init() {
        for (const key of ["reduceMotion", "performanceMode", "windowFocused", "windowVisible"]) {
            saved[key] = Theme[key]
            Theme[key] = key.startsWith("window")
        }
    }
    function cleanup() {
        for (const key of Object.keys(saved)) Theme[key] = saved[key]
    }
    function checkRest(host) {
        tryCompare(host, "moving", false)
        compare(host.opacity, 1)
        compare(host.scale, 1)
        compare(host.x, 0)
        compare(host.shifts.length, 0)
    }
    function test_history_directions_and_reuse() {
        const lib = createTemporaryObject(library, test)
        const home = lib.currentPageItem
        const host = home.parent
        const entryX = []
        const exitX = []
        host.enteringChanged.connect(() => { if (host.entering) entryX.push(host.scale - 1) })
        host.swapRequested.connect(() => exitX.push(host.scale - 1))
        verify(Theme.pageTransition.exitMs + Theme.pageTransition.enterMs <= 280)
        lib.navigate("liked", "", "")
        compare(lib.currentPageItem, home)
        tryCompare(lib, "pageKind", "liked")
        const tracks = lib.currentPageItem
        checkRest(host)
        lib.navigate("album", "al1", "")
        compare(lib.pageKind, "liked")
        tryCompare(lib, "pageKind", "album")
        compare(lib.currentPageItem, tracks)
        checkRest(host)
        lib.goBack()
        tryCompare(lib, "pageKind", "liked")
        checkRest(host)
        lib.goForward()
        tryCompare(lib, "pageKind", "album")
        checkRest(host)
        compare(entryX.map(Math.sign).join(","), "1,1,-1,1")
        compare(exitX.map(Math.sign).join(","), "-1,-1,1,-1")
    }
    function test_interrupt_exit_and_entry() {
        const lib = createTemporaryObject(library, test)
        const host = lib.currentPageItem.parent
        lib.navigate("artists", "", "")
        lib.navigate("liked", "", "")
        tryCompare(lib, "pageKind", "liked")
        verify(host.entering)
        lib.goBack()
        lib.goBack()
        lib.goForward()
        tryCompare(lib, "pageKind", "artists")
        checkRest(host)
        for (const family of Object.keys(lib.pageCache)) {
            compare(lib.pageCache[family].visible, family === "artists")
            compare(lib.pageCache[family].enabled, family === "artists")
        }
    }
    function test_cached_cascade_only_touches_viewport() {
        const host = createTemporaryObject(sample, test)
        let transforms = []
        host.enteringChanged.connect(() => {
            if (!host.entering) return
            for (let i = 0; i < 4; ++i)
                transforms.push(host.rows.itemAt(i).transform.length)
        })
        host.begin(1)
        tryCompare(host, "moving", false)
        compare(transforms.join(","), "0,1,1,0")
        for (let i = 0; i < 4; ++i)
            tryVerify(() => host.rows.itemAt(i).transform.length === 0)
    }
    function test_motion_gates_data() {
        return ["reduceMotion", "performanceMode", "windowFocused", "windowVisible"]
            .map(key => ({ tag: key, key: key, off: !key.startsWith("window") }))
    }
    function test_motion_gates(data) {
        const lib = createTemporaryObject(library, test)
        const host = lib.currentPageItem.parent
        lib.navigate("liked", "", "")
        verify(host.moving)
        Theme[data.key] = data.off
        compare(lib.pageKind, "liked")
        compare(host.moving, false)
        lib.goBack()
        compare(lib.pageKind, "home")
        checkRest(host)
        Theme[data.key] = !data.off
        lib.goForward()
        tryCompare(lib, "pageKind", "liked")
        Theme[data.key] = data.off
        compare(host.moving, false)
        checkRest(host)
    }
}
