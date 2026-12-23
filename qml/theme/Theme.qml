pragma Singleton
import QtQuick
import Velo.Backend as Backend
import "palettes.js" as Palettes
import "trio.js" as Trio

// Velo design tokens. Single source of truth for color, type, space, shape, depth and motion.
// Rules:
//  - Components read tokens from here; no literal colors, sizes or durations elsewhere.
//  - Two worlds share these tokens: the cover-drenched Now Playing surface (cover.*)
//    and the neutral library/settings surfaces (surface*, text*, accent).
//  - cover.* colors are computed in Rust once per track (palette extraction + contrast
//    clamping to >= 4.5:1 against the veil) and pushed in through setCoverPalette().
//  - Light/dark switching flips `dark`; the visible transition is a window-level
//    snapshot crossfade (opacity only), never per-property ColorAnimations.
QtObject {
    id: theme

    // ---------------------------------------------------------------- mode
    // Settings → Appearance writes `mode`; `systemDark` is fed from Qt.styleHints.
    property string mode: "system"          // "system" | "light" | "dark"
    // Writable so the app can apply a Windows light/dark change after taking the crossfade
    // snapshot (Main.qml); previews keep this live binding.
    property bool systemDark: Qt.styleHints.colorScheme === Qt.ColorScheme.Dark
    readonly property bool dark: mode === "dark" || (mode === "system" && systemDark)
    property bool reduceMotion: false       // Settings → Appearance
    property bool performanceMode: false    // Settings → Appearance → "Modo rendimiento"
    property bool pauseInBackground: false  // Settings → Appearance: stop effects when the window loses focus
    property bool drift: true               // Settings → Background: slow movement of the blurred art
    property bool windowVisible: true
    property bool windowFocused: true
    property bool playing: true
    readonly property bool highContrast: Qt.styleHints.accessibility.contrastPreference === Qt.HighContrast
    // Lavado de cara, regla 1: dos clases de movimiento.
    //  - INTERACCION (finito, <= slow, lo dispara un gesto: presion, hover, pagina, menu, aviso,
    //    cambio de tema): `interactionAllowed`. No depende de la musica; basta que la ventana se vea
    //    (y tenga foco si "Pausar efectos en segundo plano" o Modo rendimiento lo exigen).
    //    Alimenta `motion.scale` y todos los tokens de duracion.
    //  - AMBIENTE (continuo: deriva, visualizador, respiracion, ticks, halo DJ, onda):
    //    `effectsAllowed` = interaccion + musica sonando. Todo bucle se gatea con este o con
    //    `driftActive`, nunca con `motion.scale`.
    readonly property bool interactionAllowed: windowVisible
        && (windowFocused || !pauseEffectsInBackground)
    readonly property bool effectsAllowed: interactionAllowed && playing
    // Effective switches: Modo rendimiento forces effects off / pause on, whatever the user chose.
    readonly property bool pauseEffectsInBackground: pauseInBackground || performanceMode
    readonly property bool driftActive: drift && !performanceMode && effectsAllowed
    // Settings → Background → «Teñir la interfaz»: the cover palette colors the Now Playing
    // controls (play disc, active tools, visualizer). Off: the same controls in neutral ink.
    property bool tintUi: true

    // ---------------------------------------------------------------- zoom (U1)
    // Ajustes › Apariencia › Tamaño de la interfaz (Settings.uiZoom; Ctrl+Más / Ctrl+Menos / Ctrl+0).
    // Main binds `zoom`. Every length token below (type, space, radius, icons, sizes, panels…)
    // goes through px(), so a zoom change lays the whole UI out again at the new size: text and
    // icons are rasterized at their final size (crisp), hit testing and the native title-bar
    // test keep working, and the window minimum follows. Nothing is a scaled texture.
    property real zoom: 1.0
    readonly property real zoomMin: 0.75
    readonly property real zoomMax: 1.5
    readonly property real zoomFactor: Math.max(zoomMin, Math.min(zoomMax, isFinite(zoom) && zoom > 0 ? zoom : 1))
    function px(n) { return Math.round(n * zoomFactor) }
    // Next zoom on the 0.1 grid: dir 1 up, -1 down, 0 back to 100 %. Clamped to [zoomMin, zoomMax].
    function nextZoom(current, dir) {
        if (dir === 0) return 1
        const tenth = (isFinite(current) && current > 0 ? current : 1) * 10
        const next = dir > 0 ? (Math.floor(tenth + 1e-6) + 1) / 10 : (Math.ceil(tenth - 1e-6) - 1) / 10
        return Math.max(zoomMin, Math.min(zoomMax, Math.round(next * 100) / 100))
    }

    // --------------------------------------------------- neutral world (library, settings)
    // One song, one light. Every colour of the app comes out of a trio (two colours that melt into
    // each other, one that stands out) through theme/trio.js world():
    //  - with music and «Teñir la interfaz» on, the playing cover's trio (`lit`);
    //  - otherwise the trio of the chosen preset (palettes.js; Settings writes `palette`, unknown
    //    names fall back to "velo").
    // Same function, same guarantees: text, textSecondary, textTertiary, accent, blendText >= 4.5:1
    // on bg, surface1-3 and on the light behind the page; the inks of the fills >= 4.5:1 on them;
    // controlBorder and focusRing >= 3:1 (scripts/check_contrast.py, tst_ColorWorld).
    // Roles: `accent` (the pop) belongs to what sounds, what is on and what you press first.
    // blendA -> blendB paint chosen rows, tiles and gradients. Covers bring any other colour.
    property string palette: "velo"
    readonly property var palettes: Palettes.names
    readonly property var paletteLabels: ({ velo: qsTr("Velo"), cobalto: qsTr("Cobalto"), atardecer: qsTr("Atardecer"),
                                            grafito: qsTr("Grafito"), lavanda: qsTr("Lavanda"), ambar: qsTr("Ámbar") })
    function paletteColors(name, isDark) { return Palettes.resolve(name, isDark) }
    property var _swatches: null            // the playing cover's { base, glow, colors }, set in one go
    // The cover of the open playlist or album ({ base, glow, colors }): while its page is on stage it
    // lights the room instead of the song, so there are still three colours, all from one picture.
    property var room: null
    readonly property var _lamp: !tintUi ? null : room ? room : Backend.Player.hasSession ? _swatches : null
    readonly property bool lit: _lamp !== null
    readonly property var _p: lit ? Trio.world(Trio.pick(_lamp, Palettes.pop(palette)), dark)
                                  : Palettes.resolve(palette, dark)
    // A new song crossfades the whole app into its colours (motion.songFade). Light/dark and preset
    // changes are immediate: the window's own transition covers those.
    property bool _wasDark: dark
    property string _wasPalette: palette
    function _changesSong() {
        const same = _wasDark === dark && _wasPalette === palette
        _wasDark = dark
        _wasPalette = palette
        return same && motion.songFade > 0
    }
    on_PChanged: _paint.take(_p, _changesSong())
    Component.onCompleted: { _paint.take(_p, false); trio.take(_trioNow, false) }
    readonly property QtObject _paint: QtObject {
        id: paint
        property bool crossing: false
        function take(world, animate) {
            crossing = animate
            for (const key in world)
                paint[key] = world[key]
            crossing = false
        }
        property color bg
        property color surface1
        property color surface2
        property color surface3
        property color controlBorder
        property color text
        property color textSecondary
        property color textTertiary
        property color textDisabled
        property color accent
        property color accentHover
        property color accentInk
        property color accentFill
        property color accentFillHover
        property color accentFillInk
        property color blendA
        property color blendB
        property color blendInk
        property color blendText
        property color danger
        property color satin
        property color satinHover
        property color glassTint
        property color glassSolid
        property color lightA
        property color lightB
        property color lightPop
        Behavior on bg { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on surface1 { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on surface2 { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on surface3 { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on controlBorder { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on accent { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on accentHover { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on accentFill { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on accentFillHover { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on blendA { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on blendB { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on blendText { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on satin { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on satinHover { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on glassTint { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on glassSolid { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on lightA { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on lightB { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on lightPop { enabled: paint.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
    }
    readonly property color bg:        _paint.bg
    readonly property color surface1:  _paint.surface1   // sidebar, panels
    readonly property color surface2:  _paint.surface2   // cards, rows on hover
    readonly property color surface3:  _paint.surface3   // pressed, segmented track
    readonly property color hairline:  dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.08)   // dividers only (decorative)
    // Edges that identify a control: >= 3:1 (WCAG 1.4.11) on bg and surface1/2/3, both modes.
    readonly property color controlBorder: highContrast ? textSecondary : _paint.controlBorder
    readonly property color scrim:     Qt.rgba(0, 0, 0, dark ? 0.55 : 0.32)

    readonly property color text:          _paint.text
    readonly property color textSecondary: _paint.textSecondary
    readonly property color textTertiary:  _paint.textTertiary
    readonly property color textDisabled:  _paint.textDisabled    // decorative only

    // The colour that stands out, readable as small text on every surface and on accentSoft.
    readonly property color accent:        _paint.accent
    readonly property color accentHover:   _paint.accentHover
    readonly property color accentInk:     _paint.accentInk       // text/icons on accent (>= 4.5:1)
    readonly property color accentSoft:    Qt.rgba(accent.r, accent.g, accent.b, dark ? 0.14 : 0.10)
    // The same colour as a surface (play disc, progress, toggles, primary button): in light mode
    // the vivid tone, while `accent` stays the darker one that reads as small text.
    readonly property color accentFill:      _paint.accentFill      // >= 3:1 on every surface
    readonly property color accentFillHover: _paint.accentFillHover
    readonly property color accentFillInk:   _paint.accentFillInk   // >= 4.5:1 on accentFill
    readonly property color blendA:          _paint.blendA
    readonly property color blendB:          _paint.blendB
    readonly property color blendInk:        _paint.blendInk        // >= 4.5:1 on blendA, blendB and between
    readonly property color blendText:       _paint.blendText       // >= 4.5:1 on every surface and on selection
    readonly property color selection:       Qt.rgba(blendA.r, blendA.g, blendA.b, dark ? 0.20 : 0.12)
    readonly property color danger:        _paint.danger
    readonly property color focusRing:     highContrast ? text : accent

    // The light behind the app (glass/LavaLamp) and the light inside the controls (glass/GlassLens):
    // hue and saturation only, the shaders scale them. page / open: how far it may go under page text
    // and where only glass lies over it (luminance: a ceiling in dark mode, a floor in light).
    readonly property QtObject light: QtObject {
        readonly property color a: theme._paint.lightA
        readonly property color b: theme._paint.lightB
        readonly property color pop: theme._paint.lightPop
        readonly property real gold: Trio.goldness(a, b)
        readonly property real page: theme.dark ? Trio.LIGHT_PAGE.dark : Trio.LIGHT_PAGE.light
        readonly property real open: theme.dark ? Trio.LIGHT_OPEN.dark : Trio.LIGHT_OPEN.light
    }

    // ---------------------------------------------------- cover world (Now Playing)
    // Defaults approximate referencias/ref_01 (teal) until the first track arrives.
    readonly property QtObject cover: QtObject {
        readonly property int blurSourceSize: 96 // Rust's cached background; GPU scales this texture
        readonly property int tipDelay: theme.dj.tipDelay
        property color base:     "#2E6F86"   // dominant hue, raw
        property color veil:     theme.dark ? "#14323D" : "#D7E8EE"   // overlay over the blurred art
        // Veil alpha over the blurred art. Rust picks it per track (with the ink) so the ink keeps
        // >= 4.5:1 against the real composite; setCoverPalette() replaces this default.
        property real  veilOpacity: 1.0
        // T1: veil alpha while the background MOVES (hypnotic drift). The local scrim is hidden then,
        // so Rust computes this higher value to keep the ink >= 4.5:1 over the lightest and darkest
        // dominant colours; CoverBackground fades to it only while the art moves.
        property real  veilMovingOpacity: 1.0
        // T10: the cover's five dominant colours ("#RRGGBB", heaviest first) for the hypnotic lights.
        property var   colors: []
        // T1: highest opacity of the colour lights while the background moves (Rust, per cover).
        property real  blobMovingOpacity: 1.0
        // v0.9.2: the veil is lighter so the blurred art shows; a local scrim of the same colour
        // behind the text and controls (NowPlaying) adds this alpha, and Rust guarantees the ink
        // >= 4.5:1 against blur + veil + scrim. 0 when the backend does not send it.
        property real  scrimOpacity: 0
        property color ink:      theme.dark ? "#F4FAFC" : "#0D2129"   // primary text on veil
        readonly property color inkSoft: theme.coverInkSecondary // compatibility alias for secondary ink
        property color inkFaint: Qt.rgba(ink.r, ink.g, ink.b, 0.34) // decorative tracks and disabled controls only
        property color glow:     "#7CC9E6"   // visualizer, cover blob (vibrant swatch)
        property color pill:     Qt.rgba(ink.r, ink.g, ink.b, theme.dark ? 0.12 : 0.10) // tool pill, active lyric
        property color pillHover: Qt.rgba(ink.r, ink.g, ink.b, theme.dark ? 0.20 : 0.16)
        property color inkDeep:  "#0D2129"   // the palette's dark ink (light-mode text), tints the controls
        // Scalloped play disc and active tools: palette-tinted, or neutral without «Teñir la interfaz».
        readonly property color control:  theme.dark ? "#FFFFFF" : theme.tintUi ? inkDeep : theme.text
        readonly property color controlInk: theme.dark ? (theme.tintUi ? inkDeep : theme.bg) : "#FFFFFF"
        // v0.9.2: active tools of the Now Playing pill: white, merged with active neighbours.
        readonly property color toolActive: "#FFFFFF"
        readonly property color toolActiveInk: theme.tintUi ? inkDeep : theme.dark ? theme.bg : theme.text
    }

    // The same trio on the Now Playing room: `a` and `b` blend (halo, aura, spectrum), `pop` stands
    // out (play disc, progress, beats) with `ink` on it, made readable on the cover's veil. Without
    // «Teñir la interfaz» they are the preset's three. It crosses over with the rest of the app.
    readonly property var _trioNow: tintUi
        ? Trio.of({ base: cover.base, glow: cover.glow, colors: cover.colors, veil: cover.veil }, Palettes.pop(palette), dark)
        : Trio.of({ base: _p.lightA, glow: _p.lightB, colors: [], veil: cover.veil }, Palettes.pop(palette), dark)
    // Where `trio` is heading, whole and at once: for who spreads the new colours by itself (FluidScene).
    readonly property var trioNext: _trioNow
    property bool _trioWasDark: dark
    on_TrioNowChanged: {
        const same = _trioWasDark === dark
        _trioWasDark = dark
        trio.take(_trioNow, same && !flipping && motion.songFade > 0)
    }
    readonly property QtObject trio: QtObject {
        id: npTrio
        property bool crossing: false
        property color a
        property color b
        property color pop
        property color ink
        function take(next, animate) {
            crossing = animate
            a = next.a; b = next.b; pop = next.pop; ink = next.ink
            crossing = false
        }
        Behavior on a { enabled: npTrio.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on b { enabled: npTrio.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
        Behavior on pop { enabled: npTrio.crossing; ColorAnimation { duration: theme.motion.songFade; easing.type: Easing.InOutSine } }
    }

    // Called from Main.qml when the backend publishes a new palette (strings "#RRGGBB").
    function setCoverPalette(p) {
        cover.base = p.base
        cover.veil = dark ? p.veilDark : p.veilLight
        cover.ink = dark ? p.inkDark : p.inkLight
        cover.glow = p.glow
        cover.inkDeep = p.inkLight
        // R5: veil alpha per track; Rust guarantees contrast against the composite cover + veil.
        // Opaque when a caller does not pass it (contrast stays safe).
        const opacity = dark ? p.veilDarkOpacity : p.veilLightOpacity
        cover.veilOpacity = isFinite(opacity) ? Math.max(0, Math.min(1, opacity)) : 1
        const moving = dark ? p.veilDarkMovingOpacity : p.veilLightMovingOpacity
        // Absent (old backend): never lower than the static veil.
        cover.veilMovingOpacity = isFinite(moving) ? Math.max(cover.veilOpacity, Math.min(nowPlaying.veilMovingMax, moving)) : cover.veilOpacity
        const blobs = dark ? p.blobDarkMovingOpacity : p.blobLightMovingOpacity
        cover.blobMovingOpacity = isFinite(blobs) ? Math.max(0, Math.min(1, blobs)) : 1
        const list = []
        if (p.colors)
            for (let i = 0; i < p.colors.length; ++i)
                list.push(String(p.colors[i]))
        cover.colors = list
        _swatches = { base: Qt.color(p.base), glow: Qt.color(p.glow), colors: list }
        const scrim = dark ? p.scrimDarkOpacity : p.scrimLightOpacity
        cover.scrimOpacity = isFinite(scrim) ? Math.max(0, Math.min(1, scrim)) : 0
    }

    // ---------------------------------------------------------------- type
    // Figtree (OFL, bundled in qml/fonts). Geometric, warm, heavy weights hold up as display
    // over busy blurred art, which is what the references ask of their title and lyrics.
    readonly property FontLoader _figtree: FontLoader { source: Qt.resolvedUrl("../fonts/Figtree-Variable.ttf") }
    readonly property string family: _figtree.status === FontLoader.Ready ? _figtree.name : "Segoe UI Variable"

    // Size scale (px at 100 %) and the role each size plays. Not a fixed ratio: 1–2 px steps
    // between the reading sizes (11–16), then wide jumps for headings and display (20–56).
    readonly property QtObject type: QtObject {
        readonly property int micro:    theme.px(11)   // timestamps, counters (tabular figures)
        readonly property int caption:  theme.px(12)   // album line, helper text, column headers
        readonly property int body:     theme.px(14)   // rows, settings labels
        readonly property int title:    theme.px(16)   // row titles, section labels
        readonly property int heading:  theme.px(20)   // settings page title, dialog titles
        readonly property int lyric:    theme.px(28)   // lyric lines (active and inactive share size; only ink/weight change)
        readonly property int display:  theme.px(34)   // Now Playing track title
        readonly property int hero:     theme.px(56)   // playlist header name

        readonly property int regular:  Font.Normal
        readonly property int medium:   Font.Medium
        readonly property int semibold: Font.DemiBold
        readonly property int bold:     Font.Bold
        readonly property int heavy:    Font.ExtraBold

        // Letter spacing in px at the given size (tracking tightens as size grows; floor -0.04em).
        // Thresholds are 100 % sizes: divide by the zoom so a role keeps its tracking at any zoom.
        function tracking(size) {
            const base = size / theme.zoomFactor
            return base >= 48 ? -size * 0.035 : base >= 28 ? -size * 0.02 : base >= 16 ? -size * 0.005 : 0
        }
        readonly property real lyricLineHeight: 1.18
        readonly property real bodyLineHeight: 1.4
    }
    // Use for every time/number column so digits do not jitter while counting.
    readonly property var tabularFeatures: ({ "tnum": 1 })

    // --------------------------------------------------------------- space
    // 4 px base. Tight inside groups (xs/sm), generous between groups (xl+).
    readonly property QtObject space: QtObject {
        readonly property int xxs: theme.px(2)
        readonly property int xs: theme.px(4)
        readonly property int sm: theme.px(8)
        readonly property int md: theme.px(12)
        readonly property int lg: theme.px(16)
        readonly property int xl: theme.px(24)
        readonly property int xxl: theme.px(32)
        readonly property int xxxl: theme.px(48)
        readonly property int gutter: theme.px(28)        // window content inset (matches references)
    }

    // --------------------------------------------------------------- shape
    readonly property QtObject radius: QtObject {
        readonly property int xs: theme.px(4)              // focus ring inner, tiny chips
        readonly property int sm: theme.px(6)              // track-row thumbnails, inputs
        readonly property int md: theme.px(10)             // buttons, segmented items, rows
        readonly property int lg: theme.px(14)             // cards, settings panel, popovers
        readonly property int xl: theme.px(18)             // square cover art (Now Playing)
        readonly property int segment: theme.px(12)        // VSegmented track
        readonly property int segmentInner: theme.px(8)    // its pill: segment minus the 4 px inset (concentric)
        readonly property int field: theme.px(10)
        // Pills: use height / 2 at the call site.
    }

    // Scalloped "cookie" outline used by the play button and circular cover.
    readonly property QtObject scallop: QtObject {
        readonly property int lobesPlay: 9
        readonly property int lobesCover: 16
        readonly property real depth: 0.055      // lobe amplitude as a fraction of the radius
    }

    // Line weights.
    // Hairline and focus ring stay 1 / 2 px at any zoom (crisp edges); the rest follow the zoom.
    readonly property QtObject stroke: QtObject {
        readonly property real hairline: 1
        readonly property real progress: 3 * theme.zoomFactor       // progress/volume track
        readonly property real progressWave: 3.5 * theme.zoomFactor
        readonly property real icon: 2 * theme.zoomFactor           // Material Symbols Rounded, weight 500 equivalent
        readonly property real focus: 2
    }

    // --------------------------------------------------------------- depth
    // For QtQuick.Effects RectangularShadow (SDF, single draw call, no blur passes).
    // The main window shadow and corners come from DWM on Windows 11, not from QML.
    readonly property QtObject elevation: QtObject {
        readonly property var cover:   ({ offsetY: theme.px(18), blur: theme.px(48), spread: -theme.px(6), alpha: 0.38 })   // cover art lifting off the veil
        readonly property var popover: ({ offsetY: theme.px(10), blur: theme.px(28), spread: -theme.px(4), alpha: dark ? 0.50 : 0.18 })
        readonly property var raised:  ({ offsetY: theme.px(4),  blur: theme.px(12), spread: -theme.px(2), alpha: dark ? 0.40 : 0.12 })
        readonly property bool dark: theme.dark
        readonly property color popoverShadow: Qt.rgba(0, 0, 0, popover.alpha)   // RectangularShadow color of popovers and dialogs
    }

    // --------------------------------------------------------------- icons
    readonly property QtObject icon: QtObject {
        readonly property int sm: theme.px(16)
        readonly property int md: theme.px(20)
        readonly property int lg: theme.px(24)
        readonly property int transport: theme.px(22)      // prev / next / shuffle / repeat
        readonly property int play: theme.px(26)           // glyph inside the scalloped disc
    }

    // --------------------------------------------------------------- sizes
    readonly property QtObject size: QtObject {
        readonly property int titleBar: theme.px(44)
        readonly property int toolPill: theme.px(32)
        readonly property int iconButton: theme.px(32)
        readonly property int minimumHitTarget: 32    // screen pixels: still 32 at zoom 0.75
        readonly property int playDisc: theme.px(52)
        readonly property int coverMin: theme.px(200)
        readonly property int coverMax: theme.px(300)
        readonly property int sidebar: theme.px(240)
        readonly property int sidebarCollapsed: theme.px(72)
        // G4: the library sidebar can be resized by dragging its right edge (default `sidebar`).
        // Below `sidebarCompactBelow` its list switches to the compact rows on its own.
        readonly property int sidebarMin: theme.px(200)
        readonly property int sidebarMax: theme.px(420)
        readonly property int sidebarCompactBelow: theme.px(216)
        readonly property int trackRow: theme.px(56)
        readonly property int playerBar: theme.px(80)
        // Main window at 100 %: first size and minimum (the minimum follows the zoom, so a zoomed
        // layout never gets squeezed below what it needs; Main caps it to the screen). The first
        // size has no px() on purpose: it is set before the saved zoom applies, and afterwards
        // the window keeps whatever size the user gives it.
        readonly property int windowWidth: 1100
        readonly property int windowHeight: 680
        readonly property int windowMinWidth: theme.px(860)
        readonly property int windowMinHeight: theme.px(560)
    }

    // --------------------------------------------------------------- motion
    // Final values (S1, docs/S1-plan-animaciones.md). Owned by the S1 animation pass: other
    // components only read these tokens.
    //  - `scale` multiplies every UI duration (interaction class: it ignores whether music plays). "Reducir movimiento" and "Modo rendimiento" set it
    //    to 0, so every Behavior/Animator bound to these tokens becomes an instant change.
    //  - `themeFade`, `viewFade` and `coverFade` are fades, not movement: "Reducir movimiento" keeps
    //    them (a crossfade does not trigger motion sensitivity; the view zoom is dropped instead);
    //    only "Modo rendimiento" sets them to 0.
    //  - Values unchanged from the provisional set: frequent things stay short (90–150 ms),
    //    occasional view changes 220–320 ms, the two crossfades longer because they bridge whole
    //    screens (window 280 ms) or a slow ambient background (cover 700 ms).
    // Easing curves are cubic beziers in QML's bezierCurve form [x1, y1, x2, y2, 1, 1]
    // (Easing.Bezier); they also work on Animators (render thread).
    readonly property QtObject motion: QtObject {
        readonly property int haloHalf: 1100          // ms: half period of the play disc halo breath (ambient, only while playing)
        readonly property int connectGiveUp: 8000    // ms: how long a device transfer shows «Conectando…» before giving up
        readonly property real scale: theme.reduceMotion || theme.performanceMode || !theme.interactionAllowed ? 0 : 1
        readonly property int instant: 90 * scale     // press feedback
        readonly property int fast: 150 * scale       // hover, toggles
        readonly property int base: 220 * scale       // view state changes
        readonly property int slow: 320 * scale       // panels, lyric line handoff
        readonly property int themeFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 280
        readonly property int viewFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 220
        readonly property int coverFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 700
        readonly property int songFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 900   // the app's colours cross to the next song's
        // U1: interface zoom (Ctrl+Más/Menos/0, Ajustes): the window at the old size crossfades
        // into the new layout. A fade, so Reducir movimiento keeps it; Modo rendimiento drops it.
        readonly property int zoomFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 160
        readonly property int shakeStep: 50 * scale
        readonly property real viewZoomFrom: 0.98     // incoming view settles 0.98 → 1 over viewFade (skipped when scale is 0)
        readonly property var easeOut:   [0.16, 1, 0.3, 1, 1, 1]     // exponential out: entering, responding
        readonly property var easeInOut: [0.65, 0, 0.35, 1, 1, 1]    // on-screen movement A→B, crossfades
        readonly property var easeIn:    [0.7, 0, 0.84, 0, 1, 1]     // exits only
        readonly property var npEase: [0.25, 1, 0.5, 1, 1, 1]         // easings.net easeOutQuart: long, even ease-out for the choreography windows

        // S1-NP: Library ↔ Now Playing choreography (components/motion/NowPlayingMorph.qml +
        // views/NowPlaying.qml). A few times per session, so it is the generous one. Everything
        // reads one master progress `presence` (0 = folded into the mini player, 1 = at rest);
        // each element owns a window [start, end] of it. The exit plays the same windows backwards
        // (shorter), so a change of mind halfway reverses from wherever things are. The library
        // stays opaque under Now Playing the whole time (the room fades over it).
        // Reducir movimiento / Modo rendimiento: this view transition is instant.
        readonly property int npEnter: 950 * scale      // presence 0 → 1
        readonly property int npExit: 480 * scale       // presence 1 → 0 (Now Playing folds away)
        readonly property int npArtWait: 120            // longest wait for the big cover to decode before it flies (ms)
        readonly property var npWinBackdrop: [0, 0.6]   // library sinks while the blurred room blooms over it
        readonly property var npWinCover: [0, 0.7]      // cover flies out of the mini player and lands
        readonly property real npCoverLand: 0.85        // position and scale arrive together; last 15% is the landing pop
        readonly property real npCoverPop: 1.045        // the cover lands with a short pop to this scale
        readonly property var npWinRing: [0.36, 0.9]    // circular visualizer opens around the cookie
        readonly property var npWinBand: [0.4, 0.86]    // bottom band grows from its baseline
        readonly property var npWinTop: [0.5, 0.86]     // close disc and tool pill drop in
        readonly property var npWinLyrics: [0.42, 1]    // lyric lines rise, top line first
        readonly property real npLyricsStagger: 0.5     // share of the lyrics window spent staggering lines
        readonly property real npControlsStart: 0.3     // title, progress, transport, volume rise in turn
        readonly property real npControlsStep: 0.07
        readonly property real npControlsSpan: 0.36
        readonly property real npLibrarySink: 0.92      // the library recedes to this under Now Playing
        readonly property real npBloom: 1.15            // blurred background blooms from this scale
        readonly property real npCoverSpin: -8          // cover leaves the mini player turned by this (deg)
        readonly property int npControlsRise: theme.px(28)        // px
        readonly property int npLyricsRise: theme.px(56)          // px
        readonly property int npTopDrop: theme.px(14)             // px
        readonly property real npBandFrom: 0.05         // band height share at the start (never from nothing)
        readonly property real npRingFrom: 0.6          // ring scale at the start
        readonly property real npRingTurn: -45          // ring unwinds from this (deg)

        // S1-NP: cover art as a card under the pointer (CoverArt). The point under the cursor
        // sinks back; a spring follows the pointer and settles flat with a soft bounce on leave.
        // Off (flat) when `scale` is 0 (Reducir movimiento / Modo rendimiento).
        readonly property real tiltMax: 13              // deg at the edge of the art
        readonly property int tiltPerspective: theme.px(700)      // px from the eye to the screen (smaller = stronger)
        readonly property real tiltLift: 1.03           // the card rises a little while hovered
        readonly property int tiltSlop: theme.space.lg  // G4: hover keeps tilting this far past the (lifted) art
        readonly property real tiltShadowShift: theme.px(14)      // px the shadow slides away from the pointer
        readonly property real tiltGlare: 0.2           // specular highlight alpha under the pointer
        readonly property real tiltGlareRadius: 0.75    // fixed gradient, opacity only during hover
        readonly property real tiltSpring: 5            // SpringAnimation.spring
        readonly property real tiltDamping: 0.3         // SpringAnimation.damping (< 1: a small bounce)
        // Cover change (also the DJ's portrait ↔ album art): a crossfade, plus a slight settle.
        readonly property int artFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 450
        readonly property real artFadeZoom: 0.97
    }

    // Light ↔ dark (components/window/ThemeReveal.qml): the new theme is born in the button and
    // floods the window. Reducir movimiento and high contrast keep the short crossfade
    // (`themeFade`); Modo rendimiento and the software renderer change at once or fade.
    property Item revealFrom: null          // who asked, if not the view's theme button (taken and cleared by Main)
    property bool flipping: false           // true while every token flips at once under the photo:
                                            // colours that usually glide jump, so nothing is left halfway
    readonly property QtObject reveal: QtObject {
        readonly property bool on: theme.motion.scale > 0 && !theme.highContrast
        readonly property int ink: 860 * theme.motion.scale     // ms, to dark
        readonly property int dawn: 900 * theme.motion.scale    // ms, to light
        readonly property int back: 520 * theme.motion.scale    // ms from the far corner back to the button
        readonly property int gather: 110 * theme.motion.scale  // the drop swells while the theme flips
        readonly property int settleFrames: 2                   // frames the new theme gets under the photo
        readonly property int giveUp: 400                       // ms without a frame: change at once (not motion)
        readonly property int rim: theme.px(34)                 // the liquid's rounded edge
        readonly property int push: theme.px(15)                // how far it shoves the interface ahead
        readonly property int bend: theme.px(46)                // how far its edge bends the picture
        readonly property int glow: theme.px(88)                // light ahead of the dawn, colour behind the edge
        readonly property int drop: theme.px(20)                // the biggest loose drop
        readonly property real wave: 0.42                       // longest the wave of colour gets, share of the way to the far corner
        // Its three colours: the cover's, or the preset's own when the cover has none to give (a
        // grey wave is no wave of colour). Same hues, vivid enough to fill the window.
        function tones() {
            const t = theme.trio, grey = Trio.dull(t.a) && Trio.dull(t.b)
            return { a: Trio.flood(grey ? theme.blendA : t.a, 0.54), b: Trio.flood(grey ? theme.blendB : t.b, 0.66), pop: t.pop }
        }
        readonly property int glyph: 620 * theme.motion.scale   // the sun / the moon comes up in the button
        readonly property real glyphTurn: -110                  // deg
        readonly property real glyphFrom: 0.35
        readonly property real glyphOvershoot: 2.2
    }

    // Inicio de sesión / primer uso: mismo lenguaje de las referencias.
    readonly property QtObject login: QtObject {
        readonly property int formWidth: theme.px(520)
        readonly property int markSize: theme.px(72)
        readonly property int markIcon: theme.px(34)
        readonly property int heroMark: theme.px(104)   // logo de la pantalla de inicio de sesión
        readonly property int heroGlyph: theme.px(50)
        readonly property int buttonHeight: theme.px(56)
        readonly property real successPulse: 1.08
        readonly property real exitScale: 1.04
        readonly property int shakeDistance: theme.space.sm
    }

    // R1: alert banner of the whole app (components/Toast.qml). Its countdown stops while the
    // pointer or the keyboard focus is on it; a banner with an action waits longer.
    readonly property QtObject toast: QtObject {
        readonly property int width: theme.login.formWidth + theme.space.xxxl
        readonly property int timeout: 5000          // not motion: unaffected by reduceMotion
        readonly property int actionTimeout: 10000
    }

    // R1: tooltip of icon-only buttons (IconButton) on hover or keyboard focus.
    readonly property QtObject tip: QtObject {
        readonly property int delay: 500             // before it shows (not motion)
        readonly property int gap: theme.space.sm    // distance to the button
        readonly property int padding: theme.space.sm
        readonly property int maxWidth: theme.px(320)
    }

    // R1: «Teñir la interfaz» (Settings.tintUi): the library ground takes a faint wash of the
    // playing cover's hue. One flat rectangle, no animation; light enough that every text pair
    // keeps its measured contrast.
    readonly property QtObject tint: QtObject {
        readonly property real alpha: theme.dark ? 0.07 : 0.05
    }

    // ------------------------------------------------------------ visualizer
    readonly property QtObject viz: QtObject {
        readonly property int bands: 48
        readonly property int bandHeight: theme.v1Viz.bandMaxHeight
    }

    // --- Integración de tokens (U2) ---
    // obsoleto (R1): compatibility alias for foreign files; use Theme.library.disabledOpacity.
    readonly property real disabledOpacity: library.disabledOpacity

    // Secondary ink over the cover veil (Rust checks these alphas against veil + blurred art).
    readonly property color coverInkSecondary: Qt.rgba(cover.ink.r, cover.ink.g, cover.ink.b, dark ? 0.62 : 0.8)
    readonly property color coverInkLyric:     Qt.rgba(cover.ink.r, cover.ink.g, cover.ink.b, dark ? 0.74 : 0.8)
    // The vibrant swatch glows on the dark veil but washes out on the light one: use the base hue there.
    // Without «Teñir la interfaz» it is drawn in the cover ink (neutral).
    readonly property color coverVizColor: !tintUi ? cover.ink : dark ? cover.glow : cover.base

    readonly property QtObject control: QtObject {
        readonly property int sliderKnobHeight: theme.icon.sm
        readonly property int toggleWidth: theme.px(46)
        readonly property int toggleHeight: theme.px(28)
        readonly property real toggleKnobInset: theme.space.xs - theme.stroke.hairline
    }

    // F1: one size scale for buttons (LibraryButton `size`, IconButton `size`, LibraryPlayButton
    // `size`; catalog in qml/preview/StyleGuide.qml). md is the library text button as it was
    // (44 px = size.titleBar); sm is the chip / icon-button row; lg is the hero action. Every
    // height keeps >= size.minimumHitTarget at any zoom.
    // Press: down to feel.pressScale at once, release springs back to 1 with one small overshoot
    // (SpringAnimation on scale, a transform). Motion off (Reducir movimiento, Modo rendimiento,
    // hidden window): the release is instant too.
    // Secondary controls on a plain page (PillFrame): action pills and genre / filter chips. The
    // rim keeps 3:1 against the page and the pill's own fill (scripts/check_contrast.py).
    readonly property QtObject pill: QtObject {
        readonly property int height: Math.max(theme.px(40), theme.size.minimumHitTarget)
        readonly property int compact: Math.max(theme.px(28), theme.size.minimumHitTarget)   // inside a list header
        readonly property color fill: theme._paint.satin
        readonly property color fillHover: theme._paint.satinHover
        readonly property color border: theme.dark ? Qt.rgba(theme.blendText.r, theme.blendText.g, theme.blendText.b, 0.60) : theme.controlBorder
        readonly property color borderHover: theme.dark ? theme.blendText : theme.blendA
        function wash(share) { return Qt.tint(theme.bg, Qt.rgba(theme.blendA.r, theme.blendA.g, theme.blendA.b, share)) }
    }

    // The relief of every button (glass/ButtonBody, shaders/relief.frag): one language, two finishes
    // (glass / satin). Fills by kind; the shader adds the volume and the light.
    readonly property QtObject relief: QtObject {
        readonly property bool drawn: !theme.performanceMode && !theme.glass.effectiveHighContrast
        readonly property int pad: theme.px(12)          // room for the shadow and the swell
        readonly property real dropY: 2.5 * theme.zoomFactor
        readonly property real dropBlur: 7 * theme.zoomFactor
        readonly property int lightIn: theme.motion.instant * 1.2     // the light gathers under the pointer ...
        readonly property int lightOut: theme.motion.base             // ... and leaves
        readonly property int sinkIn: theme.motion.instant * 0.6
        readonly property int sinkOut: theme.motion.base
        readonly property int wave: 420
        readonly property color pearlShade: Qt.rgba(0, 0, 0, theme.dark ? 0.45 : 0.40)   // knobs: a white piece needs a firm shadow
        // The groove a piece slides in (segmented, switches, tracks).
        readonly property color groove: theme.g3.glass ? (theme.dark ? Qt.rgba(0, 0, 0, 0.26) : _a(theme.blendA, 0.10))
                                                       : theme.dark ? theme.surface2 : theme.surface3
        readonly property color plainHover: Qt.rgba(theme.text.r, theme.text.g, theme.text.b, 0.10)
        function _a(c, alpha) { return Qt.rgba(c.r, c.g, c.b, alpha) }
        // end 0 = left / top, 1 = right / bottom of the piece
        function fill(kind, end) {
            const glass = theme.g3.glass
            switch (kind) {
            case "primary": {
                const top = Qt.tint(theme.accentFill, Qt.rgba(1, 1, 1, theme.dark ? 0.12 : 0.06))
                return _a(end ? theme.accentFill : top, glass ? Math.max(0.94, theme.g3.primaryAlpha) : 1)
            }
            case "chosen": return end ? theme.blendB : theme.blendA
            case "well": return _a(theme.accent, theme.dark ? 0.15 : 0.11)
            case "ghost": return glass ? theme.g3.controlHover : theme.pill.fill
            case "field": return groove
            case "tile": return glass ? _a(theme.g3.controlFill, theme.g3.controlFill.a * 0.75) : theme.surface2
            default: return glass ? theme.g3.controlFill : theme.pill.fill
            }
        }
        readonly property real sheetLight: theme.dark ? 0.42 - 0.22 * theme.light.gold : 0.30   // of the song's light behind the right-hand sheet
        // Few edges burn at once: only what is on, or what matters most. The rest wait for the pointer.
        function glow(kind) { return kind === "primary" || kind === "chosen" || kind === "well" ? 1 : kind === "tile" ? 0.12 : 0.30 }
        // The section in force in the sidebar: the two blending colours as light, not as paint.
        function section(end) { return _a(end ? theme.blendB : theme.blendA, (theme.dark ? 0.42 : 0.16) * (end ? 0.55 : 1)) }
        function shade(kind) {
            if (kind === "ghost" || kind === "well" || kind === "field") return theme.library.clearPaint
            if (kind === "tile") return theme.dark ? Qt.rgba(0, 0, 0, 0.18) : _a(theme.blendA, 0.10)
            if (kind === "primary") return _a(theme.accentFill, theme.dark ? 0.34 : 0.36)
            if (kind === "chosen") return _a(theme.blendA, theme.dark ? 0.42 : 0.34)
            return theme.dark ? Qt.rgba(0, 0, 0, theme.g3.glass ? 0.30 : 0.42) : _a(theme.blendA, 0.20)
        }
        function rim(kind) {
            return kind === "primary" ? theme.accentFill : kind === "chosen" ? theme.blendText
                 : theme.glass.effectiveHighContrast ? theme.controlBorder : theme.pill.border
        }
    }
    // The icons' own motion (motion/LiveGlyph): once per action, 150-350 ms.
    readonly property QtObject live: QtObject {
        readonly property int cross: 340 * theme.motion.scale
        readonly property int turn: 340 * theme.motion.scale
        readonly property int beat: 340 * theme.motion.scale
        readonly property int fill: 260 * theme.motion.scale
        readonly property int waves: 280 * theme.motion.scale
        readonly property int back: 240 * theme.motion.scale
        readonly property real lean: 3 * theme.zoomFactor
        readonly property real systole: 0.80
        readonly property real diastole: 1.26
        readonly property real overshoot: 1.7
    }
    readonly property QtObject button: QtObject {
        readonly property var height: ({ sm: Math.max(theme.px(32), theme.size.minimumHitTarget),
                                         md: Math.max(theme.size.titleBar, theme.size.minimumHitTarget),
                                         lg: Math.max(theme.px(52), theme.size.minimumHitTarget) })
        readonly property var radius: ({ sm: theme.px(8), md: theme.radius.md, lg: theme.radius.lg })
        readonly property var padding: ({ sm: theme.space.md, md: theme.space.lg, lg: theme.space.xl })
        readonly property var icon: ({ sm: theme.icon.sm, md: theme.icon.md, lg: theme.icon.lg })
        readonly property var font: ({ sm: theme.type.body, md: theme.type.body, lg: theme.type.title })
        // Round play disc: sm = player bar (as it was), lg = the big play of page headers.
        readonly property var play: ({ sm: Math.max(theme.size.iconButton, theme.size.minimumHitTarget),
                                       md: Math.max(theme.px(44), theme.size.minimumHitTarget),
                                       lg: theme.px(56) })
        readonly property var playIcon: ({ sm: theme.icon.md, md: theme.icon.lg, lg: theme.px(28) })
        readonly property real spring: 6
        readonly property real damping: 0.38
        readonly property real epsilon: 0.002
        readonly property bool springs: theme.motion.scale > 0
    }

    // F1: loading skeletons (components/skeleton). Plates in the shape of the content; one shine
    // sweeps the whole window diagonally, driven by ONE clock shared by every plate (each plate
    // only reads `phase`). The clock runs only while a plate is visible, the window is shown and
    // focused, and neither Reducir movimiento nor Modo rendimiento is on; otherwise the plates
    // are static blocks. When the data arrives the content fades in where the plates stood
    // (`reveal`, a fade: Reducir movimiento keeps it, Modo rendimiento drops it).
    readonly property QtObject skeleton: QtObject {
        id: skeletonClock
        readonly property color fill: theme.dark ? theme.surface2 : theme.surface3
        readonly property color shine: theme.dark ? theme.surface3 : theme.surface1
        readonly property int sweep: 1400            // ms: one pass of the shine across the window
        readonly property int rest: 600              // ms of stillness between passes
        readonly property real band: 0.28            // shine width, share of the window diagonal
        readonly property real tilt: 0.35            // the sweep leans: lower plates light a little later
        readonly property int reveal: theme.motion.viewFade
        property int users: 0                        // visible plates (Skeleton.qml counts itself)
        property real phase: 0
        property int pass: 0                         // plates re-measure their window position once per pass
        readonly property bool running: users > 0 && theme.windowVisible && theme.windowFocused
                                        && !theme.reduceMotion && !theme.performanceMode
        // Shine strength (0..1) at a plate whose centre sits at `offset` (0 = top-left, 1 = bottom-right).
        function shineAt(offset) {
            const s = phase * (1 + 2 * band) - band
            const x = Math.max(0, 1 - Math.abs(s - offset) / band)
            return x * x * (3 - 2 * x)
        }
        readonly property SequentialAnimation clock: SequentialAnimation {
            running: skeletonClock.running
            loops: Animation.Infinite
            onRunningChanged: if (!running) skeletonClock.phase = 0
            ScriptAction { script: ++skeletonClock.pass }
            NumberAnimation { target: skeletonClock; property: "phase"; from: 0; to: 1; duration: skeletonClock.sweep; easing.type: Easing.InOutSine }
            PauseAnimation { duration: skeletonClock.rest }
        }
    }

    readonly property QtObject panel: QtObject {
        readonly property int devicePopoverWidth: theme.px(320)
        readonly property int deviceRow: theme.px(52)
        readonly property int pickerWidth: theme.px(320)
        readonly property int pickerRow: theme.px(48)
        readonly property int pickerRows: 6                          // rows before the list scrolls
        readonly property int queueWidth: theme.px(340)
        // G4: the queue/Recientes panel can be resized by dragging its left edge.
        readonly property int queueMinWidth: theme.px(280)
        readonly property int queueMaxWidth: theme.px(520)
        readonly property int queueThumb: theme.px(40)
        readonly property int settingsAvatar: theme.px(56)
    }

    readonly property QtObject nowPlaying: QtObject {
        readonly property real leftColumnRatio: 0.46    // left column share of the width with lyrics
        readonly property real lyricsStartRatio: 0.5    // lyrics pill left edge
        readonly property real coverHeightRatio: 0.46   // cover side vs window height (clamped to size.coverMin..coverMax)
        readonly property int coverMax: theme.px(460)
        readonly property real scallopDepthPlay: 0.09   // the 52 px disc needs deeper notches than the cover
        readonly property real waveLength: 22 * theme.zoomFactor           // wavy progress, px
        readonly property real waveAmplitude: 3 * theme.zoomFactor
        // --- R2 ---
        // Narrow windows: below this the cover gives way so the left column fits (560 px minimum).
        readonly property int coverFloor: theme.px(120)
        // Slow drift of the blurred room («Deriva lenta»): scale breathes between driftScaleMin
        // and driftScaleMax and the layer wanders by driftShift of its size (the minimum scale
        // keeps the edges out of sight); each axis has its own period so the path never visibly
        // repeats. Animators (render thread), only while playing and on screen.
        // User 2026-10-10: "se ve muy estático": about twice the wander, a bit faster.
        readonly property real driftScaleMin: 1.08
        readonly property real driftScaleMax: 1.18
        readonly property real driftShift: 0.045
        // v0.9.2: extra image beyond each edge, > driftShift, so the shift alone (even at scale 1)
        // never uncovers the window.
        readonly property real driftOverscan: 0.06
        readonly property int driftTurnMs: 90000   // one slow turn of the blurred cover («hipnótico»)
        // Hypnotic mode: hypnoticMix = how much the counter-turning swirl blends in at 60 %
        // intensity (0 = off); hypnoticSwirlMs = its turn at 50 % speed.
        readonly property real hypnoticMix: 0.5
        readonly property int hypnoticSwirlMs: 60000
        // Colour blobs (palette lights over the turning art): size vs the window's long side,
        // breathing scale, top opacity at full intensity, hue step of the neighbour colours and
        // the minimum saturation so grey covers still glow a little.
        readonly property real blobSize: 0.62
        readonly property real blobBreath: 1.5
        readonly property real blobAlpha: 0.85
        // T1: the veil never rises above this while the background moves (the art must stay visible);
        // to reach 4.5:1 Rust lowers the lights' top opacity instead (Theme.cover.blobMovingOpacity).
        readonly property real veilMovingMax: 0.90   // Rust stays <= 0.80 except for nearly white art
        readonly property real blobCore: 0.32    // share of the radius that is solid colour
        // Beat reaction of the hypnotic background (bass of the visualizer bands, 0..1).
        readonly property real beatRoomScale: 0.12   // the turning art swells up to +12 %
        readonly property real beatBlobScale: 0.35   // the lights swell up to +35 %
        readonly property real beatGlow: 0.5         // and glow this much brighter
        // The bass rarely drops to 0: below beatFloor counts as still, the rest is stretched
        // to 0..1 and shaped (beatCurve < 1 lifts mid hits) so every kick reads as a jump.
        readonly property real beatFloor: 0.18
        readonly property real beatCurve: 0.7
        readonly property var blobLightDark: [0.22, 0.48]    // lightness band of the lights, dark theme
        readonly property var blobLightLight: [0.68, 0.9]    // and light theme
        // Which of the cover's five colours (heaviest first) each of the six lights takes, and where
        // in the lightness band (0 = deepest, 1 = lightest). Heaviest colour is used twice.
        readonly property var blobColorIndex: [0, 1, 2, 0, 3, 4]
        readonly property var blobLightStep: [0.5, 0.4, 0.6, 1.0, 0.15, 0.85]
        readonly property real blobSaturationLift: 1.15   // the cover's own saturation, a touch richer
        // Extras of the left column (quality line, «Siguiente» pill) show only while the cover
        // keeps this share of the size it wants: the album comes first.
        readonly property real extrasCoverShare: 0.88
        // Soft edge of the local scrim behind the text and controls (v0.9.2).
        readonly property real scrimBlur: theme.px(56)
        readonly property int driftScaleMs: 30000
        readonly property int driftXMs: 40000
        readonly property int driftYMs: 36000
        // Lyrics: after the user scrolls them, following the song resumes after this pause
        // (one-shot, never while paused).
        readonly property int lyricsResumeMs: 3500
        // Volume: how long the gesture's value is held waiting for the backend's echo.
        readonly property int volumeSettleMs: 1500
        // Mouse-wheel notch (Windows convention); touchpads send fractions of it.
        readonly property int wheelNotch: 120
        readonly property int deviceSkeletonRows: 2
        readonly property int deviceMaxRows: 6
    }

    readonly property QtObject vizStyle: QtObject {
        readonly property real alphaTop: 0.92           // band fill at the crest
        readonly property real alphaBottom: 0.38        // band fill at the base
        readonly property real alphaOuter: 0.9          // ring fill at the rim
        readonly property real alphaInner: 0.45
        readonly property real barGap: theme.space.xs
        readonly property real floor: 0.03              // band: silence still leaves a thin line
        readonly property int waveSubdivisions: 4       // interpolated points per band step
        readonly property int waveSmoothing: 2          // 1-2-1 passes across neighbour bands (wave only)
        readonly property real ringFloor: 0.08          // spokes
        readonly property real blobFloor: 0.3           // resting size of the blob
        readonly property int ringSamples: 144          // polygon points per turn
        readonly property real ringSpokeWidth: theme.space.xs
        // Bars follow the volume: height × (volume / 100) ^ volumeCurve (0 when muted). < 1 keeps
        // low volumes readable; the analysis itself stays pre-volume (V1b).
        readonly property real volumeCurve: 0.7
        // G4: the drawn level never leaves its box. Up to `knee` it is drawn as is; above, it
        // bends softly toward 1 (no flat plateau, never past the top edge).
        readonly property real knee: 0.8
        // G4: display-rate smoothing. When the bands arrive slower than the screen refreshes
        // (more than `lerpRatio` display frames apart), the drawing glides from one set to the
        // next over the measured gap (capped at `lerpMaxMs`): one short NumberAnimation per
        // update, nothing in between updates or with the music paused.
        readonly property real lerpRatio: 1.5
        readonly property int lerpMaxMs: 80
        readonly property real fallbackHz: 60   // Screen.refreshRate unknown (0)
    }

    // Window controls: macOS-style discs (fixed palette, same in light and dark) and the Windows caption buttons.
    // R1: also the sizes of both styles (formerly `Theme.caption`, which clashed with type.caption).
    readonly property QtObject windowControls: QtObject {
        readonly property var trafficClose:    ({ fill: "#FF5F57", ring: "#E2463F", glyph: "#4D0000" })
        readonly property var trafficMinimize: ({ fill: "#FEBC2E", ring: "#DFA023", glyph: "#995700" })
        readonly property var trafficZoom:     ({ fill: "#28C840", ring: "#1AAB29", glyph: "#006500" })
        readonly property color trafficIdle:     theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.13)
        readonly property color trafficIdleRing: theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
        readonly property color closeHover: "#C42B1C"
        readonly property color closePress: "#C83C31"
        readonly property color closeInk: "#FFFFFF"
        readonly property int trafficDiameter: theme.px(12)
        readonly property int trafficGap: Math.max(theme.px(8), theme.size.minimumHitTarget - trafficDiameter)
        // The drawing stays 12 px at 100 %; disjoint click cells stay at least 32 screen px.
        // Up/down slop equals half the gap sideways, bringing the target to the window edge.
        readonly property real trafficHitSlop: trafficGap / 2
        readonly property real trafficRing: 0.5
        readonly property int trafficGlyph: theme.px(10)
        readonly property real pressDarken: 1.16
        readonly property int buttonWidth: theme.px(46)
        readonly property real hoverAlpha: 0.09
        readonly property real pressAlpha: 0.05
        readonly property real inactiveOpacity: 0.45
    }

    // --- Biblioteca (U1) ---
    // Library-only tokens (library pages, sidebar, player bar, login). Namespaced under
    // `library` so they never collide with tokens other tasks add for their own surfaces.
    readonly property QtObject library: QtObject {
        // Paint for "no fill" states (avoids the string "transparent" at call sites).
        readonly property color clearPaint: Qt.rgba(0, 0, 0, 0)
        // Whole-control opacity for disabled buttons, cards and fields. Disabled controls are
        // exempt from text contrast (WCAG 1.4.3) but must read as unavailable at a glance.
        readonly property real disabledOpacity: 0.42
        // Keyboard focus ring on accent fills (primary button, play disc): drawn inset by
        // stroke.focus so accent surrounds it on both sides. accentInk vs accent measures
        // 10.1:1 (dark) and 5.9:1 (light), above the 3:1 non-text minimum.
        readonly property color focusOnAccent: theme.accentFillInk
        // Sidebar tint over the real Windows Mica backdrop (no QML blur).
        readonly property real sidebarMicaOpacity: 0.78
        // Playlist / album / Me gusta header artwork.
        readonly property int headerCover: theme.size.coverMin - theme.space.xxl
        // Cards in grids and home shelves (art is square; the text block is size.trackRow tall).
        readonly property int cardWidth: theme.size.coverMin - theme.space.xxxl
        // Comfortable measure for explanatory paragraphs (~85 characters at type.body).
        readonly property int readableWidth: theme.size.sidebar * 3
        // Login form column.
        readonly property int loginFormWidth: theme.size.sidebar * 2
        // Search-as-you-type delay. Not motion: unaffected by reduceMotion.
        readonly property int searchDebounce: 300
        // Smallest scrollbar thumb as a fraction of the track (long lists stay grabbable).
        readonly property real scrollMinimumFraction: 0.05
        // R4: list pages, track rows and their menus.
        readonly property int creditsMaxRows: 7                       // credits rows before the list scrolls
        readonly property int gridArtStep: theme.space.xl             // grid cards grow in steps: art decodes per step, not per pixel of a resize
        readonly property int heroCompactWidth: theme.px(620)         // narrower page headers: smaller art and play disc
        readonly property int heroCompactCover: theme.px(128)
        readonly property real heroWash: theme.dark ? 0.16 : 0.14     // strength of the song's light behind a page header
        readonly property real heroTitleLines: 1.8                    // page titles longer than this many hero lines use type.display
        readonly property int skeletonRows: 6                         // static placeholder rows while a list first loads
        readonly property color contextMenuShadow: Qt.rgba(0, 0, 0, theme.elevation.popover.alpha)
        readonly property int cardBleed: theme.space.sm
        readonly property int chipHeight: theme.size.iconButton
        readonly property int bioExpandedLines: 1000
        readonly property int playlistNameMax: 100
        readonly property int playlistDescriptionMax: 300
        // R3: Inicio, barra lateral, barra de reproducción y Ajustes (s10).
        // Shadow of menus and tooltips (same elevation as the audio popovers).
        readonly property color popoverShadow: Qt.rgba(0, 0, 0, theme.elevation.popover.alpha)
        // Shelf arrows of Inicio: round buttons at the ends of a shelf, shown on hover.
        readonly property int shelfArrow: theme.size.iconButton
        // Share of a shelf's width one arrow click advances (one "page" of cards).
        readonly property real shelfPage: 0.9
        // Hover play disc of cards (MediaCard), inset from the art's bottom-right corner.
        readonly property int cardPlay: theme.size.iconButton + theme.space.sm
        // Static placeholders of Inicio while its first data arrives (no shimmer, nothing runs).
        readonly property int skeletonTiles: 4
        readonly property int skeletonCards: 5
        // Volume: how long the knob holds the user's value waiting for the backend (not motion).
        readonly property int volumeSettle: 1500
        // Spotify Connect device name length (Ajustes › Reproducción).
        readonly property int deviceNameMax: 64
        // Ajustes › Visualizador › Sensibilidad, in percent.
        readonly property int sensitivityMin: 25
        readonly property int sensitivityMax: 200
        readonly property int sensitivityStep: 5
        // Equalizer columns never get narrower than this; below it the bands scroll sideways.
        readonly property int eqColumnCompact: theme.px(28)
        // Ajustes index: rail of sections at the left (as in ref_02), shown when the page is at
        // least `settingsRailMinPage` wide; narrower pages get a row of chips instead.
        readonly property int settingsRail: theme.px(84)
        readonly property int settingsRailItem: theme.px(60)
        readonly property int settingsRailMinPage: theme.px(620)
        // Artwork decode size steps (grids resize continuously; decode only per step).
        readonly property int artDecodeStep: theme.space.xxxl
        readonly property int wheelScroll: theme.size.trackRow
        // Control tracks need >= 3:1 against the neutral surfaces in both themes.
        readonly property color controlTrack: theme.textTertiary
    }
    // --- R1b ---
    // obsoleto (R1): the same object as windowControls (NowPlaying.qml still reads
    // caption.buttonWidth); remove once nothing reads it.
    readonly property QtObject caption: windowControls
    readonly property QtObject sliderInput: QtObject {
        readonly property int volumeDefault: 50
        readonly property int volumeStep: 5
        readonly property int volumePage: 10
        readonly property int seekStepMs: 5000
        readonly property int seekPageMs: 30000
    }

    // --- V1 ---
    readonly property QtObject v1Viz: QtObject {
        readonly property int bandMaxHeight: theme.px(180)
    }

    // --- U3 ---
    readonly property QtObject audioOutput: QtObject {
        readonly property int maxRows: 6
        readonly property int volumePanelHeight: theme.size.trackRow * 2 + theme.space.lg * 2
        // G4: the volume panel stays open while the pointer is within this much of the button
        // or the panel (a small slop, so a slightly loose hand does not fold it).
        readonly property int volumeHoverSlop: theme.space.sm
        readonly property int cardBleed: theme.library.cardBleed // obsoleto: use library.cardBleed
        readonly property color shadow: Qt.rgba(0, 0, 0, theme.elevation.popover.alpha)
    }

    // --- V1b ---
    readonly property QtObject v1bViz: QtObject {
        readonly property real ringInsetRatio: 0.025
    }

    // --- Q1 ---
    // Queue panel docked at the right of the library (it narrows the page, never covers the
    // player bar) and its row editing: drag handle, insertion line, the row being dragged.
    readonly property QtObject queue: QtObject {
        readonly property int width: theme.frame.panel
        readonly property int inset: theme.space.sm                         // gap to the window edge and to the player bar
        readonly property real coverAlpha: 0.88                              // over Now Playing: the cover veil, nearly opaque
        readonly property int handleWidth: theme.icon.sm + theme.space.sm    // drag handle column
        readonly property real dropLine: theme.stroke.focus                 // insertion indicator thickness
        readonly property int dropLineInset: theme.space.lg                 // indicator starts/ends inside the row edges
        readonly property color dropColor: theme.accent
        readonly property color dragFill: theme.accentSoft                   // the row being moved
    }

    // --- T3 --- «Reproduciendo en <dispositivo>» strip under the library player bar.
    readonly property QtObject remoteStrip: QtObject {
        readonly property int height: theme.px(28)
    }

    // --- T5 --- «Reproduciendo» side panel of the library (cover, lyrics card, credits, next in
    // queue). It takes the queue's column (same width and gap), so opening the queue replaces it.
    readonly property QtObject sidePanel: QtObject {
        readonly property int width: theme.frame.panel
        readonly property int lyricsHeight: theme.px(340)       // lyrics card, fixed height
        readonly property int lyricSize: theme.type.heading     // lyric lines in the card (Now Playing uses type.lyric)
        readonly property int creditsRows: 3                    // contributors shown before «Mostrar todo»
        readonly property int tile: theme.panel.queueThumb      // next-in-queue thumbnail
    }

    // --- G4 --- Drag handles on the edges of the sidebar and the queue panel (resize).
    // The frame of the library: three floating sheets (sidebar, right panel, player bar) around the
    // page. What gives way as the window narrows, in this order: the right panel (panelMax ->
    // panelMin), the sidebar (a rail of covers under pageComfort of page), the right panel (closed
    // under resize.minPage). The page never does.
    readonly property QtObject frame: QtObject {
        id: frame
        property real window: 1100                       // the window's width; the library view sets it
        readonly property int margin: theme.px(8)        // from the window to a sheet, and between sheets
        readonly property int gutter: theme.px(20)       // between a sheet and the page
        readonly property int radius: theme.px(20)
        readonly property int pad: theme.px(8)           // inside a sheet; what lies there is radius - pad round
        readonly property int innerRadius: radius - pad
        readonly property int panelMax: theme.px(340)
        readonly property int panelMin: theme.px(288)
        readonly property int panel: Math.round(Math.max(panelMin, Math.min(panelMax, window * 0.273)))
        readonly property int pageComfort: theme.px(440)
        readonly property int rail: margin + 2 * theme.px(6) + 3 * theme.windowControls.trafficDiameter + 2 * theme.windowControls.trafficGap
        readonly property int railSnap: theme.px(150)    // dragged narrower than this, the sidebar folds
        readonly property int drawer: theme.px(272)      // the whole library over the page, from the rail
        readonly property int navRow: theme.px(40)
        readonly property int entryArt: theme.px(44)
        readonly property int entryRow: theme.px(56)
        readonly property int bar: theme.px(76)
        readonly property int barPlay: theme.px(44)
        readonly property int barSeekMin: theme.px(260)  // the progress keeps at least this; tools fold into «Más»
        readonly property int barSeekMax: theme.px(560)
        readonly property int lightsX: Math.round(theme.stage.edge + (theme.stage.dock - 3 * theme.windowControls.trafficDiameter - 2 * theme.windowControls.trafficGap) / 2)
        readonly property int lightsY: theme.px(24)
        readonly property int strip: theme.size.titleBar - margin + theme.space.xs   // the window controls' row inside the sidebar
    }
    // --- Escenario --- The library as one deep room: no panels, no bars. The page runs from edge to
    // edge; over it float the dock (left), the island (bottom) and two small pieces of glass (top).
    readonly property QtObject stage: QtObject {
        id: stage
        readonly property int edge: theme.px(16)                 // from the window to a floating piece
        readonly property int dock: theme.px(72)                 // the side bar put away: a column of pieces
        readonly property int dockTop: theme.px(50)              // under the window controls
        readonly property int dockRadius: theme.px(26)
        readonly property int tile: theme.px(44)                 // one piece of the bar
        readonly property int tileRadius: theme.px(14)
        readonly property int tilePitch: theme.px(50)
        readonly property int railPad: (dock - tile) / 2
        readonly property int railGroup: theme.px(14)            // room of the short line between groups
        readonly property int footTile: theme.px(36)
        readonly property int footTileShort: theme.px(32)
        readonly property int footRadius: theme.px(13)
        readonly property int railShort: theme.px(560)           // a bar shorter than this takes smaller pieces at its foot
        property real side: dock                                 // its width now (Library writes it: dock … drawer)
        readonly property int searchRest: theme.px(230)
        readonly property int searchOpen: theme.px(440)
        readonly property int drawer: theme.px(300)              // the bar open: names, filters, order
        readonly property int pageMin: theme.px(560)             // with less than this left, it opens over the page
        readonly property int gap: theme.px(28)                  // from the dock to the page's text
        readonly property real left: edge + side + gap           // where the page's text begins
        readonly property int right: theme.px(28)
        readonly property int strip: theme.px(60)                // height the top pieces take
        readonly property int stripY: theme.px(14)
        readonly property int veil: theme.px(96)                 // the ceiling's shade over what scrolls under it
        readonly property int floorVeil: theme.px(44)            // its shade begins this much over the island
        readonly property int drawerMs: 420 * theme.motion.scale

        // The island: at rest and grown with a view inside.
        readonly property int islandGap: theme.px(16)            // from the window's foot
        readonly property int islandRadius: theme.px(28)
        readonly property int islandRest: theme.px(920)
        readonly property int islandTight: theme.px(470)         // narrower than this, shuffle and repeat go to «…»
        readonly property int islandH: theme.px(86)
        readonly property int islandLine: theme.px(32)           // axis of its buttons, from its top
        readonly property int islandRail: theme.px(68)           // axis of the progress
        readonly property int islandBreath: theme.px(5)          // it rises this much under the pointer
        readonly property int islandGroup: theme.px(18)          // between its groups
        readonly property int islandGap2: theme.px(4)            // between the extras
        readonly property int islandEnd: theme.px(14)
        readonly property int islandFxH: theme.px(214)
        readonly property int islandView: theme.px(980)
        readonly property int islandViewH: theme.px(380)         // of what it shows inside
        readonly property int islandArt: theme.px(48)
        readonly property int islandCover: theme.px(236)
        readonly property int islandDevicesH: theme.px(156)
        readonly property int islandJamH: theme.px(280)
        readonly property int islandLyric: theme.px(26)
        readonly property int islandPad: theme.px(10)
        readonly property int islandHold: 520                    // ms it stays open after the pointer leaves
        readonly property var islandSpring: ({ spring: 3.4, damping: 0.36 })
        readonly property int reserve: islandH + 2 * islandGap    // pages end above this

        // Liquid glass over the page.
        readonly property real frost: 13 * theme.zoomFactor
        readonly property real bend: 26 * theme.zoomFactor
        readonly property real bevel: 20 * theme.zoomFactor
        readonly property real cap: theme.dark ? 0.27 : 0.80
        readonly property real tint: theme.dark ? 0.34 : 0.52
        readonly property real captureScale: 0.5
        readonly property color shadow: Qt.rgba(0, 0, 0, theme.dark ? 0.62 : 0.22)

        // The lamp.
        readonly property int lampScale: 8
        readonly property real lampOpen: theme.dark ? 0.24 : 0.46
        readonly property int lampMove: 900 * theme.motion.scale
        readonly property int lampRise: 1200 * theme.motion.scale
        readonly property real readingDim: 0.42                  // the light goes down this much while reading a list

        // Type.
        readonly property int shout: theme.px(128)
        readonly property int shoutMin: theme.px(40)
        readonly property real shoutShare: 0.126                 // of the window's height, at most
        readonly property int shelf: theme.px(30)
        readonly property real tight: -0.042
        function fit(advanceAt100, width, tall) { return Math.max(shoutMin, Math.min(shout, Math.floor(tall * shoutShare), Math.floor(100 * width / Math.max(1, advanceAt100)))) }

        readonly property int card: theme.px(184)
        // The arc of covers.
        readonly property real arcRatio: 0.785                   // each cover to the one before it
        readonly property int arcGap: theme.px(20)
        readonly property var arcSpring: ({ spring: 2.6, damping: 0.42 })
        readonly property int arcEnter: 760 * theme.motion.scale
        readonly property int arcStep: 48 * theme.motion.scale
        readonly property real parallax: theme.motion.scale > 0 ? 1 : 0
        readonly property int parallaxFar: theme.px(5)
        readonly property int parallaxNear: theme.px(20)
        // Inicio's ring: the places from the front backwards, in heroes (x aside, base over the floor,
        // size), how dark each stands and how much it turns to the middle.
        readonly property var ring: ({ x: [0, 0.74, 1.12, 0.84, 0.56, 0.34], base: [0, 0.02, 0.05, 0.62, 0.66, 0.5],
                                       size: [1, 0.62, 0.40, 0.27, 0.30, 0.3], shade: [0, 0.18, 0.34, 0.46, 0.56, 0.7], turn: [0, 20, 28, -12, -6, 0] })
        // The same with room to spare: one more plane at each side.
        readonly property int setGrand: theme.px(1400)
        readonly property var ringGrand: ({ x: [0, 0.78, 1.26, 1.52, 1.10, 0.66, 0.36], base: [0, 0.02, 0.05, 0.08, 0.66, 0.72, 0.5],
                                            size: [1, 0.62, 0.44, 0.30, 0.28, 0.32, 0.3], shade: [0, 0.16, 0.30, 0.42, 0.50, 0.56, 0.7], turn: [0, 20, 26, 30, -12, -6, 0] })
        readonly property int pool: 12                           // pieces the ring may hold
        readonly property int heroMax: theme.px(480)
        readonly property int setWide: theme.px(880)             // a page narrower or lower than this keeps the essential
        readonly property int setTall: theme.px(500)
        readonly property real recordOut: 0.29                   // the record out of its sleeve, in heroes
        readonly property real recordRoom: 0.14
        readonly property int recordShow: 620 * theme.motion.scale
        readonly property int recordHide: 160 * theme.motion.scale
        readonly property int recordTurn: 9000                   // ms per turn
        readonly property int orbTurn: 26000
        readonly property int dustTurn: 90000
        readonly property real breath: 0.012
        readonly property int guest: theme.px(120)
        readonly property int fanCount: 4
        readonly property real fanTurn: 5
        readonly property int wingsMs: 900 * theme.motion.scale
        readonly property int titleSwap: 420 * theme.motion.scale
        readonly property int lyricSwap: 460 * theme.motion.scale
        // Your artists' drops in a box of 1.5 x 1: x, y, radius.
        readonly property var drops: [[1.18, 0.34, 0.27], [0.66, 0.52, 0.21], [1.06, 0.80, 0.155], [0.36, 0.24, 0.135], [0.24, 0.74, 0.12]]
        readonly property var lookSpring: ({ spring: 1.6, damping: 0.42 })
        readonly property real tilt: 9                           // degrees a cover turns to the pointer

        // The list page: the sleeve stands at the left, the songs run at the right.
        readonly property int splitAt: theme.px(640)
        readonly property int sleeveMax: theme.px(480)
        readonly property real sleeveShare: 0.34
        readonly property int sleeveGap: theme.px(36)
        readonly property int foldedTitle: theme.px(20)
        readonly property int sleeveRadius: theme.px(18)

        readonly property int titleTop: theme.px(54)
        function titleRise(tall) { return Math.min(shout, Math.floor(tall * shoutShare)) }
        function deckTop(tall) { return titleTop + Math.round(titleRise(tall) * 1.06) + theme.px(48) }
        function contentWidth(windowWidth, inset) { return Math.max(0, windowWidth - left - right - inset) }
        // Where the sleeve of a list stands, known before its page exists: the cover flies there.
        function sleeve(windowWidth, windowHeight, inset) {
            const wide = contentWidth(windowWidth, inset), top = deckTop(windowHeight)
            const side = wide < splitAt ? 0 : Math.round(Math.min(sleeveMax, wide * sleeveShare, windowHeight - top - reserve))
            return Qt.rect(left, top, side, side)
        }

        // Its cover travels from where it was to the front.
        readonly property int travel: 620 * theme.motion.scale
        readonly property int leave: 150
        readonly property int arrive: 460
        readonly property real recede: 0.955                     // the page left behind sinks into the room
        readonly property real approach: 1.035                   // the one that comes starts nearer
    }
    readonly property QtObject resize: QtObject {
        readonly property int handle: theme.px(6)                    // grab strip, centered on the edge
        readonly property int line: theme.stroke.focus               // indicator shown on hover / drag
        readonly property int lineInset: theme.space.lg              // indicator starts/ends inside the edge
        readonly property color lineColor: theme.controlBorder       // >= 3:1 on the panels beside it
        readonly property color lineActive: theme.accent             // while dragging
        readonly property int minPage: theme.px(360)                 // page width the two panels always leave
        readonly property int keyStep: theme.space.lg                // ←/→ on a focused handle
    }

    // --- F3F4 ---
    // Columns of the song lists (# | Título | Álbum | Fecha en que se agregó | Duración), their
    // header strip, and the in-list search / sort toolbar. Columns hide in order (Fecha, then
    // Álbum) below these row widths; the docked queue narrows the page past both.
    readonly property QtObject trackList: QtObject {
        // U4: like Spotify, a row's hover surface starts at the page edge (flush with the header
        // art) and its content ("#", thumbnail) sits this far inside it; the "#" column is as
        // wide as the digits of the longest index of that list, not a fixed 5 digits.
        readonly property int rowInset: theme.space.lg
        readonly property int rowArt: theme.size.trackRow - 2 * theme.space.sm      // row thumbnail
        // Right-hand columns every row has: heart, duration, "..." (their widths, no spacing).
        readonly property int trailingWidth: theme.icon.sm + durationWidth + theme.size.iconButton
        readonly property int albumMinRowWidth: theme.px(560)
        readonly property int addedMinRowWidth: theme.px(760)
        readonly property real albumShare: 0.34                         // of the width left after the fixed columns
        readonly property int addedWidth: theme.size.coverMin - theme.space.xxxl     // fits "Fecha en que se agregó" at type.caption
        readonly property int durationWidth: theme.space.xxxl
        readonly property int headerRow: theme.size.iconButton          // column header strip height
        readonly property int compactRow: theme.size.trackRow - theme.space.lg      // "Ver como: Compacta"
        readonly property real compactTitleShare: 0.6                    // compact rows: title's max share of its column
        readonly property int searchFieldWidth: theme.size.sidebar      // "Buscar en la playlist"
        readonly property int menuWidth: theme.size.sidebar             // "Clasificar por" / "Ver como" menu
        readonly property int toolbarRoomyWidth: theme.size.sidebar * 3 - theme.space.xxxl   // sort button keeps its label above this
    }

    // --- F6 --- Artist page (popular list, discography chips, about card).
    readonly property QtObject artistPage: QtObject {
        readonly property int popularCollapsed: 5       // "Populares" shows 5, "Ver más" up to 10
        readonly property int bioLines: 4               // "Acerca de" before "Leer más"
        readonly property int aboutPhoto: theme.library.headerCover   // portrait in "Acerca de"
        readonly property int chipHeight: theme.library.chipHeight // obsoleto: use library.chipHeight
    }

    // --- F1F2 --- Search: suggestions popup, best result card, songs beside it.
    readonly property QtObject search: QtObject {
        readonly property int fieldWidth: theme.size.sidebar * 2 + theme.space.xxxl   // obsoleto (T3): el campo es searchBox
        readonly property int bestCardWidth: theme.size.sidebar + theme.space.xxxl * 2
        // U4: "Mejor resultado" like Spotify: as tall as the 4 song rows beside it, uniform
        // padding, art (round for artists) with the title and type under it, a play disc that
        // rises in at the bottom right on hover/focus.
        readonly property real bestShare: 0.4           // of the row when side by side (Spotify 2fr / 3fr)
        readonly property int bestArt: theme.size.trackRow * 2 - theme.space.lg   // 96
        readonly property int bestPadding: theme.space.lg + theme.space.xs        // 20
        readonly property int bestPlay: theme.size.titleBar + theme.space.xs      // 48
        readonly property int songsShown: 4            // "Canciones" next to "Mejor resultado"
        readonly property int sideBySideWidth: theme.size.sidebar * 3   // below: best result stacks above songs
    }

    // --- U4 --- Profile page.
    readonly property QtObject profile: QtObject {
        readonly property int topTracksShown: 4         // "Canciones más escuchadas este mes", as Spotify
    }

    // --- U5 --- F5 genre/mood chips over "Tus me gusta" and playlists. Durations come from
    // `motion` (Modo rendimiento / Reducir movimiento make them instant); these are distances.
    readonly property QtObject tagChips: QtObject {
        readonly property int rise: theme.space.xs                 // each chip rises 4 px as it fades in
        readonly property int stagger: 20 * theme.motion.scale    // ms between chips when the tags arrive
        readonly property int staggerMax: 6                        // chips past this enter without delay
    }

    // --- S9/N1 --- Visualizer drawn behind the Library player bar.
    readonly property QtObject playerViz: QtObject {
        readonly property real opacity: 0.24
    }

    // --- H1 --- Inicio: quick access tiles, top tracks.
    readonly property QtObject home: QtObject {
        readonly property int quickTile: theme.size.trackRow            // tile height = its art
        readonly property int quickWideWidth: theme.size.sidebar * 3    // 4 columns above, 2 below
        readonly property int topTracksShown: 5
        readonly property color likedFrom: theme.blendA                 // Liked Songs tile: the preset's two blends
        readonly property color likedTo: theme.blendB
        readonly property color likedInk: theme.blendInk
    }

    // --- vinyl --- Inicio's records and what stands with them. Lengths in covers unless they say px.
    readonly property QtObject vinyl: QtObject {
        readonly property real disc: 0.95                        // its diameter
        readonly property real show: 0.44                        // out of its sleeve when its cover is in front
        readonly property real play: 0.27                        // and this much more while that list sounds
        readonly property real launch: 0.29                      // and this much more on pressing play: it leaves the sleeve
        readonly property real margin: 0.17                      // round the disc: the light it gives off
        readonly property real foot: 0.42                        // under it: its reflection
        readonly property real peek: 0.27                        // what a cover at the sides lets out when pointed at
        // Who stands at its side makes way: with nothing out, with a record, with one that plays, on launching.
        readonly property var room: [0.06, 0.13, 0.25, 0.20]
        readonly property var yieldTo: [0, 1, 1, 0.55, 0.50, 0.40, 0.30]   // by place in the ring: the far ones less
        readonly property var drift: [1, 0.9, 0.7, 0.25, 0.2, 0.2, 0.2]    // and how much each goes with the group
        // A record has weight: it goes past its place and comes back.
        readonly property var weight: ({ spring: 2.1, damping: 0.19, epsilon: 0.0025 })
        readonly property var settle: ({ spring: 1.5, damping: 0.26, epsilon: 0.0025 })
        readonly property int lead: 40 * theme.motion.scale      // the sleeve leans first
        readonly property int tuck: 210 * theme.motion.scale     // back in, before the next one comes out
        readonly property int tipIn: 190 * theme.motion.scale
        readonly property int tipOut: 760 * theme.motion.scale
        readonly property real tip: 2.6                          // degrees the sleeve leans to let it out
        readonly property real tipTurn: 15                       // and turns
        readonly property real playTurn: 5
        readonly property int turn: 3400                         // ms per turn while it sounds
        readonly property real idle: 0.30                        // of that speed while something else sounds
        readonly property real shove: 0.85                       // the push it gets on coming out
        readonly property real burst: 3.2                        // on launching
        readonly property int spinUp: 1300 * theme.motion.scale
        readonly property int spinDown: 2600 * theme.motion.scale
        readonly property int launchOut: 430 * theme.motion.scale
        readonly property int launchHold: 40 * theme.motion.scale
        readonly property real hop: 0.055                        // it comes nearer and up as it leaves
        readonly property real ember: 0.30                       // of its light, with the music stopped
        readonly property int launchBack: 720 * theme.motion.scale
        readonly property int launchWait: 6000                   // ms it waits for the music
        // The arm: its pivot from the centre of the record that plays, its length, the grooves it reads.
        readonly property point pivot: Qt.point(0.50, -0.40)
        readonly property real arm: 0.60
        readonly property real grooveOut: 0.92
        readonly property real grooveIn: 0.50
        readonly property real armRest: 0.98                     // radians off the line to the centre
        readonly property int armIn: 620 * theme.motion.scale
        readonly property int armDrop: 260 * theme.motion.scale
        readonly property int armUp: 240 * theme.motion.scale
        readonly property int armOut: 130 * theme.motion.scale
        // The ring turning: covers have weight and thickness.
        readonly property real lean: 5.5                         // degrees at full speed
        readonly property real leanTurn: 16
        readonly property real card: 0.017                       // thickness of a sleeve
        readonly property real pace: 5.5                         // covers per second that count as full speed
        // Entrance: they come round to their places out of the dark.
        readonly property int enter: 900 * theme.motion.scale
        readonly property int enterStep: 55 * theme.motion.scale
        readonly property real enterSwirl: 2.4
        readonly property real enterRise: 0.42
        readonly property int wings: 1150 * theme.motion.scale
        readonly property real wingStep: 0.09                    // of that, from one thing to the next
        readonly property real wingSpan: 0.52
        // The artist's liquid.
        readonly property int auraTurn: 46000
        readonly property real auraRoom: 0.34
        readonly property var bloom: ({ spring: 1.9, damping: 0.17, epsilon: 0.003 })
        readonly property int heartTurn: 38000
        readonly property real heart: 0.66
        readonly property color milk: "#FFFFFF"                 // in the liquid of the heart
        // The racks under the stage: one sleeve faces you, the rest stand on edge.
        readonly property int rackSide: theme.px(100)            // a sleeve in them, at most
        readonly property real slot: 0.27                        // of a sleeve on edge
        readonly property int slotGap: theme.px(3)
        readonly property var leaf: ({ spring: 3.0, damping: 0.30, epsilon: 0.003 })
        readonly property real rackDisc: 0.40
        // The shortcuts: pieces of glass.
        readonly property int charmW: theme.px(62)
        readonly property int charmH: theme.px(50)
        readonly property int charmRadius: theme.px(19)
        readonly property int charmGlyph: theme.px(17)
        readonly property int charmPad: theme.px(13)
        readonly property int charmTurn: 5200                    // ms for its mechanism to come round
        readonly property color charmLine: Qt.rgba(theme.text.r, theme.text.g, theme.text.b, theme.dark ? 0.24 : 0.42)   // its outline: it reads as a button
        readonly property int trackLine: theme.px(3)
    }

    // --- Escenas --- What stands under Inicio's stage: three scenes of the same room, and the light
    // that goes from one to the next (home/SceneLight).
    readonly property QtObject scenes: QtObject {
        readonly property color ink: "#FFFFFF"                   // words on a picture's own dark light, in both modes
        readonly property color inkSoft: Qt.rgba(1, 1, 1, 0.80)
        function unit(w, h) { return Math.max(0.84, Math.min(1.55, Math.min(w / theme.px(1100), h / theme.px(680)))) }
        function small(u) { return Math.round(theme.type.body * Math.max(1, Math.min(1.35, u))) }
        readonly property int title: theme.px(46)
        readonly property int titleGap: theme.px(20)             // from a title to its scene
        readonly property int air: theme.px(26)                  // over a title
        readonly property int titleIn: 760 * theme.motion.scale
        readonly property int enter: 1150 * theme.motion.scale   // a scene comes in, once
        readonly property real gaze: 0.60                        // where one looks, in windows from its top: that scene is lit
        readonly property int tint: 700 * theme.motion.scale     // its colours melt into the last ones
        readonly property real glow: 0.74                        // its lamp, next to the stage's
        readonly property real beam: 0.30                        // the spotlights go on under the stage, dimmer
        readonly property int hoverHold: 60                      // ms the pointer rests on a door before it opens

        // «Hecho para ti»: doors. One is open; the others are a slit of their picture.
        readonly property int doorTall: theme.px(344)
        readonly property int doorGap: theme.px(8)
        readonly property int doorSlit: theme.px(50)             // the thinnest
        readonly property int doorSlitMax: theme.px(104)
        readonly property real doorOpen: 1.26                    // the open one, in heights, at least
        readonly property real doorOpenMax: 2.5
        readonly property real doorFoot: 0.17                    // of its height: the reflection
        readonly property int doorRadius: theme.px(20)
        readonly property int doorName: theme.px(38)
        readonly property var doorSpring: ({ spring: 3.1, damping: 0.40 })
        readonly property int doorTurn: 9000                     // ms per turn of its record
        readonly property int doorDrift: 24000

        // «Radios para ti»: the dial. Heights from the scene's top, at unit 1.
        readonly property int dialTall: theme.px(346)
        readonly property int dialCrown: theme.px(106)           // the middle of the discs, where the arc is highest
        readonly property int dialBow: theme.px(44)              // how much it drops at its ends
        readonly property int dialScale: theme.px(120)           // the scale, under the discs' middle
        readonly property int dialSmall: theme.px(92)
        readonly property int dialBig: theme.px(186)
        readonly property int dialPitchMax: theme.px(230)
        readonly property int dialName: theme.px(32)
        readonly property var dialSpring: ({ spring: 4.2, damping: 0.42 })
        readonly property int dialPulse: 1400 * theme.motion.scale
        readonly property int dialDrift: 16000

        // «Tus playlists»: the crate.
        readonly property int crateSide: theme.px(238)
        readonly property int crateSky: theme.px(22)             // over the highest sleeve
        readonly property real crateRise: 0.26                   // how far a sleeve comes up, in sides
        readonly property int crateDeep: 15                      // sleeves in sight
        readonly property int crateLeap: 6
        readonly property real crateBack: 0.095
        readonly property real crateFar: 1.12                    // where the row would end, in widths
        readonly property real crateNear: 0.80                   // the size a far one takes when it is up
        readonly property real crateGap: 0.44
        readonly property real crateTurn: -34                    // degrees
        readonly property real crateClimb: 0.36                  // the floor at the end of the row, in sides over the front's
        readonly property real crateWall: 0.27                   // height of its walls, in sides
        readonly property int crateName: theme.px(40)
        readonly property var crateSpring: ({ spring: 3.6, damping: 0.44 })
    }

    // --- bill --- Inicio under the stage: the artists' poster, the glass numbers of the top songs and
    // the crate of recommended records (components/home/Bill*.qml).
    readonly property QtObject bill: QtObject {
        readonly property real seenAt: 0.80            // a piece plays its entrance when its top crosses this much of the window
        readonly property int near: theme.px(260)      // and loads its pictures this long before
        // Several things move as one: each takes a window of the entrance.
        readonly property int enter: 1500 * theme.motion.scale
        readonly property var stepSpring: ({ spring: 2.4, damping: 0.40 })      // who steps forward has weight
        readonly property var lookSpring: ({ spring: 1.8, damping: 0.46 })
        readonly property int dwell: 70                // ms on a name before the light turns to it

        // The poster.
        readonly property int people: 12
        readonly property real posterShare: 0.66       // of the window's height
        readonly property int posterMin: theme.px(392)
        readonly property int posterMax: theme.px(660)
        readonly property real namesShare: 0.62        // of the page's width
        readonly property int headline: theme.px(208)  // the first name, at most
        readonly property var tiers: ([{ from: 1, to: 3, size: 0.092 }, { from: 3, to: 6, size: 0.060 }, { from: 6, to: 12, size: 0.040 }])
        // Where they stand, by rank (x in portraits from the middle of the group, size, depth of the floor).
        readonly property var group: ([{ x: 0, size: 1, back: 0 }, { x: -0.56, size: 0.80, back: 0.02 }, { x: 0.52, size: 0.76, back: 0.03 },
                                       { x: -0.90, size: 0.62, back: 0.05 }, { x: 0.90, size: 0.58, back: 0.06 }])
        readonly property real parallax: theme.px(26)

        // The songs.
        readonly property var numbers: ([1, 0.62, 0.54, 0.475, 0.42])           // height of each number
        readonly property var bases: ([0, 0.036, 0.066, 0.092, 0.114])          // how far back each stands on the floor
        readonly property real numberShare: 0.42       // of the window's height
        readonly property int numberMin: theme.px(232)
        readonly property int numberMax: theme.px(470)
        readonly property real firstShare: 0.455       // of the width, for number one
        readonly property var stands: ([theme.px(600), theme.px(740)])          // narrower than these: three, four
        readonly property int rows: 4                  // in the two columns, folded
        readonly property int twoColumns: theme.px(760)
        readonly property real discOut: 0.32
        readonly property int discMs: 420 * theme.motion.scale

        // The crate.
        readonly property real crateShare: 0.66
        readonly property int crateMin: theme.px(384)
        readonly property int crateMax: theme.px(640)
        readonly property real crateSide: 0.31         // of the width, a sleeve at most
        readonly property var flipSpring: ({ spring: 2.2, damping: 0.44 })
        readonly property int crateDepth: 18           // sleeves drawn behind the first
        readonly property int pull: theme.px(46)       // a sleeve comes up this much under the pointer
        readonly property int rulerH: theme.px(44)
        readonly property int told: 1700               // ms «En la cola» stays
    }

    // --- S1-2 --- Entrances of dialogs, panels, menus, pages and Inicio. Durations and curves
    // come from `motion` (so Modo rendimiento / Reducir movimiento turn them off); these are
    // only the distances and scales. Never scale from 0.
    readonly property QtObject entrance: QtObject {
        readonly property real dialogScale: 0.97      // dialogs, sheets, pickers start here
        readonly property real dialogExitScale: 0.98  // and leave toward this
        readonly property real menuScale: 0.98        // menus, suggestions, small popovers
        readonly property int pageShift: theme.space.sm      // library page rises 8 px
        readonly property int cardShift: theme.space.md      // Inicio cards rise 12 px
        readonly property int popoverShift: theme.space.sm   // volume panel rises 8 px
        readonly property real queueShift: 0.15        // queue slides in from 15% of its width
        readonly property int stagger: 40 * theme.motion.scale   // ms between Inicio cards
        readonly property int staggerMax: 8            // cards past this enter without delay
    }

    // --- S1-3 ---
    // Amplitudes of the micro-motions (durations and curves stay in `motion`). Scales are
    // transforms only; nothing here moves layout.
    readonly property QtObject feel: QtObject {
        readonly property real pressScale: 0.96        // compact buttons settle while held
        readonly property real pressScaleWide: 0.98    // full-width rows/buttons: the same feel, fewer px
        readonly property real hoverLift: 1.03         // play disc under a mouse pointer
        readonly property real knobGrow: 1.25          // slider knob while dragged
        readonly property real likePop: 1.2           // heart when a song is saved
        readonly property real togglePop: 1.1         // regla 7: a switch/toggle glyph pops this much when turned ON (cap: likePop)
        readonly property real unpopScale: 0.88       // regla 7: turned OFF / unsaved: the glyph shrinks and returns, no overshoot
        readonly property real discPop: 1 + (likePop - 1) / 2   // big play disc pops half as much as the heart
        readonly property real haloMaxScale: 1.16     // play disc halo ring grows to this (transform, no relayout)
        readonly property real haloPeak: 0.30         // play disc halo ring opacity at the top of a breath
        readonly property real toolMarkFrom: 0.6      // v0.9.2: active tool capsule pops in from this scale
        readonly property real dotFrom: 0.5           // shuffle dot grows in from half size (never from 0)
        readonly property int lyricJumpLines: 3        // a longer lyric jump (seek) is instant
        readonly property int lyricsShift: theme.space.xl   // lyrics column slides in by this much
        readonly property real waveSpeed: 20 * theme.zoomFactor           // progress wave drift, px per second
        readonly property real waveMaxStep: 0.1        // s: longest gap between clock ticks it bridges
        // "Sonando ahora" bars in the playing row: visualizer bands they follow (low, mid, high),
        // their heights at rest (paused or visualizer off), and the lowest they go.
        readonly property var nowPlayingBands: [4, 14, 28]
        readonly property var nowPlayingRest: [0.55, 0.9, 0.4]
        readonly property real nowPlayingFloor: 0.2
    }

    // --- U1 (S9/N2) --- Ajustes as a page inside the library (components/library/SettingsPage.qml),
    // like Spotifast: a left-aligned reading column of section cards, each row text left /
    // control right. Distances only; durations and curves come from `motion` (Modo rendimiento
    // and Reducir movimiento turn the movement off).
    readonly property QtObject settingsPage: QtObject {
        readonly property int column: theme.px(800)                 // reading column (left aligned)
        readonly property int cardRadius: theme.radius.lg + theme.space.xs   // 18: large, soft cards
        readonly property int cardPadding: theme.space.xl - theme.space.xs   // 20 around the rows
        readonly property int rowMinHeight: theme.size.titleBar + theme.space.xs   // 48
        readonly property real controlShare: 0.6                    // wider controls drop under their text
        readonly property int subIndent: theme.space.xl              // G4: a sub-option under its master switch
        readonly property int searchWidth: theme.px(360)            // «Buscar en los ajustes»
        readonly property int fieldWidth: theme.px(240)             // device name, proxy host…
        readonly property int portWidth: theme.px(96)
        readonly property int sectionGap: theme.space.xxl           // between sections
        readonly property int rowGap: theme.space.lg                // between the rows of a card (a hairline sits in the middle)
        readonly property int badge: theme.size.iconButton - theme.space.xs   // section badge behind the title glyph
        readonly property int logo: theme.px(64)                    // Acerca de
        readonly property color cardFill: theme.surface1
        readonly property color cardBorder: theme.hairline
        readonly property color warnFill: theme.accentSoft          // «Se aplicará al reconectar»
        // Equalizer: response curve over 11 vertical sliders (Pre + 10 bands).
        readonly property int eqCurveHeight: theme.px(96)
        readonly property int eqSliderHeight: theme.px(150)
        readonly property int eqColumnMin: theme.px(44)
        readonly property real eqRangeDb: 12                        // ±12 dB
        readonly property real eqStepDb: 0.5
        readonly property int eqCurvePoints: 96                     // samples of the drawn curve
        readonly property real eqCurveWidthOct: 0.75                // band bell width (octaves) in the drawing
        readonly property real eqFillAlpha: 0.18
        readonly property int presetPill: theme.size.iconButton - theme.space.xs   // 28
        // Motion: sections rise in on entry (entrance.cardShift, entrance.stagger); rows that come
        // back while filtering only fade (motion.instant); preset pills settle on press.
    }

    // --- E5b --- DJ Livi: player bar button, its tooltip and the Inicio card.
    // The "Livi is talking" breath is a halo behind the DJ glyph: scale + opacity only, one half
    // (grow, then shrink) per `pulse`. Bound to motion.scale, so Modo rendimiento / Reducir
    // movimiento leave a still halo instead.
    readonly property QtObject dj: QtObject {
        readonly property int pulse: 900 * theme.motion.scale   // ms per half breath (period 1.8 s)
        readonly property real pulseScale: 1.22         // halo grows to this (transform, no relayout)
        readonly property real haloRest: 0.16           // halo opacity between breaths / when still
        readonly property real haloPeak: 0.34           // halo opacity at the top of a breath
        readonly property real glyphBreath: 1.08        // card glyph swells this much per breath
        readonly property int tipDelay: theme.tip.delay   // hover delay before the tooltip (not motion)
        readonly property int tipWidth: theme.size.sidebar + theme.space.xxl   // tooltip text measure
        readonly property int cardGlyph: theme.size.playDisc + theme.space.md  // glyph on the card art
    }

    // --- T2 --- Sleep-timer indicator in the title bar (quiet, secondary). T8: its tone is the
    // view's secondary ink (TitleBar.inkSecondary), not an opacity: contrast stays measured.
    readonly property QtObject titleTimer: QtObject {
        readonly property int icon: theme.icon.sm - theme.space.xs   // glyph next to the text
        readonly property int gap: theme.space.xs         // glyph to text
    }

    // --- T4 --- Clicks that switch the visualizer (library player bar free space, Now Playing
    // background and cover). No motion of their own: the visualizer's own entrance plays.
    readonly property QtObject nowPlayingClicks: QtObject {
        // A click on the player bar's free space only counts this far from any control, so
        // missing a button by a little never switches the visualizer. Never under 8 px, even
        // at 75 % zoom (T4b): a near miss is about the pointer, not the zoom.
        readonly property int barMargin: Math.max(8, theme.space.sm)
        // Keyboard focus ring around the clickable cover (outside the art).
        readonly property int focusGap: theme.space.xs
    }
    // --- T3 --- Search box in the library's top bar (like Spotify: a pill centered in the title
    // strip, the suggestions drop under it over the page). Distances only; the popup entrance
    // uses `entrance.menuScale` and `motion.instant`.
    readonly property QtObject searchBox: QtObject {
        // 36, inside the 44 px strip; T8: never under the 32 px hit target (zoom 75 %).
        readonly property int height: Math.max(theme.size.iconButton + theme.space.xs, theme.size.minimumHitTarget)
        readonly property int maxWidth: theme.px(480)              // Spotify's field measure
        readonly property int minWidth: theme.px(200)              // below: the «Biblioteca» crumb steps aside
        readonly property int gap: theme.space.lg                  // clearance to the buttons around it
        readonly property int popupMinWidth: theme.px(360)         // a narrow field still drops a readable list
        readonly property int popupMargin: theme.space.md          // the popup stays this far inside the window
        readonly property int hintMinWidth: theme.px(300)          // the shortcut chip shows from this width
        readonly property int hintPadding: theme.space.xs          // inside the shortcut chip
        readonly property int iconInset: theme.space.md            // search glyph from the left edge
        readonly property color fill: theme.surface2
        readonly property color fillHover: theme.surface3
    }

    // H1
    readonly property QtObject h1: QtObject {
        readonly property int shelfStart: 140 * theme.motion.scale
        readonly property int shelfStep: 45 * theme.motion.scale
        readonly property int shelfEnter: 360 * theme.motion.scale
        readonly property int shelfRise: theme.space.md
        readonly property int shelfMaxOrder: 5
        readonly property int reduceFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 160
        readonly property var easeOutQuint: [0.22, 1, 0.36, 1, 1, 1]
        readonly property real shelfHoverScale: 1.02
        readonly property real shelfPressScale: 0.98
    }

    // L2
    // DJ panel (components/dj/DjPanel.qml): request field, state line and voice chips. It grows out
    // of the button that opened it (scale `fromScale` -> 1 + opacity over `enter`, ease-out) and
    // leaves shorter (`exit`, toward `exitScale`). Reducir movimiento keeps only the fade (`fade`);
    // Modo rendimiento or a hidden/background window make it instant. The «Buscando» dots are the
    // only loop: they run while a request is being searched, never at rest, and not at all when
    // `motion.scale` is 0 (Reducir movimiento, Modo rendimiento, background).
    readonly property QtObject djPanel: QtObject {
        readonly property int width: theme.px(340)
        readonly property int padding: theme.space.lg
        readonly property int gap: theme.space.sm                 // panel to the button that opened it
        readonly property int margin: theme.space.md              // the panel stays this far inside the window
        readonly property int glyph: theme.icon.md                // DJ glyph in the header
        readonly property int enter: 260 * theme.motion.scale
        readonly property int exit: 150 * theme.motion.scale
        readonly property int fade: theme.performanceMode || !theme.interactionAllowed ? 0 : 160
        readonly property real fromScale: 0.96
        readonly property real exitScale: 0.98
        readonly property int dot: theme.space.xs + 1             // «Buscando» dot diameter
        readonly property int dotPulse: 360 * theme.motion.scale  // ms per half pulse of one dot
        readonly property int dotStep: 120 * theme.motion.scale   // ms between the dots (a wave)
        readonly property real dotRest: 0.35                      // dot opacity between pulses / when still
        readonly property int chipHeight: Math.max(theme.size.iconButton - theme.space.xs, theme.size.minimumHitTarget)
        readonly property int chipPadding: theme.space.md
        readonly property int askHeight: Math.max(theme.size.iconButton - theme.space.sm, theme.size.minimumHitTarget)
        readonly property int moodHeight: theme.px(68)            // a mood tile (DjMoods)
        readonly property int surpriseHeight: theme.px(48)        // «Sorpréndeme», across the panel
    }

    // M2
    // Transition editor of Mixear (components/mix/MixEditor.qml): a popover that grows out of the
    // «Transiciones» button (scale `fromScale` -> 1 + opacity over `enter`, ease-out; the pair list
    // follows `stagger` later) and leaves shorter (`exit`). Reducir movimiento keeps only the fades
    // (`fade`); Modo rendimiento or a hidden/background window make it instant. The selected
    // connector opens over `expand`; the crossfade graph tweens over `graphTween` (0 with
    // Reducir movimiento and Modo rendimiento: the graph jumps). Nothing loops.
    readonly property QtObject mix: QtObject {
        readonly property int width: theme.px(420)
        readonly property int maxHeight: theme.px(560)
        readonly property int minHeight: theme.px(260)
        readonly property int padding: theme.space.lg
        readonly property int gap: theme.space.sm
        readonly property int margin: theme.space.md
        readonly property int enter: 280 * theme.motion.scale
        readonly property int exit: 160 * theme.motion.scale
        readonly property int stagger: 60 * theme.motion.scale
        readonly property int fade: theme.performanceMode || !theme.interactionAllowed ? 0 : 160
        readonly property int expand: theme.motion.base
        readonly property int graphTween: theme.motion.base
        readonly property real fromScale: 0.96
        readonly property real exitScale: 0.98
        readonly property int rise: theme.space.sm                  // the list settles this far up on open
        readonly property int trackRow: theme.px(40)
        readonly property int connector: Math.max(theme.px(30), theme.size.minimumHitTarget)
        readonly property int stemX: theme.px(15)                   // the dotted stem that joins two songs
        readonly property int graphHeight: theme.px(56)
        readonly property real graphLead: 1000                      // ms of A alone (and B alone) drawn around the overlap
        readonly property real graphSpan: 12000 + 2 * graphLead     // the widest overlap (12 s) fills the graph
        readonly property color fillA: theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12)
        readonly property color fillB: theme.accentSoft
        readonly property color edgeA: theme.textSecondary
        readonly property color edgeB: theme.accent
    }

    // P5a: Ajustes (colour-theme cards + live preview, sliding index, spring switches), Inicio
    // (time-of-day wash, shelf peek), Login (logo unfold, soft living lights), EmptyState (Veli).
    // Washes and lights are decorative under the text: their alpha keeps textTertiary >= 4.5:1
    // in every preset and mode (tst_P5a checks it). Fades survive Reducir movimiento; Modo
    // rendimiento drops them.
    readonly property QtObject p5a: QtObject {
        readonly property int themeCard: theme.px(104)
        readonly property int themeCardHeight: theme.px(84)
        readonly property int swatch: theme.px(16)
        readonly property int previewWidth: theme.px(296)
        readonly property int previewHeight: theme.px(212)
        readonly property real indexSpring: 4.5
        readonly property real indexDamping: 0.45
        readonly property int indexBar: theme.px(3)
        readonly property real knobStretch: 1.3            // pressed switch knob widens, then springs
        readonly property int washHeight: theme.px(440)
        // The greeting's wash takes the two colours of the light (no hue of its own).
        readonly property var wash: ({ dawn: theme.light.a, morning: theme.light.b, afternoon: theme.light.b, night: theme.light.a })
        // The most each may show with textTertiary, textSecondary and accent still >= 4.5:1 over it.
        readonly property var washAlpha: theme.dark ? ({ dawn: 0.10, morning: 0.08, afternoon: 0.08, night: 0.10 })
                                                    : ({ dawn: 0.14, morning: 0.12, afternoon: 0.12, night: 0.14 })
        readonly property int washFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 900
        readonly property int peekLift: theme.px(6)
        readonly property real peekPlayFrom: 0.5
        readonly property int logoUnfold: 760 * theme.motion.scale
        readonly property int logoFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 320
        readonly property int lightLeg: 16000              // ms per drift leg of the login lights (ambient)
        readonly property int lightSize: theme.px(560)
        readonly property real lightAlpha: theme.dark ? 0.12 : 0.10      // peak; textSecondary/Tertiary stay >= 4.6:1 over it
        readonly property int emptyWidth: theme.px(380)
        readonly property int veliHold: 6000                // ms Veli moves before she freezes still
    }

    // V5
    // Song cover flight (components/flight/*), player bar reception/scrubber/particles/morphs
    // (LibraryPlayerBar) and Now Playing stage tabs, spring lyrics, cover parallax and track meta.
    // All movement scales with `motion.scale` (0 in Reducir movimiento, Modo rendimiento and
    // unfocused background when paused); `reducedCoverFade` stays a pure opacity fade under
    // Reducir movimiento and drops to 0 in Modo rendimiento.
    readonly property QtObject v5: QtObject {
        readonly property int flightDuration: 620 * theme.motion.scale
        readonly property int flightRedirectDuration: 540 * theme.motion.scale
        readonly property int flightMinArc: theme.px(44)
        readonly property int flightMaxArc: theme.px(112)
        readonly property real flightLiftScale: 1.09
        readonly property real flightBankDeg: 7.5
        readonly property real flightImpactAt: 0.82
        readonly property real flightSpringDamping: 0.74
        readonly property real flightSpringOmega: 6.5
        readonly property real flightSpringKick: 2.6
        readonly property int reducedCoverFade: theme.performanceMode || !theme.interactionAllowed ? 0 : 200

        readonly property real receiveSquashX: 1.08
        readonly property real receiveSquashY: 0.91
        readonly property real receiveReboundX: 0.98
        readonly property real receiveReboundY: 1.03
        readonly property real receiveWaveScale: 1.52
        readonly property real receiveWavePeak: 0.78
        readonly property int receiveWaveMs: 340 * theme.motion.scale
        readonly property int receiveTitleSlide: theme.px(8)

        readonly property real seekHoverScale: 1.75
        readonly property int seekPreviewGap: theme.space.sm
        readonly property int seekPreviewPadH: theme.space.sm
        readonly property int seekPreviewPadV: theme.space.xxs
        readonly property real seekPreviewFromScale: 0.94

        readonly property int likeParticles: 6
        readonly property int likeBurstMs: 380 * theme.motion.scale
        readonly property int likeParticleMinSize: theme.px(4)
        readonly property int likeParticleMaxSize: theme.px(6)
        readonly property int likeParticleMinDist: theme.px(15)
        readonly property int likeParticleMaxDist: theme.px(24)

        readonly property real morphFromScale: 0.76
        readonly property real morphSpinDeg: 180
        readonly property int activeDotSize: theme.px(4)

        readonly property int tabBarWidth: theme.px(228)
        readonly property int tabBarHeight: Math.max(theme.px(34), theme.size.minimumHitTarget)
        readonly property int tabPad: theme.px(3)
        readonly property real tabSpring: 5.5
        readonly property real tabDamping: 0.42
        readonly property real tabEpsilon: 0.25
        readonly property int tabSwapShift: theme.px(12)

        readonly property real lyricSpring: 4.8
        readonly property real lyricDamping: 0.48
        readonly property real lyricEpsilon: 0.5
        readonly property real lyricActiveScale: 1.03
        readonly property int lyricAccentWidth: Math.max(2, theme.px(3))

        readonly property int parallaxArt: theme.px(6)
        readonly property int parallaxRing: theme.px(3)
        readonly property int parallaxGlare: theme.px(22)
        readonly property int breathHalfMs: 2600
        readonly property real breathMinOpacity: 0.14
        readonly property real breathMaxOpacity: 0.30
        readonly property real breathMaxScale: 1.12

        readonly property int nextUpHeight: Math.max(theme.px(36), theme.size.minimumHitTarget)
        readonly property int queueRowHeight: theme.px(52)
        readonly property int queueThumb: theme.px(38)
        readonly property int transportNudge: theme.px(2)
    }
    // P5b
    readonly property QtObject p5b: QtObject {
        readonly property bool foreground: theme.windowVisible && theme.windowFocused && !theme.performanceMode
        readonly property bool move: foreground && !theme.reduceMotion
        readonly property int fade: foreground ? theme.motion.viewFade : 0
        readonly property real bannerHeight: theme.px(232)
        readonly property real pinnedHeight: theme.px(48)
        readonly property real swipe: theme.px(72)
    }
    // M3c
    readonly property QtObject m3c: QtObject {
        readonly property int panelWidth: theme.px(452)
        readonly property int bpmWidth: theme.px(36)
        readonly property int toneWidth: theme.px(39)
        readonly property color volume: theme.dark ? "#82cfff" : "#125981"
        readonly property color eq: theme.dark ? "#ffd48d" : "#764900"
        readonly property color filter: theme.dark ? "#ffadd6" : "#89285e"
        readonly property color loopInk: theme.dark ? "#ffb198" : "#863c22"
    }

    // G2
    readonly property Connections _glassSync: Connections {
        target: Backend.Settings
        ignoreUnknownSignals: true
        function onGlassEnabledChanged() {
            if (!theme.glass.managedByWindow)
                theme.glass.settingEnabled = Backend.Settings.glassEnabled === true
        }
    }
    readonly property QtObject glass: QtObject {
        property bool managedByWindow: false
        property bool settingEnabled: Backend.Settings.glassEnabled === true
        property bool forceHighContrast: false
        readonly property bool effectiveHighContrast: theme.highContrast || forceHighContrast
        // Off in Modo rendimiento (falls back to standard solid neutral surfaces).
        readonly property bool enabled: settingEnabled && !theme.performanceMode && !Backend.Settings.performanceMode
        // System high contrast keeps Glass geometry/tokens solid without blur shaders.
        readonly property bool canBlur: enabled && !effectiveHighContrast
        readonly property bool blurActive: canBlur
        readonly property bool solidFallback: enabled && !canBlur
        // Live capture runs only with music playing in a focused, visible window; otherwise static.
        readonly property bool liveBlur: canBlur && theme.windowVisible && theme.windowFocused
            && theme.playing && !theme.pauseEffectsInBackground

        readonly property var _opt: theme.dark ? Palettes.glass.dark : Palettes.glass.light
        readonly property color baseTint: theme._paint.glassTint
        readonly property color solidFill: theme._paint.glassSolid
        readonly property real captureScale: 0.35

        readonly property real backdropSaturation: _opt.saturation
        readonly property real backdropContrast: _opt.contrast
        readonly property real backdropBrightness: _opt.brightness
        readonly property real pageWashOpacity: _opt.pageWash
        readonly property real chromeWashOpacity: _opt.chromeWash
        readonly property color itemHoverFill: theme.dark
            ? Qt.rgba(1, 1, 1, _opt.hoverAlpha)
            : Qt.rgba(0, 0, 0, _opt.hoverAlpha)

        readonly property int radiusSm: theme.px(14)
        readonly property int radiusMd: theme.px(18)
        readonly property int radiusLg: theme.frame.radius
        readonly property int chromeInset: theme.frame.margin
        readonly property int scrollHeaderThreshold: theme.px(64)
        readonly property real borderWidth: theme.stroke.hairline

        readonly property QtObject thin: QtObject {
            readonly property color tint: Qt.rgba(theme.glass.baseTint.r, theme.glass.baseTint.g,
                                                  theme.glass.baseTint.b, theme.glass._opt.alphas.thin)
            readonly property color solidTint: theme.glass.solidFill
            readonly property color activeTint: theme.glass.canBlur ? tint : solidTint
            readonly property int blurRadius: theme.px(20)
            readonly property color border: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.11)
            readonly property color highlight: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.90)
            readonly property var shadow: ({
                offsetY: theme.px(4),
                blur: theme.px(16),
                spread: -theme.px(2),
                color: Qt.rgba(0, 0, 0, theme.dark ? 0.34 : 0.10)
            })
        }

        readonly property QtObject regular: QtObject {
            readonly property color tint: Qt.rgba(theme.glass.baseTint.r, theme.glass.baseTint.g,
                                                  theme.glass.baseTint.b, theme.glass._opt.alphas.regular)
            readonly property color solidTint: theme.glass.solidFill
            readonly property color activeTint: theme.glass.canBlur ? tint : solidTint
            readonly property int blurRadius: theme.px(32)
            readonly property color border: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
            readonly property color highlight: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.94)
            readonly property var shadow: ({
                offsetY: theme.px(8),
                blur: theme.px(24),
                spread: -theme.px(4),
                color: Qt.rgba(0, 0, 0, theme.dark ? 0.42 : 0.14)
            })
        }

        readonly property QtObject thick: QtObject {
            readonly property color tint: Qt.rgba(theme.glass.baseTint.r, theme.glass.baseTint.g,
                                                  theme.glass.baseTint.b, theme.glass._opt.alphas.thick)
            readonly property color solidTint: theme.glass.solidFill
            readonly property color activeTint: theme.glass.canBlur ? tint : solidTint
            readonly property int blurRadius: theme.px(44)
            readonly property color border: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.14)
            readonly property color highlight: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.44) : Qt.rgba(1, 1, 1, 0.98)
            readonly property var shadow: ({
                offsetY: theme.px(12),
                blur: theme.px(34),
                spread: -theme.px(6),
                color: Qt.rgba(0, 0, 0, theme.dark ? 0.50 : 0.18)
            })
        }

        function material(name) {
            return name === "thin" ? thin : name === "thick" ? thick : regular
        }
    }

    // P5c
    readonly property QtObject p5c: QtObject {
        readonly property int playCountWidth: theme.px(108)
        readonly property int countMs: 560 * theme.motion.scale
        readonly property int countStepMs: 36 * theme.motion.scale
        readonly property int cardLift: theme.px(4)
        readonly property int cascadeSpanMs: 180 * theme.motion.scale
        readonly property real heroArtShrink: 0.14
        readonly property int heroScrollDrift: theme.px(14)
        readonly property int djHaloInset: theme.px(2)
        readonly property real djHaloScale: 1.09
    }

    // T1
    readonly property QtObject pageTransition: QtObject {
        readonly property int exitMs: 72
        readonly property int enterMs: 192
        readonly property int travel: theme.px(28)
        readonly property real exitScale: 0.987
        readonly property real overshoot: 0.65
        readonly property int cascadeStep: 12
        readonly property int cascadeLimit: 6
        readonly property int cascadeRise: theme.px(6)
    }

    // V6
    // Rust only publishes changed bands. One shared frame clock lets the last hit decay
    // even when silence produces no more notifications. It sleeps once the envelope settles.
    readonly property QtObject v6: QtObject {
        id: v6
        // Same rule as the backend: with «Pausar en segundo plano» off it goes on while another
        // window has the focus (effectsAllowed already carries that switch).
        readonly property bool live: theme.effectsAllowed
            && !theme.reduceMotion && !theme.performanceMode && Backend.Player.isPlaying
            && Backend.Visualizer.running
        property real bass: 0          // 0..1 pulse of the music (fast attack, slow release)
        property real kick: 0          // 0..1 how far a register jumps above its own running average: the beat
        property real energy: 0        // 0..1 where `bass` is heading
        property real flow: 0          // turns; grows with the music, drifts the aura's pattern
        property real flowSpeed: 0     // turns per second
        // Age (0..1, 1 = gone) of the last three beats (the album's matter: each one bursts and is reabsorbed).
        property vector4d waves: Qt.vector4d(1, 1, 1, 1)
        // Where on the album's outline each of those beats strikes, in turns from the top. The
        // golden ratio spreads them: each one lands far from the last and the whole rim gets its share.
        property vector4d spots: Qt.vector4d(0, 0, 0, 0)
        property real _spot: 0.09
        property real swell: 0         // 0..1 slow tide of the energy (seconds, not beats)
        // Bass, voice and treble, each with its own soft envelope, and how loud it all is (0..1).
        property vector4d tones: Qt.vector4d(0, 0, 0, 0)

        // The pulse listens to three registers (30-160 Hz, to 1.5 kHz, above), each measured
        // against its own recent crest. It used to be the lowest four bands against a fixed 0..1:
        // deaf in passages without sub-bass, and stuck at 1 (no movement) in loud ones or with
        // the sensitivity up.
        readonly property var weights: [1, 0.85, 0.62]
        readonly property var raw: {
            const b = live ? Backend.Visualizer.bands : null
            if (!b || b.length < 4)
                return [0, 0, 0, 0]
            const cut = b.length < 48 ? [0, b.length, b.length, b.length] : [0, 12, 30, 48]
            const out = [0, 0, 0, 0]
            for (let g = 0; g < 3; ++g) {
                let sum = 0
                for (let i = cut[g]; i < cut[g + 1]; ++i) {
                    sum += b[i]
                    out[3] = Math.max(out[3], b[i])
                }
                out[g] = cut[g + 1] > cut[g] ? sum / (cut[g + 1] - cut[g]) : 0
            }
            return out
        }
        // 0 when muted; a low volume calms the pulse without killing it.
        readonly property real heard: {
            const v = Math.max(0, Math.min(100, Backend.Player.volume)) / 100
            return v <= 0 ? 0 : 0.45 + 0.55 * Math.pow(v, theme.vizStyle.volumeCurve)
        }
        property var _crest: [0, 0, 0]
        property var _mean: [0, 0, 0]
        property real _top: 0          // recent peak over every band
        property real _sinceBeat: 1
        property bool _settled: false
        onRawChanged: _settled = false
        onHeardChanged: _settled = false
        // Tames only spectra above 1: the band at the bottom keeps the user's sensitivity up to
        // there. `_top` survives a pause, so the band left on screen does not grow.
        readonly property real bandGain: 1 / Math.max(1, _top)

        onLiveChanged: if (!live) {
            bass = 0; kick = 0; energy = 0
            _crest = [0, 0, 0]; _mean = [0, 0, 0]; _sinceBeat = 1
            waves = Qt.vector4d(1, 1, 1, 1)
            swell = 0; tones = Qt.vector4d(0, 0, 0, 0)
        }
        function approach(value, target, dt, tau, near) {
            const delta = (value - target) * Math.exp(-dt / tau)
            return Math.abs(delta) < (near || 0.001) ? target : target + delta
        }
        signal stepped()               // after each step, with every value of the frame in place
        readonly property FrameAnimation clock: FrameAnimation {
            running: v6.live && !v6._settled
            onTriggered: v6.step(Math.min(0.1, frameTime))
        }
        function step(dt) {
            let target = 0, onset = 0, moving = false
            const tone = [tones.x, tones.y, tones.z]
            for (let g = 0; g < 3; ++g) {
                const r = raw[g]
                _crest[g] = approach(_crest[g], r, dt, r > _crest[g] ? crestAttack : crestRelease)
                // Below crestFloor the register is only noise: it does not count as a crest.
                const n = Math.min(1, r / Math.max(crestFloor, _crest[g]))
                target = Math.max(target, weights[g] * Math.pow(n, contrast))
                const before = _mean[g]
                _mean[g] = approach(before, n, dt, averageTau)
                moving = moving || _mean[g] !== n
                onset = Math.max(onset, weights[g] * Math.min(1, Math.max(0, n - before) * kickGain))
                const heardTone = n * heard
                tone[g] = approach(tone[g], heardTone, dt, heardTone > tone[g] ? toneAttack : toneRelease, 0.004)
                moving = moving || tone[g] !== heardTone
            }
            _top = approach(_top, raw[3], dt, raw[3] > _top ? crestAttack : crestRelease)
            energy = target * heard
            bass = approach(bass, energy, dt, energy > bass ? attackTau : releaseTau)
            const loud = Math.min(1, raw[3] / loudAt) * heard
            tones = Qt.vector4d(tone[0], tone[1], tone[2], approach(tones.w, loud, dt, loud > tones.w ? swellAttack : swellRelease, 0.02))
            const tide = energy * tones.w
            swell = approach(swell, tide, dt, tide > swell ? swellAttack : swellRelease, 0.02)
            moving = moving || swell !== tide || tones.w !== loud
            onset *= heard
            kick = Math.max(onset, approach(kick, 0, dt, kickTau))
            flowSpeed = flowRest + flowPush * bass
            flow = (flow + dt * flowSpeed) % 1000
            _sinceBeat += dt
            let w = [waves.x, waves.y, waves.z].map(a => Math.min(1, a + dt / waveLife))
            if (onset > beatAt && _sinceBeat > beatGap) {
                _sinceBeat = 0
                const slot = w.indexOf(Math.max(w[0], w[1], w[2]))
                const at = [spots.x, spots.y, spots.z]
                _spot = (_spot + 0.381966) % 1
                at[slot] = _spot
                w[slot] = 0
                spots = Qt.vector4d(at[0], at[1], at[2], 0)
            }
            waves = Qt.vector4d(w[0], w[1], w[2], 1)
            _settled = !moving && kick === 0 && bass === energy && w[0] + w[1] + w[2] >= 3
            stepped()
        }
        // Envelope (seconds).
        readonly property real attackTau: 0.035
        readonly property real releaseTau: 0.22
        readonly property real averageTau: 0.6
        readonly property real kickTau: 0.14
        readonly property real toneAttack: 0.08
        readonly property real toneRelease: 0.40
        readonly property real swellAttack: 0.45
        readonly property real swellRelease: 1.0
        readonly property real loudAt: 0.62        // peak band level that counts as a full, loud song
        readonly property real kickGain: 3.2
        readonly property real crestAttack: 0.05
        readonly property real crestRelease: 5
        readonly property real crestFloor: 0.18
        readonly property real contrast: 1.7       // opens the distance between the bed and the hit
        readonly property real beatAt: 0.42        // onset that counts as a beat ...
        readonly property real beatGap: 0.17       // ... at most this often
        readonly property real waveLife: 0.95
        readonly property real flowRest: 0.012     // turns per second
        readonly property real flowPush: 0.075

        // Cover halo (motion/BeatGlow): a soft shadow in the cover's own colour that breathes
        // with the bass. Opacity + scale only (one SDF quad, fixed blur).
        readonly property color glowColor: theme.light.a   // the same light as the rest of the app
        readonly property real glowRest: theme.dark ? 0.22 : 0.16      // alpha while still (music paused, motion off)
        readonly property real glowPeak: theme.dark ? 0.62 : 0.42      // alpha at full bass
        readonly property real glowBreath: 0.05                         // extra scale at full bass
        readonly property int glowBlurNp: theme.px(72)                  // Now Playing cover
        readonly property int glowBlurTile: theme.px(14)                // player bar tile
        readonly property int glowBlurPanel: theme.px(24)               // side panel cover
        readonly property real coverBreath: 0.012                       // the art itself swells this much
        readonly property real playKick: 0.045                          // play disc grows this much on a beat
        readonly property real playRingPeak: 0.42                       // beat ring alpha

        // «Efectos» (components/fx/FxCard). Contract fx*: speed 0.7–1.25 (1 normal), reverb 0–1.
        readonly property real fxSpeedMin: 0.7
        readonly property real fxSpeedMax: 1.25
        readonly property real fxSpeedStep: 0.01
        readonly property real fxReverbStep: 0.01
        readonly property real fxMatch: 0.005                           // preset counts as chosen within this
        readonly property var fxPresets: [
            { key: "normal", speed: 1.0, reverb: 0.0 },
            { key: "slowed", speed: 0.85, reverb: 0.0 },
            { key: "slowedReverb", speed: 0.8, reverb: 0.45 },
            { key: "nightcore", speed: 1.15, reverb: 0.0 }
        ]
        readonly property int fxPopupWidth: theme.px(340)
        readonly property int fxPad: theme.space.lg
        // Now Playing with Glass: the cover veil washed over the frosted plate (keeps the
        // cover's hue; it only moves the plate toward the veil Rust measured the ink against).
        readonly property real npGlassVeil: 0.55
    }

    // The album made of matter (nowplaying/CoverAura, CoverSleeve; shaders/matter.glsl): the cover
    // is thousands of shards that leave its rim with the music and always come home.
    readonly property QtObject aura: QtObject {
        readonly property real shard: 2.4               // side of a shard, px ...
        readonly property int gridMin: 48               // ... as cells per side of the art
        readonly property int gridMax: 112              // two meshes of 112 x 112 fragments 
        readonly property int meshMax: 16383            // fragments in one GridMesh: 65535 vertices, four each
        readonly property int dust: 4000                // specks of mica around them
        readonly property real reach: 0.42              // how far matter travels, share of the art's side ...
        readonly property int reachMax: theme.px(150)   // ... and at most this
        readonly property real fadeEnd: 1.18            // x reach: nothing is left past it (matter.vert, fading)
        readonly property int below: theme.px(27)       // room it takes under the sleeve, at most (less if the title is nearer)
        // The band at the bottom, in the same matter: a dune (wave) or stacks of slabs (bars).
        readonly property real duneStep: 3.2            // px between fragments along the dune
        readonly property int duneRows: 46              // from the far ridge to the near slope
        readonly property real stackStep: 9             // px between stacks
        readonly property real slabStep: 3.6            // px between slabs of a stack
        readonly property int stackRows: 2              // stacks behind stacks
        readonly property int wakeMs: 700               // shards let go when the music starts ...
        readonly property int settleMs: 950             // ... and come home when it stops
    }

    // G3
    // Glass that reads as glass: the library chrome (sidebar, player bar) gets its own lighter
    // material (its backdrop is the window scene, never page text, so check_contrast.py bounds it
    // and lets more of the cover through), and controls get a translucent variant (tint + light
    // catch on hover / press, no per-control blur). Hover play discs (C) apply with or without Glass.
    readonly property QtObject g3: QtObject {
        id: g3
        readonly property var _opt: theme.glass._opt
        readonly property bool glass: theme.glass.enabled && !theme.glass.effectiveHighContrast
        readonly property QtObject chrome: QtObject {
            readonly property color tint: Qt.rgba(theme.glass.baseTint.r, theme.glass.baseTint.g,
                                                  theme.glass.baseTint.b, g3._opt.chrome)
            readonly property color solidTint: theme.glass.solidFill
            readonly property color activeTint: theme.glass.canBlur ? tint : solidTint
            readonly property int blurRadius: theme.px(36)
            readonly property color border: theme.glass.regular.border
            readonly property color highlight: theme.glass.effectiveHighContrast ? theme.controlBorder
                : theme.dark ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.96)
            readonly property var shadow: theme.glass.regular.shadow
            // Its backdrop is bounded (see check_contrast.py), so the blur keeps the cover's
            // colour instead of being crushed toward black like the generic materials.
            readonly property real saturation: g3._opt.chromeSaturation
            readonly property real contrast: g3._opt.chromeContrast
            readonly property real brightness: g3._opt.chromeBrightness
        }
        // Rounded chrome hides the rectangular cover bloom only if the bloom's corners sit inside
        // the radius: inset >= r * (1 - 1/sqrt(2)), plus 2 px of antialiasing.
        readonly property int bloomPad: Math.ceil(theme.glass.radiusLg * 0.3) + 2
        // Translucent control fills (white in both modes: frost; contrast in check_contrast.py).
        readonly property color controlFill: Qt.rgba(1, 1, 1, _opt.control)
        readonly property color controlHover: Qt.rgba(1, 1, 1, _opt.controlHover)
        readonly property color sheen: Qt.rgba(1, 1, 1, _opt.sheen)        // light catch at the top
        readonly property color edge: theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.07)
        readonly property real primaryAlpha: _opt.primary
        readonly property color primaryFill: Qt.rgba(theme.accentFill.r, theme.accentFill.g, theme.accentFill.b, primaryAlpha)

        // C: hover play disc (sidebar rows, cards, Inicio shortcuts).
        readonly property int playRow: theme.px(32)
        readonly property int playRowIcon: theme.icon.md
        readonly property int playTile: theme.px(36)
        readonly property int playShift: theme.px(6)
        readonly property real playFrom: 0.82
    }

    // V7
    readonly property QtObject v7: QtObject {
        readonly property bool live: theme.v6.live
        // Keep the last spectrum still while motion is suspended.
        property var restingBands: []
        readonly property var bands: live ? Backend.Visualizer.bands : restingBands
        Component.onCompleted: restingBands = Backend.Visualizer.bands
        onLiveChanged: if (!live) restingBands = Backend.Visualizer.bands
        readonly property real spectrumCrest: 0.70
        readonly property real spectrumBase: 0.20
    }

    // The player bar's reactives (library/barviz/BarReactive.qml).
    readonly property QtObject barViz: QtObject {
        readonly property int swap: 300 * theme.motion.scale     // ms from one mode to the next
        readonly property real wake: 0.45                        // s to light up with the music ...
        readonly property real settle: 1.1                       // ... and to come to rest without it
        readonly property real fade: 0.32                        // s: how fast the last hit dies then
        readonly property real hush: 1.6                         // s of silence that count as a pause
        readonly property real follow: 0.075                     // s the light takes to catch the thumb after a jump
        readonly property real tugMax: 3                         // widths/s
        readonly property int reach: theme.px(74)                // how high over the rail there is light
        readonly property int railInset: theme.px(60)            // where the rail is, unless the host says
        readonly property int railFoot: theme.px(18)
        readonly property real unplayed: 0.36                    // light of what is left of the song
        // Luminance the light may reach under texts, and under the buttons' white glyphs. By day
        // it is the least it must leave.
        readonly property real inkBound: theme.dark ? 0.045 : 0.66
        readonly property real buttonBound: theme.dark ? 0.15 : 0.40
        readonly property real vividA: theme.dark ? 3.4 : 2.2    // how far each colour goes to its pure hue
        readonly property real vividB: theme.dark ? 2.1 : 1.7
        readonly property real vividPop: theme.dark ? 1.4 : 1.0
        readonly property int tileHeight: theme.px(64)           // a sample in Ajustes
        readonly property int tileMin: theme.px(150)
        readonly property int tileMax: theme.px(260)
        readonly property real tileDetail: 0.62
    }

    // G5a
    // Liquid Glass lens (glass/GlassLens.qml): glass that bends what lies beneath it (or a
    // cover), most at the rounded rim, with a rim light and a slight colour split; it swells
    // under the pointer and grows when pressed. Optics and springs after liquid-glass (MIT).
    // Qt's SpringAnimation steps every 16 ms (v += spring * diff - damping * v), so a spring of
    // angular speed w (rad/s) and damping ratio z is spring = w * w / 62.5, damping = 2 * z * w / 62.5.
    readonly property QtObject g5: QtObject {
        // Glass shows (resting lenses): Glass on, not high contrast / Modo rendimiento.
        readonly property bool glass: theme.g3.glass
        // Lenses move (springs, swell, press): also motion allowed and the window in front.
        readonly property bool lens: glass && theme.motion.scale > 0
            && theme.windowVisible && theme.windowFocused
        // Rim pull at full strength, x the glass's short side: the playground's 44 of 120 units.
        // Clear glass bends the window backdrop (no labels in it), so the full pull is safe.
        readonly property real refraction: 0.36
        readonly property real coverRefraction: 0.065   // a card's rim pulls 6.5 % towards the centre (docs: Card)
        readonly property real band: 0.22           // bevel where the glass bends, x the short side
        readonly property real magnify: 0.10        // centre magnification at full strength
        readonly property real dispersion: 0.12     // colour split, share of the pull
        readonly property real grow: 0.08           // hover swell per side, x the height ...
        readonly property int maxGrow: theme.px(6)  // ... and never more than this
        readonly property real hoverScale: 1.04     // the host while pointed at ...
        readonly property real pressScale: 0.94     // ... and pressed: it sinks and springs back
        readonly property real rimLight: theme.dark ? 0.55 : 0.85
        readonly property real pressLight: theme.dark ? 0.16 : 0.30
        readonly property real pressLightSize: 0.9  // press light radius, x the glass's long side
        readonly property var hoverX: ({ spring: 4.62, damping: 0.228 })   // w 17, z 0.42
        readonly property var hoverY: ({ spring: 2.30, damping: 0.131 })   // w 12, z 0.34 (wobbles out of phase)
        readonly property var press: ({ spring: 4.10, damping: 0.307 })    // w 16, z 0.6
        readonly property var slide: ({ spring: 3.14, damping: 0.336 })
        readonly property real slideRefraction: 0.20
        readonly property real slideMagnify: 0.10
        readonly property var toggle: ({ spring: press.spring, damping: 0.154 })
        readonly property real toggleRefraction: 0.22
        readonly property real sliderRefraction: 0.20
        readonly property real checkScale: 1.18
        readonly property real menuEnterScale: 0.94
        readonly property real menuExitScale: 0.97
        readonly property int menuExitMs: 120
        readonly property real epsilon: 0.002
        // G5a-2: glass that shows at a glance.
        readonly property real restStrength: 0.6    // a resting glass control shows its bent, lit rim
        // Luminance bound of the light under page text (Theme.light.page; kept under its old name).
        readonly property real ambientLum: theme.light.page
        readonly property real ambientSat: theme.dark ? 0.85 : 0.70
        function relLum(c) {
            const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
        }
        // The colour of hue h (0-1), saturation at most ambientSat, whose luminance meets
        // ambientLum (bisection on lightness).
        function ambient(h, sat) { return toneAt(h, sat, ambientLum) }
        // G5a-4: the same with any bound `lum` (ceiling in dark mode, floor in light).
        function toneAt(h, sat, lum) {
            const sa = Math.min(ambientSat, sat === undefined ? ambientSat : sat)
            const hue = ((h % 1) + 1) % 1
            let lo = 0, hi = 1
            for (let i = 0; i < 14; ++i) {
                const mid = (lo + hi) / 2
                const ok = relLum(Qt.hsla(hue, sa, mid, 1)) <= lum
                if (ok) lo = mid
                else hi = mid
            }
            return Qt.hsla(hue, sa, theme.dark ? lo : hi, 1)
        }
        // Library chrome (sidebar, player bar) over a quiet backdrop (no cover bloom, only bg +
        // ambient, both bounded): far less tint, so the ambient shows through the frost. With a
        // cover bloom behind it keeps G3's tint (check_contrast.py, glass.chrome).
        readonly property real quietChrome: theme.dark ? 0.63 + 0.06 * theme.light.gold : 0.55
        readonly property real chromeSaturation: 1.5   // docs (Card): the face saturates 1.5x
        // G5a-3: Liquid Glass slider (docs: Slider). A white pill at rest (restFrost 1) that clears
        // into a lens bending the track while held (refraction 37 of 120 units, dispersion 0.12,
        // rimIntensity 0.55, no magnification), grows, and stretches along a fast drag (motionStretch).
        readonly property int thumbWidth: theme.px(24)
        readonly property int thumbHeight: theme.px(14)
        readonly property real thumbRefraction: 0.31
        readonly property real thumbRim: 0.55
        readonly property real thumbHeldScale: 1.55
        readonly property real thumbStretch: 0.25      // extra width per px/ms of drag ...
        readonly property real thumbStretchMax: 0.35   // ... capped
        readonly property color thumbFill: "#FFFFFF"
        readonly property color thumbEdge: theme.dark ? Qt.rgba(1, 1, 1, 0.35) : theme.controlBorder
        // ButtonGroup: one glass behind a row of icon buttons (GlassGroup), padded around them.
        readonly property int groupPad: theme.px(4)
        // G5a-3: new progress / volume style, with or without Glass: a straight 4 px capsule,
        // a white pill thumb (GlassThumb; with Glass it clears into a lens while held) and, while
        // music plays, a band of light running along the played part (motion/TrackSheen, one
        // render-thread XAnimator). Replaces the drifting wave (stepped on the visualizer's clock
        // from JS, so it stuttered).
        readonly property bool sheen: theme.motion.scale > 0 && theme.windowVisible && theme.windowFocused
        readonly property int sheenPeriod: 2600
        readonly property real sheenShare: 0.22     // band width, share of the track
        readonly property int sheenMin: theme.px(48)
        readonly property real sheenAlpha: 0.55
        readonly property real playedDim: 0.72      // played part under the sheen (ink tracks): the band reads brighter
        readonly property real track: 4 * theme.zoomFactor
        // The light behind the window (glass/LavaLamp, shaders/lava.frag): the song's two colours
        // drifting and melting, bright at their hearts, falling to the ground.
        readonly property int lavaScale: 8                 // drawn at 1/8 of the window, scaled up
        readonly property real lavaAmount: 1.0
        readonly property int lavaPeriod: 180000           // one full loop; blobs turn 1-3 times in it
        readonly property int lavaBlend: 1600              // colour crossfade on a song change, ms
        readonly property real lavaReact: 0.6               // the bass's pull in the Library
        readonly property real lavaReactNp: 1.0             // Reproduciendo: the lava is the star
        // Reproduciendo: the lava's bound there, from the cover's secondary ink (its faintest text):
        // the brightest (dark mode) / darkest (light) grey ground on which that ink, composited
        // at its alpha, still reads >= 4.6:1. Bisection, as in toneAt.
        readonly property real npLavaLum: {
            const ink = theme.coverInkSecondary
            const over = g => Qt.rgba(ink.r * ink.a + g * (1 - ink.a), ink.g * ink.a + g * (1 - ink.a),
                                      ink.b * ink.a + g * (1 - ink.a), 1)
            const ratio = g => {
                const a = relLum(over(g)) + 0.05, b = relLum(Qt.rgba(g, g, g, 1)) + 0.05
                return Math.max(a, b) / Math.min(a, b)
            }
            let lo = 0, hi = 1                     // grey level g of the ground
            for (let i = 0; i < 16; ++i) {
                const mid = (lo + hi) / 2
                const ok = ratio(mid) >= 4.6
                if (theme.dark === ok) lo = mid    // dark: raise while ok; light: lower while ok
                else hi = mid
            }
            return relLum(Qt.rgba(theme.dark ? lo : hi, theme.dark ? lo : hi, theme.dark ? lo : hi, 1))
        }
    }

    // VZ2
    readonly property QtObject vz2: QtObject {
        readonly property int bandHeight: 72
        // Taller windows give the band more room: 72 px up to ~680 px of height, 120 at most.
        function bandHeightFor(height) { return Math.round(Math.max(bandHeight, Math.min(120, height * 0.106))) }
        readonly property int bottomMargin: 24
        readonly property int haloRoom: 10
        readonly property int reflection: 16
    }

    // bubbles
    // «Cristal» (scenes/GlassScene, bubbles.js): masses of liquid glass with weight. Units: half the
    // cover's side and seconds.
    readonly property QtObject bubbles: QtObject {
        readonly property real restAfter: 0.5       // s without a reason to move before it thickens ...
        readonly property real restIn: 1.4          // ... until it stops
        readonly property real handTau: 0.10        // s: the pointer's lamp turns on and off
        readonly property var feel: ({
            drag: 1.45,            // 1/s: how thick what they swim in is
            home: 0.62,            // the pull back round the cover ...
            homecoming: 5.5,       // ... which returns this slowly (s) after a hand
            hold: 17,              // rad/s of the spring between the hand and what it holds
            fling: 1.15,
            stir: 5.5,             // how much of its speed the pointer gives to what it crosses ...
            part: 2.6,             // ... and how much it opens a way
            fingers: 0.26,         // the pointer's own radius
            call: 3.4,             // pull of a press on an empty spot
            cutSpeed: 4.5,         // faster than this it cuts a neck
            jelly: 12.5,           // rad/s ...
            ringing: 0.20,         // ... and damping ratio of their shape
            trail: 0.085,          // s: how long speed makes them
            bassSwell: 0.13,
            voiceStretch: 0.55,
            beat: 0.75,            // push of a beat
            tension: 20,           // of a neck
            together: 7,           // s two stay joined before they let go by themselves
            neck: 0.30,            // how far a neck stretches (plus a share of the smaller mass)
            recoil: 1.5,           // when it snaps
            recall: 5              // pull on a droplet towards the nearest mass
        })
        // The big cover as a block of acrylic (nowplaying/CoverArt), x its side.
        readonly property real coverDepth: 0.020    // how much of its lower side shows at rest ...
        readonly property real coverSwing: 0.034    // ... and how much more of a side at full tilt
        readonly property real coverBevel: 0.030    // polished rim
        readonly property real coverPress: 0.985    // lift while pressed
        readonly property size coverMirror: Qt.size(64, 40)   // px of the scene it mirrors
        readonly property var coverContact: ({ blur: theme.px(13), alpha: theme.dark ? 0.55 : 0.30 })
    }

    // Escenas de luz: «Proyector» y «Materia» (scenes/BeamScene, MatterScene, LightPointer).
    readonly property QtObject lights: QtObject {
        // The pointer: two followers with mass (rad/s, damping ratio) and the air it drags along.
        readonly property real lightTurn: 15
        readonly property real lightRatio: 0.42
        readonly property real heavyTurn: 8.5
        readonly property real heavyRatio: 0.34
        readonly property real pushTurn: 9
        readonly property real pushRatio: 0.40
        readonly property real shove: 0.10             // px it drags the air per px/s ...
        readonly property real shoveMost: 170          // ... and never more than this
        readonly property real fastAt: 1500            // px/s that count as a full stir
        readonly property real heatRise: 0.06          // seconds
        readonly property real heatTau: 0.42
        readonly property real nearTau: 0.22
        readonly property real still: 0.004
        // «Proyector»: the lens on the rim of the cover (its seat) and its beam (its aim). Radians from
        // the top, clockwise; distances in sides of the cover.
        readonly property real seatMid: 0.86           // the cover alone in the middle of the room ...
        readonly property real seatSide: 1.10          // ... or with the lyrics at its side
        readonly property real aimMid: 1.12
        readonly property real aimSide: 1.76
        readonly property real seatMost: 2.20          // below are the title and the controls
        readonly property real rimMost: 0.62
        readonly property real lensOut: 0.055          // how far it looks out
        readonly property real seatTurn: 6.5           // rad/s; the glass is light, its beam is not
        readonly property real seatRatio: 0.62
        readonly property real aimTurn: 5.4
        readonly property real aimRatio: 0.40
        readonly property real swaySeat: 0.10
        readonly property real swayAim: 0.16
        readonly property real leanAim: 0.30
        readonly property real patience: 3.2           // s without moving before it goes back to its own
        readonly property real takeTau: 0.10
        readonly property real leaveTau: 1.1
        readonly property real throwRest: 1.55
        readonly property real throwLeast: 0.55
        readonly property real throwMost: 2.6
        readonly property real throwTau: 0.22
        readonly property real fanMost: 0.70
        readonly property real fanLeast: 0.30
        readonly property real fanNarrow: 0.14         // it closes as it aims farther
        readonly property real fanIris: 0.40
        readonly property real irisRest: 0.42
        readonly property real irisKick: 0.55
        readonly property real irisBass: 0.18
        readonly property real irisHeat: 0.35
        readonly property real irisTurn: 24
        readonly property real irisRatio: 0.45
        readonly property real stirFlow: 0.10          // turns/s the haze drifts while stirred
        // «Materia»: the crystals grow, turn to the pointer and ring when it brushes them.
        readonly property int retreatMs: 260
        readonly property int growMs: 1500
        readonly property real touchEvery: 0.10        // sides of the cover it travels between two touches
        readonly property real touchLeast: 0.45
        readonly property real ringLife: 1.5           // seconds
        readonly property real stirRoam: 0.16          // journeys/s they turn while stirred
    }
}
