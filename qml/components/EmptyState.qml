import QtQuick
import Velo.Backend as Backend
import "../theme"
import "library"
import "settings"

// P5a: empty and error states with Veli instead of a bare line of text: Veli (sad on errors,
// asleep when there is nothing yet, thinking when a search finds nothing), a title, an optional
// line and one optional action. It fades and rises in once (instant with Reducir movimiento and
// Modo rendimiento); Veli freezes after a moment, so nothing runs at rest.
Column {
    id: root
    property string mood: "sleep"           // "sad" | "sleep" | "think" | "" (she waves)
    // Any of her strips (mascot/sheets.js) instead of `mood`, only for people who keep Veli on.
    property string mascotPose: ""
    property string title: ""
    property string message: ""
    property string actionText: ""
    property bool error: false
    property bool centered: true
    signal actionRequested()
    width: Theme.p5a.emptyWidth
    spacing: Theme.space.md
    transform: Translate { id: shift }
    Accessible.role: error ? Accessible.AlertMessage : Accessible.StaticText
    Accessible.name: title + (message !== "" ? ". " + message : "")

    VeliCameo {
        id: veli
        objectName: "emptyStateVeli"
        x: root.centered ? (root.width - width) / 2 : 0
        pose: root.mascotPose !== "" && Backend.Settings.mascotEnabled ? root.mascotPose : root.mood
        pixels: Math.max(1, Math.round(2 * Theme.zoomFactor))
    }
    LibraryLabel {
        width: root.width
        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
        text: root.title
        wrapMode: Text.Wrap
        font.pixelSize: Theme.type.title
        font.weight: Theme.type.semibold
        Accessible.ignored: true
    }
    LibraryLabel {
        objectName: "emptyStateMessage"
        width: root.width
        visible: root.message !== ""
        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
        text: root.message
        color: root.error ? Theme.danger : Theme.textSecondary
        wrapMode: Text.Wrap
        lineHeight: Theme.type.bodyLineHeight
        Accessible.ignored: true
    }
    Item { width: 1; height: Theme.space.xs; visible: root.actionText !== "" }
    LibraryButton {
        objectName: "emptyStateAction"
        visible: root.actionText !== ""
        x: root.centered ? (root.width - width) / 2 : 0
        text: root.actionText
        onClicked: root.actionRequested()
    }

    FirstUseReveal { id: reveal; item: root; shift: shift; effectsAllowed: root.visible && Theme.motion.scale > 0 }
    onVisibleChanged: if (visible) reveal.begin()
    Component.onCompleted: if (visible) reveal.begin()
}
