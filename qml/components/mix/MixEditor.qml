import QtQuick
import QtQuick.Templates as T
import QtQuick.Shapes
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"
import "../library"
import "../controls"
import "../motion"
import ".."

// M2: the transition editor of Mixear («Transiciones» on a playlist page). A popover that grows
// out of the button that opened it, as DjPanel does: the list stays where it is behind it, and
// the editor only needs the order of the songs, not their columns.
// The playlist reads as a sequence: song, connector, song, connector... Each connector is the
// transition A -> B: quiet «Auto», or an accent chip with its seconds and curve when it is manual.
// Selecting one (click, or Enter on the keyboard cursor) opens it in place: Auto/Manual, the
// fade length (1-12 s), where B comes in (0-30 s), the curve (Lineal / Graves), a small graph of
// the crossfade and «Restablecer». Values are saved when a slider is released (or per arrow
// step), never per pixel: Backend.Player.setTransition / clearTransition.
// Motion: the surface scales/fades in from the button (ease-out), the list follows a beat later
// with a short rise; the open connector grows; the graph tweens between values. Reducir movimiento
// keeps the fades; Modo rendimiento makes everything instant. Nothing loops.
// Keyboard: the list has the focus; Up/Down move between pairs, Enter/Space open or close one,
// Tab walks its controls, Esc closes and gives the focus back to the button.
T.Popup {
    id: panel
    objectName: "mixEditor"

    property Item opener: null
    property string playlistId: ""
    property bool above: false
    property bool alignRight: false
    property real room: Theme.mix.maxHeight

    // The open pair (-1: none) and its draft. The draft follows the saved recipe; the sliders
    // move it live and it is written back on release.
    property int selected: -1
    property string uriA: ""
    property string uriB: ""
    property string mode: "auto"
    property real durationS: 6
    property real startS: 0
    property string curve: "lineal"
    // Bumped when the saved transitions or the rows change, so bindings that read them re-run.
    property int revision: 0
    property int rowsRevision: 0
    readonly property alias pairList: pairs
    readonly property int enterFadeMs: Theme.mix.enter > 0 ? Theme.mix.enter : Theme.mix.fade

    function openFrom(item, id) {
        playlistId = id
        opener = item
        selected = -1
        const overlay = item.T.Overlay.overlay
        const pos = item.mapToItem(overlay, 0, 0)
        const below = overlay.height - pos.y - item.height - Theme.mix.gap - Theme.mix.margin
        const over = pos.y - Theme.mix.gap - Theme.mix.margin
        above = below < Theme.mix.minHeight && over > below
        room = Math.max(Theme.mix.minHeight, above ? over : below)
        alignRight = pos.x + width + Theme.mix.margin > overlay.width
        open()
    }
    function rowAt(i) {
        rowsRevision
        return i >= 0 && i < rows.count ? rows.objectAt(i) : null
    }
    function recipe(a, b) {
        revision
        try { return JSON.parse(Backend.Player.transitionJson(playlistId, a, b)) }
        catch (e) { return { mode: "auto", durationMs: 6000, startBMs: 0, curve: "lineal" } }
    }
    function summary(m, seconds, start, c) {
        if (m !== "manual") return qsTr("Auto")
        const base = qsTr("%1 s · %2").arg(Math.round(seconds)).arg(c === "graves" ? qsTr("Graves") : qsTr("Lineal"))
        return start > 0 ? qsTr("%1 · B desde %2 s").arg(base).arg(Math.round(start)) : base
    }
    // Enter / click on a pair: open it (or close it when it is already open).
    function select(i) {
        if (i < 0 || i >= pairs.count) return
        pairs.currentIndex = i
        if (selected === i) { selected = -1; return }
        selected = i
        load()
    }
    function load() {
        const a = rowAt(selected), b = rowAt(selected + 1)
        uriA = a ? a.uri : ""
        uriB = b ? b.uri : ""
        const r = recipe(uriA, uriB)
        mode = r.mode === "manual" ? "manual" : "auto"
        durationS = r.durationMs / 1000
        startS = r.startBMs / 1000
        curve = r.curve === "graves" ? "graves" : "lineal"
    }
    function commit() {
        if (uriA === "" || uriB === "" || mode !== "manual") return
        Backend.Player.setTransition(playlistId, uriA, uriB, "manual", Math.round(durationS * 1000),
                                     Math.round(startS * 1000), curve)
    }
    function setMode(m) {
        if (m === "manual") { mode = "manual"; commit() }
        else reset()
    }
    function reset() {
        mode = "auto"
        if (uriA !== "" && uriB !== "") Backend.Player.clearTransition(playlistId, uriA, uriB)
    }
    function bumpRows() { rowsRevision++ }
    // Keeps the open pair (its connector and editor) inside the list while it grows.
    function reveal(item, extent) {
        if (item.y < pairs.contentY) pairs.contentY = item.y
        else if (item.y + extent > pairs.contentY + pairs.height)
            pairs.contentY = Math.min(item.y, item.y + extent - pairs.height)
    }

    Connections {
        target: Backend.Player
        function onTransitionsChanged(id) {
            if (id !== panel.playlistId) return
            panel.revision++
            if (panel.selected >= 0) panel.load()
        }
    }
    // The rows of the open list (uri, title, artist), only while the editor is open: a pair needs
    // the next row too, which a list delegate cannot read from the model.
    Instantiator {
        id: rows
        active: panel.visible
        model: Backend.Library.tracks
        delegate: QtObject {
            required property string uri
            required property string title
            required property string artist
        }
        onObjectAdded: Qt.callLater(panel.bumpRows)
        onObjectRemoved: Qt.callLater(panel.bumpRows)
    }

    parent: opener
    width: opener && opener.Window.window
        ? Math.min(Theme.mix.width, opener.Window.window.width - 2 * Theme.mix.margin) : Theme.mix.width
    height: Math.min(Theme.mix.maxHeight, room)
    x: alignRight && opener ? opener.width - width : 0
    y: above ? -height - Theme.mix.gap : (opener ? opener.height + Theme.mix.gap : 0)
    margins: Theme.mix.margin
    padding: Theme.mix.padding
    transformOrigin: above ? (alignRight ? T.Popup.BottomRight : T.Popup.BottomLeft)
                           : (alignRight ? T.Popup.TopRight : T.Popup.TopLeft)
    focus: true
    modal: false
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent

    // Entrance on render-thread Animators once open (see components/motion/PopupEntrance.qml);
    // the list follows `stagger` later with a short rise (Translate: a NumberAnimation).
    enter: null
    readonly property Item surface: contentItem ? contentItem.parent : null
    property ParallelAnimation entrance: ParallelAnimation {
        OpacityAnimator {
            target: panel.surface
            from: 0
            to: 1
            duration: Math.max(1, panel.enterFadeMs)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
        ScaleAnimator {
            target: panel.surface
            from: Theme.mix.enter > 0 ? Theme.mix.fromScale : 1
            to: 1
            duration: Math.max(1, Theme.mix.enter)
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.motion.easeOut
        }
        SequentialAnimation {
            PauseAnimation { duration: Theme.mix.stagger }
            ParallelAnimation {
                OpacityAnimator {
                    target: listHolder
                    from: 0
                    to: 1
                    duration: Math.max(1, panel.enterFadeMs - Theme.mix.stagger)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.motion.easeOut
                }
                NumberAnimation {
                    target: listRise
                    property: "y"
                    from: Theme.mix.enter > 0 ? Theme.mix.rise : 0
                    to: 0
                    duration: Math.max(1, Theme.mix.enter - Theme.mix.stagger)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.motion.easeOut
                }
            }
        }
    }
    exit: PopupExitTransition {
        duration: Theme.mix.exit || Theme.mix.fade
        toScale: Theme.mix.exit > 0 ? Theme.mix.exitScale : 1
    }
    onAboutToShow: {
        if (surface) {
            surface.opacity = 1
            surface.scale = 1
        }
        listHolder.opacity = enterFadeMs > 0 ? 0 : 1
        listRise.y = 0
    }
    onOpened: {
        pairs.currentIndex = pairs.count > 0 ? 0 : -1
        pairs.forceActiveFocus(Qt.PopupFocusReason)
        if (enterFadeMs > 0 && surface) entrance.restart()
    }
    onAboutToHide: entrance.stop()
    onClosed: {
        listHolder.opacity = 1
        if (opener && opener.visible) opener.forceActiveFocus(Qt.PopupFocusReason)
    }

    background: SortMenu.PopoverBackground { radius: Theme.radius.lg }

    contentItem: Item {
        Accessible.role: Accessible.Dialog
        Accessible.name: qsTr("Transiciones")

        Column {
            id: header
            width: parent.width
            spacing: Theme.space.xxs
            Item {
                width: parent.width
                height: Math.max(title.implicitHeight, closeButton.height)
                LibraryLabel {
                    id: title
                    anchors.left: parent.left
                    anchors.right: closeButton.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Transiciones")
                    font.pixelSize: Theme.type.heading
                    font.weight: Theme.type.bold
                }
                IconButton {
                    id: closeButton
                    objectName: "mixEditorClose"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Cerrar")
                    iconSource: Qt.resolvedUrl("../../icons/close.svg")
                    ink: Theme.textSecondary
                    onClicked: panel.close()
                }
            }
            LibraryLabel {
                width: parent.width
                text: Backend.Library.mixCurrent ? qsTr("Elige cómo entra cada canción en la siguiente.")
                                                 : qsTr("Se oyen cuando Mixear está activo en esta playlist.")
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
                wrapMode: Text.Wrap
            }
        }

        Item {
            id: listHolder
            anchors.top: header.bottom
            anchors.topMargin: Theme.space.md
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            transform: Translate { id: listRise }

            ListView {
                id: pairs
                objectName: "mixPairs"
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: true
                T.ScrollBar.vertical: LibraryScrollBar {}
                model: Math.max(0, rows.count - 1)
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Transiciones de la playlist")
                Keys.onReturnPressed: panel.select(currentIndex)
                Keys.onEnterPressed: panel.select(currentIndex)
                Keys.onSpacePressed: panel.select(currentIndex)
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }

                header: TrackLine { width: pairs.width; row: panel.rowAt(0) }

                delegate: Column {
                    id: pair
                    required property int index
                    width: pairs.width
                    readonly property var a: panel.rowAt(index)
                    readonly property var b: panel.rowAt(index + 1)
                    readonly property bool open: panel.selected === index
                    readonly property var saved: a && b ? panel.recipe(a.uri, b.uri) : null
                    // The open pair shows its draft, so the chip follows the sliders live.
                    readonly property bool manual: open ? panel.mode === "manual" : saved !== null && saved.mode === "manual"
                    readonly property string summary: open ? panel.summary(panel.mode, panel.durationS, panel.startS, panel.curve)
                        : saved ? panel.summary(saved.mode, saved.durationMs / 1000, saved.startBMs / 1000, saved.curve) : ""
                    readonly property bool cursor: pair.ListView.isCurrentItem && pairs.activeFocus

                    // The connector: a stem between the two songs and a chip with the transition.
                    Item {
                        id: connector
                        objectName: "mixPair_" + pair.index
                        width: parent.width
                        height: Theme.mix.connector
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("De %1 a %2: %3").arg(pair.a ? pair.a.title : "").arg(pair.b ? pair.b.title : "").arg(pair.summary)
                        Accessible.onPressAction: panel.select(pair.index)

                        Rectangle {
                            x: Theme.mix.stemX
                            width: pair.manual ? Theme.stroke.focus : Theme.stroke.hairline
                            height: parent.height
                            color: pair.manual ? Theme.accent : Theme.controlBorder
                        }
                        Rectangle {
                            id: chip
                            x: Theme.mix.stemX + Theme.space.md
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.height - Theme.space.xs
                            width: chipRow.implicitWidth + 2 * Theme.space.md
                            radius: height / 2
                            color: pair.manual ? Theme.mix.fillB : hit.containsMouse || pair.open ? Theme.surface3 : Theme.library.clearPaint
                            border.width: pair.cursor ? Theme.stroke.focus : pair.manual ? 0 : Theme.stroke.hairline
                            border.color: pair.cursor ? Theme.focusRing : Theme.controlBorder
                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: Theme.space.xs
                                LibraryLabel {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: pair.summary
                                    color: pair.manual ? Theme.accent : Theme.textSecondary
                                    font.pixelSize: Theme.type.caption
                                    font.weight: pair.manual ? Theme.type.semibold : Theme.type.medium
                                    Accessible.ignored: true
                                }
                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: Qt.resolvedUrl("../../icons/expand_more.svg")
                                    sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                                    color: pair.manual ? Theme.accent : Theme.textSecondary
                                    rotation: pair.open ? 180 : 0
                                    Behavior on rotation {
                                        RotationAnimator { duration: Theme.motion.base; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
                                    }
                                    Accessible.ignored: true
                                }
                            }
                        }
                        MouseArea {
                            id: hit
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pairs.forceActiveFocus(Qt.MouseFocusReason)
                                panel.select(pair.index)
                            }
                        }
                    }

                    // The open connector grows into the editor (height, ease-out; instant without
                    // motion) and its controls fade in.
                    Item {
                        id: drawer
                        width: parent.width
                        height: pair.open && editorLoader.item ? editorLoader.item.implicitHeight : 0
                        clip: true
                        onHeightChanged: if (pair.open) panel.reveal(pair, connector.height + height)
                        Behavior on height {
                            NumberAnimation { duration: Theme.mix.expand; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                        }
                        Loader {
                            id: editorLoader
                            width: parent.width
                            active: pair.open || drawer.height > 0
                            sourceComponent: editorComponent
                            opacity: pair.open ? 1 : 0
                            Behavior on opacity {
                                OpacityAnimator { duration: Math.max(1, Theme.mix.fade); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                            }
                        }
                    }

                    TrackLine { width: parent.width; row: pair.b }
                }
            }
        }
    }

    Component {
        id: editorComponent
        Column {
            objectName: "mixPairEditor"
            leftPadding: Theme.mix.stemX + Theme.space.md
            rightPadding: Theme.space.sm
            topPadding: Theme.space.sm
            bottomPadding: Theme.space.md
            spacing: Theme.space.md
            readonly property real inner: width - leftPadding - rightPadding
            // Up/Down belong to the pair list; inside the editor they do nothing.
            Keys.onPressed: event => { if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) event.accepted = true }

            // Auto/Manual, and «Restablecer» (back to Auto) beside it while the pair is manual.
            Item {
                width: parent.inner
                height: Math.max(modeSegment.implicitHeight, resetButton.implicitHeight)
                VSegmented {
                    id: modeSegment
                    objectName: "mixModeSegment"
                    anchors.verticalCenter: parent.verticalCenter
                    name: qsTr("Tipo de transición")
                    model: [
                        { value: "auto", label: qsTr("Auto") },
                        { value: "manual", label: qsTr("Manual") }
                    ]
                    current: panel.mode
                    onActivated: value => panel.setMode(value)
                }
                LibraryButton {
                    id: resetButton
                    objectName: "mixResetButton"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: panel.mode === "manual"
                    text: qsTr("Restablecer")
                    onClicked: panel.reset()
                }
            }
            LibraryLabel {
                visible: panel.mode !== "manual"
                width: parent.inner
                text: qsTr("Usa la duración de Mixear de tus ajustes.")
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
                wrapMode: Text.Wrap
            }
            Column {
                visible: panel.mode === "manual"
                width: parent.inner
                spacing: Theme.space.md

                CrossfadeGraph { width: parent.width; seconds: panel.durationS; curve: panel.curve }
                SecondsRow {
                    width: parent.width
                    sliderName: "mixDurationSlider"
                    label: qsTr("Duración del fundido")
                    from: 1
                    to: 12
                    seconds: panel.durationS
                    onEdited: v => panel.durationS = v
                    onCommitted: panel.commit()
                }
                SecondsRow {
                    width: parent.width
                    sliderName: "mixStartSlider"
                    label: qsTr("B entra desde el segundo")
                    from: 0
                    to: 30
                    seconds: panel.startS
                    onEdited: v => panel.startS = v
                    onCommitted: panel.commit()
                }
                VSegmented {
                    objectName: "mixCurveSegment"
                    name: qsTr("Curva")
                    model: [
                        { value: "lineal", label: qsTr("Lineal") },
                        { value: "graves", label: qsTr("Graves") }
                    ]
                    current: panel.curve
                    onActivated: value => { panel.curve = value; panel.commit() }
                }
                LibraryLabel {
                    width: parent.width
                    text: qsTr("Graves: los bajos cambian de canción a mitad del fundido, sin chocar.")
                    color: Theme.textSecondary
                    font.pixelSize: Theme.type.caption
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    // A label, the value in seconds and its slider. `edited` follows the knob; the recipe is
    // saved on release (mouse) or per step (keyboard), not per pixel.
    component SecondsRow: Column {
        id: secondsRow
        property string label
        property string sliderName
        property real from
        property real to
        property real seconds
        signal edited(real value)
        signal committed()
        spacing: Theme.space.xxs
        Item {
            width: parent.width
            height: rowLabel.implicitHeight
            LibraryLabel {
                id: rowLabel
                anchors.left: parent.left
                anchors.right: rowValue.left
                text: secondsRow.label
                font.pixelSize: Theme.type.caption
                Accessible.ignored: true
            }
            LibraryLabel {
                id: rowValue
                anchors.right: parent.right
                text: qsTr("%1 s").arg(Math.round(secondsRow.seconds))
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
                font.features: Theme.tabularFeatures
                Accessible.ignored: true
            }
        }
        VSlider {
            objectName: secondsRow.sliderName
            width: parent.width
            from: secondsRow.from
            to: secondsRow.to
            stepSize: 1
            snapMode: T.Slider.SnapAlways
            value: secondsRow.seconds
            text: qsTr("%1: %2 segundos").arg(secondsRow.label).arg(Math.round(secondsRow.seconds))
            onMoved: {
                secondsRow.edited(value)
                if (!pressed) secondsRow.committed()
            }
            onPressedChanged: if (!pressed) secondsRow.committed()
        }
    }

    // Two shapes that overlap: A (neutral) fades out while B (accent) fades in, over the fade
    // length on a fixed 14 s scale, so a longer fade is a wider overlap. With «Graves» a step line
    // shows the bass handing over at the middle (it fades in and out). Redrawn only when a value
    // changes; the tween is a one-shot NumberAnimation (none without motion).
    component CrossfadeGraph: Item {
        id: graph
        objectName: "mixGraph"
        height: Theme.mix.graphHeight
        Accessible.role: Accessible.Graphic
        property real seconds: 6
        property string curve: "lineal"
        Accessible.name: qsTr("Cruce de %1 s, curva %2").arg(Math.round(seconds))
            .arg(curve === "graves" ? qsTr("Graves") : qsTr("Lineal"))
        property real durationMs: seconds * 1000
        Behavior on durationMs {
            enabled: Theme.mix.graphTween > 0
            NumberAnimation { duration: Theme.mix.graphTween; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
        }
        readonly property real yTop: Theme.space.md
        readonly property real yBottom: height - Theme.stroke.focus
        readonly property real overlap: width * durationMs / Theme.mix.graphSpan
        readonly property real x0: (width - overlap) / 2
        readonly property real x1: x0 + overlap
        readonly property real mid: (x0 + x1) / 2

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.library.clearPaint
                fillColor: Theme.mix.fillA
                PathPolyline { path: [Qt.point(0, graph.yTop), Qt.point(graph.x0, graph.yTop), Qt.point(graph.x1, graph.yBottom), Qt.point(0, graph.yBottom)] }
            }
            ShapePath {
                strokeColor: Theme.library.clearPaint
                fillColor: Theme.mix.fillB
                PathPolyline { path: [Qt.point(graph.x0, graph.yBottom), Qt.point(graph.x1, graph.yTop), Qt.point(graph.width, graph.yTop), Qt.point(graph.width, graph.yBottom)] }
            }
            ShapePath {
                strokeColor: Theme.mix.edgeA
                strokeWidth: Theme.stroke.focus
                fillColor: Theme.library.clearPaint
                PathPolyline { path: [Qt.point(0, graph.yTop), Qt.point(graph.x0, graph.yTop), Qt.point(graph.x1, graph.yBottom)] }
            }
            ShapePath {
                strokeColor: Theme.mix.edgeB
                strokeWidth: Theme.stroke.focus
                fillColor: Theme.library.clearPaint
                PathPolyline { path: [Qt.point(graph.x0, graph.yBottom), Qt.point(graph.x1, graph.yTop), Qt.point(graph.width, graph.yTop)] }
            }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: graph.curve === "graves" ? 1 : 0
            Behavior on opacity {
                OpacityAnimator { duration: Math.max(1, Theme.mix.fade); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeInOut }
            }
            ShapePath {
                strokeColor: Theme.text
                strokeWidth: Theme.stroke.hairline
                fillColor: Theme.library.clearPaint
                PathPolyline { path: [Qt.point(graph.x0, graph.yTop), Qt.point(graph.mid, graph.yTop), Qt.point(graph.mid, graph.yBottom), Qt.point(graph.x1, graph.yBottom)] }
            }
        }
        LibraryLabel {
            x: Theme.space.xs
            text: qsTr("A")
            color: Theme.textSecondary
            font.pixelSize: Theme.type.micro
            font.weight: Theme.type.semibold
            Accessible.ignored: true
        }
        LibraryLabel {
            anchors.right: parent.right
            anchors.rightMargin: Theme.space.xs
            text: qsTr("B")
            color: Theme.accent
            font.pixelSize: Theme.type.micro
            font.weight: Theme.type.semibold
            Accessible.ignored: true
        }
    }

    // One song of the sequence: a dot on the stem, its title and artist.
    component TrackLine: Item {
        property var row: null
        height: Theme.mix.trackRow
        Rectangle {
            x: Theme.mix.stemX - width / 2 + Theme.stroke.hairline / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.space.sm
            height: width
            radius: width / 2
            color: Theme.controlBorder
        }
        Column {
            x: Theme.mix.stemX + Theme.space.md
            width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            LibraryLabel {
                width: parent.width
                text: row ? row.title : ""
                font.weight: Theme.type.medium
                Accessible.ignored: true
            }
            LibraryLabel {
                width: parent.width
                text: row ? row.artist : ""
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
                Accessible.ignored: true
            }
        }
    }
}
