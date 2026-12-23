import QtQuick
import "../../theme"
import "../glass"

// The right-hand sheet, in both the Library and Now Playing. What shows through its glass is the
// song's light (the app's two blending colours), never a blurred cover: that brought hues of its own.
// Only GlassSurface draws it, through its rounded mask.
GlassSurface {
    id: surface
    material: "chrome"
    backdrop: wash
    Rectangle {
        id: wash
        anchors.fill: parent
        visible: false
        color: Theme.bg
        property int revision: 0
        readonly property color far: Theme.light.b
        onFarChanged: ++revision
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(Theme.bg, Qt.rgba(Theme.light.b.r, Theme.light.b.g, Theme.light.b.b, Theme.relief.sheetLight)) }
            GradientStop { position: 0.45; color: Theme.bg }
            GradientStop { position: 1; color: Qt.tint(Theme.bg, Qt.rgba(Theme.light.a.r, Theme.light.a.g, Theme.light.a.b, Theme.relief.sheetLight * 0.6)) }
        }
    }
}
