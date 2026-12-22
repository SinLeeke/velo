import QtQuick
import QtQuick.Effects
import "../../theme"
import "../library"

// Shelf card for Inicio: extends MediaCard with immediate subtle hover lift (1.02) and press
// settle (0.98), an SDF RectangularShadow whose opacity fades in on hover/focus, and a crisp
// Theme.focusRing border on keyboard focus. Under reduceMotion / performanceMode scale stays 1.
MediaCard {
    id: card
    Accessible.role: Accessible.Button

    readonly property bool motionAllowed: card.effectsAllowed && Theme.motion.scale > 0
    scale: !motionAllowed || !enabled ? 1
        : down ? Theme.h1.shelfPressScale
        : hovered ? Theme.h1.shelfHoverScale : 1
    Behavior on scale {
        enabled: card.motionAllowed
        ScaleAnimator {
            id: cardScale
            duration: Math.max(1, card.down || card.hovered ? Theme.motion.instant : Theme.motion.fast)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
    }
    onMotionAllowedChanged: if (!motionAllowed) { cardScale.complete(); grow() }

    // P5a peek: on hover / focus the cover lifts a few px (spring) and the play disc grows from
    // its centre (MediaCard's own fade stays; its rise is dropped). It reaches into MediaCard's
    // contentItem: artwork = first child, its Loader holds the disc; if that shape ever changes,
    // the card simply has no peek. Motion off: no lift, the disc only fades.
    readonly property bool peeking: motionAllowed && enabled && (hovered || visualFocus)
    readonly property Item art: contentItem && contentItem.children.length > 0 ? contentItem.children[0] : null
    property Item playDisc: null
    property Translate artLift: Translate {
        y: card.peeking ? -Theme.p5a.peekLift : 0
        Behavior on y {
            enabled: card.motionAllowed
            SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.25 }
        }
    }
    property SpringAnimation discSpring: SpringAnimation {
        property: "scale"
        spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon
    }
    function findDisc() {
        playDisc = null
        if (!art) return
        art.transform = [artLift]
        for (let i = 0; i < art.children.length; ++i) {
            const c = art.children[i]
            if (c instanceof Loader && c.item) { playDisc = c.item; playDisc.transform = []; break }
        }
        if (playDisc) playDisc.scale = playShown || !motionAllowed ? 1 : Theme.p5a.peekPlayFrom
    }
    function grow() {
        if (!playDisc) return
        discSpring.stop()
        if (!motionAllowed) { playDisc.scale = 1; return }
        discSpring.target = playDisc
        discSpring.to = playShown ? 1 : Theme.p5a.peekPlayFrom
        discSpring.start()
    }
    onPlayShownChanged: grow()
    onPlayableChanged: Qt.callLater(findDisc)
    Component.onCompleted: Qt.callLater(findDisc)

    // No box: the cover carries its own shadow and lifts out of it.
    background: Item {
        RectangularShadow {
            x: Theme.space.sm; y: Theme.space.sm
            width: parent.width - 2 * x
            height: width
            radius: card.portrait ? width / 2 : Theme.radius.md
            offset.y: Theme.px(card.surfaceShown ? 16 : 8)
            blur: Theme.px(card.surfaceShown ? 34 : 22)
            spread: -Theme.px(3)
            visible: Theme.relief.drawn
            color: Theme.stage.shadow
        }
        Rectangle {
            anchors.fill: parent
            visible: card.visualFocus
            radius: Theme.radius.lg
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
    }
}
