import QtQuick
import Velo.Backend
import "../../theme"

// The room behind Now Playing. Holds the scene the user chose (Visualizer.scene) and crossfades to
// the next one; "calm" (or an unknown name) shows none: the host paints its still background.
Item {
    id: stage

    property string wanted: Visualizer.scene
    property bool allowed: true                  // the host: visualizer on, something playing
    property bool live: allowed && Theme.v6.live && visible
    property real presence: 1
    property Item cover: null                    // CoverArt
    property rect coverRect: Qt.rect(0, 0, 0, 0)
    property url blurSource
    property vector4d quietA: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietB: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietC: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietD: Qt.vector4d(0, 0, 0, 0)

    readonly property var names: ["fluid", "glass", "beam", "matter"]
    readonly property var labels: ({ fluid: qsTr("Fluido"), beam: qsTr("Proyector"), glass: qsTr("Cristal"), matter: qsTr("Materia"), calm: qsTr("Calma") })
    readonly property string shown: allowed && names.indexOf(wanted) >= 0 ? wanted : ""
    readonly property bool active: shown !== "" || fade.running     // the host's own background can rest
    readonly property bool covering: shown !== "" && !fade.running && front !== null && front.status === Loader.Ready
    property Loader front: null
    // The press in course has something of the scene in the hand: it is not a click on the background.
    readonly property bool grabbed: front !== null && front.item !== null && front.item.grabbed === true
    function next() {
        const all = names.concat("calm")
        return all[(all.indexOf(wanted) + 1) % all.length]
    }

    Image {
        id: small
        source: stage.blurSource
        visible: false
        asynchronous: true
        smooth: true
    }

    component Slot: Loader {
        id: slot
        anchors.fill: parent
        property string name: ""
        opacity: 0
        visible: opacity > 0
        asynchronous: true
        source: name === "fluid" ? Qt.resolvedUrl("FluidScene.qml")
              : name === "beam" ? Qt.resolvedUrl("BeamScene.qml")
              : name === "glass" ? Qt.resolvedUrl("GlassScene.qml")
              : name === "matter" ? Qt.resolvedUrl("MatterScene.qml") : ""
        active: name !== ""
        onStatusChanged: if (status === Loader.Ready) stage.swap(this)
        Binding { target: slot.item; property: "live"; value: stage.live && stage.front === slot; when: slot.item !== null }
        Binding { target: slot.item; property: "presence"; value: stage.presence; when: slot.item !== null }
        Binding { target: slot.item; property: "coverRect"; value: stage.coverRect; when: slot.item !== null }
        Binding { target: slot.item; property: "coverCorner"; value: stage.cover ? stage.cover.artCorner : 0; when: slot.item !== null }
        Binding { target: slot.item; property: "art"; value: stage.cover ? stage.cover.artImage : null; when: slot.item !== null }
        Binding { target: slot.item; property: "artReady"; value: stage.cover !== null && stage.cover.hasArt; when: slot.item !== null }
        Binding { target: slot.item; property: "blur"; value: small.status === Image.Ready ? small : null; when: slot.item !== null }
        Binding { target: slot.item; property: "quietA"; value: stage.quietA; when: slot.item !== null }
        Binding { target: slot.item; property: "quietB"; value: stage.quietB; when: slot.item !== null }
        Binding { target: slot.item; property: "quietC"; value: stage.quietC; when: slot.item !== null }
        Binding { target: slot.item; property: "quietD"; value: stage.quietD; when: slot.item !== null }
    }
    Slot { id: slotA }
    Slot { id: slotB }

    onShownChanged: choose()
    Component.onCompleted: choose()
    function choose() {
        fade.stop()
        const back = front === slotA ? slotB : slotA
        if (shown === "") {
            if (front) leave(front)
            return
        }
        if (front && front.name === shown) {
            back.name = ""
            front.opacity = 1
            return
        }
        back.name = shown
        if (back.status === Loader.Ready) swap(back)
    }
    // The new scene goes on top and fades in; the old one stays opaque under it until it ends.
    function swap(slot) {
        if (slot.name !== shown || slot === front) return
        const old = front
        front = slot
        slot.z = 1
        if (old) old.z = 0
        if (Theme.motion.scale <= 0 || !old && presence < 1) {
            slot.opacity = 1
            if (old) drop(old)
            return
        }
        fade.leaving = old
        fade.target = slot
        fade.from = 0
        fade.to = 1
        fade.restart()
    }
    function leave(slot) {
        front = null
        if (Theme.motion.scale <= 0) { drop(slot); return }
        fade.leaving = slot
        fade.target = slot
        fade.from = slot.opacity
        fade.to = 0
        fade.restart()
    }
    function drop(slot) { slot.opacity = 0; slot.name = "" }
    NumberAnimation {
        id: fade
        property Loader leaving: null
        property: "opacity"
        duration: Theme.motion.coverFade
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeInOut
        onStopped: if (leaving) { stage.drop(leaving); leaving = null }
    }
}
