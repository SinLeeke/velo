import QtQuick
import "../../theme"

// What every scene of Now Playing gets (SceneStage fills it in). A scene paints the whole room
// behind the cover, the controls and the lyrics, and is the album's reactive too: the sound leaves
// the cover and fills the room. It never paints over the art nor over the text.
//  - Music: Theme.v6 (bass, kick, tones: bass/voice/treble/loudness, swell, flow, waves/spots: the
//    last three beats) and Theme.v7.bands (48 bands). One clock: Theme.v6.stepped().
//  - Colours: Theme.trio.a and .b (they blend) and Theme.trio.pop (it stands out: hits and crests
//    only, little surface), plus the cover's own pixels (`art`, `blur`).
//  - `live` false (paused, hidden, Reducir movimiento, Modo rendimiento): settle into a still,
//    beautiful frame and stop: nothing may keep animating or repainting.
//  - Text: inside the quiet zones hold luminance to `quietLum` (shaders/room.glsl: settle()).
Item {
    id: scene

    property bool live: false
    property real presence: 1                    // 0..1 entrance of the view
    property rect coverRect: Qt.rect(0, 0, 0, 0) // the art at rest, in this item's coordinates
    property real coverCorner: 0                 // its corner radius (half the side when round)
    property Item art: null                      // Image (texture provider) with the cover, or null
    property Item blur: null                     // Image (texture provider): the same cover, tiny and blurred
    property bool artReady: false
    // Quiet zones (x, y, width, height) in px; empty = none. Controls column, lyrics, tool pill.
    property vector4d quietA: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietB: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietC: Qt.vector4d(0, 0, 0, 0)
    property vector4d quietD: Qt.vector4d(0, 0, 0, 0)   // the close button: an icon, 3:1 is enough
    property real quietLum: Theme.g5.npLavaLum   // dark: at most; light: at least
    readonly property real dark: Theme.dark ? 1 : 0
    readonly property color ground: Theme.cover.veil
    Accessible.ignored: true
}
