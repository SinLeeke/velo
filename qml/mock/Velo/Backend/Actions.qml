pragma Singleton
import QtQuick

// MOCK of Velo.Backend.Actions (docs/CONTRATO.md, M1). Answers at once, never touches the network.
QtObject {
    id: actions
    property string inspectedUri: ""
    property int inspectedSaved: -1          // -1 unknown, 0 no, 1 yes
    property int sleepMinutes: 0             // 0 off, -1 end of song, else minutes
    property real sleepEndsAtMs: 0           // Unix ms of the deadline; 0 without a minutes timer
    signal savedChanged(string uri, bool saved)
    signal navigateRequested(string kind, string id)
    signal creditsReady(string uri, string json)
    function requestCredits(uri) {
        creditsReady(uri, JSON.stringify({title: qsTr("Canción de ejemplo"), source: "track_metadata", partial: true,
            contributors: [{name: qsTr("Artista de ejemplo"), role: "main_artist"}]}))
    }
    function startDjOn(deviceId) {}
    property int djVoicePreviews: 0
    function previewDjVoice() { ++djVoicePreviews }
    // E5b: DJ Livi in Velo. Starts a session (Livi opens with a line) / jumps to the next block.
    function startDj() {
        if (!Player.djAvailable) return
        Player.djActive = true
        Player.isPlaying = true
        Player.hasSession = true
        Player.djSpeak(0)
    }
    function djNextSegment() {
        if (Player.djActive) Player.djSpeak(Player.djDemoStep + 1)
    }
    // L2: requests to the DJ by text (contract for the Rust bridge, codex-back-P1).
    // djRequest(text) sets djRequestState "buscando" at once and answers after a short Timer:
    // "sonando" with djRequestLabel (what plays now), or "sin_resultados" / "error".
    // States: "" (idle) | "buscando" | "sonando" | "sin_resultados" | "error".
    // Mock only: "nada" finds nothing, "falla" fails; lastDjRequest records the text for tests.
    property string djRequestState: ""
    property string djRequestLabel: ""
    property string lastDjRequest: ""
    property string lastDjPlaylistId: ""
    property int djRequestDelay: 600
    // DJ by mood: startDjMood(key) runs the same states as a written request; the label is the
    // mood's name. djMood = the mood asked for last ("" once something else is asked).
    property string djMood: ""
    readonly property var djMoodNames: ({ energia: qsTr("Energía"), fiesta: qsTr("Fiesta"), foco: qsTr("Concentración"),
        calma: qsTr("Relajo"), romance: qsTr("Romántico"), melancolia: qsTr("Melancolía"), sorpresa: qsTr("Sorpréndeme") })
    function startDjMood(key) {
        if (djMoodNames[key] === undefined) return
        djRequest(key)
        djMood = key
    }
    function djRequest(text) {
        const t = String(text === undefined ? "" : text).trim()
        if (t === "") return
        djPlaylistTimer.stop()
        lastDjPlaylistId = ""
        lastDjRequest = t
        djMood = ""
        djRequestLabel = ""
        djRequestState = "buscando"
        djRequestTimer.restart()
    }
    function startDjForPlaylist(playlistId) {
        const id = String(playlistId === undefined ? "" : playlistId).trim()
        if (id === "" || !Player.djAvailable) return
        djRequestTimer.stop()
        lastDjRequest = ""
        lastDjPlaylistId = id
        djMood = ""
        djRequestLabel = ""
        djRequestState = "buscando"
        djPlaylistTimer.restart()
    }
    property Timer djRequestTimer: Timer {
        interval: actions.djRequestDelay
        onTriggered: {
            const t = actions.lastDjRequest.toLowerCase()
            if (t === "nada") { actions.djRequestState = "sin_resultados"; return }
            if (t === "falla") { actions.djRequestState = "error"; return }
            if (!Player.djActive) actions.startDj()
            Player.contextUri = ""
            actions.djRequestLabel = actions.djMood !== "" ? actions.djMoodNames[actions.djMood] : qsTr("Radio de %1").arg(actions.lastDjRequest)
            actions.djRequestState = "sonando"
        }
    }
    property Timer djPlaylistTimer: Timer {
        interval: actions.djRequestDelay
        onTriggered: {
            const id = actions.lastDjPlaylistId
            let found = null
            for (let i = 0; i < Library.playlists.count; ++i) {
                if (Library.playlists.get(i).playlistId === id) { found = Library.playlists.get(i); break }
            }
            if (id === "vacia" || (found && found.trackCount === 0)) {
                actions.djRequestState = "error"
                Player.error(qsTr("Esta playlist no tiene canciones para el DJ."))
                return
            }
            if (id === "falla") {
                actions.djRequestState = "error"
                Player.error(qsTr("Spotify no pudo preparar la radio para esta playlist."))
                return
            }
            const name = found ? found.name : (Library.currentKind === "playlist" && Library.currentTitle !== "" ? Library.currentTitle : id)
            Player.contextUri = ""
            Player.hasSession = true
            Player.isPlaying = true
            Player.djLine = qsTr("Arranco con algo de %1.").arg(name)
            actions.djRequestLabel = name
            actions.djRequestState = "sonando"
        }
    }
    property var savedSet: ({})

    function inspectSaved(uri) { inspectedUri = uri; inspectedSaved = savedSet[uri] ? 1 : 0 }
    function setSaved(uri, on) {
        const next = Object.assign({}, savedSet); next[uri] = on; savedSet = next
        // Like the real refresh of the sidebar: an unfollowed playlist leaves Library.playlists.
        if (!on && uri.startsWith("spotify:playlist:")) {
            const list = Library.playlists, id = uri.slice("spotify:playlist:".length)
            for (let i = list.count - 1; i >= 0; --i) if (list.get(i).playlistId === id) list.remove(i)
        }
        savedChanged(uri, on)
        if (uri === inspectedUri) inspectedSaved = on ? 1 : 0
    }
    function addContextToQueue(uri) {}
    // S9/B2: the playing song's artist/album, from Player.artistId/albumId (empty while the new
    // song resolves: then nothing happens, as the real bridge discards a stale answer).
    function openCurrent(kind) {
        if (kind !== "artist" && kind !== "album") return
        const known = kind === "artist" ? Player.artistId : Player.albumId
        const id = known === undefined ? (kind === "artist" ? "mock-artist" : "mock-album") : known
        if (id !== "") navigateRequested(kind, id)
    }
    function setSleepTimer(minutes) {
        sleepEndsAtMs = minutes > 0 ? Date.now() + minutes * 60000 : 0
        sleepMinutes = minutes
    }
    function shareUrl(uri) {
        const p = uri.split(":")
        return p.length === 3 && p[0] === "spotify" && p[2] !== "" ? "https://open.spotify.com/" + p[1] + "/" + p[2] : ""
    }
}
