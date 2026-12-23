import QtQuick
import "../motion"
import QtQuick.Controls.Basic
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../../nav"

// U4: user profile like the official app ("me" = the signed-in account). Header: round avatar,
// "Perfil", the name, "N playlists públicas • N seguidores" (each only when Spotify says it).
// The own profile adds "Artistas más escuchados este mes" (Library.profileTopArtists,
// short_term) and "Canciones más escuchadas este mes" (Library.topTracks, the same list as
// Inicio). Everyone's: "Playlists públicas" (Library.profilePlaylists). No chats: Spotify has no
// messaging API. Sections enter when their data arrives (opacity + 12 px rise, `base`,
// ease-out, 40 ms apart; one shot, render thread except the Translate).
Item {
    id: page
    property string userId: "me"
    signal navigate(string kind, string itemId, string owner)
    signal addToPlaylistRequested(string uri)
    TrackMenu { id: songMenu }
    ShareMenu { id: profileMenu; uri: Backend.Library.profileUserId !== "" ? "spotify:user:" + Backend.Library.profileUserId : "" }
    readonly property string status: Backend.Library.profileStatus
    readonly property bool isMe: Backend.Library.profileIsMe
    readonly property bool ready: status === "ready"
    property string failure: ""
    property bool allTracks: false           // every song of the month, or the first ones
    onUserIdChanged: allTracks = false
    onStatusChanged: if (status === "loading") failure = ""
    Connections {
        target: Backend.Player
        function onError(message) { if (page.visible && page.status === "loading") page.failure = message }
    }

    // Following this profile: what Spotify said, then what a press left.
    property bool followed: false
    readonly property string userUri: "spotify:user:" + Backend.Library.profileUserId
    Connections {
        target: Backend.Library
        function onProfileStatusChanged() { page.followed = Backend.Library.profileFollowed === 1 }
    }
    Connections {
        target: Backend.Social
        function onFollowedChanged(uri, on) { if (uri === page.userUri) page.followed = on }
    }
    // The lists of this profile's people; the ids of someone else's route carry whose they are.
    function openPeople(which) { page.navigate("friends", page.isMe ? which : which + ":" + Backend.Library.profileUserId, "") }

    // P5b: a count rolls up once when the profile arrives (instant with motion off).
    component Count: T.AbstractButton {
        id: stat
        property int value: -1
        property string one: ""
        property string many: ""
        property bool opens: false
        property real rolled: page.ready ? Math.max(0, value) : 0
        Behavior on rolled { enabled: Theme.p5b.move; NumberAnimation { duration: Theme.motion.slow * 2; easing.type: Easing.OutCubic } }
        visible: page.ready && value >= 0
        enabled: opens
        hoverEnabled: true
        focusPolicy: opens ? Qt.TabFocus : Qt.NoFocus
        implicitWidth: figures.implicitWidth
        implicitHeight: figures.implicitHeight
        text: value === 1 ? one : many
        Accessible.role: opens ? Accessible.Button : Accessible.StaticText
        Accessible.name: qsTr("%1 %2").arg(value).arg(text)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        contentItem: Column {
            id: figures
            LibraryLabel {
                text: Number(Math.round(stat.rolled)).toLocaleString(Qt.locale(), "f", 0)
                font.pixelSize: Theme.type.title
                font.weight: Font.ExtraBold
                font.features: Theme.tabularFeatures
                color: stat.hovered ? Theme.accent : Theme.text
            }
            LibraryLabel {
                text: stat.text
                color: stat.hovered ? Theme.text : Theme.textSecondary
                font.underline: stat.visualFocus
            }
        }
        HoverHandler { enabled: stat.opens; cursorShape: Qt.PointingHandCursor }
    }

    // "Canciones más escuchadas" columns, derived once per page width (same rules as the lists).
    TextMetrics { id: numberMetrics; text: "0"; font.family: Theme.family; font.pixelSize: Theme.type.body; font.features: Theme.tabularFeatures }
    readonly property real numberWidth: Math.ceil(numberMetrics.advanceWidth)
    readonly property real rowWidth: content.width
    readonly property real flexWidth: rowWidth - 2 * Theme.trackList.rowInset - numberWidth - Theme.trackList.rowArt - Theme.space.md
        - Theme.trackList.trailingWidth - 4 * Theme.space.md
    readonly property real albumWidth: rowWidth >= Theme.trackList.albumMinRowWidth ? Math.round(flexWidth * Theme.trackList.albumShare) : 0
    readonly property real titleWidth: Math.max(0, flexWidth - (albumWidth > 0 ? albumWidth + Theme.space.md : 0))

    // A section's name with «Mostrar todo» at its right.
    component SectionHead: Item {
        id: head
        property string title: ""
        property bool only: false              // «Solo tú puedes verlo»
        property string action: ""
        signal activated()
        width: parent ? parent.width : 0
        height: names.height
        Column {
            id: names
            spacing: Theme.space.xxs
            SectionTitle { text: head.title }
            PrivateNote { visible: head.only }
        }
        LibraryButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: head.action !== ""
            size: "sm"
            text: head.action
            Accessible.name: qsTr("%1: %2").arg(head.title).arg(text)
            onClicked: head.activated()
        }
    }
    component SectionTitle: LibraryLabel {
        font.pixelSize: Theme.type.heading
        font.weight: Theme.type.semibold
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }
    // "Solo tú puedes verlo" under the sections only the owner sees, as in Spotify.
    component PrivateNote: LibraryLabel {
        text: qsTr("Solo tú puedes verlo")
        color: Theme.textSecondary
        font.pixelSize: Theme.type.caption
    }
    // A section that rises in the first time it becomes visible (its data arrived). A reused or
    // already shown section stays put; with Theme.motion at 0 it is simply there.
    component Section: Column {
        id: section
        property int order: 0
        property bool shown: false
        width: parent ? parent.width : 0
        spacing: Theme.space.md
        transform: Translate { id: rise }
        onVisibleChanged: if (visible) reveal()
        Component.onCompleted: if (visible) reveal()
        function reveal() {
            if (shown) return
            shown = true
            if (Theme.motion.base <= 0) return
            hold.duration = Math.min(order, Theme.entrance.staggerMax) * Theme.entrance.stagger
            rise.y = Theme.entrance.cardShift
            entrance.restart()
        }
        SequentialAnimation {
            id: entrance
            OpacityAnimator { id: hold; target: section; from: 0; to: 0 }
            ParallelAnimation {
                OpacityAnimator { target: section; from: 0; to: 1; duration: Math.max(1, Theme.motion.base); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                NumberAnimation { target: rise; property: "y"; to: 0; duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
        }
    }
    // Round faces of people and artists, with the whole list one press away.
    component People: Section {
        id: crowd
        property string title: ""
        property string which: ""
        property var people: null
        visible: page.ready && Backend.Social.userId === Backend.Library.profileUserId && people.count > 0
        SectionHead { title: crowd.title; action: qsTr("Mostrar todo"); onActivated: page.openPeople(crowd.which) }
        Shelf {
            id: faces
            model: crowd.people
            delegate: MediaCard {
                required property int index
                required property var model
                readonly property bool artist: String(model.uri).startsWith("spotify:artist:")
                width: Theme.library.cardWidth
                artSource: model.imageUrl
                title: model.name
                subtitle: artist ? qsTr("Artista") : qsTr("Perfil")
                portrait: true
                playable: artist
                uri: artist ? model.uri : ""
                onActiveFocusChanged: { if (activeFocus) { faces.currentIndex = index; viewport.revealCard(faces, index) } }
                Keys.onPressed: event => viewport.tabCard(faces, event, index)
                onClicked: page.navigate(artist ? "artist" : "profile", model.personId, "")
            }
        }
    }
    // Horizontal shelf of cards (artists round, playlists square).
    component Shelf: ListView {
        id: shelf
        x: -Theme.space.sm
        width: content.width + 2 * Theme.library.cardBleed
        height: Theme.library.cardWidth + Theme.size.trackRow + Theme.space.md
        orientation: ListView.Horizontal
        spacing: Theme.space.md
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.horizontal: LibraryScrollBar { height: Theme.space.sm; policy: shelf.contentWidth > shelf.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        SmoothWheel { parent: shelf; forwardTo: viewportWheel }
    }

    Flickable {
        id: viewport
        SmoothWheel { id: viewportWheel; parent: viewport }
        objectName: "profileViewport"
        x: -Theme.library.cardBleed
        width: page.width + 2 * Theme.library.cardBleed
        height: page.height
        contentWidth: width
        contentHeight: content.y + content.height + Theme.space.xl
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: LibraryScrollBar {}
        function tabCard(list, event, fromIndex) {
            const backwards = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
            if (event.key !== Qt.Key_Tab && !backwards) return
            const next = fromIndex + (backwards ? -1 : 1)
            if (next < 0 || next >= list.count) return
            list.currentIndex = next
            list.positionViewAtIndex(next, ListView.Contain)
            list.forceLayout()
            const item = list.itemAtIndex(next)
            if (item) { item.forceActiveFocus(backwards ? Qt.BacktabFocusReason : Qt.TabFocusReason); event.accepted = true }
        }
        function revealItem(item) {
            const top = item.mapToItem(contentItem, 0, 0).y
            const bottom = top + item.height
            contentY = Math.max(originY, Math.min(top < contentY ? top : bottom > contentY + height ? bottom - height : contentY,
                originY + Math.max(0, contentHeight - height)))
        }
        function revealCard(list, index) {
            list.positionViewAtIndex(index, ListView.Contain)
            const top = list.mapToItem(viewport.contentItem, 0, 0).y
            const bottom = top + list.height
            const target = top < contentY ? top : bottom > contentY + height ? bottom - height : contentY
            contentY = Math.max(originY, Math.min(target, originY + Math.max(0, contentHeight - height)))
        }

        Column {
            id: content
            x: Theme.library.cardBleed
            y: Theme.space.lg          // the portrait's ring stands outside it: room so nothing cuts it
            width: page.width - Theme.space.md
            spacing: Theme.space.xxl

            // ---- header (P5b: accent ring around the avatar)
            Item {
                width: parent.width
                height: profileHeader.height
            LibraryPageHeader {
                id: profileHeader
                width: parent.width
                kindLabel: qsTr("Perfil")
                title: Backend.Library.profileName
                titleObjectName: "profileName"
                artSource: Backend.Library.profileImageUrl
                artObjectName: "profileAvatar"
                portrait: true
                fallback: Qt.resolvedUrl("../../icons/person.svg")
                meta: [
                    LibraryLabel {
                        objectName: "profileSummary"
                        width: parent.width
                        visible: text !== ""
                        text: page.status === "loading" ? qsTr("Cargando perfil…") : ""
                        color: Theme.textSecondary
                    },
                    Flow {
                        width: parent.width
                        topPadding: Theme.space.sm
                        spacing: Theme.space.xxl
                        Count { objectName: "profileFollowersCount"; value: Backend.Library.profileFollowers; one: qsTr("seguidor"); many: qsTr("seguidores"); opens: true; onClicked: page.openPeople("followers") }
                        Count { objectName: "profileFollowingCount"; value: Backend.Library.profileFollowing; one: qsTr("siguiendo"); many: qsTr("siguiendo"); opens: true; onClicked: page.openPeople("following") }
                        Count { value: Backend.Library.profilePlaylistCount; one: qsTr("playlist pública"); many: qsTr("playlists públicas") }
                    }
                ]
            }
                Rectangle {
                    objectName: "profileAccentRing"
                    readonly property real gap: Theme.space.xs
                    x: -gap
                    y: -gap
                    width: profileHeader.artSize + 2 * gap
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Theme.stroke.focus
                    border.color: Theme.accent
                    Accessible.ignored: true
                }
            }
            Row {
                visible: page.ready && Backend.Library.profileUserId !== ""
                spacing: Theme.space.sm
                LibraryButton {
                    objectName: "profileFriendsButton"
                    visible: page.isMe
                    primary: true
                    text: qsTr("Amistades")
                    iconSource: Qt.resolvedUrl("../../icons/group.svg")
                    onClicked: page.navigate("friends", "", "")
                }
                LibraryButton {
                    objectName: "profileFollowButton"
                    visible: !page.isMe
                    primary: !page.followed
                    variant: "secondary"
                    text: page.followed ? qsTr("Siguiendo") : qsTr("Seguir")
                    iconSource: page.followed ? Qt.resolvedUrl("../../icons/check.svg") : Qt.resolvedUrl("../../icons/add.svg")
                    Accessible.name: (page.followed ? qsTr("Dejar de seguir a %1") : qsTr("Seguir a %1")).arg(Backend.Library.profileName)
                    onClicked: { page.followed = !page.followed; Backend.Social.setFollowing(page.userUri, page.followed) }
                }
                LibraryButton {
                    id: profileMore
                    objectName: "profileMoreButton"
                    variant: "secondary"; iconOnly: true
                    text: qsTr("Más opciones de %1").arg(Backend.Library.profileName)
                    iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
                    onClicked: profileMenu.popup(profileMore, 0, profileMore.height)
                }
            }
            LibraryLabel { width: parent.width; visible: page.failure !== "" && page.status !== "loading"; text: page.failure; color: Theme.textSecondary; wrapMode: Text.Wrap }
            LibraryButton { visible: page.failure !== "" && page.status !== "loading"; text: qsTr("Reintentar"); onClicked: { Backend.Library.openProfile(page.userId); Backend.Social.open(page.userId) } }

            // ---- own: top artists this month
            Section {
                order: 0
                visible: page.ready && page.isMe && Backend.Library.profileTopArtists.count > 0
                SectionHead { title: qsTr("Artistas más escuchados este mes"); only: true }
                Shelf {
                    id: artistList
                    objectName: "profileTopArtists"
                    model: Backend.Library.profileTopArtists
                    delegate: MediaCard {
                        required property int index
                        required property string artistId
                        required property string name
                        required property string imageUrl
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
            }

            // ---- own: top tracks this month (Inicio's list)
            Section {
                order: 1
                visible: page.ready && page.isMe && Backend.Library.topTracks.count > 0
                SectionHead {
                    title: qsTr("Canciones más escuchadas este mes")
                    only: true
                    action: topList.count <= Theme.profile.topTracksShown ? "" : page.allTracks ? qsTr("Mostrar menos") : qsTr("Mostrar todo")
                    onActivated: page.allTracks = !page.allTracks
                }
                ListView {
                    id: topList
                    objectName: "profileTopTracks"
                    width: parent.width
                    readonly property int shown: page.allTracks ? count : Math.min(count, Theme.profile.topTracksShown)
                    height: shown * Theme.size.trackRow
                    interactive: false
                    clip: true
                    reuseItems: true
                    model: Backend.Library.topTracks
                    delegate: TrackRow {
                        width: topList.width
                        visible: index < topList.shown
                        numberWidth: page.numberWidth
                        titleWidth: page.titleWidth
                        albumWidth: page.albumWidth
                        addedWidth: 0
                        keyboardCount: topList.shown
                        Accessible.onPressAction: play()
                        sharedMenu: songMenu
                        onActiveFocusChanged: if (activeFocus) { topList.currentIndex = index; viewport.revealItem(this) }
                        playAction: i => Backend.Library.playTopTrack(i)
                        onSelected: rowIndex => topList.currentIndex = rowIndex
                        onAddToPlaylistRequested: uri => page.addToPlaylistRequested(uri)
                    }
                }
            }

            // ---- own: what sounded last
            Section {
                order: 2
                visible: page.ready && page.isMe && Backend.Library.recent.count > 0
                SectionHead { title: qsTr("Escuchado hace poco"); only: true }
                Shelf {
                    id: recentList
                    objectName: "profileRecent"
                    model: Backend.Library.recent
                    delegate: MediaCard {
                        required property int index
                        required property var model
                        width: Theme.library.cardWidth
                        artSource: model.imageUrl
                        title: model.title
                        subtitle: model.artist
                        uri: model.uri
                        artistId: model.artistId || ""
                        artistsJson: model.artistsJson || ""
                        onActiveFocusChanged: { if (activeFocus) { recentList.currentIndex = index; viewport.revealCard(recentList, index) } }
                        Keys.onPressed: event => viewport.tabCard(recentList, event, index)
                        onClicked: play()
                    }
                }
            }
            // ---- someone else's: the artists they let you see
            Section {
                order: 0
                visible: page.ready && !page.isMe && Backend.Library.profileRecentArtists.count > 0
                SectionHead { title: qsTr("Artistas que escuchó hace poco") }
                Shelf {
                    id: theirArtists
                    objectName: "profileRecentArtists"
                    model: Backend.Library.profileRecentArtists
                    delegate: MediaCard {
                        required property int index
                        required property var model
                        width: Theme.library.cardWidth
                        artSource: model.imageUrl
                        title: model.name
                        subtitle: qsTr("Artista")
                        portrait: true
                        uri: "spotify:artist:" + model.artistId
                        onActiveFocusChanged: { if (activeFocus) { theirArtists.currentIndex = index; viewport.revealCard(theirArtists, index) } }
                        Keys.onPressed: event => viewport.tabCard(theirArtists, event, index)
                        onClicked: page.navigate("artist", model.artistId, "")
                    }
                }
            }
            // ---- everyone's: who they follow and who follows them
            People { order: 3; objectName: "profileFollowing"; title: qsTr("Siguiendo"); which: "following"; people: Backend.Social.following }
            People { order: 4; objectName: "profileFollowers"; title: qsTr("Seguidores"); which: "followers"; people: Backend.Social.followers }

            // ---- everyone's: public playlists (hidden when there is no data for them)
            Section {
                order: 5
                objectName: "profilePlaylistsSection"
                visible: page.ready && Backend.Library.profilePlaylists.count > 0
                SectionHead { title: qsTr("Playlists públicas") }
                Shelf {
                    id: playlistList
                    objectName: "profilePlaylists"
                    visible: Backend.Library.profilePlaylists.count > 0
                    model: Backend.Library.profilePlaylists
                    delegate: MediaCard {
                        required property int index
                        required property string playlistId
                        required property string name
                        required property string owner
                        required property string imageUrl
                        required property int trackCount
                        required property var model
                        width: Theme.library.cardWidth
                        artSource: imageUrl
                        title: name
                        subtitle: trackCount === 1 ? qsTr("1 canción") : qsTr("%1 canciones").arg(trackCount)
                        uri: "spotify:playlist:" + playlistId
                        owned: model.owned   // gates the edit/delete entries of the card menu
                        onActiveFocusChanged: { if (activeFocus) { playlistList.currentIndex = index; viewport.revealCard(playlistList, index) } }
                        Keys.onPressed: event => viewport.tabCard(playlistList, event, index)
                        onClicked: page.navigate("playlist", playlistId, owner)
                    }
                }
            }
        }
    }
}
