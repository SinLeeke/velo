import QtQuick
import QtQuick.Controls.impl
import "../../theme"

// The icon of a button, alive: the action it just did shows in how the icon moves, once, in
// 150-350 ms. The motion follows from the icon itself:
//   shuffle       its two arrows cross to the other lane and back into place
//   repeat        half a turn (the icon is its own half turn, so it lands exactly as it was)
//   favorite      a heartbeat; turning on, the colour fills it from below
//   volume        the speaker opens or closes its waves
//   skip_*        leans the way it goes; add turns a quarter; anything else: a small pop
// play(on) runs it. At rest it is one plain icon: transforms only, nothing is redrawn as a shape.
Item {
    id: glyph
    property url source
    property int size: Theme.icon.md
    property color color: Theme.text
    property bool mirrorIcon: false
    readonly property string name: source.toString().split("/").pop().replace(".svg", "")
    readonly property string move: name.startsWith("shuffle") ? "cross" : name.startsWith("repeat") || name === "refresh" ? "turn"
        : name.startsWith("favorite") ? "beat" : name.startsWith("volume") ? "waves" : name === "skip_next" || name === "arrow_forward" ? "next"
        : name === "skip_previous" || name === "arrow_back" ? "previous" : name === "add" || name === "settings" ? "quarter" : "pop"
    readonly property bool able: visible && Theme.motion.scale > 0 && Theme.windowVisible
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    function rest() {
        for (const a of [cross, turn, beat, lean, quarter, pop, waves]) a.stop()
        icon.scale = 1; icon.rotation = 0; flip.angle = 0; slide.x = 0; fill.share = 1; reveal.share = 1
    }
    function play(on) {
        if (!able) return
        rest()
        if (move === "cross") cross.start()
        else if (move === "turn") turn.start()
        else if (move === "beat") { beat.on = on !== false; beat.start() }
        else if (move === "next" || move === "previous") { lean.way = move === "next" ? 1 : -1; lean.start() }
        else if (move === "quarter") quarter.start()
        else if (move === "waves") waves.start()
        else { pop.on = on !== false; pop.start() }
    }

    Item {
        id: icon
        anchors.centerIn: parent
        width: glyph.size
        height: glyph.size
        transform: [
            Rotation { id: flip; origin.x: icon.width / 2; origin.y: icon.height / 2; axis { x: 1; y: 0; z: 0 } },
            Translate { id: slide },
            Scale { origin.x: icon.width / 2; xScale: glyph.mirrorIcon ? -1 : 1 }
        ]
        // While the heart fills, its outline waits underneath.
        IconImage {
            anchors.fill: parent
            visible: beat.running && beat.on && fill.share < 1
            source: visible ? Qt.resolvedUrl("../../icons/favorite.svg") : ""
            sourceSize: Qt.size(glyph.size, glyph.size)
            color: glyph.color
        }
        Item {   // clips from below (the heart) or from the left (the speaker's waves)
            id: fill
            property real share: 1
            clip: share < 1 || reveal.share < 1
            width: parent.width * (0.5 + 0.5 * reveal.share)
            height: parent.height * share
            y: parent.height - height
            QtObject { id: reveal; property real share: 1 }
            IconImage {
                y: -fill.y
                width: icon.width
                height: icon.height
                source: glyph.source
                sourceSize: Qt.size(glyph.size, glyph.size)
                color: glyph.color
            }
        }
    }

    NumberAnimation { id: cross; target: flip; property: "angle"; from: 0; to: 180; duration: Theme.live.cross; easing.type: Easing.InOutCubic; onStopped: flip.angle = 0 }
    NumberAnimation { id: turn; target: icon; property: "rotation"; from: 0; to: 180; duration: Theme.live.turn; easing.type: Easing.OutBack; easing.overshoot: Theme.live.overshoot; onStopped: icon.rotation = 0 }
    ParallelAnimation {
        id: beat
        property bool on: true
        NumberAnimation { target: fill; property: "share"; from: beat.on ? 0.12 : 1; to: 1; duration: Theme.live.fill; easing.type: Easing.OutCubic }
        SequentialAnimation {
            NumberAnimation { target: icon; property: "scale"; from: 1; to: beat.on ? Theme.live.systole : Theme.feel.unpopScale; duration: Theme.live.beat * 0.22; easing.type: Easing.OutQuad }
            NumberAnimation { target: icon; property: "scale"; to: beat.on ? Theme.live.diastole : 1; duration: Theme.live.beat * 0.28; easing.type: Easing.OutQuad }
            NumberAnimation { target: icon; property: "scale"; to: 1; duration: Theme.live.beat * 0.50; easing.type: Easing.OutBack; easing.overshoot: Theme.live.overshoot }
        }
    }
    SequentialAnimation {
        id: lean
        property int way: 1
        NumberAnimation { target: slide; property: "x"; from: 0; to: lean.way * Theme.live.lean; duration: Theme.motion.instant; easing.type: Easing.OutCubic }
        NumberAnimation { target: slide; property: "x"; to: 0; duration: Theme.live.back; easing.type: Easing.OutBack; easing.overshoot: Theme.live.overshoot }
    }
    NumberAnimation { id: quarter; target: icon; property: "rotation"; from: -90; to: 0; duration: Theme.live.turn; easing.type: Easing.OutBack; easing.overshoot: Theme.live.overshoot }
    ParallelAnimation {
        id: waves
        NumberAnimation { target: reveal; property: "share"; from: 0.1; to: 1; duration: Theme.live.waves; easing.type: Easing.OutCubic }
        NumberAnimation { target: icon; property: "scale"; from: 0.92; to: 1; duration: Theme.live.waves; easing.type: Easing.OutBack; easing.overshoot: Theme.live.overshoot }
    }
    SequentialAnimation {
        id: pop
        property bool on: true
        NumberAnimation { target: icon; property: "scale"; from: 1; to: pop.on ? Theme.feel.togglePop : Theme.feel.unpopScale; duration: Theme.motion.instant; easing.type: Easing.OutCubic }
        NumberAnimation { target: icon; property: "scale"; to: 1; duration: Theme.motion.fast; easing.type: Easing.OutCubic }
    }
}
