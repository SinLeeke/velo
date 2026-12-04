import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../controls"

// V5: Letra / Cola segmented tabs in Now Playing's right stage, with a spring-driven sliding
// capsule indicator (Translate only; zero layout animation, instant when motion.scale is 0).
Rectangle {
    id: bar
    objectName: "npStageTabs"

    property string currentTab: "lyrics"       // "lyrics" | "queue"
    property bool lyricsAvailable: true
    property int queueCount: 0
    signal tabSelected(string tab)

    readonly property bool interactionOn: visible && Window.window !== null && Theme.interactionAllowed
                                          && Theme.motion.scale > 0
    readonly property int pad: Theme.v5.tabPad
    readonly property real slotWidth: Math.max(1, (width - 2 * pad) / 2)

    implicitWidth: Theme.v5.tabBarWidth
    implicitHeight: Theme.v5.tabBarHeight
    radius: height / 2
    color: "transparent"
    Accessible.role: Accessible.PageTabList
    Accessible.name: qsTr("Vista lateral de Reproduciendo")

    function select(tab) {
        if (tab === "lyrics" && !lyricsAvailable)
            return
        if (tab === currentTab)
            return
        tabSelected(tab)
    }

    Rectangle {
        id: indicator
        objectName: "npTabIndicator"
        x: bar.pad + Theme.space.md
        anchors.bottom: parent.bottom
        readonly property real targetWidth: bar.slotWidth - 2 * Theme.space.md
        width: targetWidth
        Behavior on width {
            enabled: Theme.g5.lens
            SpringAnimation {
                spring: Theme.g5.slide.spring
                damping: Theme.g5.slide.damping
                epsilon: Theme.g5.epsilon
            }
        }
        height: Theme.stroke.focus
        radius: height / 2
        color: Theme.cover.ink
        readonly property real targetX: bar.currentTab === "queue" ? bar.slotWidth : 0
        property real glassX: targetX
        Behavior on glassX {
            enabled: Theme.g5.lens
            SpringAnimation {
                spring: Theme.g5.slide.spring
                damping: Theme.g5.slide.damping
                epsilon: Theme.g5.epsilon
            }
        }
        VSegmented.TravelLens {
            width: indicator.width
            height: indicator.height
            radius: indicator.radius
            targetX: indicator.targetX - indicatorShift.x
            targetWidth: indicator.targetWidth
        }
        transform: Translate {
            id: indicatorShift
            x: Theme.g5.lens ? indicator.glassX : indicator.targetX
            Behavior on x {
                enabled: bar.interactionOn && !Theme.g5.glass
                SpringAnimation {
                    spring: Theme.v5.tabSpring
                    damping: Theme.v5.tabDamping
                    epsilon: Theme.v5.tabEpsilon
                }
            }
        }
    }

    component StageTabButton: T.AbstractButton {
        id: tabBtn
        property string tabId
        readonly property bool selectedTab: bar.currentTab === tabId
        width: bar.slotWidth
        height: bar.height - 2 * bar.pad
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        Accessible.role: Accessible.PageTab
        Accessible.name: text
        Accessible.selected: selectedTab
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Left || event.key === Qt.Key_Right)
                event.accepted = true
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onLeftPressed: if (bar.lyricsAvailable) { bar.select("lyrics"); lyricsTab.forceActiveFocus(Qt.TabFocusReason) }
        Keys.onRightPressed: { bar.select("queue"); queueTab.forceActiveFocus(Qt.TabFocusReason) }
        scale: down && enabled ? Theme.feel.pressScale : 1
        Behavior on scale {
            enabled: bar.interactionOn
            ScaleAnimator {
                duration: Math.max(1, tabBtn.down ? Theme.motion.instant : Theme.motion.fast)
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.motion.easeOut
            }
        }
        onClicked: bar.select(tabId)
        background: Rectangle {
            radius: height / 2
            color: !tabBtn.selectedTab && tabBtn.hovered && tabBtn.enabled
                   ? Theme.cover.pillHover : Theme.library.clearPaint
            border.width: tabBtn.visualFocus ? Theme.stroke.focus : 0
            border.color: Theme.cover.ink
        }
        contentItem: Text {
            text: tabBtn.text
            color: !tabBtn.enabled ? Theme.cover.inkFaint
                 : tabBtn.selectedTab ? Theme.cover.ink : Theme.coverInkSecondary
            font.family: Theme.family
            font.pixelSize: Theme.type.body
            font.weight: tabBtn.selectedTab ? Theme.type.bold : Theme.type.semibold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    Row {
        x: bar.pad
        y: bar.pad
        spacing: 0
        StageTabButton {
            id: lyricsTab
            objectName: "npTabLyrics"
            tabId: "lyrics"
            enabled: bar.lyricsAvailable
            text: qsTr("Letra")
        }
        StageTabButton {
            id: queueTab
            objectName: "npTabQueue"
            tabId: "queue"
            text: bar.queueCount > 0 ? qsTr("Cola · %1").arg(bar.queueCount) : qsTr("Cola")
        }
    }
}
