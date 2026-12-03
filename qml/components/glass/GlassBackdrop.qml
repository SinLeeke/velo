import QtQuick
import Velo.Backend as Backend
import "../../theme"

// Shared window backdrop for the Library world (G2).
//  - Glass off / Modo rendimiento: paints the flat sidebar + page ground (zero offscreen FBOs).
//  - Glass on (G5a-4): one lava lamp behind the whole window (shaders/lava.frag): big blurred
//    blobs in up to four tones of the playing cover (the accent without music), drifting and
//    melting slowly, the colours crossfading on a song change. One continuous picture, nothing
//    tied to the chrome's footprints, so a resize can never leave a stale patch. Rendered at 1/8
//    of the window and scaled up (the low resolution is the blur); its time runs on the render
//    thread (UniformAnimator); still while paused, without motion, or in the background.
//  - Exposes ONE low-resolution `sharedSource` texture for the clear lenses (live while the lava
//    moves). GlassSurfaces over it skip their own blur: the lava is already as soft as a blur.
Item {
    id: root
    objectName: "libraryGlassBackdrop"

    property real sidebarWidth: 0
    property real playerY: height
    property real playerHeight: 0
    property bool mica: false
    property bool lavaEnabled: true          // NowPlaying's room under its cover: no second lava

    readonly property bool lavaOn: lavaEnabled && Theme.glass.enabled && !Theme.glass.effectiveHighContrast
    readonly property bool lavaMoving: lava.moving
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
            visible: !Theme.glass.enabled
            width: root.sidebarWidth
            height: parent.height
            color: Theme.surface1
            opacity: root.mica ? Theme.library.sidebarMicaOpacity : 1
        }
        Rectangle {
            x: Theme.glass.enabled ? 0 : root.sidebarWidth
            width: parent.width - x
            height: parent.height
            color: Theme.bg
        }

        LavaLamp {
            id: lava
            anchors.fill: parent
            visible: root.lavaOn && width > 0 && height > 0 && root.visible
            onC3Changed: if (!moving) Qt.callLater(root.requestRefresh)
        }

        // «Teñir la interfaz» (Settings.tintUi): flat cover-hue wash over the ground.
        Rectangle {
            anchors.fill: parent
            visible: Backend.Settings.tintUi && Backend.Player.hasSession && !Theme.glass.effectiveHighContrast
            color: Qt.rgba(Theme.cover.base.r, Theme.cover.base.g, Theme.cover.base.b, Theme.tint.alpha)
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
