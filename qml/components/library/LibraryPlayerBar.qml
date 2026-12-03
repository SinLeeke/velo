import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../glass"
import "../nowplaying"
import "../motion"

Rectangle {
    id: bar
    // S1-NP: NowPlayingMorph finds the bar by name and flies the big cover out of `coverTile`.
    objectName: "libraryPlayerBar"
    property Item backdrop: null
    readonly property int edgeInset: Theme.glass.enabled ? Theme.glass.chromeInset : 0
    readonly property int topInset: Theme.glass.enabled ? Theme.space.xxs : 0
    readonly property int bottomInset: Theme.glass.enabled ? Theme.glass.chromeInset : 0
    readonly property alias glassSurface: barGlass
    readonly property Item coverTile: tileSlot
    signal nowPlayingRequested()
    signal queueRequested()
    signal devicesRequested()
    // T5: the «Reproduciendo» side panel button (state kept by the library).
    property bool sidePanelActive: false
    signal sidePanelToggled()
    Keys.onShortcutOverride: event => {
        const w = bar.Window.window
        if (event.key === Qt.Key_Space && w && w.activeFocusItem && w.activeFocusItem.activeFocusOnTab)
            event.accepted = true
    }
    color: Theme.glass.enabled ? Theme.library.clearPaint : Theme.surface1
    implicitHeight: Theme.glass.enabled ? Theme.size.playerBar + topInset + bottomInset : Theme.size.playerBar
    Rectangle { visible: !Theme.glass.enabled; width: parent.width; height: Theme.stroke.hairline; color: Theme.hairline }
    GlassSurface {
        id: barGlass
        objectName: "playerBarGlassSurface"
        visible: Theme.glass.enabled
        anchors.fill: parent
        anchors.leftMargin: bar.edgeInset
        anchors.rightMargin: bar.edgeInset
        anchors.topMargin: bar.topInset
        anchors.bottomMargin: bar.bottomInset
        material: "chrome"
        radius: Theme.glass.radiusLg
        backdrop: bar.backdrop
    }

    // ---- S9/N1: visualizer behind the controls (Settings.playerBarVisualizer: off/bars/wave).
    // R3: chosen from the bar's context menu (right click anywhere on the bar) or in Ajustes.
    // T4 (user's request): a plain click on free space cycles it again (off → bars → wave → off),
    // but only clear of every control by Theme.nowPlayingClicks.barMargin, so a click that just
    // misses a button (the reason R3 had removed it) does nothing. The free-space TapHandler sits
    // under the controls: a press a control takes never reaches it.
    // The band only exists while it can be seen (Loader) and only repaints when
    // Visualizer.bands changes (at the screen's rate, only while Visualizer.running;
    // VisualizerBand glides between slower updates), so with the music paused or the window
    // minimized nothing runs here. Modo rendimiento removes it unless
    // Ajustes › Modo rendimiento › «Mantener el visualizador» is on.
    readonly property string vizMode: Backend.Settings.playerBarVisualizer
    function setVisualizer(mode) { Backend.Settings.playerBarVisualizer = mode }
    function cycleVisualizer() {
        setVisualizer(vizMode === "off" ? "bars" : vizMode === "bars" ? "wave" : "off")
    }
    // Contract S9/N1: Visualizer.setSurfaces(nowPlayingVisible, libraryBarVisible). The bar
    // reports its own visibility; Main binds `nowPlayingVisible` (through Library) to the real Now
    // Playing state, and this bar is the only caller of setSurfaces.
    property bool nowPlayingVisible: !bar.visible
    function reportSurfaces() { Backend.Visualizer.setSurfaces(nowPlayingVisible, bar.visible) }
    onVisibleChanged: Qt.callLater(reportSurfaces)
    onNowPlayingVisibleChanged: Qt.callLater(reportSurfaces)
    // Modo rendimiento keeps the visualizer only with «Mantener el visualizador» (G5).
    readonly property bool vizAllowed: !Theme.performanceMode || Backend.Settings.performanceKeepVisualizer
    readonly property real vizOpacity: Theme.playerViz.opacity
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: point => vizMenu.popup(bar, point.position.x, point.position.y)
    }
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Barra de reproducción")
    Accessible.description: vizAllowed ? qsTr("Haz clic en una zona libre de la barra para cambiar el visualizador: espectro, forma de onda o desactivado") : ""
    // T4: free space = not within barMargin of the song button, the transport buttons, the
    // progress slider or the action buttons (their rows include the gaps between buttons).
    function freeAt(x, y) {
        if (Theme.glass.enabled && (x < barGlass.x || x > barGlass.x + barGlass.width
                || y < barGlass.y || y > barGlass.y + barGlass.height))
            return false
        const m = Theme.nowPlayingClicks.barMargin
        for (const item of [track, likeButton, transportButtons, seek, actions]) {
            const p = item.mapToItem(bar, 0, 0)
            if (x >= p.x - m && x <= p.x + item.width + m && y >= p.y - m && y <= p.y + item.height + m)
                return false
        }
        return true
    }
    // T4b: the click that closes the bar's menu or a panel (output, volume…) is not a free click.
    // T8: like Now Playing's background, nothing changes while Modo rendimiento hides the band
    // (a setting nobody can see would move behind the user's back).
    PopupPressGuard { id: popupGuard; overlay: bar.T.Overlay.overlay }
    TapHandler {
        objectName: "playerBarFreeTap"
        acceptedButtons: Qt.LeftButton
        enabled: bar.vizAllowed
        property bool armed: false
        onPressedChanged: if (pressed) armed = !popupGuard.closing
        onTapped: point => { if (armed && bar.freeAt(point.position.x, point.position.y)) bar.cycleVisualizer() }
    }
    readonly property alias vizMenu: vizMenu
    Menu {
        id: vizMenu
        objectName: "playerBarVizMenu"
        // B1bar: opened only by a right click on the bar now (its choices also live in «Más»), so
        // any press outside the menu, the bar included, closes it.
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        transformOrigin: Popup.Bottom
        enter: null
        exit: null
        property PopupEntrance entrance: PopupEntrance { popup: vizMenu; fromScale: Theme.entrance.menuScale; duration: Theme.motion.instant }
        implicitWidth: Theme.trackList.menuWidth
        padding: Theme.space.xs
        font.family: Theme.family
        font.pixelSize: Theme.type.body
        background: GlassSurface {
            material: "thick"
            radius: Theme.glass.enabled ? Theme.glass.radiusMd : Theme.radius.md
            neutralColor: Theme.surface2
            neutralBorderWidth: Theme.stroke.hairline
            neutralBorderColor: Theme.hairline
            neutralShadow: true
            neutralShadowColor: Theme.library.popoverShadow
        }
        SortMenu.SectionLabel { text: qsTr("Visualizador de la barra") }
        SortMenu.Choice { objectName: "playerBarVizOff"; text: qsTr("Desactivado"); selected: bar.vizMode === "off"; onTriggered: bar.setVisualizer("off") }
        SortMenu.Choice { objectName: "playerBarVizBars"; text: qsTr("Espectro"); selected: bar.vizMode === "bars"; onTriggered: bar.setVisualizer("bars") }
        SortMenu.Choice { objectName: "playerBarVizWave"; text: qsTr("Forma de onda"); selected: bar.vizMode === "wave"; onTriggered: bar.setVisualizer("wave") }
    }
    Loader {
        id: vizLoader
        objectName: "playerBarViz"
        anchors.left: barGlass.left
        anchors.right: barGlass.right
        anchors.bottom: barGlass.bottom
        anchors.leftMargin: Theme.glass.enabled ? Theme.space.md : 0
        anchors.rightMargin: Theme.glass.enabled ? Theme.space.md : 0
        height: barGlass.height - Theme.stroke.hairline
        // G4: the drawing stays inside the bar (VisualizerBand bends its crests under the top
        // edge); the clip is a cheap scissor that also guarantees it for any overshoot.
        clip: true
        active: bar.visible && bar.vizMode !== "off" && bar.vizAllowed
        sourceComponent: VisualizerBand {
            id: band
            readonly property real gap: Theme.space.xs
            shape: bar.vizMode === "wave" ? "wave" : "bars"
            bands: Backend.Visualizer.bands
            color: Backend.Player.hasSession ? Theme.coverVizColor : Theme.accent
            barCount: Math.max(0, Math.floor(width / (barWidth + gap)))
            outline: true
            // S1: appears when cycled (or when its sound starts): fades in to its low resting
            // opacity while it grows from its baseline (Scale, base, easeOut); a pause fades it
            // out (fast) and leaves it still. Only opacity/transform, one-shot animations.
            property bool shown: false
            opacity: shown && Backend.Visualizer.running ? bar.vizOpacity : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, band.opacity > 0 ? Theme.motion.fast : Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
            transform: Scale { id: grow; origin.y: band.height; yScale: 1 }
            NumberAnimation {
                id: growIn
                target: grow; property: "yScale"; from: Theme.motion.npBandFrom; to: 1
                duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut
            }
            function enter() { if (Theme.motion.base > 0) growIn.restart() }
            onShapeChanged: enter()
            Component.onCompleted: { shown = true; enter() }
        }
    }

    // ---- C8: crossfade on song change (see the track button below).
    // Only with motion on and the window on screen; otherwise the change is instant.
    function formatTime(ms) {
        const total = Math.max(0, Math.floor(ms / 1000))
        const h = Math.floor(total / 3600), m = Math.floor(total / 60) % 60, sec = ("0" + total % 60).slice(-2)
        return h > 0 ? qsTr("%1:%2:%3").arg(h).arg(("0" + m).slice(-2)).arg(sec) : qsTr("%1:%2").arg(m).arg(sec)
    }
    function animatable() {
        const w = bar.Window.window
        return Theme.motion.base > 0 && bar.visible && w !== null && w.visible && w.visibility !== Window.Minimized
    }
    property string heldTitle: ""
    property string heldArtist: ""
    property color heldArtistColor: Theme.textSecondary
    property int receivedFlights: 0
    property int reducedFades: 0
    property bool flightArriving: false
    property string burstForUri: ""

    function receiveFlight(coverSource, uri) {
        receivedFlights += 1
        flightArriving = true
        if (coverSource && String(coverSource) !== "" && String(coverFront.source) !== String(coverSource)) {
            coverFade.stop()
            coverFront.source = coverSource
            coverFront.opacity = 1
            coverBack.opacity = 0
            coverPending = false
        }
        if (!animatable())
            return
        receiveSquashAnim.restart()
        landingWaveAnim.restart()
        liveTextShift.x = Theme.v5.receiveTitleSlide
        titleSlideAnim.restart()
    }

    function receiveReducedFade(coverSource, uri) {
        reducedFades += 1
        if (coverSource && String(coverSource) !== "" && String(coverFront.source) !== String(coverSource)) {
            coverFade.stop()
            coverFront.source = coverSource
            coverFront.opacity = 1
            coverBack.opacity = 0
            coverPending = false
        }
        const w = bar.Window.window
        if (Theme.v5.reducedCoverFade > 0 && bar.visible && w !== null && w.visible && w.visibility !== Window.Minimized) {
            reducedTileFade.stop()
            tileSlot.opacity = 0.32
            reducedTileFade.start()
        }
    }

    function triggerLikeBurst() {
        const key = Backend.Player.trackUri !== "" ? Backend.Player.trackUri : "__liked__"
        if (bar.burstForUri === key)
            return
        bar.burstForUri = key
        likeBurst.fire()
    }

    function crossText() {
        if (liveTitle.text === heldTitle && liveArtist.text === heldArtist)
            return
        ghostTitle.text = heldTitle
        ghostArtist.text = heldArtist
        ghostArtist.color = heldArtistColor
        heldTitle = liveTitle.text
        heldArtist = liveArtist.text
        heldArtistColor = liveArtist.color
        textFade.stop()
        if (!animatable() || ghostTitle.text === "") {
            ghostText.opacity = 0
            liveText.opacity = 1
            liveTextShift.x = 0
            flightArriving = false
            return
        }
        ghostText.opacity = 1
        liveText.opacity = 0
        if (flightArriving) {
            flightArriving = false
            liveTextShift.x = Theme.v5.receiveTitleSlide
            titleSlideAnim.restart()
        }
        textFade.start()
    }
    ParallelAnimation {
        id: textFade
        OpacityAnimator { target: ghostText; to: 0; duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
        OpacityAnimator { target: liveText; to: 1; duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
    }
    NumberAnimation {
        id: titleSlideAnim
        target: liveTextShift
        property: "x"
        to: 0
        duration: Math.max(1, Theme.motion.base)
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeOut
    }
    OpacityAnimator {
        id: reducedTileFade
        target: tileSlot
        to: 1
        duration: Math.max(1, Theme.v5.reducedCoverFade)
        easing.type: Easing.Bezier
        easing.bezierCurve: Theme.motion.easeInOut
    }
    SequentialAnimation {
        id: receiveSquashAnim
        ParallelAnimation {
            NumberAnimation { target: tileSquash; property: "xScale"; from: 1; to: Theme.v5.receiveSquashX; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            NumberAnimation { target: tileSquash; property: "yScale"; from: 1; to: Theme.v5.receiveSquashY; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        ParallelAnimation {
            NumberAnimation { target: tileSquash; property: "xScale"; to: Theme.v5.receiveReboundX; duration: Math.max(1, Math.round(Theme.motion.fast * 0.55)); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            NumberAnimation { target: tileSquash; property: "yScale"; to: Theme.v5.receiveReboundY; duration: Math.max(1, Math.round(Theme.motion.fast * 0.55)); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        ParallelAnimation {
            NumberAnimation { target: tileSquash; property: "xScale"; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            NumberAnimation { target: tileSquash; property: "yScale"; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
    ParallelAnimation {
        id: landingWaveAnim
        OpacityAnimator { target: landingWave; from: Theme.v5.receiveWavePeak; to: 0; duration: Math.max(1, Theme.v5.receiveWaveMs); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        ScaleAnimator { target: landingWave; from: 0.92; to: Theme.v5.receiveWaveScale; duration: Math.max(1, Theme.v5.receiveWaveMs); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    }

    property bool coverOnA: true          // which tile shows the current cover
    property bool coverPending: false     // the other tile is loading the next one
    readonly property Item coverFront: coverOnA ? artA : artB
    readonly property Item coverBack: coverOnA ? artB : artA
    function nextCover() {
        coverFade.stop()
        coverFront.opacity = 1
        coverBack.opacity = 0
        coverBack.source = Backend.Player.coverUrl
        coverPending = true
        Qt.callLater(showCover)
    }
    function showCover() {
        if (!coverPending || coverBack.status === Image.Loading)
            return
        coverPending = false
        const incoming = coverBack, outgoing = coverFront
        coverOnA = !coverOnA
        if (!animatable()) {
            incoming.opacity = 1
            outgoing.opacity = 0
            return
        }
        coverIn.target = incoming
        coverOut.target = outgoing
        coverFade.start()
    }
    Connections {
        target: Backend.Player
        function onCoverUrlChanged() { bar.nextCover() }
        function onTrackUriChanged() { bar.burstForUri = Backend.Player.liked ? Backend.Player.trackUri : "" }
        function onLikedChanged() { if (!Backend.Player.liked) bar.burstForUri = "" }
    }
    Connections {
        target: bar.coverBack
        function onStatusChanged() { bar.showCover() }
    }
    ParallelAnimation {
        id: coverFade
        OpacityAnimator { id: coverIn; to: 1; duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
        OpacityAnimator { id: coverOut; to: 0; duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
    }
    Component.onCompleted: {
        reportSurfaces()
        artA.source = Backend.Player.coverUrl
        heldTitle = liveTitle.text
        heldArtist = liveArtist.text
        heldArtistColor = liveArtist.color
        burstForUri = Backend.Player.liked ? Backend.Player.trackUri : ""
    }
    // B1bar: the heart follows the title (as in Spotify); the track button hugs its text, inside a
    // fixed slot, so the transport never moves when the song changes.
    readonly property real trackSlotWidth: Math.min(barGlass.width / 3, Theme.size.coverMax + Theme.space.xxl)
    IconButton {
        id: likeButton
        objectName: "playerBarLike"
        anchors.left: track.right
        anchors.leftMargin: Theme.space.xs
        anchors.verticalCenter: barGlass.verticalCenter
        visible: Backend.Player.hasSession
        text: Backend.Player.liked ? qsTr("Quitar de Tus me gusta") : qsTr("Añadir a Tus me gusta")
        iconSource: Backend.Player.liked ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : Qt.resolvedUrl("../../icons/favorite.svg")
        ink: Backend.Player.liked ? Theme.accent : Theme.text
        enabled: Backend.Player.hasSession
        // C6 + V5: saving pops the heart and fires one small particle burst; removing does neither.
        onClicked: {
            if (!Backend.Player.liked) {
                pop()
                bar.triggerLikeBurst()
            } else {
                bar.burstForUri = ""
                unpop()
            }
            Backend.Player.toggleLiked()
        }
    }
    // A-S3: a like that arrives from elsewhere (menu, search, another surface) pops the heart too.
    Connections {
        target: Backend.Actions
        function onSavedChanged(uri, saved) {
            if (uri !== Backend.Player.trackUri)
                return
            if (saved) {
                likeButton.pop()
                bar.triggerLikeBurst()
            } else {
                bar.burstForUri = ""
            }
        }
    }
    LibraryButton {
        id: track
        objectName: "playerBarTrack"
        anchors.left: barGlass.left
        anchors.leftMargin: Theme.space.lg
        anchors.verticalCenter: barGlass.verticalCenter
        width: Math.min(bar.trackSlotWidth - likeButton.width - Theme.space.xs, Theme.size.trackRow + Theme.space.md
                        + Math.ceil(Math.max(liveTitle.implicitWidth, liveArtist.implicitWidth)))
        height: Theme.size.trackRow
        // E2: with nothing playing and Velo's own audio off, the button offers to turn it on.
        readonly property bool offerAudio: !Backend.Player.hasSession && Backend.Account.signedIn && !Backend.Account.audioReady
        text: offerAudio ? qsTr("Activar la reproducción en Velo") : Backend.Player.hasSession
            ? qsTr("Reproduciendo ahora: %1").arg(Backend.Player.title) : qsTr("Elige algo de tu biblioteca")
        enabled: Backend.Player.hasSession || offerAudio
        leftPadding: 0
        rightPadding: 0
        // C8: song change crossfades (opacity, base, easeInOut), never slides the text.
        // Art: two tiles take turns; the new cover loads in the hidden one and fades in once it
        // is decoded, so the slot never flashes the placeholder. Text: a "ghost" copy of the old
        // lines fades out over the live ones. One shot; a new change retargets.
        contentItem: Row {
            spacing: Theme.space.md
            Item {
                id: tileSlot
                width: Theme.size.trackRow
                height: width
                transform: Scale {
                    id: tileSquash
                    origin.x: tileSlot.width / 2
                    origin.y: tileSlot.height
                    xScale: 1
                    yScale: 1
                }
                // V6: halo in the cover's colour that breathes with the bass (Theme.v6; still
                // while paused, in Modo rendimiento, with Reducir movimiento or in the background).
                BeatGlow {
                    objectName: "playerBarCoverGlow"
                    anchors.fill: parent
                    visible: Backend.Player.hasSession
                    radius: Theme.radius.md
                    blur: Theme.v6.glowBlurTile
                    rest: 0
                }
                Rectangle {
                    id: landingWave
                    objectName: "playerBarLandingWave"
                    anchors.fill: parent
                    radius: Theme.radius.md
                    color: Theme.accentSoft
                    border.width: Theme.stroke.focus
                    border.color: Theme.accent
                    opacity: 0
                    visible: opacity > 0
                }
                LibraryArtwork { id: artA; anchors.fill: parent }
                LibraryArtwork { id: artB; anchors.fill: parent; opacity: 0 }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: track.width - Theme.size.trackRow - Theme.space.md
                height: liveText.implicitHeight
                Column {
                    id: ghostText
                    width: parent.width
                    spacing: Theme.space.xs
                    opacity: 0
                    LibraryLabel { id: ghostTitle; width: parent.width; font.weight: Theme.type.semibold }
                    LibraryLabel { id: ghostArtist; width: parent.width; font.pixelSize: Theme.type.caption }
                }
                Column {
                    id: liveText
                    width: parent.width
                    spacing: Theme.space.xs
                    transform: Translate { id: liveTextShift; x: 0 }
                    LibraryLabel { id: liveTitle; width: parent.width; text: Backend.Player.hasSession ? Backend.Player.title : track.offerAudio ? qsTr("Activar la reproducción en Velo") : qsTr("Todo listo para escuchar"); font.weight: Theme.type.semibold
                        onTextChanged: Qt.callLater(bar.crossText) }
                    LibraryLabel { id: liveArtist; width: parent.width; text: Backend.Player.hasSession ? Backend.Player.artist
                        : track.offerAudio ? (Backend.Account.audioBusy ? qsTr("Termina el inicio de sesión en el navegador") : qsTr("Escucha aquí sin abrir la app de Spotify"))
                        : Backend.Account.audioReady ? qsTr("Elige algo de tu biblioteca") : qsTr("Inicia sesión para escuchar"); color: track.offerAudio ? Theme.accent : Theme.textSecondary; font.pixelSize: Theme.type.caption
                        onTextChanged: Qt.callLater(bar.crossText) }
                }
            }
        }
        onClicked: {
            if (track.offerAudio) Backend.Account.enableAudio()
            else if (Backend.Player.hasSession) bar.nowPlayingRequested()
        }
    }
    Column {
        id: transport
        anchors.left: barGlass.left
        anchors.right: actions.left
        anchors.leftMargin: Theme.space.lg + bar.trackSlotWidth + Theme.space.xl
        anchors.rightMargin: Theme.space.xl
        anchors.verticalCenter: barGlass.verticalCenter
        spacing: Theme.space.xs
        Row {
            id: transportButtons
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.space.lg
            // v0.9.2: shuffle and repeat flank previous/next, as in Now Playing (accent when on).
            // Narrow windows keep only previous/play/next, so the row never runs under the title.
            readonly property real fullWidth: 4 * Math.max(Theme.size.iconButton, Theme.size.minimumHitTarget)
                                              + playButton.width + 4 * spacing
            readonly property bool roomy: transport.width >= fullWidth
            IconButton {
                id: shuffleBtn
                objectName: "playerBarShuffle"
                visible: transportButtons.roomy
                text: qsTr("Aleatorio")
                iconSource: Qt.resolvedUrl("../../icons/shuffle.svg")
                toggle: true
                active: Backend.Player.shuffle
                ink: Theme.library.clearPaint
                activeInk: Theme.library.clearPaint
                inkDisabled: Theme.library.clearPaint
                enabled: Backend.Player.canControl
                property bool morphReady: false
                Component.onCompleted: morphReady = true
                onActiveChanged: if (morphReady && visible && bar.animatable()) shuffleFlip.restart()
                onClicked: Backend.Player.toggleShuffle()
                Item {
                    objectName: "playerBarShuffleMorph"
                    anchors.fill: parent
                    IconImage {
                        id: shuffleMorphGlyph
                        anchors.centerIn: parent
                        source: Qt.resolvedUrl("../../icons/shuffle.svg")
                        sourceSize: Qt.size(shuffleBtn.iconSize, shuffleBtn.iconSize)
                        color: !shuffleBtn.enabled ? Theme.textDisabled : shuffleBtn.active ? Theme.accent : Theme.text
                        transform: Scale {
                            id: shuffleScale
                            origin.x: shuffleMorphGlyph.width / 2
                            origin.y: shuffleMorphGlyph.height / 2
                            xScale: 1
                            yScale: 1
                        }
                        SequentialAnimation {
                            id: shuffleFlip
                            ParallelAnimation {
                                NumberAnimation { target: shuffleScale; property: "yScale"; from: 1; to: -0.45; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                NumberAnimation { target: shuffleScale; property: "xScale"; from: 1; to: 1.08; duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                            }
                            ParallelAnimation {
                                NumberAnimation { target: shuffleScale; property: "yScale"; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                NumberAnimation { target: shuffleScale; property: "xScale"; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                            }
                        }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Theme.space.xxs
                        width: Theme.v5.activeDotSize
                        height: width
                        radius: width / 2
                        color: Theme.accent
                        opacity: shuffleBtn.active ? 1 : 0
                        scale: shuffleBtn.active ? 1 : Theme.feel.dotFrom
                        visible: opacity > 0
                        Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                        Behavior on scale { ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    }
                }
            }
            IconButton { text: qsTr("Anterior"); iconSource: Qt.resolvedUrl("../../icons/skip_previous.svg"); enabled: Backend.Player.canControl; onClicked: Backend.Player.previous() }
            LibraryPlayButton {
                id: playButton
                objectName: "playerBarPlay"
                text: Backend.Player.isPlaying ? qsTr("Pausar") : qsTr("Reproducir")
                iconSource: Backend.Player.isPlaying ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                // E2b: also before Velo's audio is enabled (play opens its one-time login).
                enabled: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium
                         && !Backend.Account.audioReady && !Backend.Player.hasSession)
                onClicked: Backend.Player.playPause()
            }
            IconButton { text: qsTr("Siguiente"); iconSource: Qt.resolvedUrl("../../icons/skip_next.svg"); enabled: Backend.Player.canControl; onClicked: Backend.Player.next() }
            IconButton {
                id: repeatBtn
                objectName: "playerBarRepeat"
                visible: transportButtons.roomy
                text: Backend.Player.repeatMode === 0 ? qsTr("Repetir")
                    : Backend.Player.repeatMode === 1 ? qsTr("Repetir canción") : qsTr("Desactivar repetición")
                iconSource: Backend.Player.repeatMode === 2 ? Qt.resolvedUrl("../../icons/repeat_one.svg") : Qt.resolvedUrl("../../icons/repeat.svg")
                toggle: true
                active: Backend.Player.repeatMode > 0
                ink: Theme.library.clearPaint
                activeInk: Theme.library.clearPaint
                inkDisabled: Theme.library.clearPaint
                enabled: Backend.Player.canControl
                Accessible.description: Backend.Player.repeatMode === 0 ? qsTr("Repetición desactivada")
                                      : Backend.Player.repeatMode === 1 ? qsTr("Repitiendo la lista") : qsTr("Repitiendo la canción")
                // Shape changes with the mode (repeat -> repeat_one); each step up pops/spins, switching off settles.
                property int lastMode: Backend.Player.repeatMode
                readonly property int mode: Backend.Player.repeatMode
                onModeChanged: {
                    if (mode !== lastMode && visible && bar.animatable()) {
                        if (mode === 1) repeatTurnAnim.restart()
                        else if (mode === 2) pop()
                    }
                    lastMode = mode
                }
                onClicked: Backend.Player.cycleRepeat()
                Item {
                    objectName: "playerBarRepeatMorph"
                    anchors.fill: parent
                    transform: Rotation {
                        id: repeatRot
                        origin.x: repeatBtn.width / 2
                        origin.y: repeatBtn.height / 2
                        angle: 0
                    }
                    NumberAnimation {
                        id: repeatTurnAnim
                        target: repeatRot
                        property: "angle"
                        from: -Theme.v5.morphSpinDeg
                        to: 0
                        duration: Math.max(1, Theme.motion.base)
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.motion.easeOut
                    }
                    IconImage {
                        objectName: "repeatAllGlyph"
                        anchors.centerIn: parent
                        source: Qt.resolvedUrl("../../icons/repeat.svg")
                        sourceSize: Qt.size(repeatBtn.iconSize, repeatBtn.iconSize)
                        color: !repeatBtn.enabled ? Theme.textDisabled : repeatBtn.active ? Theme.accent : Theme.text
                        readonly property bool shown: repeatBtn.mode !== 2
                        opacity: shown ? 1 : 0
                        scale: shown ? 1 : Theme.v5.morphFromScale
                        visible: opacity > 0
                        Behavior on opacity { enabled: bar.animatable(); OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                        Behavior on scale { enabled: bar.animatable(); ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    }
                    IconImage {
                        objectName: "repeatOneGlyph"
                        anchors.centerIn: parent
                        source: Qt.resolvedUrl("../../icons/repeat_one.svg")
                        sourceSize: Qt.size(repeatBtn.iconSize, repeatBtn.iconSize)
                        color: !repeatBtn.enabled ? Theme.textDisabled : Theme.accent
                        readonly property bool shown: repeatBtn.mode === 2
                        opacity: shown ? 1 : 0
                        scale: shown ? 1 : Theme.v5.morphFromScale
                        visible: opacity > 0
                        Behavior on opacity { enabled: bar.animatable(); OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                        Behavior on scale { enabled: bar.animatable(); ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Theme.space.xxs
                        width: Theme.v5.activeDotSize
                        height: width
                        radius: width / 2
                        color: Theme.accent
                        opacity: repeatBtn.active ? 1 : 0
                        scale: repeatBtn.active ? 1 : Theme.feel.dotFrom
                        visible: opacity > 0
                        Behavior on opacity { OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                        Behavior on scale { ScaleAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    }
                }
            }
        }
        // m:ss, or h:mm:ss for episodes of an hour or more (R3). Both times share the width of
        // the longest one, measured once per length class (TextMetrics, no per-frame work).
        TextMetrics {
            id: timeMetrics
            font.family: Theme.family
            font.pixelSize: Theme.type.micro
            font.features: Theme.tabularFeatures
            text: bar.formatTime(Backend.Player.durationMs).replace(/[0-9]/g, "0")
        }
        Row {
            width: parent.width
            spacing: Theme.space.sm
            readonly property real timeWidth: Math.ceil(timeMetrics.advanceWidth)
            LibraryLabel {
                objectName: "playerBarPosition"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.timeWidth
                horizontalAlignment: Text.AlignRight
                text: bar.formatTime(seek.pressed ? seek.value : Backend.Player.positionMs)
                font.pixelSize: Theme.type.micro
                font.features: Theme.tabularFeatures
                color: Theme.textSecondary
                Accessible.ignored: true
            }
            Slider {
                id: seek
                objectName: "playerBarSeek"
                width: parent.width - 2 * parent.timeWidth - 2 * parent.spacing
                height: Theme.space.lg
                from: 0
                to: Math.max(1, Backend.Player.durationMs)
                // R3: arrows move 5 s (Theme.sliderInput, like Reproduciendo ahora's SeekBar);
                // RePág/AvPág 30 s; Inicio/Fin jump to the ends.
                stepSize: Theme.sliderInput.seekStepMs
                focusPolicy: Qt.StrongFocus
                // While dragging, the handle follows the pointer, not the player position.
                Binding { target: seek; property: "value"; value: Backend.Player.positionMs; when: !seek.pressed }
                // DJ Livi's voice is not a track: the bar stays locked while she speaks.
                enabled: Backend.Player.canControl && Backend.Player.durationMs > 0 && !Backend.Player.djSpeaking
                // A-B1: the dimming follows `enabled` (which includes DJ Livi speaking) with a short
                // fade (opacity, `fast`, easeOut) instead of jumping.
                opacity: enabled ? 1 : Theme.library.disabledOpacity
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                Accessible.name: qsTr("Progreso de la canción")
                Accessible.description: qsTr("%1 de %2").arg(bar.formatTime(value)).arg(bar.formatTime(Backend.Player.durationMs))
                // Pointer gestures seek on release; keyboard steps accumulate on the visible
                // value even when the backend has not acknowledged the previous request yet.
                onPressedChanged: if (!pressed) Backend.Player.seek(Math.round(value))
                function seekTo(ms) {
                    value = Math.max(0, Math.min(Backend.Player.durationMs, Math.round(ms)))
                    Backend.Player.seek(Math.round(value))
                }
                // Window shortcuts (Space, Shift+arrows) never steal the keys the slider uses.
                Keys.onShortcutOverride: event => {
                    if (event.modifiers === Qt.NoModifier && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down,
                            Qt.Key_PageUp, Qt.Key_PageDown, Qt.Key_Home, Qt.Key_End].indexOf(event.key) >= 0)
                        event.accepted = true
                }
                Keys.onPressed: event => {
                    if (!enabled || event.modifiers !== Qt.NoModifier) return
                    switch (event.key) {
                    case Qt.Key_Right:
                    case Qt.Key_Up: seekTo(value + Theme.sliderInput.seekStepMs); break
                    case Qt.Key_Left:
                    case Qt.Key_Down: seekTo(value - Theme.sliderInput.seekStepMs); break
                    case Qt.Key_PageUp: seekTo(value + Theme.sliderInput.seekPageMs); break
                    case Qt.Key_PageDown: seekTo(value - Theme.sliderInput.seekPageMs); break
                    case Qt.Key_Home: seekTo(0); break
                    case Qt.Key_End: seekTo(Backend.Player.durationMs); break
                    default: return
                    }
                    event.accepted = true
                }
                Accessible.onIncreaseAction: seekTo(value + Theme.sliderInput.seekStepMs)
                Accessible.onDecreaseAction: seekTo(value - Theme.sliderInput.seekStepMs)
                HoverHandler { id: seekHover }
                readonly property bool pointerActive: seek.enabled && (seekHover.hovered || seek.hovered || seek.pressed)
                readonly property real previewRatio: seek.pressed ? seek.visualPosition
                    : Math.max(0, Math.min(1, (seekHover.point.position.x - seek.leftPadding) / Math.max(1, seek.availableWidth)))
                readonly property int previewMs: Math.round(previewRatio * Backend.Player.durationMs)
                Rectangle {
                    id: seekPreview
                    objectName: "playerBarSeekPreview"
                    readonly property bool shown: seek.enabled && (seekHover.hovered || seek.pressed) && Backend.Player.durationMs > 0
                    visible: shown || opacity > 0
                    opacity: shown ? 1 : 0
                    z: 3
                    width: seekPreviewLabel.implicitWidth + 2 * Theme.v5.seekPreviewPadH
                    height: seekPreviewLabel.implicitHeight + 2 * Theme.v5.seekPreviewPadV
                    x: Math.max(0, Math.min(seek.width - width,
                                            seek.leftPadding + seek.previewRatio * seek.availableWidth - width / 2))
                    y: -height - Theme.space.xxs
                    radius: Theme.radius.xs
                    color: Theme.surface2
                    border.width: Theme.stroke.hairline
                    border.color: Theme.controlBorder
                    Accessible.ignored: true
                    Behavior on opacity {
                        OpacityAnimator { duration: Math.max(1, seekPreview.shown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                    transform: Scale {
                        origin.x: seekPreview.width / 2
                        origin.y: seekPreview.height
                        xScale: seekPreview.shown ? 1 : Theme.v5.seekPreviewFromScale
                        yScale: seekPreview.shown ? 1 : Theme.v5.seekPreviewFromScale
                        Behavior on xScale { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                        Behavior on yScale { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut } }
                    }
                    LibraryLabel {
                        id: seekPreviewLabel
                        objectName: "playerBarSeekPreviewText"
                        anchors.centerIn: parent
                        text: bar.formatTime(seek.previewMs)
                        font.pixelSize: Theme.type.micro
                        font.weight: Theme.type.semibold
                        font.features: Theme.tabularFeatures
                        color: Theme.text
                        Accessible.ignored: true
                    }
                }
                background: Rectangle {
                    id: seekTrackBg
                    objectName: "playerBarSeekTrack"
                    x: seek.leftPadding
                    y: (seek.height - height) / 2
                    width: seek.availableWidth
                    height: Theme.stroke.progress
                    radius: height / 2
                    color: Theme.library.controlTrack
                    readonly property real yFactor: seekTrackScale.yScale
                    transform: Scale {
                        id: seekTrackScale
                        origin.x: seekTrackBg.width / 2
                        origin.y: seekTrackBg.height / 2
                        yScale: seek.pointerActive ? Theme.v5.seekHoverScale : 1
                        Behavior on yScale {
                            enabled: Theme.motion.scale > 0
                            NumberAnimation {
                                duration: Math.max(1, seek.pointerActive ? Theme.motion.instant : Theme.motion.fast)
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.motion.easeOut
                            }
                        }
                    }
                    Rectangle {
                        width: parent.width * seek.previewRatio
                        height: parent.height
                        radius: height / 2
                        color: Theme.accent
                        opacity: seek.pointerActive && !seek.pressed ? 0.24 : 0
                        visible: opacity > 0
                    }
                    Rectangle { width: parent.width * seek.visualPosition; height: parent.height; radius: height / 2; color: Theme.accent }
                }
                handle: Rectangle {
                    id: handle
                    x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                    y: (seek.height - height) / 2
                    width: Theme.space.sm
                    height: width
                    radius: width / 2
                    color: Theme.accent
                    // A-B2: the knob fades and grows in from `dotFrom` (instant in, fast out, easeOut)
                    // with the mouse; keyboard focus shows it at once (keys are never animated).
                    readonly property bool shown: seek.hovered || seek.pressed || seek.visualFocus
                    readonly property bool byKeys: seek.visualFocus && !seek.hovered && !seek.pressed
                    visible: shown || opacity > 0
                    opacity: shown ? 1 : 0
                    scale: shown ? 1 : Theme.feel.dotFrom
                    Behavior on opacity {
                        OpacityAnimator { duration: Math.max(1, handle.byKeys ? 0 : (handle.shown ? Theme.motion.instant : Theme.motion.fast)); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                    Behavior on scale {
                        ScaleAnimator { duration: Math.max(1, handle.byKeys ? 0 : (handle.shown ? Theme.motion.instant : Theme.motion.fast)); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    }
                    // Keyboard focus: a ring around the knob, a gap of background between them.
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + 4 * Theme.stroke.focus
                        height: width
                        radius: width / 2
                        visible: seek.visualFocus
                        color: Theme.library.clearPaint
                        border.width: Theme.stroke.focus
                        border.color: Theme.focusRing
                    }
                }
            }
            LibraryLabel {
                objectName: "playerBarDuration"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.timeWidth
                text: bar.formatTime(Backend.Player.durationMs)
                font.pixelSize: Theme.type.micro
                font.features: Theme.tabularFeatures
                color: Theme.textSecondary
                Accessible.ignored: true
            }
        }
    }
    // B1bar: the heart sits by the title (above); the right side keeps what is used every song
    // (Letra, Cola, Dispositivos, DJ, Volumen) plus Mixear while it is on (a mode), and «Más»
    // holds the rest (panel Reproduciendo, salida de audio, Mixear off, visualizador). When the
    // transport (with shuffle/repeat) would get squeezed, the optional buttons fall into «Más» in
    // this order: Letra, Dispositivos, Cola, Mixear. Nothing is ever clipped.
    function toggleLyrics() {
        Backend.Settings.showLyrics = !Backend.Settings.showLyrics
        if (Backend.Settings.showLyrics && !bar.sidePanelActive)
            bar.sidePanelToggled()
    }
    Row {
        id: actions
        anchors.right: barGlass.right
        anchors.rightMargin: Theme.space.lg
        anchors.verticalCenter: barGlass.verticalCenter
        spacing: Theme.space.sm
        readonly property real slot: Math.max(Theme.size.iconButton, Theme.size.minimumHitTarget) + spacing
        readonly property real budget: barGlass.width - 2 * Theme.space.lg - bar.trackSlotWidth
                                       - 2 * Theme.space.xl - transportButtons.fullWidth
        readonly property real fixedWidth: volumeButton.width + spacing + moreButton.width
                                           + (Backend.Player.djAvailable ? djButton.width + spacing : 0)
        readonly property int spare: Math.max(0, Math.floor((budget - fixedWidth) / slot))
        // Rank among the optional buttons: lower ranks stay visible longer.
        readonly property int mixRank: mixButton.wanted ? 1 : 0
        readonly property bool mixFits: mixButton.wanted && spare > 0
        readonly property bool queueFits: spare > mixRank
        readonly property bool devicesFits: spare > mixRank + 1
        readonly property bool lyricsFits: spare > mixRank + 2
        // Mixear (crossfade) for what is playing: playlists and Tus me gusta only, and only when Velo's
        // own engine can mix (gapless on, no DJ). On the bar while it is on (or still focused after
        // turning it off from the keyboard); otherwise in «Más».
        IconButton {
            id: mixButton
            objectName: "playerBarMix"
            readonly property bool available: Backend.Player.mixAvailable && /^spotify:(playlist:|collection|user:[^:]+:collection)/.test(Backend.Player.contextUri)
            readonly property bool wanted: available && (Backend.Library.mixPlaying || activeFocus)
            visible: actions.mixFits
            text: qsTr("Mixear")   // stable name: as a toggle the screen reader already announces on/off
            iconSource: Qt.resolvedUrl("../../icons/tune.svg")
            toggle: true
            active: Backend.Library.mixPlaying
            activeInk: Theme.accent
            onClicked: Backend.Library.toggleMixPlaying()
        }
        // B-2: lyrics toggle (as in Spotify's bar). It flips Settings.showLyrics (the Now Playing
        // lyrics column) and, when turning them on with the right panel closed, opens that panel,
        // whose lyrics card then shows them. Active = lyrics on (shape + colour confirm the state).
        IconButton {
            id: lyricsButton
            objectName: "playerBarLyrics"
            visible: actions.lyricsFits
            text: qsTr("Letra")   // stable name: as a toggle the screen reader already announces on/off
            iconSource: Qt.resolvedUrl("../../icons/lyrics.svg")
            active: Backend.Settings.showLyrics
            toggle: true
            activeInk: Theme.accent
            enabled: Backend.Player.hasSession
            onClicked: bar.toggleLyrics()
        }
        IconButton {
            objectName: "playerBarQueue"
            visible: actions.queueFits
            text: qsTr("Cola de reproducción"); iconSource: Qt.resolvedUrl("../../icons/queue_music.svg"); onClicked: bar.queueRequested()
        }
        // The device picker closes on any outside press: if this very press closed it, the click
        // must not reopen it (PopupPressGuard, as for the free taps).
        IconButton {
            objectName: "playerBarDevices"
            visible: actions.devicesFits
            text: qsTr("Conectar a un dispositivo"); iconSource: Qt.resolvedUrl("../../icons/devices.svg")
            property bool armed: true
            onPressedChanged: if (pressed) armed = !popupGuard.closing
            onClicked: if (armed) bar.devicesRequested()
        }
        // E5b: DJ Livi (start / «Elige tú, Livi»); absent without DJ on the account.
        DjButton { id: djButton }
        VolumeButton { id: volumeButton; objectName: "playerBarVolume" }
        IconButton {
            id: moreButton
            objectName: "playerBarMore"
            text: qsTr("Más opciones")
            iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
            active: moreMenu.opened || output.outputPopup.opened
            Accessible.role: Accessible.ButtonMenu
            // The menu and the output panel close on a press outside this button, so a second
            // click here is what folds them.
            onClicked: {
                if (output.outputPopup.opened) output.outputPopup.close()
                else if (moreMenu.opened) moreMenu.close()
                else moreMenu.open()
            }
        }
    }
    // Windows output picker, opened from «Más»; the button itself stays hidden, its panel rises
    // from «Más».
    AudioOutputButton { id: output; objectName: "playerBarOutput"; visible: false; popupAnchor: moreButton }

    // Rows of «Más»: glyph, label, and a check while a toggle is on. `shown: false` folds a row
    // away (its button is on the bar).
    component MoreItem: MenuItem {
        id: moreItem
        property bool shown: true
        property bool toggle: false
        property bool radio: false
        property bool active: false
        property url glyph
        visible: shown
        implicitHeight: shown ? Theme.size.titleBar : 0
        font.family: Theme.family
        font.pixelSize: Theme.type.body
        Accessible.role: radio ? Accessible.RadioButton : toggle ? Accessible.CheckBox : Accessible.MenuItem
        Accessible.name: text
        Accessible.checkable: toggle || radio
        Accessible.checked: active
        contentItem: Item {
            implicitHeight: Theme.size.titleBar
            IconImage {
                id: moreGlyph
                width: Theme.icon.md   // empty for the visualizer choices: their labels still line up
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                source: moreItem.glyph
                sourceSize: Qt.size(Theme.icon.md, Theme.icon.md)
                color: !moreItem.enabled ? Theme.textDisabled : moreItem.active ? Theme.accent : Theme.textSecondary
            }
            LibraryLabel {
                anchors.left: moreGlyph.right
                anchors.leftMargin: Theme.space.md
                anchors.right: moreMark.left
                anchors.rightMargin: Theme.space.sm
                anchors.verticalCenter: parent.verticalCenter
                text: moreItem.text
                color: moreItem.enabled ? Theme.text : Theme.textDisabled
                font.weight: moreItem.active ? Theme.type.semibold : Theme.type.regular
            }
            IconImage {
                id: moreMark
                visible: moreItem.active
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                source: Qt.resolvedUrl("../../icons/check.svg")
                sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                color: Theme.accent
            }
        }
        background: Rectangle {
            radius: Theme.radius.sm
            color: moreItem.highlighted ? Theme.surface3 : Theme.surface2
        }
    }
    readonly property alias moreMenu: moreMenu
    Menu {
        id: moreMenu
        objectName: "playerBarMoreMenu"
        // Bound (not popup()'s one-shot position) so it stays above «Más» while its rows settle.
        parent: moreButton
        x: moreButton.width - width
        y: -height - Theme.space.sm
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        transformOrigin: Popup.BottomRight
        enter: null
        exit: null
        property PopupEntrance entrance: PopupEntrance { popup: moreMenu; fromScale: Theme.entrance.menuScale; duration: Theme.motion.instant }
        implicitWidth: Theme.trackList.menuWidth
        padding: Theme.space.xs
        font.family: Theme.family
        font.pixelSize: Theme.type.body
        background: GlassSurface {
            material: "thick"
            radius: Theme.glass.enabled ? Theme.glass.radiusMd : Theme.radius.md
            neutralColor: Theme.surface2
            neutralBorderWidth: Theme.stroke.hairline
            neutralBorderColor: Theme.hairline
            neutralShadow: true
            neutralShadowColor: Theme.library.popoverShadow
        }
        MoreItem {
            objectName: "playerBarLyricsItem"; shown: !actions.lyricsFits
            text: qsTr("Letra"); glyph: Qt.resolvedUrl("../../icons/lyrics.svg")
            toggle: true; active: Backend.Settings.showLyrics; enabled: Backend.Player.hasSession
            onTriggered: bar.toggleLyrics()
        }
        MoreItem {
            objectName: "playerBarQueueItem"; shown: !actions.queueFits
            text: qsTr("Cola de reproducción"); glyph: Qt.resolvedUrl("../../icons/queue_music.svg")
            onTriggered: bar.queueRequested()
        }
        MoreItem {
            objectName: "playerBarDevicesItem"; shown: !actions.devicesFits
            text: qsTr("Conectar a un dispositivo"); glyph: Qt.resolvedUrl("../../icons/devices.svg")
            onTriggered: bar.devicesRequested()
        }
        MoreItem {
            objectName: "playerBarMixItem"; shown: mixButton.available && !actions.mixFits
            text: qsTr("Mixear"); glyph: Qt.resolvedUrl("../../icons/tune.svg")
            toggle: true; active: Backend.Library.mixPlaying
            onTriggered: Backend.Library.toggleMixPlaying()
        }
        MoreItem {
            objectName: "playerBarSidePanel"
            text: qsTr("Panel Reproduciendo"); glyph: Qt.resolvedUrl("../../icons/right_panel_open.svg")
            toggle: true; active: bar.sidePanelActive
            onTriggered: bar.sidePanelToggled()
        }
        MoreItem {
            objectName: "playerBarOutputItem"
            text: qsTr("Salida de audio"); glyph: Qt.resolvedUrl("../../icons/speaker.svg")
            Accessible.description: qsTr("Cambia la salida predeterminada de Windows")
            // After the menu has folded, so its closing does not take the panel's focus.
            onTriggered: Qt.callLater(() => output.outputPopup.open())
        }
        MenuSeparator {
            contentItem: Rectangle {
                implicitWidth: moreMenu.availableWidth
                implicitHeight: Theme.stroke.hairline
                color: Theme.hairline
            }
        }
        SortMenu.SectionLabel { text: qsTr("Visualizador de la barra") }
        MoreItem { objectName: "playerBarMoreVizOff"; radio: true; text: qsTr("Desactivado"); active: bar.vizMode === "off"; onTriggered: bar.setVisualizer("off") }
        MoreItem { objectName: "playerBarMoreVizBars"; radio: true; text: qsTr("Espectro"); active: bar.vizMode === "bars"; onTriggered: bar.setVisualizer("bars") }
        MoreItem { objectName: "playerBarMoreVizWave"; radio: true; text: qsTr("Forma de onda"); active: bar.vizMode === "wave"; onTriggered: bar.setVisualizer("wave") }
    }

    // V5: small accent particle burst over the heart on like (few particles, transform + opacity only).
    Item {
        id: likeBurst
        objectName: "playerBarLikeBurst"
        enabled: false
        x: likeButton.x + likeButton.width / 2
        y: likeButton.y + likeButton.height / 2
        width: 1
        height: 1
        visible: burstRunning
        property int burstCount: 0
        property bool burstRunning: false
        property real burstProgress: 0

        function fire() {
            if (!bar.animatable() || Theme.v5.likeBurstMs <= 0)
                return
            burstAnim.stop()
            burstCount += 1
            burstProgress = 0
            burstRunning = true
            burstAnim.duration = Theme.v5.likeBurstMs
            burstAnim.start()
        }

        NumberAnimation {
            id: burstAnim
            target: likeBurst
            property: "burstProgress"
            from: 0
            to: 1
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
            onFinished: {
                likeBurst.burstRunning = false
                likeBurst.burstProgress = 0
            }
        }

        Repeater {
            model: Theme.v5.likeParticles
            delegate: Rectangle {
                id: spark
                required property int index
                readonly property real angleRad: ([-78, -20, 36, 98, 154, -136][index % 6]) * Math.PI / 180
                readonly property real dist: Theme.v5.likeParticleMinDist
                    + (Theme.v5.likeParticleMaxDist - Theme.v5.likeParticleMinDist) * ([0.95, 0.45, 0.85, 0.35, 1.0, 0.6][index % 6])
                readonly property real dotSize: index % 2 === 0 ? Theme.v5.likeParticleMaxSize : Theme.v5.likeParticleMinSize
                width: dotSize
                height: dotSize
                x: -dotSize / 2
                y: -dotSize / 2
                radius: dotSize / 2
                color: index % 2 === 0 ? Theme.accent : Theme.accentHover
                opacity: likeBurst.burstProgress < 0.16
                    ? likeBurst.burstProgress / 0.16
                    : Math.max(0, 1 - (likeBurst.burstProgress - 0.16) / 0.84)
                transform: [
                    Scale {
                        origin.x: spark.width / 2
                        origin.y: spark.height / 2
                        xScale: 1 - 0.55 * likeBurst.burstProgress
                        yScale: 1 - 0.55 * likeBurst.burstProgress
                    },
                    Translate {
                        x: Math.cos(spark.angleRad) * spark.dist * likeBurst.burstProgress
                        y: Math.sin(spark.angleRad) * spark.dist * likeBurst.burstProgress
                    }
                ]
            }
        }
    }
}
