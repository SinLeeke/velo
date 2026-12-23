import QtQuick
import "../../theme"

// One scene of Inicio, for the room's lamp: while its section is the one being looked at, the light
// stands behind it, in the colours of `art`. One line inside the section declares it:
//     SceneLight { page: page; section: artistSection; art: firstCoverUrl }
// and, only if the default place does not suit, `spot` (what the lamp stands behind) and `floorAt`
// (its polished floor), both in the section's own coordinates.
QtObject {
    id: light
    required property var page                       // HomePage
    required property Item section
    property url art                                 // whose colours; empty: the song's
    property rect spot: Qt.rect(section.width * 0.14, section.height * 0.30, section.width * 0.72, section.height * 0.52)
    property real floorAt: -1
    property real beam: Theme.scenes.beam
    property real level: 1
    readonly property bool lit: page.lamp === light
    Component.onCompleted: page.lamps = page.lamps.concat(light)
}
