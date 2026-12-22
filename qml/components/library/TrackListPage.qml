import QtQuick
import QtQml.Models
import QtQuick.Shapes
import "../mix/recipes.js" as Recipes
import "../motion"
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../mix"
import "../skeleton"

Item {
    id: page
    property string playlistId: ""
    property bool ownPlaylist: false
    property bool searchResults: false
    property alias listView: tracks
    readonly property alias sortMenu: sortMenu
    signal addToPlaylistRequested(string uri)
    // U4: the owner's name in a playlist header opens their profile (Library.currentOwnerId).
    signal profileRequested(string userId)
    readonly property bool ownerLinked: kind === "playlist" && !searchResults
        && Backend.Library.currentOwnerId !== "" && Backend.Library.currentSubtitle !== ""
    // R4: the route that opened this page ("playlist", "album", "liked"; Library.qml passes
    // root.pageKind). Until it does, the kind Rust reports stands in for it.
    property string routeKind: ""
    readonly property string listKind: routeKind !== "" ? routeKind : kind
    // Mixear va en playlists y en «Tus me gusta»; en álbumes no (Spotify tampoco lo ofrece).
    readonly property bool mixable: (listKind === "playlist" || listKind === "liked") && !searchResults
    // M2: per-pair transitions are saved per playlist id, so «Tus me gusta» and albums have none.
    readonly property bool transitionsEditable: listKind === "playlist" && playlistId !== "" && !searchResults
        && Backend.Library.currentListable
    readonly property var window: page.Window.window
    // P5c: "DJ de esta playlist" (Q1: seeded radio + voice announcement from this playlist).
    readonly property bool playlistDjVisible: listKind === "playlist" && playlistId !== "" && !searchResults
        && Backend.Player.djAvailable && typeof Backend.Actions.startDjForPlaylist === "function"
    property string djRequestedPlaylistId: ""
    readonly property bool djPlaylistSearching: playlistDjVisible
        && djRequestedPlaylistId === playlistId && Backend.Actions.djRequestState === "buscando"
    readonly property bool djPlaylistActive: playlistDjVisible
        && Backend.Actions.djRequestState === "sonando"
        && (djRequestedPlaylistId === playlistId
            || (Backend.Actions.djRequestLabel !== "" && Backend.Actions.djRequestLabel === Backend.Library.currentTitle))
    readonly property string kindLabel: listKind === "album" ? qsTr("Álbum") : listKind === "playlist" || listKind === "liked" ? qsTr("Playlist") : ""
    // Spotify URI of the open list, for its "…" menu and the save button ("" for «Tus me gusta»).
    readonly property string listUri: playlistId === "" ? ""
        : listKind === "playlist" ? "spotify:playlist:" + playlistId
        : listKind === "album" ? "spotify:album:" + playlistId : ""
    // Album / someone else's playlist in the library: -1 asking Spotify, 0 no, 1 yes (kept here
    // so a card menu inspecting another URI through Actions does not flip the button).
    property int saved: -1
    property bool initialized: false
    readonly property bool canSave: listUri !== "" && !ownPlaylist && !searchResults
    function refreshSaved() {
        saved = -1
        if (canSave) Backend.Actions.inspectSaved(listUri)
    }
    onListUriChanged: if (initialized) refreshSaved()
    Component.onCompleted: { initialized = true; refreshSaved() }
    Connections {
        target: Backend.Actions
        function onInspectedSavedChanged() {
            if (Backend.Actions.inspectedUri === page.listUri && Backend.Actions.inspectedSaved >= 0)
                page.saved = Backend.Actions.inspectedSaved
        }
        function onSavedChanged(uri, saved) { if (uri === page.listUri) page.saved = saved ? 1 : 0 }
        function onDjRequestStateChanged() {
            const st = Backend.Actions.djRequestState
            if (st === "" || st === "error" || st === "sin_resultados")
                page.djRequestedPlaylistId = ""
        }
    }
    // R4 (P1-1): a failed load is not an empty list. Library.loadError carries Rust's message;
    // "Reintentar" asks for the next page again, or reopens the list when nothing came.
    property string localLoadError: ""
    readonly property string loadError: searchResults ? Backend.Library.searchError
        : ("loadError" in Backend.Library && Backend.Library.loadError !== "" ? Backend.Library.loadError : localLoadError)
    readonly property bool failed: loadError !== "" && !Backend.Library.loading
    readonly property bool firstLoad: Backend.Library.loading && tracks.count === 0
    // F1: rows that replace the loading skeleton fade in where its plates stood (same height,
    // inset and columns). Armed while the skeleton shows; the first reveal disarms it.
    property bool revealRows: false
    onFirstLoadChanged: if (firstLoad) revealRows = true
    function reload() {
        localLoadError = ""
        if (tracks.count > 0) { requestedAtCount = tracks.count; Backend.Library.fetchMore(); return }
        requestedAtCount = -1
        if (listKind === "liked") Backend.Library.openLiked()
        else if (listKind === "album" && playlistId !== "") Backend.Library.openAlbum(playlistId)
        else if (listKind === "playlist" && playlistId !== "") Backend.Library.openPlaylist(playlistId)
        else if (searchResults && Backend.Library.searchQuery !== "") Backend.Library.search(Backend.Library.searchQuery)
    }
    // R4 (P1-6): one song menu for every row of this list (a row fills it when it opens it).
    TrackMenu { id: sharedTrackMenu }
    readonly property alias trackMenu: sharedTrackMenu
    Loader {
        id: listMenu
        active: false
        sourceComponent: MediaMenu { uri: page.listUri; owned: page.ownPlaylist; mediaTitle: Backend.Library.currentTitle }
    }
    readonly property bool mixingList: transitionsEditable && Backend.Library.mixCurrent
    readonly property bool editing: mixEditor.item !== null && mixEditor.item.opened
    property int recipeRevision: 0
    property int orderRevision: 0
    property int editingIndex: -1
    DelegateModel { id: lookup; model: page.mixingList ? Backend.Library.tracks : null; delegate: Item {} }
    function neighbor(index) {
        if (!mixingList || index < 0 || index >= lookup.items.count) return null
        return lookup.items.get(index).model
    }
    function snapshot(row) {
        return { uri:row.uri, title:row.title, artist:row.artist, imageUrl:row.imageUrl, durationMs:row.durationMs }
    }
    function focusPair(index) {
        if (index < 0 || index >= tracks.count - 1) return
        tracks.currentIndex = index
        tracks.positionViewAtIndex(index,ListView.Contain)
        tracks.forceLayout()
        const row = tracks.itemAtIndex(index)
        if (row && row.transitionControl) row.transitionControl.forceActiveFocus(Qt.TabFocusReason)
    }
    function closeEditor() { if (editing) mixEditor.item.close() }
    function orderChanged() { ++orderRevision; editingIndex = -1; closeEditor() }
    Connections {
        target: page.mixingList ? Backend.Library.tracks : null
        function onModelReset() { page.orderChanged() }
        function onRowsMoved() { page.orderChanged() }
        function onRowsRemoved() { page.orderChanged() }
        function onRowsInserted(parent, first, last) {
            if (page.editing && first <= page.editingIndex + 1) page.orderChanged()
            else ++page.orderRevision
        }
        function onLayoutChanged() { page.orderChanged() }
    }
    Loader {
        id: mixEditor
        z: 4
        anchors.fill: parent
        active: false
        // The host supplies the page geometry without resizing the editor itself.
        sourceComponent: Item {
            readonly property alias opened: editor.opened
            function close() { editor.close() }
            function editPair(list,a,b) { editor.editPair(list,a,b) }
            MixEditor {
                id: editor
                onDismissed: {
                    if (page.mixingList && page.visible) page.focusPair(page.editingIndex)
                    page.editingIndex = -1
                }
            }
        }
    }
    onPlaylistIdChanged: closeEditor()
    onVisibleChanged: if (!visible) closeEditor()
    onMixingListChanged: {
        if (mixingList) Backend.Library.requestAnalysis()
        else closeEditor()
    }
    function openListMenu(anchor) {
        listMenu.active = true
        const menu = listMenu.item as MediaMenu
        menu.popup(anchor, 0, anchor.height)
    }
    property int requestedAtCount: -1
    // "#" column: one width for every row, measured here (not per delegate) for the digits of
    // the longest index of this list, in tabular figures, so titles align across the rows. It
    // changes only when the count crosses a power of ten (U4: a fixed 5 digits pushed the rows
    // right of the header art).
    readonly property int numberDigits: String(Math.max(1, tracks.count, Backend.Library.currentTrackCount)).length
    readonly property string numberSample: "0".repeat(numberDigits)
    readonly property real numberWidth: Math.ceil(numberMetrics.advanceWidth)
    // F3 columns. Widths are derived once per page width (window resize, queue docked), never
    // per frame; a hidden column is width 0. Fecha hides first, then Álbum.
    readonly property string kind: Backend.Library.currentKind
    readonly property bool datedList: kind === "playlist" || kind === "liked"
    // F4 / S9: "Ver como: Compacta". Playlists and "Tus me gusta": Library.compactView (starts from
    // Settings.compactTracks; Library.setCompact keeps a per-list override for the session).
    // Other track lists (album, results) follow Settings.compactTracks.
    readonly property bool compact: datedList ? Backend.Library.compactView : Backend.Settings.compactTracks === true
    // F4: list tools (search in the list, "Clasificar por", "Ver como").
    readonly property bool listTools: datedList && Backend.Library.currentListable && !searchResults
    property bool searchOpen: false
    readonly property real rowWidth: tracks.width - Theme.space.sm
    readonly property real artWidth: compact ? 0 : Theme.trackList.rowArt
    readonly property bool narrowMix: mixingList && rowWidth < Theme.px(480)
    readonly property bool showAlbum: kind !== "album" && rowWidth >= Theme.trackList.albumMinRowWidth
    readonly property bool showAdded: datedList && rowWidth >= Theme.trackList.addedMinRowWidth
    readonly property real addedWidth: showAdded ? Theme.trackList.addedWidth : 0
    readonly property real flexWidth: rowWidth - 2 * Theme.trackList.rowInset - numberWidth
        - (compact ? 0 : artWidth + Theme.space.md) - (showAdded ? addedWidth + Theme.space.md : 0)
        - (mixingList ? Theme.m3c.bpmWidth + Theme.m3c.toneWidth + 2 * Theme.space.md : 0)
        + (narrowMix ? Theme.trackList.durationWidth + Theme.icon.sm + 2 * Theme.space.md : 0)
        - Theme.trackList.trailingWidth - 4 * Theme.space.md
    readonly property real albumWidth: showAlbum ? Math.round(flexWidth * Theme.trackList.albumShare) : 0
    readonly property real titleWidth: Math.max(0, flexWidth - (showAlbum ? albumWidth + Theme.space.md : 0))
    // F3 header line: "Juan · 48 canciones, 2 h 31 min" ("más de …" while pages are missing).
    function durationText(ms) {
        const hours = Math.floor(ms / 3600000), minutes = Math.floor(ms % 3600000 / 60000)
        return hours > 0 ? qsTr("%1 h %2 min").arg(hours).arg(minutes) : qsTr("%1 min").arg(minutes)
    }
    readonly property string summary: {
        const subtitle = ownerLinked ? "" : Backend.Library.currentSubtitle
        if (!datedList) return subtitle
        const parts = subtitle !== "" ? [subtitle] : []
        const count = Backend.Library.currentTrackCount
        if (count > 0) {
            let text = count === 1 ? qsTr("1 canción") : qsTr("%1 canciones").arg(Number(count).toLocaleString(Qt.locale(), "f", 0))
            const ms = Backend.Library.currentDurationMs
            if (ms > 0)
                text = Backend.Library.currentDurationExact ? qsTr("%1, %2").arg(text).arg(durationText(ms))
                                                            : qsTr("%1, más de %2").arg(text).arg(durationText(ms))
            parts.push(text)
        }
        return parts.join(qsTr(" · "))
    }
    TextMetrics {
        id: numberMetrics
        text: page.numberSample
        font.family: Theme.family
        font.pixelSize: Theme.type.body
        font.features: Theme.tabularFeatures
    }

    component ListMeta: Row {
        width: parent ? parent.width : 0
        LibraryLabel {
            id: ownerLink
            objectName: parent && parent.visible ? "listOwnerLink" : ""
            visible: page.ownerLinked
            width: Math.min(implicitWidth, parent.width / 2)
            text: Backend.Library.currentSubtitle
            font.weight: Theme.type.semibold
            font.underline: ownerArea.containsMouse || activeFocus
            activeFocusOnTab: visible
            Accessible.role: Accessible.Link
            Accessible.name: qsTr("Ver el perfil de %1").arg(text)
            Accessible.onPressAction: page.profileRequested(Backend.Library.currentOwnerId)
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            Keys.onReturnPressed: page.profileRequested(Backend.Library.currentOwnerId)
            Keys.onSpacePressed: page.profileRequested(Backend.Library.currentOwnerId)
            // P3-7: a visible focus ring around the link, not only the underline.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Theme.space.xxs
                visible: ownerLink.activeFocus
                radius: Theme.radius.xs
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
            MouseArea {
                id: ownerArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.profileRequested(Backend.Library.currentOwnerId)
            }
        }
        LibraryLabel {
            objectName: parent && parent.visible ? "listSummary" : ""
            width: parent.width - (ownerLink.visible ? ownerLink.width : 0)
            text: page.ownerLinked && page.summary !== "" ? qsTr(" · %1").arg(page.summary) : page.summary
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }

    function resetResults() {
        requestedAtCount = -1
        tracks.currentIndex = -1
        tracks.positionViewAtBeginning()
    }
    function fetchNearEnd() {
        if (visible && !failed && Backend.Library.currentListable && Backend.Library.hasMore && !Backend.Library.loading
                && tracks.contentY - tracks.originY + tracks.height >= tracks.contentHeight - Theme.size.trackRow * 4
                && requestedAtCount !== tracks.count) {
            requestedAtCount = tracks.count
            Backend.Library.fetchMore()
        }
    }
    SortMenu { id: sortMenu; objectName: "sortMenu" }
    function openSortMenu(anchor) { sortMenu.popup(anchor, anchor.width - sortMenu.width, anchor.height) }
    Connections {
        target: Backend.Library
        function onCurrentKindChanged() { page.localLoadError = ""; page.resetResults() }
        // A new view of the list: show it from the top.
        function onSortKeyChanged() { page.resetResults() }
        function onSortDescendingChanged() { page.resetResults() }
        function onLoadingChanged() {
            if (Backend.Library.loading) page.localLoadError = ""
            else Qt.callLater(page.fetchNearEnd)
        }
    }
    Connections {
        target: Backend.Player
        function onTransitionsChanged(id) { if (id === page.playlistId) ++page.recipeRevision }
        function onContextUriChanged() { if (Backend.Player.contextUri !== "") page.djRequestedPlaylistId = "" }
        function onError(message) {
            if (page.visible && Backend.Library.loading && !page.searchResults) page.localLoadError = message
        }
    }
    ListView {
        id: tracks
        SmoothWheel { parent: tracks }
        objectName: "libraryTracks"
        anchors.fill: parent
        anchors.rightMargin: page.editing && page.width >= Theme.px(960) ? Theme.m3c.panelWidth : 0
        clip: true
        reuseItems: true
        model: Backend.Library.currentListable ? Backend.Library.tracks : null
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LibraryScrollBar {}
        // C7: a removed song fades out (fast, easeIn) and the rows below close the gap (y of the
        // delegates, fast, easeOut; no relayout). Only granular model changes animate; a reload
        // does not. NumberAnimation, not Y/OpacityAnimator: in view transitions the Animators
        // did not pick up the transition's from/to (checked in a frame-by-frame probe).
        // TrackRow resets its opacity when the pooled delegate is reused.
        populate: Transition {
            enabled: page.revealRows && Theme.skeleton.reveal > 0
            SequentialAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.skeleton.reveal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                ScriptAction { script: page.revealRows = false }
            }
        }
        add: Transition {
            enabled: page.revealRows && Theme.skeleton.reveal > 0
            SequentialAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.skeleton.reveal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                ScriptAction { script: page.revealRows = false }
            }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeIn }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        onContentYChanged: page.fetchNearEnd()
        onCountChanged: Qt.callLater(page.fetchNearEnd)
        onHeightChanged: Qt.callLater(page.fetchNearEnd)
        keyNavigationEnabled: true
        header: Column {
            readonly property real pinAt: panel.pad + hero.height
            width: tracks.width - Theme.space.sm
            spacing: Theme.space.md
            // One panel holds what the list is (cover, title), what you can do with it (one row of
            // buttons) and its genres, over a wash of the cover's own colours; the songs start
            // right under it. Search results keep only the buttons, on the bare page.
            Item {
                id: panel
                readonly property real pad: page.searchResults ? 0 : Theme.space.lg
                width: parent.width
                height: panelColumn.height + 2 * pad
                HeroWash {
                    anchors.fill: parent
                    visible: !page.searchResults
                    artSource: page.listKind === "liked" ? "" : Backend.Library.currentImageUrl
                }
                Column {
                    id: panelColumn
                    x: panel.pad; y: panel.pad
                    width: parent.width - 2 * panel.pad
                    spacing: Theme.space.lg
                    Item {
                        id: hero
                        visible: !page.searchResults
                        width: parent.width
                        height: header.height
                        readonly property real collapseProgress: Math.max(0, Math.min(1, (tracks.contentY - tracks.originY) / Math.max(1, height)))
                        LibraryPageHeader {
                            id: header
                            width: parent.width
                            opacity: Theme.p5b.foreground ? 1 - 0.55 * hero.collapseProgress : 1
                            transform: Translate { y: Theme.p5b.move ? hero.collapseProgress * Theme.p5c.heroScrollDrift : 0 }
                            kindLabel: page.kindLabel
                            title: Backend.Library.currentTitle
                            titleObjectName: visible ? "listTitle" : ""
                            artSource: visible ? Backend.Library.currentImageUrl : ""
                            likedArt: page.listKind === "liked"
                            meta: [ListMeta {}]
                        }
                    }
                    // One row at every width: labels fold to their glyph, from the last to the first,
                    // when the row runs out of room. Only a page too narrow even for the glyphs drops
                    // the search and sort tools to a second line.
                    Item {
                        id: actions
                        width: parent.width
                        readonly property real gap: Theme.space.sm
                        readonly property real unit: Theme.pill.height + gap
                        readonly property real foldedRun: playButton.width + gap + unit
                            + (page.mixable ? unit : 0) + (page.playlistDjVisible ? unit : 0)
                            + (page.canSave ? unit : 0) + (listMore.visible ? unit : 0)
                        readonly property real toolsFolded: !page.listTools ? 0
                            : filtering ? Theme.size.coverMin / 2 + unit + Theme.space.md : 2 * unit + Theme.space.sm
                        readonly property bool stacked: page.listTools && width < foldedRun + toolsFolded
                        readonly property bool filtering: page.listTools && filterField.visible
                        readonly property real room: filtering ? -1 : width - foldedRun - (stacked ? 0 : toolsFolded)
                        readonly property real shuffleRoom: shuffleButton.labelRoom
                        readonly property real mixRoom: page.mixable ? mixWords.implicitWidth + Theme.space.lg : 0
                        readonly property real djRoom: page.playlistDjVisible ? playlistDjButton.labelRoom : 0
                        readonly property bool shuffleLabel: room >= shuffleRoom
                        readonly property bool mixLabel: room >= shuffleRoom + mixRoom
                        readonly property bool djLabel: room >= shuffleRoom + mixRoom + djRoom
                        readonly property bool sortLabel: room >= shuffleRoom + mixRoom + djRoom + sortButton.labelRoom
                        height: playButton.height + (stacked ? Theme.pill.height + Theme.space.sm : 0)
                        Row {
                            id: playButtons
                            height: playButton.height
                            spacing: actions.gap
                            MixPlayButton {
                                id: playButton; objectName: "playCurrentButton"
                                size: panel.width < Theme.library.heroCompactWidth ? "md" : "lg"
                                contextUri: page.listKind === "liked" ? "spotify:collection" : page.listUri
                            }
                            // v0.9.2 (user: "un botón de reproducir aleatorio además del normal"): replaces
                            // the M2 shuffle switch. Every press loads the list again with shuffle on, so
                            // the engine draws a new order each time.
                            LibraryButton {
                                id: shuffleButton; objectName: "shufflePlayButton"
                                variant: "secondary"
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: Theme.pill.height
                                iconOnly: !actions.shuffleLabel
                                text: qsTr("Aleatorio")
                                iconSource: Qt.resolvedUrl("../../icons/shuffle.svg")
                                enabled: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
                                onClicked: Backend.Library.shuffleCurrent()
                            }
                            // v0.9.5 Mixear: crossfade between this playlist's songs. A toggle; it needs
                            // gapless playback in Velo's own engine, otherwise it stays disabled.
                            IconButton {
                                id: mixButton; objectName: "mixButton"
                                visible: page.mixable
                                anchors.verticalCenter: parent.verticalCenter
                                width: actions.mixLabel ? mixWords.implicitWidth + Theme.pill.height + Theme.space.lg : Theme.pill.height
                                height: Theme.pill.height
                                enabled: Backend.Player.mixAvailable
                                opacity: enabled ? 1 : Theme.library.disabledOpacity
                                text: !enabled ? qsTr("Requiere reproducción sin pausas")
                                    : active ? qsTr("Desactivar Mixear") : qsTr("Activar Mixear")
                                toggle: true
                                active: Backend.Library.mixCurrent
                                hoverFill: Theme.library.clearPaint
                                activeFill: Theme.library.clearPaint
                                readonly property color lineInk: active ? Theme.blendInk : Theme.blendText
                                onClicked: Backend.Library.toggleMixCurrent()
                                PillFrame {
                                    z: -2
                                    anchors.fill: parent
                                    selected: mixButton.active
                                    hot: mixButton.enabled && mixButton.hovered
                                }
                                contentItem: Item {
                                    Shape {
                                        id: waves
                                        width: 22; height: 20
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: (Theme.pill.height - width) / 2 + (actions.mixLabel ? Theme.space.xs : 0)
                                        property real phase: mixButton.active ? 1 : 0
                                        Behavior on phase { NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutCubic } }
                                        ShapePath {
                                            strokeWidth: 2; strokeColor: mixButton.lineInk
                                            fillColor: "transparent"; startX: 0; startY: 5
                                            PathCubic { control1X: 9; control1Y: 5; control2X: 12; control2Y: 4 + 12 * waves.phase; x: 22; y: 4 + 12 * waves.phase }
                                        }
                                        ShapePath {
                                            strokeWidth: 2; strokeColor: mixButton.lineInk
                                            fillColor: "transparent"; startX: 0; startY: 16
                                            PathCubic { control1X: 9; control1Y: 16; control2X: 12; control2Y: 16 - 12 * waves.phase; x: 22; y: 16 - 12 * waves.phase }
                                        }
                                    }
                                    LibraryLabel {
                                        id: mixWords
                                        x: Theme.pill.height + Theme.space.xs
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: actions.mixLabel
                                        text: qsTr("Mezclar"); color: mixButton.active ? Theme.blendInk : Theme.text
                                        font.weight: Theme.type.semibold
                                    }
                                }
                            }
                            // P5c: "DJ de esta playlist" — starts radio + voice announcement seeded from
                            // this playlist's tracks; mini-halo breathes only while active and playing.
                            LibraryButton {
                                id: playlistDjButton
                                objectName: "playlistDjButton"
                                visible: page.playlistDjVisible
                                variant: "secondary"
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: Theme.pill.height
                                iconOnly: !actions.djLabel
                                readonly property bool active: page.djPlaylistActive
                                selected: active
                                busy: page.djPlaylistSearching
                                text: qsTr("DJ de esta playlist")
                                iconSource: active ? Qt.resolvedUrl("../../icons/record_voice_over_fill.svg")
                                                   : Qt.resolvedUrl("../../icons/record_voice_over.svg")
                                enabled: !busy && (Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium))
                                Accessible.checkable: true
                                Accessible.checked: active
                                onClicked: {
                                    page.djRequestedPlaylistId = page.playlistId
                                    Backend.Actions.startDjForPlaylist(page.playlistId)
                                }
                                Item {
                                    id: playlistDjHalo
                                    objectName: "playlistDjHalo"
                                    z: -1
                                    anchors.fill: parent
                                    anchors.margins: -Theme.p5c.djHaloInset
                                    Accessible.ignored: true
                                    readonly property bool breathing: playlistDjButton.active && playlistDjButton.visible
                                        && Backend.Player.isPlaying && Theme.effectsAllowed && Theme.windowFocused && Theme.dj.pulse > 0
                                        && (!page.window || (page.window.visibility !== Window.Minimized && page.window.visibility !== Window.Hidden
                                            && page.window.active))
                                    opacity: playlistDjButton.active ? 1 : 0
                                    visible: opacity > 0
                                    Behavior on opacity {
                                        enabled: Theme.interactionAllowed && !Theme.performanceMode
                                        NumberAnimation { duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                    }
                                    Rectangle {
                                        id: djHaloRing
                                        anchors.fill: parent
                                        radius: height / 2
                                        color: Theme.accent
                                        opacity: Theme.dj.haloRest
                                    }
                                    SequentialAnimation {
                                        id: djHaloBreath
                                        running: playlistDjHalo.breathing
                                        loops: Animation.Infinite
                                        ParallelAnimation {
                                            ScaleAnimator { target: djHaloRing; from: 1; to: Theme.p5c.djHaloScale; duration: Math.max(1, Theme.dj.pulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                                            OpacityAnimator { target: djHaloRing; from: Theme.dj.haloRest; to: Theme.dj.haloPeak; duration: Math.max(1, Theme.dj.pulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                                        }
                                        ParallelAnimation {
                                            ScaleAnimator { target: djHaloRing; from: Theme.p5c.djHaloScale; to: 1; duration: Math.max(1, Theme.dj.pulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                                            OpacityAnimator { target: djHaloRing; from: Theme.dj.haloPeak; to: Theme.dj.haloRest; duration: Math.max(1, Theme.dj.pulse); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                                        }
                                        onRunningChanged: if (!running) Qt.callLater(playlistDjHalo.settle)
                                    }
                                    function settle() {
                                        if (djHaloBreath.running) return
                                        djHaloRing.scale = 1
                                        djHaloRing.opacity = Theme.dj.haloRest
                                    }
                                }
                            }
                            // R4 (P2-2): save the album / someone else's playlist, and the list's own menu
                            // (queue, radio, link), as on the artist page.
                            LibraryButton {
                                objectName: "listSaveButton"
                                visible: page.canSave
                                variant: "secondary"; iconOnly: true
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: Theme.pill.height
                                text: page.saved === 1 ? qsTr("Quitar de tu biblioteca") : qsTr("Guardar en tu biblioteca")
                                iconSource: page.saved === 1 ? Qt.resolvedUrl("../../icons/check.svg") : Qt.resolvedUrl("../../icons/add.svg")
                                selected: page.saved === 1
                                Accessible.checkable: true
                                Accessible.checked: page.saved === 1
                                // Unknown state (still asking Spotify): disabled rather than guessing.
                                enabled: page.saved >= 0
                                onClicked: Backend.Actions.setSaved(page.listUri, page.saved !== 1)
                            }
                            LibraryButton {
                                id: listMore
                                objectName: "listMoreButton"
                                visible: page.listUri !== "" && !page.searchResults
                                variant: "secondary"; iconOnly: true
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: Theme.pill.height
                                text: qsTr("Más opciones de %1").arg(Backend.Library.currentTitle)
                                iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
                                onClicked: page.openListMenu(listMore)
                            }
                        }
                        Row {
                            id: tools
                            visible: page.listTools
                            anchors.right: parent.right
                            y: actions.stacked ? parent.height - height : (playButton.height - height) / 2
                            height: Theme.pill.height
                            spacing: Theme.space.sm
                            LibraryField {
                                id: filterField
                                objectName: "playlistFilterField"
                                visible: page.searchOpen || Backend.Library.filterQuery !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                height: Theme.pill.height
                                width: Math.max(Theme.size.coverMin / 2, Math.min(Theme.trackList.searchFieldWidth,
                                       actions.width - (actions.stacked ? 0 : actions.foldedRun + Theme.space.md) - sortButton.width - tools.spacing))
                                leftPadding: Theme.space.md + Theme.icon.sm + Theme.space.sm
                                placeholderText: page.kind === "liked" ? qsTr("Buscar en Tus me gusta") : qsTr("Buscar en la playlist")
                                Component.onCompleted: text = Backend.Library.filterQuery
                                // G2 (A-L1): fades in when opened (fast, easeOut); closing is instant.
                                onVisibleChanged: if (visible && Theme.motion.fast > 0) filterIn.restart()
                                OpacityAnimator { id: filterIn; target: filterField; from: 0; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                onTextEdited: Backend.Library.setFilter(text)
                                Keys.onEscapePressed: {
                                    if (text !== "") { text = ""; Backend.Library.setFilter("") }
                                    else { page.searchOpen = false; tracks.forceActiveFocus() }
                                }
                                onActiveFocusChanged: if (!activeFocus && text === "") page.searchOpen = false
                                Connections {
                                    target: Backend.Library
                                    // Remembered search of the list just opened (never while typing).
                                    function onFilterQueryChanged() {
                                        if (!filterField.activeFocus && filterField.text !== Backend.Library.filterQuery)
                                            filterField.text = Backend.Library.filterQuery
                                    }
                                }
                                IconImage {
                                    x: Theme.space.md
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: Qt.resolvedUrl("../../icons/search.svg")
                                    sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                                    color: Theme.textSecondary
                                }
                            }
                            LibraryButton {
                                objectName: "playlistSearchButton"
                                visible: !filterField.visible
                                variant: "secondary"; iconOnly: true
                                implicitHeight: Theme.pill.height
                                text: page.kind === "liked" ? qsTr("Buscar en Tus me gusta") : qsTr("Buscar en la playlist")
                                iconSource: Qt.resolvedUrl("../../icons/search.svg")
                                onClicked: { page.searchOpen = true; filterField.forceActiveFocus() }
                            }
                            LibraryButton {
                                id: sortButton
                                objectName: "sortButton"
                                variant: "secondary"
                                implicitHeight: Theme.pill.height
                                iconOnly: !actions.sortLabel
                                text: sortMenu.labelFor(Backend.Library.sortKey)
                                toolTip: qsTr("Clasificar por: %1").arg(text)
                                iconSource: Qt.resolvedUrl("../../icons/sort.svg")
                                Accessible.name: toolTip
                                onClicked: page.openSortMenu(sortButton)
                            }
                        }
                    }
                    // F5: genre/mood chips of the open list (Library.trackTags, most frequent first).
                    // No tags (loading, no data) → no row and no reserved space. A chip filters the
                    // list (Library.filterTag); the active chip clears it. One line holds the most
                    // frequent; the last chip opens the rest below. When the tags arrive the chips
                    // fade in and rise a few px, staggered (fast, easeOut; opacity + Translate).
                    Flow {
                        id: tagChips
                        objectName: "trackTagChips"
                        readonly property bool wanted: page.datedList && !page.searchResults
                            && Backend.Library.currentListable && Backend.Library.trackTags.length > 0
                        // Chips created within this window of the tags arriving play their entrance.
                        property bool entering: false
                        property bool expanded: false
                        property int fit: 0          // chips that share the first line with the "+N" one
                        readonly property int total: chipRepeater.count
                        readonly property bool overflows: fit < total
                        visible: wanted
                        width: parent.width
                        spacing: Theme.space.sm
                        onWidthChanged: Qt.callLater(measure)
                        onWantedChanged: {
                            expanded = false
                            entering = wanted && Theme.motion.fast > 0
                            if (entering) enterWindow.restart()
                        }
                        function measure() {
                            const more = moreChip.implicitWidth
                            let used = 0, count = 0
                            for (; count < total; ++count) {
                                const chip = chipRepeater.itemAt(count)
                                if (!chip) return
                                const next = used + (count > 0 ? spacing : 0) + chip.implicitWidth
                                if (next + (count < total - 1 ? spacing + more : 0) > width) break
                                used = next
                            }
                            fit = Math.max(1, count)
                            if (Backend.Library.trackTags.indexOf(Backend.Library.activeTag) >= fit) expanded = true
                        }
                        // One-shot window (no Timer): lasts as long as the last staggered chip's delay.
                        PauseAnimation {
                            id: enterWindow
                            duration: Theme.tagChips.stagger * Theme.tagChips.staggerMax + Theme.motion.fast
                            onFinished: tagChips.entering = false
                        }
                        Repeater {
                            id: chipRepeater
                            model: tagChips.wanted ? Backend.Library.trackTags : []
                            onCountChanged: Qt.callLater(tagChips.measure)
                            delegate: LibraryChip {
                                id: chip
                                required property string modelData
                                required property int index
                                visible: tagChips.expanded || index < tagChips.fit
                                text: modelData
                                selected: Backend.Library.activeTag === modelData
                                Accessible.name: qsTr("Filtrar por %1").arg(modelData)
                                onClicked: Backend.Library.filterTag(selected ? "" : modelData)
                                transform: Translate { id: chipRise }
                                function enter() {
                                    chipEntrance.stop()
                                    if (!tagChips.entering) { opacity = 1; chipRise.y = 0; return }
                                    opacity = 0
                                    chipRise.y = Theme.tagChips.rise
                                    chipDelay.duration = Math.min(index, Theme.tagChips.staggerMax) * Theme.tagChips.stagger
                                    chipEntrance.start()
                                }
                                Component.onCompleted: enter()
                                SequentialAnimation {
                                    id: chipEntrance
                                    PauseAnimation { id: chipDelay }
                                    ParallelAnimation {
                                        OpacityAnimator { target: chip; from: 0; to: 1; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                        NumberAnimation { target: chipRise; property: "y"; to: 0; duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                    }
                                }
                            }
                        }
                        LibraryChip {
                            id: moreChip
                            objectName: "moreTagsChip"
                            visible: tagChips.overflows
                            text: tagChips.expanded ? qsTr("Ver menos") : qsTr("+%1").arg(Math.max(1, tagChips.total - tagChips.fit))
                            Accessible.role: Accessible.Button
                            Accessible.checkable: false
                            Accessible.name: tagChips.expanded ? qsTr("Ver menos géneros") : qsTr("Ver todos los géneros")
                            onClicked: tagChips.expanded = !tagChips.expanded
                        }
                    }
                }
            }
            // F3: column header strip, aligned with TrackRow's columns.
            Item {
                objectName: "trackColumns"
                visible: Backend.Library.currentListable
                width: parent.width
                height: Theme.trackList.headerRow
                Row {
                    x: Theme.trackList.rowInset
                    width: parent.width - 2 * Theme.trackList.rowInset
                    height: parent.height
                    spacing: Theme.space.md
                    LibraryLabel {
                        width: page.numberWidth
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("#")
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideNone
                    }
                    LibraryLabel {
                        width: page.titleWidth + (page.compact ? 0 : page.artWidth + Theme.space.md)
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Título")
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                    LibraryLabel {
                        visible: page.mixingList; width: Theme.m3c.bpmWidth
                        anchors.verticalCenter: parent.verticalCenter; text: qsTr("BPM")
                        color: Theme.textSecondary; font.pixelSize: Theme.type.caption
                    }
                    LibraryLabel {
                        visible: page.mixingList; width: Theme.m3c.toneWidth
                        anchors.verticalCenter: parent.verticalCenter; text: qsTr("Tono")
                        color: Theme.textSecondary; font.pixelSize: Theme.type.caption
                    }
                    LibraryLabel {
                        width: page.albumWidth
                        visible: width > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Álbum")
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                    LibraryLabel {
                        width: page.addedWidth
                        visible: width > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Fecha en que se agregó")
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                    Item { visible: !page.narrowMix; width: Theme.icon.sm; height: parent.height }
                    Item {
                        visible: !page.narrowMix
                        width: Theme.trackList.durationWidth
                        height: parent.height
                        IconImage {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            source: Qt.resolvedUrl("../../icons/schedule.svg")
                            sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                            color: Theme.textSecondary
                            Accessible.role: Accessible.ColumnHeader
                            Accessible.name: qsTr("Duración")
                        }
                    }
                    Item { width: Theme.size.iconButton; height: parent.height }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Theme.stroke.hairline
                    color: Theme.hairline
                }
            }
        }
        delegate: TrackRow {
            id: track
            required property int bpm
            required property string camelotKey
            narrowAnalysis: page.narrowMix
            showAnalysis: page.mixingList
            trackBpm: bpm; trackTone: camelotKey
            transitionSpace: pairLoader.active ? Theme.mix.connector : 0
            transitionControl: pairLoader.item
            Loader {
                id: pairLoader
                active: page.mixingList && track.index >= 0 && track.index + 1 < tracks.count
                anchors.left: parent.left; anchors.bottom: parent.bottom; height: track.transitionSpace
                sourceComponent: MixPairChip {
                    id: pair
                    objectName: "mixPair_" + track.index
                    readonly property var next: { page.orderRevision; return page.neighbor(track.index + 1) }
                    readonly property var saved: {
                        page.recipeRevision
                        return next ? JSON.parse(Backend.Player.transitionJson(page.playlistId,track.uri,next.uri)) : Recipes.preset("auto")
                    }
                    titleA: track.title; titleB: next ? next.title : ""
                    manual: saved.mode === "manual"; presetName: Recipes.label("preset",saved.preset)
                    editing: page.editing && page.editingIndex === track.index
                    stemX: Theme.trackList.rowInset + page.numberWidth + (page.compact ? 0 : Theme.space.md + page.artWidth/2)
                    stagger: Math.min(track.index,5) * 24
                    onStep: delta => page.focusPair(track.index + delta)
                    onPreviousControl: track.focusMore()
                    onNextRow: {
                        tracks.currentIndex = track.index + 1
                        tracks.positionViewAtIndex(tracks.currentIndex,ListView.Contain)
                        tracks.forceLayout()
                        if (tracks.currentItem) tracks.currentItem.focusFirst(Qt.TabFocusReason)
                    }
                    onClicked: {
                        if (!next) return
                        tracks.currentIndex = track.index
                        page.editingIndex = track.index
                        mixEditor.active = true
                        mixEditor.item.editPair(page.playlistId,page.snapshot(track),page.snapshot(next))
                    }
                }
            }
            width: tracks.width - Theme.space.sm
            numberWidth: page.numberWidth
            titleWidth: page.titleWidth
            albumWidth: page.albumWidth
            addedWidth: page.addedWidth
            compact: page.compact
            playlistId: page.playlistId
            ownPlaylist: page.ownPlaylist
            sharedMenu: sharedTrackMenu
            onSelected: rowIndex => tracks.currentIndex = rowIndex
            onAddToPlaylistRequested: uri => page.addToPlaylistRequested(uri)
        }
        footer: Column {
            width: tracks.width
            // F1: while the skeleton shows it starts where the first row will (no top gap).
            topPadding: page.firstLoad ? 0 : Theme.space.xl
            spacing: Theme.space.md
            // First load: skeleton rows with TrackRow's measures, stacked like the real rows
            // (shared shine, Theme.skeleton) instead of any "empty" text.
            Column {
                visible: page.firstLoad && Backend.Library.currentListable
                Repeater {
                    model: page.firstLoad && Backend.Library.currentListable ? Theme.library.skeletonRows : 0
                    delegate: SkeletonRow {
                        objectName: "listSkeletonRow"
                        width: tracks.width - Theme.space.sm
                        compact: page.compact
                        numberWidth: page.numberWidth
                        titleWidth: page.titleWidth
                        albumWidth: page.albumWidth
                    }
                }
            }
            LibraryLabel {
                objectName: "listFooterStatus"
                width: parent.width
                visible: !page.firstLoad && (page.failed || Backend.Library.loading || Backend.Library.viewBusy
                         || (tracks.count === 0 && Backend.Library.currentListable))
                // F4: a search or sort first loads the rest of the list (viewBusy).
                text: page.failed ? page.loadError
                      : Backend.Library.viewBusy ? qsTr("Cargando toda la lista para buscar y ordenar…")
                      : Backend.Library.loading ? qsTr("Cargando más canciones…")
                      : page.searchResults ? qsTr("No hay resultados. Prueba con otro título o artista.")
                      : Backend.Library.filterQuery !== "" ? qsTr("No se encontró «%1» en esta lista.").arg(Backend.Library.filterQuery)
                      : Backend.Library.activeTag !== "" ? qsTr("No hay canciones de «%1» en esta lista.").arg(Backend.Library.activeTag)
                      : page.listKind === "liked" ? qsTr("Las canciones que guardes con el corazón aparecerán aquí.")
                      : qsTr("Esta lista todavía no tiene canciones.")
                color: page.failed ? Theme.text : Theme.textSecondary
                wrapMode: Text.Wrap
            }
            LibraryButton {
                objectName: "listRetryButton"
                visible: page.failed
                text: qsTr("Reintentar")
                onClicked: page.reload()
            }
            LibraryButton {
                visible: Backend.Library.hasMore && Backend.Library.currentListable && !Backend.Library.loading && !Backend.Library.viewBusy && !page.failed
                width: Theme.size.coverMin
                text: qsTr("Cargar más canciones")
                onClicked: { page.requestedAtCount = tracks.count; Backend.Library.fetchMore() }
            }
            Item { width: parent.width; height: Theme.space.xl }
        }
    }
    Rectangle {
        id: compactBar
        objectName: "mixCompactHeader"
        opacity: pinned ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.mix.fade } }
        z: 2; width: tracks.width; height: Theme.p5b.pinnedHeight
        visible: opacity > 0
        readonly property bool pinned: page.transitionsEditable && tracks.headerItem !== null
            && tracks.contentY - tracks.headerItem.y >= tracks.headerItem.pinAt
            && !tracks.atYBeginning
        color: Theme.surface1
        Image {
            anchors.fill: parent; source: visible ? Backend.Library.currentImageUrl : ""; asynchronous: true
            sourceSize: Qt.size(1,1); fillMode: Image.Stretch; opacity: 0.14
        }
        Row {
            anchors.fill: parent; leftPadding: Theme.space.md; rightPadding: Theme.space.md; spacing: Theme.space.md
            transform: Translate {
                y: compactBar.pinned || !Theme.p5b.move ? 0 : -Theme.space.xs
                Behavior on y {
                    enabled: Theme.p5b.move
                    NumberAnimation { duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
            }
            MixCover {
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(32); height: width; source: Backend.Library.currentImageUrl
            }
            LibraryLabel {
                width: Math.max(0, parent.width - Theme.px(32) - (compactPlay.visible ? compactPlay.width + Theme.space.md : 0) - 3 * Theme.space.md)
                anchors.verticalCenter: parent.verticalCenter
                text: Backend.Library.currentTitle; font.weight: Theme.type.bold
            }
            LibraryPlayButton {
                id: compactPlay
                objectName: "compactHeaderPlay"
                visible: compactBar.width >= Theme.px(320)
                focusPolicy: Qt.NoFocus
                size: "sm"
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool here: page.listUri !== "" && Backend.Player.contextUri === page.listUri
                text: here && Backend.Player.isPlaying ? qsTr("Pausar") : qsTr("Reproducir")
                iconSource: here && Backend.Player.isPlaying
                    ? Qt.resolvedUrl("../../icons/pause_fill.svg")
                    : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                enabled: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
                onClicked: here ? Backend.Player.playPause() : Backend.Library.playCurrent()
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Theme.stroke.hairline
            color: Theme.hairline
        }
    }

}
