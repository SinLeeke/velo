import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../library"

// Hero greeting at the top of Inicio: large display title by local hour + optional displayName,
// paired with a slot-stable secondary phrase. Choreographed entrance runs once per opening using
// only opacity and Translate.y; under reduceMotion no displacement ever happens.
Column {
    id: root
    spacing: Theme.space.xs

    property bool effectsAllowed: true
    property real tall: 680                  // of the window: the title takes its share of it
    readonly property string visibleName: Backend.Account.signedIn ? Backend.Account.displayName.trim() : ""
    readonly property string title: GreetingStore.titleFor(GreetingStore.slot, Math.max(0, GreetingStore.dawnVariant), visibleName)
    readonly property string subtitle: GreetingStore.phrase
    readonly property alias titleItem: titleLabel
    readonly property alias subtitleItem: phraseLabel
    readonly property alias titleShiftY: titleShift.y
    readonly property alias phraseShiftY: phraseShift.y

    function update(date, randomFn) {
        GreetingStore.refresh(date, randomFn)
    }

    function enter() {
        settle()
        if (!effectsAllowed) return
        if (Theme.reduceMotion) {
            if (Theme.h1.reduceFade > 0)
                reducedFade.restart()
            return
        }
        if (Theme.h1.greetingEnter <= 0) return
        titleShift.y = Theme.h1.greetingTitleRise
        phraseShift.y = Theme.h1.greetingPhraseRise
        fullEntrance.restart()
    }

    function settle() {
        if (fullEntrance.running) fullEntrance.stop()
        if (reducedFade.running) reducedFade.stop()
        titleLabel.opacity = 1
        phraseLabel.opacity = 1
        titleShift.y = 0
        phraseShift.y = 0
    }

    onEffectsAllowedChanged: if (!effectsAllowed) settle()
    Connections {
        target: Theme
        function onReduceMotionChanged() { if (Theme.reduceMotion) root.settle() }
        function onPerformanceModeChanged() { if (Theme.performanceMode) root.settle() }
    }

    // Wake at the next change of greeting, even if Inicio stays open all afternoon.
    // Resuming the app also catches a boundary crossed while the computer was asleep.
    function syncClock() {
        boundary.stop()
        if (!visible || Qt.application.state === Qt.ApplicationSuspended) return
        const now = new Date()
        update(now)
        const hour = now.getHours()
        const next = new Date(now)
        next.setHours(hour < 5 ? 5 : hour < 12 ? 12 : hour < 20 ? 20 : 24, 0, 0, 0)
        boundary.interval = Math.max(1, next.getTime() - now.getTime())
        boundary.start()
    }
    Timer { id: boundary; onTriggered: root.syncClock() }
    Component.onCompleted: syncClock()
    onVisibleChanged: syncClock()
    Connections {
        target: Qt.application
        function onStateChanged() { root.syncClock() }
    }

    TextMetrics {
        id: titleMeasure
        text: root.title
        font.family: Theme.family
        font.pixelSize: 100
        font.weight: Font.ExtraBold
        font.letterSpacing: 100 * Theme.stage.tight
    }

    LibraryLabel {
        id: titleLabel
        objectName: "homeGreeting"
        readonly property int size: Theme.stage.fit(titleMeasure.advanceWidth, width, root.tall)
        height: Math.round(Theme.stage.titleRise(root.tall) * 1.06)
        verticalAlignment: Text.AlignBottom
        width: parent.width
        text: root.title
        font.pixelSize: size
        font.weight: Font.ExtraBold
        font.letterSpacing: size * Theme.stage.tight
        transform: Translate { id: titleShift }
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    LibraryLabel {
        id: phraseLabel
        objectName: "homeGreetingPhrase"
        width: parent.width
        visible: text !== ""
        text: root.subtitle
        color: Theme.textSecondary
        font.pixelSize: Theme.h1.greetingSubtitle
        font.weight: Theme.type.regular
        wrapMode: Text.Wrap
        maximumLineCount: 2
        transform: Translate { id: phraseShift }
    }

    ParallelAnimation {
        id: fullEntrance
        ParallelAnimation {
            OpacityAnimator {
                target: titleLabel
                from: 0; to: 1
                duration: Math.max(1, Theme.h1.greetingEnter)
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.h1.easeOutQuint
            }
            NumberAnimation {
                target: titleShift
                property: "y"
                from: Theme.h1.greetingTitleRise; to: 0
                duration: Theme.h1.greetingEnter
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.h1.easeOutQuint
            }
        }
        SequentialAnimation {
            OpacityAnimator {
                target: phraseLabel
                from: 0; to: 0
                duration: Math.max(1, Theme.h1.greetingStep)
            }
            ParallelAnimation {
                OpacityAnimator {
                    target: phraseLabel
                    from: 0; to: 1
                    duration: Math.max(1, Theme.h1.greetingPhraseEnter)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.h1.easeOutQuint
                }
                NumberAnimation {
                    target: phraseShift
                    property: "y"
                    from: Theme.h1.greetingPhraseRise; to: 0
                    duration: Theme.h1.greetingPhraseEnter
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.h1.easeOutQuint
                }
            }
        }
    }

    ParallelAnimation {
        id: reducedFade
        OpacityAnimator {
            target: titleLabel
            from: 0; to: 1
            duration: Math.max(1, Theme.h1.reduceFade)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
        OpacityAnimator {
            target: phraseLabel
            from: 0; to: 1
            duration: Math.max(1, Theme.h1.reduceFade)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
    }
}
