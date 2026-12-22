import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../components/library"
import "../../theme"

TestCase {
    id: test
    name: "S1Search"
    when: windowShown
    visible: true
    width: 640
    height: 440
    Item { id: outside; anchors.right: parent.right; width: 32; height: 32 }
    Component { id: factory; SearchBox { x: 16; y: 12; width: test.width - 100 } }
    SignalSpy { id: submitted; signalName: "submitted" }
    SignalSpy { id: closed; signalName: "closed" }
    property var box
    property var popup
    property bool reducedBefore

    function init() {
        reducedBefore = Theme.reduceMotion
        Theme.reduceMotion = true
        Backend.Library.cancelSearchSuggestions()
        box = createTemporaryObject(factory, test)
        popup = box.suggestionPopup
        submitted.target = box
        closed.target = popup
        submitted.clear()
        closed.clear()
        box.focusField()
    }
    function cleanup() {
        outside.forceActiveFocus()
        Backend.Library.suggestionTexts = []
        Backend.Library.suggestionDelay = 0
        Backend.Library.cancelSearchSuggestions()
        Theme.reduceMotion = reducedBefore
    }
    function typeAndWait() {
        keyClick("a")
        tryCompare(popup, "opened", true)
        wait(0)
    }
    function test_completion_row_searches_its_text() {
        Backend.Library.suggestionTexts = ["adele"]
        typeAndWait()
        tryVerify(() => box.front.count === 5 && box.front.itemAtIndex(0) !== null)
        const row = box.front.itemAtIndex(0)
        compare(row.kind, "query")
        compare(row.contentItem.children[0].fallback.toString().split("/").pop(), "search.svg")
        verify(!findChild(row, "suggestionSubtitle").visible)
        verify(!findChild(row, "suggestionSaveButton").visible)
        verify(!findChild(row, "suggestionHoverPlay").visible)
        compare(findChild(row, "suggestionTitle").text, "<b>a</b>dele")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(submitted.count, 1)
        compare(submitted.signalArguments[0][0], "adele")
        compare(box.text, "adele")
        verify(!popup.visible)
    }
    function test_typed_words_are_bold() {
        compare(box.highlight("Fleetwood Mac", "mac"), "Fleetwood <b>Mac</b>")
        compare(box.highlight("Mac Miller", "mil mac"), "<b>Mac</b> <b>Mil</b>ler")
        compare(box.highlight("Beyoncé", "BEYONCE"), "<b>Beyoncé</b>")
        compare(box.highlight("Emacs", "mac"), "Emacs")
        compare(box.highlight("Simon & <Garfunkel>", "gar"), "Simon &amp; &lt;<b>Gar</b>funkel&gt;")
        compare(box.highlight("Queen", ""), "Queen")
    }
    function test_long_highlighted_title_still_elides() {
        Backend.Library.suggestionTexts = ["a".repeat(200)]
        typeAndWait()
        tryVerify(() => box.front.itemAtIndex(0) !== null)
        const label = findChild(box.front.itemAtIndex(0), "suggestionTitle")
        tryVerify(() => label.truncated)
        compare(label.lineCount, 1)
    }
    function test_pending_and_empty_have_feedback() {
        Backend.Library.suggestionDelay = 250
        keyClick("x")
        verify(popup.visible, "the first keystroke opens loading feedback")
        const status = findChild(popup.contentItem, "suggestionStatus")
        verify(status.visible && status.text.indexOf("Buscando") >= 0)
        tryCompare(Backend.Library, "searchSuggesting", false)
        Backend.Library.searchSuggestions.clear()
        wait(0)
        verify(popup.visible && status.visible && status.text.indexOf("Buscando") < 0)
    }
    function test_pending_rows_cannot_win_enter() {
        typeAndWait()
        Backend.Library.suggestionDelay = 250
        keyClick("b")
        keyClick("c")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(submitted.count, 1)
        compare(submitted.signalArguments[0][0], "abc")
        wait(280)
        verify(!popup.visible)
    }
    function test_reset_does_not_close_popup() {
        typeAndWait()
        keyClick("b")
        wait(0)
        compare(closed.count, 0)
    }
    function test_clear_escape_and_late_reply() {
        Backend.Library.suggestionDelay = 250
        keyClick("x")
        keyClick(Qt.Key_Escape)
        verify(box.field.activeFocus, "first Escape cancels the pending query")
        verify(!popup.visible)
        keyClick(Qt.Key_Escape)
        verify(!box.field.activeFocus)
        box.focusField()
        keyClick("y")
        keyClick(Qt.Key_Backspace)
        compare(box.text, "")
        wait(280)
        verify(!popup.visible)
    }
    function test_click_outside_and_refocus() {
        typeAndWait()
        mouseClick(outside)
        tryCompare(popup, "visible", false)
        outside.forceActiveFocus()
        box.focusField()
        tryCompare(popup, "visible", true, 600)
    }
    function test_arrows_announce_and_keep_editor_focus() {
        typeAndWait()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Up)
        compare(box.suggestIndex, 0)
        verify(box.field.activeFocus)
        verify(box.field.Accessible.description.indexOf("Marea de cobalto") >= 0)
        keyClick(Qt.Key_Up)
        compare(box.suggestIndex, -1)
        keyClick(Qt.Key_Return)
        compare(submitted.signalArguments[0][0], "a")
    }
    function test_selection_slides_and_batches_crossfade() {
        Theme.reduceMotion = false
        typeAndWait()
        const list = findChild(popup.contentItem, "searchSuggestionList")
        const rowHeight = Theme.size.trackRow
        tryCompare(list, "height", list.count * rowHeight)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        verify(list.highlightItem.y < rowHeight)
        tryCompare(list.highlightItem, "y", rowHeight)
        const beforeHeight = popup.height
        Backend.Library.searchSuggestions.remove(2, 2)
        tryVerify(() => box.front !== list)
        verify(popup.height > beforeHeight - 2 * rowHeight)
        verify(list.opacity > 0 && box.front.opacity < 1)
        tryCompare(list, "opacity", 0)
        tryCompare(popup, "height", beforeHeight - 2 * rowHeight)
        verify(!box.front.cascade)
    }
    Component {
        id: wheelView
        Flickable { width: 240; height: 180; contentWidth: width; contentHeight: 1200; topMargin: 12 }
    }
    function test_wheel_accumulates_retargets_and_yields() {
        const flick = createTemporaryObject(wheelView, test)
        const component = Qt.createComponent("../../components/motion/SmoothWheel.qml")
        verify(component.status === Component.Ready, component.errorString())
        const wheel = createTemporaryObject(component, flick, {parent: flick})
        const performanceBefore = Theme.performanceMode
        try {
            Theme.reduceMotion = false
            Theme.performanceMode = false
            flick.contentY = 0
            mouseWheel(flick, 80, 80, 0, -120)
            mouseWheel(flick, 80, 80, 0, -120)
            verify(wheel.gliding)
            tryCompare(flick, "contentY", 2 * Theme.library.wheelScroll)
            mouseWheel(flick, 80, 80, 0, -120)
            const previous = flick.contentY
            wheel.handle({pixelDelta: Qt.point(0, 7), angleDelta: Qt.point(0, 120)})
            compare(flick.contentY, previous - 7)
            verify(!wheel.gliding)
            Theme.performanceMode = true
            mouseWheel(flick, 80, 80, 0, -120)
            verify(wheel.gliding && wheel.duration < 150)
            flick.contentY = 340
            verify(!wheel.gliding, "a scrollbar or keyboard scroll takes over")
            Theme.reduceMotion = true
            mouseWheel(flick, 80, 80, 0, 12000)
            compare(flick.contentY, flick.originY - flick.topMargin)
            mouseWheel(flick, 80, 80, 0, -12000)
            compare(flick.contentY, flick.originY + flick.contentHeight - flick.height)
            verify(!wheel.gliding)
        } finally {
            Theme.performanceMode = performanceBefore
        }
    }
    // At 1100 px the field measures 225: the list must still show whole titles.
    function test_narrow_field_drops_a_readable_list() {
        box.x = 200
        box.width = 225
        typeAndWait()
        compare(popup.width, Theme.searchBox.popupMinWidth)
        const left = popup.contentItem.mapToItem(null, 0, 0).x - popup.leftPadding
        verify(Math.abs(left + popup.width / 2 - (box.x + box.width / 2)) <= 1, "centred under the field")
    }
    function test_resize_with_popup_open() {
        typeAndWait()
        const win = box.Window.window
        const oldWidth = win.width, oldHeight = win.height
        try {
            win.width = 300
            win.height = 170
            box.width = 230
            wait(0)
            // Narrower than a readable list: it takes the window, never past its edges.
            compare(popup.width, win.width - 2 * popup.margins)
            const corner = popup.contentItem.mapToItem(null, 0, 0)
            verify(Math.abs(corner.x - popup.leftPadding - popup.margins) <= 1)
            verify(corner.y >= box.y + box.height)
            verify(corner.y + popup.availableHeight <= win.height)
            const list = findChild(popup.contentItem, "searchSuggestionList")
            verify(list.interactive && list.contentHeight > list.height)
            for (let i = 0; i < 4; ++i) keyClick(Qt.Key_Down)
            compare(box.suggestIndex, 3)
            keyClick(Qt.Key_Return)
            verify(!popup.visible)
        } finally {
            win.width = oldWidth
            win.height = oldHeight
        }
    }
}
