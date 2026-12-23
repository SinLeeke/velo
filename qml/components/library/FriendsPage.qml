import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import ".."
import "../controls"
import "../glass"
import "../motion"

// Friends: what they are listening to, who you follow and who follows you. `route` is the page's id
// in the library: "", "activity", "following" or "followers", with ":<user>" for someone else's
// lists (theirs have no activity). The activity is only asked for while it is on screen.
Item {
    id: page
    property string route: ""
    signal navigate(string kind, string itemId, string owner)
    readonly property string user: route.split(":")[1] || "me"
    readonly property bool own: user === "me"
    property string tab: "activity"
    function readRoute() { tab = route.split(":")[0] || (own ? "activity" : "following") }
    onRouteChanged: readRoute()
    Component.onCompleted: readRoute()

    readonly property bool watching: visible && own && tab === "activity"
        && Window.window !== null && Window.window.visibility !== Window.Minimized
    onWatchingChanged: Backend.Social.watchActivity(watching)
    Component.onDestruction: Backend.Social.watchActivity(false)
    property double now: Date.now()
    Timer { interval: 60000; repeat: true; triggeredOnStart: true; running: page.watching; onTriggered: page.now = Date.now() }

    // What a press on «Seguir» left, until the lists are read again: uri → followed.
    property var followed: ({})
    function isFollowed(uri, known) { return uri in followed ? followed[uri] : known === 1 || (known < 0 && own && tab === "following") }
    function mark(uri, on) { const next = Object.assign({}, followed); next[uri] = on; followed = next }
    function follow(uri, on) { mark(uri, on); Backend.Social.setFollowing(uri, on) }
    Connections {
        target: Backend.Social
        function onFollowedChanged(uri, on) { page.mark(uri, on) }
        function onUserIdChanged() { page.followed = ({}) }
    }

    // Spotify leaves a friend's last song here; within a song's length of it, it is still on.
    function live(at) { return now - at < 15 * 60000 }
    function ago(at) {
        const minutes = Math.max(0, Math.floor((now - at) / 60000))
        if (minutes < 15) return qsTr("Ahora")
        if (minutes < 60) return qsTr("Hace %1 min").arg(minutes)
        if (minutes < 1440) return qsTr("Hace %1 h").arg(Math.floor(minutes / 60))
        const days = Math.floor(minutes / 1440)
        return days === 1 ? qsTr("Ayer") : qsTr("Hace %1 días").arg(days)
    }

    TrackMenu { id: songMenu }

    LibraryLabel {
        id: heading
        width: parent.width
        text: page.own ? qsTr("Amistades") : page.tab === "followers"
            ? qsTr("Quién sigue a %1").arg(Backend.Library.profileName) : qsTr("A quién sigue %1").arg(Backend.Library.profileName)
        font.pixelSize: Theme.type.display
        font.letterSpacing: Theme.type.tracking(Theme.type.display)
        font.weight: Theme.type.bold
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }
    VSegmented {
        id: tabs
        objectName: "friendsTabs"
        anchors.top: heading.bottom
        anchors.topMargin: Theme.space.lg
        name: qsTr("Amistades")
        current: page.tab
        model: (page.own ? [{ value: "activity", label: qsTr("Actividad") }] : []).concat([
            { value: "following", label: Backend.Social.following.count > 0 ? qsTr("Siguiendo %1").arg(Backend.Social.following.count) : qsTr("Siguiendo") },
            { value: "followers", label: Backend.Social.followers.count > 0 ? qsTr("Seguidores %1").arg(Backend.Social.followers.count) : qsTr("Seguidores") }
        ])
        onActivated: value => page.tab = value
    }

    readonly property string status: tab === "activity" ? Backend.Social.friendsStatus
        : tab === "followers" ? Backend.Social.followersStatus : Backend.Social.followingStatus
    readonly property int shown: tab === "activity" ? activity.count : people.count
    EmptyState {
        visible: page.shown === 0 && page.status !== "none"
        anchors.horizontalCenter: parent.horizontalCenter
        y: tabs.y + tabs.height + Theme.space.xxl
        readonly property bool failed: page.status === "unavailable"
        mood: failed ? "sad" : page.status === "loading" ? "think" : "sleep"
        error: failed
        title: page.status === "loading" ? qsTr("Buscando a tu gente…")
            : failed ? qsTr("Spotify no entregó esta lista")
            : page.tab === "activity" ? qsTr("Nadie está compartiendo lo que escucha")
            : page.tab === "followers" ? qsTr("Todavía no hay seguidores") : qsTr("Todavía no sigue a nadie")
        message: page.status === "loading" ? ""
            : failed ? qsTr("Puede que no la comparta con esta sesión. Vuelve a intentarlo en un momento.")
            : page.tab === "activity" ? qsTr("Aparece aquí quien sigas y tenga activado «Compartir mi actividad» en Spotify.") : ""
        actionText: failed ? qsTr("Reintentar") : ""
        onActionRequested: {
            if (page.tab === "activity") { Backend.Social.watchActivity(false); Backend.Social.watchActivity(true) }
            else Backend.Social.open(page.user)
        }
    }

    // Cards in as many columns as fit, never narrower than they read well.
    component Cards: GridView {
        id: cards
        property real least: Theme.px(360)
        readonly property real gap: Theme.space.md
        SmoothWheel { parent: cards }
        anchors.top: tabs.bottom
        anchors.topMargin: Theme.space.lg
        anchors.bottom: parent.bottom
        width: parent.width + gap
        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / least)))
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        keyNavigationEnabled: true
        bottomMargin: Theme.stage.reserve
        ScrollBar.vertical: LibraryScrollBar {}
    }
    component Card: T.AbstractButton {
        id: card
        width: GridView.view.cellWidth - GridView.view.gap
        height: GridView.view.cellHeight - GridView.view.gap
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        Accessible.role: Accessible.Button
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        scale: down ? Theme.feel.pressScaleWide : 1
        Behavior on scale { ScaleAnimator { duration: Math.max(1, card.down ? Theme.motion.instant : Theme.motion.fast) } }
        background: Item {
            ButtonBody { anchors.fill: parent; radius: Theme.px(22); kind: "secondary"; hot: card.hovered; down: card.down }
            Rectangle {
                anchors.fill: parent
                visible: card.visualFocus
                radius: Theme.px(22)
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
        }
    }

    Cards {
        id: activity
        objectName: "friendsActivity"
        visible: page.own && page.tab === "activity"
        cellHeight: Theme.px(112) + gap
        model: Backend.Social.friends
        delegate: Card {
            id: friend
            required property var model
            readonly property bool live: page.live(model.atMs)
            text: model.name
            Accessible.name: qsTr("%1 escucha %2, de %3. %4").arg(model.name).arg(model.title).arg(model.artist).arg(page.ago(model.atMs))
            Accessible.description: qsTr("Reproducir")
            onClicked: Backend.Library.openLink(model.trackUri)
            function openMenu(x, y) {
                songMenu.openItem(friend, x, y, { kind: "track", uri: model.trackUri, mediaTitle: model.title, artistId: model.artistId, albumId: model.albumId })
            }
            Keys.onMenuPressed: openMenu(width / 2, height / 2)
            Keys.onPressed: event => { if (Nav.isContextMenuKey(event)) { openMenu(width / 2, height / 2); event.accepted = true } }
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => friend.openMenu(point.position.x, point.position.y) }
            contentItem: Item {
                // The song's cover with its listener on the corner, lit while the song is on.
                LibraryArtwork {
                    id: sleeve
                    x: Theme.space.md
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.px(80)
                    height: width
                    squareRadius: Theme.px(14)
                    source: friend.model.coverUrl
                }
                Rectangle {
                    x: sleeve.x + sleeve.width - width * 0.62
                    y: sleeve.y + sleeve.height - height * 0.72
                    width: Theme.px(44)
                    height: width
                    radius: width / 2
                    color: friend.live ? Theme.accentFill : Theme.surface1
                    LibraryArtwork {
                        anchors.fill: parent
                        anchors.margins: Theme.px(3)
                        portrait: true
                        source: friend.model.imageUrl
                        fallback: Qt.resolvedUrl("../../icons/person.svg")
                    }
                    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: page.navigate("profile", friend.model.userId, "") }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: sleeve.x + sleeve.width + Theme.px(30)
                    width: parent.width - x - Theme.space.lg
                    spacing: Theme.space.xxs
                    Item {
                        width: parent.width
                        height: name.height
                        LibraryLabel {
                            id: name
                            width: Math.min(implicitWidth, parent.width - when.width - Theme.space.sm)
                            text: friend.model.name
                            font.weight: Theme.type.bold
                            font.pixelSize: Theme.type.heading
                            font.underline: nameHover.hovered
                            HoverHandler { id: nameHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: page.navigate("profile", friend.model.userId, "") }
                        }
                        LibraryLabel {
                            id: when
                            anchors.right: parent.right
                            anchors.baseline: name.baseline
                            text: page.ago(friend.model.atMs)
                            font.pixelSize: Theme.type.caption
                            font.weight: friend.live ? Theme.type.bold : Theme.type.regular
                            color: friend.live ? Theme.accent : Theme.textSecondary
                        }
                    }
                    LibraryLabel { width: parent.width; text: qsTr("%1 · %2").arg(friend.model.title).arg(friend.model.artist) }
                    LibraryLabel {
                        width: parent.width
                        visible: text !== ""
                        text: friend.model.context
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                }
            }
        }
    }

    Cards {
        id: people
        objectName: "friendsPeople"
        visible: page.tab !== "activity"
        least: Theme.px(320)
        cellHeight: Theme.px(80) + gap
        model: page.tab === "followers" ? Backend.Social.followers : Backend.Social.following
        delegate: Card {
            id: person
            required property var model
            readonly property bool artist: String(model.uri).startsWith("spotify:artist:")
            readonly property bool on: page.isFollowed(model.uri, model.followed)
            text: model.name
            Accessible.name: qsTr("%1, %2").arg(model.name).arg(artist ? qsTr("Artista") : qsTr("Perfil"))
            onClicked: page.navigate(artist ? "artist" : "profile", model.personId, "")
            contentItem: Item {
                LibraryArtwork {
                    id: face
                    x: Theme.space.md
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.px(54)
                    height: width
                    portrait: true
                    source: person.model.imageUrl
                    fallback: Qt.resolvedUrl("../../icons/person.svg")
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: face.x + face.width + Theme.space.md
                    width: follow.x - x - Theme.space.sm
                    LibraryLabel { width: parent.width; text: person.model.name; font.weight: Theme.type.bold }
                    LibraryLabel {
                        width: parent.width
                        text: person.artist ? qsTr("Artista")
                            : person.model.followers === 1 ? qsTr("1 seguidor")
                            : person.model.followers >= 0 ? qsTr("%1 seguidores").arg(Number(person.model.followers).toLocaleString(Qt.locale(), "f", 0)) : qsTr("Perfil")
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                }
                LibraryButton {
                    id: follow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.space.md
                    anchors.verticalCenter: parent.verticalCenter
                    size: "sm"
                    variant: "secondary"
                    text: person.on ? qsTr("Siguiendo") : qsTr("Seguir")
                    selected: person.on
                    Accessible.name: person.on ? qsTr("Dejar de seguir a %1").arg(person.model.name) : qsTr("Seguir a %1").arg(person.model.name)
                    onClicked: page.follow(person.model.uri, !person.on)
                }
            }
        }
    }
}
