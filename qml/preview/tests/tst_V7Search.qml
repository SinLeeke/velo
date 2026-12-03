import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../components/library"

TestCase {
    id: test
    name: "V7Search"
    visible: true
    when: windowShown
    width: 640
    height: 400
    Component { id: factory; SearchBox { width: 480 } }

    function test_late_thumbnail_updates_visible_row() {
        const box = createTemporaryObject(factory, test)
        box.focusField()
        keyClick("a")
        tryVerify(() => box.canChoose && box.front.itemAtIndex(0) !== null)
        keyClick(Qt.Key_Down)
        const row = box.front.itemAtIndex(0)
        const tile = row.contentItem.children[0]
        compare(tile.status, Image.Null)
        const url = Qt.resolvedUrl("../../mock/assets/cover_teal.png").toString()
        Backend.Library.searchSuggestions.setProperty(0, "imageUrl", url)
        tryCompare(tile, "status", Image.Ready)
        compare(tile.source.toString(), url)
        compare(box.front.itemAtIndex(0), row)
        compare(box.suggestIndex, 0)
        verify(box.field.activeFocus)
    }
}
