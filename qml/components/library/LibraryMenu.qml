import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Effects
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../glass"
import "../controls"
import QtQuick.Templates as T
import "../motion"

Menu {
    id: libraryMenu
    // Reusable for track, artist, album and playlist menus when a seed URI is supplied.
    property string seedUri: ""
    // Q1: show disabled actions dimmed instead of hiding them (the queue menu explains why).
    property bool showDisabled: false
    property Action radioAction: Action {
        text: qsTr("Iniciar radio")
        enabled: libraryMenu.seedUri !== ""
        onTriggered: Backend.Player.startRadio(libraryMenu.seedUri)
    }
    property Action saveRadioAction: Action {
        text: qsTr("Guardar radio como playlist")
        enabled: libraryMenu.seedUri !== ""
        onTriggered: Backend.Library.saveRadioAsPlaylist(libraryMenu.seedUri)
    }
    // M1: "Compartir → Copiar enlace" (open.spotify.com link of the seed URI). R4: the link is
    // asked from Rust when the menu opens, never from a binding of every menu that exists.
    property string shareLink: ""
    property Action copyLinkAction: Action {
        text: qsTr("Copiar enlace")
        enabled: libraryMenu.shareLink !== ""
        onTriggered: Nav.copy(libraryMenu.shareLink)
    }
    onAboutToShow: shareLink = seedActions && seedUri !== "" ? Backend.Actions.shareUrl(seedUri) : ""
    // Submenus (e.g. the sleep timer) reuse the look without the seed actions.
    property bool seedActions: true
    Component.onCompleted: {
        if (!seedActions)
            return
        // Append after the existing actions, preserving their order and keyboard behavior.
        addAction(radioAction)
        addAction(saveRadioAction)
        addAction(copyLinkAction)
    }
    // R4: entries that carry an icon (e.g. the check of the active choice). While any entry has
    // one, every label starts after the icon column, so the labels stay aligned.
    property int iconEntries: 0
    implicitWidth: Theme.size.sidebar + Theme.space.xxl
    padding: Theme.space.xs
    margins: Theme.space.sm
    cascade: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    font.family: Theme.family
    font.pixelSize: Theme.type.body
    Accessible.role: Accessible.PopupMenu
    Accessible.name: title !== "" ? title : qsTr("Menú contextual")
    transformOrigin: entrance.origin
    enter: null
    property MenuMotion entrance: MenuMotion { popup: libraryMenu }
    property MenuHighlight travelHighlight: MenuHighlight { menu: libraryMenu; fill: Theme.glass.itemHoverFill }
    exit: entrance.exitTransition

    // Opens the menu at `(localX, localY)` in `anchor` coordinates, clamped to window bounds
    // so it never overflows the edges (940x560..1911x1027 and any Theme.zoom).
    function openAt(anchor, localX, localY) {
        if (!anchor) {
            popup()
            return
        }
        const win = anchor.Window.window
        if (!win || !win.contentItem) {
            popup(anchor, localX, localY)
            return
        }
        const pt = anchor.mapToItem(win.contentItem, localX, localY)
        const pad = Theme.space.sm
        const menuW = Math.max(implicitWidth, width)
        let visibleCount = 0
        for (let i = 0; i < count; ++i) {
            const it = itemAt(i)
            if (it && it.visible) visibleCount++
        }
        const estH = Math.min(
            win.height - 2 * pad,
            Math.max(implicitHeight, visibleCount * Theme.size.titleBar + topPadding + bottomPadding)
        )
        const clampedX = Math.max(pad, Math.min(pt.x, win.width - menuW - pad))
        const clampedY = Math.max(pad, Math.min(pt.y, win.height - estH - pad))
        const local = win.contentItem.mapToItem(anchor, clampedX, clampedY)
        popup(anchor, local.x, local.y)
    }

    delegate: MenuItem {
        id: entry
        readonly property bool isSubMenu: entry.subMenu !== null
        readonly property bool itemEnabled: isSubMenu ? entry.subMenu.enabled : entry.enabled
        implicitHeight: Theme.size.titleBar
        visible: itemEnabled || libraryMenu.showDisabled
        height: visible ? implicitHeight : 0
        font: libraryMenu.font
        Accessible.role: Accessible.MenuItem
        Accessible.name: entry.text
        Binding {
            target: entry
            property: "enabled"
            value: entry.subMenu ? entry.subMenu.enabled : true
            when: entry.isSubMenu
        }
        // U5: optional leading icon (Action { icon.source: … }), tinted like the label. Menus
        // whose actions have no icon keep the plain label, at the same position.
        readonly property bool hasIcon: entry.icon.source.toString() !== ""
        property bool counted: false
        function countIcon() {
            if (hasIcon === counted) return
            libraryMenu.iconEntries += hasIcon ? 1 : -1
            counted = hasIcon
        }
        onHasIconChanged: countIcon()
        Component.onCompleted: countIcon()
        Component.onDestruction: if (counted) libraryMenu.iconEntries--
        readonly property bool iconColumn: libraryMenu.iconEntries > 0
        arrow: Item { width: 0; height: 0; visible: false }
        contentItem: Row {
            spacing: Theme.space.md
            Item {
                visible: entry.iconColumn
                width: Theme.icon.md
                height: entry.availableHeight
                IconImage {
                    visible: entry.hasIcon
                    anchors.verticalCenter: parent.verticalCenter
                    source: entry.icon.source
                    sourceSize: Qt.size(Theme.icon.md, Theme.icon.md)
                    color: entry.itemEnabled ? Theme.textSecondary : Theme.textTertiary
                }
            }
            LibraryLabel {
                readonly property real leadW: entry.iconColumn ? Theme.icon.md + parent.spacing : 0
                readonly property real trailW: entry.isSubMenu ? Theme.icon.sm + parent.spacing : 0
                width: Math.max(0, entry.availableWidth - leadW - trailW)
                height: entry.availableHeight
                text: entry.text
                color: entry.itemEnabled ? Theme.text : Theme.textTertiary
                verticalAlignment: Text.AlignVCenter
            }
            Item {
                visible: entry.isSubMenu
                width: Theme.icon.sm
                height: entry.availableHeight
                IconImage {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("../../icons/chevron_right.svg")
                    sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                    color: entry.itemEnabled ? Theme.textSecondary : Theme.textTertiary
                }
            }
        }
        background: Rectangle {
            radius: Theme.radius.sm
            color: entry.highlighted && !libraryMenu.travelHighlight.shown
                ? (Theme.glass.enabled ? Theme.glass.itemHoverFill : Theme.surface3)
                : (Theme.glass.enabled ? Theme.library.clearPaint : Theme.surface2)
        }
    }
    // P2-1: lifted off the rows and cards (also surface2 on hover) by the popover elevation.
    // G2: switches to frosted thick Glass when Theme.glass.enabled; zero FBOs when off.
    background: GlassSurface {
        objectName: "libraryMenuSurface"
        material: "thick"
        radius: Theme.glass.enabled ? Theme.glass.radiusMd : Theme.radius.md
        neutralColor: Theme.surface2
        neutralBorderWidth: Theme.stroke.hairline
        neutralBorderColor: Theme.hairline
        neutralShadow: true
        neutralShadowColor: Theme.library.contextMenuShadow
    }

    component MenuMotion: PopupEntrance {
        id: motion
        fromScale: Theme.entrance.menuScale
        duration: Theme.g5.glass ? 0 : Theme.motion.instant
        property int origin: T.Popup.Top
        property Transition exitTransition: Transition {
            enabled: Theme.g5.lens
            NumberAnimation {
                property: "opacity"
                to: 0
                duration: Theme.g5.menuExitMs
            }
            NumberAnimation {
                property: "scale"
                to: Theme.g5.menuExitScale
                duration: Theme.g5.menuExitMs
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.motion.easeOut
            }
        }
        property SpringAnimation spring: SpringAnimation {
            target: motion.item
            property: "scale"
            from: Theme.g5.menuEnterScale
            to: 1
            spring: Theme.g5.press.spring
            damping: Theme.g5.press.damping
            epsilon: Theme.g5.epsilon
        }
        property Connections glassHook: Connections {
            target: motion.popup
            function onOpened() {
                if (!Theme.g5.lens || !motion.item)
                    return
                const popup = motion.popup
                const anchor = popup.parent
                if (anchor) {
                    const edge = anchor.mapToItem(motion.item, anchor.width / 2, anchor.height / 2)
                    const left = edge.x < motion.item.width / 3
                    const right = edge.x > motion.item.width * 2 / 3
                    if (edge.y > motion.item.height / 2)
                        motion.origin = left ? T.Popup.BottomLeft : right ? T.Popup.BottomRight : T.Popup.Bottom
                    else
                        motion.origin = left ? T.Popup.TopLeft : right ? T.Popup.TopRight : T.Popup.Top
                }
                motion.spring.restart()
            }
            function onAboutToHide() { motion.spring.stop() }
            function onClosed() { motion.origin = T.Popup.Top }
        }
        property Connections glassGate: Connections {
            target: Theme.g5
            function onLensChanged() { if (!Theme.g5.lens) motion.spring.complete() }
        }
    }

    component MenuHighlight: Rectangle {
        id: highlight
        objectName: "menuTravelHighlight"
        required property T.Menu menu
        required property color fill
        readonly property Item entry: menu.currentIndex >= 0 ? menu.itemAt(menu.currentIndex) : null
        readonly property bool shown: Theme.g5.lens && menu.visible && entry !== null && entry.highlighted === true
        parent: menu.contentItem.contentItem
        z: -1
        visible: shown
        readonly property real targetY: entry ? entry.y : 0
        y: targetY
        width: entry ? entry.width : 0
        height: entry ? entry.height : 0
        color: fill
        radius: Theme.radius.sm
        Behavior on y {
            enabled: Theme.g5.lens && menu.opened
            SpringAnimation { spring: Theme.g5.slide.spring; damping: Theme.g5.slide.damping; epsilon: Theme.g5.epsilon }
        }
        VSegmented.TravelLens {
            width: highlight.width
            height: highlight.height
            radius: highlight.radius
            targetY: highlight.targetY - highlight.y
        }
    }
}
