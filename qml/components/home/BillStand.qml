import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../glass"
import "../library"
import "../flight"
import "../motion"
import ".."

// One of the top songs on its stand: its number in thick glass (shaders/numeral.frag), the sleeve
// leaning on it, the record that slides out when it is pointed at or sounds, and below, what it is and
// what can be done with it. A click on the sleeve plays it (or pauses it if it sounds).
FocusScope {
    id: stand
    required property int index
    required property var song                 // the model's row
    property real digit: 200                   // height of the number
    property real sleeve: 150
    property real floorY: 300                  // the floor's line, where the first one stands
    property real back: 0                      // px it stands behind it
    property bool effectsAllowed: true
    property bool near: true
    property bool seen: true
    property real come: 1                      // its part of the entrance
    signal menuRequested(Item piece, real x, real y)
    signal focused(Item piece)
    signal stepped(int by)

    readonly property bool first: index === 0
    readonly property string uri: song.uri || ""
    readonly property string title: song.title || ""
    readonly property string artist: song.artist || ""
    readonly property string imageUrl: song.imageUrl || ""
    readonly property string artistId: song.artistId || ""
    readonly property string albumId: song.albumId || ""
    readonly property string artistsJson: song.artistsJson || ""
    readonly property int durationMs: song.durationMs || 0
    property bool liked: song.liked === true
    signal addToPlaylistRequested(string uri)
    readonly property bool playingHere: uri !== "" && uri === Backend.Player.trackUri
    readonly property bool sounding: playingHere && Backend.Player.isPlaying
    property bool pending: false
    readonly property bool lively: playingHere || pending
    function play() {
        if (playingHere) { Backend.Player.playPause(); return }
        pending = true
        guard.restart()
        if (imageUrl !== "") SongFlight.launch(cover, imageUrl, uri, false)
        Backend.Library.playTopTrack(index)
    }
    Timer { id: guard; interval: 6000; onTriggered: stand.pending = false }
    Connections {
        target: Backend.Player
        function onTrackUriChanged() { stand.pending = false }
        function onError() { stand.pending = false }
    }
    Connections {
        target: Backend.Actions
        function onSavedChanged(uri, saved) {
            if (uri !== stand.uri) return
            if (saved && !stand.liked) heart.pop()
            stand.liked = saved
        }
    }
    function take(reason) { piece.forceActiveFocus(reason) }

    // Pointed at: the sleeve turns to the pointer, the number lights up, the record looks out.
    property real rise: piece.hovered || piece.visualFocus ? 1 : 0
    Behavior on rise { enabled: stand.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
    property real out: first || lively ? 1 : piece.hovered || piece.visualFocus ? 0.72 : 0
    Behavior on out { enabled: stand.effectsAllowed; NumberAnimation { duration: Math.max(1, Theme.bill.discMs); easing.type: Easing.OutCubic } }
    readonly property bool busy: come < 1 || (rise > 0.01 && rise < 0.99)

    // ---- the number
    TextMetrics { id: ink; font: glyph.font; text: glyph.text }
    readonly property rect tight: ink.tightBoundingRect
    readonly property real pad: Math.max(4, Math.round(digit * 0.035))
    readonly property real digitWidth: tight.width + 2 * pad
    Item {
        id: mold
        width: Math.ceil(stand.digitWidth)
        height: Math.ceil(stand.tight.height + 2 * stand.pad)
        Text {
            id: glyph
            x: stand.pad - stand.tight.x
            y: stand.pad - stand.tight.y - baselineOffset
            text: stand.index + 1
            font.family: Theme.family
            font.weight: Font.Black
            font.pixelSize: Math.max(8, Math.round(stand.digit / 0.70))
            font.features: Theme.tabularFeatures
            renderType: Text.CurveRendering
            color: "white"
        }
    }
    ShaderEffectSource {
        id: castOf
        sourceItem: mold
        hideSource: true
        mipmap: true
        smooth: true
        visible: false
        textureSize: Qt.size(Math.ceil(mold.width * Math.max(1, Screen.devicePixelRatio)), Math.ceil(mold.height * Math.max(1, Screen.devicePixelRatio)))
    }
    readonly property real foot: floorY - back
    ShaderEffect {
        id: number
        objectName: "billNumber"
        readonly property real below: Math.round(mold.height * 0.30)
        x: 0
        y: stand.foot - mold.height + stand.pad + (1 - stand.come) * stand.digit * 0.34
        width: mold.width
        height: mold.height + below
        visible: stand.near && stand.come > 0.01
        opacity: stand.come
        property var source: photo
        property var glyph: castOf
        property size itemSize: Qt.size(width, height)
        property real floorAt: mold.height / Math.max(1, height)
        property real bevel: Math.max(1, Math.log2(Math.max(2, castOf.textureSize.height * 0.030)))
        property real hot: Math.max(0, Math.min(1, Math.max(stand.rise, stand.lively ? 0.8 : stand.first ? 0.35 : 0)))
        property real pulse: stand.sounding && stand.seen && Theme.v6.live ? Theme.v6.bass : 0
        property real hasArt: photo.status === Image.Ready ? 1 : 0
        property real dark: Theme.dark ? 1 : 0
        property real lod: Math.max(0, Math.log2(Math.max(8, photo.implicitWidth) / 8))
        property point glossAt: under.hovered ? Qt.point((piece.x + under.point.position.x) / Math.max(1, width), (piece.y - y + under.point.position.y) / Math.max(1, mold.height)) : Qt.point(0.35, 0.2)
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        fragmentShader: Qt.resolvedUrl("shaders/numeral.frag.qsb")
    }
    // The cover small, only for its colours.
    Image {
        id: photo
        visible: false
        source: stand.near ? stand.imageUrl : ""
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        smooth: true
    }

    // ---- the sleeve and its record
    T.AbstractButton {
        id: piece
        objectName: "billSong" + stand.index
        focus: true
        x: Math.round(first ? stand.digitWidth * 0.66 : Math.min(stand.digitWidth * 0.52, stand.width - stand.sleeve - Theme.px(8)))
        y: stand.foot - height
        z: 1
        readonly property bool first: stand.first
        width: stand.sleeve
        height: stand.sleeve
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        text: stand.title
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("%1, %2, número %3").arg(stand.title).arg(stand.artist).arg(stand.index + 1)
        Accessible.description: stand.sounding ? qsTr("Pausar") : qsTr("Reproducir")
        onActiveFocusChanged: if (activeFocus && visualFocus) stand.focused(stand)
        onClicked: stand.play()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onLeftPressed: stand.stepped(-1)
        Keys.onRightPressed: stand.stepped(1)
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onPressed: event => { if (Nav.isContextMenuKey(event)) { stand.menuRequested(piece, width / 2, height / 2); event.accepted = true } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => stand.menuRequested(piece, point.position.x, point.position.y) }
        HoverHandler { id: under; cursorShape: Qt.PointingHandCursor }
        opacity: Math.min(1, stand.come * 1.3)
        transform: Translate { x: (1 - stand.come) * stand.sleeve * 0.30 }
        contentItem: Item {
            Item {
                id: body
                width: parent.width
                height: parent.height
                transformOrigin: Item.Bottom
                scale: (1 + 0.03 * stand.rise) * (piece.down ? Theme.feel.pressScale : 1)
                Behavior on scale { enabled: stand.effectsAllowed && piece.down; NumberAnimation { duration: Math.max(1, Theme.motion.instant) } }
                transform: Rotation {
                    id: tilt
                    origin.x: body.width / 2
                    origin.y: body.height * 0.7
                    axis { x: 0; y: 1; z: 0 }
                    angle: stand.rise * (under.hovered ? Math.max(-1, Math.min(1, 2 * under.point.position.x / Math.max(1, piece.width) - 1)) * Theme.stage.tilt : 0)
                }
                Loader {
                    active: stand.near && stand.out > 0.01
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -cover.lift
                    width: parent.width * 0.95
                    height: width
                    x: (parent.width - width) / 2 + stand.sleeve * Theme.bill.discOut * stand.out
                    sourceComponent: BillDisc {
                        source: stand.imageUrl
                        decode: Math.ceil(stand.sleeve * 0.38 / 32) * 32
                        sounding: stand.sounding
                        effectsAllowed: stand.effectsAllowed
                        seen: stand.seen
                    }
                }
                CoverPiece {
                    id: cover
                    width: parent.width
                    height: parent.height
                    source: stand.near ? stand.imageUrl : ""
                    fallback: Qt.resolvedUrl("../../icons/music_note.svg")
                    decode: Math.ceil(stand.sleeve / 32) * 32
                    glow: 0
                    mirror: 0.40
                    lift: Theme.px(8) * stand.rise
                    y: -lift
                    gloss: stand.rise
                    glossAt: under.hovered ? Qt.point(under.point.position.x / Math.max(1, piece.width), under.point.position.y / Math.max(1, piece.height)) : Qt.point(0.5, 0.2)
                }
                // What a click does, always in sight.
                Rectangle {
                    id: badge
                    visible: !stand.first
                    width: Theme.px(32)
                    height: width
                    radius: width / 2
                    anchors.right: cover.right
                    anchors.bottom: cover.bottom
                    anchors.margins: Theme.px(6)
                    color: Qt.rgba(0, 0, 0, 0.62)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.26)
                    scale: 1 + 0.10 * stand.rise
                    PlayPauseGlyph { anchors.centerIn: parent; size: Theme.icon.sm; color: stand.lively ? Theme.light.pop : "white"; source: stand.sounding ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg") }
                }
                Rectangle {
                    anchors.fill: cover
                    anchors.margins: -Theme.px(4)
                    visible: piece.visualFocus
                    radius: cover.cornerRadius + Theme.px(4)
                    color: Theme.library.clearPaint
                    border.width: Theme.stroke.focus
                    border.color: Theme.focusRing
                }
            }
        }
    }
    Loader {
        active: stand.first
        z: 2
        x: piece.x + piece.width - width - Theme.px(12)
        y: piece.y + piece.height - height - Theme.px(12) - cover.lift
        opacity: stand.come
        sourceComponent: LibraryPlayButton {
            objectName: "billFirstPlay"
            size: "lg"
            focusPolicy: Qt.NoFocus
            text: stand.sounding ? qsTr("Pausar") : qsTr("Reproducir %1").arg(stand.title)
            iconSource: stand.sounding ? Qt.resolvedUrl("../../icons/pause_fill.svg") : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
            onClicked: stand.play()
        }
    }

    // ---- what it is
    Column {
        id: words
        x: 0
        y: stand.floorY + Theme.px(26)
        width: stand.width - Theme.px(6)
        opacity: stand.come
        // As many lines as the longest of its neighbours takes, so what follows lines up.
        Item {
            width: parent.width
            height: Math.ceil(stand.first ? called.implicitHeight : lineOf.height * stand.lines)
            FontMetrics { id: lineOf; font: called.font }
            LibraryLabel {
                id: called
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                text: stand.title
                color: stand.lively ? Theme.accent : Theme.text
                font.pixelSize: stand.first ? Math.round(Math.max(Theme.px(26), Math.min(Theme.px(44), stand.digit * 0.115))) : Math.round(Math.max(Theme.type.body, Math.min(Theme.px(22), stand.digit * 0.092)))
                font.weight: stand.first ? Font.Black : Theme.type.bold
                font.letterSpacing: stand.first ? -Theme.px(1) : 0
                Accessible.ignored: true
            }
        }
        LibraryLabel {
            width: parent.width
            text: stand.artist
            color: Theme.textSecondary
            font.pixelSize: stand.first ? Theme.type.title : Theme.type.caption
            Accessible.ignored: true
        }
        Row {
            x: -(heart.width - heart.iconSize) / 2
            spacing: 0
            IconButton {
                id: heart
                objectName: "billLike" + stand.index
                text: stand.liked ? qsTr("Quitar %1 de Tus me gusta").arg(stand.title) : qsTr("Guardar %1 en Tus me gusta").arg(stand.title)
                toolTip: stand.liked ? qsTr("Quitar de Tus me gusta") : qsTr("Guardar en Tus me gusta")
                iconSource: stand.liked ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : Qt.resolvedUrl("../../icons/favorite.svg")
                iconSize: Theme.icon.sm
                ink: Theme.textSecondary
                active: stand.liked
                activeFill: Theme.library.clearPaint
                activeInk: Theme.accent
                Accessible.checkable: true
                onClicked: Backend.Actions.setSaved(stand.uri, !stand.liked)
            }
            LibraryLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("%1:%2").arg(Math.floor(stand.durationMs / 60000)).arg(("0" + Math.floor(stand.durationMs / 1000) % 60).slice(-2))
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
                font.features: Theme.tabularFeatures
            }
            IconButton {
                id: more
                objectName: "billMore" + stand.index
                text: qsTr("Opciones de %1").arg(stand.title)
                iconSource: Qt.resolvedUrl("../../icons/more_horiz.svg")
                onClicked: stand.menuRequested(more, 0, more.height)
            }
        }
    }
    readonly property real wordsHeight: words.height
    readonly property int titleLines: called.lineCount
    property int lines: 1
}
