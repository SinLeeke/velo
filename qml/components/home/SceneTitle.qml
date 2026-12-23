import QtQuick
import "../../theme"

// The name of a scene: it comes up from behind an edge, once, the way the stage's big title changes.
Item {
    id: title
    property string text
    property bool seen: true                         // it has come into view
    property bool moves: true
    property real shown: 0
    property real size: Theme.scenes.title
    property alias color: words.color
    property alias font: words.font
    implicitWidth: words.implicitWidth
    implicitHeight: Math.ceil(size * 1.16)
    clip: shown < 1
    Accessible.role: Accessible.Heading
    Accessible.name: text
    function come() {
        if (!seen || shown > 0 || rise.running) return
        if (moves && Theme.scenes.titleIn > 0) rise.restart()
        else shown = 1
    }
    onSeenChanged: come()
    onMovesChanged: if (!moves && rise.running) { rise.stop(); shown = 1 }
    Component.onCompleted: come()
    NumberAnimation { id: rise; target: title; property: "shown"; from: 0.001; to: 1; duration: Theme.scenes.titleIn; easing.type: Easing.OutQuint }
    Text {
        id: words
        width: title.width
        height: title.height
        y: Math.round(height * 1.02 * (1 - title.shown))
        verticalAlignment: Text.AlignVCenter
        text: title.text
        textFormat: Text.PlainText
        color: Theme.text
        font.family: Theme.family
        font.pixelSize: title.size
        font.weight: Font.Black
        font.letterSpacing: Theme.stage.tight * title.size
        elide: Text.ElideRight
        Accessible.ignored: true
    }
}
