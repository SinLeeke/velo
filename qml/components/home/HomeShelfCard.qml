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
    onMotionAllowedChanged: if (!motionAllowed) { cardScale.complete(); shadowFade.complete(); grow() }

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

    background: Rectangle {
        radius: Theme.radius.lg
        color: card.visualFocus ? Theme.accentSoft : Theme.surface2
        opacity: card.surfaceShown ? 1 : 0
        Behavior on opacity {
            enabled: card.effectsAllowed
            OpacityAnimator {
                duration: Math.max(1, card.surfaceShown ? Theme.motion.instant : Theme.motion.fast)
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.motion.easeOut
            }
        }
        border.width: card.visualFocus ? Theme.stroke.focus : 0
        border.color: Theme.focusRing

        RectangularShadow {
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
}
