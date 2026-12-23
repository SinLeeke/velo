import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import QtQuick.Effects
import "../../theme"
import Velo.Backend as Backend

// Transparent title bar strip laid over the window content.
// On Windows, dragging, double-click to maximize, Snap and the system menu come from the
// native hit test (WM_NCHITTEST → HTCAPTION over this strip, crates/app/cpp/window_chrome.cpp).
// Anything inside the strip that takes clicks stays clickable: MouseArea, Controls, text inputs,
// or any item declaring `property bool veloNoDrag: true`. Full-page Flickables and full-stage
// DragHandlers do not block dragging, and `veloNoDragSubtree: true` skips scrolled-under content.
// The QML drag area below mirrors the same hit test for non-Windows platforms, tests and any
// client-area press on free points of the strip.
Item {
    id: bar

    property bool veloNoDrag: false
    property Item hitTestRoot: null
    property bool systemMoveEnabled: true
    signal systemMoveStarted()

    property string controlsStyle: "mac"     // "mac" | "windows"
    property color ink: Theme.text           // glyph color for the Windows-style buttons
    // T8: secondary tone of the strip (sleep-timer indicator). Main binds the view's own
    // measured secondary ink (textSecondary / coverInkSecondary): an opacity over `ink` fell
    // under the alpha Rust checks for the light cover veil.
    property color inkSecondary: Theme.textSecondary
    // T8: distance from the right edge the view keeps for its own controls in this strip (the
    // library's Ajustes/tema buttons, Now Playing's tool pill). The timer sits left of them.
    property real trailingReserve: 0
    // v0.9.2: alpha of a soft veil-coloured scrim behind the timer (Now Playing; Rust measures it
    // so the ink keeps its contrast over the lighter veil). 0 elsewhere: nothing is drawn.
    property real timerScrimOpacity: 0

    // `var`: under qmltestrunner the window is a QQuickView, which a `Window` property rejects.
    readonly property var window: Window.window
    readonly property real leadingInset: lights.visible ? lights.x + lights.width + Theme.windowControls.trafficGap / 2 + Theme.space.sm : 0
    readonly property real trailingInset: buttons.visible ? buttons.width : 0
    // Width the timer takes (0 while hidden), so the view can keep its own items clear of it.
    readonly property real timerWidth: timer.visible ? timer.width : 0

    // G5: through the native command (WM_SYSCOMMAND on Windows), so the system animates it.
    function toggleMaximized() {
        if (window)
            Backend.Desktop.toggleMaximizeWindow()
    }

    function beginSystemMove() {
        systemMoveStarted()
        if (systemMoveEnabled && window && typeof window.startSystemMove === "function")
            window.startSystemMove()
    }

    // Mirrors takesClicks / interactiveAt in crates/app/cpp/window_chrome.cpp so QML fallback
    // dragging and automated tests agree with the native hit test.
    function takesClicks(item) {
        if (typeof item.veloNoDrag === "boolean")
            return item.veloNoDrag
        if (item instanceof MouseArea)
            return item.acceptedButtons !== Qt.NoButton
        if (item instanceof T.Control)
            return !(item instanceof T.Pane) && !(item instanceof T.Container)
        if (item instanceof TextInput || item instanceof TextEdit)
            return true
        const fullPageOverlay = item.height > bar.height * 1.5
        if (item.resources) {
            for (let i = 0; i < item.resources.length; ++i) {
                const r = item.resources[i]
                if (!r || !r.enabled)
                    continue
                if (r instanceof TapHandler)
                    return true
                if (!fullPageOverlay && r instanceof DragHandler)
                    return true
            }
        }
        return false
    }

    function findInteractiveAt(rootItem, item, scenePos) {
        if (!item || !item.visible || !item.enabled || item.opacity <= 0)
            return null
        if (item.veloNoDragSubtree === true)
            return null
        const local = item.mapFromItem(rootItem, scenePos.x, scenePos.y)
        const inside = item.contains(local)
        if (item.clip && !inside)
            return null
        if (inside && takesClicks(item))
            return item
        const kids = item.children
        for (let i = 0; i < kids.length; ++i) {
            const hit = findInteractiveAt(rootItem, kids[i], scenePos)
            if (hit)
                return hit
        }
        return null
    }

    function dragBlockerAt(x, y) {
        const rootItem = bar.hitTestRoot || (window && window.contentItem ? window.contentItem : bar.parent)
        if (!rootItem)
            return null
        return findInteractiveAt(rootItem, rootItem, bar.mapToItem(rootItem, x, y))
    }

    function canDragAt(x, y) {
        return dragBlockerAt(x, y) === null
    }

    // Fallback drag and double-click strip; passes presses over interactive items straight through.
    MouseArea {
        id: dragArea
        objectName: "titleBarDragArea"
        anchors.fill: parent
        z: -1
        property bool veloNoDrag: false
        acceptedButtons: Qt.LeftButton
        property real pressX: 0
        property real pressY: 0
        property bool dragging: false
        readonly property int dragThreshold: Math.max(2, Theme.px(3))

        function inResizeBorder(mx, my) {
            const w = bar.window
            if (!w || w.visibility === Window.Maximized || w.visibility === Window.FullScreen)
                return false
            const b = Theme.px(6)
            return my < b || mx < b || mx >= bar.width - b
        }

        onPressed: mouse => {
            dragging = false
            if (inResizeBorder(mouse.x, mouse.y) || !bar.canDragAt(mouse.x, mouse.y)) {
                mouse.accepted = false
                return
            }
            pressX = mouse.x
            pressY = mouse.y
            mouse.accepted = true
        }
        onPositionChanged: mouse => {
            if (!pressed || dragging)
                return
            if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= dragThreshold) {
                dragging = true
                bar.beginSystemMove()
            }
        }
        onReleased: dragging = false
        onCanceled: dragging = false
        onDoubleClicked: mouse => {
            if (!inResizeBorder(mouse.x, mouse.y) && bar.canDragAt(mouse.x, mouse.y))
                bar.toggleMaximized()
        }
    }

    TrafficLights {
        id: lights
        objectName: "titleTrafficLights"
        visible: bar.controlsStyle === "mac"
        // Inside the library's sidebar sheet, clear of its corner; centred over the rail when folded.
        x: Theme.frame.lightsX
        y: Theme.frame.lightsY
    }

    WindowButtons {
        id: buttons
        objectName: "titleWindowButtons"
        visible: bar.controlsStyle === "windows"
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height
        ink: bar.ink
    }

    // Soft panel (RectangularShadow: one static quad) behind the timer, see timerScrimOpacity.
    RectangularShadow {
        objectName: "titleTimerScrim"
        visible: timer.visible && bar.timerScrimOpacity > 0
        x: timer.x - Theme.space.md
        y: timer.y - Theme.space.xs
        width: timer.width + 2 * Theme.space.md
        height: timer.height + 2 * Theme.space.xs
        radius: height / 2
        blur: Theme.space.md
        color: Theme.cover.veil
        opacity: bar.timerScrimOpacity
    }

    // T2: sleep-timer indicator. Not interactive: the strip keeps dragging the window.
    // T8: left of the view's own controls (trailingReserve), never under them.
    Row {
        id: timer
        objectName: "titleSleepTimer"
        readonly property bool active: Backend.Actions.sleepMinutes !== 0
        property int remainingMin: 1
        readonly property string label: Backend.Actions.sleepMinutes < 0
            ? qsTr("Al terminar la canción") : qsTr("%1 min").arg(remainingMin)
        visible: active
        anchors.right: parent.right
        anchors.rightMargin: Math.max(bar.trailingInset + Theme.space.md, bar.trailingReserve)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.titleTimer.gap
        Accessible.role: Accessible.StaticText
        Accessible.name: Backend.Actions.sleepMinutes < 0 ? qsTr("Temporizador: al terminar la canción")
                                                          : qsTr("Temporizador: quedan %1 min").arg(remainingMin)

        function recalc() {
            const ends = Backend.Actions.sleepEndsAtMs
            if (ends <= 0) return
            const left = ends - Date.now()
            remainingMin = Math.max(1, Math.ceil(left / 60000))
            // Next change of the rounded value: when `left` drops to (remainingMin - 1) minutes.
            tick.interval = Math.max(1000, left - (Math.ceil(left / 60000) - 1) * 60000 + 50)
        }
        Connections {
            target: Backend.Actions
            function onSleepEndsAtMsChanged() { timer.recalc() }
        }
        Connections {
            target: Theme
            function onWindowVisibleChanged() { timer.recalc() }
            function onPlayingChanged() { timer.recalc() }
        }
        Component.onCompleted: recalc()

        Timer {
            id: tick
            repeat: true
            running: Backend.Actions.sleepEndsAtMs > 0 && Theme.windowVisible && Theme.playing
            onTriggered: timer.recalc()
        }
        IconImage {
            anchors.verticalCenter: parent.verticalCenter
            source: "../../icons/schedule.svg"
            sourceSize: Qt.size(Theme.titleTimer.icon, Theme.titleTimer.icon)
            color: bar.inkSecondary
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: timer.label
            color: bar.inkSecondary
            font.family: Theme.family
            font.pixelSize: Theme.type.caption
            font.features: Theme.tabularFeatures
        }
    }
}
