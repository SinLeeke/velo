import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../../theme"

// Reusable iOS-style Glass material surface (G2).
//  - Layered materials ("thin" | "regular" | "thick") tinted with the active preset (`Theme.palette`).
//  - Cropped, reduced-resolution backdrop blur (`ShaderEffectSource` + `MultiEffect`) ONLY over this
//    surface's rectangle, sharing `GlassBackdrop.sharedSource` whenever available.
//  - Freezes static without music (`!Theme.playing`) and in the background (`!Theme.windowFocused`).
//  - Zero FBO/shader cost when Glass is off, in Modo rendimiento (`Theme.glass.enabled === false`),
//    or in system High Contrast (`solidFallback === true`).
//  - Does not animate on its own (Reducir movimiento keeps Glass intact).
Item {
    id: root
    objectName: "glassSurface"

    property string material: "regular"                 // "thin" | "regular" | "thick" | "chrome" (G3)
    property Item backdrop: null                        // explicit backdrop or auto-resolved from window
    property bool glassEnabled: Theme.glass.enabled
    property bool liveCapture: false                    // true = live while playing & focused; false = event-driven static
    property real radius: Theme.glass.radiusLg
    property color neutralColor: Theme.surface1
    property real neutralBorderWidth: 0
    property color neutralBorderColor: Theme.hairline
    property bool neutralShadow: false
    property color neutralShadowColor: Theme.elevation.popoverShadow
    property bool shadowEnabled: true
    property bool bordered: true                        // false: no specular rim (a flush band, G5a-4)
    property real sheetStrength: 1                      // of the light on it
    readonly property bool lit: bordered && Theme.relief.drawn && width > 2 && height > 2

    readonly property QtObject tokens: material === "chrome" ? Theme.g3.chrome : Theme.glass.material(material)
    readonly property bool solidFallback: !glassEnabled || !Theme.glass.canBlur
    readonly property Item effectiveBackdrop: _resolvedBackdrop
    // When using GlassBackdrop, sample its `sceneItem` directly into our cropped 0.35x capture
    // (one lightweight scene, zero nested MultiEffects).
    readonly property Item captureTarget: effectiveBackdrop && effectiveBackdrop.sceneItem
        ? effectiveBackdrop.sceneItem
        : (effectiveBackdrop && effectiveBackdrop.sharedSource ? effectiveBackdrop.sharedSource : effectiveBackdrop)
    // G5a-4: over the window's lava lamp there is nothing to blur (the lava is already that soft,
    // and it moves): the surface is its translucent tint over the live lava, no capture at all.
    readonly property bool overLava: !solidFallback && effectiveBackdrop !== null && effectiveBackdrop.lavaOn === true
    readonly property bool blurActive: visible && !solidFallback && !overLava && captureTarget !== null && width > 0 && height > 0
    readonly property bool effectiveLive: blurActive && liveCapture && Theme.glass.liveBlur
    readonly property int effectiveBlurRadius: solidFallback ? 0 : tokens.blurRadius
    // G5a-2: chrome over a quiet backdrop (no cover bloom: bg + bounded ambient) needs far less tint.
    readonly property bool quiet: material === "chrome"
    readonly property color effectiveFill: !glassEnabled ? neutralColor
        : overLava ? (quiet ? Qt.rgba(Theme.glass.baseTint.r, Theme.glass.baseTint.g, Theme.glass.baseTint.b, Theme.g5.quietChrome) : tokens.tint)
        : !blurActive ? tokens.solidTint
        : quiet ? Qt.rgba(Theme.glass.baseTint.r, Theme.glass.baseTint.g, Theme.glass.baseTint.b, Theme.g5.quietChrome)
        : tokens.tint
    readonly property real borderWidth: glassEnabled ? Theme.glass.borderWidth : neutralBorderWidth
    readonly property color borderColor: glassEnabled ? tokens.border : neutralBorderColor
    readonly property color highlightColor: glassEnabled ? tokens.highlight : neutralBorderColor
    readonly property alias blurLoader: blurLoader

    property Item _autoBackdrop: null
    property bool _settled: false
    property bool _capturedOnce: false

    function _isAncestor(candidate, item) {
        let cur = item ? item.parent : null
        while (cur) {
            if (cur === candidate)
                return true
            cur = cur.parent
        }
        return false
    }

    function _findWindowBackdrop() {
        const w = root.Window.window
        if (!w)
            return null
        if (w.glassBackdrop && !_isAncestor(w.glassBackdrop, root))
            return w.glassBackdrop
        const rootItem = w.contentItem
        if (!rootItem)
            return null
        const stack = [rootItem]
        while (stack.length > 0) {
            const it = stack.pop()
            if (!it || !it.visible)
                continue
            if (it.objectName === "libraryGlassBackdrop" && !_isAncestor(it, root))
                return it
            const ch = it.children
            for (let i = 0; ch && i < ch.length; ++i)
                stack.push(ch[i])
        }
        return null
    }

    function resolveBackdrop() {
        if (backdrop) {
            _autoBackdrop = null
            return
        }
        _autoBackdrop = _findWindowBackdrop()
    }

    readonly property Item _resolvedBackdrop: {
        if (backdrop && !_isAncestor(backdrop, root))
            return backdrop
        return _autoBackdrop
    }

    Component.onCompleted: {
        resolveBackdrop()
        Qt.callLater(() => {
            root.resolveBackdrop()
            root._settled = true
            root.scheduleRefresh()
        })
    }
    onBackdropChanged: { resolveBackdrop(); Qt.callLater(scheduleRefresh) }
    onVisibleChanged: if (visible) { resolveBackdrop(); Qt.callLater(scheduleRefresh) }
    onGlassEnabledChanged: if (glassEnabled) { resolveBackdrop(); Qt.callLater(scheduleRefresh) }
    Connections {
        target: root.Window
        function onWindowChanged() { root.resolveBackdrop(); Qt.callLater(root.scheduleRefresh) }
    }

    readonly property real _geometryStamp: (_settled ? 1 : 0) + x + y + width + height
        + (parent ? parent.x + parent.y + parent.width + parent.height : 0)
        + (parent && parent.parent ? parent.parent.x + parent.parent.y + parent.parent.width + parent.parent.height : 0)
        + (effectiveBackdrop ? effectiveBackdrop.x + effectiveBackdrop.y + effectiveBackdrop.width + effectiveBackdrop.height : 0)
    readonly property rect captureRect: {
        void(_geometryStamp)
        if (!effectiveBackdrop || width <= 0 || height <= 0)
            return Qt.rect(0, 0, 0, 0)
        const p = root.mapToItem(effectiveBackdrop, 0, 0)
        return Qt.rect(p.x, p.y, width, height)
    }
    readonly property size captureTextureSize: Qt.size(
        Math.max(1, Math.round(width * Theme.glass.captureScale)),
        Math.max(1, Math.round(height * Theme.glass.captureScale))
    )

    Timer {
        id: deferredRefresh
        interval: 24
        repeat: false
        onTriggered: if (root.blurActive && blurLoader.item && !root.effectiveLive) blurLoader.item.refreshCapture()
    }

    function scheduleRefresh() {
        if (!blurActive || !blurLoader.item || effectiveLive)
            return
        if (!Theme.windowVisible || (!Theme.windowFocused && _capturedOnce))
            return
        blurLoader.item.refreshCapture()
        if (!_capturedOnce)
            deferredRefresh.restart()
        _capturedOnce = true
    }

    onCaptureRectChanged: Qt.callLater(scheduleRefresh)
    Connections {
        target: root.effectiveBackdrop && "revision" in root.effectiveBackdrop ? root.effectiveBackdrop : null
        ignoreUnknownSignals: true
        function onRevisionChanged() { Qt.callLater(root.scheduleRefresh) }
    }
    Connections {
        target: Theme
        function onDarkChanged() { Qt.callLater(root.scheduleRefresh) }
        function onPaletteChanged() { Qt.callLater(root.scheduleRefresh) }
        function onWindowFocusedChanged() { if (Theme.windowFocused) Qt.callLater(root.scheduleRefresh) }
    }

    RectangularShadow {
        id: dropShadow
        objectName: "glassShadow"
        visible: root.glassEnabled ? (root.shadowEnabled && !root.solidFallback) : root.neutralShadow
        anchors.fill: parent
        radius: root.radius
        offset.y: root.glassEnabled ? root.tokens.shadow.offsetY : Theme.elevation.popover.offsetY
        blur: root.glassEnabled ? root.tokens.shadow.blur : Theme.elevation.popover.blur
        spread: root.glassEnabled ? root.tokens.shadow.spread : Theme.elevation.popover.spread
        color: root.glassEnabled ? root.tokens.shadow.color : root.neutralShadowColor
    }

    Loader {
        id: blurLoader
        objectName: "glassBlurLoader"
        anchors.fill: parent
        active: root.blurActive
        visible: active
        onLoaded: Qt.callLater(root.scheduleRefresh)
        sourceComponent: Item {
            anchors.fill: parent
            function refreshCapture() {
                if (roundedMask.sourceItem)
                    roundedMask.scheduleUpdate()
                capturedBackdrop.scheduleUpdate()
            }
            onWidthChanged: Qt.callLater(refreshCapture)
            onHeightChanged: Qt.callLater(refreshCapture)
            Connections {
                target: root
                function onRadiusChanged() { Qt.callLater(refreshCapture) }
            }
            // Solid backing plate inside the rounded geometry prevents MultiEffect's feathered
            // outer blur samples from letting unblurred foreground text bleed through overlays.
            Rectangle {
                anchors.fill: parent
                radius: root.radius
                color: root.tokens.solidTint
            }
            ShaderEffectSource {
                id: capturedBackdrop
                objectName: "glassBackdropCapture"
                sourceItem: root.captureTarget
                sourceRect: root.captureRect
                textureSize: root.captureTextureSize
                live: root.effectiveLive
                hideSource: false
                visible: false
            }
            Rectangle {
                id: roundedMaskRect
                anchors.fill: parent
                radius: root.radius
                color: "#FFFFFF"
                visible: root.radius > 0
            }
            ShaderEffectSource {
                id: roundedMask
                objectName: "glassRoundedMask"
                anchors.fill: parent
                sourceItem: root.radius > 0 ? roundedMaskRect : null
                hideSource: true
                live: false
                visible: false
            }
            MultiEffect {
                id: frostedBlur
                objectName: "glassMultiEffect"
                anchors.fill: parent
                source: capturedBackdrop
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: Math.max(10, Math.round(root.tokens.blurRadius * 0.55))
                saturation: root.material === "chrome" ? Theme.g5.chromeSaturation : Theme.glass.backdropSaturation
                contrast: root.material === "chrome" ? root.tokens.contrast : Theme.glass.backdropContrast
                brightness: root.material === "chrome" ? root.tokens.brightness : Theme.glass.backdropBrightness
                maskEnabled: root.radius > 0
                maskSource: roundedMask
            }
        }
    }

    Rectangle {
        id: tintPlate
        objectName: "glassTintPlate"
        anchors.fill: parent
        radius: root.radius
        color: root.effectiveFill
        border.width: (!root.glassEnabled || root.solidFallback) && !root.lit ? root.borderWidth : 0
        border.color: root.borderColor
    }

    // The light on the sheet, in both finishes (shaders/sheet.frag): lit top edge, the song's colour
    // leaving at the bottom, no outline all the way round.
    ShaderEffect {
        id: sheetLight
        objectName: "glassSheetLight"
        anchors.fill: parent
        visible: root.lit
        property size itemSize: Qt.size(width, height)
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        property real radius: root.radius
        property real glass: root.glassEnabled ? 1 : 0
        property real dark: Theme.dark ? 1 : 0
        property real strength: root.sheetStrength
        fragmentShader: Qt.resolvedUrl("shaders/sheet.frag.qsb")
    }

    // Kept where the light is not drawn but Glass shows (Modo rendimiento and high contrast draw a plain border).
    Shape {
        id: specularBorder
        objectName: "glassSpecularBorder"
        anchors.fill: parent
        visible: root.bordered && !root.lit && root.glassEnabled && !root.solidFallback && root.borderWidth > 0 && root.width > 2 && root.height > 2
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: Theme.library.clearPaint
            fillRule: ShapePath.OddEvenFill
            fillGradient: LinearGradient {
                x1: 0; y1: 0
                x2: 0; y2: root.height
                GradientStop { position: 0.0; color: root.highlightColor }
                GradientStop { position: 0.35; color: root.borderColor }
                GradientStop { position: 1.0; color: root.borderColor }
            }
            PathRectangle {
                x: 0
                y: 0
                width: root.width
                height: root.height
                radius: root.radius
            }
            PathRectangle {
                x: root.borderWidth
                y: root.borderWidth
                width: Math.max(0, root.width - 2 * root.borderWidth)
                height: Math.max(0, root.height - 2 * root.borderWidth)
                radius: Math.max(0, root.radius - root.borderWidth)
            }
        }
    }
}
