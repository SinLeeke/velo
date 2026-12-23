pragma Singleton
import QtQuick

// MOCK of Velo.Backend.Player (docs/CONTRATO.md). Preview only: no timers, positionMs never
// advances on its own (the real bridge pushes it at <= 4 Hz while playing and visible).
QtObject {
    id: player

    property string title: "Marea de cobalto (versión extendida en directo)"
    property string artist: "Lumen Fiel"
    property string album: "Atlas de agua"
    property string trackUri: "spotify:track:mock"
    property url coverUrl: Qt.resolvedUrl("../../assets/cover_teal.png")
    readonly property url artUrl: coverUrl
    property url blurUrl: Qt.resolvedUrl("../../assets/cover_teal_blur.png")
    property int durationMs: 261000
    property int positionMs: 113000
    property bool isPlaying: true
    property bool shuffle: false
    property int repeatMode: 0              // 0 off, 1 context, 2 track
    // B1: like the real bridge, the observed `volume` follows a request after a delay (150 ms
    // here, `volumeLatencyMs`) and every request is echoed in order, so a stale echo can arrive
    // while the user is still dragging. The UI must not jump back to it.
    property int volume: 72
    property int lastAudibleVolume: 72
    property int volumeLatencyMs: 150
    property var volumeRequests: []          // [{v, at}] sent, not yet echoed (newest last)
    property var volumeSent: []              // PREVIEW: every value the UI requested, in order
    onVolumeChanged: if (volume > 0) lastAudibleVolume = volume
    property Timer volumeEcho: Timer {       // mock only; runs just while an echo is pending
        interval: 25
        repeat: true
        running: player.volumeRequests.length > 0
        onTriggered: {
            const now = Date.now()
            let q = player.volumeRequests
            while (q.length > 0 && now - q[0].at >= player.volumeLatencyMs) {
                player.volume = q[0].v
                q = q.slice(1)
            }
            player.volumeRequests = q
        }
    }
    property bool liked: true
    property bool canControl: true
    property bool queueEditable: true       // Q1: Velo is the active device
    property bool queueClearable: queueEditable && Account.signedIn && hasSession && trackUri.length > 0
    property string deviceName: "Spotify · ESCRITORIO-JUAN"
    property bool remote: false              // PREVIEW/tests: true = another device has the playback
    property string deviceIcon: "computer"
    property bool hasSession: true
    property string artistId: "a1"
    property string albumId: "al1"
    // B3: "loading" | "ready" | "unavailable" (the empty text belongs to "ready" with no rows).
    property string queueStatus: "ready"
    property string queueError: ""
    // Mixear (read-only in the real bridge): a crossfade is sounding in Velo's engine, and
    // whether mixing is possible at all (Velo's engine, gapless on, no DJ).
    property bool mixing: false
    // Contexto que suena (playlist, álbum, artista o spotify:collection = Tus me gusta); vacío si se desconoce.
    property string contextUri: ""
    property string contextTitle: ""
    readonly property bool mixAvailable: !remote && Settings.gapless && !djActive
    property var transitionEdits: ({})
    // Ánimo de la canción que suena (análisis de Spotify; llega un momento después del cambio):
    // trackBpm 0 = desconocido; trackEnergy 0–1 (calma → intensa), -1 = desconocida.
    property int trackBpm: 0
    property real trackEnergy: -1
    // V6 «Efectos» (contract: .orquestar/tareas/V6.md). fxSpeed 0.7–1.25 (1 = normal; below 1 is
    // "slowed": pitch and tempo drop together like a vinyl), fxReverb 0–1. fxAvailable is false
    // with Connect on another device or without Velo's own engine (the UI greys the card out).
    property real fxSpeed: 1.0
    property real fxReverb: 0.0
    readonly property bool fxAvailable: hasSession && Account.audioReady && !remote && !djSpeaking
    function setFxSpeed(v) { if (fxAvailable && Number.isFinite(v)) fxSpeed = Math.max(0.7, Math.min(1.25, v)) }
    function setFxReverb(v) { if (fxAvailable && Number.isFinite(v)) fxReverb = Math.max(0, Math.min(1, v)) }
    function resetFx() { fxSpeed = 1.0; fxReverb = 0.0 }

    // E5b: DJ Livi in Velo (contract: docs/CONTRATO.md). While Livi speaks the real backend
    // sets title/artist ("DJ Livi") and the cover to Livi's logo; the mock imitates it.
    property bool djAvailable: true
    property bool djActive: false
    property bool djSpeaking: false
    property string djLine: ""
    // PREVIEW ONLY: with djDemo on, a running DJ session alternates DJ voice and songs every few
    // seconds (only while playing). The real backend has no such timer.
    property bool djDemo: false
    property int djDemoStep: 0
    readonly property var djDemoLines: [
        qsTr("¡Hola! Hoy arranco con algo tranquilo para que entres en calma."),
        qsTr("Volvamos a ese indie que escuchabas en marzo; te va a sonar conocido."),
        qsTr("Cambio de onda: algo con más ritmo para lo que queda de la tarde.")
    ]
    function djSpeak(index) {
        djDemoStep = index
        djLine = djDemoLines[index % djDemoLines.length]
        djSpeaking = true
        title = qsTr("DJ")
        artist = qsTr("DJ")
        coverUrl = Qt.resolvedUrl("../../assets/cover_green.png")
        blurUrl = Qt.resolvedUrl("../../assets/cover_green_blur.png")
    }
    function djPlaySong() {
        djSpeaking = false
        djLine = ""
        title = djDemoStep % 2 ? "Faro sin costa" : "Marea de cobalto (versión extendida en directo)"
        artist = "Lumen Fiel"
        coverUrl = Qt.resolvedUrl("../../assets/cover_teal.png")
        blurUrl = Qt.resolvedUrl("../../assets/cover_teal_blur.png")
    }
    property Timer djDemoTimer: Timer {
        interval: 4000
        repeat: true
        running: player.djDemo && player.djActive && player.isPlaying
        onTriggered: player.djSpeaking ? player.djPlaySong() : player.djSpeak(player.djDemoStep + 1)
    }

    property string paletteBase: "#2E6F86"
    property string paletteGlow: "#7CC9E6"
    property string paletteVeilDark: "#061B24"
    property string paletteVeilLight: "#D7E8EE"
    property string paletteInkDark: "#F4FAFC"
    property string paletteInkLight: "#0D2129"
    property list<string> paletteColors: ["#2E6F86", "#7CC9E6", "#D7E8EE", "#14323D", "#B6A27A"]
    property list<real> paletteWeights: [0.40, 0.25, 0.18, 0.12, 0.05]
    // R5: veil alpha computed for contrast (0..1), published with paletteReady.
    property real paletteVeilDarkOpacity: 1.0
    property real paletteVeilDarkMovingOpacity: 1.0
    property real paletteBlobDarkMovingOpacity: 1.0
    property real paletteBlobLightMovingOpacity: 1.0
    property real paletteVeilLightMovingOpacity: 1.0
    property real paletteVeilLightOpacity: 1.0
    // v0.9.2: alpha of the local scrim behind text and controls (same colour as the veil).
    property real paletteScrimDarkOpacity: 0.0
    property real paletteScrimLightOpacity: 0.0

    property ListModel queue: ListModel {
        ListElement { trackId: "q1"; uri: "spotify:track:q1"; title: "Faro sin costa"; artist: "Lumen Fiel"; album: "Atlas de agua"; durationMs: 198000; imageUrl: ""; liked: false; artistId: "a1"; albumId: "al1"; fromAutoplay: false }
        ListElement { trackId: "q2"; uri: "spotify:track:q2"; title: "Insomne"; artist: "Bosque Bajo, Iria Sol"; album: "Canciones y demos 2019–2023"; durationMs: 210000; imageUrl: ""; liked: true; artistId: "a2"; albumId: "al2"; fromAutoplay: false }
        ListElement { trackId: "q3"; uri: "spotify:track:q3"; title: "Sal en la ventana"; artist: "Lumen Fiel"; album: "Atlas de agua"; durationMs: 244000; imageUrl: ""; liked: false; artistId: "a1"; albumId: "al1"; fromAutoplay: true }
        ListElement { trackId: "q4"; uri: "spotify:track:q4"; title: "Niebla en el puerto"; artist: "Iria Sol"; album: "Costa norte"; durationMs: 205000; imageUrl: ""; liked: false; artistId: "a2"; albumId: "al2"; fromAutoplay: true }
    }
    property ListModel devices: ListModel {
        ListElement { deviceId: "d1"; name: "ESCRITORIO-JUAN"; kind: "Computer"; isActive: true }
        ListElement { deviceId: "d2"; name: "Altavoz salón"; kind: "Speaker"; isActive: false }
    }
    property ListModel outputs: ListModel {
        ListElement { outputId: "output-speakers"; name: qsTr("Altavoces (Realtek Audio)"); isDefault: true }
        ListElement { outputId: "output-headphones"; name: qsTr("Auriculares (USB Audio)"); isDefault: false }
        ListElement { outputId: "output-monitor"; name: qsTr("Monitor (DisplayPort)"); isDefault: false }
    }

    signal paletteReady()
    signal error(string message)
    signal devicesRefreshed(string errorCode)
    signal queueSaved(string playlistId, string name)
    signal transitionsChanged(string playlistId)

    signal analysisReady(string uri)
    readonly property var _analysisSeeds: ({
        "spotify:track:t1": [115, "7B", 261000],
        "spotify:track:t2": [121, "1A", 210000],
        "spotify:track:t3": [128, "10B", 198000]
    })
    property var _analysisRequested: ({})

    function analysisJson(uri) {
        const seed = _analysisSeeds[uri]
        const result = { bpm: 0, camelotKey: "", beatsMs: [], waveform: { low: [], mid: [], high: [] } }
        if (!seed)
            return JSON.stringify(result)
        if (_analysisRequested[uri] !== true) {
            if (_analysisRequested[uri] === undefined) {
                _analysisRequested[uri] = false
                Qt.callLater(function() {
                    _analysisRequested[uri] = true
                    analysisReady(uri)
                })
            }
            return JSON.stringify(result)
        }
        result.bpm = seed[0]
        result.camelotKey = seed[1]
        for (let i = 0; i * 60000 / result.bpm < seed[2]; ++i)
            result.beatsMs.push(Math.round(i * 60000 / result.bpm))
        for (let i = 0; i < 256; ++i) {
            const offset = i + result.bpm
            result.waveform.low.push(0.12 + 0.81 * Math.abs(Math.sin(offset * 0.37)))
            result.waveform.mid.push(0.09 + 0.62 * Math.abs(Math.sin(offset * 0.69)))
            result.waveform.high.push(0.05 + 0.48 * Math.abs(Math.cos(offset * 0.31)))
        }
        return JSON.stringify(result)
    }

    readonly property var _recipeIds: ({
        preset: ["auto", "fade", "crescendo", "fusion", "custom"],
        volume: ["smooth_crossfade", "overlap", "fade_in_fade_out", "cut_fade_out", "cut_fade_in",
            "center_cut", "crossfade", "fade_in_fast_out", "custom"],
        eq: ["bass_swap_center", "bass_swap_end", "bass_swap_start", "three_band_fade", "bass_cut_fast",
            "bass_cut_long", "fade_out_start", "bass_fade_out", "none", "custom"],
        filter: ["lowpass_out", "lowpass_in", "lowpass_in_lowpass_out", "lowpass_in_highpass_out",
            "highpass_out", "highpass_in", "highpass_in_highpass_out", "highpass_in_lowpass_out",
            "highpass_mid_out", "noise_riser_out", "none"],
        effect: ["reverb_center_out", "reverb_end_cut", "reverb_end_out", "delay_half_end_cut",
            "delay_three_quarter_end_cut", "echo_half_end_cut", "echo_half_end_out",
            "echo_three_quarter_end_cut", "echo_three_quarter_end_out", "echo_one_end_cut",
            "echo_one_end_out", "none"],
        curve: ["lineal", "graves"]
    })

    function _recipeDefaults(mode, preset) {
        const recipe = { mode: mode, preset: preset, durationMs: 6000, startBMs: 0,
            volume: "smooth_crossfade", eq: "none", filter: "none", effect: "none",
            loop: 0, beatSync: false, curve: "lineal" }
        if (preset === "fade")
            recipe.volume = "fade_in_fade_out"
        else if (preset === "crescendo") {
            recipe.durationMs = 8000
            recipe.volume = "fade_in_fast_out"
            recipe.filter = "noise_riser_out"
            recipe.effect = "reverb_end_out"
        } else if (preset === "fusion") {
            recipe.eq = "bass_swap_center"
            recipe.filter = "lowpass_in_highpass_out"
            recipe.beatSync = true
            recipe.curve = "graves"
        }
        return recipe
    }

    // What Auto will do with the pair (the real one lives in crates/player/src/automix.rs): the
    // recipe plus `startAMs` (0 = the crossfade ends with A) and a readable `reason`. Ask again
    // after `analysisReady` of either song.
    function autoPlanJson(uriA, durationAMs, uriB, durationBMs) {
        const plan = _recipeDefaults("auto", "auto")
        plan.durationMs = Settings.mixSeconds * 1000
        plan.startAMs = 0
        plan.reason = qsTr("Sin análisis: fundido clásico")
        const a = _analysisSeeds[uriA], b = _analysisSeeds[uriB]
        if (!a || !b || _analysisRequested[uriA] !== true || _analysisRequested[uriB] !== true)
            return JSON.stringify(plan)
        const step = Math.abs(parseInt(a[1]) - parseInt(b[1]))
        const near = Math.min(step, 12 - step) + (a[1].slice(-1) === b[1].slice(-1) ? 0 : 1) <= 1
        const beat = 60000 / a[0]
        plan.beatSync = Math.abs(a[0] / b[0] - 1) <= 0.08
        const beats = plan.beatSync && near && plan.durationMs > 12 * beat ? 16 : 8
        const last = Math.floor(durationAMs / beat / 4) * 4
        plan.durationMs = Math.round(beats * beat)
        plan.startAMs = Math.round((last - beats) * beat)
        plan.eq = "bass_swap_center"
        plan.curve = "graves"
        if (!near) plan.filter = "highpass_out"
        plan.reason = !plan.beatSync ? qsTr("Pulsos distintos: cruce corto y limpio")
            : near ? qsTr("Mismo pulso y tonos compatibles")
            : qsTr("Mismo pulso, pero los tonos chocan: cruce breve con filtro")
        return JSON.stringify(plan)
    }

    // «Reordenar por mezcla»: sorts what is left to play so tempo and key flow. Only the queue
    // changes, never the playlist. PREVIEW: reverses the rows and counts the calls.
    property int mixReorders: 0
    function reorderQueueByMix() {
        if (!queueEditable) { error(qsTr("Solo con Velo como dispositivo.")); return }
        mixReorders++
        for (let i = 1; i < queue.count; ++i) queue.move(i, 0, 1)
    }

    function transitionJson(playlistId, uriA, uriB) {
        const key = JSON.stringify([playlistId, uriA, uriB])
        return transitionEdits[key] || JSON.stringify(_recipeDefaults("auto", "auto"))
    }

    function setTransitionJson(playlistId, uriA, uriB, recipeJson) {
        let value
        try { value = JSON.parse(recipeJson) } catch (error) { return }
        if (!value || !/^[a-zA-Z0-9_-]+$/.test(playlistId))
            return
        const mode = value.mode == null && value.curve != null ? "manual" : value.mode
        if (!["auto", "manual"].includes(mode))
            return
        for (const field of Object.keys(_recipeIds)) {
            if (value[field] != null && !_recipeIds[field].includes(value[field]))
                return
        }
        const recipe = _recipeDefaults(mode, value.preset || (mode === "auto" ? "auto" : "custom"))
        for (const field of Object.keys(recipe)) {
            if (value[field] != null)
                recipe[field] = value[field]
        }
        if (Number.isInteger(value.startAMs) && value.startAMs > 0)
            recipe.startAMs = value.startAMs
        if (value.eq == null && value.curve != null)
            recipe.eq = value.curve === "graves" ? "bass_swap_center" : "none"
        recipe.curve = recipe.eq === "bass_swap_center" ? "graves" : "lineal"
        if (!Number.isInteger(recipe.durationMs) || recipe.durationMs < 1000 || recipe.durationMs > 12000
                || !Number.isInteger(recipe.startBMs) || recipe.startBMs < 0 || recipe.startBMs > 30000
                || ![0, 1, 2, 4, 8, 16].includes(recipe.loop) || typeof recipe.beatSync !== "boolean")
            return
        if (recipe.mode === "auto") {
            clearTransition(playlistId, uriA, uriB)
            return
        }
        const key = JSON.stringify([playlistId, uriA, uriB])
        const json = JSON.stringify(recipe)
        if (transitionEdits[key] === json)
            return
        transitionEdits[key] = json
        transitionsChanged(playlistId)
    }

    function setTransition(playlistId, uriA, uriB, mode, durationMs, startBMs, curve) {
        setTransitionJson(playlistId, uriA, uriB, JSON.stringify(mode === "auto" ? { mode: mode } : {
            mode: mode, durationMs: durationMs, startBMs: startBMs, curve: curve
        }))
    }


    function clearTransition(playlistId, uriA, uriB) {
        const key = JSON.stringify([playlistId, uriA, uriB])
        if (!transitionEdits[key])
            return
        delete transitionEdits[key]
        transitionsChanged(playlistId)
    }

    // M3b: "escuchar transición". El motor real aún no lo ofrece (ver .orquestar/tareas/M3b.md):
    // la interfaz debe comprobar typeof Player.previewTransition === "function".
    property bool transitionPreviewing: false
    property var lastTransitionPreview: null
    function previewTransition(playlistId, uriA, uriB, recipeJson) {
        lastTransitionPreview = { playlistId: playlistId, uriA: uriA, uriB: uriB, recipeJson: recipeJson }
        transitionPreviewing = true
    }
    function stopPreview() { transitionPreviewing = false }

    function playPause() { if (canControl) isPlaying = !isPlaying }
    function next() { if (canControl) positionMs = 0 }
    function previous() { if (canControl) positionMs = 0 }
    function seek(ms) { if (canControl) positionMs = Math.max(0, Math.min(durationMs, ms)) }
    function setVolume(v) {
        if (!canControl) return
        const n = Math.max(0, Math.min(100, Math.round(v)))
        volumeSent = volumeSent.concat([n])
        volumeRequests = volumeRequests.concat([{v: n, at: Date.now()}])
    }
    function toggleShuffle() { if (canControl) shuffle = !shuffle }
    function cycleRepeat() { if (canControl) repeatMode = (repeatMode + 1) % 3 }
    function toggleLiked() { liked = !liked }
    function refreshQueue() {}
    function clearQueue() {
        if (!queueClearable) { error(qsTr("Solo con Velo como dispositivo.")); return }
        queue.clear()
        shuffle = false
    }
    function saveQueueAsPlaylist(name) {
        if (!Account.signedIn) { error(qsTr("Inicia sesión en Spotify para continuar.")); return }
        const title = name.trim()
        if (!title) { error(qsTr("Escribe un nombre para la playlist.")); return }
        if (!trackUri) { error(qsTr("La cola contiene elementos que no se pueden guardar en una playlist.")); return }
        const id = "mock-queue-" + Library.playlists.count
        Library.playlists.append({playlistId: id, name: title, owner: "Juan", imageUrl: "", trackCount: queue.count + 1, pinned: false})
        queueSaved(id, title)
    }
    // Q1: only with Velo as the device; `to` is the row's final index.
    function removeFromQueue(index) {
        if (queueEditable && index >= 0 && index < queue.count) queue.remove(index)
    }
    function moveInQueue(from, to) {
        if (queueEditable && from >= 0 && to >= 0 && from < queue.count && to < queue.count && from !== to)
            queue.move(from, to, 1)
    }
    function inspectQueueTrack(index) {}
    function setQueueLiked(index, saved) {
        if (index >= 0 && index < queue.count) queue.setProperty(index, "liked", saved)
    }
    function startRadio(seedUri) {}
    // Preview/tests can hold a request and complete it explicitly, including empty-to-empty.
    property bool devicesAutoComplete: true
    property int devicesRefreshCount: 0
    function refreshDevices() {
        devicesRefreshCount++
        if (devicesAutoComplete) devicesRefreshed("")
    }
    function refreshOutputs() {}
    function setOutput(outputId) {
        for (let i = 0; i < outputs.count; ++i)
            outputs.setProperty(i, "isDefault", outputs.get(i).outputId === outputId)
    }
    function transferTo(deviceId) {
        queueEditable = deviceId === "d1"
        for (let i = 0; i < devices.count; ++i) {
            const d = devices.get(i)
            devices.setProperty(i, "isActive", d.deviceId === deviceId)
            if (d.deviceId === deviceId)
                deviceName = "Spotify · " + d.name
        }
    }

    // R2: play the queue row `index` (the rows before it are skipped). PREVIEW: the last index asked.
    property int queueSkipIndex: -1
    function playNext(uri) {}
    function skipToQueue(index) {
        if (!canControl || index < 0 || index >= queue.count) return
        queueSkipIndex = index
        const row = queue.get(index)
        title = row.title
        artist = row.artist
        album = row.album
        trackUri = row.uri
        queue.remove(0, index + 1)
    }
}
