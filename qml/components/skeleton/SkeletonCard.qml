import QtQuick
import "../../theme"

// Placeholder of a grid / shelf card (MediaCard): square art inset by `inset`, then the title
// and subtitle lines at the card's type sizes. Same width and height as the card it stands for.
Item {
    id: card
    property real inset: Theme.space.sm
    property bool round: false                 // artist cards show round art
    implicitWidth: Theme.library.cardWidth
    implicitHeight: column.implicitHeight + Theme.space.sm
    Accessible.ignored: true

    Column {
        id: column
        x: card.inset
        y: card.inset
        width: card.width - 2 * card.inset
        spacing: Theme.space.sm
        Skeleton {
            width: parent.width
            height: width
            radius: card.round ? width / 2 : Theme.radius.md
        }
        Column {
            width: parent.width
            spacing: Theme.space.xxs
            SkeletonText { width: parent.width * 0.8; fontSize: Theme.type.body }
            SkeletonText { width: parent.width * 0.5; fontSize: Theme.type.caption }
        }
    }
}
