import QtQuick
import QtQuick.Templates as T
import "../../theme"
import "../glass"
import "../library"

// Songs in a hand of covers standing on the stage's floor, with what they are above and the pointed
// one's name below: «Después» (the queue) and «Seguir donde quedaste» (what sounded last).
Item {
    id: fan
    property var songs: []                         // [{ name, by, imageUrl }]
    property string title: ""
    property string action: ""                     // what a click does, for screen readers
    property bool mirrored: false                  // stands at the right: opens towards the middle
    property real unit: 1
    property bool effectsAllowed: true
    property int hot: -1
    property bool titleOpens: false
    signal chosen(int index)
    signal titleClicked()
    signal menuRequested(Item piece, var song, real x, real y)
    signal focused()
    readonly property int count: Math.min(songs.length, Theme.stage.fanCount)
    readonly property var told: count > 0 ? songs[Math.max(0, Math.min(count - 1, hot))] : null
    readonly property real side: Math.round(Math.max(Theme.px(40), Math.min(height - head.height - foot.height - 2 * Theme.px(10), Theme.px(84) * unit, width * 0.40)))
    readonly property real decodeStep: Math.max(32, Theme.px(32))
    readonly property real pitch: count > 1 ? Math.min(side * 0.62, (width - side) / (count - 1)) : 0
    Accessible.role: Accessible.List
    Accessible.name: title

    T.AbstractButton {
        id: head
        width: Math.min(parent.width, headText.implicitWidth + (glyph.visible ? glyph.width : 0))
        height: headText.implicitHeight
        x: fan.mirrored ? parent.width - width : 0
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
    Repeater {
        model: fan.count
        delegate: T.AbstractButton {
            id: card
            objectName: "stageFan" + index
            required property int index
            readonly property var song: fan.songs[index]
            readonly property real middle: index - (fan.count - 1) / 2
            property real rise: hovered || visualFocus ? 1 : 0
            Behavior on rise { enabled: fan.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.004 } }
            width: fan.side
            height: width
            x: fan.mirrored ? fan.width - width - index * fan.pitch : index * fan.pitch
            y: head.height + Theme.px(10) + Theme.px(2) * Math.abs(index) - Theme.px(8) * rise
            z: 10 - index + 0
            rotation: (fan.mirrored ? -1 : 1) * index * Theme.stage.fanTurn * (1 - rise)
            transformOrigin: Item.Bottom
            scale: (1 - 0.05 * index) * (1 + 0.06 * rise) * (down ? Theme.feel.pressScale : 1)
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
                CoverPiece {
                    anchors.fill: parent
                    source: card.song ? card.song.imageUrl : ""
                    decode: Math.max(fan.decodeStep, Math.ceil(fan.side * (1 - 0.05 * card.index) * 1.06 / fan.decodeStep) * fan.decodeStep)
                    shade: 0.13 * card.index * (1 - card.rise)
                    mirror: card.index === 0 ? 0.0 : 0
                    glow: 0
                    gloss: card.rise
                    fallback: Qt.resolvedUrl("../../icons/music_note.svg")
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Theme.px(3)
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
        LibraryLabel {
            width: parent.width
            horizontalAlignment: fan.mirrored ? Text.AlignRight : Text.AlignLeft
            text: fan.told ? fan.told.name : ""
            font.weight: Theme.type.semibold
        }
        LibraryLabel {
            width: parent.width
            horizontalAlignment: fan.mirrored ? Text.AlignRight : Text.AlignLeft
            text: fan.told ? fan.told.by : ""
            font.pixelSize: Theme.type.caption
            color: Theme.textSecondary
        }
    }
}
