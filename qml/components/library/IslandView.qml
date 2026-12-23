import QtQuick
import QtQuick.Controls.impl
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import ".."
import "../glass"
import "../nowplaying"
import "../fx"

// What the island shows when it grows (LibraryPlayerBar.view): the lyrics, the queue or the devices.
// With `art`, the left side is left free for the cover the island itself brings (its small tile
// grown), with the song's name under it.
Item {
    id: root
    property string kind: ""
    property bool art: false
    signal closed()
    signal sheetRequested()
    signal outputRequested()
    signal nowPlayingRequested()
    readonly property real pad: Theme.px(28)
    readonly property real coverSide: Math.min(Theme.stage.islandCover, height - Theme.px(120))
    readonly property real bodyX: art ? pad + coverSide + Theme.px(36) : pad

    Column {
        visible: root.art
        x: root.pad
        y: root.pad + root.coverSide + Theme.space.lg
        width: root.coverSide
        spacing: Theme.space.xxs
        LibraryLabel {
            width: parent.width
            text: Backend.Player.title
            font.pixelSize: Theme.type.heading
            font.weight: Font.ExtraBold
            font.letterSpacing: Theme.type.heading * -0.02
        }
        LibraryLabel { width: parent.width; text: Backend.Player.artist; color: Theme.textSecondary }
    }
    Row {
        id: tools
        anchors.right: parent.right
        anchors.rightMargin: Theme.px(18)
        y: Theme.px(18)
        z: 3
        IconButton {
            visible: root.kind === "queue"
            objectName: "islandQueueSheet"
            glassLensEnabled: false
            text: qsTr("Abrir la cola al lado de la página")
            iconSource: Qt.resolvedUrl("../../icons/right_panel_open.svg")
            iconSize: Theme.icon.sm
            ink: Theme.textSecondary
            onClicked: root.sheetRequested()
        }
        IconButton {
            objectName: "islandClose"
            glassLensEnabled: false
            text: qsTr("Cerrar")
            iconSource: Qt.resolvedUrl("../../icons/close.svg")
            iconSize: Theme.icon.sm
            ink: Theme.textSecondary
            onClicked: root.closed()
        }
    }
    Loader {
        active: root.kind === "lyrics"
        x: root.bodyX - Theme.space.lg
        width: root.width - x - root.pad
        height: root.height
        sourceComponent: LyricsView {
            objectName: "islandLyrics"
            lyricSize: Theme.stage.islandLyric
            model: Backend.Lyrics.model
            activeIndex: Backend.Lyrics.activeIndex
            status: Backend.Lyrics.status
            playing: Backend.Player.isPlaying
            trackKey: Backend.Player.trackUri
            plainText: Backend.Lyrics.plainText
            onSeekRequested: ms => Backend.Player.seek(ms)
        }
    }
    Loader {
        active: root.kind === "queue"
        x: root.bodyX
        y: Theme.px(18)
        width: root.width - x - root.pad
        height: root.height - y
        sourceComponent: StageQueueView { headed: false; headInset: tools.width - root.pad + Theme.px(18) + Theme.space.sm }
    }
    Loader {
        id: devices
        active: root.kind === "devices"
        anchors.fill: parent
        sourceComponent: Item {
            id: picker
            property string failure: ""
            property bool asking: true
            Component.onCompleted: Backend.Player.refreshDevices()
            Connections {
                target: Backend.Player
                function onDevicesRefreshed(errorCode) { picker.asking = false; picker.failure = errorCode }
            }
            LibraryLabel {
                x: root.pad
                y: Theme.px(22)
                text: qsTr("Suena en")
                font.pixelSize: Theme.type.heading
                font.weight: Font.ExtraBold
                font.letterSpacing: Theme.type.heading * -0.02
            }
            LibraryLabel {
                x: root.pad
                y: Theme.px(74)
                width: parent.width - 2 * root.pad
                visible: list.count === 0
                text: picker.failure !== "" ? qsTr("No se pudieron buscar los dispositivos.")
                    : picker.asking ? qsTr("Buscando dispositivos…") : qsTr("Abre Spotify en otro dispositivo y aparecerá aquí.")
                color: Theme.textSecondary
            }
            ListView {
                id: list
                objectName: "islandDevices"
                x: root.pad
                y: Theme.px(64)
                width: parent.width - 2 * root.pad
                height: Theme.px(76)
                orientation: ListView.Horizontal
                spacing: Theme.space.md
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Backend.Player.devices
                delegate: DeviceTile {
                    required property var model
                    name: model.name
                    kind: model.kind
                    chosen: model.isActive
                    onClicked: if (!chosen) Backend.Player.transferTo(model.deviceId)
                }
                footer: Item {
                    width: outputTile.width + Theme.space.md
                    height: list.height
                    DeviceTile {
                        id: outputTile
                        x: Theme.space.md
                        name: qsTr("Salida de audio")
                        kind: "Output"
                        note: qsTr("Altavoces y auriculares de este PC")
                        onClicked: root.outputRequested()
                    }
                }
            }
        }
    }
    Loader {
        active: root.kind === "jam"
        x: root.pad
        y: Theme.px(18)
        width: root.width - x - root.pad - tools.width
        height: root.height - 2 * y
        sourceComponent: JamStage { objectName: "islandJam" }
    }
    // The effects, the card's own controls on the island's glass.
    Loader {
        active: root.kind === "effects"
        x: root.pad
        y: Theme.px(18)
        width: Math.min(root.width - 2 * root.pad - tools.width, Theme.px(640))
        anchors.horizontalCenter: parent.horizontalCenter
        sourceComponent: FxCard { objectName: "islandEffects" }
    }
    component DeviceTile: T.AbstractButton {
        id: tile
        property string name: ""
        property string kind: ""
        property bool chosen: false
        property string note: chosen ? qsTr("Suena aquí") : qsTr("Llevar la música aquí")
        implicitWidth: Theme.px(224)
        implicitHeight: Theme.px(72)
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        text: name
        Accessible.role: Accessible.RadioButton
        Accessible.name: name
        Accessible.checked: chosen
        Keys.onReturnPressed: clicked()
        background: Item {
            ButtonBody {
                anchors.fill: parent
                radius: Theme.px(20)
                kind: tile.chosen ? "chosen" : "secondary"
                hot: tile.hovered
                down: tile.down
            }
            Rectangle {
                anchors.fill: parent
                visible: tile.visualFocus
                radius: Theme.px(20)
                color: Theme.library.clearPaint
                border.width: Theme.stroke.focus
                border.color: Theme.focusRing
            }
        }
        contentItem: Item {
            IconImage {
                id: glyph
                x: Theme.space.lg
                anchors.verticalCenter: parent.verticalCenter
                source: Qt.resolvedUrl(tile.kind === "Speaker" || tile.kind === "Output" ? "../../icons/speaker.svg" : "../../icons/devices.svg")
                sourceSize: Qt.size(Theme.icon.lg, Theme.icon.lg)
                color: tile.chosen ? Theme.blendInk : Theme.blendText
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: glyph.x + glyph.width + Theme.space.md
                width: parent.width - x - Theme.space.md
                LibraryLabel { width: parent.width; text: tile.name; font.weight: Theme.type.bold; color: tile.chosen ? Theme.blendInk : Theme.text }
                LibraryLabel { width: parent.width; text: tile.note; font.pixelSize: Theme.type.caption; color: tile.chosen ? Theme.blendInk : Theme.textSecondary }
            }
        }
    }
}
