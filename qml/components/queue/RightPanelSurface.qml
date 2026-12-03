import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../glass"

// A bounded cover sample for right-hand chrome in both Library and Now Playing.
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
        onColorChanged: ++revision
        Image {
            anchors.fill: parent
            source: Theme.g3.glass && surface.visible ? Backend.Player.blurUrl : ""
            sourceSize: Qt.size(Theme.cover.blurSourceSize, Theme.cover.blurSourceSize)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: Theme.glass.chromeWashOpacity
            onOpacityChanged: ++wash.revision
            onStatusChanged: ++wash.revision
        }
    }
}
