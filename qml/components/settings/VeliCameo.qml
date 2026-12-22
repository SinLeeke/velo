import QtQuick
import "../../theme"
import "../mascot"

// P5a: Veli as a small illustration (Ajustes, Login, empty states), reusing the window mascot.
// `pose` holds one of her strips ("sad", "sleep", "think"…); "" = she waves once, and while the
// cursor rests on her she shows her dances one after another. Otherwise she freezes after the wave
// or `Theme.p5a.veliHold` ms, so nothing animates at rest. Not draggable.
// `pixels` = screen pixels per sprite pixel (whole numbers keep the pixel art crisp).
Item {
    id: cameo
    property string pose: ""
    property int pixels: 2
    readonly property var dances: ["sway", "groove", "dance", "dance_spin", "dance_point", "headbang", "solo", "hype", "hype_pump", "sing", "dj"]
    property int turn: -1             // dance on show, -1 = none
    property int lastTurn: -1
    readonly property alias mascot: m
    implicitWidth: 48 * pixels
    implicitHeight: implicitWidth
    Accessible.ignored: true          // decorative: the text next to her says it

    Mascot {
        id: m
        enabled: false
        reactive: false
        width: box; height: box
        transformOrigin: Item.TopLeft
        scale: cameo.implicitWidth / box
        posed: cameo.turn >= 0 ? cameo.dances[cameo.turn] : cameo.pose
        property bool frozen: false
        function freeze() { frozen = true; dozed = true; hold() }
        function thaw() { frozen = false; dozed = false }
        onOneShotChanged: if (oneShot === "" && cameo.pose === "" && cameo.turn < 0) freeze()
        onDozedChanged: if (frozen && !dozed) dozed = true
        onBarDone: if (cameo.turn >= 0) cameo.turn = (cameo.turn + 1) % cameo.dances.length
    }
    HoverHandler {
        enabled: cameo.pose === "" && !m.still && !m.reduced
        onHoveredChanged: {
            if (hovered) {
                cameo.turn = (cameo.lastTurn + 1) % cameo.dances.length
                m.oneShot = ""
                m.thaw()
            } else if (cameo.turn >= 0) {
                cameo.lastTurn = cameo.turn
                cameo.turn = -1
                m.freeze()
            }
        }
    }
    Timer { interval: Theme.p5a.veliHold; running: m.live && cameo.turn < 0; onTriggered: m.freeze() }
}
