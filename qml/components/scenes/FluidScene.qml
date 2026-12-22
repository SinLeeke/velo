import QtQuick
import "../../theme"

// Placeholder: the room in its two blends until the real scene lands here.
Scene {
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.trio.a }
            GradientStop { position: 1; color: Theme.trio.b }
        }
    }
}
