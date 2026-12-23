import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../library"

// Inicio's stage, whole: the ring of covers in the middle with the title of the one in front, and
// round it things of other kinds under the same light: the line being sung, the DJ, your artists,
// what comes next, what you left, the named shortcuts and a place on the floor for a guest
// (`stageGuest`). Each one shows only if it has something to say, and only if it fits: a small page
// keeps the covers, the DJ, «Después» and the shortcuts. Positions come from the height, so nothing
// hides behind the island.
Item {
    id: set
    property bool effectsAllowed: true
    property bool atTop: true
    property bool artistsKnown: false
    property bool playlistsKnown: false
    property real pageTop: 0
    // The strip over the page: what is free between Atrás/Adelante and the resting search, and where
    // the search begins now (it grows while in use).
    property real stripFrom: Theme.stage.left
    property real stripTo: width
    property real stripNow: stripTo
    signal opened(Item piece, string kind, string objectId)
    signal navigate(string kind, string itemId)
    signal viewRequested(string view)
    signal menuRequested(Item piece, var entry, real x, real y)
    signal shelvesRequested()
    signal focused()

    // ---- the cast
    property string troupe: "all"                  // "all" | "made" | "recent" | "playlists" | "artists"
    property var cast: []
    readonly property int count: cast.length
    Rows { id: quick; model: Backend.Library.quickAccess; onChanged: set.gather() }
    Rows { id: made; model: Backend.Library.madeForYou; onChanged: set.gather() }
    Rows { id: recent; model: Backend.Library.recent; onChanged: set.gather() }
    Rows { id: albums; model: Backend.Library.savedAlbums; onChanged: set.gather() }
    Rows { id: artists; model: Backend.Library.topArtists; onChanged: set.gather() }
    Rows { id: lists; active: set.troupe === "playlists"; model: Backend.Library.playlists; onChanged: if (!ring.leaving) set.gather() }
    Rows { id: next; limit: Theme.stage.fanCount; model: Backend.Player.queue; onChanged: set.gather() }
    property var people: []
    property var upNext: []
    property var heard: []
    function typeOf(kind) {
        return kind === "artist" ? qsTr("Artista") : kind === "album" ? qsTr("Álbum") : kind === "track" ? qsTr("Canción")
             : kind === "liked" ? qsTr("Colección") : kind === "episode" ? qsTr("Episodio") : qsTr("Playlist")
    }
    // `from` is the row it comes from: the menu reads the album and the artists of a song in it.
    function piece(kind, objectId, name, by, imageUrl, uri, from) {
        const row = from || {}
        return { kind: kind, objectId: String(objectId), name: name, by: by || "", type: typeOf(kind), imageUrl: String(imageUrl || ""), uri: uri,
                 albumId: row.albumId || "", artistId: row.artistId || "", artistsJson: row.artistsJson || "", owned: row.owned === true }
    }
    function rowsOf(which) {
        switch (which) {
        case "quick": return quick.map(r => piece(r.kind, r.objectId, r.kind === "liked" ? qsTr("Tus me gusta") : r.name, "", r.imageUrl, r.uri))
        case "made": return made.map(r => piece("playlist", r.playlistId, r.name, "Spotify", r.imageUrl, "spotify:playlist:" + r.playlistId))
        case "recent": return recent.map(r => {
            const kind = String(r.uri).split(":")[1] || "track"
            return piece(kind, String(r.uri).split(":")[2] || "", r.title, r.artist, r.imageUrl, r.uri, r)
        })
        case "albums": return albums.map(r => piece("album", r.albumId, r.name, r.artist, r.imageUrl, "spotify:album:" + r.albumId, r))
        case "artists": return artists.map(r => piece("artist", r.artistId, r.name, "", r.imageUrl, "spotify:artist:" + r.artistId))
        case "playlists": return lists.map(r => piece("playlist", r.playlistId, r.name, r.owner, r.imageUrl, "spotify:playlist:" + r.playlistId, r))
        }
        return []
    }
    // «Todo»: the shortcuts lead, with a record and a face let in between them.
    function mixed() {
        const lead = rowsOf("quick"), guests = [], a = rowsOf("albums"), b = rowsOf("artists"), c = rowsOf("made")
        for (let i = 0; i < 3; ++i) for (const from of [a, b, c]) if (from[i]) guests.push(from[i])
        const all = []
        while (lead.length || guests.length) {
            for (let i = 0; i < 2 && lead.length; ++i) all.push(lead.shift())
            if (guests.length) all.push(guests.shift())
        }
        return all
    }
    function gather() {
        const from = troupe === "all" ? mixed() : rowsOf(troupe)
        const seen = {}, kept = []
        for (const one of from) {
            const key = one.kind + one.objectId + (one.kind === "liked" ? "" : one.uri)
            if (seen[key] || !one.name) continue
            seen[key] = true
            kept.push(one)
            if (kept.length >= Theme.stage.pool) break
        }
        const print = JSON.stringify(kept)
        if (print !== _cast) {
            const now = ring.frontPiece ? ring.frontPiece.uri : "", at = kept.findIndex(e => e.uri === now)
            _cast = print
            cast = kept
            if (!ring.touched || at < 0) ring.front = kept.length >= 5 ? 0 : Math.floor((kept.length - 1) / 2)
            else ring.front = at
            ring.snap()
        }
        const p = rowsOf("artists")
        if (JSON.stringify(p) !== JSON.stringify(people)) people = p
        const song = r => piece("track", "", r.title, r.artist, r.imageUrl, r.uri, r)
        const n = next.map(song)
        if (JSON.stringify(n) !== JSON.stringify(upNext)) upNext = n
        const l = recent.map(song)
        if (JSON.stringify(l) !== JSON.stringify(heard)) heard = l
    }
    property string _cast: ""
    Component.onCompleted: gather()
    // What you left: with the music stopped, the song that was sounding, where it was; then the last ones.
    readonly property bool halfway: Backend.Player.hasSession && !Backend.Player.isPlaying && String(Backend.Player.trackUri) !== ""
    readonly property var resting: {
        const now = String(Backend.Player.trackUri), rest = heard.filter(one => String(one.uri) !== now)
        return halfway ? [piece("track", "", Backend.Player.title, Backend.Player.artist, Backend.Player.coverUrl, now, Backend.Player)].concat(rest) : rest
    }
    function clock(ms) { const s = Math.max(0, Math.round(ms / 1000)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    // The company leaves, the next one walks in.
    function call(which) {
        if (which === troupe) return
        ring.touched = false
        troupe = which
        ring.swap(gather)
    }
    function enter() {
        ring.enter()
        if (!effectsAllowed || Theme.vinyl.wings <= 0) wingsIn = 1
        else wings.restart()
    }
    function turn(by) { ring.touched = true; ring.turn(by) }

    // ---- where things stand
    readonly property real contentWidth: Theme.stage.contentWidth(width, 0)
    readonly property real sceneHeight: height - Theme.stage.reserve
    readonly property bool wide: contentWidth >= Theme.stage.setWide && sceneHeight >= Theme.stage.setTall
    readonly property bool grand: wide && contentWidth >= Theme.stage.setGrand && count >= 10
    readonly property real unit: Math.max(0.78, Math.min(1.75, Math.min(sceneHeight / Theme.px(562), contentWidth / Theme.px(956))))
    readonly property real axis: (width + Theme.stage.side) / 2
    readonly property bool sings: wide && lyric.has
    readonly property real ceiling: Theme.stage.strip + (choice.inStrip ? 0 : Theme.px(26)) + (wide ? Theme.px(48) * unit : 0)
    readonly property real titleSize: titleFit.size
    readonly property real footHeight: Theme.px(14) + titleBox.height + Theme.px(24) + Theme.px(16) * unit + actions.height + Theme.px(10)
    readonly property real floorY: Math.round(sceneHeight - footHeight)
    readonly property real hero: Math.round(Math.max(Theme.px(130), Math.min((floorY - ceiling) / 1.04, contentWidth * (grand ? 0.24 : wide ? 0.265 : 0.30), Theme.stage.heroMax)))
    readonly property real middle: axis - Theme.stage.recordRoom * hero * 0.5
    readonly property real wing: contentWidth / 2 - hero * (ring.places.x[grand ? 4 : 3] + 0.19) - Theme.stage.recordRoom * hero * 0.5
    readonly property real cornerWidth: Math.min(Theme.px(228) * Math.max(0.86, unit), contentWidth * 0.24)
    readonly property alias moving: ring.moving
    readonly property bool stirring: ring.moving || look !== lookTo
    readonly property real sway: ring.sway + ring.lampTo - look * Theme.stage.parallaxNear * 3
    readonly property alias ring: ring

    HoverHandler { id: pointer; enabled: set.atTop }
    // The wheel turns the ring only over the ring; anywhere else it is the page's. (Not an item over
    // the covers: it would take the pointer from them.)
    readonly property bool overRing: atTop && pointer.hovered && Math.abs(pointer.point.position.x - middle - hero * 0.08) < hero * 1.42
        && pointer.point.position.y > floorY - hero * 1.05 && pointer.point.position.y < floorY + hero * 0.05
    readonly property real lookTo: pointer.hovered && effectsAllowed && Theme.stage.parallax > 0 ? Math.round(Math.max(-1, Math.min(1, 2 * pointer.point.position.x / Math.max(1, width) - 1)) * 50) / 50 : 0
    property real look: lookTo
    Behavior on look { enabled: set.effectsAllowed; SpringAnimation { spring: Theme.stage.lookSpring.spring; damping: Theme.stage.lookSpring.damping; epsilon: 0.004 } }

    // The things at the sides come after the covers, from their own side.
    property real wingsIn: 1
    NumberAnimation { id: wings; target: set; property: "wingsIn"; from: 0; to: 1; duration: Math.max(1, Theme.vinyl.wings); running: false }
    // Each thing in its turn, all in one gesture.
    function arrives(turn) { const t = Math.max(0, Math.min(1, (wingsIn - turn * Theme.vinyl.wingStep) / Theme.vinyl.wingSpan)); return 1 - Math.pow(1 - t, 4) }
    onEffectsAllowedChanged: if (!effectsAllowed) { wings.stop(); wingsIn = 1 }
    function spread(turn) { return Math.max(0, Math.min(1, (wingsIn - turn * Theme.vinyl.wingStep) / Theme.vinyl.wingSpan)) }
    // Between the full stage and the small one they change places: they come in again.
    onWideChanged: if (effectsAllowed && !ring.moving && wingsIn === 1) wings.restart()

    CoverRing {
        id: ring
        property bool touched: false
        function snap() { if (entrance === 0 || Math.abs(position - front) > count) snapPosition() }
        objectName: "home_quickGrid"
        anchors.fill: parent
        cast: set.cast
        hero: set.hero
        middle: set.middle
        floorAt: set.floorY
        planes: set.grand ? 5 : set.wide ? 4 : 3
        places: set.grand ? Theme.stage.ringGrand : Theme.stage.ring
        unit: set.unit
        look: set.look
        effectsAllowed: set.effectsAllowed
        wheelTurns: set.overRing
        onFrontChanged: if (position !== front) touched = true
        onOpened: (piece, entry) => {
            if (entry.kind === "track" || entry.kind === "episode") Backend.Library.openLink(entry.uri)
            else set.opened(piece, entry.kind, entry.objectId)
        }
        onMenuRequested: (piece, entry, x, y) => set.menuRequested(piece, entry, x, y)
        onFocused: set.focused()
    }

    ShaderEffect {
        id: dust
        width: Math.round(set.hero * 3.75)
        height: Math.round(set.hero * 2.16)
        x: set.middle + ring.sway * 0.4 - width / 2
        y: set.floorY - set.hero * 0.55 - height / 2
        visible: set.effectsAllowed && Theme.dark && set.atTop && set.count > 0
        property real phase: 0.4
        property real level: 0.85
        property real scale: Theme.zoomFactor * Math.max(1, set.unit * 0.9)
        property real look: set.look
        property size itemSize: Qt.size(width, height)
        property point origin: Qt.point(x, y)
        property color light: Theme.light.a
        fragmentShader: Qt.resolvedUrl("../glass/shaders/dust.frag.qsb")
        readonly property bool drifts: visible && Theme.v6.live && Backend.Player.isPlaying
        FrameAnimation { running: dust.drifts; onTriggered: dust.phase = (dust.phase + 2 * Math.PI * frameTime * 1000 / Theme.stage.dustTurn) % (2 * Math.PI) }
    }

    // ---- who is on: one line of text, in the strip when there is room beside the search
    Row {
        id: choice
        objectName: "stageChoice"
        readonly property real start: set.stripFrom + Theme.space.lg
        readonly property real room: set.stripTo - Theme.space.lg - start
        readonly property bool inStrip: implicitWidth <= room
        x: inStrip ? Math.max(start, Math.min(start + room - width, set.axis - width / 2)) : set.axis - width / 2
        y: (inStrip ? Theme.stage.stripY : Theme.stage.strip - Theme.px(6)) + (Theme.size.iconButton - height) / 2
        spacing: Theme.px(18)
        opacity: Math.min(1 - Math.min(1, Math.max(0, set.pageTop / Theme.px(60))), inStrip ? Math.max(0, Math.min(1, (set.stripNow - x - width) / Theme.space.md)) : 1)
        enabled: opacity > 0.5
        visible: opacity > 0 && set.count > 0
        Repeater {
            model: [
                { key: "all", label: qsTr("Todo"), has: true },
                { key: "made", label: qsTr("Hecho para ti"), has: made.count > 0 },
                { key: "recent", label: qsTr("Recientes"), has: recent.count > 0 },
                { key: "playlists", label: qsTr("Playlists"), has: set.playlistsKnown },
                { key: "artists", label: qsTr("Artistas"), has: artists.count > 0 }
            ]
            delegate: T.AbstractButton {
                id: tab
                required property var modelData
                objectName: "stageCast_" + modelData.key
                readonly property bool here: set.troupe === modelData.key
                visible: modelData.has
                implicitWidth: tabText.implicitWidth
                implicitHeight: Theme.size.minimumHitTarget
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                text: modelData.label
                Accessible.role: Accessible.RadioButton
                Accessible.name: text
                Accessible.checkable: true
                Accessible.checked: here
                onActiveFocusChanged: if (activeFocus) set.focused()
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
                onClicked: set.call(modelData.key)
                contentItem: Item {
                    implicitWidth: tabText.implicitWidth
                    LibraryLabel {
                        id: tabText
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.text
                        font.pixelSize: Theme.type.body
                        font.weight: Theme.type.bold
                        font.underline: tab.visualFocus
                        color: tab.here || tab.hovered ? Theme.text : Theme.textSecondary
                    }
                    // A stroke of the stage's light under the one that is on.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tabText.y + tabText.height + Theme.px(3)
                        width: tab.here ? parent.width : 0
                        height: Theme.px(3)
                        radius: height / 2
                        color: Theme.accentFill
                        visible: width > 1
                        Behavior on width { enabled: Theme.motion.scale > 0; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.2 } }
                    }
                }
            }
        }
        IconButton {
            objectName: "stageShelves"
            glassLensEnabled: false
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.size.minimumHitTarget
            height: width
            text: qsTr("Ver los estantes")
            iconSource: Qt.resolvedUrl("../../icons/expand_more.svg")
            ink: Theme.textSecondary
            onClicked: set.shelvesRequested()
        }
    }

    // ---- the line being sung
    StageLyric {
        id: lyric
        visible: set.wide
        width: Math.max(0, set.contentWidth - 2 * set.wing - Theme.px(24))
        height: Theme.px(46) * set.unit
        x: set.axis - width / 2 - set.look * Theme.stage.parallaxFar
        y: Theme.stage.strip
        size: Theme.px(28) * set.unit
        effectsAllowed: set.effectsAllowed
        onClicked: set.viewRequested("lyrics")
        onFocused: set.focused()
    }

    // ---- the DJ: up at the left; on a small page, down at the left
    StageDj {
        id: dj
        objectName: "stageDjZone"
        visible: Backend.Player.djAvailable && set.count > 0
        unit: set.unit
        width: set.wide ? Math.min(set.wing, Theme.px(300) * set.unit) : set.cornerWidth
        height: implicitHeight
        x: Theme.stage.left - (1 - set.arrives(2)) * Theme.px(48) - set.look * Theme.stage.parallaxFar
        y: set.wide ? Theme.stage.strip + Theme.px(14) * set.unit : set.cornerY + (set.cornerHeight - height) / 2
        opacity: Math.min(1, set.arrives(2))
        effectsAllowed: set.effectsAllowed
        onFocused: set.focused()
    }
    readonly property real cornerY: floorY + Theme.px(14) * unit
    readonly property real cornerHeight: sceneHeight - cornerY - Theme.px(8)

    // ---- your artists: up at the right
    StageArtists {
        id: faces
        objectName: "stageArtists"
        visible: set.wide && count > 0
        unit: set.unit
        people: set.people
        width: Math.min(set.wing, Theme.px(300) * set.unit)
        height: Math.min((set.floorY - Theme.stage.strip) * 0.66, width / 1.5 + Theme.px(30))
        x: set.width - Theme.stage.right - width + (1 - set.arrives(3)) * Theme.px(48) - set.look * Theme.stage.parallaxFar
        y: Theme.stage.strip + Theme.px(10) * set.unit
        opacity: Math.min(1, set.arrives(3))
        effectsAllowed: set.effectsAllowed
        onOpened: artistId => set.navigate("artist", artistId)
        onMenuRequested: (piece, who, x, y) => set.menuRequested(piece, who, x, y)
        onFocused: set.focused()
    }

    // ---- what you left, at the left; what comes next, at the right
    StageFan {
        id: resume
        objectName: "stageResume"
        visible: set.wide && count > 0
        title: qsTr("Seguir donde quedaste")
        action: qsTr("Reproducir")
        songs: set.resting
        record: true
        progress: set.halfway && Backend.Player.durationMs > 0 ? Backend.Player.positionMs / Backend.Player.durationMs : -1
        rest: set.halfway && Backend.Player.durationMs > 0 ? qsTr("Te quedan %1 de %2").arg(set.clock(Backend.Player.durationMs - Backend.Player.positionMs)).arg(set.clock(Backend.Player.durationMs)) : ""
        come: set.spread(1)
        unit: set.unit
        width: set.cornerWidth
        height: set.cornerHeight
        x: Theme.stage.left - set.look * Theme.stage.parallaxNear * 0.5
        y: set.cornerY
        effectsAllowed: set.effectsAllowed
        onChosen: index => { if (set.halfway && index === 0) Backend.Player.playPause(); else Backend.Library.openLink(songs[index].uri) }
        onMenuRequested: (piece, song, x, y) => set.menuRequested(piece, song, x, y)
        onFocused: set.focused()
    }
    StageFan {
        id: after
        objectName: "stageNext"
        visible: count > 0 && set.count > 0
        mirrored: true
        title: qsTr("Después")
        titleOpens: true
        action: qsTr("Saltar a esta canción")
        songs: set.upNext
        come: set.spread(2)
        unit: set.unit
        width: set.cornerWidth
        height: set.cornerHeight
        x: set.width - Theme.stage.right - width - set.look * Theme.stage.parallaxNear * 0.5
        y: set.cornerY
        effectsAllowed: set.effectsAllowed
        onChosen: index => Backend.Player.skipToQueue(index)
        onMenuRequested: (piece, song, x, y) => set.menuRequested(piece, song, x, y)
        onTitleClicked: set.viewRequested("queue")
        onFocused: set.focused()
    }

    // ---- a place on the floor for the one who lives here (Veli sits in it; empty, it shows nothing)
    Item {
        id: guest
        objectName: "stageGuest"
        visible: set.wide
        width: Math.round(Theme.stage.guest * Math.min(1.5, set.unit))
        height: width
        x: Theme.stage.left - set.look * Theme.stage.parallaxFar
        y: set.floorY + Theme.px(10) - height
        z: 1
    }
    readonly property alias stageGuest: guest

    // ---- the title of the piece in front
    Item {
        id: titleBox
        readonly property real room: Math.max(Theme.px(180), set.contentWidth - 2 * (set.cornerWidth + Theme.px(18)))
        x: set.axis - width / 2
        y: set.floorY + Theme.px(14)
        width: room
        height: Math.round(titleFit.size * 1.12)
        clip: true
        readonly property var now: ring.frontPiece
        property var shown: null
        property var gone: null
        property real swap: 1
        property int way: 1
        onNowChanged: {
            const a = now ? now.uri + now.name : "", b = shown ? shown.uri + shown.name : ""
            if (a === b) { shown = now; return }
            way = ring.front >= ring.position ? 1 : -1
            gone = shown
            shown = now
            if (set.effectsAllowed && gone) change.restart()
            else swap = 1
        }
        NumberAnimation { id: change; target: titleBox; property: "swap"; from: 0; to: 1; duration: Theme.stage.titleSwap; easing.type: Easing.OutQuint }
        QtObject {
            id: titleFit
            // One size for the whole cast: the title never makes the stage jump.
            readonly property real size: Math.round(Math.max(Theme.stage.shoutMin * 0.72, Math.min(Theme.stage.shout * 0.8, Theme.px(52) * set.unit)))
        }
        component Shout: Text {
            property var entry: null
            width: titleBox.width
            height: titleBox.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: entry ? entry.name : ""
            textFormat: Text.PlainText
            color: Theme.text
            font.family: Theme.family
            font.pixelSize: titleFit.size
            font.weight: Font.Black
            font.letterSpacing: Theme.stage.tight * titleFit.size
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.round(titleFit.size * 0.52)
            maximumLineCount: 1
            elide: Text.ElideRight
        }
        Shout { entry: titleBox.gone; visible: titleBox.swap < 1; opacity: Math.max(0, 1 - 1.6 * titleBox.swap); y: -height * titleBox.swap }
        Shout {
            objectName: "stageTitle"
            entry: titleBox.shown
            y: height * (1 - titleBox.swap * set.arrives(1))
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
    }
    LibraryLabel {
        id: meta
        objectName: "stageMeta"
        readonly property var entry: titleBox.shown
        x: titleBox.x
        width: titleBox.width
        y: titleBox.y + titleBox.height + Theme.px(2)
        horizontalAlignment: Text.AlignHCenter
        text: !entry ? "" : entry.by !== "" ? qsTr("%1 · %2").arg(entry.type).arg(entry.by) : entry.type
        opacity: titleBox.swap * Math.min(1, set.arrives(3))
        color: Theme.textSecondary
        font.weight: Theme.type.medium
    }
    StageActions {
        id: actions
        objectName: "stageActions"
        unit: set.unit
        room: titleBox.width
        effectsAllowed: set.effectsAllowed
        come: set.spread(1)
        x: set.axis - width / 2
        y: titleBox.y + titleBox.height + Theme.px(24) + Theme.px(16) * set.unit
        visible: set.count > 0
        onNavigate: kind => set.navigate(kind, "")
        onFocused: set.focused()
    }
}
