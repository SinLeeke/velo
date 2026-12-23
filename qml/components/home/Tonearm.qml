import QtQuick
import "../../theme"

// The arm that reads the record in front (glass/shaders/arm.frag). The item's origin is the centre
// of the record. `playing` brings it over the groove and lowers it; without it the needle goes up
// and stays there; without `present` it leaves. Every step starts from where the last one was.
Item {
    id: arm
    property real unit: 240                        // one cover, px
    property bool present: false
    property bool playing: false
    property bool moves: true
    property real progress: 0                      // of the song
    property real pulse: 0
    property real here: 0                          // 0-1: it has come
    property real over: 0                          // 0-1: from its rest to the groove
    property real up: 1                            // 1 = the needle is off the record
    readonly property real groove: Theme.vinyl.grooveOut + (Theme.vinyl.grooveIn - Theme.vinyl.grooveOut) * read
    readonly property real needle: Math.atan2(tipY, tipX)     // where it touches, radians from the centre
    readonly property real light: here * over * (1 - up)
    // It follows the song in small steps: at rest between them.
    property real read: Math.round(Math.max(0, Math.min(1, progress)) * 160) / 160
    Behavior on read { enabled: arm.moves && arm.here > 0; NumberAnimation { duration: Math.max(1, Theme.vinyl.armUp); easing.type: Easing.InOutSine } }

    readonly property real _d: Math.hypot(Theme.vinyl.pivot.x, Theme.vinyl.pivot.y)
    readonly property real _line: Math.atan2(-Theme.vinyl.pivot.y, -Theme.vinyl.pivot.x)
    readonly property real _rho: groove * Theme.vinyl.disc / 2
    readonly property real _open: Math.acos(Math.max(-1, Math.min(1, (_d * _d + Theme.vinyl.arm * Theme.vinyl.arm - _rho * _rho) / (2 * _d * Theme.vinyl.arm))))
    readonly property real angle: _line - (Theme.vinyl.armRest + (_open - Theme.vinyl.armRest) * over)
    readonly property real tipX: Theme.vinyl.pivot.x + Theme.vinyl.arm * Math.cos(_line - _open)
    readonly property real tipY: Theme.vinyl.pivot.y + Theme.vinyl.arm * Math.sin(_line - _open)

    readonly property bool reads: present && playing
    function act() {
        down.stop(); lift.stop(); away.stop()
        if (!moves || Theme.vinyl.armIn <= 0) { here = present ? 1 : 0; over = present ? 1 : 0; up = reads ? 0 : 1; return }
        if (reads) down.start()
        else if (present) lift.start()
        else away.start()
    }
    onReadsChanged: act()
    onPresentChanged: act()
    onMovesChanged: act()
    Component.onCompleted: act()
    SequentialAnimation {
        id: down
        ParallelAnimation {
            NumberAnimation { target: arm; property: "up"; to: 1; duration: Math.max(1, Theme.vinyl.armUp * (1 - arm.up)); easing.type: Easing.OutCubic }
            NumberAnimation { target: arm; property: "here"; to: 1; duration: Math.max(1, Theme.vinyl.armIn * 0.7 * (1 - arm.here)); easing.type: Easing.OutCubic }
            NumberAnimation { target: arm; property: "over"; to: 1; duration: Math.max(1, Theme.vinyl.armIn * (1 - 0.8 * arm.over)); easing.type: Easing.InOutCubic }
        }
        NumberAnimation { target: arm; property: "up"; to: 0; duration: Math.max(1, Theme.vinyl.armDrop); easing.type: Easing.InQuad }
    }
    ParallelAnimation {
        id: lift
        NumberAnimation { target: arm; property: "up"; to: 1; duration: Math.max(1, Theme.vinyl.armUp); easing.type: Easing.OutBack }
        NumberAnimation { target: arm; property: "here"; to: 1; duration: Math.max(1, Theme.vinyl.armIn); easing.type: Easing.OutCubic }
        NumberAnimation { target: arm; property: "over"; to: 1; duration: Math.max(1, Theme.vinyl.armIn); easing.type: Easing.InOutCubic }
    }
    ParallelAnimation {
        id: away
        NumberAnimation { target: arm; property: "up"; to: 1; duration: Math.max(1, Theme.vinyl.armOut); easing.type: Easing.OutCubic }
        NumberAnimation { target: arm; property: "over"; to: 0; duration: Math.max(1, Theme.vinyl.armOut); easing.type: Easing.InCubic }
        NumberAnimation { target: arm; property: "here"; to: 0; duration: Math.max(1, Theme.vinyl.armOut); easing.type: Easing.InCubic }
    }
    ShaderEffect {
        visible: arm.here > 0.01
        opacity: Math.min(1, arm.here * 1.6)
        // Room for its whole swing, its shadow and the light of the needle.
        width: Math.round(arm.unit * 0.66)
        height: Math.round(arm.unit * 0.90)
        x: Theme.vinyl.pivot.x * arm.unit - pivot.x
        y: Theme.vinyl.pivot.y * arm.unit - pivot.y - arm.unit * 0.13 * (1 - arm.here)
        property size itemSize: Qt.size(width, height)
        property point pivot: Qt.point(arm.unit * 0.50, arm.unit * 0.17)
        property real angle: arm.angle
        property real lift: Math.max(0, arm.up)
        property real unit: arm.unit
        property real pulse: arm.pulse
        property real reach: Theme.vinyl.arm
        property color lightA: Theme.light.a
        property color lightB: Theme.light.b
        property color pop: Theme.accentFill
        fragmentShader: Qt.resolvedUrl("../glass/shaders/arm.frag.qsb")
    }
}
