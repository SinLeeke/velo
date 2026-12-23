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
import "../home/scene.js" as Scene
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
    readonly property rect lampRect: lamp
        ? Qt.rect(content.x + lamp.spot.x, content.y + lamp.section.y + lamp.spot.y, lamp.spot.width, lamp.spot.height)
        : onStage
        ? Qt.rect(stageSet.middle - heroSide * 1.45, stageSet.floorY - heroSide * 1.12, heroSide * 2.9, heroSide * 1.25)
        : Qt.rect(width * 0.2, -height * 0.2, width * 0.6, height * 0.5)
    readonly property real lampLevel: {
        if (!lamp) return 1 - Theme.stage.readingDim * Math.min(1, scrolled / Math.max(1, stageSet.floorY))
        const middle = lampRect.y + lampRect.height / 2 - scrolled
        return Theme.scenes.glow * lamp.level * (1 - Theme.stage.readingDim * Math.min(1, Math.abs(middle - height * 0.46) / Math.max(1, height * 0.62)))
    }
    readonly property real lampShift: -scrolled
    readonly property real horizon: lamp ? (lamp.floorAt >= 0 ? content.y + lamp.section.y + lamp.floorAt : -1) : onStage ? stageSet.floorY : -1
    readonly property real beams: lamp ? lamp.beam : onStage ? 1 - Math.min(1, scrolled / Math.max(1, stageSet.floorY)) : 0
    // The light goes on under the stage: the scene that stands where one looks has the lamp behind it,
    // in the colours of the cover it holds up. Nothing here runs unless the page moves.
    property var lamps: []                           // home/SceneLight, one per scene
    readonly property SceneLight lamp: {
        const eye = scrolled + height * Theme.scenes.gaze - content.y
        let best = null
        for (const l of lamps)
            if (l.section.visible && l.section.height > 0 && l.section.y <= eye && (!best || l.section.y > best.section.y)) best = l
        return best
    }
    CoverSampler { id: lampSampler; source: page.visible && Theme.tintUi && page.lamp ? page.lamp.art : "" }
    readonly property var lampTrio: lampSampler.palette ? Scene.lights(lampSampler.palette, Theme.dark) : null
    property real tinted: lampTrio ? 1 : 0
    property color tintA: Theme.light.a
    property color tintB: Theme.light.b
    onLampTrioChanged: if (lampTrio) { tintA = lampTrio.a; tintB = lampTrio.b }
    Behavior on tinted { enabled: page.effectsAllowed && Theme.scenes.tint > 0; NumberAnimation { duration: Theme.scenes.tint; easing.type: Easing.InOutSine } }
    Behavior on tintA { enabled: page.effectsAllowed && Theme.scenes.tint > 0; ColorAnimation { duration: Theme.scenes.tint; easing.type: Easing.InOutSine } }
    Behavior on tintB { enabled: page.effectsAllowed && Theme.scenes.tint > 0; ColorAnimation { duration: Theme.scenes.tint; easing.type: Easing.InOutSine } }
    function mixed(from, to, t) { return t <= 0 ? from : t >= 1 ? to : Qt.rgba(from.r + (to.r - from.r) * t, from.g + (to.g - from.g) * t, from.b + (to.b - from.b) * t, 1) }
    readonly property color lampA: mixed(Theme.light.a, tintA, tinted)
    readonly property color lampB: mixed(Theme.light.b, tintB, tinted)
    readonly property real unit: Theme.scenes.unit(width, height)
    // How far down the page has been brought above the island: what stands higher has been seen.
    readonly property real reach: scrolled + height - Theme.stage.reserve * 0.8 - content.y
    function sees(section) { return section.visible && section.y < scrolled + height - content.y && section.y + section.height > scrolled - content.y }
    readonly property real aside: stageSet.sway
    readonly property bool stirring: (onStage && scrolled < height && stageSet.stirring) || madeList.moving || mixList.moving || playlistList.moving || tinted !== (lampTrio ? 1 : 0)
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
    readonly property bool steady: !viewport.moving && !viewportWheel.gliding
    // A scene the keyboard reaches stands whole between the strip and the island.
    function bring(section) {
        const top = content.y + section.y, bottom = top + section.height
        if (top >= scrolled && bottom <= scrolled + height - Theme.stage.reserve) return
        // Clear of the strip if it fits; if not, its foot wins, but never over half of its title.
        const to = Math.max(top - Theme.stage.strip, Math.min(bottom - height + Theme.stage.reserve, top - Theme.stage.strip * 0.5))
        viewport.contentY = viewport.originY + Math.max(0, Math.min(to, viewport.contentHeight - height))
    }
    // The scenes' menu, built the first time one is asked for.
    function openMenu(piece, of, x, y) {
        sceneMenu.active = true
        sceneMenu.item.openItem(piece, x, y, { kind: of.kind, uri: of.uri, mediaTitle: of.name, owned: of.owned })
    }
    Loader { id: sceneMenu; active: false; sourceComponent: TrackMenu { objectName: "homeSceneMenu" } }
    readonly property int shelfBleed: Theme.library.cardBleed + Theme.space.xs

    property bool entrancePlayed: false
    function openOnce() {
        if (entrancePlayed) return
        entrancePlayed = true
        stageSet.enter()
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
    // As loud as the stage's, and they come up the same way when their scene comes into view.
    component SectionHeading: SceneTitle {
        size: Math.round(Theme.scenes.title * page.unit)
        moves: page.effectsAllowed
        seen: page.entrancePlayed && parent !== null && parent.visible && parent.y + y < page.reach
    }

    // One-shot entrance of a section, when it first comes into view (never replays on scroll); until
    // then it waits unseen. `seen` is for the scenes that make their own entrance.
    // Under reduceMotion: zero displacement (shift.y stays 0), optional short opacity fade only.
    component ShelfEntrance: QtObject {
        id: shelfAnim
        property Item item: null
        property Translate shift: null
        property bool done: false
        readonly property bool seen: page.entrancePlayed && item !== null && item.visible && item.y < page.reach
        readonly property bool waits: !done && page.interactionAllowed && !Theme.reduceMotion && shift !== null
        property Binding hush: Binding { target: shelfAnim.item; property: "opacity"; value: 0; when: shelfAnim.waits; restoreMode: Binding.RestoreBindingOrValue }
        onSeenChanged: if (seen) begin(0)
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
            item.opacity = 0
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
                    sourceComponent: TrackMenu {
                        objectName: "homeCastMenu"
                        function openFor(piece, of, x, y) {
                            if (!of || of.kind === "liked") return
                            openItem(piece, x, y, {
                                kind: of.kind, uri: of.uri, mediaTitle: of.name, albumId: of.albumId,
                                artistId: of.kind === "artist" ? of.objectId : of.artistId, artistsJson: of.artistsJson, owned: of.owned
                            })
                        }
                    }
                }
                NumberAnimation { id: shelfScroll; target: viewport; property: "contentY"; to: viewport.originY + stageSet.height - Theme.stage.strip; duration: Math.max(1, Theme.stage.travel); easing.type: Easing.InOutCubic }
            }

            // «Hecho para ti»: doors; the one that opens is the scene, and its cover lights the room.
            Column {
                id: madeSection
                width: parent.width
                topPadding: Theme.scenes.air
                spacing: Theme.scenes.titleGap
                visible: madeList.count > 0 || Backend.Player.djAvailable
                SceneLight { page: page; section: madeSection; art: madeList.light; spot: Qt.rect(madeList.lampSpot.x, madeList.y + madeList.lampSpot.y, madeList.lampSpot.width, madeList.lampSpot.height); floorAt: madeList.y + madeList.tall }
                SectionHeading { text: qsTr("Hecho para ti") }
                SceneDoors {
                    id: madeList
                    objectName: "home_madeList"
                    width: parent.width
                    unit: page.unit
                    model: Backend.Library.madeForYou
                    dj: Backend.Player.djAvailable
                    effectsAllowed: page.effectsAllowed
                    steady: page.steady
                    inView: page.sees(madeSection)
                    seen: page.entrancePlayed && madeSection.y + y + tall * 0.25 < page.reach
                    onActiveFocusChanged: if (activeFocus) page.bring(madeSection)
                    onOpened: (piece, playlistId) => page.coverOpened(piece, "playlist", playlistId, "Spotify")
                    onMenuRequested: (piece, entry, x, y) => page.openMenu(piece, entry, x, y)
                }
            }

            // «Radios para ti»: the dial, from edge to edge.
            Column {
                id: mixSection
                width: parent.width
                topPadding: Theme.scenes.air
                spacing: Theme.scenes.titleGap
                visible: Backend.Library.forYouAvailable && mixList.count > 0
                SceneLight { page: page; section: mixSection; art: mixList.light; level: 0.95; spot: Qt.rect(mixList.lampSpot.x, mixList.y + mixList.lampSpot.y, mixList.lampSpot.width, mixList.lampSpot.height) }
                SectionHeading { text: qsTr("Radios para ti") }
                SceneDial {
                    id: mixList
                    objectName: "home_mixList"
                    x: -content.x
                    width: page.width
                    from: content.x
                    room: page.contentWidth
                    unit: page.unit
                    model: Backend.Library.forYou
                    lightA: page.lampA
                    lightB: page.lampB
                    effectsAllowed: page.effectsAllowed
                    steady: page.steady
                    inView: page.sees(mixSection)
                    seen: page.entrancePlayed && mixSection.y + y + height * 0.3 < page.reach
                    onActiveFocusChanged: if (activeFocus) page.bring(mixSection)
                }
            }

            // «Tus playlists»: the crate.
            Column {
                id: playlistSection
                width: parent.width
                topPadding: Theme.scenes.air
                spacing: Theme.scenes.titleGap
                visible: playlistList.count > 0
                SceneLight { page: page; section: playlistSection; art: playlistList.light; level: 1.2; beam: 0.12; spot: Qt.rect(playlistList.lampSpot.x, playlistList.y + playlistList.lampSpot.y, playlistList.lampSpot.width, playlistList.lampSpot.height); floorAt: playlistList.y + playlistList.floorY - playlistList.side * 0.1 }
                SectionHeading { text: qsTr("Tus playlists") }
                SceneCrate {
                    id: playlistList
                    objectName: "home_playlistList"
                    width: parent.width
                    unit: page.unit
                    model: Backend.Library.playlists
                    lightA: page.lampA
                    lightB: page.lampB
                    effectsAllowed: page.effectsAllowed
                    steady: page.steady
                    inView: page.sees(playlistSection)
                    seen: page.entrancePlayed && playlistSection.y + y + side * 0.6 < page.reach
                    onActiveFocusChanged: if (activeFocus) page.bring(playlistSection)
                    onOpened: (piece, playlistId, owner) => page.coverOpened(piece, "playlist", playlistId, owner)
                    onMenuRequested: (piece, entry, x, y) => page.openMenu(piece, entry, x, y)
                }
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
