import QtQuick
import QtQuick.Effects
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../flight"
import "../glass"

// Album / playlist / artist card. The art sits Theme.space.sm inside the hover surface, so
// lists of cards are offset by -Theme.space.sm to keep the art flush with page headings.
T.AbstractButton {
    id: card
    property string title
    property string subtitle
    property url artSource
    property bool portrait: false
    // M1: Spotify URI of what the card shows; enables the context menu (right click, Menu key).
    property string uri: ""
    property bool owned: false
    property string artistId: ""
    property string artistsJson: ""
    // R3 (P3-8): a play disc rises in over the art while the card is pointed at or focused, as
    // in the official app. Only for cards whose page can play them (`playable`); the page
    // decides what playing means (playRequested). The disc is not a Tab stop: Enter opens the
    // card and the context menu holds the rest.
    // playContext is the sole missing backend action (see the R3 integration request).
    // Hide the action until that invocable exists; other pages inherit the affordance.
    readonly property bool isTrack: uri.indexOf("spotify:track:") === 0
    property bool playable: uri !== "" && (isTrack || typeof Backend.Library.playContext === "function")
    readonly property alias artItem: cardArt
    signal playRequested()
    function play() {
        SongFlight.launch(cardArt, card.artSource, card.uri, card.portrait)
        if (isTrack) Backend.Library.openLink(uri)
        else if (uri !== "" && playable) Backend.Library.playContext(uri)
        else playRequested()
    }
    Connections {
        target: card
        function onClicked() {
            if (card.isTrack || (card.playable && card.uri === ""))
                SongFlight.launch(cardArt, card.artSource, card.uri, card.portrait)
        }
    }
    // Starting something new never needs an active session: with Premium, Velo's own engine
    // (or its one-time audio login) plays it. canControl alone left the disc disabled and faint
    // right after launch, until something played (user 2026-10-10).
    readonly property bool canStart: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
    readonly property var window: card.Window.window
    // Movimiento de interacción (regla 1): no depende de que suene música, solo de que la
    // ventana se vea.
    readonly property bool effectsAllowed: visible && Theme.motion.scale > 0
        && (!window || (window.visible && window.visibility !== Window.Minimized
            && (window.active || !Theme.pauseEffectsInBackground)))
    readonly property bool playShown: playable && enabled && (hovered || visualFocus)
    // Regla 4: la tarjeta de lo que suena (playlist, álbum, artista) usa el mismo acento.
    readonly property bool playingHere: uri !== "" && uri === Backend.Player.contextUri
    // Regla 2/M-1: presión visible en el propio elemento (scale, `instant` al presionar, `fast`
    // al soltar). Se escala la tarjeta entera, nunca el texto por separado.
    scale: down && enabled ? Theme.feel.pressScaleWide : 1
    transformOrigin: Item.Center
    Behavior on scale {
        ScaleAnimator { duration: Math.max(1, card.down ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    }
    implicitWidth: Theme.library.cardWidth
    // U4: as tall as its content plus the same Theme.space.sm inset as the top and the sides,
    // so the hover surface wraps the art and the text symmetrically.
    implicitHeight: cardContent.implicitHeight + Theme.space.sm
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    opacity: enabled ? 1 : Theme.library.disabledOpacity
    Accessible.name: qsTr("%1, %2").arg(title).arg(subtitle)
    // Space and Enter activate the focused card; the window's Space shortcut (play/pause) must not
    // take the key first (P1-3).
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    // Hover surface fades (opacity only): in at `instant`, out at `fast`.
    readonly property bool surfaceShown: enabled && (hovered || visualFocus)
    // P5c: subtle spring lift + raised shadow on hover / focus, coherent with Inicio's P5a peek
    // (HomeShelfCard defines `peeking` and owns its own cover lift + shadow).
    property bool hoverElevation: !("peeking" in card)
    readonly property bool elevated: hoverElevation && effectsAllowed && surfaceShown && !down
    onEffectsAllowedChanged: if (!effectsAllowed) shadowFade.complete()
    transform: Translate {
        id: hoverRise
        objectName: "mediaCardLift"
        y: card.elevated ? -Theme.p5c.cardLift : 0
        Behavior on y {
            enabled: card.effectsAllowed
            SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.25 }
        }
    }
    background: Rectangle {
        radius: Theme.radius.lg
        color: card.visualFocus ? Theme.selection : Theme.surface2
        opacity: card.surfaceShown ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, card.surfaceShown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        border.width: card.visualFocus ? Theme.stroke.focus : 0
        border.color: Theme.focusRing
        RectangularShadow {
            objectName: "mediaCardShadow"
            z: -1
            anchors.fill: parent
            radius: parent.radius
            offset.y: Theme.elevation.raised.offsetY
            blur: Theme.elevation.raised.blur
            spread: Theme.elevation.raised.spread
            visible: card.effectsAllowed
            color: Qt.rgba(0, 0, 0, Theme.elevation.raised.alpha)
            opacity: card.surfaceShown && !card.down ? 1 : 0
            Behavior on opacity {
                enabled: card.effectsAllowed
                OpacityAnimator {
                    id: shadowFade
                    duration: Math.max(1, card.surfaceShown ? Theme.motion.instant : Theme.motion.fast)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.motion.easeOut
                }
            }
        }
    }
    contentItem: Column {
        id: cardContent
        spacing: Theme.space.sm
        topPadding: Theme.space.sm
        LibraryArtwork {
            id: cardArt
            objectName: "mediaCardArt"
            width: card.width - 2 * Theme.space.sm
            height: width
            anchors.horizontalCenter: parent.horizontalCenter
            source: card.artSource
            portrait: card.portrait
            fallback: card.portrait ? Qt.resolvedUrl("../../icons/person.svg") : Qt.resolvedUrl("../../icons/library_music.svg")
            // G5a reference: with Glass the cover sits under a Liquid Glass lens that bends its
            // rim while pointed at and lights up around the press (under the play disc).
            GlassLens {
                anchors.fill: parent
                radius: cardArt.cornerRadius
                image: card.artSource
                imageSize: Qt.size(cardArt.decodeSize(width), cardArt.decodeSize(height))
                swell: false
                refraction: Theme.g5.coverRefraction
                hot: card.hovered && card.enabled
                down: card.down
                pressAt: cardArt.mapFromItem(card, card.pressX, card.pressY)
            }
            // Fade + 8 px rise (opacity and Translate only), `fast`, ease-out; leaves the same way.
            // G5a-3: anchored inside the cover, bottom LEFT (it used to drift under the title in
            // narrow windows): it always sits on the picture whatever the card's width.
            Loader {
                active: card.playable
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Theme.space.sm
                width: Math.min(Theme.library.cardPlay, Math.max(0, parent.width - 2 * Theme.space.sm))
                height: width
                // G3: shared hover disc (slide + fade + spring scale; pause when this plays).
                sourceComponent: HoverPlayButton {
                    objectName: "mediaCardPlay"
                    iconSize: Theme.icon.lg
                    uri: card.uri
                    name: card.title
                    shown: card.playShown
                    selfPlays: false
                    // G5a-2: the disc's glass rim bends the cover under it.
                    lensImage: card.artSource
                    lensImageRect: Qt.rect(-parent.x, -parent.y, cardArt.width, cardArt.height)
                    onPlayRequested: card.play()
                }
            }
        }
        Column {
            x: Theme.space.sm
            width: card.width - 2 * x
            spacing: Theme.space.xxs
            Item {
                width: parent.width
                height: titleBase.implicitHeight
                LibraryLabel { id: titleBase; width: parent.width; text: card.title; font.weight: Theme.type.semibold; opacity: 1 - titleLit.opacity }
                LibraryLabel {
                    id: titleLit
                    objectName: "cardTitleLit"
                    width: parent.width; text: card.title; font.weight: Theme.type.semibold; color: Theme.accent
                    opacity: card.playingHere ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    }
                }
            }
            LibraryLabel { width: parent.width; text: card.subtitle; color: Theme.textSecondary; font.pixelSize: Theme.type.caption }
        }
    }

    function openMenu(x, y) {
        menuLoader.active = true
        menuLoader.item.openAt(card, x, y)
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        enabled: card.uri !== ""
        onTapped: point => card.openMenu(point.position.x, point.position.y)
    }
    Keys.onPressed: event => {
        if (!event.accepted && Nav.isContextMenuKey(event) && card.uri !== "") {
            event.accepted = true
            card.openMenu(card.width / 2, card.height / 2)
        }
    }
    // Created on first use: a page of cards does not build a menu per card.
    Loader {
        id: menuLoader
        active: false
        sourceComponent: TrackMenu {
            uri: card.uri
            owned: card.owned
            mediaTitle: card.title
            artistId: card.artistId
            artistsJson: card.artistsJson
        }
    }
}
