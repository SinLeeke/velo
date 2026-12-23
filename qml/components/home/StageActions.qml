import QtQuick
import Velo.Backend as Backend
import "../../theme"

// Inicio's named shortcuts, one size and one pitch under the title: four pieces of glass, each with
// the mechanism of what it does. What this account or this song cannot do is not offered, and the
// rest closes up.
Row {
    id: actions
    property real unit: 1
    property real room: 440
    property bool effectsAllowed: true
    property real come: 1                          // 0-1: they pop up one after the other
    // Each takes its name's width and all keep the same air between names, as much as the room leaves.
    readonly property real taken: { let all = 0; for (const one of visibleChildren) all += one.width; return all }
    spacing: Math.max(Theme.px(8), Math.min(Theme.px(46) * Math.max(1, unit * 0.8), (room - taken) / Math.max(1, visibleChildren.length - 1)))
    signal navigate(string kind)
    signal focused()
    component Act: StageCharm {
        property int turn: 0
        unit: actions.unit
        effectsAllowed: actions.effectsAllowed
        come: { const t = Math.max(0, Math.min(1, (actions.come * 1.45 - turn * 0.15))); return 1 - Math.pow(1 - t, 4) }
        onActiveFocusChanged: if (activeFocus) actions.focused()
    }
    Act {
        objectName: "stageAct_liked"
        kind: 0
        text: qsTr("Tus me gusta")
        onClicked: actions.navigate("liked")
    }
    Act {
        objectName: "stageAct_mix"
        kind: 1
        turn: 1
        visible: Backend.Player.mixAvailable === true
        text: qsTr("Mezclar")
        toggles: true
        on: Backend.Library.mixPlaying === true
        onClicked: Backend.Library.toggleMixPlaying()
    }
    Act {
        objectName: "stageAct_shuffle"
        kind: 2
        turn: 2
        readonly property bool smart: Backend.Settings.smartShuffle === true
        visible: Backend.Player.hasSession
        text: smart ? qsTr("Aleatorio inteligente") : qsTr("Aleatorio")
        toggles: true
        on: Backend.Player.shuffle
        onClicked: Backend.Player.toggleShuffle()
    }
    Act {
        objectName: "stageAct_radio"
        kind: 3
        turn: 3
        visible: Backend.Player.hasSession && Backend.Player.trackUri !== ""
        text: qsTr("Radio de esta canción")
        onClicked: Backend.Player.startRadio(Backend.Player.trackUri)
    }
}
