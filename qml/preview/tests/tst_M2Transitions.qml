import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"

// M2: the transition editor of Mixear on a playlist page («Transiciones»).
TestCase {
    id: test
    name: "M2Transitions"
    when: windowShown
    visible: true
    width: 900
    height: 700

    Component { id: tracksComponent; TrackListPage { width: test.width; height: test.height; playlistId: "m2list" } }
    SignalSpy { id: spy; target: Backend.Player; signalName: "transitionsChanged" }

    readonly property string a: "spotify:track:t1"
    readonly property string b: "spotify:track:t2"

    function init() {
        Theme.reduceMotion = true
        Theme.performanceMode = false
        Backend.Library.currentKind = "playlist"
        Backend.Library.currentListable = true
        Backend.Player.transitionEdits = ({})
        spy.clear()
    }
    function recipe() { return JSON.parse(Backend.Player.transitionJson("m2list", a, b)) }
    function openEditor(page) {
        const button = findChild(page, "mixTransitionsButton")
        verify(button)
        verify(button.visible)
        tryVerify(() => button.enabled)
        mouseClick(button)
        const editor = findChild(page, "mixEditor")
        verify(editor)
        tryCompare(editor, "opened", true)
        tryCompare(editor.pairList, "activeFocus", true)
        compare(editor.pairList.count, 2)
        return editor
    }
    function editorChild(editor, name) {
        let found = null
        tryVerify(() => (found = findChild(editor.pairList, name)) !== null && found.visible)
        // Clicks land once the connector has finished opening (the drawer clips its children and fades them in).
        const body = findChild(editor.pairList, "mixPairEditor")
        const drawer = body.parent.parent
        tryVerify(() => body.parent.opacity === 1 && found.mapToItem(drawer, 0, found.height).y <= drawer.height)
        return found
    }

    function test_edit_pair_with_keyboard_and_reset() {
        const page = createTemporaryObject(tracksComponent, test)
        const editor = openEditor(page)
        const list = editor.pairList
        keyClick(Qt.Key_Down)
        compare(list.currentIndex, 1)
        keyClick(Qt.Key_Up)
        compare(list.currentIndex, 0)
        compare(editor.selected, -1)
        keyClick(Qt.Key_Return)
        compare(editor.selected, 0)

        const mode = editorChild(editor, "mixModeSegment")
        compare(mode.current, "auto")
        mode.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], "m2list")
        compare(recipe().mode, "manual")
        compare(recipe().durationMs, 6000)

        const duration = editorChild(editor, "mixDurationSlider")
        duration.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(recipe().durationMs, 7000)
        compare(duration.Accessible.name, "Duración del fundido: 7 segundos")
        // Without motion the graph jumps to the new value.
        compare(findChild(list, "mixGraph").durationMs, 7000)

        const start = editorChild(editor, "mixStartSlider")
        start.forceActiveFocus()
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        compare(recipe().startBMs, 2000)
        // Up/Down inside the editor do not move the pair cursor.
        keyClick(Qt.Key_Down)
        compare(list.currentIndex, 0)

        const curve = editorChild(editor, "mixCurveSegment")
        curve.forceActiveFocus()
        keyClick(Qt.Key_Right)
        compare(recipe().curve, "graves")
        compare(findChild(list, "mixPair_0").Accessible.name, "De Marea de cobalto a Insomne: 7 s · Graves · B desde 2 s")

        mouseClick(editorChild(editor, "mixResetButton"))
        compare(recipe().mode, "auto")
        compare(editor.mode, "auto")
        compare(Backend.Player.transitionEdits[JSON.stringify(["m2list", a, b])], undefined)

        list.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        tryCompare(editor, "visible", false)
        verify(findChild(page, "mixTransitionsButton").activeFocus)
    }

    function test_slider_saves_on_release_only() {
        const page = createTemporaryObject(tracksComponent, test)
        const editor = openEditor(page)
        mouseClick(findChild(editor.pairList, "mixPair_0"))
        compare(editor.selected, 0)
        mouseClick(editorChild(editor, "mixModeSegment"), editorChild(editor, "mixModeSegment").width - 10, 10)
        compare(recipe().mode, "manual")
        spy.clear()
        const duration = editorChild(editor, "mixDurationSlider")
        const y = duration.height / 2
        mousePress(duration, 2, y)
        mouseMove(duration, duration.width / 2, y, -1, Qt.LeftButton)
        mouseMove(duration, duration.width - 2, y, -1, Qt.LeftButton)
        compare(spy.count, 0)
        compare(editor.durationS, 12)
        mouseRelease(duration, duration.width - 2, y)
        compare(spy.count, 1)
        compare(recipe().durationMs, 12000)
        // The open connector shows the change.
        compare(findChild(editor.pairList, "mixPair_0").Accessible.name, "De Marea de cobalto a Insomne: 12 s · Lineal")
        keyClick(Qt.Key_Escape)
        tryCompare(editor, "visible", false)
    }

    function test_albums_have_no_transitions() {
        Backend.Library.currentKind = "album"
        const page = createTemporaryObject(tracksComponent, test)
        verify(!findChild(page, "mixTransitionsButton").visible)
    }
}
