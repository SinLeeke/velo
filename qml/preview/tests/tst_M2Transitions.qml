import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"

TestCase {
    id: test
    name: "M2Transitions"
    when: windowShown
    visible: true
    width: 900; height: 700
    Component { id: view; TrackListPage { width: test.width; height: test.height; playlistId: "m2list" } }
    SignalSpy { id: changes; target: Backend.Player; signalName: "transitionsChanged" }
    readonly property string a: "spotify:track:t1"
    readonly property string b: "spotify:track:t2"

    function init() {
        Theme.reduceMotion = true
        Backend.Library.openPlaylist("m2list")
        Backend.Library.mixCurrent = false
        Backend.Player.transitionEdits = ({})
        changes.clear()
    }
    function recipe() { return JSON.parse(Backend.Player.transitionJson("m2list",a,b)) }
    function child(page,name) {
        let item
        tryVerify(() => (item = findChild(page,name)) && item.visible,5000,name)
        return item
    }
    function playlist() {
        const page = createTemporaryObject(view,test)
        mouseClick(child(page,"mixButton"))
        tryVerify(() => page.mixingList)
        return page
    }
    function press(item) { item.forceActiveFocus(Qt.TabFocusReason); keyClick(Qt.Key_Return) }

    function test_edit_pair_with_keyboard_and_reset() {
        const page = playlist()
        const first = child(page,"mixPair_0"), second = child(page,"mixPair_1")
        compare(first.Accessible.name,"Transición de Marea de cobalto a Insomne: Auto")
        first.forceActiveFocus()
        keyClick(Qt.Key_Down); verify(second.activeFocus)
        keyClick(Qt.Key_Up); verify(first.activeFocus)
        keyClick(Qt.Key_Return)
        const editor = child(page,"mixEditor")
        verify(editor.opened)
        verify(child(editor,"mixSave").activeFocus)
        press(child(editor,"preset_fusion"))
        verify(editor.draft.beatSync)
        const duration = child(editor,"durationMs")
        duration.forceActiveFocus(); keyClick(Qt.Key_Right)
        const start = child(editor,"startBMs")
        start.forceActiveFocus(); keyClick(Qt.Key_Right); keyClick(Qt.Key_Right)
        compare(changes.count,0)
        compare(editor.draft.preset,"custom")
        press(child(editor,"mixSave"))
        compare(changes.count,1)
        compare(recipe().durationMs,7000); compare(recipe().startBMs,2000)
        compare(recipe().curve,"graves")
        compare(first.Accessible.name,"Transición de Marea de cobalto a Insomne: Personalizada")
        verify(first.activeFocus)
        keyClick(Qt.Key_Return)
        press(child(editor,"mixReset"))
        compare(recipe().mode,"auto")
        compare(Backend.Player.transitionEdits[JSON.stringify(["m2list",a,b])],undefined)
        verify(first.activeFocus)
    }
    function test_slider_draft_cancel_and_legacy_recipe() {
        Backend.Player.setTransition("m2list",a,b,"manual",4000,1000,"graves")
        const page = playlist(), pair = child(page,"mixPair_0")
        tryCompare(pair,"opacity",1)
        mouseClick(pair,pair.width-25,pair.height/2)
        const editor = child(page,"mixEditor")
        compare(editor.draft.eq,"bass_swap_center")
        changes.clear()
        const duration = child(editor,"durationMs")
        duration.forceActiveFocus(); wait(10)
        mousePress(duration,2,duration.height/2)
        mouseMove(duration,duration.width-2,duration.height/2,-1,Qt.LeftButton)
        mouseRelease(duration,duration.width-2,duration.height/2)
        compare(editor.draft.durationMs,12000)
        compare(changes.count,0)
        keyClick(Qt.Key_Escape)
        verify(!editor.opened); verify(pair.activeFocus)
        compare(recipe().durationMs,4000)
    }
    function test_albums_have_no_transitions() {
        Backend.Library.currentKind = "album"
        const page = createTemporaryObject(view,test)
        verify(!page.transitionsEditable)
        verify(!findChild(page,"mixPair_0"))
    }
}
