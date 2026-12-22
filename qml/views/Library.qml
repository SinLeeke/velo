import QtQuick
import QtCore as QtCore
import Velo.Backend as Backend
import "../theme"
import "../components"
import "../components/glass"
import "../components/motion"
import "../components/library"
import "../components/flight"

Item {
    id: root
    objectName: "libraryView"
    signal nowPlayingRequested()
    signal addToPlaylistRequested(string uri)
    signal queueRequested()
    signal devicesRequested()
    // Emitted when the Ajustes page opens (S9/N2: it is a page of this view; hosts may react).
    signal settingsRequested()
    function openSettings(section) {
        navigate("settings", section || "", "")
        settingsRequested()
    }
    property bool mica: false
    // Q1: width taken by the docked queue panel at the right (set by Main.qml); pages narrow.
    property real queueInset: 0
    // T5: «Reproduciendo» side panel, in the queue's column. Opening the queue REPLACES it (as in
    // Spotify): while queueInset > 0 the panel is hidden and reserves nothing. Wanted by default,
    // remembered between runs (QtCore.Settings, a local convenience, like the sidebar width).
    // With a narrow window it hides itself (it never squeezes the page under Theme.resize.minPage).
    // Depends only on the window width and the queue, never on the sidebar's own width (no loop).
    property alias sidePanelWanted: panelStore.nowPlayingPanel
    QtCore.Settings {
        id: panelStore
        category: "layout"
        property bool nowPlayingPanel: true
    }
    readonly property bool sidePanelFits: width - queueInset - Theme.frame.rail - Theme.resize.minPage
                                          >= Theme.sidePanel.width + 2 * Theme.frame.gutter
    Binding { target: Theme.frame; property: "window"; value: root.width; when: root.visible && root.width > 0 }
    readonly property bool sidePanelShown: sidePanelWanted && Backend.Player.hasSession && sidePanelFits
                                           && queueInset === 0 && !nowPlayingVisible
    readonly property real sidePanelInset: sidePanelShown ? Theme.sidePanel.width : 0
    // Total width taken at the right: the docked queue or the panel (never both).
    readonly property real rightInset: queueInset + sidePanelInset
    readonly property alias sidePanel: sidePanel
    // Height of everything stuck to the bottom (player bar + «Reproduciendo en…» strip); Main docks the queue and the device picker above it.
    readonly property real bottomReserve: player.height + remoteStrip.reserve
    readonly property alias remoteStrip: remoteStrip
    // G4: the sidebar is resizable by dragging its right edge (sidebarMin..sidebarMax, and never
    // so wide that the page drops under Theme.resize.minPage beside the docked queue). The width
    // is remembered at zoom 100 % (QtCore.Settings, a local convenience) and follows the pointer
    // while dragging, with no animation. Double click on the edge: default width.
    property real sidebarDragWidth: -1
    QtCore.Settings {
        id: layoutStore
        category: "layout"
        property real sidebarWidth: 0       // at zoom 1; 0 = default
        property bool sidebarRail: false    // folded by hand (its button, or dragged to the edge)
    }
    // The sidebar folds into a rail of covers by hand, or by itself when the page would otherwise
    // fall under Theme.frame.pageComfort. From the rail, «Biblioteca» opens the whole of it over
    // the page (`libraryDrawer`), so nothing it does is ever out of reach.
    readonly property bool railForced: width > 0 && width - rightInset - Theme.size.sidebar - 2 * Theme.frame.gutter < Theme.frame.pageComfort
    readonly property bool sidebarRail: railForced || (layoutStore.sidebarRail && sidebarDragWidth < 0)
    property bool libraryDrawer: false
    onSidebarRailChanged: if (!sidebarRail) libraryDrawer = false
    function toggleRail() {
        if (railForced) libraryDrawer = !libraryDrawer
        else if (libraryDrawer) libraryDrawer = false
        else layoutStore.sidebarRail = !layoutStore.sidebarRail
    }
    // T8: nor so wide that the top bar's search box (beside Atrás/Adelante) drops under its
    // minimum width (Windows caption buttons at the minimum window width used to squeeze it to
    // a sliver). Depends only on the window width, never on the sidebar itself.
    // The search box stays on the window's centre: the sidebar ends where its narrowest version and
    // Atrás / Adelante still fit beside it (the timer, at the right, takes from both sides alike).
    readonly property real sidebarStripCap: width / 2 - Theme.searchBox.minWidth / 2 - Theme.searchBox.gap
                                            - navigation.width - Theme.frame.gutter
    readonly property real sidebarCeiling: Math.max(Theme.size.sidebarMin,
        Math.min(Theme.size.sidebarMax, width - rightInset - Theme.resize.minPage, sidebarStripCap))
    readonly property real sidebarWidth: sidebarRail ? Theme.frame.rail : Math.round(Math.max(Theme.size.sidebarMin, Math.min(sidebarCeiling,
        sidebarDragWidth > 0 ? sidebarDragWidth
        : layoutStore.sidebarWidth > 0 ? Theme.px(layoutStore.sidebarWidth) : Theme.size.sidebar)))
    readonly property real titleInset: Theme.size.titleBar
    // Windows-style caption buttons sit at the top right of the title strip; keep clear of them.
    readonly property real chromeTrailing: Backend.Settings.windowControls === "windows" ? 3 * Theme.windowControls.buttonWidth : 0
    property var history: []
    property int historyIndex: -1
    property string pageKind: "home"
    property string itemId: ""
    property string itemOwner: ""
    property string searchQuery: ""
    // Main binds this to "Now Playing is on screen" (single source for Visualizer.setSurfaces).
    property alias nowPlayingVisible: player.nowPlayingVisible
    readonly property alias currentPageItem: pageLoader.item
    // The container can override the display-name fallback with authoritative ownership.
    property var playlistOwnershipResolver: function(id, owner) {
        return Backend.Account.displayName !== "" && owner === Backend.Account.displayName
    }
    readonly property bool ownPlaylist: pageKind === "playlist" && playlistOwnershipResolver(itemId, itemOwner)
    // One lazy instance per recent page family. Data/models stay owned by Rust.
    property var pageCache: ({})
    property var recentPageFamilies: []
    property string loadedRouteKey: ""
    property var pendingEntry: null
    property bool freshEntry: false
    function pageFamily(kind) {
        return ["home", "search", "artist", "albums", "artists", "profile", "settings", "show"].indexOf(kind) >= 0 ? kind : "tracks"
    }
    function pageComponent(kind) {
        return kind === "home" ? homePage : kind === "search" ? searchPage
            : kind === "artist" ? artistPage : kind === "albums" ? albumsPage
            : kind === "artists" ? artistsPage : kind === "profile" ? profilePage
            : kind === "settings" ? settingsPage : kind === "show" ? showPage : trackPage
    }

    function navigate(kind, id, owner) {
        const entry = { kind: kind, id: id || "", owner: owner || "", query: kind === "search" ? searchQuery : "", scrollY: 0 }
        const selectedKind = pendingEntry ? pendingEntry.kind : pageKind
        const selectedId = pendingEntry ? pendingEntry.id : itemId
        if (historyIndex >= 0 && selectedKind === kind && selectedId === entry.id) return
        rememberScroll()
        const next = history.slice(0, historyIndex + 1)
        next.push(entry)
        history = next
        historyIndex = next.length - 1
        requestPage(entry, 1, true)
    }
    function requestPage(entry, direction, fresh) {
        pendingEntry = entry
        freshEntry = fresh
        pageLoader.begin(direction)
    }
    function activate() {
        const entry = pendingEntry
        pendingEntry = null
        pendingScroll = -1
        restoreTarget = null
        if (pageLoader.item) { pageLoader.item.visible = false; pageLoader.item.enabled = false }
        pageKind = entry.kind
        itemId = entry.id
        itemOwner = entry.owner
        searchQuery = entry.query
        // Atrás / Adelante to a results page brings its query back into the top bar's field.
        if (entry.kind === "search" && entry.query && searchBox.text !== entry.query) searchBox.text = entry.query
        const routeKey = entry.kind + ":" + entry.id + ":" + (entry.query || "")
        // Settings leaves the backend's current list intact. Returning from it reuses those
        // rows too. Across distinct data routes, Rust must restore its authoritative models.
        if (entry.kind !== "settings" && routeKey !== loadedRouteKey) switch (entry.kind) {
        case "home": Backend.Library.loadHome(); break
        case "liked": Backend.Library.openLiked(); break
        case "playlist": Backend.Library.openPlaylist(entry.id); break
        case "album": Backend.Library.openAlbum(entry.id); break
        case "artist": Backend.Library.openArtist(entry.id); break
        case "albums": Backend.Library.openSavedAlbums(); break
        case "artists": Backend.Library.openFollowedArtists(); break
        case "profile": Backend.Library.openProfile(entry.id || "me"); break   // U4 ("me" = own)
        case "search": if (entry.query) Backend.Library.search(entry.query); break
        case "show": Backend.Library.openShow(entry.id); break
        case "settings": break   // S9/N2: local page, nothing to ask the backend for
        }
        if (entry.kind !== "settings") loadedRouteKey = routeKey
        const family = pageFamily(entry.kind)
        let page = pageCache[family]
        const reused = !!page
        if (!page) {
            page = pageComponent(entry.kind).createObject(pageLoader, {
                visible: false, enabled: false,
                width: Qt.binding(() => pageLoader.width), height: Qt.binding(() => pageLoader.height)
            })
            pageCache[family] = page
        }
        if (!page) return
        if (family === "tracks") { page.playlistId = itemId; page.ownPlaylist = Qt.binding(() => root.ownPlaylist) }
        else if (family === "profile") page.userId = itemId
        else if (family === "search") page.query = searchQuery
        else if (family === "artist") page.artistId = itemId
        else if (family === "show") page.showId = itemId
        else if (family === "settings") page.focusSection = itemId
        if (reused && family === "settings") Backend.Settings.refreshCacheSize()
        if (entry.localState) {
            for (const key of Object.keys(entry.localState)) page[key] = entry.localState[key]
        }
        if (entry.kind === "search" && entry.searchType) Backend.Library.setSearchType(entry.searchType)
        recentPageFamilies = recentPageFamilies.filter(f => f !== family).concat(family).slice(-6)
        pageLoader.item = page
        page.enabled = true; page.visible = true
        Qt.callLater(syncActiveScroller)
        // Atrás / Adelante: back to where the page was scrolled (P2-5), once its rows are there.
        pendingScroll = freshEntry && entry.kind === "settings" && entry.id !== "" ? -1 : entry.scrollY || 0
        Qt.callLater(restoreScroll)
        // Newly constructed pages already choreograph their own shelves/rows.
        if (reused) Qt.callLater(revealCachedPage)
    }
    function revealCachedPage() {
        if (pageLoader.entering) pageLoader.revealVisible(activeScroller)
    }
    // Scroll position per history entry. The page's main scroller is its tallest Flickable
    // (ListView / GridView / Flickable); found on demand, nothing runs while scrolling.
    property real pendingScroll: -1
    property Flickable restoreTarget: null
    function mainFlickable(item) {
        let best = null
        const visit = it => {
            if (!it || !it.visible) return
            if (it instanceof Flickable && it.height > 0 && (!best || it.height > best.height)) best = it
            for (let i = 0; i < it.children.length; ++i) visit(it.children[i])
        }
        visit(item)
        return best
    }
    function rememberScroll() {
        if (pendingEntry || historyIndex < 0 || historyIndex >= history.length) return
        const flick = mainFlickable(pageLoader.item)
        history[historyIndex].scrollY = flick ? flick.contentY - flick.originY : 0
        const state = {}
        for (const key of ["popularExpanded", "bioExpanded", "searchOpen"]) {
            if (pageLoader.item && key in pageLoader.item) state[key] = pageLoader.item[key]
        }
        history[historyIndex].localState = state
        if (pageKind === "search") history[historyIndex].searchType = Backend.Library.searchType
    }
    function restoreScroll() {
        if (pendingScroll < 0) { restoreTarget = null; return }
        const flick = restoreTarget || mainFlickable(pageLoader.item)
        if (!flick) return
        restoreTarget = flick
        if (Backend.Library.loading || (pageKind === "search" && Backend.Library.searchLoading)) return
        const room = flick.contentHeight - flick.height
        flick.contentY = flick.originY + Math.max(0, Math.min(pendingScroll, room))
        if (room >= pendingScroll) { pendingScroll = -1; restoreTarget = null }
    }
    Connections {
        target: root.pendingScroll >= 0 ? root.restoreTarget : null
        function onContentHeightChanged() { root.restoreScroll() }
        // The user scrolls first: their position wins.
        function onMovingChanged() { if (root.restoreTarget && root.restoreTarget.moving) root.pendingScroll = -1 }
    }
    Connections {
        target: Backend.Library
        function onLoadingChanged() {
            Qt.callLater(root.syncActiveScroller)
            if (!Backend.Library.loading) Qt.callLater(root.restoreScroll)
        }
        function onSearchLoadingChanged() {
            Qt.callLater(root.syncActiveScroller)
            if (!Backend.Library.searchLoading) Qt.callLater(root.restoreScroll)
        }
    }
    // T3: Ctrl+F / Ctrl+L (Main) and «Buscar» of the sidebar focus the top bar's field (its text
    // selected) without leaving the page; the results page opens on Enter.
    function focusSearch() { searchBox.focusField() }
    function showSearchResults(query) {
        const q = query.trim()
        if (q === "") return
        if (pendingEntry && pendingEntry.kind === "search") { pendingEntry.query = q; return }
        if (!pendingEntry && pageKind === "search" && pageLoader.item) { pageLoader.item.submit(q); return }
        searchQuery = q
        navigate("search", "", "")
    }
    function evictPages() {
        for (const family of Object.keys(pageCache)) {
            if (family === "home" || recentPageFamilies.includes(family)) continue  // Home stays: it is the root of history
            pageCache[family].destroy()
            delete pageCache[family]
        }
    }
    // M1b: the open playlist was deleted / removed from the library (any menu): back to Inicio,
    // and its entries leave the history so Atrás never reopens it.
    function forgetPlaylist(id) {
        const kept = []
        let index = historyIndex
        for (let i = 0; i < history.length; ++i) {
            if (history[i].kind === "playlist" && history[i].id === id) { if (i <= historyIndex) --index }
            else kept.push(history[i])
        }
        history = kept
        historyIndex = Math.min(Math.max(index, -1), kept.length - 1)
        if (pendingEntry ? pendingEntry.kind === "playlist" && pendingEntry.id === id
                         : pageKind === "playlist" && itemId === id) navigate("home", "", "")
    }
    Connections {
        target: Backend.Actions
        function onSavedChanged(uri, saved) {
            if (!saved && uri.startsWith("spotify:playlist:")) root.forgetPlaylist(uri.slice("spotify:playlist:".length))
        }
    }
    function goBack() { if (historyIndex > 0) { rememberScroll(); requestPage(history[--historyIndex], -1, false) } }
    function goForward() { if (historyIndex + 1 < history.length) { rememberScroll(); requestPage(history[++historyIndex], 1, false) } }
    function rememberQuery(query) {
        searchQuery = query
        if (searchBox.text !== query) searchBox.text = query
        if (historyIndex >= 0) history[historyIndex].query = query
        if (pageKind === "search") loadedRouteKey = "search:" + itemId + ":" + query
    }

    GlassBackdrop {
        id: glassBackdrop
        anchors.fill: parent
        sidebarWidth: root.sidebarWidth
        playerY: player.y
        playerHeight: player.height
        mica: root.mica
        pageRect: Qt.rect(pageArea.x, pageArea.y, pageArea.width, pageArea.height)
    }
    readonly property alias glassBackdrop: glassBackdrop
    // Mouse side buttons (XButton1 / XButton2): Atrás / Adelante, like Alt+← / Alt+→. Under
    // everything: it only accepts those two buttons, so clicks and wheel reach the pages, and
    // `veloNoDrag: false` keeps the title strip draggable over it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        property bool veloNoDrag: false
        z: 3
        onClicked: mouse => mouse.button === Qt.BackButton ? root.goBack() : root.goForward()
    }
    LibrarySidebar {
        id: librarySidebar
        objectName: "librarySidebar"
        backdrop: glassBackdrop
        // A sheet from the top of the window: the window controls sit in its own first row.
        x: Theme.frame.margin
        y: Theme.frame.margin
        z: root.libraryDrawer ? 30 : 0
        width: (root.libraryDrawer ? Theme.frame.drawer : root.sidebarWidth) - x
        height: player.y - y
        rail: root.sidebarRail && !root.libraryDrawer
        floating: root.libraryDrawer
        onRailToggled: root.toggleRail()
        // G4: dragged narrow, the list switches to compact rows on its own.
        narrow: root.sidebarWidth < Theme.size.sidebarCompactBelow
        currentPage: root.pageKind
        currentId: root.itemId
        onNavigate: (kind, itemId, owner) => { root.libraryDrawer = false; root.navigate(kind, itemId, owner) }
        onSettingsRequested: root.openSettings("")
        onSearchRequested: { root.libraryDrawer = false; root.focusSearch() }
    }
    // The drawer closes on a click anywhere else, or with Escape.
    MouseArea {
        anchors.fill: parent
        z: 29
        visible: root.libraryDrawer
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: root.libraryDrawer = false
        onWheel: wheel => wheel.accepted = true
    }
    Shortcut { sequence: "Escape"; enabled: root.libraryDrawer && root.visible; onActivated: root.libraryDrawer = false }
    // G4: the sidebar's right edge; double click = default width.
    ResizeHandle {
        objectName: "sidebarResizeHandle"
        x: root.sidebarWidth - width / 2
        y: root.titleInset
        height: player.y - y
        z: 1
        visible: !root.sidebarRail
        growsRight: true
        value: root.sidebarWidth
        minimum: Theme.size.sidebarMin
        maximum: root.sidebarCeiling
        onResized: w => root.sidebarDragWidth = w
        onCommitted: w => { layoutStore.sidebarWidth = w / Theme.zoomFactor; root.sidebarDragWidth = -1 }
        onResetRequested: { layoutStore.sidebarWidth = 0; root.sidebarDragWidth = -1 }
    }
    // Atrás | Adelante: one capsule on the page's own left edge, in the title strip (buttons there
    // stay clickable: Controls).
    GlassGroup { objectName: "libraryNavGlass"; members: [backButton, forwardButton]; pad: Theme.space.xxs }
    Row {
        id: navigation
        readonly property real beside: root.sidebarWidth + Theme.frame.gutter
        x: beside
        y: Math.round((root.titleInset + Theme.frame.margin - height) / 2)
        IconButton { id: backButton; glassLensEnabled: false; text: qsTr("Atrás"); iconSource: Qt.resolvedUrl("../icons/arrow_back.svg"); enabled: root.historyIndex > 0; onClicked: root.goBack() }
        IconButton { id: forwardButton; glassLensEnabled: false; text: qsTr("Adelante"); iconSource: Qt.resolvedUrl("../icons/arrow_back.svg"); flipIcon: true; enabled: root.historyIndex + 1 < root.history.length; onClicked: root.goForward() }
    }
    readonly property real searchLeftBare: navigation.x + navigation.width + Theme.searchBox.gap
    // T8: the window's sleep-timer indicator (TitleBar) sits just left of Ajustes; Main tells its
    // width here and the box keeps clear of it as of the buttons.
    property real titleTimerWidth: 0
    readonly property real titleTrailingReserve: width - windowTools.x + Theme.space.md
    readonly property real searchRight: windowTools.x - Theme.searchBox.gap
                                        - (titleTimerWidth > 0 ? titleTimerWidth + Theme.space.md : 0)
    SearchBox {
        id: searchBox
        objectName: "librarySearchBox"
        // Reserve the same space on both sides, including the timer while it is visible.
        readonly property real navigationReserve: navigation.beside + navigation.width + Theme.searchBox.gap
        readonly property real sideReserve: Math.max(root.width - root.searchRight,
            root.width - 2 * navigationReserve >= Theme.searchBox.minWidth ? navigationReserve : 0)
        width: Math.max(Theme.size.iconButton, Math.min(Theme.searchBox.maxWidth, root.width - 2 * sideReserve))
        height: Theme.searchBox.height
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((root.titleInset + Theme.frame.margin - height) / 2)
        onSubmitted: query => root.showSearchResults(query)
        onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner)
    }
    readonly property alias searchBox: searchBox
    // Ajustes | tema: one capsule over the right panel's edge. Only the caption buttons push it.
    GlassGroup { objectName: "libraryToolsGlass"; members: [settingsButton, themeButton]; pad: Theme.space.xxs }
    Row {
        id: windowTools
        anchors.right: parent.right
        anchors.rightMargin: Theme.frame.margin + Theme.space.xs + root.chromeTrailing
        y: navigation.y
        // No hay settings.svg de Material Symbols Rounded en el repo: tune.svg es el más cercano.
        IconButton {
            id: settingsButton
            objectName: "openSettingsButton"
            glassLensEnabled: false
            text: qsTr("Ajustes")
            iconSource: Qt.resolvedUrl("../icons/tune.svg")
            active: root.pageKind === "settings"
            activeInk: Theme.accent
            toggle: true
            onClicked: root.openSettings("")
        }
        IconButton {
            id: themeButton
            glassLensEnabled: false
            text: Theme.dark ? qsTr("Usar tema claro") : qsTr("Usar tema oscuro")
            iconSource: Theme.dark ? Qt.resolvedUrl("../icons/light_mode.svg") : Qt.resolvedUrl("../icons/dark_mode.svg")
            // Main.qml photographs the window and crossfades to the new theme (A1).
            onClicked: Backend.Settings.theme = Theme.dark ? "light" : "dark"
        }
    }
    Loader {
        id: audioNotice
        objectName: "audioSetupNotice"
        active: root.noticeOn
        visible: active
        x: root.sidebarWidth + Theme.frame.gutter
        y: root.titleInset + Theme.space.sm
        width: Math.max(0, root.width - x - Theme.frame.gutter - root.rightInset)
        height: item ? item.implicitHeight : 0
        sourceComponent: AudioSetupNotice { width: audioNotice.width }
    }
    // Motion (G2, A-LB1): when audio gets activated the notice fades out (`fast`, ease-in) while
    // its space is still reserved; then the space goes at once (one relayout) and the page,
    // pushed back down by a transform, glides up (`base`, ease-out). Only opacity and a
    // Translate; instant when the motion tokens are 0. Coming back mid-way restores everything.
    readonly property bool noticeWanted: Backend.Account.signedIn && !Backend.Account.audioReady
    property bool noticeOn: false
    onNoticeWantedChanged: {
        if (noticeWanted) {
            noticeExit.stop(); noticeRise.stop()
            noticeShift.y = 0
            audioNotice.opacity = 1
            noticeOn = true
        } else if (noticeOn && audioNotice.item && Theme.motion.fast > 0) {
            noticeGap = audioNotice.height + Theme.space.xl
            noticeExit.restart()
        } else {
            noticeOn = false
        }
    }
    property real noticeGap: 0
    SequentialAnimation {
        id: noticeExit
        OpacityAnimator { target: audioNotice; from: 1; to: 0; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeIn }
        ScriptAction {
            script: {
                root.noticeOn = false
                audioNotice.opacity = 1
                if (Theme.motion.base > 0) { noticeShift.y = root.noticeGap; noticeRise.restart() }
            }
        }
    }
    NumberAnimation { id: noticeRise; target: noticeShift; property: "y"; to: 0; duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    // The notice moves the whole page host independently of horizontal navigation.
    Item {
        id: pageArea
        anchors.left: parent.left
        anchors.leftMargin: root.sidebarWidth + Theme.frame.gutter
        anchors.right: parent.right
        anchors.rightMargin: Theme.frame.gutter + root.rightInset
        anchors.top: parent.top
        anchors.topMargin: root.titleInset + Theme.space.sm + (root.noticeOn ? audioNotice.height + Theme.space.xl : 0)
        anchors.bottom: player.top
        anchors.bottomMargin: Theme.frame.margin
        clip: pageLoader.moving
        PageTransition {
            id: pageLoader
            onSwapRequested: root.activate()
            onSettled: root.evictPages()
            transform: Translate { id: noticeShift }
            width: parent.width
            height: parent.height
        }
    }
    // G2: floating Glass header over scrolled pages (only when Glass is active and the page's
    // main scroller has scrolled past its hero/title). Frozen static when scrolling stops.
    property Flickable activeScroller: null
    function syncActiveScroller() {
        activeScroller = pageLoader.item ? mainFlickable(pageLoader.item) : null
    }
    onWidthChanged: Qt.callLater(syncActiveScroller)
    onHeightChanged: Qt.callLater(syncActiveScroller)
    readonly property real pageScrollY: activeScroller ? Math.max(0, activeScroller.contentY - activeScroller.originY) : 0
    readonly property bool pageScrollerAtTop: {
        if (!activeScroller || !pageLoader.item)
            return false
        const p = activeScroller.mapToItem(pageLoader.item, 0, 0)
        return p.y <= Theme.space.md
    }
    readonly property string scrollHeaderTitle: {
        switch (pageKind) {
        case "home":
            return pageLoader.item && pageLoader.item.greeting ? pageLoader.item.greeting : qsTr("Inicio")
        case "liked":
            return qsTr("Tus me gusta")
        case "playlist":
        case "album":
        case "show":
            return Backend.Library.currentTitle
        case "profile":
            return Backend.Library.profileDisplayName || Backend.Account.displayName || qsTr("Perfil")
        default:
            return Backend.Library.currentTitle
        }
    }
    // G5a-4: Inicio pins nothing (its greeting scrolls away with the page).
    readonly property bool scrollHeaderPinned: Theme.glass.enabled
        && pageScrollerAtTop
        && pageKind !== "artist" && pageKind !== "home"
        && !(pageLoader.item && pageLoader.item.transitionsEditable)
        && scrollHeaderTitle !== ""
        && pageScrollY > Theme.glass.scrollHeaderThreshold
    onPageScrollYChanged: if (pageScrollHeader.visible) Qt.callLater(scrollHeaderGlass.scheduleRefresh)
    // G3: the pinned header is a band flush with the scroller's clip (top and sides); its title
    // sits on the page's own left edge (the scroller may bleed wider than the page).
    // G5a-4: a plain band, not a card: square, no rim, no shadow, merged with the bar above.
    readonly property rect scrollerRect: {
        void(pageArea.x + pageArea.y + pageArea.width + (scrollHeaderPinned ? 1 : 0))
        if (!activeScroller)
            return Qt.rect(pageArea.x, pageArea.y, pageArea.width, 0)
        const p = activeScroller.mapToItem(root, 0, 0)
        return Qt.rect(p.x, p.y, activeScroller.width, activeScroller.height)
    }
    Item {
        id: pageScrollHeader
        objectName: "pageScrollHeader"
        x: root.scrollerRect.x
        y: root.scrollerRect.y
        width: root.scrollerRect.width
        height: Theme.p5b.pinnedHeight
        z: 2
        enabled: false
        opacity: root.scrollHeaderPinned ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            OpacityAnimator {
                duration: Math.max(1, Theme.p5b.fade)
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.motion.easeOut
            }
        }
        Accessible.ignored: true
        GlassSurface {
            id: scrollHeaderGlass
            objectName: "pageScrollHeaderGlass"
            anchors.fill: parent
            material: "thin"
            radius: 0
            bordered: false
            shadowEnabled: false
            backdrop: pageArea
            liveCapture: root.activeScroller !== null && root.activeScroller.moving
        }
        LibraryLabel {
            objectName: "pageScrollHeaderTitle"
            anchors.verticalCenter: parent.verticalCenter
            x: pageArea.x > pageScrollHeader.x ? pageArea.x - pageScrollHeader.x : Theme.space.lg
            width: Math.max(0, parent.width - 2 * x)
            text: root.scrollHeaderTitle
            font.pixelSize: Theme.type.title
            font.weight: Theme.type.bold
            elide: Text.ElideRight
        }
    }
    // Contrato para el trabajador del perfil: ruta profile/me, sin abrir tracks anteriores.
    Component { id: homePage; HomePage { onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner); onQueueRequested: root.queueRequested() } }
    Component { id: trackPage; TrackListPage { onAddToPlaylistRequested: uri => root.addToPlaylistRequested(uri); onProfileRequested: userId => root.navigate("profile", userId, "") } }
    Component { id: profilePage; ProfilePage { onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner) } }
    Component { id: searchPage; SearchPage { onQuerySubmitted: query => root.rememberQuery(query); onAddToPlaylistRequested: uri => root.addToPlaylistRequested(uri); onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner) } }
    Component { id: artistPage; ArtistPage { onAlbumRequested: albumId => root.navigate("album", albumId, ""); onArtistRequested: id => root.navigate("artist", id, "") } }
    Component { id: albumsPage; AlbumGridPage { onAlbumRequested: albumId => root.navigate("album", albumId, "") } }
    Component { id: artistsPage; ArtistGridPage { onArtistRequested: artistId => root.navigate("artist", artistId, "") } }
    // S9/N2: Ajustes as a library page; the route's id names the section to bring into view.
    Component { id: showPage; PodcastPage {} }
    Component { id: settingsPage; SettingsPage {} }
    NowPlayingSidePanel {
        id: sidePanel
        shown: root.sidePanelShown
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: player.top
        anchors.topMargin: Theme.size.titleBar + Theme.frame.margin
        anchors.bottomMargin: 0
        width: Theme.sidePanel.width
        onQueueRequested: root.queueRequested()
    }
    // T3: while another device plays, an accent strip sits under the bar (the bar rises by its height).
    RemoteDeviceStrip {
        id: remoteStrip
        anchors.bottom: parent.bottom
        width: parent.width
    }
    LibraryPlayerBar {
        id: player
        backdrop: glassBackdrop
        sidePanelActive: root.sidePanelWanted
        onSidePanelToggled: root.sidePanelWanted = !root.sidePanelWanted
        anchors.bottom: remoteStrip.top
        width: parent.width
        height: implicitHeight
        onNowPlayingRequested: root.nowPlayingRequested()
        onQueueRequested: root.queueRequested()
        onDevicesRequested: root.devicesRequested()
    }
    SongFlightLayer {
        id: songFlight
        anchors.fill: parent
        z: 40
        targetBar: player
    }
    readonly property alias songFlight: songFlight
    // V2: Veli, the optional mascot (Ajustes · mascotEnabled), above everything; nothing runs while off.
    Loader {
        anchors { fill: parent; rightMargin: root.queueInset }     // the queue would cover her
        z: 50
        active: Backend.Settings.mascotEnabled === true
        source: "../components/mascot/Mascot.qml"
        onLoaded: { item.floorY = Qt.binding(() => player.y); item.ceilingY = Qt.binding(() => root.titleInset) }
    }
    // E6: "Ver créditos" from the song menus of this view (Nav.showCredits).
    CreditsDialog { id: creditsDialog }
    readonly property alias creditsDialog: creditsDialog
    Shortcut { sequence: "Alt+Left"; enabled: root.visible; onActivated: root.goBack() }
    Shortcut { sequence: "Alt+Right"; enabled: root.visible; onActivated: root.goForward() }
    Component.onCompleted: { noticeOn = noticeWanted; navigate("home", "", "") }
}
