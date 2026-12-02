import QtQuick
import "../../theme"

// Placeholder of a track row (TrackRow): same height, inset, spacing and columns, so the real
// rows fade in exactly where these stood. Columns at 0 width are left out, as in TrackRow.
Item {
    id: row
    property bool compact: false
    property real numberWidth: 0
    property real artSize: compact ? 0 : Theme.trackList.rowArt
    property real titleWidth: Theme.size.coverMin
    property real albumWidth: 0
    property real trailingWidth: Theme.trackList.durationWidth
    implicitWidth: Theme.size.coverMin * 3
    implicitHeight: compact ? Theme.trackList.compactRow : Theme.size.trackRow
    Accessible.ignored: true

    Row {
        anchors.fill: parent
        anchors.leftMargin: Theme.trackList.rowInset
        anchors.rightMargin: Theme.trackList.rowInset
        spacing: Theme.space.md
        Item {
            visible: row.numberWidth > 0
            width: row.numberWidth
            height: parent.height
            Skeleton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: Math.min(parent.width, Theme.space.md); height: Theme.space.md; radius: height / 2 }
        }
        Skeleton {
            visible: row.artSize > 0
            anchors.verticalCenter: parent.verticalCenter
            width: row.artSize
            height: width
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: row.titleWidth
            spacing: Theme.space.xxs
            SkeletonText { width: parent.width * 0.7; fontSize: Theme.type.body }
            SkeletonText { visible: !row.compact; width: parent.width * 0.4; fontSize: Theme.type.caption }
        }
        SkeletonText {
            visible: row.albumWidth > 0
            anchors.verticalCenter: parent.verticalCenter
            width: row.albumWidth * 0.55
            fontSize: Theme.type.body
        }
    }
    SkeletonText {
        visible: row.trailingWidth > 0
        anchors.right: parent.right
        anchors.rightMargin: Theme.trackList.rowInset
        anchors.verticalCenter: parent.verticalCenter
        width: row.trailingWidth * 0.6
        fontSize: Theme.type.body
    }
}
