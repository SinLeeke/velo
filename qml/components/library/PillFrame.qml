import QtQuick
import "../../theme"
import "../glass"

// The body of a choice or a secondary action on a plain page (chips, voices, folded pills):
// glass/ButtonBody, chosen = the two blending colours melting into each other. The third colour
// stays with what plays.
ButtonBody {
    property bool selected: false
    kind: selected ? "chosen" : "secondary"
    Accessible.ignored: true
}
