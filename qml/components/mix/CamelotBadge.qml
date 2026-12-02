import QtQuick
import "../../theme"
import "../library"

Rectangle {
    id: badge
    property string tone: ""
    implicitWidth: Theme.px(39)
    implicitHeight: Theme.px(22)
    radius: Theme.radius.sm
    readonly property bool known: /^(1[0-2]|[1-9])[AB]$/.test(tone)
    // Interleave the major/minor hues around the same twelve positions on the wheel.
    color: known ? Qt.hsla(((parseInt(tone) - 1) * 2 + (tone.endsWith("B") ? 1 : 0)) / 24,
                           0.56, Theme.dark ? 0.79 : 0.24, 1) : Theme.surface2
    LibraryLabel {
        anchors.centerIn: parent
        text: badge.known ? badge.tone : "—"
        color: badge.known ? (Theme.dark ? "#15191b" : "#ffffff") : Theme.textSecondary
        font.pixelSize: Theme.type.caption
        font.weight: Theme.type.bold
        font.features: Theme.tabularFeatures
    }
}
