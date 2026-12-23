import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"

TestCase {
    id: test
    name: "L2Dj"
    when: windowShown
    visible: true
    width: 375
    height: 600

    DjCard { id: card; x: 12; y: 12 }
    DjButton { id: bar; anchors.right: parent.right; anchors.bottom: parent.bottom }

    function init() {
        Theme.windowFocused = true
        Theme.performanceMode = false
        Theme.reduceMotion = true
        Backend.Player.djAvailable = true
        Backend.Player.djActive = false
        Backend.Settings.djVoice = "auto"
        Backend.Actions.djRequestState = ""
        Backend.Actions.djRequestLabel = ""
        Backend.Actions.lastDjRequest = ""
        Backend.Actions.djMood = ""
    }
    function cleanup() {
        for (const host of [card, bar]) {
            const panel = findChild(host, "djPanel")
            if (panel && panel.visible) {
                panel.close()
                tryCompare(panel, "visible", false)
            }
        }
    }
    function openPanel(host, buttonName) {
        const opener = findChild(host, buttonName)
        verify(opener)
        mouseClick(opener)
        const panel = findChild(host, "djPanel")
        verify(panel)
        tryCompare(panel, "opened", true)
        tryCompare(panel.field, "activeFocus", true)
        verify(!Backend.Player.djActive)
        return panel
    }
    function test_home_request_with_enter() {
        const panel = openPanel(card, "homeDjRequest")
        const status = findChild(panel.contentItem, "djRequestStatusText")
        compare(status.text, "Un artista, una canción, un género… o elige un ánimo.")
        panel.field.text = "   "
        keyClick(Qt.Key_Return)
        compare(Backend.Actions.djRequestState, "")
        panel.field.text = "  boleros  "
        keyClick(Qt.Key_Return)
        compare(Backend.Actions.lastDjRequest, "boleros")
        compare(status.text, "Buscando…")
        verify(!panel.dotsRunning)
        tryCompare(Backend.Actions, "djRequestState", "sonando")
        compare(status.text, "Sonando: Radio de boleros")
        verify(Backend.Player.djActive)
        keyClick(Qt.Key_Escape)
        tryCompare(panel, "visible", false)
        verify(findChild(card, "homeDjRequest").activeFocus)
    }
    function test_bar_voice_with_keyboard_and_escape() {
        const panel = openPanel(bar, "playerBarDjRequest")
        verify(panel.above)
        const voice = findChild(panel.contentItem, "djVoice_35")
        keyClick(Qt.Key_Tab)                 // the moods are one stop
        verify(findChild(panel.contentItem, "djMood_energia").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(findChild(panel.contentItem, "djVoice_auto").activeFocus)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Tab)
        keyClick(Qt.Key_Tab)                 // auto, 1, 33, 35: voice 33 sits before 35
        verify(voice.activeFocus)
        keyClick(Qt.Key_Return)
        compare(Backend.Settings.djVoice, "35")
        compare(Backend.Actions.djVoicePreviews, 1, "the chosen voice introduces itself")
        compare(findChild(panel.contentItem, "djPanelVoice").text, "Mujer · tono alto")
        compare(card.subtitle, "Mujer · tono alto")
        keyClick(Qt.Key_Tab)
        keyClick(Qt.Key_Tab)
        verify(panel.field.activeFocus)
        keyClick(Qt.Key_Escape)
        tryCompare(panel, "visible", false)
        verify(findChild(bar, "playerBarDjRequest").activeFocus)
    }
    function test_moods_play_and_move_only_when_awake() {
        Theme.reduceMotion = false
        const panel = openPanel(bar, "playerBarDjRequest")
        const calm = findChild(panel.contentItem, "djMood_calma")
        const party = findChild(panel.contentItem, "djMood_fiesta")
        verify(!calm.awake && !party.awake, "nothing moves at rest")
        mouseClick(calm)
        compare(Backend.Actions.djMood, "calma")
        verify(calm.selected && calm.awake)
        tryCompare(Backend.Actions, "djRequestState", "sonando")
        compare(findChild(panel.contentItem, "djRequestStatusText").text, "Sonando: Relajo")
        Backend.Player.contextUri = "spotify:album:x"
        verify(!calm.selected, "another album ends the mood")
        Backend.Player.contextUri = ""
        Theme.performanceMode = true
        verify(calm.selected && !calm.awake)
        Theme.performanceMode = false
        keyClick(Qt.Key_Left)
        verify(party.activeFocus && party.awake)
        keyClick(Qt.Key_Return)
        compare(Backend.Actions.djMood, "fiesta")
        verify(!calm.selected)
        Backend.Actions.djRequest("boleros")
        verify(!party.selected, "a written request takes the mood's place")
    }
    function test_search_feedback_and_motion() {
        Theme.reduceMotion = false
        const panel = openPanel(bar, "playerBarDjRequest")
        const status = findChild(panel.contentItem, "djRequestStatusText")
        Backend.Actions.djRequestState = "buscando"
        verify(panel.dotsRunning)
        Theme.performanceMode = true
        verify(!panel.dotsRunning)
        Theme.performanceMode = false
        Theme.windowFocused = false
        verify(!panel.dotsRunning)
        Theme.windowFocused = true
        verify(panel.dotsRunning)
        Backend.Actions.djRequestState = "sin_resultados"
        verify(!panel.dotsRunning)
        compare(status.text, "No encontré eso. Prueba con otro nombre.")
        Backend.Actions.djRequestState = "error"
        compare(status.text, "No pude pedirlo. Prueba de nuevo.")
        Backend.Actions.djRequestState = "buscando"
        keyClick(Qt.Key_Escape)
        tryCompare(panel, "visible", false)
        verify(!panel.dotsRunning)
    }
    function test_primary_clicks_data() {
        return [{ tag: "Inicio", fromCard: true }, { tag: "barra", fromCard: false }]
    }
    function test_primary_clicks(data) {
        const button = data.fromCard ? card : findChild(bar, "playerBarDj")
        mouseClick(button)
        verify(Backend.Player.djActive)
        const step = Backend.Player.djDemoStep
        mouseClick(button)
        compare(Backend.Player.djDemoStep, step + 1)
        verify(!findChild(data.fromCard ? card : bar, "djPanel").visible)
    }
}
