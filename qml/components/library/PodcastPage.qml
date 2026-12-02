import QtQuick
import "../motion"
import "../skeleton"
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import ".."

// S9/N3: minimal podcast page (Library.openShow → currentKind "show"). Header from the current*
// properties; episodes come in Library.tracks with its existing roles (title = episode,
// addedLabel = release date, durationMs, imageUrl). Double click or the play button plays.
Item {
    id: page
    property alias listView: episodes
    property string showId: ""
    property var playAction: index => Backend.Library.playIndex(index)
    property int requestedAtCount: -1
    // Starting needs no active session (Premium is enough), as on every other page.
    readonly property bool canStart: Backend.Player.canControl || (Backend.Account.signedIn && Backend.Account.isPremium)
    readonly property string showUri: showId !== "" ? "spotify:show:" + showId : ""
    ShareMenu { id: showMenu; uri: page.showUri }
    ShareMenu { id: episodeMenu; queueEntry: true }
    property string localLoadError: ""
    readonly property string loadError: "loadError" in Backend.Library && Backend.Library.loadError !== ""
        ? Backend.Library.loadError : localLoadError
    readonly property bool failed: loadError !== "" && !Backend.Library.loading
    readonly property bool firstLoad: Backend.Library.loading && episodes.count === 0
    function reload() {
        localLoadError = ""
        requestedAtCount = -1
        if (episodes.count > 0) Backend.Library.fetchMore()
        else if (showId !== "") Backend.Library.openShow(showId)
    }
    Connections {
        target: Backend.Library
        function onLoadingChanged() { if (Backend.Library.loading) page.localLoadError = ""; else Qt.callLater(page.fetchNearEnd) }
        function onCurrentKindChanged() { page.localLoadError = ""; page.requestedAtCount = -1 }
    }
    Connections {
        target: Backend.Player
        function onError(message) { if (page.visible && Backend.Library.loading) page.localLoadError = message }
    }
    function durationText(ms) {
        const totalMinutes = Math.max(1, Math.round(ms / 60000))
        const hours = Math.floor(totalMinutes / 60), minutes = totalMinutes % 60
        return hours > 0 ? qsTr("%1 h %2 min").arg(hours).arg(minutes) : qsTr("%1 min").arg(minutes)
    }
    function fetchNearEnd() {
        if (visible && !failed && Backend.Library.hasMore && !Backend.Library.loading
                && episodes.contentY - episodes.originY + episodes.height >= episodes.contentHeight - Theme.size.trackRow * 4
                && requestedAtCount !== episodes.count) {
            requestedAtCount = episodes.count
            Backend.Library.fetchMore()
        }
    }
    ListView {
        id: episodes
        SmoothWheel { parent: episodes }
        objectName: "podcastEpisodes"
        anchors.fill: parent
        clip: true
        reuseItems: true
        model: Backend.Library.currentKind === "show" ? Backend.Library.tracks : null
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LibraryScrollBar {}
        keyNavigationEnabled: true
        onContentYChanged: page.fetchNearEnd()
        onCountChanged: { Qt.callLater(page.fetchNearEnd); if (count > 0 && !cascaded) cascadeDone.restart() }
        // P5c: the first visible episodes cascade in once. Done per delegate, not with a ListView
        // populate transition: that one blocks creating rows while it runs and breaks Tab paging.
        property bool cascaded: false
        Timer { id: cascadeDone; interval: Theme.p5c.cascadeSpanMs + Theme.p5b.fade; onTriggered: episodes.cascaded = true }
        header: Column {
            readonly property real pinAt: showHero.height
            width: episodes.width - Theme.space.sm
            bottomPadding: page.firstLoad ? Theme.space.md : Theme.space.lg
            spacing: Theme.space.xl
            Item {
                id: showHero
                width: parent.width
                height: showHeader.height + (hasCover ? 2 * Theme.space.lg : 0)
                readonly property bool hasCover: Backend.Library.currentImageUrl.toString() !== ""
                readonly property real collapseProgress: Math.max(0, Math.min(1, (episodes.contentY - episodes.originY) / Math.max(1, height)))
                Rectangle {
                    visible: showHero.hasCover
                    anchors.fill: parent
                    radius: Theme.radius.lg
                    clip: true
                    color: Theme.surface1
                    Image {
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.Stretch
                        sourceSize: Qt.size(1, 1)
                        source: visible ? Backend.Library.currentImageUrl : ""
                        opacity: Theme.dark ? 0.20 : 0.11
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: Theme.bg }
                        }
                    }
                }
                LibraryPageHeader {
                    id: showHeader
                    anchors.verticalCenter: parent.verticalCenter
                    x: showHero.hasCover ? Theme.space.lg : 0
                    width: parent.width - (showHero.hasCover ? 2 * Theme.space.lg : 0)
                    opacity: Theme.p5b.foreground ? 1 - 0.5 * showHero.collapseProgress : 1
                    transform: Translate { y: Theme.p5b.move ? showHero.collapseProgress * Theme.p5c.heroScrollDrift : 0 }
                    kindLabel: qsTr("Pódcast")
                    title: Backend.Library.currentTitle
                    titleObjectName: "podcastTitle"
                    artSource: Backend.Library.currentImageUrl
                    fallback: Qt.resolvedUrl("../../icons/record_voice_over.svg")
                    meta: [
                        LibraryLabel {
                            width: parent.width
                            text: {
                                const sub = Backend.Library.currentSubtitle
                                if (episodes.count <= 0) return sub
                                const countLabel = episodes.count === 1 ? qsTr("1 episodio") : qsTr("%1 episodios").arg(episodes.count)
                                return sub !== "" ? qsTr("%1 · %2").arg(sub).arg(countLabel) : countLabel
                            }
                            color: Theme.textSecondary
                            wrapMode: Text.Wrap
                        }
                    ]
                }
            }
            // Reproducir = el último episodio (la lista llega del más nuevo al más viejo).
            Flow {
                width: parent.width
                spacing: Theme.space.lg
                LibraryButton {
                    objectName: "podcastPlayButton"
                    width: Theme.library.cardWidth
                    primary: true
                    text: qsTr("Reproducir")
                    iconSource: Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                    enabled: page.canStart && episodes.count > 0
                    onClicked: page.playAction(0)
                }
                IconButton {
                    id: showMore
                    objectName: "podcastMoreButton"
                    width: Theme.size.titleBar
                    height: Theme.size.titleBar
                    text: qsTr("Más opciones de %1").arg(Backend.Library.currentTitle)
                    iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
                    iconSize: Theme.icon.lg
                    ink: Theme.textSecondary
                    onClicked: showMenu.popup(showMore, 0, showMore.height)
                }
            }
            LibraryLabel {
                visible: episodes.count > 0 || page.firstLoad
                text: qsTr("Episodios")
                font.pixelSize: Theme.type.heading
                font.weight: Theme.type.semibold
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
        }
        delegate: LibraryButton {
            id: episode
            required property int index
            required property string uri
            required property string title
            required property string imageUrl
            required property string addedLabel
            required property int durationMs
            readonly property bool playingHere: uri !== "" && uri === Backend.Player.trackUri
            width: episodes.width - Theme.space.sm
            height: Theme.size.trackRow + Theme.space.lg
            leftPadding: Theme.space.sm
            rightPadding: Theme.size.iconButton + Theme.space.sm
            text: title
            Accessible.name: qsTr("%1, %2").arg(title).arg(addedLabel)
            Accessible.onPressAction: play()
            ListView.onReused: opacity = 1
            Component.onCompleted: if (!episodes.cascaded && Theme.p5b.fade > 0 && index < 9) entrance.start()
            SequentialAnimation {
                id: entrance
                PropertyAction { target: episode; property: "opacity"; value: 0 }
                PauseAnimation { duration: Theme.p5b.move ? Math.round(Math.pow(Math.min(episode.index, 8) / 8, 0.78) * Theme.p5c.cascadeSpanMs) : 0 }
                NumberAnimation { target: episode; property: "opacity"; to: 1; duration: Theme.p5b.fade; easing.type: Easing.OutCubic }
            }
            function play() { page.playAction(index) }
            function openMenu(x, y) { episodeMenu.uri = episode.uri; episodeMenu.popup(episode, x, y) }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: (point) => episode.openMenu(point.position.x, point.position.y)
            }
            Keys.onMenuPressed: openMenu(width - episodeMenu.width, height)
            // A row selects on click; Enter/Space and double click play that episode.
            onClicked: episodes.currentIndex = index
            onDoubleClicked: play()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            Keys.onReturnPressed: if (page.canStart) play()
            Keys.onEnterPressed: if (page.canStart) play()
            Keys.onSpacePressed: if (page.canStart) play()
            onActiveFocusChanged: if (activeFocus) { episodes.currentIndex = index; episodes.positionViewAtIndex(index, ListView.Contain) }
            Keys.onPressed: event => {
                const backwards = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
                const forwards = event.key === Qt.Key_Tab && !backwards
                if ((forwards && episodePlay.activeFocus) || (backwards && !episodePlay.activeFocus)) {
                    const next = index + (backwards ? -1 : 1)
                    if (next < 0 || next >= episodes.count) return
                    episodes.currentIndex = next
                    episodes.positionViewAtIndex(next, ListView.Contain)
                    episodes.forceLayout()
                    const item = episodes.itemAtIndex(next)
                    if (item) { item.forceActiveFocus(backwards ? Qt.BacktabFocusReason : Qt.TabFocusReason); event.accepted = true }
                }
            }
            contentItem: Row {
                spacing: Theme.space.md
                LibraryArtwork {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.size.trackRow
                    height: width
                    source: episode.imageUrl !== "" ? episode.imageUrl : Backend.Library.currentImageUrl
                    fallback: Qt.resolvedUrl("../../icons/record_voice_over.svg")
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: episode.availableWidth - Theme.size.trackRow - parent.spacing
                    spacing: Theme.space.xs
                    LibraryLabel {
                        width: parent.width
                        text: episode.title
                        color: episode.playingHere ? Theme.accent : Theme.text
                        font.weight: Theme.type.semibold
                    }
                    LibraryLabel {
                        width: parent.width
                        text: episode.addedLabel !== "" ? qsTr("%1 · %2").arg(episode.addedLabel).arg(page.durationText(episode.durationMs))
                                                       : page.durationText(episode.durationMs)
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                        font.features: Theme.tabularFeatures
                    }
                }
            }
            IconButton {
                id: episodePlay
                objectName: "episodePlayButton"
                anchors.right: parent.right
                anchors.rightMargin: Theme.space.sm
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Reproducir %1").arg(episode.title)
                iconSource: Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                ink: Theme.accent
                enabled: page.canStart
                onClicked: episode.play()
            }
        }
        footer: Column {
            width: episodes.width
            topPadding: page.firstLoad ? 0 : Theme.space.xl
            bottomPadding: Theme.space.xl
            spacing: Theme.space.md
            Column {
                objectName: "podcastSkeletons"
                visible: page.firstLoad
                width: episodes.width - Theme.space.sm
                Repeater {
                    model: page.firstLoad ? Theme.library.skeletonRows : 0
                    delegate: Item {
                        width: parent.width
                        height: Theme.size.trackRow + Theme.space.lg
                        Accessible.ignored: true
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.space.sm
                            anchors.rightMargin: Theme.size.iconButton + Theme.space.sm
                            spacing: Theme.space.md
                            Skeleton {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Theme.size.trackRow
                                height: width
                                radius: Theme.radius.md
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - Theme.size.trackRow - Theme.space.md)
                                spacing: Theme.space.xs
                                SkeletonText { width: parent.width * 0.62; fontSize: Theme.type.body }
                                SkeletonText { width: parent.width * 0.34; fontSize: Theme.type.caption }
                            }
                        }
                        Skeleton {
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.space.sm
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.size.iconButton
                            height: width
                            radius: width / 2
                        }
                    }
                }
            }
            LibraryLabel {
                objectName: "podcastStatus"
                width: parent.width
                visible: (!page.firstLoad && Backend.Library.loading) || page.failed || (!Backend.Library.loading && episodes.count === 0 && Backend.Library.currentListable)
                text: Backend.Library.loading ? qsTr("Cargando episodios…") : page.failed ? page.loadError : qsTr("Todavía no hay episodios aquí.")
                color: Theme.textSecondary
                wrapMode: Text.Wrap
            }
            LibraryButton { objectName: "podcastRetry"; visible: page.failed; text: qsTr("Reintentar"); enabled: page.showId !== "" || episodes.count > 0; onClicked: page.reload() }
        }
    }
    Rectangle {
        id: compactBar
        objectName: "podcastCompactHeader"
        z: 2
        width: episodes.width
        height: Theme.p5b.pinnedHeight
        readonly property bool pinned: episodes.headerItem !== null
            && episodes.contentY - episodes.headerItem.y >= episodes.headerItem.pinAt
            && !episodes.atYBeginning
        opacity: pinned ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.p5b.fade } }
        color: Theme.surface1
        Accessible.ignored: true
        Image {
            anchors.fill: parent
            visible: Backend.Library.currentImageUrl.toString() !== ""
            source: visible && compactBar.visible ? Backend.Library.currentImageUrl : ""
            asynchronous: true
            sourceSize: Qt.size(1, 1)
            fillMode: Image.Stretch
            opacity: Theme.dark ? 0.16 : 0.10
        }
        Row {
            anchors.fill: parent
            leftPadding: Theme.space.md
            rightPadding: Theme.space.md
            spacing: Theme.space.md
            LibraryArtwork {
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.size.iconButton
                height: width
                source: Backend.Library.currentImageUrl
                fallback: Qt.resolvedUrl("../../icons/record_voice_over.svg")
            }
            LibraryLabel {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - Theme.size.iconButton - 3 * Theme.space.md)
                text: Backend.Library.currentTitle
                font.weight: Theme.type.bold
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
