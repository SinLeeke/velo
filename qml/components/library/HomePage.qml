import QtQuick
import "../motion"
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Effects
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../home"
import "../skeleton"
import "../glass"
import ".."

Item {
    id: page
    signal navigate(string kind, string itemId, string owner)
    signal queueRequested()
    // A cover that opens a list: the library makes it travel to the front (else it just navigates).
    signal coverOpened(Item piece, string kind, string itemId, string owner)
    // ---- the stage (Library.qml): the page runs from edge to edge and says where its light goes.
    readonly property bool stageAware: true
    property real rightInset: 0
    property real stripFrom: Theme.stage.left
    property real stripTo: width
    property real stripNow: stripTo
    readonly property real contentWidth: Theme.stage.contentWidth(width, 0)
    signal viewRequested(string view)               // the island opens on its lyrics or its queue
    readonly property bool onStage: stageSet.count > 0
    readonly property real scrolled: Math.max(0, viewport.contentY - viewport.originY)
    readonly property real heroSide: stageSet.hero
    readonly property rect lampRect: onStage
        ? Qt.rect(stageSet.middle - heroSide * 1.45, stageSet.floorY - heroSide * 1.12, heroSide * 2.9, heroSide * 1.25)
        : Qt.rect(width * 0.2, -height * 0.2, width * 0.6, height * 0.5)
    readonly property real lampLevel: 1 - Theme.stage.readingDim * Math.min(1, scrolled / Math.max(1, stageSet.floorY))
    readonly property real lampShift: -scrolled
    readonly property real horizon: onStage ? stageSet.floorY : -1
    readonly property real beams: onStage ? 1 - Math.min(1, scrolled / Math.max(1, stageSet.floorY)) : 0
    readonly property real aside: stageSet.sway
    readonly property bool stirring: onStage && scrolled < height && stageSet.stirring
    readonly property alias arc: stageSet
    readonly property alias stageGuest: stageSet.stageGuest
    Keys.onShortcutOverride: event => {
        const w = page.Window.window
        if (event.key === Qt.Key_Space && w && w.activeFocusItem && w.activeFocusItem.activeFocusOnTab)
            event.accepted = true
    }

    readonly property var window: page.Window.window
    readonly property bool interactionAllowed: visible && Theme.interactionAllowed && !Theme.performanceMode
        && (!window || (window.visible && window.visibility !== Window.Minimized
            && (window.active || !Theme.pauseEffectsInBackground)))
    readonly property bool effectsAllowed: interactionAllowed && Theme.motion.scale > 0
    readonly property int shelfBleed: Theme.library.cardBleed + Theme.space.xs

    property bool entrancePlayed: false
    function openOnce() {
        if (entrancePlayed) return
        entrancePlayed = true
        let order = 0
        stageSet.enter()
        const shelves = [madeEntrance, mixEntrance,
                         playlistEntrance, artistEntrance, topEntrance, recEntrance]
        for (let i = 0; i < shelves.length; ++i) {
            if (shelves[i].item && shelves[i].item.visible) {
                shelves[i].begin(order)
                ++order
            }
        }
    }
    Component.onCompleted: if (visible) openOnce()
    onVisibleChanged: if (visible) openOnce()

    // R3 / D1: only sections that are actually visible count as content, so a hidden shelf
    // (such as cached mixes while forYouAvailable is false) never hides the loading skeleton.
    readonly property bool hasContent: stageSet.count > 0
        || madeList.count > 0 || Backend.Player.djAvailable
        || (Backend.Library.forYouAvailable && mixList.count > 0)
        || playlistList.count > 0 || artistList.count > 0
        || topList.count > 0 || recList.count > 0
    readonly property bool firstLoad: !hasContent && (Backend.Library.madeForYouStatus === "loading"
                                                      || Backend.Library.sidebarStatus === "loading")
    property string loadError: ""
    onFirstLoadChanged: if (firstLoad) loadError = ""
    onHasContentChanged: if (hasContent) loadError = ""
    Connections {
        target: Backend.Player
        function onError(message) {
            if (page.visible && !page.hasContent) page.loadError = message
        }
    }

    // Section titles match ArtistPage / ProfilePage / SearchPage typography and Narrator headings.
    component SectionHeading: LibraryLabel {
        font.pixelSize: Theme.stage.shelf
        font.letterSpacing: Theme.stage.shelf * -0.03
        font.weight: Font.ExtraBold
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    // One-shot container entrance per shelf (no nested delegate stagger, never replays on scroll).
    // Under reduceMotion: zero displacement (shift.y stays 0), optional short opacity fade only.
    component ShelfEntrance: QtObject {
        id: shelfAnim
        property Item item: null
        property Translate shift: null
        property bool done: false

        property Connections visibilityWatch: Connections {
            target: shelfAnim.item
            function onVisibleChanged() {
                if (page.entrancePlayed && !shelfAnim.done && shelfAnim.item && shelfAnim.item.visible)
                    shelfAnim.begin(0)
            }
        }
        property Connections stateWatch: Connections {
            target: page
            function onInteractionAllowedChanged() { if (!page.interactionAllowed) shelfAnim.settle() }
            function onEffectsAllowedChanged() { if (!page.effectsAllowed && fullRun.running) shelfAnim.settle() }
        }
        property Connections themeWatch: Connections {
            target: Theme
            function onReduceMotionChanged() { if (Theme.reduceMotion) shelfAnim.settle() }
            function onPerformanceModeChanged() { if (Theme.performanceMode) shelfAnim.settle() }
        }

        function begin(order) {
            if (done) return
            done = true
            if (!page.interactionAllowed || !item) return
            if (Theme.reduceMotion) {
                if (Theme.h1.reduceFade > 0)
                    fadeOnly.restart()
                return
            }
            if (!page.effectsAllowed || Theme.h1.shelfEnter <= 0 || !shift) return
            const delay = Theme.h1.shelfStart + Math.min(order, Theme.h1.shelfMaxOrder) * Theme.h1.shelfStep
            holdFade.duration = Math.max(1, delay)
            shift.y = Theme.h1.shelfRise
            fullRun.restart()
        }

        function settle() {
            if (fullRun.running) fullRun.stop()
            if (fadeOnly.running) fadeOnly.stop()
            if (item) item.opacity = 1
            if (shift) shift.y = 0
        }

        property SequentialAnimation fullRun: SequentialAnimation {
            OpacityAnimator { id: holdFade; target: shelfAnim.item; from: 0; to: 0 }
            ParallelAnimation {
                OpacityAnimator {
                    target: shelfAnim.item
                    from: 0; to: 1
                    duration: Math.max(1, Theme.h1.shelfEnter)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.h1.easeOutQuint
                }
                NumberAnimation {
                    target: shelfAnim.shift
                    property: "y"
                    from: Theme.h1.shelfRise; to: 0
                    duration: Theme.h1.shelfEnter
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.h1.easeOutQuint
                }
            }
        }
        property OpacityAnimator fadeOnly: OpacityAnimator {
            target: shelfAnim.item
            from: 0; to: 1
            duration: Math.max(1, Theme.h1.reduceFade)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
    }

    // Shelves advance immediately; vertical wheel belongs to the page viewport.
    component ShelfArrow: T.AbstractButton {
        id: arrow
        property bool forward: true
        property bool shown: false
        implicitWidth: Theme.library.shelfArrow
        implicitHeight: Theme.library.shelfArrow
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        enabled: shown
        opacity: shown ? 1 : 0
        Behavior on opacity {
            enabled: page.interactionAllowed
            OpacityAnimator { id: arrowFade; duration: Math.max(1, arrow.shown ? Theme.motion.fast : Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        scale: arrowLens.moves ? arrowLens.hostScale : !page.effectsAllowed ? 1 : pressed ? Theme.feel.pressScale : hovered ? Theme.h1.shelfHoverScale : 1
        Behavior on scale {
            enabled: page.effectsAllowed && !arrowLens.moves
            ScaleAnimator { id: arrowScale; duration: Math.max(1, arrow.pressed ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        Connections {
            target: page
            function onEffectsAllowedChanged() { if (!page.effectsAllowed) arrowScale.complete() }
            function onInteractionAllowedChanged() { if (!page.interactionAllowed) arrowFade.complete() }
        }
        Accessible.role: Accessible.Button
        Accessible.name: text
        text: forward ? qsTr("Ver más a la derecha") : qsTr("Ver más a la izquierda")
        background: Rectangle {
            radius: height / 2
            color: arrow.hovered ? Theme.surface3 : Theme.surface1
            border.width: Theme.stroke.hairline
            border.color: Theme.hairline
            RectangularShadow {
                z: -1
                anchors.fill: parent
                radius: parent.radius
                offset.y: Theme.elevation.raised.offsetY
                blur: Theme.elevation.raised.blur
                spread: Theme.elevation.raised.spread
                color: Theme.library.popoverShadow
            }
        }
        GlassLens {
            id: arrowLens
            parent: arrow.background
            anchors.fill: parent
            radius: parent.radius
            rest: arrow.shown
            hot: arrow.hovered && arrow.enabled
            down: arrow.down
            pressAt: Qt.point(arrow.pressX, arrow.pressY)
        }
        contentItem: Item {
            IconImage {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("../../icons/chevron_right.svg")
                sourceSize: Qt.size(Theme.icon.md, Theme.icon.md)
                rotation: arrow.forward ? 0 : 180
                color: Theme.text
            }
        }
    }

    component ShelfArrows: Item {
        id: arrows
        property ListView list: null
        property Flickable pageViewport: null
        property bool hovered: false
        property real centerY: Theme.space.xs + Theme.stage.card / 2
        property real step: Theme.stage.card
        parent: list
        width: list ? list.width : 0
        height: list ? list.height : 0
        function advance(direction) {
            const l = arrows.list
            const unit = step + l.spacing
            const by = Math.max(unit, Math.floor(l.width * Theme.library.shelfPage / unit) * unit)
            const min = l.originX, max = l.originX + Math.max(0, l.contentWidth - l.width)
            const to = Math.max(min, Math.min(max, l.contentX + direction * by))
            l.contentX = to
        }
        SmoothWheel { parent: arrows; forwardTo: viewportWheel }
        ShelfArrow {
            objectName: "shelfBack"
            forward: false
            x: Theme.stage.left - width / 2
            y: arrows.centerY - height / 2
            shown: arrows.hovered && arrows.list !== null && !arrows.list.atXBeginning
            onClicked: arrows.advance(-1)
        }
        ShelfArrow {
            objectName: "shelfForward"
            forward: true
            x: arrows.width - width - Theme.stage.right
            y: arrows.centerY - height / 2
            shown: arrows.hovered && arrows.list !== null && !arrows.list.atXEnd
            onClicked: arrows.advance(1)
        }
    }

    // Keep vertical clipping while giving edge cards room for their 1.02 hover scale and shadow.
    // Headings and artwork stay at x = 0 in page coordinates (matching ArtistPage / TrackListPage).
    Flickable {
        id: viewport
        SmoothWheel { id: viewportWheel; parent: viewport }
        objectName: "homeCardViewport"
        property bool veloNoDrag: false
        property bool veloNoDragSubtree: page.scrolled >= Theme.px(30)
        width: page.width
        height: page.height
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true
        contentHeight: content.y + content.height + Theme.stage.reserve + Theme.space.xxl
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LibraryScrollBar {}

        function revealItem(item) {
            if (!item) return
            const top = item.mapToItem(contentItem, 0, 0).y
            const bottom = top + item.height
            const target = top < contentY ? top : bottom > contentY + height ? bottom - height : contentY
            contentY = Math.max(originY, Math.min(target, originY + Math.max(0, contentHeight - height)))
        }
        function revealCard(list, index) {
            list.positionViewAtIndex(index, ListView.Contain)
            const top = list.mapToItem(viewport.contentItem, 0, 0).y
            const bottom = top + list.height
            const target = top < contentY ? top : bottom > contentY + height ? bottom - height : contentY
            contentY = Math.max(originY, Math.min(target, originY + Math.max(0, contentHeight - height)))
        }
        function tabCard(list, event, fromIndex) {
            const backwards = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
            if (event.key !== Qt.Key_Tab && !backwards) return
            const next = fromIndex + (backwards ? -1 : 1)
            if (next < 0 || next >= list.count) return
            list.currentIndex = next
            list.positionViewAtIndex(next, ListView.Contain)
            list.forceLayout()
            const item = list.itemAtIndex(next)
            if (item) {
                item.forceActiveFocus(backwards ? Qt.BacktabFocusReason : Qt.TabFocusReason)
                event.accepted = true
            }
        }

        Column {
            id: content
            x: Theme.stage.left
            y: page.onStage ? 0 : Theme.stage.titleTop
            width: page.contentWidth
            spacing: Theme.space.xl

            // F1: loading skeleton in the shape of the first sections (the quick access grid with
            // its exact tiles, then a shelf heading and its cards at their real size and inset), so
            // the shelves rise in where the plates stood. The shine is the window's shared clock
            // (Theme.skeleton): static in the background, with Reducir movimiento or Modo rendimiento.
            Column {
                objectName: "homeSkeleton"
                width: parent.width
                visible: page.firstLoad && page.loadError === ""
                spacing: Theme.space.xxl
                Accessible.role: Accessible.StaticText
                Accessible.name: qsTr("Cargando Inicio")
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.stage.arcGap
                    Repeater {
                        model: page.firstLoad ? 5 : 0
                        delegate: Skeleton {
                            required property int index
                            anchors.bottom: parent ? parent.bottom : undefined
                            width: page.heroSide * Math.pow(Theme.stage.arcRatio, Math.abs(index - 2))
                            height: width
                            radius: Theme.stage.sleeveRadius
                        }
                    }
                }
                Column {
                    width: parent.width
                    spacing: Theme.space.md
                    SkeletonText { width: Theme.size.coverMin; fontSize: Theme.type.heading }
                    Row {
                        x: -Theme.library.cardBleed
                        width: parent.width + Theme.library.cardBleed
                        height: childrenRect.height
                        clip: true
                        spacing: Theme.space.md
                        Repeater {
                            model: page.firstLoad ? Theme.library.skeletonCards : 0
                            delegate: SkeletonCard { width: Theme.stage.card }
                        }
                    }
                }
            }

            // P5a: error and empty Inicio with Veli (sad / asleep) and one way forward.
            Loader {
                objectName: "homeLoadError"
                width: parent.width
                active: page.loadError !== ""
                visible: active
                sourceComponent: EmptyState {
                    width: Math.min(Theme.p5a.emptyWidth, content.width)
                    centered: false
                    error: true
                    mood: "sad"
                    title: qsTr("No pudimos cargar Inicio")
                    message: page.loadError
                    actionText: qsTr("Volver a intentar")
                    onActionRequested: { page.loadError = ""; Backend.Library.loadHome() }
                }
            }
            Loader {
                objectName: "homeEmpty"
                width: parent.width
                active: !page.hasContent && !page.firstLoad && page.loadError === ""
                        && Backend.Library.madeForYouStatus !== "loading" && Backend.Library.sidebarStatus !== "loading"
                        && Backend.Account.signedIn
                visible: active
                sourceComponent: EmptyState {
                    width: Math.min(Theme.p5a.emptyWidth, content.width)
                    centered: false
                    mood: "sleep"
                    mascotPose: "listen"
                    title: qsTr("Inicio está en silencio")
                    message: qsTr("Escucha algo o guarda una playlist y tus estantes aparecerán aquí.")
                    actionText: qsTr("Volver a cargar")
                    onActionRequested: Backend.Library.loadHome()
                }
            }

            // The stage: from edge to edge and as tall as the window; the shelves begin under the fold.
            StageSet {
                id: stageSet
                x: -content.x
                width: page.width
                height: page.height - content.spacing - Theme.px(4)
                visible: count > 0
                stripFrom: page.stripFrom
                stripTo: page.stripTo
                stripNow: page.stripNow
                effectsAllowed: page.effectsAllowed
                atTop: page.scrolled < Theme.px(8)
                pageTop: page.scrolled
                playlistsKnown: playlistList.count > 0
                onFocused: viewport.contentY = viewport.originY
                onOpened: (piece, kind, objectId) => page.coverOpened(piece, kind, objectId, "")
                onNavigate: (kind, itemId) => page.navigate(kind, itemId, "")
                onViewRequested: view => page.viewRequested(view)
                onMenuRequested: (piece, entry, x, y) => { castMenu.active = true; castMenu.item.openFor(piece, entry, x, y) }
                onShelvesRequested: shelfScroll.restart()
                // A piece's menu, built the first time one is asked for.
                Loader {
                    id: castMenu
                    active: false
                    sourceComponent: LibraryMenu {
                        id: pieceMenu
                        objectName: "homeCastMenu"
                        property var entry: null
                        seedUri: entry ? entry.uri : ""
                        function openFor(piece, of, x, y) { entry = of; popup(piece, x, y) }
                        Action {
                            text: qsTr("Añadir a la cola")
                            enabled: pieceMenu.entry !== null && pieceMenu.entry.kind !== "artist"
                            onTriggered: {
                                const kind = pieceMenu.entry.kind
                                if (kind === "track" || kind === "episode") Backend.Library.addToQueue(pieceMenu.entry.uri)
                                else Backend.Actions.addContextToQueue(pieceMenu.entry.uri)
                                page.queueRequested()
                            }
                        }
                    }
                }
                NumberAnimation { id: shelfScroll; target: viewport; property: "contentY"; to: viewport.originY + stageSet.height - Theme.stage.strip; duration: Math.max(1, Theme.stage.travel); easing.type: Easing.InOutCubic }
            }

            // "Hecho para ti": led by DjCard (untouched inside) when DJ is available.
            Column {
                id: madeSection
                width: parent.width
                spacing: Theme.space.md
                visible: madeList.count > 0 || Backend.Player.djAvailable
                transform: Translate { id: madeShift }
                ShelfEntrance { id: madeEntrance; item: madeSection; shift: madeShift }
                HoverHandler { id: madeHover }
                SectionHeading { text: qsTr("Hecho para ti") }
                ListView {
                    id: madeList
                    objectName: "home_madeList"
                    x: -content.x
                    width: page.width
                    height: Theme.stage.card + Theme.size.trackRow + Theme.space.md
                    leftMargin: content.x - Theme.space.sm
                    rightMargin: Theme.stage.right
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.madeForYou
                    header: Item {
                        width: Backend.Player.djAvailable ? Theme.stage.card + madeList.spacing : 0
                        height: madeList.height
                        DjCard {
                            id: djCard
                            visible: Backend.Player.djAvailable
                            y: 0                // its art stands on the same line as the cards beside it
                            width: Theme.stage.card
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    madeList.positionViewAtBeginning()
                                    viewport.revealItem(djCard)
                                }
                            }
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier) && madeList.count > 0) {
                                    madeList.currentIndex = 0
                                    madeList.positionViewAtIndex(0, ListView.Contain)
                                    madeList.forceLayout()
                                    const first = madeList.itemAtIndex(0)
                                    if (first) {
                                        first.forceActiveFocus(Qt.TabFocusReason)
                                        event.accepted = true
                                    }
                                }
                            }
                        }
                    }
                    delegate: HomeShelfCard {
                        id: madeCard
                        required property int index
                        required property string playlistId
                        required property string name
                        required property string description
                        required property string imageUrl
                        y: Theme.space.xs
                        width: Theme.stage.card
                        artSource: imageUrl
                        title: name
                        subtitle: description.replace(/<[^>]*>/g, "")
                        uri: "spotify:playlist:" + playlistId
                        onActiveFocusChanged: { if (activeFocus) { madeList.currentIndex = index; viewport.revealCard(madeList, index) } }
                        Keys.onPressed: event => {
                            const backwards = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
                            if (backwards && index === 0 && Backend.Player.djAvailable && madeList.headerItem) {
                                const dj = madeList.headerItem.children[0]
                                if (dj && dj.visible) {
                                    madeList.positionViewAtBeginning()
                                    dj.forceActiveFocus(Qt.BacktabFocusReason)
                                    event.accepted = true
                                    return
                                }
                            }
                            viewport.tabCard(madeList, event, index)
                        }
                        onClicked: page.coverOpened(madeCard.art, "playlist", playlistId, "Spotify")
                    }
                }
                ShelfArrows { pageViewport: viewport; list: madeList; hovered: madeHover.hovered }
            }

            Column {
                id: mixSection
                width: parent.width
                spacing: Theme.space.md
                visible: Backend.Library.forYouAvailable && mixList.count > 0
                transform: Translate { id: mixShift }
                ShelfEntrance { id: mixEntrance; item: mixSection; shift: mixShift }
                HoverHandler { id: mixHover }
                SectionHeading { text: qsTr("Radios para ti") }
                ListView {
                    id: mixList
                    objectName: "home_mixList"
                    x: -content.x
                    width: page.width
                    height: Theme.stage.card + Theme.size.trackRow + Theme.space.md
                    leftMargin: content.x - Theme.space.sm
                    rightMargin: Theme.stage.right
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.forYou
                    delegate: HomeShelfCard {
                        id: mixCard
                        required property int index
                        required property string mixId
                        required property string name
                        required property string imageUrl
                        required property var model
                        y: Theme.space.xs
                        width: Theme.stage.card
                        title: name === "" ? qsTr("Radio para ti") : name
                        subtitle: model.subtitle === "" ? qsTr("Inspirada en lo que escuchas") : qsTr("Radio · %1").arg(model.subtitle)
                        artSource: imageUrl
                        playable: true
                        onPlayRequested: Backend.Library.playMix(mixId)
                        onActiveFocusChanged: { if (activeFocus) { mixList.currentIndex = index; viewport.revealCard(mixList, index) } }
                        Keys.onPressed: event => viewport.tabCard(mixList, event, index)
                        onClicked: Backend.Library.playMix(mixId)
                    }
                }
                ShelfArrows { pageViewport: viewport; list: mixList; hovered: mixHover.hovered }
            }

            Column {
                id: playlistSection
                width: parent.width
                spacing: Theme.space.md
                visible: playlistList.count > 0
                transform: Translate { id: playlistShift }
                ShelfEntrance { id: playlistEntrance; item: playlistSection; shift: playlistShift }
                HoverHandler { id: playlistHover }
                SectionHeading { text: qsTr("Tus playlists") }
                ListView {
                    id: playlistList
                    objectName: "home_playlistList"
                    x: -content.x
                    width: page.width
                    height: Theme.stage.card + Theme.size.trackRow + Theme.space.md
                    leftMargin: content.x - Theme.space.sm
                    rightMargin: Theme.stage.right
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.playlists
                    delegate: HomeShelfCard {
                        id: playlistCard
                        required property int index
                        required property string playlistId
                        required property string name
                        required property string owner
                        required property string imageUrl
                        objectName: index === 0 ? "homeFirstPlaylistCard" : ""
                        y: Theme.space.xs
                        width: Theme.stage.card
                        artSource: imageUrl
                        title: name
                        subtitle: owner
                        uri: "spotify:playlist:" + playlistId
                        owned: owner !== "" && owner === Backend.Account.displayName
                        onActiveFocusChanged: { if (activeFocus) { playlistList.currentIndex = index; viewport.revealCard(playlistList, index) } }
                        Keys.onPressed: event => viewport.tabCard(playlistList, event, index)
                        onClicked: page.coverOpened(playlistCard.art, "playlist", playlistId, owner)
                    }
                }
                ShelfArrows { pageViewport: viewport; list: playlistList; hovered: playlistHover.hovered }
            }

            Column {
                id: artistSection
                width: parent.width
                spacing: Theme.space.md
                visible: artistList.count > 0
                transform: Translate { id: artistShift }
                ShelfEntrance { id: artistEntrance; item: artistSection; shift: artistShift }
                HoverHandler { id: artistHover }
                SectionHeading { text: qsTr("Tus artistas más escuchados") }
                ListView {
                    id: artistList
                    objectName: "home_artistList"
                    x: -content.x
                    width: page.width
                    height: Theme.stage.card + Theme.size.trackRow + Theme.space.md
                    leftMargin: content.x - Theme.space.sm
                    rightMargin: Theme.stage.right
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.topArtists
                    delegate: HomeShelfCard {
                        id: artistCard
                        required property int index
                        required property string artistId
                        required property string name
                        required property string imageUrl
                        y: Theme.space.xs
                        width: Theme.stage.card
                        artSource: imageUrl
                        title: name
                        subtitle: qsTr("Artista")
                        portrait: true
                        uri: "spotify:artist:" + artistId
                        onActiveFocusChanged: { if (activeFocus) { artistList.currentIndex = index; viewport.revealCard(artistList, index) } }
                        Keys.onPressed: event => viewport.tabCard(artistList, event, index)
                        onClicked: page.navigate("artist", artistId, "")
                    }
                }
                ShelfArrows { pageViewport: viewport; list: artistList; hovered: artistHover.hovered }
            }

            Column {
                id: topSection
                width: parent.width
                spacing: Theme.space.md
                visible: topList.count > 0
                property bool expanded: false
                readonly property int shown: expanded ? topList.count : Math.min(topList.count, Theme.home.topTracksShown)
                transform: Translate { id: topShift }
                ShelfEntrance { id: topEntrance; item: topSection; shift: topShift }
                SectionHeading { text: qsTr("Tus canciones más escuchadas") }
                TextMetrics { id: topNumber; text: "00"; font.family: Theme.family; font.pixelSize: Theme.type.body; font.features: Theme.tabularFeatures }
                ListView {
                    id: topList
                    width: parent.width
                    height: parent.shown * Theme.size.trackRow
                    interactive: false
                    clip: true
                    reuseItems: true
                    model: Backend.Library.topTracks
                    delegate: TrackRow {
                        id: topRow
                        width: topList.width - Theme.space.sm
                        visible: index < topList.parent.shown
                        numberWidth: Math.ceil(topNumber.advanceWidth)
                        titleWidth: Math.max(0, width - 2 * Theme.trackList.rowInset - numberWidth - Theme.trackList.rowArt
                                    - Theme.trackList.trailingWidth - 5 * Theme.space.md)
                        albumWidth: 0
                        addedWidth: 0
                        onActiveFocusChanged: if (activeFocus) viewport.revealItem(topRow)
                        playAction: i => Backend.Library.playTopTrack(i)
                    }
                }
                LibraryButton {
                    visible: topList.count > Theme.home.topTracksShown
                    text: parent.expanded ? qsTr("Ver menos") : qsTr("Ver más canciones")
                    onClicked: parent.expanded = !parent.expanded
                }
            }

            Column {
                id: recSection
                width: parent.width
                spacing: Theme.space.md
                visible: recList.count > 0
                property bool expanded: false
                readonly property int shown: expanded ? recList.count : Math.min(recList.count, Theme.home.topTracksShown)
                transform: Translate { id: recShift }
                ShelfEntrance { id: recEntrance; item: recSection; shift: recShift }
                SectionHeading { text: qsTr("Recomendado para ti") }
                TextMetrics { id: recNumber; text: "00"; font.family: Theme.family; font.pixelSize: Theme.type.body; font.features: Theme.tabularFeatures }
                ListView {
                    id: recList
                    width: parent.width
                    height: parent.shown * Theme.size.trackRow
                    interactive: false
                    clip: true
                    reuseItems: true
                    model: Backend.Library.recommendedTracks
                    delegate: TrackRow {
                        id: recRow
                        width: recList.width - Theme.space.sm
                        visible: index < recList.parent.shown
                        numberWidth: Math.ceil(recNumber.advanceWidth)
                        titleWidth: Math.max(0, width - 2 * Theme.trackList.rowInset - numberWidth - Theme.trackList.rowArt
                                    - Theme.trackList.trailingWidth - 5 * Theme.space.md)
                        albumWidth: 0
                        addedWidth: 0
                        onActiveFocusChanged: if (activeFocus) viewport.revealItem(recRow)
                        playAction: i => Backend.Library.playRecommendedTrack(i)
                    }
                }
                LibraryButton {
                    visible: recList.count > Theme.home.topTracksShown
                    text: parent.expanded ? qsTr("Ver menos") : qsTr("Ver más canciones")
                    onClicked: parent.expanded = !parent.expanded
                }
            }
        }
    }
}
