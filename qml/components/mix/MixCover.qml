import QtQuick
import "../library"

// The software scene graph cannot sample ShapePath.fillItem.
LibraryArtwork {
    id: tile
    Image {
        anchors.fill: parent
        visible: GraphicsInfo.api === GraphicsInfo.Software && status === Image.Ready
        source: GraphicsInfo.api === GraphicsInfo.Software ? tile.source : ""
        sourceSize: Qt.size(tile.decodeSize(width),tile.decodeSize(height))
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }
}
