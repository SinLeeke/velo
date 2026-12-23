import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../glass"
import "../library"
import "vinyl.js" as Vinyl

// Songs as records in a rack on the stage's floor: one sleeve faces you, the rest stand on edge and
// open like doors as the pointer leafs through them. «Después» (the queue) and «Seguir donde
// quedaste» (what sounded last, with its record half out and, if a song was left in the middle,
// how far it got). What they are goes above; the one that faces you says its name below.
Item {
    id: fan
    property var songs: []                         // [{ name, by, imageUrl }]
    property string title: ""
    property string action: ""                     // what a click does, for screen readers
    property bool mirrored: false                  // stands at the right: opens towards the middle
    property bool record: false                    // the one that faces you lets its record out
    property real progress: -1                     // of the first one, 0-1; < 0 = it was not left half way
    property string rest: ""                       // and what is left of it, in words
    property real unit: 1
    property real come: 1                          // 0-1: its entrance, one sleeve after the other
    property bool effectsAllowed: true
    property int hot: -1
    property bool titleOpens: false
    signal chosen(int index)
    signal titleClicked()
    signal menuRequested(Item piece, var song, real x, real y)
    signal focused()
    readonly property int count: Math.min(songs.length, Theme.stage.fanCount)
    readonly property int faced: Math.max(0, Math.min(count - 1, hot))
    readonly property var told: count > 0 ? songs[faced] : null
    readonly property real side: Math.round(Math.max(Theme.px(40), Math.min(height - head.height - foot.height - Theme.px(20), Theme.vinyl.rackSide * unit,
                                                                             (width - discRoom) / (1 + Math.max(0, count - 1) * Theme.vinyl.slot))))
    readonly property real discRoom: record && width > Theme.px(150) ? Math.min(Theme.vinyl.rackSide * unit, height - head.height - foot.height - Theme.px(20)) * Theme.vinyl.rackDisc : 0
    readonly property real edgeOn: Math.max(Theme.px(14), side * Theme.vinyl.slot)
    readonly property real decodeStep: Math.max(32, Theme.px(32))
    Accessible.role: Accessible.List
    Accessible.name: title

    T.AbstractButton {
        id: head
        width: Math.min(parent.width, headText.implicitWidth + (glyph.visible ? glyph.width : 0))
        height: headText.implicitHeight
        x: fan.mirrored ? parent.width - width : 0
        opacity: Math.min(1, fan.come * 1.6)
        enabled: fan.titleOpens
        focusPolicy: fan.titleOpens ? Qt.TabFocus : Qt.NoFocus
        hoverEnabled: true
        text: fan.title
        Accessible.role: Accessible.Button
        Accessible.name: text
        onActiveFocusChanged: if (activeFocus) fan.focused()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        onClicked: fan.titleClicked()
        contentItem: Item {
            LibraryLabel {
                id: headText
                width: parent.width - (glyph.visible ? glyph.width : 0)
                text: fan.title
                font.weight: Theme.type.bold
                font.underline: head.visualFocus
                font.pixelSize: Math.round(Theme.type.body * Math.min(1.35, Math.max(1, fan.unit)))
            }
            LibraryLabel {
                id: glyph
                visible: fan.titleOpens
                anchors.right: parent.right
                text: " ›"
                color: head.hovered ? Theme.text : Theme.textSecondary
                font: headText.font
                Accessible.ignored: true
            }
        }
    }

    // ---- the record of the one that faces you: it goes in before the next one opens
    property int out: 0
    property real drawn: record && count > 0 ? 1 : 0
    onFacedChanged: if (record) { if (effectsAllowed && Theme.vinyl.tuck > 0) change.restart(); else out = faced }
    SequentialAnimation {
        id: change
        NumberAnimation { target: fan; property: "drawn"; to: 0; duration: Math.max(1, Theme.vinyl.tuck / 2); easing.type: Easing.InQuad }
        ScriptAction { script: fan.out = fan.faced }
        SpringAnimation { target: fan; property: "drawn"; to: 1; spring: Theme.vinyl.leaf.spring; damping: Theme.vinyl.leaf.damping; epsilon: Theme.vinyl.leaf.epsilon }
    }
    readonly property var outSong: record && out < count ? songs[out] || null : null
    CoverDye { id: dye; cover: fan.outSong ? fan.outSong.imageUrl : "" }

    Repeater {
        id: rack
        model: fan.count
        delegate: T.AbstractButton {
            id: card
            objectName: "stageFan" + index
            required property int index
            readonly property var song: fan.songs[index] || null
            readonly property bool facing: fan.faced === index
            // 1 it faces you, 0 it stands on edge.
            property real open: facing ? 1 : 0
            Behavior on open { enabled: fan.effectsAllowed && Theme.motion.scale > 0; SpringAnimation { spring: Theme.vinyl.leaf.spring; damping: Theme.vinyl.leaf.damping; epsilon: Theme.vinyl.leaf.epsilon } }
            readonly property bool lets: fan.record && fan.out === index
            readonly property real slot: fan.edgeOn + (fan.side - fan.edgeOn) * open + (lets ? fan.discRoom * Math.max(0, fan.drawn) * Math.min(1, open) : 0)
            // Where it begins: after the ones before it.
            readonly property real before: { let all = 0; for (let i = 0; i < index; ++i) { const one = rack.itemAt(i); if (one) all += one.slot } return all }
            readonly property real arrives: { const t = Math.max(0, Math.min(1, fan.come * 1.5 - index * 0.16)); return 1 - Math.pow(1 - t, 4) }
            width: slot
            height: fan.side
            x: (fan.mirrored ? fan.width - before - width : before) + (fan.mirrored ? 1 : -1) * Theme.px(36) * (1 - arrives)
            y: head.height + Theme.px(10)
            z: 10 - Math.abs(index - fan.faced)
            opacity: Math.min(1, arrives * 1.4)
            hoverEnabled: true
            focusPolicy: Qt.TabFocus
            text: song ? song.name : ""
            Accessible.role: Accessible.Button
            Accessible.name: song ? qsTr("%1, %2").arg(song.name).arg(song.by) : ""
            Accessible.description: fan.action
            onHoveredChanged: if (hovered) fan.hot = index; else if (fan.hot === index) fan.hot = -1
            onActiveFocusChanged: { if (activeFocus) { fan.hot = index; fan.focused() } else if (fan.hot === index) fan.hot = -1 }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
            onClicked: fan.chosen(index)
            Keys.onMenuPressed: fan.menuRequested(card, card.song, width / 2, height / 2)
            Keys.onPressed: event => { if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) { fan.menuRequested(card, card.song, width / 2, height / 2); event.accepted = true } }
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => fan.menuRequested(card, card.song, point.position.x, point.position.y) }
            contentItem: Item {
                VinylDisc {
                    visible: card.lets && fan.drawn > 0.02
                    width: fan.side * Theme.vinyl.disc
                    height: width
                    x: (fan.side - width) / 2 + fan.discRoom * fan.drawn * Math.min(1, card.open)
                    y: (fan.side - height) / 2
                    cover: fan.outSong ? fan.outSong.imageUrl : ""
                    words: fan.outSong ? String(fan.outSong.uri || "") : ""
                    toneA: dye.a
                    toneB: dye.b
                    decode: Theme.px(48)
                    spin: 0.8 + 1.6 * fan.drawn
                    turnLight: 0.8 * (1 - fan.drawn)
                    halo: card.hovered ? 0.5 : 0
                }
                CoverPiece {
                    id: face
                    readonly property real shows: Math.max(0.08, Math.min(1, (fan.edgeOn - Theme.vinyl.slotGap + (fan.side - fan.edgeOn + Theme.vinyl.slotGap) * card.open) / fan.side))
                    readonly property real turned: Math.acos(shows) * 180 / Math.PI
                    x: fan.mirrored ? parent.width - width : 0
                    width: fan.side
                    height: fan.side
                    source: card.song ? card.song.imageUrl : ""
                    decode: Math.ceil(fan.side * 1.06 / fan.decodeStep) * fan.decodeStep
                    shade: 0.20 * (1 - Math.min(1, card.open))
                    mirror: 0
                    glow: 0
                    gloss: card.hovered || card.visualFocus ? 1 : 0
                    sweep: 1.6 - 2.0 * (1 - card.open)
                    edge: (fan.mirrored ? 1 : -1) * (1 - Math.min(1, card.open)) * fan.side * 0.05
                    fallback: Qt.resolvedUrl("../../icons/music_note.svg")
                    // A door: its hinge is the side it stands on.
                    transform: Rotation {
                        origin.x: fan.mirrored ? face.width : 0
                        origin.y: face.height / 2
                        axis { x: 0; y: 1; z: 0 }
                        angle: (fan.mirrored ? -1 : 1) * face.turned
                    }
                    scale: card.down ? Theme.feel.pressScale : 1
                }
                Rectangle {
                    x: face.x - Theme.px(3)
                    y: face.y - Theme.px(3)
                    width: face.width + Theme.px(6)
                    height: face.height + Theme.px(6)
                    visible: card.visualFocus
                    radius: Theme.px(11)
                    color: Theme.library.clearPaint
                    border.width: Theme.stroke.focus
                    border.color: Theme.focusRing
                }
            }
        }
    }
    Column {
        id: foot
        anchors.bottom: parent.bottom
        width: parent.width
        opacity: Math.min(1, fan.come * 1.2)
        LibraryLabel {
            width: parent.width
            horizontalAlignment: fan.mirrored ? Text.AlignRight : Text.AlignLeft
            text: fan.told ? fan.told.name : ""
            font.weight: Theme.type.semibold
        }
        LibraryLabel {
            width: parent.width
            horizontalAlignment: fan.mirrored ? Text.AlignRight : Text.AlignLeft
            text: !fan.told ? "" : fan.faced === 0 && fan.rest !== "" ? fan.rest : fan.told.by
            font.pixelSize: Theme.type.caption
            color: Theme.textSecondary
        }
        Item {
            visible: fan.progress >= 0
            width: parent.width
            height: Theme.px(9)
            opacity: fan.faced === 0 ? 1 : 0
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: Theme.vinyl.trackLine
                radius: height / 2
                color: Theme.vinyl.charmLine
                Rectangle {
                    width: Math.max(height, parent.width * Math.max(0, Math.min(1, fan.progress)))
                    height: parent.height
                    radius: height / 2
                    color: Theme.accentFill
                }
            }
        }
    }
}
