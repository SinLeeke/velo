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

    property alias greeting: greetingHeader.title
    property alias greetingPhrase: greetingHeader.subtitle
    property alias greetingItem: greetingHeader
    function updateGreeting(date, randomFn) {
        greetingHeader.update(date, randomFn)
    }

    property bool entrancePlayed: false
    function openOnce() {
        updateGreeting()
        if (entrancePlayed) return
        entrancePlayed = true
        greetingHeader.enter()
        let order = 0
        const shelves = [quickEntrance, madeEntrance, mixEntrance, recentEntrance,
                         playlistEntrance, artistEntrance, topEntrance, recEntrance]
        for (let i = 0; i < shelves.length; ++i) {
            if (shelves[i].item && shelves[i].item.visible) {
                shelves[i].begin(order)
                ++order
            }
        }
    }
    Component.onCompleted: if (visible) openOnce(); else updateGreeting()
    onVisibleChanged: if (visible) openOnce()

    // R3 / D1: only sections that are actually visible count as content, so a hidden shelf
    // (such as cached mixes while forYouAvailable is false) never hides the loading skeleton.
    readonly property bool hasContent: quickRepeater.count > 0
        || madeList.count > 0 || Backend.Player.djAvailable
        || (Backend.Library.forYouAvailable && mixList.count > 0)
        || recentList.count > 0 || playlistList.count > 0 || artistList.count > 0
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
        font.pixelSize: Theme.type.heading
        font.letterSpacing: Theme.type.tracking(Theme.type.heading)
        font.weight: Theme.type.semibold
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
        property real centerY: Theme.space.xs + Theme.library.cardWidth / 2
        property real step: Theme.library.cardWidth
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
            x: Theme.space.sm
            y: arrows.centerY - height / 2
            shown: arrows.hovered && arrows.list !== null && !arrows.list.atXBeginning
            onClicked: arrows.advance(-1)
        }
        ShelfArrow {
            objectName: "shelfForward"
            forward: true
            x: arrows.width - width - Theme.space.sm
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
        x: -page.shelfBleed
        width: page.width + 2 * page.shelfBleed
        height: page.height
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true
        contentHeight: content.height + Theme.space.xxl
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LibraryScrollBar {}

        // P5a: time-of-day wash behind the greeting (dawn ink blue, morning warm, afternoon
        // neutral, night deep teal), fading down into the page. It follows GreetingStore.slot,
        // so it is decided on open and at a slot boundary only (Greeting's one-shot timer), and
        // that change crossfades once (a fade: kept by Reducir movimiento, instant in Modo
        // rendimiento). Static gradients: nothing runs at rest. Scrolls away with the greeting.
        Item {
            id: wash
            objectName: "homeWash"
            readonly property string slot: GreetingStore.slot
            width: viewport.width
            height: Theme.p5a.washHeight
            Repeater {
                model: ["dawn", "morning", "afternoon", "night"]
                delegate: ShaderEffect {   // dissolves at the sides too: no edge against the panels
                    required property string modelData
                    readonly property color tone: Theme.p5a.wash[modelData]
                    readonly property real alpha: Theme.p5a.washAlpha[modelData]
                    objectName: "homeWash_" + modelData
                    width: wash.width
                    height: wash.height
                    opacity: wash.slot === modelData ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        enabled: Theme.p5a.washFade > 0 && page.visible
                        OpacityAnimator { duration: Theme.p5a.washFade; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                    }
                    property var source: null
                    property real strength: alpha
                    property real art: 0
                    property real radius: 0
                    property real hold: 0
                    property real sides: 0.22
                    property size size: Qt.size(width, height)
                    property color colorA: tone
                    property color colorB: tone
                    fragmentShader: Qt.resolvedUrl("shaders/herowash.frag.qsb")
                }
            }
        }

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
            x: page.shelfBleed
            width: page.width - Theme.space.md
            spacing: Theme.space.xxl

            // H1: time-of-day display greeting + phrase, choreographed once per open.
            Greeting {
                id: greetingHeader
                width: parent.width
                effectsAllowed: page.interactionAllowed
            }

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
                Grid {
                    width: parent.width
                    columns: quickGrid.columns
                    columnSpacing: Theme.space.md
                    rowSpacing: Theme.space.md
                    Repeater {
                        model: page.firstLoad ? Theme.library.skeletonTiles * 2 : 0
                        delegate: Skeleton {
                            width: quickGrid.tileWidth
                            height: Theme.home.quickTile
                            radius: Theme.radius.md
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
                            delegate: SkeletonCard { width: Theme.library.cardWidth }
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

            // "Acceso rápido": first 8 shortcuts, 4x2 (2 columns when narrow), with immediate
            // hover/press scale (1.02 / 0.98), soft shadow and focus ring.
            Grid {
                id: quickGrid
                objectName: "home_quickGrid"
                width: parent.width
                visible: quickRepeater.count > 0
                columns: width >= Theme.home.quickWideWidth ? 4 : 2
                columnSpacing: Theme.space.md
                rowSpacing: Theme.space.md
                readonly property real tileWidth: (width - (columns - 1) * columnSpacing) / columns
                transform: Translate { id: quickShift }
                ShelfEntrance { id: quickEntrance; item: quickGrid; shift: quickShift }

                Repeater {
                    id: quickRepeater
                    model: Backend.Library.quickAccess
                    delegate: LibraryButton {
                        id: tile
                        objectName: "homeQuickTile" + index
                        required property int index
                        required property string kind
                        required property string objectId
                        required property string name
                        required property string imageUrl
                        required property string uri
                        visible: index < Theme.home.quickCount
                        readonly property string label: kind === "liked" ? qsTr("Tus me gusta") : name
                        width: quickGrid.tileWidth
                        height: Theme.home.quickTile
                        leftPadding: 0
                        text: label
                        Accessible.role: Accessible.Button
                        Accessible.name: label
                        onActiveFocusChanged: if (activeFocus) viewport.revealItem(tile)

                        scale: !page.effectsAllowed || !enabled ? 1
                            : down ? Theme.h1.shelfPressScale
                            : hovered ? Theme.h1.shelfHoverScale : 1
                        Behavior on scale {
                            enabled: page.effectsAllowed
                            ScaleAnimator {
                                id: tileScale
                                duration: Math.max(1, tile.down || tile.hovered ? Theme.motion.instant : Theme.motion.fast)
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.motion.easeOut
                            }
                        }
                        Connections {
                            target: page
                            function onEffectsAllowedChanged() { if (!page.effectsAllowed) tileScale.complete() }
                            function onInteractionAllowedChanged() { if (!page.interactionAllowed) { tileHoverFade.complete(); tileShadowFade.complete() } }
                        }

                        background: Rectangle {
                            radius: Theme.radius.md
                            // G5a-4: with Glass the tile is frosted glass (sheen + lens rim), not a solid card.
                            color: tile.visualFocus ? Theme.selection : Theme.g5.glass ? Theme.library.clearPaint : Theme.surface2
                            border.width: tile.visualFocus ? Theme.stroke.focus : 0
                            border.color: Theme.focusRing
                            RectangularShadow {
                                z: -1
                                anchors.fill: parent
                                radius: parent.radius
                                offset.y: Theme.elevation.raised.offsetY
                                blur: Theme.elevation.raised.blur
                                spread: Theme.elevation.raised.spread
                                visible: page.effectsAllowed
                                color: Qt.rgba(0, 0, 0, Theme.elevation.raised.alpha)
                                opacity: (tile.hovered || tile.visualFocus) && !tile.down ? 1 : 0
                                Behavior on opacity {
                                    enabled: page.interactionAllowed
                                    OpacityAnimator { id: tileShadowFade; duration: Math.max(1, tile.hovered ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: Theme.surface3
                                anchors.margins: tile.visualFocus ? Theme.stroke.focus : 0
                                visible: !Theme.g5.glass
                                opacity: tile.live ? 1 : 0
                                Behavior on opacity {
                                    enabled: page.interactionAllowed
                                    OpacityAnimator { id: tileHoverFade; duration: Math.max(1, tile.live ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                }
                            }
                            GlassSheen {
                                anchors.fill: parent
                                radius: parent.radius
                                rest: "frost"
                                hot: tile.hovered
                                down: tile.down
                            }
                            GlassLens {   // docs (Card): the rim bends, no swell
                                objectName: "homeQuickLens"
                                anchors.fill: parent
                                radius: parent.radius
                                rest: true
                                swell: false
                                hot: tile.hovered
                                down: tile.down
                            }
                        }
                        contentItem: Row {
                            spacing: Theme.space.md
                            LibraryArtwork {
                                visible: tile.kind !== "liked"
                                width: Theme.home.quickTile
                                height: width
                                source: visible ? tile.imageUrl : ""
                                fallback: tile.kind === "artist" ? Qt.resolvedUrl("../../icons/person.svg")
                                          : Qt.resolvedUrl("../../icons/library_music.svg")
                            }
                            Rectangle {
                                visible: tile.kind === "liked"
                                width: Theme.home.quickTile
                                height: width
                                radius: Theme.radius.md
                                gradient: Gradient {
                                    orientation: Gradient.Vertical
                                    GradientStop { position: 0; color: Theme.home.likedFrom }
                                    GradientStop { position: 1; color: Theme.home.likedTo }
                                }
                                IconImage {
                                    anchors.centerIn: parent
                                    source: Qt.resolvedUrl("../../icons/favorite_fill.svg")
                                    sourceSize: Qt.size(Theme.icon.lg, Theme.icon.lg)
                                    color: Theme.home.likedInk
                                }
                            }
                            LibraryLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, tile.width - Theme.home.quickTile - Theme.space.md - tile.rightPadding)
                                text: tile.label
                                font.weight: Theme.type.bold
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                            }
                        }
                        onClicked: {
                            if (kind === "liked") page.navigate("liked", "", "")
                            else page.navigate(kind, objectId, "")
                        }
                        // G3 (C): play / pause the shortcut's context. G5a-4: centred on the thumbnail
                        // (it used to sit at the tile's end, over the title).
                        HoverPlayButton {
                            objectName: "homeQuickPlay"
                            overlayLensEnabled: false
                            x: tile.leftPadding + (Theme.home.quickTile - width) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: Theme.g3.playTile
                            uri: tile.uri
                            name: tile.label
                            shown: tile.hovered || tile.visualFocus
                        }
                    }
                }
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
                    x: -page.shelfBleed
                    width: parent.width + 2 * page.shelfBleed
                    height: Theme.library.cardWidth + Theme.size.trackRow + Theme.space.md
                    leftMargin: Theme.space.xs
                    rightMargin: Theme.space.xs
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.madeForYou
                    header: Item {
                        width: Backend.Player.djAvailable ? Theme.library.cardWidth + madeList.spacing : 0
                        height: madeList.height
                        DjCard {
                            id: djCard
                            visible: Backend.Player.djAvailable
                            y: Theme.space.xs
                            width: Theme.library.cardWidth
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
                        width: Theme.library.cardWidth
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
                        onClicked: page.navigate("playlist", playlistId, "Spotify")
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
                    x: -page.shelfBleed
                    width: parent.width + 2 * page.shelfBleed
                    height: Theme.library.cardWidth + Theme.size.trackRow + Theme.space.md
                    leftMargin: Theme.space.xs
                    rightMargin: Theme.space.xs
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
                        width: Theme.library.cardWidth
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
                id: recentSection
                width: parent.width
                spacing: Theme.space.md
                visible: recentList.count > 0
                transform: Translate { id: recentShift }
                ShelfEntrance { id: recentEntrance; item: recentSection; shift: recentShift }
                HoverHandler { id: recentHover }
                SectionHeading { text: qsTr("Escuchado recientemente") }
                ListView {
                    id: recentList
                    objectName: "home_recentList"
                    x: -Theme.space.sm
                    width: parent.width + 2 * Theme.space.sm
                    height: Theme.size.playerBar + 2 * Theme.space.sm
                    leftMargin: Theme.space.sm
                    rightMargin: Theme.space.sm
                    orientation: ListView.Horizontal
                    spacing: Theme.space.md
                    reuseItems: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Backend.Library.recent
                    delegate: LibraryButton {
                        id: recentCard
                        objectName: "homeRecent" + index
                        required property int index
                        required property string title
                        required property string artist
                        required property string uri
                        required property string imageUrl
                        readonly property string uriKind: uri.split(":")[1] || ""
                        y: Theme.space.sm
                        width: Theme.size.coverMax
                        height: Theme.size.playerBar
                        text: title
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("%1, %2").arg(title).arg(artist)
                        Accessible.description: uriKind === "track" || uriKind === "episode" ? qsTr("Reproducir") : qsTr("Abrir")
                        onActiveFocusChanged: { if (activeFocus) { recentList.currentIndex = index; viewport.revealCard(recentList, index) } }

                        scale: !page.effectsAllowed || !enabled ? 1
                            : down ? Theme.h1.shelfPressScale
                            : hovered ? Theme.h1.shelfHoverScale : 1
                        Behavior on scale {
                            enabled: page.effectsAllowed
                            ScaleAnimator {
                                id: recentScale
                                duration: Math.max(1, recentCard.down || recentCard.hovered ? Theme.motion.instant : Theme.motion.fast)
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.motion.easeOut
                            }
                        }
                        Connections {
                            target: page
                            function onEffectsAllowedChanged() { if (!page.effectsAllowed) recentScale.complete() }
                            function onInteractionAllowedChanged() { if (!page.interactionAllowed) { recentHoverFade.complete(); recentShadowFade.complete() } }
                        }

                        background: Rectangle {
                            radius: Theme.radius.lg
                            color: recentCard.visualFocus ? Theme.selection : Theme.surface2
                            border.width: recentCard.visualFocus ? Theme.stroke.focus : 0
                            border.color: Theme.focusRing
                            RectangularShadow {
                                z: -1
                                anchors.fill: parent
                                radius: parent.radius
                                offset.y: Theme.elevation.raised.offsetY
                                blur: Theme.elevation.raised.blur
                                spread: Theme.elevation.raised.spread
                                visible: page.effectsAllowed
                                color: Qt.rgba(0, 0, 0, Theme.elevation.raised.alpha)
                                opacity: (recentCard.hovered || recentCard.visualFocus) && !recentCard.down ? 1 : 0
                                Behavior on opacity {
                                    enabled: page.interactionAllowed
                                    OpacityAnimator { id: recentShadowFade; duration: Math.max(1, recentCard.hovered ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: Theme.surface3
                                anchors.margins: recentCard.visualFocus ? Theme.stroke.focus : 0
                                opacity: recentCard.live ? 1 : 0
                                Behavior on opacity {
                                    enabled: page.interactionAllowed
                                    OpacityAnimator { id: recentHoverFade; duration: Math.max(1, recentCard.live ? Theme.motion.instant : Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                                }
                            }
                        }
                        contentItem: Row {
                            spacing: Theme.space.md
                            LibraryArtwork { width: Theme.size.trackRow; height: width; source: recentCard.imageUrl; anchors.verticalCenter: parent.verticalCenter }
                            Column {
                                width: Math.max(0, recentCard.width - Theme.size.trackRow - Theme.space.md - 2 * Theme.space.lg)
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.space.xs
                                LibraryLabel { width: parent.width; text: recentCard.title; font.weight: Theme.type.semibold }
                                LibraryLabel { width: parent.width; text: recentCard.artist; color: Theme.textSecondary; font.pixelSize: Theme.type.caption }
                            }
                        }
                        onClicked: Backend.Library.openLink(uri)
                        function queue() {
                            if (uriKind === "album" || uriKind === "playlist") Backend.Actions.addContextToQueue(uri)
                            else Backend.Library.addToQueue(uri)
                            page.queueRequested()
                        }
                        function openMenu(x, y) {
                            recentMenu.active = true
                            recentMenu.item.popup(recentCard, x, y)
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: point => recentCard.openMenu(point.position.x, point.position.y)
                        }
                        Keys.onMenuPressed: openMenu(width / 2, height / 2)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                                openMenu(width / 2, height / 2)
                                event.accepted = true
                                return
                            }
                            viewport.tabCard(recentList, event, index)
                        }
                        Loader {
                            id: recentMenu
                            active: false
                            sourceComponent: LibraryMenu {
                                objectName: "homeRecentMenu"
                                seedUri: recentCard.uri
                                Action { text: qsTr("Añadir a la cola"); onTriggered: recentCard.queue() }
                            }
                        }
                    }
                }
                ShelfArrows { pageViewport: viewport; list: recentList; hovered: recentHover.hovered; centerY: recentList.height / 2; step: Theme.size.coverMax }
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
                    x: -page.shelfBleed
                    width: parent.width + 2 * page.shelfBleed
                    height: Theme.library.cardWidth + Theme.size.trackRow + Theme.space.md
                    leftMargin: Theme.space.xs
                    rightMargin: Theme.space.xs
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
                        width: Theme.library.cardWidth
                        artSource: imageUrl
                        title: name
                        subtitle: owner
                        uri: "spotify:playlist:" + playlistId
                        owned: owner !== "" && owner === Backend.Account.displayName
                        onActiveFocusChanged: { if (activeFocus) { playlistList.currentIndex = index; viewport.revealCard(playlistList, index) } }
                        Keys.onPressed: event => viewport.tabCard(playlistList, event, index)
                        onClicked: page.navigate("playlist", playlistId, owner)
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
                    x: -page.shelfBleed
                    width: parent.width + 2 * page.shelfBleed
                    height: Theme.library.cardWidth + Theme.size.trackRow + Theme.space.md
                    leftMargin: Theme.space.xs
                    rightMargin: Theme.space.xs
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
                        width: Theme.library.cardWidth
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
