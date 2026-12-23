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
import "barviz"
import "barviz/barmodes.js" as BarModes

// Escenario: the player is an island of liquid glass that floats over the page. Everything it does is
// in sight at rest, in three groups: the song (cover, name, heart) at the left, the transport on its
// own axis, the extras at the right. When the width runs out the extras leave for «…» in a fixed
// order (`actions`), so nothing ever overlaps or jumps. Under the pointer it only takes a breath: no
// button moves. It grows upwards into a view of its own: lyrics, queue, devices, effects (`view`).
Rectangle {
    id: bar
    // S1-NP: NowPlayingMorph finds the bar by name and flies the big cover out of `coverTile`.
    objectName: "libraryPlayerBar"
    property Item backdrop: null
    property Item page: null                     // what the glass sees under it
    property rect region: Qt.rect(0, 0, 0, 0)
    property real maxWidth: Theme.stage.islandView
    property real maxViewHeight: Theme.stage.islandViewH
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
    color: Theme.library.clearPaint
    // ---- how open it is
    property string view: ""                     // "" | "lyrics" | "queue" | "devices" | "effects"
    property string shownView: ""                // keeps the last one while it folds
    function toggleView(name) { view = view === name ? "" : name }
    onViewChanged: if (view !== "") shownView = view
    readonly property bool wanted: view !== "" || hover.hovered || seek.pressed || moreMenu.opened || vizMenu.opened
                                   || output.outputPopup.opened || keyboardInside
    readonly property bool keyboardInside: {
        const w = bar.Window.window, item = w ? w.activeFocusItem : null
        if (!item || item.visualFocus !== true) return false
        for (let p = item; p; p = p.parent) if (p === bar) return true
        return false
    }
    property bool expanded: false
    // It stays a moment after the pointer leaves: crossing it never makes it flicker.
    onWantedChanged: { if (wanted) { hold.stop(); expanded = true } else hold.restart() }
    Timer { id: hold; interval: Theme.stage.islandHold; onTriggered: bar.expanded = false }
    HoverHandler { id: hover }
    readonly property bool springy: Theme.motion.scale > 0 && bar.visible
    property real open: expanded ? 1 : 0
    property real tall: view !== "" ? 1 : 0
    Behavior on open { enabled: bar.springy; SpringAnimation { spring: Theme.stage.islandSpring.spring; damping: Theme.stage.islandSpring.damping; epsilon: 0.001 } }
    Behavior on tall { enabled: bar.springy; SpringAnimation { spring: Theme.stage.islandSpring.spring; damping: Theme.stage.islandSpring.damping; epsilon: 0.001 } }
    readonly property bool morphing: (open !== 0 && open !== 1) || (tall !== 0 && tall !== 1)
    readonly property real shownOpen: Math.max(0, Math.min(1, open))
    readonly property real shownTall: Math.max(0, Math.min(1, tall))
    readonly property real restWidth: Math.min(maxWidth, Theme.stage.islandRest)
    readonly property real viewWidth: Math.min(maxWidth, Theme.stage.islandView)
    readonly property real viewHeight: Math.min(maxViewHeight, shownView === "devices" ? Theme.stage.islandDevicesH : shownView === "jam" ? Theme.stage.islandJamH : shownView === "effects" ? Theme.stage.islandFxH : Theme.stage.islandViewH)
    readonly property real footHeight: Theme.stage.islandH
    implicitWidth: restWidth + (viewWidth - restWidth) * tall
    implicitHeight: footHeight + Theme.stage.islandBreath * open * (1 - shownTall) + viewHeight * Math.max(0, tall)
    LiquidGlass {
        id: barGlass
        objectName: "playerBarGlassSurface"
        anchors.fill: parent
        backdrop: bar.backdrop
        page: bar.page
        region: bar.region
        at: Qt.point(bar.x, bar.y)
        radius: Theme.stage.islandRadius
        tint: Theme.stage.tint + 0.22 * bar.shownTall
        glint: hover.hovered ? 1 : 0
        glintAt: hover.point.position
        Behavior on glint { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Theme.relief.lightOut; easing.type: Easing.OutCubic } }
    }
    // The bar's reactives live here (barviz): the whole island, behind every control, cut to its shape
    // (BarReactive cuts itself).
    // Nothing else goes in. `footTop` is where the controls begin when a view is open above them.
    Item {
        id: reactive
        objectName: "barReactive"
        anchors.fill: parent
        readonly property real footTop: height - bar.footHeight
        readonly property real radius: Theme.stage.islandRadius
        BarReactive {
            objectName: "playerBarViz"
            anchors.fill: parent
            mode: bar.vizMode
            active: bar.visible && bar.vizAllowed && Backend.Visualizer.enabled
            radius: reactive.radius
            railX: rail.inset + seek.leftPadding
            railWidth: seek.availableWidth
            railY: reactive.footTop + Theme.stage.islandRail
            progress: seek.visualPosition
            inkLeft: track.x + track.width + Theme.space.xs
            inkRight: actions.x - Theme.space.xs
        }
    }
    readonly property alias barReactive: reactive
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: wheel => wheel.accepted = true }
    // The foot: what is always there. The views open above it.
    Item {
        id: foot
        anchors.bottom: parent.bottom
        width: parent.width
        height: bar.footHeight
        readonly property real mid: width / 2
        readonly property real line: Theme.stage.islandLine      // the buttons' axis
        readonly property real side: mid - transportButtons.width / 2 - Theme.stage.islandGroup   // what each side gets
    }

    // ---- S9/N1: visualizer behind the controls (Settings.playerBarVisualizer: barviz/barmodes.js).
    // R3: chosen from the bar's context menu (right click anywhere on the bar) or in Ajustes.
    // T4 (user's request): a plain click on free space goes to the next one (barmodes.js),
    // but only clear of every control by Theme.nowPlayingClicks.barMargin, so a click that just
    // misses a button (the reason R3 had removed it) does nothing. The free-space TapHandler sits
    // under the controls: a press a control takes never reaches it.
    // It only repaints while music sounds; paused it settles and stays as a still, and with the
    // window minimized nothing runs here. Modo rendimiento removes it unless
    // Ajustes › Modo rendimiento › «Mantener el visualizador» is on.
    readonly property string vizMode: Backend.Settings.playerBarVisualizer
    function setVisualizer(mode) { Backend.Settings.playerBarVisualizer = mode }
    function cycleVisualizer() {
        setVisualizer(BarModes.next(vizMode))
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
    TapHandler {
        acceptedButtons: Qt.RightButton
        // Over the song it is the song's menu (songMenu below), not the bar's.
        onTapped: point => {
            if (!track.contains(track.mapFromItem(bar, point.position.x, point.position.y)))
                vizMenu.popup(bar, point.position.x, point.position.y)
        }
    }
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Barra de reproducción")
    Accessible.description: vizAllowed ? qsTr("Haz clic en una zona libre de la barra para cambiar el visualizador. Ahora: %1").arg(BarModes.label(vizMode)) : ""
    // T4: free space = not within barMargin of the song button, the transport buttons, the
    // progress slider or the action buttons (their rows include the gaps between buttons).
    function freeAt(x, y) {
        if ((x < barGlass.x || x > barGlass.x + barGlass.width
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
        Repeater {
            model: BarModes.modes
            SortMenu.Choice {
                required property string modelData
                objectName: "playerBarViz" + BarModes.tag(modelData)
                text: BarModes.label(modelData)
                selected: BarModes.known(bar.vizMode) === modelData
                onTriggered: bar.setVisualizer(modelData)
            }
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
    // Three zones: the song at the left, the transport on the bar's own centre, the tools at the
    // right. The sides get the same width, so the transport is centred in the window, not in what
    // is left over.
    readonly property real centreWidth: transportButtons.width
    readonly property real trackSlotWidth: Math.max(Theme.stage.islandArt, foot.side - Theme.stage.islandPad
                                                    - (Backend.Player.hasSession ? likeButton.width + Theme.space.sm : 0))
    IconButton {
        id: likeButton
        objectName: "playerBarLike"
        parent: foot
        x: foot.side - width
        y: foot.line - height / 2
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
        parent: foot
        glassLensEnabled: false
        x: Theme.stage.islandPad
        y: foot.line - height / 2
        width: Math.min(bar.trackSlotWidth, Theme.stage.islandArt + Theme.space.md
                        + Math.ceil(Math.max(liveTitle.implicitWidth, liveArtist.implicitWidth)))
        height: Theme.stage.islandArt
        // E2: with nothing playing and Velo's own audio off, the button offers to turn it on.
        readonly property bool offerAudio: !Backend.Player.hasSession && Backend.Account.signedIn
            && !Backend.Account.audioReady && Backend.Account.audioNeedsLogin
        text: offerAudio ? qsTr("Activar la reproducción en Velo") : Backend.Player.hasSession
            ? qsTr("Reproduciendo ahora: %1").arg(Backend.Player.title) : qsTr("Elige algo de tu biblioteca")
        enabled: Backend.Player.hasSession || offerAudio
        function openMenu(x, y) {
            if (!Backend.Player.hasSession || Backend.Player.trackUri === "") return
            songMenu.active = true
            songMenu.item.openItem(track, x, y, {
                kind: Backend.Player.trackUri.split(":")[1], uri: Backend.Player.trackUri, isCurrentTrack: true, mediaTitle: Backend.Player.title,
                artistId: Backend.Player.artistId, albumId: Backend.Player.albumId, showSleepTimer: true
            })
        }
        Keys.onMenuPressed: openMenu(width / 2, 0)
        Keys.onPressed: event => { if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) { openMenu(width / 2, 0); event.accepted = true } }
        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.WithinBounds
            onTapped: point => track.openMenu(point.position.x, point.position.y)
        }
        // The playing song's menu, built the first time it is asked for.
        Loader { id: songMenu; active: false; sourceComponent: TrackMenu { objectName: "playerBarSongMenu" } }
        leftPadding: 0
        rightPadding: 0
        // C8: song change crossfades (opacity, base, easeInOut), never slides the text.
        // Art: two tiles take turns; the new cover loads in the hidden one and fades in once it
        // is decoded, so the slot never flashes the placeholder. Text: a "ghost" copy of the old
        // lines fades out over the live ones. One shot; a new change retargets.
        contentItem: Row {
            spacing: Theme.space.md
            // With a view open the cover and its words stand inside it, large.
            opacity: 1 - bar.cast
            Item {
                id: tileSlot
                opacity: bar.cast > 0 ? 0 : 1
                width: Theme.stage.islandArt
                height: width
                transform: Scale {
                    id: tileSquash
                    origin.x: tileSlot.width / 2
                    origin.y: tileSlot.height
                    xScale: 1
                    yScale: 1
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
                Rectangle {
                    objectName: "playerBarCoverGlow"
                    anchors.fill: parent
                    radius: Theme.radius.md
                    color: "transparent"
                    border.width: Theme.stroke.hairline
                    border.color: Theme.hairline
                    Accessible.ignored: true
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: track.width - Theme.stage.islandArt - Theme.space.md
                height: liveText.implicitHeight
                Column {
                    id: ghostText
                    width: parent.width
                    spacing: Theme.space.xxs
                    opacity: 0
                    LibraryLabel { id: ghostTitle; width: parent.width; font.weight: Theme.type.semibold }
                    LibraryLabel { id: ghostArtist; width: parent.width; font.pixelSize: Theme.type.caption }
                }
                Column {
                    id: liveText
                    width: parent.width
                    spacing: Theme.space.xxs
                    transform: Translate { id: liveTextShift; x: 0 }
                    LibraryLabel { id: liveTitle; width: parent.width; text: Backend.Player.hasSession ? Backend.Player.title : track.offerAudio ? qsTr("Activar la reproducción en Velo") : qsTr("Todo listo para escuchar"); font.weight: Theme.type.semibold
                        onTextChanged: Qt.callLater(bar.crossText) }
                    LibraryLabel { id: liveArtist; width: parent.width; text: Backend.Player.hasSession ? Backend.Player.artist
                        : track.offerAudio ? (Backend.Account.audioBusy ? qsTr("Termina el inicio de sesión en el navegador") : qsTr("Escucha aquí sin abrir la app de Spotify"))
                        : Backend.Account.audioReady ? qsTr("Elige algo de tu biblioteca")
                        : Backend.Account.signedIn ? qsTr("Conectando…") : qsTr("Inicia sesión para escuchar"); color: track.offerAudio ? Theme.accent : Theme.textSecondary; font.pixelSize: Theme.type.caption
                        onTextChanged: Qt.callLater(bar.crossText) }
                }
            }
        }
        onClicked: {
            if (track.offerAudio) Backend.Account.enableAudio()
            else if (Backend.Player.hasSession) bar.nowPlayingRequested()
        }
    }
    Item {
        id: transport
        parent: foot
        anchors.fill: parent
        Row {
            id: transportButtons
            anchors.horizontalCenter: parent.horizontalCenter
            y: foot.line - height / 2
            spacing: Theme.space.sm
            // v0.9.2: shuffle and repeat flank previous/next, as in Now Playing (accent when on).
            // Only an island too narrow for them sends these two to «…», and always both at once.
            readonly property bool roomy: bar.restWidth >= Theme.stage.islandTight
            IconButton {
                id: shuffleBtn
                anchors.verticalCenter: parent.verticalCenter
                glassLensEnabled: false
                objectName: "playerBarShuffle"
                visible: transportButtons.roomy
                enabled: Backend.Player.canControl
                text: qsTr("Aleatorio")
                iconSource: Qt.resolvedUrl("../../icons/shuffle.svg")
                toggle: true
                active: Backend.Player.shuffle
                activeInk: Theme.accent
                onClicked: Backend.Player.toggleShuffle()
            }
            IconButton { id: prevButton; anchors.verticalCenter: parent.verticalCenter; glassLensEnabled: false; text: qsTr("Anterior"); iconSource: Qt.resolvedUrl("../../icons/skip_previous.svg"); enabled: Backend.Player.canControl; onClicked: Backend.Player.previous() }
            LibraryPlayButton {
                id: playButton
                objectName: "playerBarPlay"
                implicitWidth: Theme.frame.barPlay
                text: Backend.Player.isPlaying ? qsTr("Pausar") : qsTr("Reproducir")
                iconSource: Backend.Player.isPlaying ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                // E2b: also before Velo's audio is enabled (play opens its one-time login).
                enabled: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium
                         && !Backend.Account.audioReady && Backend.Account.audioNeedsLogin && !Backend.Player.hasSession)
                onClicked: Backend.Player.playPause()
                glassLensName: "playerBarPlayLens"
            }
            IconButton { id: nextButton; anchors.verticalCenter: parent.verticalCenter; glassLensEnabled: false; text: qsTr("Siguiente"); iconSource: Qt.resolvedUrl("../../icons/skip_next.svg"); enabled: Backend.Player.canControl; onClicked: Backend.Player.next() }
            IconButton {
                id: repeatBtn
                anchors.verticalCenter: parent.verticalCenter
                glassLensEnabled: false
                objectName: "playerBarRepeat"
                visible: transportButtons.roomy
                enabled: Backend.Player.canControl
                text: Backend.Player.repeatMode === 0 ? qsTr("Repetir")
                    : Backend.Player.repeatMode === 1 ? qsTr("Repetir canción") : qsTr("Desactivar repetición")
                iconSource: Backend.Player.repeatMode === 2 ? Qt.resolvedUrl("../../icons/repeat_one.svg") : Qt.resolvedUrl("../../icons/repeat.svg")
                toggle: true
                active: Backend.Player.repeatMode > 0
                activeInk: Theme.accent
                Accessible.description: Backend.Player.repeatMode === 0 ? qsTr("Repetición desactivada")
                                      : Backend.Player.repeatMode === 1 ? qsTr("Repitiendo la lista") : qsTr("Repitiendo la canción")
                // The icon changes with the mode (repeat -> repeat_one) and turns with every step.
                property int lastMode: Backend.Player.repeatMode
                readonly property int mode: Backend.Player.repeatMode
                onModeChanged: {
                    if (mode === 2 && lastMode === 1 && visible) pop()
                    lastMode = mode
                }
                onClicked: Backend.Player.cycleRepeat()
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
        // The progress runs along the whole foot between its two times; its thumb comes with the pointer.
        Item {
            id: rail
            z: -1
            readonly property real timeWidth: Math.ceil(timeMetrics.advanceWidth)
            readonly property real inset: Theme.stage.islandRadius - Theme.px(8) + timeWidth + Theme.space.sm
            width: parent.width
            height: Theme.space.lg
            y: Theme.stage.islandRail - height / 2
            LibraryLabel {
                objectName: "playerBarPosition"
                anchors.verticalCenter: parent.verticalCenter
                x: rail.inset - width - Theme.space.sm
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
                x: rail.inset
                width: parent.width - 2 * rail.inset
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
                    height: Theme.g5.track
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
                    // G5a-3: the played part carries a band of light while music plays (TrackSheen).
                    Item {
                        width: parent.width * seek.visualPosition
                        height: parent.height
                        Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.accentFill }
                        TrackSheen {
                            objectName: "playerBarSheen"
                            anchors.fill: parent
                            span: seekTrackBg.width
                            playing: Backend.Player.isPlaying && !seek.pressed
                        }
                    }
                }
                // G5a-3: a white pill thumb, always there; with Glass a lens that bends the track while dragged.
                handle: GlassThumb {
                    id: handle
                    objectName: "playerBarThumb"
                    x: seek.leftPadding + seek.visualPosition * seek.availableWidth - width / 2
                    y: (seek.height - height) / 2
                    track: seekTrackBg
                    held: seek.pressed
                    opacity: bar.shownOpen
                    // Keyboard focus: a ring around the pill, a gap of background between them.
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + 4 * Theme.stroke.focus
                        height: parent.height + 4 * Theme.stroke.focus
                        radius: height / 2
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
                x: rail.width - rail.inset + Theme.space.sm
                width: parent.timeWidth
                text: bar.formatTime(Backend.Player.durationMs)
                font.pixelSize: Theme.type.micro
                font.features: Theme.tabularFeatures
                color: Theme.textSecondary
                Accessible.ignored: true
            }
        }
    }
    // The extras, one size, evenly set, against the island's right end. «Más» holds the rest (panel
    // Reproduciendo, salida de audio, visualizador). As the width runs out they leave for «Más» one by
    // one, always in this order: Mezclar, Efectos, Dispositivos, Cola, Letra. Volume and «Más» stay.
    function toggleLyrics() {
        toggleView("lyrics")
        if (view === "lyrics" && !Backend.Settings.showLyrics) Backend.Settings.showLyrics = true
    }
    Row {
        id: actions
        parent: foot
        x: foot.width - Theme.stage.islandEnd - width
        y: foot.line - height / 2
        spacing: Theme.stage.islandGap2
        readonly property real slot: Math.max(Theme.size.iconButton, Theme.size.minimumHitTarget) + spacing
        // Measured on the resting island: opening a view never brings buttons in or takes them out.
        readonly property real budget: bar.restWidth / 2 - transportButtons.width / 2 - Theme.stage.islandGroup - Theme.stage.islandEnd
        readonly property real fixedWidth: volumeButton.width + spacing + moreButton.width + (djButton.visible ? djButton.width + spacing : 0)
        readonly property int spare: Math.max(0, Math.floor((budget - fixedWidth + 0.5) / slot))
        readonly property bool lyricsFits: spare > 0
        readonly property bool queueFits: spare > 1
        readonly property bool devicesFits: spare > 2
        readonly property bool fxFits: fxButton.wanted && spare > 4
        readonly property bool mixFits: mixButton.wanted && spare > (fxButton.wanted ? 5 : 4)
        readonly property bool jamFits: spare > 3
        // B-2: lyrics toggle (as in Spotify's bar). It flips Settings.showLyrics (the Now Playing
        // lyrics column) and, when turning them on with the right panel closed, opens that panel,
        // whose lyrics card then shows them. Active = lyrics on (shape + colour confirm the state).
        IconButton {
            id: lyricsButton
            glassLensEnabled: false
            objectName: "playerBarLyrics"
            visible: actions.lyricsFits
            text: qsTr("Letra")   // stable name: as a toggle the screen reader already announces on/off
            iconSource: Qt.resolvedUrl("../../icons/lyrics.svg")
            active: bar.view === "lyrics"
            toggle: true
            activeInk: Theme.accent
            enabled: Backend.Player.hasSession
            onClicked: bar.toggleLyrics()
        }
        IconButton {
            id: queueButton
            glassLensEnabled: false
            objectName: "playerBarQueue"
            visible: actions.queueFits
            text: qsTr("Cola de reproducción"); iconSource: Qt.resolvedUrl("../../icons/queue_music.svg")
            toggle: true; active: bar.view === "queue"; activeInk: Theme.accent
            onClicked: bar.toggleView("queue")
        }
        // The device picker closes on any outside press: if this very press closed it, the click
        // must not reopen it (PopupPressGuard, as for the free taps).
        IconButton {
            id: devicesButton
            glassLensEnabled: false
            objectName: "playerBarDevices"
            visible: actions.devicesFits
            text: qsTr("Conectar a un dispositivo"); iconSource: Qt.resolvedUrl("../../icons/devices.svg")
            property bool armed: true
            onPressedChanged: if (pressed) armed = !popupGuard.closing
            toggle: true; active: bar.view === "devices"; activeInk: Theme.accent
            onClicked: if (armed) bar.toggleView("devices")
        }
        // Lit while a Jam is open, its panel folded or not.
        IconButton {
            glassLensEnabled: false
            objectName: "playerBarJam"
            visible: actions.jamFits
            text: Backend.Jam.active ? qsTr("Jam: %n persona(s)", "", Math.max(1, Backend.Jam.memberCount)) : qsTr("Jam")
            iconSource: Qt.resolvedUrl("../../icons/group.svg")
            toggle: true; active: bar.view === "jam" || Backend.Jam.active; activeInk: Theme.accent
            onClicked: bar.toggleView("jam")
        }
        IconButton {
            id: fxButton
            glassLensEnabled: false
            objectName: "playerBarEffects"
            readonly property bool wanted: typeof Backend.Player.setFxSpeed === "function"
            readonly property bool on: wanted && (Math.abs(Backend.Player.fxSpeed - 1) > 0.004 || Backend.Player.fxReverb > 0.004)
            visible: actions.fxFits
            text: qsTr("Efectos")
            iconSource: Qt.resolvedUrl("../../icons/graphic_eq.svg")
            toggle: true; active: bar.view === "effects" || on; activeInk: Theme.accent
            onClicked: bar.toggleView("effects")
        }
        // Mixear (crossfade) for what is playing: playlists and Tus me gusta only, and only when Velo's
        // own engine can mix (gapless on, no DJ). On the bar while it is on (or still focused after
        // turning it off from the keyboard); otherwise in «Más».
        IconButton {
            id: mixButton
            glassLensEnabled: false
            objectName: "playerBarMix"
            readonly property bool available: Backend.Player.mixAvailable && /^spotify:(playlist:|collection|user:[^:]+:collection)/.test(Backend.Player.contextUri)
            readonly property bool wanted: available
            visible: actions.mixFits
            text: qsTr("Mezclar")   // stable name: as a toggle the screen reader already announces on/off
            iconSource: Qt.resolvedUrl("../../icons/blend.svg")
            toggle: true
            active: Backend.Library.mixPlaying
            activeInk: Theme.accent
            onClicked: Backend.Library.toggleMixPlaying()
        }
        // E5b: the DJ, only while it is on (its line, «Cambia de onda»); the side bar starts it.
        DjButton { id: djButton; groupedGlass: true; visible: Backend.Player.djActive }
        VolumeButton { id: volumeButton; glassLensEnabled: false; objectName: "playerBarVolume" }
        IconButton {
            id: moreButton
            glassLensEnabled: false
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
            GlassLens {
                id: checkLens
                anchors.centerIn: moreMark
                width: moreMark.width
                height: moreMark.height
                visible: moreItem.toggle
                down: moreItem.down
                property real heldScale: Theme.g5.lens && down ? Theme.g5.checkScale : 1
                scale: Theme.g5.lens ? heldScale : 1
                Behavior on heldScale {
                    enabled: Theme.g5.lens
                    SpringAnimation { spring: Theme.g5.press.spring; damping: Theme.g5.press.damping; epsilon: Theme.g5.epsilon }
                }
                swell: false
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
            toggle: true; active: bar.view === "lyrics"; enabled: Backend.Player.hasSession
            onTriggered: bar.toggleLyrics()
        }
        MoreItem {
            objectName: "playerBarQueueItem"; shown: !actions.queueFits
            text: qsTr("Cola de reproducción"); glyph: Qt.resolvedUrl("../../icons/queue_music.svg")
            onTriggered: bar.toggleView("queue")
        }
        MoreItem {
            objectName: "playerBarDevicesItem"; shown: !actions.devicesFits
            text: qsTr("Conectar a un dispositivo"); glyph: Qt.resolvedUrl("../../icons/devices.svg")
            onTriggered: bar.toggleView("devices")
        }
        MoreItem {
            objectName: "playerBarJamItem"; shown: !actions.jamFits
            text: qsTr("Jam"); glyph: Qt.resolvedUrl("../../icons/group.svg")
            toggle: true; active: Backend.Jam.active
            onTriggered: bar.toggleView("jam")
        }
        MoreItem {
            objectName: "playerBarEffectsItem"; shown: fxButton.wanted && !actions.fxFits
            text: qsTr("Efectos"); glyph: Qt.resolvedUrl("../../icons/graphic_eq.svg")
            onTriggered: bar.toggleView("effects")
        }
        MoreItem {
            objectName: "playerBarShuffleItem"; shown: !transportButtons.roomy
            text: qsTr("Aleatorio"); glyph: Qt.resolvedUrl("../../icons/shuffle.svg")
            toggle: true; active: Backend.Player.shuffle; enabled: Backend.Player.canControl
            onTriggered: Backend.Player.toggleShuffle()
        }
        MoreItem {
            objectName: "playerBarRepeatItem"; shown: !transportButtons.roomy
            text: qsTr("Repetir"); glyph: Qt.resolvedUrl("../../icons/repeat.svg")
            toggle: true; active: Backend.Player.repeatMode > 0; enabled: Backend.Player.canControl
            onTriggered: Backend.Player.cycleRepeat()
        }
        MoreItem {
            objectName: "playerBarMixItem"; shown: mixButton.available && !actions.mixFits
            text: qsTr("Mezclar"); glyph: Qt.resolvedUrl("../../icons/blend.svg")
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
        Repeater {
            model: BarModes.modes
            MoreItem {
                required property string modelData
                objectName: "playerBarMoreViz" + BarModes.tag(modelData)
                radio: true
                text: BarModes.label(modelData)
                active: BarModes.known(bar.vizMode) === modelData
                onTriggered: bar.setVisualizer(modelData)
            }
        }
    }

    // ---- the island grown: one view at a time over the foot. The cover leaves its small place and
    // stands large beside the lyrics or the queue; its own animation is the island's.
    readonly property bool casts: shownView === "lyrics" || shownView === "queue"
    readonly property real cast: casts ? shownTall : 0
    Shortcut { sequence: "Escape"; enabled: bar.view !== "" && bar.visible; onActivated: bar.view = "" }
    Loader {
        id: stageLoader
        objectName: "islandView"
        active: bar.tall > 0.001 || bar.view !== ""
        width: bar.viewWidth
        height: bar.viewHeight
        x: (bar.width - width) / 2
        // Rises with the glass from the foot.
        y: Math.min(0, bar.height - bar.footHeight - bar.viewHeight) + Theme.px(24) * (1 - bar.shownTall)
        opacity: Math.max(0, (bar.shownTall - 0.35) / 0.65)
        enabled: bar.view !== ""
        sourceComponent: IslandView {
            kind: bar.shownView
            art: bar.casts
            onSheetRequested: { bar.view = ""; bar.queueRequested() }
            onOutputRequested: output.outputPopup.open()
            onNowPlayingRequested: { bar.view = ""; bar.nowPlayingRequested() }
            onClosed: bar.view = ""
        }
    }
    CoverPiece {
        id: bigCover
        visible: bar.cast > 0
        readonly property real t: bar.casts ? Math.max(0, bar.tall) : 0
        readonly property real side: Math.min(Theme.stage.islandCover, bar.viewHeight - Theme.px(120))
        readonly property real x0: Theme.stage.islandPad
        readonly property real y0: bar.height - bar.footHeight + foot.line - Theme.stage.islandArt / 2
        x: x0 + (Theme.px(28) - x0) * t
        y: y0 + (Theme.px(28) - y0) * t
        width: Theme.stage.islandArt + (side - Theme.stage.islandArt) * t
        height: width
        decode: Theme.stage.islandCover
        source: Backend.Player.coverUrl
        TapHandler { onTapped: { bar.view = ""; bar.nowPlayingRequested() } }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        mirror: 0
        glow: 0.5 * t
    }

    // V5: small accent particle burst over the heart on like (few particles, transform + opacity only).
    Item {
        id: likeBurst
        objectName: "playerBarLikeBurst"
        enabled: false
        parent: foot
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
                color: index % 2 === 0 ? Theme.accentFill : Theme.blendB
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
