import QtQuick
import QtCore
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"
import "../../components/mix"
import "../../components/mix/recipes.js" as Recipes

TestCase {
    id: test
    name: "M3cEditor"
    when: windowShown
    visible: true
    width: 1440; height: 820
    Component {
        id: fixture
        Rectangle {
            color: Theme.bg; width: test.width; height: test.height
            TrackListPage { objectName: "page"; anchors.fill: parent; anchors.margins: Theme.space.lg; playlistId: "p1" }
        }
    }
    Component { id: badge; CamelotBadge {} }
    function init() {
        width = 1440; height = 820
        Theme.mode = "dark"; Theme.performanceMode = true; Theme.reduceMotion = false
        Backend.Library.openPlaylist("p1")
        Backend.Library.mixCurrent = false
        Backend.Player.transitionEdits = ({})
    }
    function cleanup() {
        Theme.mode = "system"; Theme.palette = "velo"; Theme.performanceMode = false
        Backend.Library.mixCurrent = false; Backend.Player.stopPreview()
    }
    function activate(root) {
        const page = findChild(root,"page")
        waitForItemPolished(findChild(page,"mixButton").parent)   // the row places its buttons on polish
        mouseClick(findChild(page,"mixButton"))
        tryVerify(() => page.mixingList && findChild(page,"mixPair_0") !== null)
        return page
    }
    function press(item) { verify(item); item.forceActiveFocus(); keyClick(Qt.Key_Return) }
    function shoot(item,name) {
        const path = StandardPaths.writableLocation(StandardPaths.TempLocation).toString() + "/velo-m3c-" + name + ".png"
        const local = decodeURIComponent(path.replace(/^file:\/\/\/(?=[A-Z]:)/i,"").replace(/^file:\/\//,""))
        let done = false, saved = false
        verify(item.grabToImage(result => { saved = result.saveToFile(local); done = true }))
        tryVerify(() => done); verify(saved)
    }
    function test_families_preview_and_auto() {
        const root = createTemporaryObject(fixture,test), page = activate(root)
        press(findChild(page,"mixPair_0"))
        const editor = findChild(page,"mixEditor")
        press(findChild(editor,"preset_crescendo"))
        compare(editor.draft.durationMs,8000)
        const fields = {volume:"overlap",eq:"bass_cut_long",filter:"lowpass_out",effect:"echo_half_end_cut",loop:8}
        for (const field of Object.keys(fields)) {
            press(findChild(editor,"section_"+field))
            for (const option of Recipes.choices[field])
                verify(findChild(editor,"option_"+field+"_"+option[0]),option[1])
            press(findChild(editor,"option_"+field+"_"+fields[field]))
            compare(editor.draft[field],fields[field])
            compare(editor.draft.preset,"custom")
        }
        press(findChild(editor,"mixPreview"))
        verify(Backend.Player.transitionPreviewing)
        compare(JSON.parse(Backend.Player.lastTransitionPreview.recipeJson).loop,8)
        press(findChild(editor,"mixSave")); verify(!Backend.Player.transitionPreviewing)
        press(findChild(page,"mixPair_0")); press(findChild(editor,"preset_auto")); press(findChild(editor,"mixSave"))
        compare(Object.keys(Backend.Player.transitionEdits).length,0)
    }
    function test_auto_shows_the_real_plan_and_edits_start_from_it() {
        const root = createTemporaryObject(fixture,test), page = activate(root)
        press(findChild(page,"mixPair_0"))
        const editor = findChild(page,"mixEditor")
        const reason = findChild(editor,"mixAutoReason"), points = findChild(editor,"mixAutoPoints")
        tryVerify(() => editor.autoPlan.startAMs > 0)
        verify(editor.automatic && editor.shown.beatSync)
        compare(reason.text,"Mismo pulso, pero los tonos chocan: cruce breve con filtro")
        verify(points.text.includes("sincronizados"), points.text)
        verify(points.text.includes("4,2 s") || points.text.includes("4.2 s"), points.text)
        compare(findChild(editor,"mixBeatSync").checked,true)
        waitForRendering(editor)
        shoot(root,"auto")
        const plan = editor.autoPlan, end = plan.startAMs + plan.durationMs
        editor.change("durationMs",6000)
        compare(editor.draft.preset,"custom")
        compare(editor.draft.startAMs + 6000,end)
        compare(editor.draft.filter,plan.filter)
        verify(editor.draft.reason === undefined && !reason.visible)
        press(findChild(editor,"mixSave"))
        const saved = JSON.parse(Backend.Player.transitionJson("p1","spotify:track:t1","spotify:track:t2"))
        compare(saved.startAMs,end - 6000)
        // The saved edit wins; going back to Auto shows its plan again.
        press(findChild(page,"mixPair_0")); verify(!editor.automatic)
        press(findChild(editor,"preset_auto")); verify(reason.visible)
        compare(editor.shown.startAMs,plan.startAMs)
        keyClick(Qt.Key_Escape)
    }
    function test_reorder_by_mix_only_touches_the_queue() {
        const player = Backend.Player, rows = player.queue.count, last = player.queue.get(rows-1).uri
        player.reorderQueueByMix()
        compare(player.mixReorders,1); compare(player.queue.count,rows)
        compare(player.queue.get(0).uri,last)
        player.reorderQueueByMix()
    }
    function test_scroll_motion_and_return_focus() {
        height = 420
        Theme.performanceMode = false
        const root = createTemporaryObject(fixture,test), page = activate(root)
        const list = page.listView
        tryVerify(() => list.contentHeight > list.height)
        list.positionViewAtEnd()
        tryVerify(() => page.folded > 0.99)      // the title joins the strip
        list.positionViewAtBeginning()
        tryVerify(() => page.folded < 0.01)
        page.focusPair(0)
        const pair = findChild(page,"mixPair_0")
        keyClick(Qt.Key_Return)
        const editor = findChild(page,"mixEditor")
        verify(editor.opened)
        tryCompare(editor,"slide",0,3000)
        keyClick(Qt.Key_Escape)
        tryCompare(editor,"visible",false)
        verify(pair.activeFocus)
        Theme.reduceMotion = true
        keyClick(Qt.Key_Return); compare(editor.slide,0)
        keyClick(Qt.Key_Escape); tryCompare(editor,"visible",false)
    }
    function test_tone_contrast() {
        const item = createTemporaryObject(badge,test)
        function luminance(color) {
            const f = v => v <= 0.04045 ? v/12.92 : Math.pow((v+0.055)/1.055,2.4)
            return 0.2126*f(color.r) + 0.7152*f(color.g) + 0.0722*f(color.b)
        }
        for (const preset of Theme.palettes) for (const mode of ["dark","light"]) {
            Theme.palette = preset; Theme.mode = mode
            const colors = new Set()
            for (let i = 1; i <= 12; ++i) for (const letter of ["A","B"]) {
                item.tone = i + letter
                const a = luminance(item.color), b = luminance(item.children[0].color)
                verify((Math.max(a,b)+0.05)/(Math.min(a,b)+0.05) >= 4.5,item.tone)
                colors.add(item.color.toString())
            }
            compare(colors.size,24)
        }
    }
    function test_capture_and_narrow_layout() {
        const art = Qt.resolvedUrl("../../mock/assets/cover_teal.png").toString()
        const green = Qt.resolvedUrl("../../mock/assets/cover_green.png").toString()
        Backend.Library.currentImageUrl = art
        for (let i = 0; i < Backend.Library.tracks.count; ++i)
            Backend.Library.tracks.setProperty(i,"imageUrl",i % 2 ? green : art)
        Backend.Player.setTransitionJson("p1","spotify:track:t1","spotify:track:t2",JSON.stringify(Recipes.preset("fusion")))
        const root = createTemporaryObject(fixture,test), page = activate(root)
        const pair = findChild(page,"mixPair_0")
        tryCompare(pair,"presetName","Fusión")
        tryVerify(() => page.listView.itemAtIndex(0) && page.listView.itemAtIndex(0).trackBpm > 0)
        tryCompare(page.listView.itemAtIndex(0).artItem,"status",Image.Ready)
        waitForRendering(root)
        shoot(root,"playlist")
        press(pair)
        const editor = findChild(page,"mixEditor")
        tryCompare(editor,"opacity",1)
        tryVerify(() => editor.dataA.waveform.low.length && editor.dataB.waveform.high.length)
        waitForRendering(editor)
        shoot(root,"panel")
        width = 375
        tryVerify(() => editor.width <= 375)
        shoot(root,"panel-375")
        keyClick(Qt.Key_Escape); verify(!editor.opened)
        shoot(root,"playlist-375")
        Backend.Library.currentImageUrl = ""
    }
}
