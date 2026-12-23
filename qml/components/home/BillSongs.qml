import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../library"

// «Tus canciones más escuchadas»: a staircase of numbers in glass going away over a polished floor, each
// lit by its song's cover (BillStand), counted down from the last to number one as it comes into view.
// The rest of the songs run below in two columns of ordinary rows.
Item {
    id: songs
    property var model: null
    property int count: 0
    property real place: 0
    property real tall: 680
    property bool effectsAllowed: true
    property bool expanded: false
    signal focused(Item piece)

    readonly property int stands: Math.min(count, width < Theme.bill.stands[0] ? 3 : width < Theme.bill.stands[1] ? 4 : 5)
    readonly property bool near: place < tall + Theme.bill.near && place + scene.height > -Theme.bill.near
    readonly property bool seen: place < tall && place + scene.height > 0
    readonly property real tallest: Math.max(Theme.bill.numberMin, Math.min(Theme.bill.numberMax, tall * Theme.bill.numberShare, width * 0.36))
    readonly property real floorY: tallest + Theme.px(18)
    readonly property bool stirring: entry.running
    property int hot: -1
    implicitHeight: scene.height + (rest.visible ? Theme.space.lg + rest.height : 0)

    // Loaded once and kept: what goes by again is already there.
    property bool loaded: false
    onNearChanged: if (near) loaded = true
    property bool arrived: false
    property real entrance: arrived ? 1 : 0
    readonly property bool due: count > 0 && place < tall * Theme.bill.seenAt
    onDueChanged: arrive()
    Component.onCompleted: { if (near) loaded = true; arrive() }
    function arrive() {
        if (!due || arrived) return
        arrived = true
        if (effectsAllowed && Theme.bill.enter > 0) entry.restart()
    }
    onEffectsAllowedChanged: if (!effectsAllowed && entry.running) entry.complete()
    NumberAnimation { id: entry; target: songs; property: "entrance"; from: 0; to: 1; duration: Math.max(1, Theme.bill.enter) }
    function part(from, span) {
        const t = Math.max(0, Math.min(1, (entrance - from) / span))
        return 1 - Math.pow(1 - t, 4)
    }

    // Where each stand begins and how wide it is: number one takes its share, the others split the
    // rest by their size.
    readonly property var slots: {
        const n = stands, out = [], k = Theme.bill.numbers
        if (n < 1) return out
        const first = n === 1 ? width : Math.max(tallest * 1.18, Math.min(width * Theme.bill.firstShare, tallest * 1.66))
        out.push({ x: 0, w: first })
        let sum = 0
        for (let i = 1; i < n; ++i) sum += 0.35 + k[i]
        const free = Math.min(width - first, tallest * 1.06 * (n - 1))
        let x = first
        for (let i = 1; i < n; ++i) { const w = free * (0.35 + k[i]) / sum; out.push({ x: x, w: w }); x += w }
        return out
    }

    Item {
        id: scene
        width: parent.width
        height: songs.floorY + Theme.px(26) + songs.words
        BillGlow {
            x: -Theme.px(116)
            y: -Theme.px(60)
            width: Math.min(songs.width + Theme.px(144), songs.tallest * 3.1)
            height: songs.floorY + Theme.px(150)
            visible: songs.loaded && songs.near
            opacity: songs.part(0.35, 0.5)
            source: songs.loaded ? songs.firstArt : ""
            floorAt: (songs.floorY - y) / Math.max(1, height)
            center: Qt.point((songs.tallest * 0.62 - x) / Math.max(1, width), (songs.floorY - songs.tallest * 0.50 - y) / Math.max(1, height))
            reach: Qt.size(songs.tallest * 1.20, songs.tallest * 0.86)
            pulse: songs.firstSounds && songs.seen && Theme.v6.live ? Theme.v6.bass : 0
        }
        Repeater {
            id: pieces
            model: songs.model
            delegate: Loader {
                id: slot
                required property int index
                required property var model
                readonly property var box: songs.slots[index] || { x: 0, w: 100 }
                active: index < songs.stands
                visible: active
                x: box.x
                z: 10 - index
                width: box.w
                height: scene.height
                sourceComponent: BillStand {
                    index: slot.index
                    song: slot.model
                    digit: songs.tallest * (Theme.bill.numbers[slot.index] || 0.4)
                    sleeve: slot.index === 0 ? songs.tallest * 0.80 : Math.min(digit * 0.60, slot.box.w * 0.70)
                    floorY: songs.floorY
                    back: songs.tallest * (Theme.bill.bases[slot.index] || 0)
                    effectsAllowed: songs.effectsAllowed
                    near: songs.loaded && songs.near
                    seen: songs.seen
                    // Counted down: number one lands last.
                    come: songs.part(0.10 * (songs.stands - 1 - slot.index), 0.52)
                    onMenuRequested: (piece, x, y) => { menu.active = true; menu.item.fill(this); menu.item.openAt(piece, x, y) }
                    onFocused: piece => songs.focused(piece)
                    onStepped: by => { const next = pieces.itemAt(slot.index + by); if (next && next.item) next.item.take(Qt.TabFocusReason) }
                    lines: songs.lines
                    onWordsHeightChanged: songs.settle()
                    onTitleLinesChanged: songs.settle()
                    Component.onCompleted: songs.settle()
                    onImageUrlChanged: if (slot.index === 0) songs.firstArt = imageUrl
                    onSoundingChanged: if (slot.index === 0) songs.firstSounds = sounding
                }
            }
        }
    }
    property real words: Theme.px(100)
    property int lines: 1
    function settle() { Qt.callLater(measureWords) }
    function measureWords() {
        let tall = Theme.px(80), most = 1
        for (let i = 0; i < stands; ++i) {
            const one = pieces.itemAt(i) ? pieces.itemAt(i).item : null
            if (!one) continue
            tall = Math.max(tall, one.wordsHeight)
            if (i > 0) most = Math.max(most, one.titleLines)
        }
        words = tall
        lines = most
    }
    property url firstArt
    property bool firstSounds: false
    Loader { id: menu; active: false; sourceComponent: TrackMenu { objectName: "billSongMenu" } }

    // ---- from there on, rows
    readonly property int columns: width >= Theme.bill.twoColumns ? 2 : 1
    readonly property int extra: Math.max(0, count - stands)
    readonly property int shown: expanded ? extra : Math.min(extra, Theme.bill.rows )
    Column {
        id: rest
        y: scene.height + Theme.space.lg
        width: parent.width
        visible: songs.extra > 0
        spacing: Theme.space.md
        opacity: songs.part(0.55, 0.45)
        TextMetrics { id: digits; text: "00"; font.family: Theme.family; font.pixelSize: Theme.type.body; font.features: Theme.tabularFeatures }
        Grid {
            id: grid
            x: -Theme.trackList.rowInset
            width: parent.width + Theme.trackList.rowInset
            columns: songs.columns
            rows: Math.ceil(songs.shown / columns)
            flow: Grid.TopToBottom
            columnSpacing: Theme.space.lg
            readonly property real cell: (width - (columns - 1) * columnSpacing) / columns
            Repeater {
                model: songs.model
                delegate: Loader {
                    id: line
                    required property int index
                    required property var model
                    active: index >= songs.stands && index < songs.stands + songs.shown
                    visible: active
                    width: grid.cell
                    height: Theme.size.trackRow
                    sourceComponent: TrackRow {
                        id: row
                        index: line.index
                        uri: line.model.uri
                        title: line.model.title
                        artist: line.model.artist
                        album: line.model.album
                        durationMs: line.model.durationMs
                        imageUrl: line.model.imageUrl
                        liked: line.model.liked
                        addedLabel: line.model.addedLabel
                        artistId: line.model.artistId
                        albumId: line.model.albumId
                        artistsJson: line.model.artistsJson || ""
                        numberWidth: Math.ceil(digits.advanceWidth)
                        titleWidth: Math.max(0, width - 2 * Theme.trackList.rowInset - numberWidth - Theme.trackList.rowArt
                                    - Theme.trackList.trailingWidth - 5 * Theme.space.md)
                        onActiveFocusChanged: if (activeFocus) songs.focused(row)
                        playAction: i => Backend.Library.playTopTrack(i)
                    }
                }
            }
        }
        LibraryButton {
            objectName: "billMoreSongs"
            visible: songs.extra > Theme.bill.rows
            variant: "secondary"
            text: songs.expanded ? qsTr("Ver menos") : qsTr("Ver las %1 canciones").arg(songs.count)
            onClicked: songs.expanded = !songs.expanded
        }
    }
}
