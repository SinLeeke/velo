import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../mix"
import "../glass"
import "../flight"
import "../../nav"

FocusScope {
    id: row
    required property int index
    required property string uri
    required property string title
    required property string artist
    required property string album
    required property int durationMs
    required property string imageUrl
    required property bool liked
    required property string addedLabel
    property string playlistId: ""
    property bool ownPlaylist: false
    // M1: "Ir al artista / álbum" (roles from the tracks model when it provides them).
    required property string artistId
    required property string albumId
    // Optional JSON array of {id, name} for the multi-artist "Ir al artista" submenu.
    property string artistsJson: ""
    // Fixed "#" column width, measured once by the page (TextMetrics), identical for every row.
    property real numberWidth: Theme.space.xxxl
    // F3: column widths, computed once per page width by TrackListPage (0 hides a column).
    property real titleWidth: 0
    property bool narrowAnalysis: false
    property bool showAnalysis: false
    property int trackBpm: 0
    property string trackTone: ""
    property Item transitionControl: null
    property real transitionSpace: 0
    property real albumWidth: 0
    property real addedWidth: 0
    // P5c: play count column for Artist "Populares" (rolls up once on first appearance).
    property real playCount: -1
    property real playCountWidth: 0
    property bool countPlayOnce: false
    property real _playProgress: 1
    readonly property int displayedPlayCount: playCount < 0 ? -1 : Math.round(playCount * _playProgress)
    signal playCountStarted()
    // F4 "Ver como: Compacta": no artwork, title and artist on one line, shorter row.
    property bool compact: false
    // R4: the page's one TrackMenu, shared by all its rows (filled with this row's song when it
    // opens). A page that passes none gets one built on first use for this row only.
    property TrackMenu sharedMenu: null
    readonly property TrackMenu contextMenu: sharedMenu ? sharedMenu : (ownMenu.item as TrackMenu)
    signal addToPlaylistRequested(string uri)
    signal selected(int rowIndex)
    implicitHeight: (compact ? Theme.trackList.compactRow : Theme.size.trackRow) + transitionSpace
    activeFocusOnTab: true
    // Mouse focus keeps keyboard actions available without showing the focus ring.
    property bool mouseFocus: false
    Accessible.role: Accessible.ListItem
    Accessible.name: playCount >= 0
        ? qsTr("%1, %2, %3 reproducciones").arg(title).arg(artist).arg(Number(Math.round(playCount)).toLocaleString(Qt.locale(), "f", 0))
        : qsTr("%1, %2, %3").arg(title).arg(artist).arg(album)
    // Lists that are not Library.tracks (artist "Populares") pass their own play function.
    property var playAction: null
    property int keyboardCount: ListView.view ? ListView.view.count : 0
    // Rule 3: pulsar una canción se ve en la fila antes de oírse. `pending` (optimista) vale desde
    // que se pide reproducir hasta que cambia la canción del reproductor, falla, o pasan 6 s.
    property bool pending: false
    readonly property alias artItem: rowArt
    function play() {
        if (!playingHere) pending = true
        if (!compact && imageUrl !== "") SongFlight.launch(rowArt, imageUrl, uri, false)
        if (playAction) playAction(index); else Backend.Library.playIndex(index)
    }
    // El «#» y la carátula de búsqueda: reproducen, o alternan pausa si la fila ya suena.
    function playOrToggle() { if (playingHere) Backend.Player.playPause(); else play() }
    onPendingChanged: { if (pending) pendingGuard.restart(); else pendingGuard.stop() }
    SequentialAnimation {
        id: pendingGuard   // tope de seguridad sin Timer: si nunca llega nada, la fila vuelve
        PauseAnimation { duration: 6000 }
        ScriptAction { script: row.pending = false }
    }
    Connections {
        target: Backend.Player
        function onTrackUriChanged() { row.pending = false }
        function onError() { row.pending = false }
    }
    function focusFirst(reason) { mouseFocus = false; more.focus = false; forceActiveFocus(reason) }
    function focusMore() { more.forceActiveFocus(Qt.BacktabFocusReason) }
    function focusLast() {
        if (transitionControl) transitionControl.forceActiveFocus(Qt.BacktabFocusReason)
        else focusMore()
    }
    function openMenuAt(x, y) {
        if (!sharedMenu) ownMenu.active = true
        contextMenu.openFor(row, x, y)
    }
    function openMenu() {
        openMenuAt(more.x, more.y + more.height)
    }
    function syncPlayCount() {
        playCountRoll.stop()
        if (playCount < 0 || !visible) {
            _playProgress = 1
            return
        }
        if (!countPlayOnce) {
            _playProgress = 1
            return
        }
        playCountStarted()
        if (!Theme.p5b.move || Theme.p5c.countMs <= 0) {
            _playProgress = 1
            return
        }
        _playProgress = 0
        playCountDelay.duration = Math.min(Math.max(0, index), 4) * Theme.p5c.countStepMs
        playCountRoll.start()
    }
    onPlayCountChanged: syncPlayCount()
    onVisibleChanged: if (visible) syncPlayCount()
    Component.onCompleted: syncPlayCount()
    Connections {
        target: Theme.p5b
        function onMoveChanged() {
            if (!Theme.p5b.move && playCountRoll.running) {
                playCountRoll.stop()
                row._playProgress = 1
            }
        }
    }
    SequentialAnimation {
        id: playCountRoll
        PauseAnimation { id: playCountDelay }
        NumberAnimation {
            target: row
            property: "_playProgress"
            from: 0
            to: 1
            duration: Math.max(1, Theme.p5c.countMs)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.h1.easeOutQuint
        }
    }
    ListView.onPooled: { playCountRoll.stop(); _playProgress = 1; pending = false; if (contextMenu && contextMenu.row === row) contextMenu.close() }
    onActiveFocusChanged: {
        if (!activeFocus) mouseFocus = false
        if (activeFocus && ListView.view) {
            ListView.view.currentIndex = index
            ListView.view.positionViewAtIndex(index, ListView.Contain)
        }
    }
    // P1-3: Space on a focused row plays it; the window's Space shortcut (play/pause) must not
    // take the key first.
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space && event.modifiers === Qt.NoModifier) event.accepted = true }
    Keys.onSpacePressed: play()
    Keys.onReturnPressed: play()
    Keys.onEnterPressed: play()
    Keys.onMenuPressed: openMenu()
    Keys.onPressed: event => handleKey(event)
    function handleKey(event) {
        if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
            openMenu(); event.accepted = true
        } else if (ListView.view) {
            const backwards = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
            const forwards = event.key === Qt.Key_Tab && !backwards
            if (forwards && more.activeFocus && transitionControl) {
                transitionControl.forceActiveFocus(Qt.TabFocusReason)
                event.accepted = true
                return
            }
            if (forwards && !more.activeFocus) {
                more.forceActiveFocus(Qt.TabFocusReason)
                event.accepted = true
                return
            }
            if (backwards && more.activeFocus) {
                focusFirst(Qt.BacktabFocusReason)
                event.accepted = true
                return
            }
            // Let Tab visit the row's "…" first; at its edge create/reveal the next delegate.
            if ((forwards && more.activeFocus) || (backwards && !more.activeFocus)) {
                const next = index + (backwards ? -1 : 1)
                if (next >= 0 && next < keyboardCount) {
                    const view = ListView.view
                    view.currentIndex = next
                    view.positionViewAtIndex(next, ListView.Contain)
                    view.forceLayout()
                    const item = view.itemAtIndex(next) as TrackRow
                    if (item) {
                        if (backwards) item.focusLast()
                        else item.focusFirst(Qt.TabFocusReason)
                        event.accepted = true
                    }
                }
            }
        }
    }
    // Hover / focus surface fades (opacity only): in at `instant`, out at `fast`.
    readonly property bool surfaceShown: pointer.containsMouse || activeFocus
    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: row.transitionSpace
        radius: Theme.radius.md
        color: row.activeFocus ? Theme.selection : Theme.surface2
        opacity: row.surfaceShown ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, row.surfaceShown ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        border.width: row.activeFocus && !row.mouseFocus ? Theme.stroke.focus : 0
        border.color: Theme.focusRing
    }
    // Presión: solo color (sin escala: moverla desplazaría el texto en listas largas). Entra en
    // `instant`, sale en `fast`.
    Rectangle {
        objectName: "trackPressLayer"
        anchors.fill: parent
        anchors.bottomMargin: row.transitionSpace
        radius: Theme.radius.md
        color: Theme.surface3
        opacity: (pointer.pressed && (pointer.pressedButtons & Qt.LeftButton)) || numberHit.pressed ? 1 : 0
        Behavior on opacity {
            OpacityAnimator { duration: Math.max(1, (pointer.pressed && (pointer.pressedButtons & Qt.LeftButton)) || numberHit.pressed ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
    }
    // C7: the row of the song that is playing swaps its number for three accent bars. While the
    // visualizer runs they follow its bands (the screen clock, no timer of their own; only this
    // row reads them); otherwise they rest at fixed heights. Scale transforms only.
    readonly property bool playingHere: uri !== "" && uri === Backend.Player.trackUri
    // Suena o está pendiente de sonar: barras + título en acento.
    readonly property bool lit: playingHere || pending
    // Hover sobre una fila con «#»: el número se cambia por el ícono de reproducir/pausar.
    readonly property bool hoverPlay: pointer.containsMouse && numberWidth > 0
    // S9 (4b): only while this row can be seen. Under Now Playing the library is hidden (and the
    // Visualizer keeps publishing for the big band): `visible` is the effective visibility, so the
    // bars stop re-evaluating there too. Paused or minimized: not playing / not running.
    readonly property var levels: playingHere && visible && Backend.Player.isPlaying && Backend.Visualizer.running ? Backend.Visualizer.bands : null
    // Reused delegates: whatever an exit/remove transition left behind is reset here.
    ListView.onReused: { opacity = 1; syncPlayCount() }
    MouseArea {
        id: pointer
        anchors.fill: parent
        anchors.bottomMargin: row.transitionSpace
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                row.openMenuAt(mouse.x, mouse.y)
                return
            }
            row.mouseFocus = true
            row.forceActiveFocus(Qt.MouseFocusReason); row.selected(row.index)
        }
        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) row.play() }
    }
    Row {
        anchors.fill: parent
        anchors.topMargin: Theme.space.sm
        anchors.bottomMargin: Theme.space.sm + row.transitionSpace
        anchors.leftMargin: Theme.trackList.rowInset
        anchors.rightMargin: Theme.trackList.rowInset
        spacing: Theme.space.md
        Item {
            // 0 = no "#" column (search "Canciones"): hidden, so it takes no spacing either.
            visible: row.numberWidth > 0
            width: row.numberWidth
            height: number.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            LibraryLabel {
                id: number
                width: parent.width
                text: qsTr("%1").arg(row.index + 1)
                color: Theme.textTertiary
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideNone
                font.features: Theme.tabularFeatures
                opacity: row.lit || row.hoverPlay ? 0 : 1
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
            }
            Loader {   // created only in the lit row: the other delegates stay light
                active: row.lit
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                opacity: row.hoverPlay ? 0 : 1
                sourceComponent: nowBars
            }
            IconImage {
                id: playGlyph
                objectName: "trackPlayGlyph"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                source: row.playingHere && Backend.Player.isPlaying ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                color: row.lit ? Theme.accent : Theme.text
                opacity: row.hoverPlay ? 1 : 0
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
            }
            // Un clic sobre el «#» reproduce (o pausa si ya suena): sin doble clic.
            MouseArea {
                id: numberHit
                objectName: "trackNumberHit"
                anchors.fill: parent
                anchors.margins: -Theme.space.xs
                acceptedButtons: Qt.LeftButton
                onClicked: { row.mouseFocus = true; row.forceActiveFocus(Qt.MouseFocusReason); row.selected(row.index); row.playOrToggle() }
            }
        }
        Component {
            id: nowBars
            Row {
                id: bars
                height: Theme.icon.sm
                spacing: Theme.space.xxs
                // Entrada: opacidad y escala desde `dotFrom` (solo cambia una fila a la vez).
                ParallelAnimation {
                    running: true
                    NumberAnimation { target: bars; property: "opacity"; from: 0; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    NumberAnimation { target: barsScale; property: "xScale"; from: Theme.feel.dotFrom; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                transform: Scale { id: barsScale; origin.x: bars.width; origin.y: bars.height / 2 }
                Accessible.role: Accessible.StaticText
                Accessible.name: qsTr("Sonando ahora")
                Repeater {
                    model: Theme.feel.nowPlayingBands
                    Rectangle {
                        required property int index
                        required property int modelData
                        width: Theme.stroke.progress
                        height: Theme.icon.sm
                        radius: width / 2
                        color: Theme.accent
                        transform: Scale {
                            origin.y: Theme.icon.sm
                            yScale: row.levels ? Math.max(Theme.feel.nowPlayingFloor, Math.min(1, row.levels[modelData] || 0))
                                               : Theme.feel.nowPlayingRest[index]
                        }
                    }
                }
            }
        }
        MixCover {
            id: rowArt
            objectName: "trackRowArt"
            visible: !row.compact
            width: Theme.trackList.rowArt
            height: width
            anchors.verticalCenter: parent.verticalCenter
            source: row.compact ? "" : row.imageUrl
            GlassLens {
                anchors.fill: parent
                visible: rowArt.source.toString() !== ""
                radius: rowArt.cornerRadius
                image: rowArt.source.toString()
                imageSize: Qt.size(rowArt.decodeSize(width), rowArt.decodeSize(height))
                swell: false
                refraction: Theme.g5.coverRefraction
                hot: pointer.containsMouse
                down: pointer.pressed
            }
            // Búsqueda (sin «#»): al pasar el puntero la carátula muestra reproducir/pausar.
            Rectangle {
                objectName: "trackArtPlay"
                anchors.fill: parent
                radius: Theme.radius.md
                color: Theme.scrim
                opacity: pointer.containsMouse && row.numberWidth === 0 ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                IconImage {
                    anchors.centerIn: parent
                    source: row.playingHere && Backend.Player.isPlaying ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                    sourceSize: Qt.size(Theme.icon.md, Theme.icon.md)
                    color: Theme.accent
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onClicked: { row.mouseFocus = true; row.forceActiveFocus(Qt.MouseFocusReason); row.selected(row.index); row.playOrToggle() }
                }
            }
        }
        Column {
            visible: !row.compact
            width: row.titleWidth
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.xxs
            // Título en acento al sonar: dos etiquetas con opacidad cruzada (el color no se anima).
            Item {
                width: parent.width
                height: titleBase.implicitHeight
                LibraryLabel { id: titleBase; width: parent.width; text: row.title; font.weight: Theme.type.medium; opacity: 1 - titleLit.opacity }
                LibraryLabel {
                    id: titleLit
                    objectName: "trackTitleLit"
                    width: parent.width; text: row.title; font.weight: Theme.type.medium; color: Theme.accent
                    opacity: row.lit ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    }
                }
            }
            LibraryLabel { width: parent.width; text: row.artist; color: Theme.textSecondary; font.pixelSize: Theme.type.caption }
        }
        Row {
            visible: row.compact
            width: row.titleWidth
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.sm
            LibraryLabel {
                id: compactTitle
                width: Math.min(implicitWidth, parent.width * Theme.trackList.compactTitleShare)
                anchors.baseline: compactArtist.baseline
                text: row.title
                font.weight: Theme.type.medium
                color: row.lit ? Theme.accent : Theme.text
            }
            LibraryLabel {
                id: compactArtist
                width: parent.width - compactTitle.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: row.artist
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
            }
        }
        LibraryLabel {
            visible: row.showAnalysis
            width: Theme.m3c.bpmWidth
            anchors.verticalCenter: parent.verticalCenter
            text: row.trackBpm > 0 ? row.trackBpm : "—"
            font.features: Theme.tabularFeatures
            color: Theme.textSecondary
        }
        CamelotBadge {
            visible: row.showAnalysis
            width: Theme.m3c.toneWidth
            anchors.verticalCenter: parent.verticalCenter
            tone: row.trackTone
        }
        LibraryLabel {
            id: playCountLabel
            objectName: "trackPlayCount"
            width: row.playCountWidth
            visible: width > 0 && row.playCount >= 0
            anchors.verticalCenter: parent.verticalCenter
            text: row.displayedPlayCount >= 0 ? Number(row.displayedPlayCount).toLocaleString(Qt.locale(), "f", 0) : ""
            color: Theme.textSecondary
            font.pixelSize: Theme.type.caption
            font.features: Theme.tabularFeatures
            horizontalAlignment: Text.AlignRight
        }
        LibraryLabel {
            id: albumLabel
            width: row.albumWidth
            visible: width > 0
            anchors.verticalCenter: parent.verticalCenter
            text: row.album
            color: Theme.textSecondary
            font.pixelSize: Theme.type.caption
        }
        LibraryLabel {
            width: row.addedWidth
            visible: width > 0
            anchors.verticalCenter: parent.verticalCenter
            text: row.addedLabel
            color: Theme.textSecondary
            font.pixelSize: Theme.type.caption
        }
        // P2-4: the heart saves / removes the song (Actions.setSaved). A saved song always shows
        // the filled accent heart; the empty one appears only while the row is hovered or
        // focused (opacity, no relayout). Mouse only: the row's menu has the same action for
        // the keyboard, so the row keeps two Tab stops (row and "…").
        Item {
            visible: !row.narrowAnalysis
            width: Theme.icon.sm
            height: Theme.size.iconButton
            anchors.verticalCenter: parent.verticalCenter
            IconButton {
                id: likeButton
                objectName: "trackLikeButton"
                anchors.centerIn: parent
                focusPolicy: Qt.NoFocus
                text: row.liked ? qsTr("Quitar de Tus me gusta") : qsTr("Guardar en Tus me gusta")
                iconSource: row.liked ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : Qt.resolvedUrl("../../icons/favorite.svg")
                iconSize: Theme.icon.sm
                ink: Theme.textSecondary
                active: row.liked
                Accessible.checkable: true
                activeFill: Theme.library.clearPaint
                activeInk: Theme.accent
                opacity: row.liked || row.surfaceShown || hovered ? 1 : 0
                Behavior on opacity {
                    OpacityAnimator { duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                onClicked: Backend.Actions.setSaved(row.uri, !row.liked)
            }
        }
        LibraryLabel {
            id: duration
            visible: !row.narrowAnalysis
            width: Theme.trackList.durationWidth
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("%1:%2").arg(Math.floor(row.durationMs / 60000)).arg(("0" + Math.floor(row.durationMs / 1000) % 60).slice(-2))
            color: Theme.textSecondary
            font.pixelSize: Theme.type.caption
            font.features: Theme.tabularFeatures
            horizontalAlignment: Text.AlignRight
        }
        IconButton {
            id: more
            objectName: "trackMoreButton"
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Opciones de %1").arg(row.title)
            iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
            Keys.onPressed: event => row.handleKey(event)
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: row.openMenu()
        }
    }
    // Fallback menu (pages that pass no sharedMenu): built on first use, for this row only.
    Loader {
        id: ownMenu
        active: false
        sourceComponent: TrackMenu {}
    }
    Connections {
        target: Backend.Actions
        function onSavedChanged(uri, saved) {
            if (uri !== row.uri)
                return
            if (saved && !row.liked)
                likeButton.pop()
            row.liked = saved
        }
    }
}
