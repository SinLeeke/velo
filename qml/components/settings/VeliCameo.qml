import QtQuick
import "../../theme"
import "../mascot"

// P5a: Veli as a small illustration (Ajustes, Login, empty states), reusing the window mascot.
// `pose` holds one of her strips ("sad", "sleep", "think"…); "" = she waves once. Either way she
// freezes after the wave or `Theme.p5a.veliHold` ms, so nothing animates at rest. Not draggable.
// `pixels` = screen pixels per sprite pixel (whole numbers keep the pixel art crisp).
Item {
    id: cameo
    property string pose: ""
    property int pixels: 2
    readonly property alias mascot: m
    implicitWidth: 48 * pixels
    implicitHeight: implicitWidth
    Accessible.ignored: true          // decorative: the text next to her says it

    Mascot {
        id: m
        enabled: false
        width: box; height: box
        transformOrigin: Item.TopLeft
        scale: cameo.implicitWidth / box
        // shortcut: holds the pose through Mascot's public `physical` (it outranks moods and
        // reactions); upgrade when Mascot exposes a pose override.
        physical: cameo.pose
        property bool frozen: false
        function freeze() { frozen = true; dozed = true }
        onOneShotChanged: if (oneShot === "" && cameo.pose === "") freeze()
        onDozedChanged: if (frozen && !dozed) dozed = true
    }
    Timer { interval: Theme.p5a.veliHold; running: m.live; onTriggered: m.freeze() }
}
