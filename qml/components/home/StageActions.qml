import QtQuick
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../library"

// Inicio's named shortcuts, one size and one pitch under the title. What this account or this song
// cannot do is not offered, and the rest closes up.
Row {
    id: actions
    property real unit: 1
    property real room: 440
    // Each takes its name's width and all keep the same air between names, as much as the room leaves.
    readonly property real taken: { let all = 0; for (const one of visibleChildren) all += one.width; return all }
    spacing: Math.max(Theme.px(8), Math.min(Theme.px(56) * Math.max(1, unit * 0.8), (room - taken) / Math.max(1, visibleChildren.length - 1)))
    signal navigate(string kind)
    signal focused()
    readonly property real disc: Math.round(Theme.px(46) * Math.min(1.35, unit))
    component Act: Item {
        id: act
        property string label: ""
        property url glyph
        property bool on: false
        property bool toggles: false
        signal done()
        width: Math.max(actions.disc, name.implicitWidth)
        height: button.height + Theme.px(7) + name.height
        Accessible.ignored: true
        IconButton {
            id: button
            objectName: "stageAct_" + act.objectName
            variant: "glass"
            anchors.horizontalCenter: parent.horizontalCenter
            width: actions.disc
            height: width
            iconSize: Theme.icon.lg
            text: act.label
            toolTip: ""
            iconSource: act.glyph
            toggle: act.toggles
            active: act.on
            activeInk: Theme.accent
            onActiveFocusChanged: if (activeFocus) actions.focused()
            onClicked: act.done()
        }
        LibraryLabel {
            id: name
            anchors.top: button.bottom
            anchors.topMargin: Theme.px(7)
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: act.label
            font.pixelSize: Theme.type.caption
            font.weight: Theme.type.semibold
            color: act.on ? Theme.accent : button.hovered ? Theme.text : Theme.textSecondary
            Accessible.ignored: true
        }
        TapHandler { onTapped: if (button.enabled) button.clicked() }
    }
    Act {
        objectName: "liked"
        label: qsTr("Tus me gusta")
        glyph: Qt.resolvedUrl("../../icons/favorite_fill.svg")
        onDone: actions.navigate("liked")
    }
    Act {
        objectName: "mix"
        visible: Backend.Player.mixAvailable === true
        label: qsTr("Mezclar")
        glyph: Qt.resolvedUrl("../../icons/blend.svg")
        toggles: true
        on: Backend.Library.mixPlaying === true
        onDone: Backend.Library.toggleMixPlaying()
    }
    Act {
        objectName: "shuffle"
        readonly property bool smart: Backend.Settings.smartShuffle === true
        visible: Backend.Player.hasSession
        label: smart ? qsTr("Aleatorio inteligente") : qsTr("Aleatorio")
        glyph: Qt.resolvedUrl("../../icons/shuffle.svg")
        toggles: true
        on: Backend.Player.shuffle
        onDone: Backend.Player.toggleShuffle()
    }
    Act {
        objectName: "radio"
        visible: Backend.Player.hasSession && Backend.Player.trackUri !== ""
        label: qsTr("Radio de esta canción")
        glyph: Qt.resolvedUrl("../../icons/radio.svg")
        onDone: Backend.Player.startRadio(Backend.Player.trackUri)
    }
}
