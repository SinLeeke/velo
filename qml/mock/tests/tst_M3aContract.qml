import QtQuick
import QtTest
import Velo.Backend as Backend

TestCase {
    name: "M3aContract"
    SignalSpy { id: ready; target: Backend.Player; signalName: "analysisReady" }

    function test_playlist_and_editor_use_matching_analysis() {
        Backend.Library.openPlaylist("p1")
        Backend.Library.requestAnalysis()
        const row = Backend.Library.tracks.get(0)
        const uri = row.uri
        compare(row.bpm, 115)
        compare(row.camelotKey, "7B")

        if (JSON.parse(Backend.Player.analysisJson(uri)).bpm === 0)
            tryCompare(ready, "count", 1)
        const analysis = JSON.parse(Backend.Player.analysisJson(uri))
        compare(analysis.bpm, row.bpm)
        compare(analysis.camelotKey, row.camelotKey)
        compare(analysis.beatsMs[1], 522)
        compare(analysis.waveform.low.length, 256)
        compare(analysis.waveform.mid.length, 256)
        compare(analysis.waveform.high.length, 256)
        compare(JSON.parse(Backend.Player.analysisJson("spotify:episode:mock")).bpm, 0)
    }

    function test_round_trip_full_recipe_and_reject_invalid_loop() {
        const edit = { mode: "manual", preset: "fusion", durationMs: 3500, startBMs: 1500,
            volume: "overlap", eq: "bass_swap_center", filter: "lowpass_in_highpass_out",
            effect: "echo_half_end_out", loop: 8, beatSync: true, curve: "graves" }
        Backend.Player.setTransitionJson("m3a", "a", "b", JSON.stringify(edit))
        compare(JSON.parse(Backend.Player.transitionJson("m3a", "a", "b")), edit)
        edit.loop = 3
        Backend.Player.setTransitionJson("m3a", "a", "b", JSON.stringify(edit))
        compare(JSON.parse(Backend.Player.transitionJson("m3a", "a", "b")).loop, 8)
        Backend.Player.clearTransition("m3a", "a", "b")
        compare(JSON.parse(Backend.Player.transitionJson("m3a", "a", "b")).preset, "auto")
    }
}
