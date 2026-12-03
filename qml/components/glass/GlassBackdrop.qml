import QtQuick
import QtQuick.Shapes
import Velo.Backend as Backend
import "../../theme"

// Shared window backdrop for the Library world (G2).
//  - Glass off / Modo rendimiento: paints the flat sidebar + page ground (zero offscreen FBOs).
//  - Glass on: paints the diffused cover art (one 96 px texture) — or a preset-tinted wash when
//    nothing plays — soft under reading columns (`pageWashOpacity`) and richer behind floating
//    chrome (`chromeWashOpacity`), then exposes ONE low-resolution `sharedSource` texture shared
//    by GlassSurface instances. Frozen (`live: false`) without music or in the background.
Item {
    id: root
    objectName: "libraryGlassBackdrop"

    property real sidebarWidth: 0
    property real playerY: height
    property real playerHeight: 0
    property bool mica: false

    readonly property bool coverWashActive: Theme.glass.enabled && !Theme.glass.effectiveHighContrast
        && Backend.Player.hasSession && Backend.Settings.coverBlur
        && String(Backend.Player.blurUrl) !== ""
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

        // G5a-2: ambient pools of colour (Glass only): something for the glass to bend. Hues from
        // the playing cover, or the preset accent; luminance bounded (Theme.g5.ambient) so text
        // keeps >= 4.5:1. Static shapes: recoloured only when the cover or the theme changes.
        // G5a-3: each pool is an ellipse inscribed in one footprint (sidebar, player bar, page),
        // fading to nothing at its edges: never past the floating chrome into the window margins.
        Pool {
            visible: root.sidebarWidth > 0
            x: Theme.glass.chromeInset
            y: Theme.size.titleBar + Theme.space.sm
            width: Math.max(0, root.sidebarWidth - 2 * Theme.glass.chromeInset)
            height: Math.max(0, root.playerY - y - Theme.space.sm)
            hue: 0
        }
        Pool {
            x: root.sidebarWidth
            y: Theme.size.titleBar
            width: Math.max(0, parent.width - x - Theme.glass.chromeInset)
            height: Math.max(0, root.playerY - y)
            hue: 0.11
        }
        Pool {
            visible: root.playerHeight > 0
            x: Theme.glass.chromeInset
            y: root.playerY + Theme.space.xxs
            width: Math.max(0, parent.width - 2 * Theme.glass.chromeInset)
            height: Math.max(0, root.playerHeight - Theme.space.xxs - Theme.glass.chromeInset)
            hue: -0.14
        }

        // Seamless full-window cover wash at `pageWashOpacity` (text stays >= 4.5:1 everywhere,
        // with zero hard seams around floating chrome).
        Image {
            id: coverWash
            objectName: "glassCoverWashImage"
            anchors.fill: parent
            visible: root.coverWashActive
            source: visible ? Backend.Player.blurUrl : ""
            sourceSize: Qt.size(Theme.cover.blurSourceSize, Theme.cover.blurSourceSize)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            opacity: Theme.glass.pageWashOpacity
            onStatusChanged: if (status === Image.Ready) Qt.callLater(root.requestRefresh)
        }
        // Richer cover bloom strictly inside the floating sidebar and player-bar footprints so
        // GlassSurface refracts vivid cover colour without tinting the outer window margins.
        // G3: inset by bloomPad so the bloom's square corners stay inside the chrome's radius.
        Item {
            visible: root.coverWashActive && root.sidebarWidth > 0
            x: Theme.glass.chromeInset + Theme.g3.bloomPad
            y: Theme.size.titleBar + Theme.space.sm + Theme.g3.bloomPad
            width: Math.max(0, root.sidebarWidth - 2 * (Theme.glass.chromeInset + Theme.g3.bloomPad))
            height: Math.max(0, root.playerY - y - Theme.space.sm - Theme.g3.bloomPad)
            clip: true
            Image {
                x: -parent.x
                y: -parent.y
                width: scene.width
                height: scene.height
                source: root.coverWashActive ? Backend.Player.blurUrl : ""
                sourceSize: Qt.size(Theme.cover.blurSourceSize, Theme.cover.blurSourceSize)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                opacity: Theme.glass.chromeWashOpacity
            }
        }
        Item {
            visible: root.coverWashActive && root.playerHeight > 0
            x: Theme.glass.chromeInset + Theme.g3.bloomPad
            y: root.playerY + Theme.space.xxs + Theme.g3.bloomPad
            width: Math.max(0, parent.width - 2 * (Theme.glass.chromeInset + Theme.g3.bloomPad))
            height: Math.max(0, root.playerHeight - Theme.space.xxs - Theme.glass.chromeInset - 2 * Theme.g3.bloomPad)
            clip: true
            Image {
                x: -parent.x
                y: -parent.y
                width: scene.width
                height: scene.height
                source: root.coverWashActive ? Backend.Player.blurUrl : ""
                sourceSize: Qt.size(Theme.cover.blurSourceSize, Theme.cover.blurSourceSize)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                opacity: Theme.glass.chromeWashOpacity
            }
        }

        // Ambient preset wash strictly inside chrome footprints when no blurred cover is active.
        Rectangle {
            visible: Theme.glass.enabled && !Theme.glass.effectiveHighContrast && !root.coverWashActive
            x: Theme.glass.chromeInset + 2
            y: Theme.size.titleBar + Theme.space.sm + 2
            width: Math.max(0, root.sidebarWidth - 2 * (Theme.glass.chromeInset + 2))
            height: Math.max(0, root.playerY - y - Theme.space.sm - 2)
            radius: Theme.glass.radiusLg
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Theme.accentSoft }
                GradientStop { position: 1.0; color: Theme.library.clearPaint }
            }
        }
        Rectangle {
            visible: Theme.glass.enabled && !Theme.glass.effectiveHighContrast && !root.coverWashActive
            x: Theme.glass.chromeInset + 2
            y: root.playerY + Theme.space.xxs + 2
            width: Math.max(0, parent.width - 2 * (Theme.glass.chromeInset + 2))
            height: Math.max(0, root.playerHeight - Theme.space.xxs - Theme.glass.chromeInset - 4)
            radius: Theme.glass.radiusLg
            color: Theme.accentSoft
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
            live: false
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
    onCoverWashActiveChanged: Qt.callLater(requestRefresh)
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

    component Pool: Item {
        id: pool
        objectName: "glassAmbientPool"
        property real hue: 0
        readonly property bool on: Theme.glass.enabled && !Theme.glass.effectiveHighContrast
        readonly property color source: root.coverWashActive ? Theme.cover.base : Theme.accent
        readonly property color tone: Theme.g5.ambient(source.hslHue + hue, source.hslSaturation)
        // A circle of the footprint's height, stretched to its width: an inscribed ellipse.
        Shape {
            visible: pool.on && pool.visible && pool.width > 0 && pool.height > 0
            width: pool.height
            height: pool.height
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { xScale: pool.width / Math.max(1, pool.height) }
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: pool.height / 2; centerY: pool.height / 2; centerRadius: pool.height / 2
                    focalX: pool.height / 2; focalY: pool.height / 2
                    GradientStop { position: 0; color: pool.tone }
                    GradientStop { position: 0.55; color: Qt.rgba(pool.tone.r, pool.tone.g, pool.tone.b, 0.7) }
                    GradientStop { position: 1; color: Qt.rgba(pool.tone.r, pool.tone.g, pool.tone.b, 0) }
                }
                PathRectangle { width: pool.height; height: pool.height }
            }
        }
    }
}
