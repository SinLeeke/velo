import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Templates as T
import QtQuick.Effects
import Velo.Backend
import "../theme"
import "../components"
import "../components/nowplaying"
import "../components/library"
import "../components/devices"
import "../components/fx"
import "../components/glass"
import "../components/scenes"
import "../nav"
import "../components/motion/morph.js" as Morph

// Now Playing: the cover is the room (brief: .impeccable/surfaces/qml-views-nowplaying-qml.md).
// Left column (~46 %): cover, title, artist, album, progress, transport, volume — centered.
// Right column: time-synced lyrics. Top: close disc (left, under the traffic lights) and the
// tool pill (right). Behind everything, the room: the scene the user chose (Visualizer.scene,
// scenes/SceneStage), where the sound leaves the cover; "calm" keeps the still background. Bottom:
// the optional visualizer band (Visualizer.band).
// S1-NP: the entrance/exit choreography reads `presence` (set by Main's NowPlayingMorph):
// 0 = folded into the library's mini player, 1 = at rest. Each element owns a window of it
// (Theme.motion.npWin*), so the exit plays the same windows backwards and reverses mid-way
// without jumps. Opacity and transforms only; at rest (presence 1) nothing is re-evaluated.
// R2 keyboard: the view takes focus when it opens; Esc goes back to the library (the queue and
// the popups close themselves first). Tab follows the screen: close, tool pill, the cover (T4), the song menu,
// progress, transport, volume, then the lyrics as one stop.
// R2 no song (no session): a short headline with a way back to the library; no lyrics column.
// T4 (user's request): a click on any free spot (not a control, the lyrics, the queue or a menu)
// goes to the next scene. A click on the cover switches its shape. Both only change Visualizer's
// persisted settings.
FocusScope {
    id: root
    objectName: "nowPlayingView"         // NowPlayingMorph drives this view (S1-NP)

    Keys.onEscapePressed: root.closeRequested()
    Component.onCompleted: { refreshNextTrack(); built = true; root.forceActiveFocus() }

    signal closeRequested()
    signal miniPlayerRequested()
    signal queueRequested()
    signal settingsRequested()
    signal lyricsToggled(bool shown)
    signal addToPlaylistRequested(string uri)

    property alias vizBand: band
    readonly property alias stage: stage
    property alias songMenu: songMenu
    readonly property alias coverArt: cover

    // Q1: width taken by the docked queue panel at the right (set by Main.qml).
    property real queueInset: 0
    readonly property real contentWidth: width - queueInset
    // The queue is open exactly while it takes room (R2: the Cola tool shows it as active). When
    // it closes, the keyboard comes back here so Esc keeps working.
    readonly property bool queueOpen: queueInset > 0
    onQueueOpenChanged: if (!queueOpen && visible) root.forceActiveFocus()

    // R2: nothing playing at all: no lyrics, no controls, a way back instead.
    readonly property bool idle: !Player.hasSession
    readonly property bool interactionOn: visible && Window.window !== null && Theme.interactionAllowed
    onInteractionOnChanged: if (!interactionOn && columnSlide.running) columnSlide.complete()
    // T4: following the song needs a position that moves with it. While ANOTHER device plays, the
    // backend publishes its interpolated progress; if that device reports no duration (no usable
    // progress), the lyrics and their button stay out instead of showing a panel that cannot follow.
    readonly property bool lyricsReliable: !Player.remote || Player.durationMs > 0
    readonly property bool lyricsShown: Settings.showLyrics && !idle && lyricsReliable
    // V5: right stage holds Letra / Cola tabs. In "lyrics" tab it follows `lyricsShown`; in
    // "queue" tab it stays open unless the docked external QueuePanel (`queueOpen`) takes the column.
    property string rightTab: "lyrics"
    readonly property string effectiveRightTab: rightTab === "lyrics" && !lyricsReliable ? "queue" : rightTab
    readonly property bool rightColumnShown: !idle && (rightTab === "queue" ? !queueOpen : lyricsShown)
    function selectRightTab(tab) {
        if (tab === "lyrics" && !lyricsReliable)
            return
        rightTab = tab
        if (tab === "lyrics" && !Settings.showLyrics) {
            Settings.showLyrics = true
            lyricsToggled(true)
        }
    }
    property string nextTrackTitle: ""
    property string nextTrackArtist: ""
    function refreshNextTrack() {
        if (!Player.queue || Player.queue.count <= 0) {
            nextTrackTitle = ""
            nextTrackArtist = ""
            return
        }
        const first = Player.queue.get(0)
        nextTrackTitle = first && first.title ? String(first.title) : ""
        nextTrackArtist = first && first.artist ? String(first.artist) : ""
    }
    Connections {
        target: Player.queue
        ignoreUnknownSignals: true
        function onCountChanged() { root.refreshNextTrack() }
        function onDataChanged() { root.refreshNextTrack() }
        function onModelReset() { root.refreshNextTrack() }
        function onRowsInserted() { root.refreshNextTrack() }
        function onRowsRemoved() { root.refreshNextTrack() }
        function onRowsMoved() { root.refreshNextTrack() }
    }
    // The text scrims glide to a new rect after the entrance.
    readonly property bool scrimGlide: interactionOn && !morphing && Theme.motion.slow > 0
    // User 2026-10-10: with the background moving the text panels step aside (the moving art is
    // the point); they come back, fading, when the motion is turned off.
    readonly property bool backdropMoving: Settings.coverBlur && Theme.driftActive
    property real scrimShown: backdropMoving || stage.covering ? 0 : 1
    Behavior on scrimShown { NumberAnimation { duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut } }
    // Opening/closing the docked queue resizes the left column: the cover and controls slide to
    // their new centre (with their panel, which lives in the same column) like the lyrics slide.
    property real lastQueueInset: 0
    function leftWidthFor(inset) {
        const w = width - inset
        return rightColumnShown ? Math.round(w * Theme.nowPlaying.leftColumnRatio) : w
    }
    onQueueInsetChanged: {
        const before = leftWidthFor(lastQueueInset), after = leftWidthFor(queueInset)
        lastQueueInset = queueInset
        if (!built || !interactionOn || Theme.motion.slow <= 0 || before === after)
            return
        columnSlide.stop()
        columnShift.x += (before - after) / 2
        columnSlide.from = columnShift.x
        columnSlide.easing.bezierCurve = Theme.motion.easeInOut
        columnSlide.start()
    }
    readonly property bool circular: Visualizer.style === "circular"
    // Modo rendimiento turns the visualizer off without touching the user's switch, unless
    // Ajustes › Modo rendimiento › «Mantener el visualizador» (G5).
    readonly property bool vizOn: !idle && Visualizer.enabled && (!Theme.performanceMode || Settings.performanceKeepVisualizer)
    // The room (SceneStage) reacts whenever the visualizer is on; the band below is separate.
    readonly property bool bandShown: vizOn && Visualizer.band

    // ------------------------------------------------------------ T4 clicks
    // Forced off (Modo rendimiento without «Mantener el visualizador», or nothing playing): a
    // background click changes nothing, so no hidden setting moves behind the user's back.
    readonly property bool vizForcedOff: idle || (Theme.performanceMode && !Settings.performanceKeepVisualizer)
    // A free click goes to the next scene: Fluido → Cristal → Proyector → Materia → Calma.
    function nextScene() {
        if (vizForcedOff)
            return
        Visualizer.scene = stage.next()
        Visualizer.enabled = true
    }
    // v0.9.2: a click on the cover toggles circle ↔ square.
    function toggleCoverShape() { Visualizer.style = circular ? "normal" : "circular" }
    // Controls a near miss must not count as background (also while disabled, when they let
    // the press through). Their rects grow by Theme.nowPlayingClicks.barMargin.
    function freeAt(x, y) {
        const m = Theme.nowPlayingClicks.barMargin
        // The cover button counts even while it is off (T8): a click on the art never turns into
        // a background click.
        const items = [closeButton, toolPill, seekBar, transport, volumeSlider, nextUpPill, trackInfo.moreButton, idleAction, rightStage, cover.artButton]
        for (const item of items) {
            if (!item.visible)
                continue
            const p = item.mapToItem(root, 0, 0)
            if (x >= p.x - m && x <= p.x + item.width + m && y >= p.y - m && y <= p.y + item.height + m)
                return false
        }
        return true
    }
    // A press that only closes an open menu or the device picker (they let it through) is not
    // a background click nor a cover click: the flag lives for that press's own event and is
    // cleared right after; the handlers read it at their press and keep it until the release
    // (T4b). The overlay guard covers any popup; aboutToHide covers this view's own two.
    property bool popupJustClosed: false
    readonly property bool pressClosesPopup: popupJustClosed || popupGuard.closing
    PopupPressGuard { id: popupGuard; overlay: root.T.Overlay.overlay }
    function notePopupClose() {
        popupJustClosed = true
        Qt.callLater(clearPopupClose)
    }
    function clearPopupClose() { popupJustClosed = false }
    // G4: space the docked queue leaves free at the bottom (Main): like the columns, it ends
    // above the visualizer band's reserve instead of covering the band, as it ends above the
    // player bar in the library.
    readonly property real queueBottomReserve: bandReserve
    // T8: the title strip's sleep timer stays left of the tool pill (Main → TitleBar).
    readonly property real titleStripHeight: Window.window && "titleBarHeight" in Window.window
                                             ? Window.window.titleBarHeight : Theme.px(56)
    readonly property real titleTrailingReserve: width - toolPill.x + Theme.space.md
    readonly property Item themeButton: toolPill.themeButton   // light/dark is born here (Main → ThemeReveal)

    // ------------------------------------------------------------ S1-NP choreography
    property real presence: 1
    // The mini player's cover in this view's coordinates (empty: no flight, the cover just fades).
    property rect morphFrom: Qt.rect(0, 0, 0, 0)
    readonly property bool morphing: presence < 1
    // The big cover has decoded (or there is none): the entrance waits for it so it never flies empty.
    readonly property bool coverReady: cover.hasArt || String(Player.coverUrl) === ""
    // Cancel ListView's pending cached delegates before the Loader destroys this context.
    // A very early reversal can close before the incubation controller finishes them.
    property bool unloading: false
    function prepareUnload() { unloading = true }
    // Eased local progress of one window of `presence` (1 at rest, without any work).
    function enterStep(win, curve) {
        return presence >= 1 ? 1 : Morph.step(presence, win, curve)
    }
    // Left column blocks rise in turn (title, progress, transport, volume).
    function riseIn(i) {
        if (presence >= 1)
            return 1
        const m = Theme.motion, start = m.npControlsStart + i * m.npControlsStep
        return Morph.step(presence, [start, start + m.npControlsSpan], m.npEase)
    }
    readonly property real topIn: enterStep(Theme.motion.npWinTop, Theme.motion.npEase)


    readonly property int bandHeight: Theme.vz2.bandHeightFor(height)
    readonly property real bandReserve: bandShown ? Theme.viz.bandHeight / 2 + bandHeight - Theme.vz2.bandHeight : 0

    // R2 (adapt): the left column always fits between the title strip and the band. The cover
    // takes what the controls leave: its preferred size (a share of the height, coverMin..coverMax)
    // when there is room; below that the gaps tighten (`compact`) and the cover shrinks, down to
    // coverFloor at the 560 px minimum height. Heights of the controls do not depend on the cover
    // (single-line texts), so nothing here loops.
    readonly property real columnRoom: leftArea.height - 2 * Theme.space.lg
    readonly property bool nextUpWanted: !idle && nextTrackTitle !== "" && !Player.djSpeaking
    // V5: trackInfo's meta line follows `compact`, so its height is taken out here; measuring it
    // made compact flip-flop forever (hang with a non-empty queue).
    readonly property real baseControlsHeight: trackInfo.baseHeight
                                               + seekBar.implicitHeight + transport.implicitHeight + volumeSlider.implicitHeight
    readonly property real roomyExtras: trackInfo.metaHeight + (nextUpWanted ? Theme.v5.nextUpHeight + Theme.space.md : 0)
    readonly property bool compact: columnRoom < baseControlsHeight + gaps(false) + Theme.size.coverMin
    // The cover the window asks for: a share of its height that also fits the column's width.
    readonly property real coverWanted: Math.min(
        Math.max(Theme.size.coverMin, Math.min(Theme.nowPlaying.coverMax, height * Theme.nowPlaying.coverHeightRatio)),
        (leftWidthFor(queueInset) - 2 * Theme.space.gutter))
    // Quality line and «Siguiente» pill only while the cover stays close to that size.
    readonly property bool roomy: !compact && columnRoom >= baseControlsHeight + roomyExtras + gaps(false)
                                  + coverWanted * Theme.nowPlaying.extrasCoverShare
    readonly property real controlsHeight: baseControlsHeight + (roomy ? roomyExtras : 0)
    function gaps(tight) {
        return (tight ? Theme.space.md : Theme.space.xxl)
             + (tight ? Theme.space.sm : Theme.space.xl) + 2 * (tight ? Theme.space.sm : Theme.space.lg)
    }
    readonly property real coverSize: {
        const fits = (columnRoom - controlsHeight - gaps(compact))
        // v0.9.2: the floor holds for the whole slot (art + reactive), which now also sits over the band.
        return Math.floor(Math.max(Theme.nowPlaying.coverFloor, Math.min(coverWanted, fits)))
    }

    // The engine analyses the PCM before the volume (V1b); the drawing follows the volume the user
    // hears. R2: the gain goes to the visualizer, which applies it while drawing (no array copy
    // per frame). Bands arrive at the screen's rate, only while the visualizer runs.
    readonly property real vizGain: Math.pow(Math.max(0, Math.min(100, Player.volume)) / 100, Theme.vizStyle.volumeCurve)

    // «Teñir la interfaz». R1: Main.qml should bind it next to Theme.drift (then the library player
    // bar follows it too); this keeps Now Playing right in the meantime.
    Binding {
        target: Theme
        property: "tintUi"
        value: Settings.tintUi
        restoreMode: Binding.RestoreNone
    }
    Binding { target: Theme; property: "drift"; value: Settings.drift; restoreMode: Binding.RestoreNone }

    Loader {
        id: glassRoom
        anchors.fill: parent
        active: Theme.glass.enabled
        opacity: root.enterStep(Theme.motion.npWinBackdrop, Theme.motion.easeInOut)
        sourceComponent: GlassBackdrop { lavaEnabled: false }   // the cover's own room shows here
    }

    // S1-NP: the blurred room blooms in (opacity + scale 1.15 → 1) over the sinking library.
    // G5a-4: with Glass the room is the lava lamp, more intense here (bound by the cover's own
    // secondary ink, not the Library's quiet ambient) and pulled harder by the bass. Its motion
    // follows «mover el fondo» (Settings.drift) like the cover background it replaces.
    LavaLamp {
        id: npLava
        objectName: "npLava"
        anchors.fill: parent
        visible: Theme.glass.enabled && !Theme.glass.effectiveHighContrast && width > 0 && height > 0 && !stage.covering
        lum: Theme.g5.npLavaLum
        react: Theme.g5.lavaReactNp
        ground: Theme.cover.veil
        allowMotion: Theme.drift
        opacity: root.enterStep(Theme.motion.npWinBackdrop, Theme.motion.easeInOut)
    }
    CoverBackground {
        objectName: "npBackground"
        visible: !npLava.visible && !stage.covering
        // Crossfade (easeInOut) with the library photo; the scale settles with the long ease-out.
        anchors.fill: parent
        source: Player.blurUrl
        speed: Settings.hypnoticSpeed
        pulse: visible ? Theme.v6.bass : 0
        intensity: Settings.hypnoticIntensity
        blurOn: Settings.coverBlur
        playing: Player.isPlaying
        retainEmpty: Player.hasSession
        opacity: root.enterStep(Theme.motion.npWinBackdrop, Theme.motion.easeInOut)
                 * (Theme.glass.canBlur ? Theme.v6.npGlassVeil : 1)
        scale: Morph.mix(Theme.motion.npBloom, 1, root.enterStep(Theme.motion.npWinBackdrop, Theme.motion.npEase))
    }

    // The room: what the music does, behind the cover and the text.
    SceneStage {
        id: stage
        objectName: "npStage"
        anchors.fill: parent
        allowed: root.vizOn && !Theme.performanceMode && !Theme.glass.effectiveHighContrast
        presence: root.enterStep(Theme.motion.npWinBackdrop, Theme.motion.easeInOut)
        opacity: presence
        visible: opacity > 0
        cover: root.coverArt
        blurSource: Player.blurUrl
        // Where the art rests (layout only: the flight and the tilt do not move the room).
        coverRect: Qt.rect(leftArea.x + columnShift.x + column.x + root.coverArt.x, leftArea.y + column.y + root.coverArt.y,
                           root.coverArt.width, root.coverArt.height)
        quietA: Qt.vector4d(leftArea.x + columnShift.x + column.x, leftArea.y + column.y + trackInfo.y,
                            column.width, column.height - trackInfo.y)
        quietB: rightStage.visible ? Qt.vector4d(rightStage.x, rightStage.y, rightStage.width, rightStage.height)
                                   : Qt.vector4d(0, 0, 0, 0)
        quietC: Qt.vector4d(toolPill.x, toolPill.y, toolPill.width, toolPill.height)
        quietD: Qt.vector4d(closeButton.x, closeButton.y, closeButton.width, closeButton.height)
    }

    // T4: background clicks. Under everything else, so a press any control (or the lyrics list)
    // takes never reaches it; the title strip (window drag) and the docked queue are left out.
    Item {
        id: backgroundTap
        objectName: "npBackgroundTap"
        y: root.titleStripHeight
        width: root.contentWidth
        height: root.height - y
        Accessible.role: Accessible.Pane
        Accessible.name: qsTr("Fondo de Reproduciendo ahora")
        Accessible.description: root.vizForcedOff ? "" : qsTr("Haz clic en una zona libre para cambiar de escena: Fluido, Cristal, Proyector, Materia o Calma")
        property bool armed: false
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onPressedChanged: if (pressed) backgroundTap.armed = !root.pressClosesPopup
            onTapped: point => {
                const p = backgroundTap.mapToItem(root, point.position.x, point.position.y)
                if (!backgroundTap.armed || stage.grabbed || !root.freeAt(p.x, p.y))
                    return
                root.nextScene()
            }
        }
    }

    // Bottom visualizer band (bars/wave), drawn under the content across the full window.
    Item {
        id: band
        objectName: "vizBandSlot"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.vz2.bottomMargin - Theme.vz2.reflection
        height: Theme.vz2.haloRoom + root.bandHeight + Theme.vz2.reflection
        visible: root.bandShown && opacity > 0
        opacity: root.enterStep(Theme.motion.npWinBand, Theme.motion.npEase)

        Loader {
            anchors.fill: parent
            active: root.bandShown
            sourceComponent: VisualizerBand.Spectrum {
                bands: Theme.v7.bands
                gain: root.vizGain * Theme.v6.bandGain
                maxHeight: root.bandHeight
                shape: Visualizer.shape
                // LavaLamp already exposes its low-resolution layer as a texture provider.
                source: npLava.visible ? npLava : null
                sourceRect: Qt.rect(-band.x, -band.y, npLava.width, npLava.height)
            }
        }
    }

    // ------------------------------------------------------------ top bar
    // Declared before the columns so Tab reaches it first (it is drawn on top through z).
    IconButton {
        id: closeButton
        objectName: "npCloseButton"
        z: 2
        readonly property bool macControls: Settings.windowControls !== "windows"
        readonly property real lightsRight: Theme.frame.lightsX
                                            + 3 * Theme.windowControls.trafficDiameter
                                            + 2 * Theme.windowControls.trafficGap
        x: macControls ? lightsRight + Theme.windowControls.trafficGap / 2 + Math.max(32, Theme.space.xxl)
                       : Theme.space.lg
        y: Math.round((root.titleStripHeight - height) / 2)
        width: Math.max(40, Theme.px(40))
        height: width
        text: qsTr("Volver a la biblioteca")
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        NowPlayingToolTip { button: closeButton }
        // Always a downward chevron (fold back into the library), never an "X" next to window close.
        iconSource: Qt.resolvedUrl("../icons/expand_more.svg")
        iconSize: Theme.icon.md
        ink: Theme.cover.ink
        restFill: Theme.cover.pill
        hoverFill: Theme.cover.pillHover
        opacity: root.topIn
        transform: Translate { y: -(1 - root.topIn) * Theme.motion.npTopDrop }
        onClicked: root.closeRequested()
    }

    ToolPill {
        id: toolPill
        objectName: "npToolPill"
        pressBlocked: root.pressClosesPopup
        z: 2
        anchors.right: parent.right
        // Clear of the Windows-style caption buttons when that style is chosen.
        anchors.rightMargin: Theme.space.lg + (Settings.windowControls === "windows" ? 3 * Theme.caption.buttonWidth : 0)
        y: Math.round((root.titleStripHeight - height) / 2)
        opacity: root.topIn
        transform: Translate { y: -(1 - root.topIn) * Theme.motion.npTopDrop }
        lyricsActive: Settings.showLyrics
        lyricsAvailable: root.lyricsReliable
        queueActive: root.queueOpen
        devicesActive: devicePicker.opened
        jamActive: jamPopup.opened || Jam.active
        onJamClicked: jamPopup.opened ? jamPopup.close() : jamPopup.open()
        fxAvailable: !root.idle && fxCard.supported
        fxActive: fxPopup.opened
        onFxClicked: fxPopup.opened ? fxPopup.close() : fxPopup.open()
        dark: Theme.dark
        onDevicesClicked: devicePicker.opened ? devicePicker.close() : devicePicker.open()
        onLyricsClicked: {
            if (root.rightTab === "queue" && Settings.showLyrics) {
                root.rightTab = "lyrics"
                return
            }
            Settings.showLyrics = !Settings.showLyrics
            if (Settings.showLyrics)
                root.rightTab = "lyrics"
            root.lyricsToggled(Settings.showLyrics)
        }
        onQueueClicked: root.queueRequested()
        // Persisted like the Library button; Main.qml crossfades the window (A1).
        onThemeClicked: Settings.theme = Theme.dark ? "light" : "dark"
        onSettingsClicked: root.settingsRequested()
    }

    // Spotify Connect devices, under the pill's devices button (R2).
    DevicePicker {
        id: devicePicker
        objectName: "npDevicePicker"
        originCorner: T.Popup.TopRight
        onAboutToHide: root.notePopupClose()
        x: Math.min(root.width - width - Theme.space.lg,
                    toolPill.x + toolPill.devicesButton.x + toolPill.devicesButton.width + Theme.space.xs - width)
        y: toolPill.y + toolPill.height + Theme.space.sm
    }

    T.Popup {
        id: jamPopup
        objectName: "npJamPopup"
        width: Math.min(Theme.px(360), root.width - 2 * Theme.space.lg)
        height: contentItem.implicitHeight + topPadding + bottomPadding
        x: Math.max(Theme.space.lg, Math.min(root.width - width - Theme.space.lg,
                    toolPill.x + toolPill.jamButton.x + toolPill.jamButton.width + Theme.space.xs - width))
        y: toolPill.y + toolPill.height + Theme.space.sm
        padding: Theme.space.xl
        focus: true
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
        onAboutToHide: root.notePopupClose()
        background: GlassSurface {
            material: "thick"
            radius: Theme.glass.enabled ? Theme.glass.radiusMd : Theme.radius.lg
            neutralColor: Theme.surface1
            neutralBorderWidth: Theme.stroke.hairline
            neutralBorderColor: Theme.hairline
            neutralShadow: true
            neutralShadowColor: Theme.library.popoverShadow
        }
        contentItem: JamStage { tall: true }
    }

    // ------------------------------------------------------------ left column
    T.Popup {
        id: fxPopup
        objectName: "npFxPopup"
        width: Math.min(Theme.v6.fxPopupWidth, root.width - 2 * Theme.space.lg)
        height: contentItem.implicitHeight + topPadding + bottomPadding
        x: Math.max(Theme.space.lg, Math.min(root.width - width - Theme.space.lg,
                    toolPill.x + toolPill.fxButton.x + toolPill.fxButton.width - width))
        y: toolPill.y + toolPill.height + Theme.space.sm
        padding: Theme.v6.fxPad
        focus: true
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
        onAboutToHide: root.notePopupClose()
        background: GlassSurface {
            material: "thick"
            backdrop: glassRoom.item
            neutralColor: Theme.surface2
            neutralBorderWidth: Theme.stroke.hairline
            neutralShadow: true
        }
        contentItem: FxCard { id: fxCard }
    }

    // Lyrics toggle: the column is re-centred at once (layout) and a Translate that starts at the
    // old centre glides it to the new one (transform only). Retargets from where it is.
    // The binding settles once while the view is being built: only a real toggle slides.
    property bool built: false
    onRightColumnShownChanged: {
        if (!built || !interactionOn || Theme.motion.slow <= 0)
            return
        const full = contentWidth, narrow = Math.round(contentWidth * Theme.nowPlaying.leftColumnRatio)
        columnSlide.stop()
        columnShift.x += rightColumnShown ? (full - narrow) / 2 : (narrow - full) / 2
        columnSlide.from = columnShift.x
        // Making room for the right column it leaves quickly (easeOut), so the incoming lines never sit
        // on the cover; going back to the centre is a plain A→B move (easeInOut).
        columnSlide.easing.bezierCurve = rightColumnShown ? Theme.motion.easeOut : Theme.motion.easeInOut
        columnSlide.start()
    }
    Item {
        id: leftArea
        x: 0
        y: root.titleStripHeight
        width: root.rightColumnShown ? Math.round(root.contentWidth * Theme.nowPlaying.leftColumnRatio) : root.contentWidth
        height: root.height - y - root.bandReserve
        transform: Translate { id: columnShift }
        NumberAnimation {
            id: columnSlide
            target: columnShift
            property: "x"
            to: 0
            duration: Theme.motion.slow
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeInOut   // set per direction in onRightColumnShownChanged
        }

        // v0.9.2: local scrim behind the title and controls (the veil alone is light so the art
        // shows). RectangularShadow is used as a soft-edged panel: one static SDF quad, no
        // texture, nothing per frame; same colour as the veil, alpha from Rust (contrast).
        RectangularShadow {
            objectName: "npControlsScrim"
            readonly property real pad: Theme.nowPlaying.scrimBlur / 2 + Theme.space.md
            readonly property real bottomEdge: nextUpPill.visible
                ? nextUpPill.y + nextUpPill.height
                : volumeSlider.y + volumeSlider.height
            visible: !root.idle && Theme.cover.scrimOpacity > 0 && root.scrimShown > 0
            x: column.x - pad
            y: column.y + trackInfo.y - pad
            width: column.width + 2 * pad
            height: bottomEdge - trackInfo.y + 2 * pad
            radius: Theme.radius.xl
            blur: Theme.nowPlaying.scrimBlur
            color: Theme.cover.veil
            opacity: Theme.cover.scrimOpacity * root.riseIn(0) * root.scrimShown
            // Opening/closing the queue or the lyrics resizes what it sits behind: the panel glides
            // to its new rect (like the column slide) instead of jumping. A leaf quad with no
            // children, so animating its rect relayouts nothing else.
            Behavior on width { enabled: root.scrimGlide; NumberAnimation { duration: Theme.motion.slow; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut } }
            Behavior on height { enabled: root.scrimGlide; NumberAnimation { duration: Theme.motion.slow; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut } }
        }

        Column {
            id: column
            anchors.centerIn: parent
            width: Math.min(leftArea.width - 2 * Theme.space.gutter, root.coverSize + 2 * Theme.space.xxxl)
            spacing: 0

            CoverArt {
                id: cover
                objectName: "npCover"
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.coverSize
                height: width
                source: Player.coverUrl
                retainEmpty: Player.hasSession
                circular: root.circular
                tiltEnabled: !root.morphing
                reactive: !root.morphing && !root.idle
                room: stage
                roomRect: stage.coverRect
                // v0.9.2: a click on the art toggles circle ↔ square.
                artName: root.circular ? qsTr("Carátula: cambiar a cuadrada")
                                       : qsTr("Carátula: cambiar a circular")
                pressBlocked: root.pressClosesPopup
                artEnabled: !root.idle
                onArtClicked: root.toggleCoverShape()
                TapHandler { acceptedButtons: Qt.RightButton; gesturePolicy: TapHandler.WithinBounds; onTapped: songMenu.popup() }

                // S1-NP: shared element. The cover leaves the mini player's tile (same rect, same
                // image) and travels until npCoverLand of its window: position, size and turn all
                // arrive together (x eases out faster than y, so the path arcs; it swings by
                // npCoverSpin mid-flight). Only then does it land: a short pop to npCoverPop and
                // back. Reversed on the way out (the pop becomes a little lift-off).
                readonly property real flight: root.presence >= 1 ? 1 : Morph.seg(root.presence, Theme.motion.npWinCover)
                readonly property real travel: Morph.seg(flight, [0, Theme.motion.npCoverLand])
                readonly property real landing: Morph.seg(flight, [Theme.motion.npCoverLand, 1])
                readonly property bool fromTile: root.morphFrom.width > 0 && artSize > 0
                readonly property point flightDelta: {
                    if (travel >= 1 || !fromTile)
                        return Qt.point(0, 0)
                    const c = column.mapToItem(root, x + width / 2, y + height / 2)
                    return Qt.point(root.morphFrom.x + root.morphFrom.width / 2 - c.x,
                                    root.morphFrom.y + root.morphFrom.height / 2 - c.y)
                }
                readonly property real flightScale: (fromTile
                    ? Morph.mix(root.morphFrom.width / artSize, 1, Morph.ease(Theme.motion.easeInOut, travel)) : 1)
                    * (1 + Morph.pop(landing) * (Theme.motion.npCoverPop - 1))
                opacity: fromTile && hasArt ? 1 : Morph.ease(Theme.motion.npEase, travel)
                transform: [
                    Scale {
                        origin.x: cover.width / 2
                        origin.y: cover.height / 2
                        xScale: cover.flightScale
                        yScale: cover.flightScale
                    },
                    Rotation {
                        origin.x: cover.width / 2
                        origin.y: cover.height / 2
                        angle: Math.sin(Math.PI * Morph.ease(Theme.motion.easeInOut, cover.travel)) * Theme.motion.npCoverSpin
                    },
                    Translate {
                        x: (1 - Morph.ease(Theme.motion.npEase, cover.travel)) * cover.flightDelta.x
                        y: (1 - Morph.ease(Theme.motion.easeInOut, cover.travel)) * cover.flightDelta.y
                    }
                ]
            }

            Item { width: 1; height: root.compact ? Theme.space.md : Theme.space.xxl }

            // R2: nothing is playing: say so and offer the way back (the controls below hide).
            Column {
                id: idleBlock
                objectName: "npIdle"
                visible: root.idle
                width: parent.width
                spacing: Theme.space.sm
                opacity: root.riseIn(0)
                transform: Translate { y: (1 - root.riseIn(0)) * Theme.motion.npControlsRise }
                Text {
                    width: parent.width
                    text: qsTr("No suena nada")
                    color: Theme.cover.ink
                    font.family: Theme.family
                    font.pixelSize: Theme.type.heading
                    font.weight: Theme.type.heavy
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    Accessible.role: Accessible.Heading
                }
                Text {
                    width: parent.width
                    text: qsTr("Elige una canción, un álbum o una playlist en tu biblioteca.")
                    color: Theme.coverInkSecondary
                    font.family: Theme.family
                    font.pixelSize: Theme.type.body
                    lineHeight: Theme.type.bodyLineHeight
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Item { width: 1; height: Theme.space.sm }
                T.AbstractButton {
                    id: idleAction
                    objectName: "npIdleAction"
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: idleLabel.implicitWidth + 2 * Theme.space.xl
                    implicitHeight: Theme.size.iconButton + Theme.space.sm
                    focusPolicy: Qt.StrongFocus
                    hoverEnabled: true
                    text: qsTr("Ir a la biblioteca")
                    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    scale: down ? Theme.feel.pressScale : 1
                    Behavior on scale {
                        enabled: root.interactionOn
                        ScaleAnimator { duration: idleAction.down ? Theme.motion.instant : Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                    onClicked: root.closeRequested()
                    background: Rectangle {
                        radius: height / 2
                        color: Theme.cover.control
                        border.width: idleAction.visualFocus ? Theme.stroke.focus : 0
                        border.color: Theme.cover.ink
                    }
                    contentItem: Text {
                        id: idleLabel
                        text: idleAction.text
                        color: Theme.cover.controlInk
                        font.family: Theme.family
                        font.pixelSize: Theme.type.body
                        font.weight: Theme.type.semibold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            TrackInfo {
                id: trackInfo
                visible: !root.idle
                showMeta: root.roomy
                anchors.horizontalCenter: parent.horizontalCenter
                width: leftArea.width - 2 * Theme.space.gutter
                opacity: root.riseIn(0)
                transform: Translate { y: (1 - root.riseIn(0)) * Theme.motion.npControlsRise }
                title: Player.title
                artist: Player.artist
                album: Player.album
                onMoreRequested: songMenu.popup(trackInfo, trackInfo.width / 2, trackInfo.height)
                TapHandler { acceptedButtons: Qt.RightButton; gesturePolicy: TapHandler.WithinBounds; onTapped: songMenu.popup() }
            }

            Item { visible: !root.idle; width: 1; height: root.compact ? Theme.space.sm : Theme.space.xl }

            SeekBar {
                id: seekBar
                objectName: "npSeekBar"
                visible: !root.idle
                width: parent.width
                opacity: root.riseIn(1)
                transform: Translate { y: (1 - root.riseIn(1)) * Theme.motion.npControlsRise }
                // DJ Livi's voice is not a track: the bar stays locked while she speaks.
                enabled: Player.canControl && !Player.djSpeaking
                positionMs: Player.positionMs
                durationMs: Player.durationMs
                playing: Player.isPlaying
                onSeekRequested: ms => Player.seek(ms)
            }

            Item { visible: !root.idle; width: 1; height: root.compact ? Theme.space.sm : Theme.space.lg }

            TransportControls {
                id: transport
                objectName: "npTransport"
                visible: !root.idle
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: root.riseIn(2)
                transform: Translate { y: (1 - root.riseIn(2)) * Theme.motion.npControlsRise }
                playing: Player.isPlaying
                shuffle: Player.shuffle
                repeatMode: Player.repeatMode
                canControl: Player.canControl
                onPlayPauseClicked: Player.playPause()
                onPreviousClicked: Player.previous()
                onNextClicked: Player.next()
                onShuffleClicked: Player.toggleShuffle()
                onRepeatClicked: Player.cycleRepeat()
            }

            Item { visible: !root.idle; width: 1; height: root.compact ? Theme.space.sm : Theme.space.lg }

            VolumeSlider {
                id: volumeSlider
                objectName: "npVolume"
                visible: !root.idle
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: root.riseIn(3)
                transform: Translate { y: (1 - root.riseIn(3)) * Theme.motion.npControlsRise }
                // T4: same width as the progress bar, its track under the progress track and
                // the speaker in the elapsed-time column: the whole block is centered.
                width: parent.width
                trackInset: seekBar.trackInset
                volume: Player.volume
                canControl: Player.canControl
                onVolumeRequested: v => Player.setVolume(v)
            }

            Item { visible: nextUpPill.visible; width: 1; height: Theme.space.md }

            T.AbstractButton {
                id: nextUpPill
                objectName: "npNextUp"
                visible: root.roomy && root.nextUpWanted
                anchors.horizontalCenter: parent.horizontalCenter
                leftPadding: Theme.space.lg
                rightPadding: Theme.space.lg
                width: Math.min(parent.width, nextUpLabel.implicitWidth + Theme.icon.sm + Theme.space.xs
                                + leftPadding + rightPadding)
                height: Theme.v5.nextUpHeight
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                opacity: root.riseIn(3)
                transform: Translate { y: (1 - root.riseIn(3)) * Theme.motion.npControlsRise }
                text: qsTr("A continuación: %1, %2").arg(root.nextTrackTitle).arg(root.nextTrackArtist)
                Accessible.role: Accessible.Button
                Accessible.name: text
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                scale: down ? Theme.feel.pressScaleWide : 1
                Behavior on scale {
                    enabled: root.interactionOn && Theme.motion.scale > 0
                    ScaleAnimator { duration: Math.max(1, nextUpPill.down ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                onClicked: root.selectRightTab("queue")
                background: Rectangle {
                    radius: height / 2
                    color: nextUpPill.hovered ? Theme.cover.pillHover : Theme.cover.pill
                    border.width: nextUpPill.visualFocus ? Theme.stroke.focus : 0
                    border.color: Theme.cover.ink
                }
                contentItem: Row {
                    spacing: Theme.space.xs
                    IconImage {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Qt.resolvedUrl("../icons/queue_music.svg")
                        sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                        color: Theme.coverInkSecondary
                    }
                    Text {
                        id: nextUpLabel
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, nextUpPill.availableWidth - Theme.icon.sm - Theme.space.xs)
                        text: root.nextTrackArtist !== ""
                              ? qsTr("Siguiente · %1 — %2").arg(root.nextTrackTitle).arg(root.nextTrackArtist)
                              : qsTr("Siguiente · %1").arg(root.nextTrackTitle)
                        color: Theme.cover.ink
                        font.family: Theme.family
                        font.pixelSize: Theme.type.caption
                        font.weight: Theme.type.semibold
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ right stage (Letra / Cola)
    // Shown: fades in while sliding lyricsShift px from the right (base, easeOut). Hidden: the
    // reverse, shorter (fast, easeIn). Stays visible only until the fade-out ends.
    Rectangle {
        objectName: "npLyricsScrim"
        anchors.fill: parent
        visible: rightStage.visible && Theme.cover.scrimOpacity > 0 && root.scrimShown > 0
        color: Theme.cover.veil
        opacity: Theme.cover.scrimOpacity * rightStage.opacity * root.scrimShown
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(Theme.cover.veil, 0) }
            GradientStop { position: rightStage.x / Math.max(1, root.width); color: Theme.cover.veil }
        }
        Accessible.ignored: true
    }
    Item {
        id: rightStage
        objectName: "npRightStage"
        opacity: root.rightColumnShown ? 1 : 0
        visible: opacity > 0
        enabled: root.rightColumnShown
        x: Math.round(root.contentWidth * Theme.nowPlaying.lyricsStartRatio)
        y: Theme.size.titleBar + (root.compact ? Theme.space.xl : Theme.space.xxxl)
        width: root.contentWidth - x - Theme.space.xxxl
        height: root.height - y - Theme.space.xxxl - root.bandReserve
        Behavior on opacity {
            id: lyricsFade
            enabled: root.interactionOn
            NumberAnimation {
                duration: lyricsFade.targetValue > 0 ? Theme.motion.base : Theme.motion.fast
                easing.type: Easing.Bezier
                easing.bezierCurve: lyricsFade.targetValue > 0 ? Theme.motion.easeOut : Theme.motion.easeIn
            }
        }
        transform: Translate {
            x: root.rightColumnShown ? 0 : Theme.feel.lyricsShift
            Behavior on x {
                id: lyricsSlide
                enabled: root.interactionOn
                NumberAnimation {
                    duration: lyricsSlide.targetValue === 0 ? Theme.motion.base : Theme.motion.fast
                    easing.type: Easing.Bezier
                    easing.bezierCurve: lyricsSlide.targetValue === 0 ? Theme.motion.easeOut : Theme.motion.easeIn
                }
            }
        }

        StageTabs {
            id: stageTabs
            x: Theme.space.lg
            width: Math.min(parent.width - 2 * Theme.space.sm, Theme.v5.tabBarWidth)
            currentTab: root.effectiveRightTab
            lyricsAvailable: root.lyricsReliable
            queueCount: Player.queue ? Player.queue.count : 0
            opacity: root.enterStep(Theme.motion.npWinLyrics, Theme.motion.npEase)
            onTabSelected: tab => root.selectRightTab(tab)
        }

        Item {
            id: stageViewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Theme.space.md
            anchors.rightMargin: anchors.leftMargin
            anchors.top: stageTabs.bottom
            anchors.topMargin: Theme.space.md
            anchors.bottom: parent.bottom

            LyricsView {
                id: lyricsView
                objectName: "npLyricsView"
                readonly property bool tabShown: root.effectiveRightTab === "lyrics"
                anchors.fill: parent
                opacity: tabShown ? 1 : 0
                visible: opacity > 0
                enabled: tabShown && root.rightColumnShown
                Behavior on opacity {
                    enabled: root.interactionOn && Theme.motion.scale > 0
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                transform: Translate {
                    x: lyricsView.tabShown ? 0 : -Theme.v5.tabSwapShift
                    Behavior on x {
                        enabled: root.interactionOn && Theme.motion.scale > 0
                        NumberAnimation { duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                }
                model: root.unloading ? null : Lyrics.model
                intro: root.presence >= 1 ? 1 : Morph.seg(root.presence, Theme.motion.npWinLyrics)
                activeIndex: Lyrics.activeIndex
                status: Lyrics.status
                playing: Player.isPlaying
                trackKey: Player.trackUri
                plainText: Lyrics.plainText
                onSeekRequested: ms => Player.seek(ms)
            }

            StageQueueView {
                id: stageQueue
                readonly property bool tabShown: root.effectiveRightTab === "queue"
                anchors.fill: parent
                opacity: tabShown ? 1 : 0
                visible: opacity > 0
                enabled: tabShown && root.rightColumnShown
                unloading: root.unloading
                Behavior on opacity {
                    enabled: root.interactionOn && Theme.motion.scale > 0
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                transform: Translate {
                    x: stageQueue.tabShown ? 0 : Theme.v5.tabSwapShift
                    Behavior on x {
                        enabled: root.interactionOn && Theme.motion.scale > 0
                        NumberAnimation { duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                }
            }
        }
    }
    // SF2: where the lyrics come from (Spotify's own, or the LRCLIB fallback).
    Text {
        visible: rightStage.visible && lyricsView.visible && Lyrics.source !== "" && (Lyrics.status === "synced" || Lyrics.status === "plain")
        opacity: rightStage.opacity * lyricsView.opacity * root.enterStep(Theme.motion.npWinLyrics, Theme.motion.npEase)
        x: Math.round(root.contentWidth * Theme.nowPlaying.lyricsStartRatio) + Theme.space.lg
        y: root.height - Theme.space.xxxl - root.bandReserve + Theme.space.sm
        text: Lyrics.source === "spotify" ? qsTr("Letras de Spotify") : qsTr("Letras de LRCLIB")
        font.family: Theme.family
        font.pixelSize: Theme.type.caption
        color: Theme.coverInkLyric
    }

    // E6: "Ver créditos" (Nav.showCredits opens it). In the app the library, alive under this
    // view (S1-NP), owns the one dialog, so Main turns this off; standalone (previews) it is here.
    property bool ownsCredits: true
    Loader {
        active: root.ownsCredits
        sourceComponent: CreditsDialog {}
    }

    // M1: menu of the playing song ("…" next to the artist), like the official app.
    LibraryMenu {
        id: songMenu
        seedUri: Player.trackUri
        onAboutToHide: root.notePopupClose()
        Action {
            text: Player.liked ? qsTr("Quitar de Tus me gusta") : qsTr("Guardar en Tus me gusta")
            enabled: Player.trackUri !== ""
            onTriggered: Player.toggleLiked()
        }
        Action {
            text: qsTr("Añadir a playlist…")
            enabled: Player.trackUri !== ""
            onTriggered: root.addToPlaylistRequested(Player.trackUri)
        }
        // S9/B2: the ids of the song playing now; empty (disabled) while a new song resolves.
        Action { text: qsTr("Ir al artista"); enabled: Player.hasSession && !!Player.artistId; onTriggered: Actions.openCurrent("artist") }
        Action { text: qsTr("Ir al álbum"); enabled: Player.hasSession && !!Player.albumId; onTriggered: Actions.openCurrent("album") }
        // E6: partial credits of the playing song (CreditsDialog below).
        Action { text: qsTr("Ver créditos"); enabled: Player.trackUri.startsWith("spotify:track:"); onTriggered: Nav.showCredits(Player.trackUri) }
        LibraryMenu {
            title: Actions.sleepMinutes === 0 ? qsTr("Temporizador")
                  : Actions.sleepMinutes < 0 ? qsTr("Temporizador: al terminar la canción")
                  : qsTr("Temporizador: %n min", "", Actions.sleepMinutes)
            seedActions: false
            Action { text: qsTr("5 minutos"); onTriggered: Actions.setSleepTimer(5) }
            Action { text: qsTr("15 minutos"); onTriggered: Actions.setSleepTimer(15) }
            Action { text: qsTr("30 minutos"); onTriggered: Actions.setSleepTimer(30) }
            Action { text: qsTr("45 minutos"); onTriggered: Actions.setSleepTimer(45) }
            Action { text: qsTr("1 hora"); onTriggered: Actions.setSleepTimer(60) }
            Action { text: qsTr("Al terminar la canción"); onTriggered: Actions.setSleepTimer(-1) }
            Action { text: qsTr("Desactivar"); enabled: Actions.sleepMinutes !== 0; onTriggered: Actions.setSleepTimer(0) }
        }
    }
}
