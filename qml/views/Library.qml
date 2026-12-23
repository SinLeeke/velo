import QtQuick
import QtCore as QtCore
import Velo.Backend as Backend
import "../theme"
import "../components"
import "../components/glass"
import "../components/motion"
import "../components/library"
import "../components/flight"
import QtQuick.Effects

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
    property alias sidePanelWanted: panelStore.nowPlayingSheet
    QtCore.Settings {
        id: panelStore
        category: "layout"
        // The island already says what plays: the panel is an extra, off until asked for.
        property bool nowPlayingSheet: false
        property bool sidebarOpen: false
    }
    readonly property bool sidePanelFits: width - queueInset - Theme.stage.left - Theme.resize.minPage
                                          >= Theme.sidePanel.width + 2 * Theme.frame.gutter
    Binding { target: Theme.frame; property: "window"; value: root.width; when: root.visible && root.width > 0 }
    // There is a song and room for the panel: it is there, or its button can bring it.
    readonly property bool sidePanelAble: Backend.Player.hasSession && sidePanelFits && queueInset === 0 && !nowPlayingVisible
    readonly property bool sidePanelShown: sidePanelWanted && sidePanelAble
    readonly property real sidePanelInset: sidePanelShown ? Theme.sidePanel.width : 0
    // Total width taken at the right: the docked queue or the panel (never both).
    readonly property real rightInset: queueInset + sidePanelInset
    readonly property alias sidePanel: sidePanel
    // Height of everything stuck to the bottom (player bar + «Reproduciendo en…» strip); Main docks the queue and the device picker above it.
    readonly property real bottomReserve: Theme.stage.reserve + remoteStrip.reserve
    readonly property alias remoteStrip: remoteStrip
    // The side bar: open (names, filters, order) or put away (a column of pieces), as the user left it.
    // Open, the page makes room for it; where that would leave too little page it opens over it
    // (`libraryDrawer`) and closes when it has been used.
    property bool libraryDrawer: false
    property alias sidebarOpen: panelStore.sidebarOpen
    readonly property bool sidebarFits: width - rightInset - 2 * Theme.stage.edge - Theme.stage.drawer - Theme.stage.gap >= Theme.stage.pageMin
    readonly property bool sidebarDocked: sidebarOpen && sidebarFits
    readonly property bool sidebarRail: !sidebarDocked && !libraryDrawer
    onSidebarFitsChanged: libraryDrawer = false
    // One number moves the bar, its pieces and the page beside it.
    property real sideNow: sidebarDocked ? Theme.stage.drawer : Theme.stage.dock
    property bool sideReady: false
    Behavior on sideNow { enabled: root.sideReady && Theme.motion.scale > 0; NumberAnimation { duration: Theme.stage.drawerMs; easing.type: Easing.OutQuint } }
    Binding { target: Theme.stage; property: "side"; value: root.sideNow }
    readonly property real sidebarWidth: Theme.stage.left
    function toggleRail() {
        if (sidebarFits) sidebarOpen = !sidebarOpen
        else libraryDrawer = !libraryDrawer
    }
    // The middle of what the page has, between the side bar and the panel at the right.
    readonly property real stageAxis: (width - rightInset + Theme.stage.side) / 2
    readonly property real titleInset: Window.window && "titleBarHeight" in Window.window
                                       ? Window.window.titleBarHeight : Theme.px(56)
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
    readonly property bool pageMoving: pageLoader.moving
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
        return ["home", "search", "artist", "albums", "artists", "profile", "friends", "settings", "show"].indexOf(kind) >= 0 ? kind : "tracks"
    }
    function pageComponent(kind) {
        return kind === "home" ? homePage : kind === "search" ? searchPage
            : kind === "artist" ? artistPage : kind === "albums" ? albumsPage
            : kind === "artists" ? artistsPage : kind === "profile" ? profilePage : kind === "friends" ? friendsPage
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
        libraryDrawer = false
        requestPage(entry, 1, true)
    }
    function requestPage(entry, direction, fresh) {
        pendingEntry = entry
        freshEntry = fresh
        pageLoader.begin(direction)
    }
    function ensurePage(kind) {
        const family = pageFamily(kind)
        let page = pageCache[family]
        if (page) return page
        page = pageComponent(kind).createObject(pageLoader, { visible: false, enabled: false })
        // Pages made for the stage run from edge to edge; the others keep to the clear middle.
        const wide = page.stageAware === true
        page.x = wide ? 0 : Qt.binding(() => Theme.stage.left)
        page.y = wide ? 0 : Qt.binding(() => Theme.stage.strip)
        page.width = wide ? Qt.binding(() => pageLoader.width) : Qt.binding(() => Math.max(0, pageLoader.width - Theme.stage.left - Theme.stage.right))
        page.height = wide ? Qt.binding(() => pageLoader.height) : Qt.binding(() => Math.max(0, pageLoader.height - Theme.stage.strip))
        pageCache[family] = page
        return page
    }
    // The list page is built while Inicio is being looked at: the first one opens like the rest.
    Timer { interval: 1400; running: root.visible && !root.pageCache["tracks"]; onTriggered: root.ensurePage("playlist") }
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
        case "profile":   // U4 ("me" = own)
            Backend.Library.openProfile(entry.id || "me")
            Backend.Social.open(entry.id || "me")
            break
        case "friends": Backend.Social.open(entry.id.split(":")[1] || "me"); break
        case "search": if (entry.query) Backend.Library.search(entry.query); break
        case "show": Backend.Library.openShow(entry.id); break
        case "settings": break   // S9/N2: local page, nothing to ask the backend for
        }
        if (entry.kind !== "settings") loadedRouteKey = routeKey
        const family = pageFamily(entry.kind)
        const reused = !!pageCache[family]
        const page = ensurePage(entry.kind)
        if (!page) return
        if (family === "tracks") { page.playlistId = itemId; page.ownPlaylist = Qt.binding(() => root.ownPlaylist) }
        else if (family === "profile") page.userId = itemId
        else if (family === "friends") page.route = itemId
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
        if (travel.running && page.sleeve) travel.awaited = page.sleeve
        stirGlass(3000)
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
        const room = flick.contentHeight - flick.height + flick.bottomMargin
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
    function goBack() {
        if (historyIndex <= 0) return
        rememberScroll()
        const from = pageLoader.item, to = history[historyIndex - 1]
        --historyIndex
        // The cover goes back to the place it left, if that place is still there.
        if (travel.origin && to.kind === "home" && from && from.sleeve && from.sleeve.visible) travel.back(from.sleeve)
        else travel.origin = null
        requestPage(to, -1, false)
    }
    function goForward() { if (historyIndex + 1 < history.length) { rememberScroll(); requestPage(history[++historyIndex], 1, false) } }
    function rememberQuery(query) {
        searchQuery = query
        if (searchBox.text !== query) searchBox.text = query
        if (historyIndex >= 0) history[historyIndex].query = query
        if (pageKind === "search") loadedRouteKey = "search:" + itemId + ":" + query
    }

    // What the open page puts on stage: where the lamp stands, how high, where the floor begins.
    readonly property var scene: pageLoader.item && pageLoader.item.stageAware === true ? pageLoader.item : null
    GlassBackdrop {
        id: glassBackdrop
        anchors.fill: parent
        mica: root.mica
        staged: true
        lampRect: root.scene ? root.scene.lampRect : Qt.rect(root.width * 0.56, -root.height * 0.22, root.width * 0.5, root.height * 0.5)
        lampLevel: root.scene ? root.scene.lampLevel : 0.7
        lampShift: root.scene ? root.scene.lampShift : 0
        beams: root.scene && root.scene.beams ? root.scene.beams : 0
        aside: root.scene && root.scene.aside ? root.scene.aside : 0
        horizon: root.scene ? root.scene.horizon : -1
        lampA: root.scene && root.scene.lampA ? root.scene.lampA : Theme.light.a
        lampB: root.scene && root.scene.lampB ? root.scene.lampB : Theme.light.b
    }
    // The open list's own cover lights the room; leaving it gives the light back to the song.
    CoverSampler {
        id: sampler
        source: !root.scene || root.pageKind === "home" || root.pageKind === "liked" || !root.visible ? ""
            : String(Backend.Library.currentImageUrl) !== "" ? Backend.Library.currentImageUrl : root.scene.arrivingArt || ""
    }
    Binding { target: Theme; property: "room"; value: root.visible && !root.nowPlayingVisible ? sampler.palette : null }
    function stirGlass(ms) {
        librarySidebar.glassSurface.stir(ms)
        player.glassSurface.stir(ms)
    }
    // While covers move under the glass it keeps looking; it closes its eyes when they settle.
    readonly property bool glassBusy: pageLoader.moving || travel.running || (pageLoader.item !== null && pageLoader.item.stirring === true)
    Binding { target: librarySidebar.glassSurface; property: "busy"; value: root.glassBusy }
    Binding { target: player.glassSurface; property: "busy"; value: root.glassBusy }
    readonly property alias player: player
    readonly property alias travel: travel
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
    RectangularShadow {
        z: librarySidebar.z - 0.5
        x: librarySidebar.x; y: librarySidebar.y
        width: librarySidebar.width; height: librarySidebar.height
        visible: Theme.relief.drawn
        radius: Theme.stage.dockRadius
        offset.y: Theme.px(14)
        blur: Theme.px(44)
        spread: -Theme.px(8)
        color: Theme.stage.shadow
    }
    LibrarySidebar {
        id: librarySidebar
        objectName: "librarySidebar"
        backdrop: glassBackdrop
        page: pageArea
        // Every size it takes is inside: opening it captures nothing new.
        region: Qt.rect(0, 0, Theme.stage.edge * 2 + Theme.stage.drawer, root.height)
        property real slide: root.libraryDrawer ? 1 : 0
        Behavior on slide { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Theme.stage.drawerMs; easing.type: Easing.OutQuint } }
        x: Theme.stage.edge
        y: root.libraryDrawer ? Theme.stage.strip : Theme.stage.dockTop
        z: root.libraryDrawer || slide > 0 ? 30 : 6
        width: Math.max(root.sideNow, Theme.stage.dock + (Theme.stage.drawer - Theme.stage.dock) * slide)
        height: root.height - y - Theme.stage.edge - remoteStrip.reserve
        openness: Math.max(0, Math.min(1, (width - Theme.stage.dock) / Math.max(1, Theme.stage.drawer - Theme.stage.dock)))
        rail: root.sidebarRail
        floating: root.libraryDrawer
        onRailToggled: root.toggleRail()
        currentPage: root.pageKind
        currentId: root.itemId
        onNavigate: (kind, itemId, owner) => { root.libraryDrawer = false; root.navigate(kind, itemId, owner) }
        onSettingsRequested: root.openSettings("")
        onSearchRequested: { root.libraryDrawer = false; root.focusSearch() }
    }
    // The drawer closes on a click anywhere else, or with Escape.
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: root.titleInset
        z: 29
        visible: root.libraryDrawer
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: root.libraryDrawer = false
        onWheel: wheel => wheel.accepted = true
    }
    Shortcut { sequence: "Ctrl+B"; enabled: root.visible; onActivated: root.toggleRail() }
    // The name of the piece under the pointer, at its side.
    Item {
        id: railTag
        objectName: "sidebarTag"
        readonly property bool shown: librarySidebar.rail && librarySidebar.tagText !== ""
        property string words: ""
        property real at: 0
        function take() { if (shown) { words = librarySidebar.tagText; at = librarySidebar.tagY } }
        onShownChanged: take()
        Connections { target: librarySidebar; function onTagTextChanged() { railTag.take() } function onTagYChanged() { railTag.take() } }
        z: 32
        enabled: false
        x: librarySidebar.x + Theme.stage.dock + Theme.px(10) + (shown ? 0 : -Theme.px(6))
        y: Math.round(librarySidebar.y + at - height / 2)
        width: Math.min(Theme.px(280), tagWords.implicitWidth + 2 * Theme.px(14))
        height: Theme.px(36)
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Math.max(1, Theme.motion.instant) } }
        Behavior on x { enabled: Theme.motion.scale > 0; NumberAnimation { duration: Theme.motion.fast; easing.type: Easing.OutCubic } }
        Rectangle {   // its beak
            width: Theme.px(12); height: width
            x: -width * 0.32
            anchors.verticalCenter: parent.verticalCenter
            rotation: 45
            radius: Theme.px(3)
            antialiasing: true
            color: Theme.surface2
        }
        Rectangle {
            anchors.fill: parent
            radius: Theme.px(12)
            color: Theme.surface2
            RectangularShadow { z: -1; anchors.fill: parent; radius: parent.radius; offset.y: Theme.px(6); blur: Theme.px(22); color: Theme.stage.shadow }
        }
        LibraryLabel {
            id: tagWords
            x: Theme.px(14)
            width: parent.width - 2 * x
            anchors.verticalCenter: parent.verticalCenter
            text: railTag.words
            font.weight: Theme.type.semibold
        }
    }
    Shortcut { sequence: "Escape"; enabled: root.libraryDrawer && root.visible; onActivated: root.libraryDrawer = false }
    // The strip: Atrás | Adelante at the page's left edge, the search at its right; one line, one material.
    ButtonBody {
        kind: "field"
        z: 6.5
        x: navigation.x; width: navigation.width
        y: searchBox.y; height: searchBox.height
        rim: Theme.controlBorder
    }
    Row {
        id: navigation
        objectName: "libraryNavigation"
        property bool veloNoDrag: true
        x: Theme.stage.left
        y: Theme.stage.stripY
        z: 7
        IconButton { id: backButton; glassLensEnabled: false; text: qsTr("Atrás"); iconSource: Qt.resolvedUrl("../icons/arrow_back.svg"); enabled: root.historyIndex > 0; onClicked: root.goBack() }
        IconButton { id: forwardButton; glassLensEnabled: false; text: qsTr("Adelante"); iconSource: Qt.resolvedUrl("../icons/arrow_back.svg"); flipIcon: true; enabled: root.historyIndex + 1 < root.history.length; onClicked: root.goForward() }
    }
    readonly property real searchLeftBare: navigation.x + navigation.width + Theme.searchBox.gap
    // T8: the window's sleep-timer indicator (TitleBar) sits just left of Ajustes; Main tells its
    // width here and the box keeps clear of it as of the buttons.
    property real titleTimerWidth: 0
    // With the panel away its button stays in the corner, and the row ends before it.
    readonly property real stripEnd: width - rightInset - chromeTrailing
        - (panelButton.visible && !sidePanelShown ? Theme.frame.margin + panelButton.width + Theme.space.md : Theme.stage.right)
    readonly property real titleTrailingReserve: width - stripEnd + Theme.space.md
    readonly property real searchRight: stripEnd
                                        - (titleTimerWidth > 0 ? titleTimerWidth + Theme.space.md : 0)
    SearchBox {
        id: searchBox
        objectName: "librarySearchBox"
        // A small pill beside the tools; it opens when it has the word.
        z: 7
        readonly property bool wide: field.activeFocus || text !== ""
        readonly property real roomy: Math.max(Theme.size.iconButton, root.searchRight - root.searchLeftBare)
        width: Math.min(roomy, wide ? Theme.stage.searchOpen : Theme.stage.searchRest)
        Behavior on width { enabled: Theme.motion.scale > 0 && searchBox.visible; NumberAnimation { duration: Theme.motion.base; easing.type: Easing.OutQuint } }
        height: Theme.searchBox.height
        x: root.searchRight - width
        y: navigation.y + Math.round((navigation.height - height) / 2)
        onSubmitted: query => root.showSearchResults(query)
        onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner)
    }
    readonly property alias searchBox: searchBox
    // Puts the «Reproduciendo» panel away and brings it back, always from the same corner: over the
    // panel while it is open, at the end of the row when it is not.
    IconButton {
        id: panelButton
        objectName: "sidePanelButton"
        variant: "glass"
        size: "md"
        z: 7
        visible: root.sidePanelAble
        property bool veloNoDrag: true
        text: root.sidePanelShown ? qsTr("Guardar el panel") : qsTr("Abrir el panel Reproduciendo")
        iconSource: root.sidePanelShown ? Qt.resolvedUrl("../icons/right_panel_close.svg") : Qt.resolvedUrl("../icons/right_panel_open.svg")
        x: root.width - root.chromeTrailing - Theme.frame.margin - width
        y: navigation.y + Math.round((navigation.height - height) / 2)
        onClicked: root.sidePanelWanted = !root.sidePanelWanted
    }
    Loader {
        id: audioNotice
        objectName: "audioSetupNotice"
        active: root.noticeOn
        visible: active
        x: Theme.stage.left
        y: Theme.stage.strip
        z: 7
        width: Math.max(0, root.width - x - Theme.stage.right - root.rightInset)
        height: item ? item.implicitHeight : 0
        sourceComponent: AudioSetupNotice { width: audioNotice.width }
    }
    // Motion (G2, A-LB1): when audio gets activated the notice fades out (`fast`, ease-in) while
    // its space is still reserved; then the space goes at once (one relayout) and the page,
    // pushed back down by a transform, glides up (`base`, ease-out). Only opacity and a
    // Translate; instant when the motion tokens are 0. Coming back mid-way restores everything.
    // Only when the user has to authorize: while the audio connects (or reconnects) it says nothing.
    readonly property bool noticeWanted: Backend.Account.signedIn && !Backend.Account.audioReady
        && Backend.Account.audioNeedsLogin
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
        // From edge to edge: the glass floats over it.
        anchors.fill: parent
        anchors.rightMargin: root.rightInset
        anchors.topMargin: root.noticeOn ? audioNotice.height + Theme.space.xl : 0
        anchors.bottomMargin: remoteStrip.reserve
        PageTransition {
            id: pageLoader
            onSwapRequested: root.activate()
            onSettled: root.evictPages()
            transform: Translate { id: noticeShift }
            width: parent.width
            height: parent.height
        }
        // The floor: what goes under the island goes out before it reaches it. It is part of the page,
        // so the island's glass sees it dark too.
        Rectangle {
            objectName: "floorVeil"
            anchors.bottom: parent.bottom
            width: parent.width
            height: Theme.stage.reserve + Theme.stage.floorVeil
            visible: player.visible
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0) }
                GradientStop { position: Theme.stage.floorVeil / (Theme.stage.reserve + Theme.stage.floorVeil); color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.66) }
                GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96) }
            }
        }
    }
    // The ceiling: what scrolls under the top pieces goes dark before it reaches them.
    Rectangle {
        width: parent.width - root.rightInset
        height: Theme.stage.veil
        z: 5
        visible: opacity > 0
        opacity: root.scene && root.scene.veiled === false ? 0 : Math.min(1, root.pageScrollY / Theme.stage.strip)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.94) }
            GradientStop { position: 0.55; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.72) }
            GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0) }
        }
    }
    CoverTravel { id: travel; z: 4; anchors.fill: parent }
    // A cover that opens a list leaves its place and flies to where the sleeve will stand.
    function openFromCover(piece, kind, id, owner) {
        const to = Theme.stage.sleeve(root.width, root.height, root.rightInset)
        const lists = kind === "playlist" || kind === "album" || kind === "liked"
        if (lists && to.width > 0 && Theme.stage.travel > 0 && pageLoader.motionAllowed) travel.go(piece, to)
        else travel.origin = null
        navigate(kind, id, owner)
    }
    // The page's main scroller: the ceiling's shade, the title in the strip and the glass follow it.
    property Flickable activeScroller: null
    function syncActiveScroller() {
        activeScroller = pageLoader.item ? mainFlickable(pageLoader.item) : null
        // Their last row must clear the island.
        if (activeScroller && !root.scene) activeScroller.bottomMargin = Theme.stage.reserve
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
            return qsTr("Inicio")
        case "liked":
            return qsTr("Tus me gusta")
        case "playlist":
        case "album":
        case "show":
            return Backend.Library.currentTitle
        case "settings":
            return qsTr("Ajustes")
        case "friends":
            return qsTr("Amistades")
        case "search":
            return ""                       // the box beside it says it
        case "profile":
            return Backend.Library.profileDisplayName || Backend.Account.displayName || qsTr("Perfil")
        default:
            return Backend.Library.currentTitle
        }
    }
    // G5a-4: Inicio pins nothing (its stage scrolls away with the page).
    readonly property bool scrollHeaderPinned: pageScrollerAtTop
        && root.scene === null && pageKind !== "artist"
        && !(pageLoader.item && pageLoader.item.transitionsEditable)
        && scrollHeaderTitle !== ""
        && pageScrollY > Theme.glass.scrollHeaderThreshold
    onPageScrollYChanged: {
        stirGlass(160)
    }
    // G3: the pinned header is a band flush with the scroller's clip (top and sides); its title
    // sits on the page's own left edge (the scroller may bleed wider than the page).
    // G5a-4: a plain band, not a card: square, no rim, no shadow, merged with the bar above.
    // Past its own title, a page's name stands in the strip, beside Atrás | Adelante, over the ceiling's
    // shade: no bar of its own. (Lists, artists and podcasts bring theirs.)
    LibraryLabel {
        id: pageScrollHeader
        objectName: "pageScrollHeader"
        x: navigation.x + navigation.width + Theme.space.md
        y: Theme.stage.stripY
        height: navigation.height
        width: Math.max(0, searchBox.x - x - Theme.space.md)
        z: 7
        verticalAlignment: Text.AlignVCenter
        text: root.scrollHeaderTitle
        font.pixelSize: Theme.stage.foldedTitle
        font.weight: Font.ExtraBold
        font.letterSpacing: Theme.stage.foldedTitle * Theme.stage.tight
        opacity: root.scrollHeaderPinned ? 1 : 0
        visible: opacity > 0
        Accessible.ignored: true
        Behavior on opacity { NumberAnimation { duration: Math.max(1, Theme.p5b.fade) } }
    }
    // Contrato para el trabajador del perfil: ruta profile/me, sin abrir tracks anteriores.
    Component { id: homePage; HomePage { onViewRequested: view => player.toggleView(view); onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner); onQueueRequested: player.toggleView("queue"); rightInset: root.rightInset; stripFrom: navigation.x + navigation.width; stripTo: root.searchRight - Theme.stage.searchRest; stripNow: searchBox.x; onCoverOpened: (piece, kind, itemId, owner) => root.openFromCover(piece, kind, itemId, owner) } }
    Component { id: trackPage; TrackListPage { rightInset: root.rightInset; stripInset: navigation.x + navigation.width + Theme.space.sm; arrivingArt: travel.art; sleeveHidden: travel.running; onAddToPlaylistRequested: uri => root.addToPlaylistRequested(uri); onProfileRequested: userId => root.navigate("profile", userId, "") } }
    Component { id: profilePage; ProfilePage { onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner) } }
    Component { id: friendsPage; FriendsPage { onNavigate: (kind, itemId, owner) => root.navigate(kind, itemId, owner) } }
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
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.stage.strip
        anchors.bottomMargin: Theme.stage.edge + remoteStrip.reserve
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
        page: pageArea
        region: {
            const wide = Math.min(root.width, Theme.stage.islandView + 4 * Theme.stage.edge)
            const tall = Math.min(root.height, Theme.stage.islandViewH + Theme.stage.islandH + 4 * Theme.stage.islandGap)
            return Qt.rect(Math.round(Math.max(0, Math.min(root.width - wide, root.stageAxis - wide / 2))), root.height - tall, wide, tall)
        }
        // On the axis of what the page shows, and never over the dock.
        readonly property real axis: root.stageAxis
        maxWidth: 2 * Math.min(axis - Theme.stage.edge - Theme.stage.side - Theme.space.md, root.width - root.rightInset - Theme.stage.edge - axis)
        maxViewHeight: root.height - Theme.stage.islandH - Theme.stage.islandGap - Theme.stage.strip - remoteStrip.reserve
        sidePanelActive: root.sidePanelWanted
        onSidePanelToggled: root.sidePanelWanted = !root.sidePanelWanted
        z: 8
        x: axis - width / 2
        y: root.height - remoteStrip.reserve - Theme.stage.islandGap - height
        width: implicitWidth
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
        // She lives on the island: its top is her floor, as far as it is flat, and no further.
        x: player.x + Theme.stage.islandRadius
        width: Math.max(0, player.width - 2 * Theme.stage.islandRadius)
        height: parent.height
        z: 50
        active: Backend.Settings.mascotEnabled === true
        source: "../components/mascot/Mascot.qml"
        onLoaded: { item.floorY = Qt.binding(() => player.y); item.ceilingY = Qt.binding(() => root.titleInset)
            // On Inicio she sits on the stage; anywhere else, on the island.
            item.guestSpot = Qt.binding(() => pageLoader.item && pageLoader.item.stageGuest ? pageLoader.item.stageGuest : null) }
    }
    // E6: "Ver créditos" from the song menus of this view (Nav.showCredits).
    CreditsDialog { id: creditsDialog }
    readonly property alias creditsDialog: creditsDialog
    readonly property Item themeButton: librarySidebar.themeButton   // light/dark is born here (Main → ThemeReveal)
    Shortcut { sequence: "Alt+Left"; enabled: root.visible; onActivated: root.goBack() }
    Shortcut { sequence: "Alt+Right"; enabled: root.visible; onActivated: root.goForward() }
    Component.onCompleted: { noticeOn = noticeWanted; navigate("home", "", ""); Qt.callLater(() => { sideReady = true }) }
}
