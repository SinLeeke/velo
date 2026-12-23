import QtQuick
import QtQuick.Controls.Basic
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "creditsMemo.js" as CreditsMemo

// Unified context menu reused across tracks, albums, playlists, artists, episodes, shows and
// liked collections (both right-click / Menu / Shift+F10 and three-dots buttons).
// Only exposes actions backed by the real Rust bridge and clamps inside the window bounds.
LibraryMenu {
    id: menu
    objectName: "trackContextMenu"
    seedActions: false

    // Legacy TrackRow reference (its play() / addToPlaylistRequested() signals stay supported).
    property var row: null
    // "track" | "album" | "playlist" | "artist" | "liked" | "episode" | "show" | "" (inferred from uri).
    property string kind: ""
    property string uri: ""
    property bool liked: false
    property bool likedKnown: false
    property string artistId: ""
    property string artistsJson: ""
    property string albumId: ""
    property string playlistId: ""
    property bool ownPlaylist: false
    // Own playlists are edited/deleted instead of saved/unsaved.
    property bool owned: false
    property string mediaTitle: ""
    property string description: ""
    property string detailsUri: ""
    readonly property bool detailsKnown: detailsUri === uri && uri !== ""
    property string deleteUri: ""
    // Sidebar pinning.
    property bool pinnable: false
    property bool pinned: false
    // Editable queue row actions.
    property bool inQueue: false
    property int queueIndex: -1
    property int queueCount: 0
    // Currently playing track (player bar, Now Playing, "Sonando ahora").
    property bool isCurrentTrack: false
    // Optional sleep timer submenu (Now Playing "…").
    property bool showSleepTimer: false
    // Optional custom callbacks when a surface owns playback (e.g. TrackListPage, Search, Home).
    property var playHandler: null
    property var shuffleHandler: null
    property bool creditsKnownEmpty: false

    readonly property string resolvedKind: {
        if (kind !== "") return kind
        if (!uri) return ""
        if (uri === "spotify:collection" || uri.endsWith(":collection")) return "liked"
        const parts = uri.split(":")
        return parts.length >= 2 ? parts[1] : ""
    }
    readonly property bool isTrack: resolvedKind === "track"
    readonly property bool isAlbum: resolvedKind === "album"
    readonly property bool isPlaylist: resolvedKind === "playlist"
    readonly property bool isArtist: resolvedKind === "artist"
    readonly property bool isLikedCollection: resolvedKind === "liked"
    readonly property bool isEpisode: resolvedKind === "episode"
    readonly property bool isShow: resolvedKind === "show"

    readonly property var artistsList: {
        if (!artistsJson || artistsJson === "") return []
        try {
            const parsed = JSON.parse(artistsJson)
            if (!Array.isArray(parsed)) return []
            return parsed.filter(a => a && typeof a.id === "string" && a.id !== "" && typeof a.name === "string" && a.name !== "")
        } catch (e) {
            return []
        }
    }
    readonly property string singleArtistId: artistsList.length === 1 ? artistsList[0].id : artistId

    readonly property bool inspectedMatch: Backend.Actions.inspectedUri === uri && Backend.Actions.inspectedSaved >= 0
    readonly property bool effectiveLiked: (isCurrentTrack || (uri !== "" && uri === Backend.Player.trackUri))
        ? Backend.Player.liked
        : (inspectedMatch ? Backend.Actions.inspectedSaved === 1 : liked)
    readonly property bool savedKnown: inspectedMatch
    readonly property bool savedValue: savedKnown && Backend.Actions.inspectedSaved === 1

    readonly property bool canPlay: {
        if (isTrack) return !isCurrentTrack && (playHandler !== null || row !== null || uri.startsWith("spotify:track:"))
        if (isAlbum || isPlaylist || isArtist) return playHandler !== null || uri !== ""
        if (isLikedCollection || isEpisode) return playHandler !== null
        return false
    }
    readonly property bool canShuffle: {
        if (isAlbum || isPlaylist)
            return shuffleHandler !== null || uri.startsWith("spotify:album:") || uri.startsWith("spotify:playlist:")
        if (isLikedCollection)
            return shuffleHandler !== null
        return false
    }
    readonly property bool canPlayNext: isTrack && uri.startsWith("spotify:track:")
        && Backend.Player.queueEditable && !Backend.Player.shuffle
    readonly property bool canGoSingleArtist: (isTrack || isAlbum) && artistsList.length <= 1
        && (singleArtistId !== "" || (isTrack && isCurrentTrack && uri !== ""))
    readonly property bool canGoArtistMenu: (isTrack || isAlbum) && artistsList.length > 1

    function pinActionLabel() {
        if (isAlbum) return pinned ? qsTr("Desfijar álbum") : qsTr("Fijar álbum")
        if (isArtist) return pinned ? qsTr("Desfijar artista") : qsTr("Fijar artista")
        if (isShow) return pinned ? qsTr("Desfijar pódcast") : qsTr("Fijar pódcast")
        return pinned ? qsTr("Desfijar playlist") : qsTr("Fijar playlist")
    }

    function resetState() {
        row = null
        kind = ""
        uri = ""
        liked = false
        likedKnown = false
        artistId = ""
        artistsJson = ""
        albumId = ""
        playlistId = ""
        ownPlaylist = false
        owned = false
        mediaTitle = ""
        description = ""
        pinnable = false
        pinned = false
        inQueue = false
        queueIndex = -1
        queueCount = 0
        isCurrentTrack = false
        showSleepTimer = false
        playHandler = null
        shuffleHandler = null
        creditsKnownEmpty = false
    }

    function fill(source) {
        resetState()
        row = source
        kind = "track"
        uri = source.uri || ""
        liked = !!source.liked
        likedKnown = source.liked === true
        artistId = source.artistId || ""
        artistsJson = ("artistsJson" in source && source.artistsJson) ? source.artistsJson : ""
        albumId = source.albumId || ""
        playlistId = source.playlistId || ""
        ownPlaylist = !!source.ownPlaylist
        creditsKnownEmpty = CreditsMemo.isEmpty(uri)
        shareLink = uri !== "" ? Backend.Actions.shareUrl(uri) : ""
    }

    function openFor(source, x, y) {
        fill(source)
        openAt(source, x, y)
    }

    function openItem(anchor, x, y, opts) {
        resetState()
        if (opts) {
            if (opts.row !== undefined) row = opts.row
            if (opts.kind !== undefined) kind = opts.kind
            if (opts.uri !== undefined) uri = opts.uri
            if (opts.liked !== undefined) liked = !!opts.liked
            if (opts.likedKnown !== undefined) likedKnown = !!opts.likedKnown
            if (opts.artistId !== undefined) artistId = opts.artistId || ""
            if (opts.artistsJson !== undefined) artistsJson = opts.artistsJson || ""
            if (opts.albumId !== undefined) albumId = opts.albumId || ""
            if (opts.playlistId !== undefined) playlistId = opts.playlistId || ""
            if (opts.ownPlaylist !== undefined) ownPlaylist = !!opts.ownPlaylist
            if (opts.owned !== undefined) owned = !!opts.owned
            if (opts.mediaTitle !== undefined) mediaTitle = opts.mediaTitle || ""
            if (opts.description !== undefined) description = opts.description || ""
            if (opts.pinnable !== undefined) pinnable = !!opts.pinnable
            if (opts.pinned !== undefined) pinned = !!opts.pinned
            if (opts.inQueue !== undefined) inQueue = !!opts.inQueue
            if (opts.queueIndex !== undefined) queueIndex = opts.queueIndex
            if (opts.queueCount !== undefined) queueCount = opts.queueCount
            if (opts.isCurrentTrack !== undefined) isCurrentTrack = !!opts.isCurrentTrack
            if (opts.showSleepTimer !== undefined) showSleepTimer = !!opts.showSleepTimer
            if (opts.playHandler !== undefined) playHandler = opts.playHandler
            if (opts.shuffleHandler !== undefined) shuffleHandler = opts.shuffleHandler
        }
        creditsKnownEmpty = isTrack && uri !== "" ? CreditsMemo.isEmpty(uri) : false
        shareLink = uri !== "" ? Backend.Actions.shareUrl(uri) : ""
        openAt(anchor, x, y)
    }

    function openAtCenter(anchor, opts) {
        if (!anchor) return
        openItem(anchor, anchor.width / 2, anchor.height / 2, opts)
    }

    function openAtButton(button, opts) {
        if (!button) return
        openItem(button, 0, button.height, opts)
    }

    onClosed: {
        row = null
        playHandler = null
        shuffleHandler = null
    }

    Connections {
        target: menu
        function onAboutToShow() {
            menu.shareLink = menu.uri !== "" ? Backend.Actions.shareUrl(menu.uri) : ""
            if (menu.isTrack && menu.uri.startsWith("spotify:track:")) {
                menu.creditsKnownEmpty = CreditsMemo.isEmpty(menu.uri)
                if (!menu.isCurrentTrack && !menu.likedKnown && menu.uri !== Backend.Player.trackUri)
                    Backend.Actions.inspectSaved(menu.uri)
            } else if ((menu.isAlbum || menu.isPlaylist || menu.isArtist) && !menu.owned && menu.uri !== "") {
                Backend.Actions.inspectSaved(menu.uri)
            }
        }
    }
    Connections {
        target: Backend.Actions
        function onSavedChanged(savedUri, saved) {
            if (savedUri === menu.uri) {
                menu.liked = saved
                menu.likedKnown = true
            }
        }
    }

    // Reads playlist title/description for "Editar detalles" / "Eliminar" on own playlists.
    Instantiator {
        id: ownedDetails
        active: menu.owned && menu.isPlaylist && menu.uri !== ""
        model: Backend.Library.playlists
        delegate: QtObject {
            required property string playlistId
            required property string name
            required property string description
            property bool matches: playlistId === menu.uri.split(":")[2]
            function publish() {
                if (!matches) return
                menu.detailsUri = "spotify:playlist:" + playlistId
                menu.mediaTitle = name
                menu.description = description
            }
            onMatchesChanged: publish()
            onNameChanged: publish()
            onDescriptionChanged: publish()
            Component.onCompleted: publish()
        }
    }

    Loader { id: editLoader; active: false; sourceComponent: PlaylistEditDialog {} }
    Loader {
        id: deleteLoader
        active: false
        sourceComponent: LibraryConfirmDialog {
            title: qsTr("¿Eliminar de tu biblioteca?")
            confirmText: qsTr("Eliminar")
            onConfirmed: Backend.Actions.setSaved(menu.deleteUri, false)
        }
    }

    // ---- Primary playback actions ----
    Action {
        objectName: "trackPlayAction"
        text: qsTr("Reproducir")
        enabled: menu.canPlay
        onTriggered: {
            if (menu.playHandler) menu.playHandler()
            else if (menu.row) menu.row.play()
            else if (menu.uri !== "") Backend.Library.playContext(menu.uri)
        }
    }
    Action {
        objectName: "contextShuffleAction"
        text: qsTr("Aleatorio")
        enabled: menu.canShuffle
        onTriggered: {
            if (menu.shuffleHandler) menu.shuffleHandler()
            else if (menu.uri !== "") Backend.Library.shuffleContext(menu.uri)
        }
    }
    Action {
        objectName: "trackPlayNextAction"
        text: qsTr("Reproducir a continuación")
        enabled: menu.canPlayNext
        onTriggered: Backend.Player.playNext(menu.uri)
    }
    Action {
        objectName: "addToQueueAction"
        text: qsTr("Agregar a la cola")
        enabled: ((menu.isTrack || menu.isEpisode) && menu.uri !== "")
            || ((menu.isAlbum || menu.isPlaylist) && menu.uri !== "")
        onTriggered: {
            if (menu.isTrack || menu.isEpisode) Backend.Library.addToQueue(menu.uri)
            else Backend.Actions.addContextToQueue(menu.uri)
        }
    }

    // ---- Add to playlist submenu (user's own playlists + picker/create) ----
    LibraryMenu {
        id: playlistSubMenu
        objectName: "addToPlaylistSubMenu"
        title: qsTr("Agregar a playlist")
        seedActions: false
        enabled: menu.isTrack && menu.uri.startsWith("spotify:track:")
        Instantiator {
            active: menu.visible && playlistSubMenu.enabled
            model: Backend.Library.playlists
            delegate: Action {
                required property string playlistId
                required property string name
                required property bool owned
                text: name
                enabled: owned && playlistId !== "" && menu.uri !== ""
                onTriggered: Backend.Library.addToPlaylist(playlistId, menu.uri)
            }
            onObjectAdded: (index, object) => playlistSubMenu.insertAction(Math.min(index, Math.max(0, playlistSubMenu.count - 1)), object)
            onObjectRemoved: (index, object) => playlistSubMenu.removeAction(object)
        }
        Action {
            objectName: "newPlaylistSubAction"
            text: qsTr("Nueva playlist…")
            enabled: menu.uri !== ""
            onTriggered: Nav.openPlaylistPicker(menu.uri)
        }
    }

    // ---- Library membership (like / save / follow) ----
    Action {
        objectName: "trackLikeAction"
        text: menu.effectiveLiked ? qsTr("Quitar de Tus me gusta") : qsTr("Guardar en Tus me gusta")
        enabled: menu.isTrack && menu.uri.startsWith("spotify:track:")
        onTriggered: {
            if (menu.isCurrentTrack || menu.uri === Backend.Player.trackUri)
                Backend.Player.toggleLiked()
            else if (menu.inQueue && menu.queueIndex >= 0)
                Backend.Player.setQueueLiked(menu.queueIndex, !menu.effectiveLiked)
            else
                Backend.Actions.setSaved(menu.uri, !menu.effectiveLiked)
        }
    }
    Action {
        objectName: "contextSaveAction"
        text: menu.isArtist
            ? (menu.savedValue ? qsTr("Dejar de seguir") : qsTr("Seguir"))
            : (menu.savedValue ? qsTr("Quitar de tu biblioteca") : qsTr("Guardar en tu biblioteca"))
        enabled: (menu.isAlbum || menu.isPlaylist || menu.isArtist) && !menu.owned && menu.savedKnown
        onTriggered: Backend.Actions.setSaved(menu.uri, !menu.savedValue)
    }

    // ---- Navigation (album / artist / multi-artist submenu) ----
    Action {
        objectName: "goToAlbumAction"
        text: qsTr("Ir al álbum")
        enabled: menu.isTrack && (menu.albumId !== "" || (menu.isCurrentTrack && menu.uri !== ""))
        onTriggered: {
            if (menu.albumId !== "") Nav.show("album", menu.albumId)
            else Backend.Actions.openCurrent("album")
        }
    }
    Action {
        objectName: "goToArtistAction"
        text: qsTr("Ir al artista")
        enabled: menu.canGoSingleArtist
        onTriggered: {
            if (menu.singleArtistId !== "") Nav.show("artist", menu.singleArtistId)
            else Backend.Actions.openCurrent("artist")
        }
    }
    LibraryMenu {
        id: artistSubMenu
        objectName: "goToArtistSubMenu"
        title: qsTr("Ir al artista")
        seedActions: false
        enabled: menu.canGoArtistMenu
        Instantiator {
            active: menu.visible && artistSubMenu.enabled
            model: menu.artistsList
            delegate: Action {
                required property var modelData
                text: modelData && modelData.name ? modelData.name : ""
                enabled: modelData !== null && modelData !== undefined && (modelData.id || "") !== ""
                onTriggered: Nav.show("artist", modelData.id)
            }
            onObjectAdded: (index, object) => artistSubMenu.insertAction(Math.min(index, artistSubMenu.count), object)
            onObjectRemoved: (index, object) => artistSubMenu.removeAction(object)
        }
    }

    // ---- Radio & credits ----
    Action {
        objectName: "radioAction"
        text: menu.isTrack ? qsTr("Radio de la canción") : qsTr("Radio")
        enabled: (menu.isTrack && menu.uri.startsWith("spotify:track:"))
            || (menu.isArtist && menu.uri.startsWith("spotify:artist:"))
        onTriggered: Backend.Player.startRadio(menu.uri)
    }
    Action {
        objectName: "creditsAction"
        text: qsTr("Ver créditos")
        enabled: menu.isTrack && menu.uri.startsWith("spotify:track:") && !menu.creditsKnownEmpty
        onTriggered: Nav.showCredits(menu.uri)
    }

    // ---- Own playlist management & sidebar pin ----
    Action {
        objectName: "editPlaylistAction"
        text: qsTr("Editar detalles")
        enabled: menu.owned && menu.isPlaylist && menu.detailsKnown
        onTriggered: {
            editLoader.active = true
            const dialog = editLoader.item as PlaylistEditDialog
            dialog.parent = menu.parent
            dialog.openFor(menu.uri.split(":")[2], menu.mediaTitle, menu.description)
        }
    }
    Action {
        objectName: "pinAction"
        text: menu.pinActionLabel()
        enabled: menu.pinnable && menu.uri !== ""
        onTriggered: Backend.Library.toggleLibraryPin(menu.uri)
    }

    // ---- Queue reorder & removals ----
    Action {
        objectName: "queueMoveTopAction"
        text: qsTr("Mover al principio")
        enabled: menu.isTrack && menu.inQueue && menu.queueIndex > 0 && Backend.Player.queueEditable
        onTriggered: Backend.Player.moveInQueue(menu.queueIndex, 0)
    }
    Action {
        objectName: "queueMoveUpAction"
        text: qsTr("Subir")
        enabled: menu.isTrack && menu.inQueue && menu.queueIndex > 0 && Backend.Player.queueEditable
        onTriggered: Backend.Player.moveInQueue(menu.queueIndex, menu.queueIndex - 1)
    }
    Action {
        objectName: "queueMoveDownAction"
        text: qsTr("Bajar")
        enabled: menu.isTrack && menu.inQueue && menu.queueIndex >= 0 && menu.queueIndex + 1 < menu.queueCount && Backend.Player.queueEditable
        onTriggered: Backend.Player.moveInQueue(menu.queueIndex, menu.queueIndex + 1)
    }

    // ---- Sleep timer (optional, Now Playing "…") ----
    LibraryMenu {
        id: sleepMenu
        objectName: "sleepSubMenu"
        title: qsTr("Temporizador")
        seedActions: false
        enabled: menu.showSleepTimer
        Action { text: qsTr("Al terminar esta canción"); checkable: true; checked: Backend.Actions.sleepMinutes === -1; enabled: Backend.Player.hasSession; onTriggered: Backend.Actions.setSleepTimer(-1) }
        Action { text: qsTr("15 minutos"); checkable: true; checked: Backend.Actions.sleepMinutes === 15; onTriggered: Backend.Actions.setSleepTimer(15) }
        Action { text: qsTr("30 minutos"); checkable: true; checked: Backend.Actions.sleepMinutes === 30; onTriggered: Backend.Actions.setSleepTimer(30) }
        Action { text: qsTr("45 minutos"); checkable: true; checked: Backend.Actions.sleepMinutes === 45; onTriggered: Backend.Actions.setSleepTimer(45) }
        Action { text: qsTr("1 hora"); checkable: true; checked: Backend.Actions.sleepMinutes === 60; onTriggered: Backend.Actions.setSleepTimer(60) }
        Action { text: qsTr("Cancelar temporizador"); enabled: Backend.Actions.sleepMinutes !== 0; onTriggered: Backend.Actions.setSleepTimer(0) }
    }

    // ---- Share & destructive actions ----
    Action {
        objectName: "copyLinkAction"
        text: qsTr("Copiar enlace")
        enabled: menu.shareLink !== ""
        onTriggered: Nav.copy(menu.shareLink)
    }
    Action {
        objectName: "removeFromPlaylistAction"
        text: qsTr("Quitar de esta playlist")
        enabled: menu.isTrack && menu.ownPlaylist && menu.playlistId !== ""
        onTriggered: Backend.Library.removeFromPlaylist(menu.playlistId, menu.uri)
    }
    Action {
        objectName: "removeFromQueueAction"
        text: qsTr("Quitar de la cola")
        enabled: menu.isTrack && menu.inQueue && menu.queueIndex >= 0 && Backend.Player.queueEditable
        onTriggered: Backend.Player.removeFromQueue(menu.queueIndex)
    }
    Action {
        objectName: "deletePlaylistAction"
        text: qsTr("Eliminar")
        enabled: menu.owned && menu.isPlaylist
        onTriggered: {
            menu.deleteUri = menu.uri
            deleteLoader.active = true
            const dialog = deleteLoader.item as LibraryConfirmDialog
            dialog.message = qsTr("Esto eliminará «%1» de tu biblioteca.").arg(menu.mediaTitle)
            dialog.parent = menu.parent
            dialog.open()
        }
    }
}
