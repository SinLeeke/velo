import QtQuick
import "../library"
import "../glass"
import "../../theme"

// Compatibility API for settings/device pickers; keyboard, focus, sizing and disabled state
// come from the same button as the rest of the library.
// G5a reference: with Glass a Liquid Glass lens (lit, bent rim at rest) swells under the pointer and the press grows the
// button (GlassLens.hostScale) instead of settling it; otherwise the press is LibraryButton's.
LibraryButton {
    id: control
    property string kind: "default"
    primary: kind === "accent"
    restFill: Theme.surface2
    ink: !enabled ? Theme.textSecondary : primary ? Theme.accentInk
         : kind === "danger" ? Theme.danger : Theme.text
    scale: lens.moves ? lens.hostScale : pressFactor
    GlassLens {
        id: lens
        parent: control.background
        anchors.fill: parent
        radius: parent ? parent.radius : 0
        rest: true
        hot: control.hovered && control.enabled
        down: control.down
        pressAt: Qt.point(control.pressX, control.pressY)
    }
}
