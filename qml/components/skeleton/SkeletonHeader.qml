import QtQuick
import "../../theme"

// Placeholder of a playlist / album page header (LibraryPageHeader): cover, title at hero size,
// a line of details, and the round play disc with a secondary button beside it.
Item {
    id: header
    property real cover: Theme.library.headerCover
    implicitWidth: Theme.size.coverMin * 3
    implicitHeight: Math.max(cover, details.implicitHeight)
    Accessible.ignored: true

    Skeleton {
        id: art
        width: header.cover
        height: width
        radius: Theme.radius.lg
    }
    Column {
        id: details
        anchors.left: art.right
        anchors.leftMargin: Theme.space.xl
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Theme.space.md
        SkeletonText { width: parent.width * 0.25; fontSize: Theme.type.caption }
        SkeletonText { width: parent.width * 0.7; fontSize: Theme.type.hero }
        SkeletonText { width: parent.width * 0.45; fontSize: Theme.type.body }
        Row {
            spacing: Theme.space.md
            Skeleton { width: Theme.button.play.lg; height: width; radius: width / 2 }
            Skeleton { anchors.verticalCenter: parent.verticalCenter; width: Theme.size.coverMin / 2; height: Theme.button.height.md; radius: Theme.button.radius.md }
        }
    }
}
