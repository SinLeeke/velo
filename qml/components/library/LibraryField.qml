import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import "../../theme"
import "../glass"

T.TextField {
    id: control
    property string accessibleName: ""
    implicitHeight: Theme.size.titleBar
    padding: Theme.space.md
    color: Theme.text
    placeholderTextColor: Theme.textSecondary
    selectionColor: Theme.accentFill
    selectedTextColor: Theme.accentFillInk
    font.family: Theme.family
    font.pixelSize: Theme.type.body
    selectByMouse: true
    hoverEnabled: true
    opacity: enabled ? 1 : Theme.library.disabledOpacity
    Accessible.role: Accessible.EditableText
    Accessible.name: accessibleName !== "" ? accessibleName : placeholderText
    // T.TextField draws no placeholder by itself (the Basic style adds this same item): without it
    // "¿Qué quieres escuchar?", "Buscar en la playlist"… never showed.
    PlaceholderText {
        x: control.leftPadding
        y: control.topPadding
        width: control.width - (control.leftPadding + control.rightPadding)
        height: control.height - (control.topPadding + control.bottomPadding)
        text: control.placeholderText
        font: control.font
        color: control.placeholderTextColor
        verticalAlignment: control.verticalAlignment
        elide: Text.ElideRight
        renderType: control.renderType
        visible: !control.length && !control.preeditText
    }
    // A groove: sunk where a button rises. Its lit lip keeps it findable (>= 3:1, WCAG 1.4.11);
    // the border is only the focus (and the plain version's edge).
    background: ButtonBody {
        kind: "field"
        radius: Theme.radius.field
        hot: control.hovered || control.activeFocus
        rim: Theme.controlBorder
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: control.activeFocus
            color: Theme.library.clearPaint
            border.color: Theme.focusRing
            border.width: Theme.stroke.focus
        }
    }
}
