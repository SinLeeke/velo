import QtQuick
import "../library"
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
    ink: !enabled ? Theme.textSecondary : primary ? Theme.accentFillInk
         : kind === "danger" ? Theme.danger : Theme.text
    glassLensEnabled: true
}
