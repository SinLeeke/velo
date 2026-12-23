import QtQuick
import QtQuick.Templates as T
import QtQml.Models
import Velo.Backend as Backend
import "../../theme"

// The line being sung, thrown by the lamp on the air over the stage. The new one comes up into the
// light as the old one leaves it. A click opens the lyrics.
T.AbstractButton {
    id: lyric
    objectName: "stageLyric"
    property real size: 28
    property bool effectsAllowed: true
    readonly property bool has: Backend.Player.hasSession && Backend.Lyrics.status === "synced" && lines.count > 0
    signal focused()
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    enabled: shown !== ""
    text: shown
    Accessible.role: Accessible.Button
    Accessible.name: shown
    Accessible.description: qsTr("Abrir la letra")
    onActiveFocusChanged: if (activeFocus) focused()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }

    Instantiator {
        id: lines
        active: lyric.visible
        model: Backend.Lyrics.model
        delegate: QtObject { required property string text }
    }
    readonly property string current: {
        const at = Backend.Lyrics.activeIndex
        if (!has || at < 0 || at >= lines.count) return ""
        const line = lines.objectAt(at)
        return line ? line.text : ""
    }
    property string shown: ""
    property string gone: ""
    property real swap: 1
    onCurrentChanged: {
        if (current === "♪" ) return
        gone = shown
        shown = current
        if (effectsAllowed && Theme.stage.lyricSwap > 0) change.restart()
        else swap = 1
    }
    Component.onCompleted: shown = current
    NumberAnimation { id: change; target: lyric; property: "swap"; from: 0; to: 1; duration: Theme.stage.lyricSwap; easing.type: Easing.OutCubic }

    component Line: Text {
        width: lyric.width
        height: lyric.height
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.family: Theme.family
        font.pixelSize: Math.round(lyric.size)
        font.weight: Font.ExtraBold
        font.letterSpacing: -0.025 * lyric.size
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: Math.round(lyric.size * 0.62)
        elide: Text.ElideRight
        maximumLineCount: 1
        // White light with a breath of the song in it.
        color: Theme.dark ? Qt.tint("#ffffff", Qt.rgba(Theme.light.a.r, Theme.light.a.g, Theme.light.a.b, 0.20)) : Theme.text
        textFormat: Text.PlainText
        Accessible.ignored: true
    }
    contentItem: Item {
        Line { text: lyric.gone; visible: lyric.swap < 1; opacity: Math.max(0, 1 - lyric.swap * 1.8); y: -lyric.height * 0.5 * lyric.swap }
        Line { text: lyric.shown; opacity: Math.min(1, lyric.swap * 1.4); y: lyric.height * 0.45 * (1 - lyric.swap) }
        Rectangle {
            anchors.fill: parent
            visible: lyric.visualFocus
            radius: Theme.radius.md
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
    }
}
