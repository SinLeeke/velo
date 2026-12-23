import QtQuick
import Velo.Backend as Backend
import "../../theme"

// Shared window backdrop for the Library world (G2).
//  - Glass off / Modo rendimiento: paints the flat sidebar + page ground (zero offscreen FBOs).
//  - Glass on (G5a-4): one lava lamp behind the whole window (shaders/lava.frag): big blurred
//    blobs in up to four tones of the playing cover (the accent without music), drifting and
//    melting slowly, the colours crossfading on a song change. One continuous picture, nothing
//    tied to the chrome's footprints, so a resize can never leave a stale patch. Rendered at 1/8
//    of the window and scaled up (the low resolution is the blur); its time is a
//    FrameAnimation; still while paused, without motion, or in the background.
//  - Exposes ONE low-resolution `sharedSource` texture for the clear lenses (live while the lava
//    moves). GlassSurfaces over it skip their own blur: the lava is already as soft as a blur.
Item {
    id: root
    objectName: "libraryGlassBackdrop"

    property real sidebarWidth: 0
    property real playerY: height
    property real playerHeight: 0
    property bool mica: false
    property rect pageRect: Qt.rect(0, 0, 0, 0)   // where page text lies (Library): the light holds back there
    // The library's room: one lamp behind what the page puts on stage, instead of the wide lava.
    property bool staged: false
    property rect lampRect: Qt.rect(width * 0.25, height * 0.2, width * 0.5, height * 0.4)
    property real lampLevel: 1
    property real lampShift: 0
    property real beams: 0
    property real aside: 0
    property real horizon: -1
    property color lampA: Theme.light.a           // the lamp's two colours: the song's, or what the page is showing
    property color lampB: Theme.light.b
    property bool lavaEnabled: true          // NowPlaying's room under its cover: no second lava

    readonly property bool lavaOn: lavaEnabled && Theme.glass.enabled && !Theme.glass.effectiveHighContrast
    // Without Glass the same light shows behind the page, still: painted once, nothing runs.
    readonly property bool lightOn: lavaEnabled && Theme.relief.drawn
    readonly property bool lavaMoving: lavaOn && light.item !== null && light.item.moving
    readonly property Item sceneItem: scene
    readonly property Item sharedSource: sharedLoader.item
    readonly property int revision: _rev
    property int _rev: 0

    function requestRefresh() {
        if (!Theme.glass.canBlur || !sharedLoader.item)
            return
        if (!Theme.windowVisible || (!Theme.windowFocused && _capturedOnce))
            return
        sharedLoader.item.scheduleUpdate()
        _capturedOnce = true
        _rev += 1
    }
    property bool _capturedOnce: false

    Item {
        id: scene
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: Theme.bg
        }

        Loader {
            id: light
            anchors.fill: parent
            sourceComponent: root.staged ? roomLight : lavaLight
        }
        Component {
            id: lavaLight
            LavaLamp {
                visible: root.lightOn && width > 0 && height > 0 && root.visible
                allowMotion: root.lavaOn
                openLum: root.lavaOn ? Theme.light.open : Theme.light.page
                pageRect: root.pageRect
                onC1Changed: if (!moving) Qt.callLater(root.requestRefresh)
            }
        }
        Component {
            id: roomLight
            StageLight {
                visible: root.lightOn && width > 0 && height > 0 && root.visible
                allowMotion: root.lavaOn
                openLum: root.lavaOn ? Theme.stage.lampOpen : (Theme.stage.lampOpen + Theme.light.page) / 2
                focusRect: root.lampRect
                level: root.lampLevel
                shift: root.lampShift
                beams: root.beams
                aside: root.aside
                horizon: root.horizon
                c0: root.lampA
                c1: root.lampB
                onC1Changed: if (!moving) Qt.callLater(root.requestRefresh)
                onSpotChanged: if (!moving) Qt.callLater(root.requestRefresh)
                onAmountChanged: if (!moving) Qt.callLater(root.requestRefresh)
            }
        }
    }

    Loader {
        id: sharedLoader
        objectName: "glassSharedSourceLoader"
        anchors.fill: parent
        active: Theme.glass.canBlur && root.width > 0 && root.height > 0
        visible: false
        onLoaded: Qt.callLater(root.requestRefresh)
        sourceComponent: ShaderEffectSource {
            objectName: "glassSharedBackdropSource"
            width: root.width
            height: root.height
            sourceItem: scene
            live: root.lavaMoving
            hideSource: false
            visible: false
            textureSize: Qt.size(
                Math.max(1, Math.round(root.width * Theme.glass.captureScale)),
                Math.max(1, Math.round(root.height * Theme.glass.captureScale))
            )
        }
    }

    onWidthChanged: Qt.callLater(requestRefresh)
    onHeightChanged: Qt.callLater(requestRefresh)
    onSidebarWidthChanged: Qt.callLater(requestRefresh)
    onPlayerYChanged: Qt.callLater(requestRefresh)
    onLavaOnChanged: Qt.callLater(requestRefresh)
    Connections {
        target: Theme
        function onDarkChanged() { Qt.callLater(root.requestRefresh) }
        function onPaletteChanged() { Qt.callLater(root.requestRefresh) }
        function onWindowFocusedChanged() { if (Theme.windowFocused) Qt.callLater(root.requestRefresh) }
    }
    Connections {
        target: Backend.Player
        function onBlurUrlChanged() { Qt.callLater(root.requestRefresh) }
        function onPaletteReady() { Qt.callLater(root.requestRefresh) }
    }
    Connections {
        target: Backend.Settings
        function onTintUiChanged() { Qt.callLater(root.requestRefresh) }
        function onCoverBlurChanged() { Qt.callLater(root.requestRefresh) }
    }
}
