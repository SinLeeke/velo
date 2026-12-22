import QtQuick
import QtQuick.Shapes
import Velo.Backend as Backend
import "../../theme"
import "../library"

LibraryPlayButton {
    id: play
    required property string contextUri
    readonly property bool current: contextUri !== "" && Backend.Player.contextUri === contextUri
    readonly property bool pausedGlyph: current && Backend.Player.isPlaying
    size: "lg"
    text: pausedGlyph ? qsTr("Pausar") : qsTr("Reproducir")
    enabled: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
    onClicked: if (current && Backend.Player.canControl) Backend.Player.playPause(); else Backend.Library.playCurrent()
    contentItem: Item {
        Shape {
            anchors.centerIn: parent
            width: 24; height: 24
            property real phase: play.pausedGlyph ? 1 : 0
            id: glyph
            Behavior on phase { NumberAnimation { duration: Theme.motion.fast } }
            // Two halves of the triangle separate into parallel pause bars.
            ShapePath {
                fillColor: Theme.accentFillInk; strokeWidth: -1
                startX: 5; startY: 2
                PathLine { x: 12 - 2 * glyph.phase; y: 6 - 4 * glyph.phase }
                PathLine { x: 12 - 2 * glyph.phase; y: 18 + 4 * glyph.phase }
                PathLine { x: 5; y: 22 }
            }
            ShapePath {
                fillColor: Theme.accentFillInk; strokeWidth: -1
                startX: 12 + 3 * glyph.phase; startY: 6 - 4 * glyph.phase
                PathLine { x: 22 - 2 * glyph.phase; y: 12 - 10 * glyph.phase }
                PathLine { x: 22 - 2 * glyph.phase; y: 12 + 10 * glyph.phase }
                PathLine { x: 12 + 3 * glyph.phase; y: 18 + 4 * glyph.phase }
            }
        }
    }
}
