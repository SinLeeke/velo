import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Velo.Backend as Backend
import "../../theme"
import "../library"
import "../controls"
import ".."
import "recipes.js" as Recipes

FocusScope {
    id: panel
    objectName: "mixEditor"
    property bool opened: false
    property string playlistId: ""
    property var songA: ({})
    property var songB: ({})
    property var dataA: ({})
    property var dataB: ({})
    property var draft: Recipes.preset("auto")
    // What the engine will really do with the pair in Auto, with its points and its reason.
    property var autoPlan: Recipes.preset("auto")
    readonly property bool automatic: draft.mode === "auto"
    readonly property var shown: automatic ? autoPlan : draft
    property string expanded: ""
    signal dismissed()
    readonly property bool canPreview: typeof Backend.Player.previewTransition === "function"
        && typeof Backend.Player.stopPreview === "function"
    readonly property bool previewing: canPreview && Backend.Player.transitionPreviewing === true
    readonly property bool tempoWarning: dataA.bpm > 0 && dataB.bpm > 0 && Math.abs(dataA.bpm / dataB.bpm - 1) > 0.08
    width: Math.min(parent.width, Theme.m3c.panelWidth)
    height: parent.height
    x: parent.width - width
    property real slide: opened || !Theme.p5b.move ? 0 : width
    transform: Translate { x: panel.slide }
    Behavior on slide {
        enabled: Theme.p5b.move
        SpringAnimation { spring: 4.5; damping: 0.82; epsilon: 0.4 }
    }
    opacity: opened ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.mix.fade } }
    visible: opened || opacity > 0
    enabled: opened
    function editPair(list, a, b) {
        stopListening()
        playlistId = list; songA = a; songB = b
        draft = JSON.parse(Backend.Player.transitionJson(list,a.uri,b.uri))
        dataA = JSON.parse(Backend.Player.analysisJson(a.uri))
        dataB = JSON.parse(Backend.Player.analysisJson(b.uri))
        refreshAuto()
        expanded = ""; scroll.contentY = 0; presets.contentX = 0
        opened = true; save.forceActiveFocus(Qt.TabFocusReason)
    }
    function refreshAuto() {
        autoPlan = JSON.parse(Backend.Player.autoPlanJson(songA.uri, songA.durationMs || 0,
                                                          songB.uri, songB.durationMs || 0))
    }
    function clock(ms) {
        const s = Math.floor(ms/1000)
        return Math.floor(s/60) + ":" + String(s%60).padStart(2,"0")
    }
    function seconds(ms) { return qsTr("%1 s").arg((Math.round(ms/100)/10).toLocaleString(Qt.locale(),"f",ms%1000 < 50 || ms%1000 >= 950 ? 0 : 1)) }
    function stopListening() { if (previewing) Backend.Player.stopPreview() }
    Component.onDestruction: stopListening()
    function close() {
        if (!opened) return
        stopListening(); opened = false
        dismissed()
    }
    function change(field, value) {
        stopListening()
        // Editing Auto starts from what it was going to do.
        const updated = Object.assign({},shown,{mode:"manual",preset:"custom"})
        delete updated.reason
        // A longer or shorter crossfade still ends where it did.
        if (field === "durationMs" && updated.startAMs > 0)
            updated.startAMs = Math.max(1,updated.startAMs + updated.durationMs - value)
        updated[field] = value
        updated.curve = updated.eq === "bass_swap_center" ? "graves" : "lineal"
        draft = updated
    }
    function saveDraft() {
        Backend.Player.setTransitionJson(playlistId,songA.uri,songB.uri,JSON.stringify(draft))
        close()
    }
    Connections {
        target: Backend.Player
        function onAnalysisReady(uri) {
            if (!panel.opened) return
            if (uri === panel.songA.uri) panel.dataA = JSON.parse(Backend.Player.analysisJson(uri))
            if (uri === panel.songB.uri) panel.dataB = JSON.parse(Backend.Player.analysisJson(uri))
            if (uri === panel.songA.uri || uri === panel.songB.uri) panel.refreshAuto()
        }
    }
    Keys.onEscapePressed: close()
    Rectangle { anchors.fill: parent; color: Theme.surface1 }
    Rectangle { height: parent.height; width: 1; color: Theme.controlBorder }
    // Stop pointer events from passing through the sheet into the list on narrow windows.
    MouseArea { anchors.fill: parent; onWheel: event => event.accepted = true }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.space.lg
        spacing: Theme.space.md
        RowLayout {
            Layout.fillWidth: true
            LibraryLabel {
                Layout.fillWidth: true
                text: qsTr("Editar transición")
                font.pixelSize: Theme.type.heading; font.weight: Theme.type.bold
                Accessible.role: Accessible.Heading
            }
            LibraryButton {
                id: save; objectName: "mixSave"
                text: qsTr("Guardar"); primary: true
                KeyNavigation.backtab: reset
                onClicked: panel.saveDraft()
            }
            IconButton {
                text: qsTr("Cerrar editor"); iconSource: Qt.resolvedUrl("../../icons/close.svg")
                onClicked: panel.close()
            }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.hairline }
        Flickable {
            id: scroll
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; contentWidth: width; contentHeight: body.height
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: LibraryScrollBar {}
            function reveal(item) {
                const y = item.mapToItem(body,0,0).y
                if (y < contentY) contentY = y
                else if (y+item.height > contentY+height) contentY = y+item.height-height
            }
            Column {
                id: body
                width: scroll.width - Theme.space.sm
                spacing: Theme.space.md
                SongLine { song: panel.songA; analysis: panel.dataA; outgoing: true }
                Item {
                    width: parent.width; height: Theme.px(124)
                    MixGraph {
                        anchors.fill: parent
                        recipe: panel.shown; dataA: panel.dataA; dataB: panel.dataB
                        lengthA: panel.songA.durationMs || 0; lengthB: panel.songB.durationMs || 0
                    }
                    LibraryButton {
                        objectName: "mixPreview"; variant: "secondary"; size: "sm"
                        anchors.centerIn: parent; visible: panel.canPreview
                        text: panel.previewing ? qsTr("■  Detener") : qsTr("Escuchar")
                        iconSource: panel.previewing ? "" : Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                        onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                        onClicked: if (panel.previewing) panel.stopListening()
                                   else Backend.Player.previewTransition(panel.playlistId,panel.songA.uri,panel.songB.uri,JSON.stringify(panel.draft))
                    }
                }
                SongLine { song: panel.songB; analysis: panel.dataB }
                Column {
                    width: parent.width; spacing: 1
                    visible: panel.automatic
                    LibraryLabel {
                        objectName: "mixAutoReason"
                        width: parent.width; wrapMode: Text.WordWrap
                        text: panel.autoPlan.reason || ""
                        font.weight: Theme.type.semibold
                    }
                    LibraryLabel {
                        objectName: "mixAutoPoints"
                        width: parent.width; wrapMode: Text.WordWrap
                        text: {
                            const plan = panel.autoPlan
                            const out = plan.startAMs > 0 ? plan.startAMs : (panel.songA.durationMs || 0) - plan.durationMs
                            const parts = [qsTr("A sale en %1").arg(panel.clock(Math.max(0,out))),
                                           qsTr("B entra desde %1").arg(panel.clock(plan.startBMs)),
                                           panel.seconds(plan.durationMs)]
                            if (plan.beatSync) parts.push(qsTr("ritmos sincronizados"))
                            return parts.join(" · ")
                        }
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption; font.features: Theme.tabularFeatures
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.hairline }
                Flickable {
                    id: presets
                    width: parent.width; height: presetRow.height
                    clip: true; contentWidth: presetRow.width; contentHeight: height
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: presetRow; spacing: Theme.space.xs
                        Repeater {
                            model: Recipes.choices.preset
                            LibraryChip {
                                required property var modelData
                                objectName: "preset_" + modelData[0]
                                text: modelData[1]; selected: panel.draft.preset === modelData[0]
                                leftPadding: Theme.space.md; rightPadding: Theme.space.md
                                Keys.onReturnPressed: clicked()
                                Keys.onEnterPressed: clicked()
                                onActiveFocusChanged: if (activeFocus) {
                                    scroll.reveal(this)
                                    presets.contentX = Math.max(0,Math.min(x,Math.max(0,presets.contentWidth-presets.width)))
                                }
                                onClicked: { panel.stopListening(); panel.draft = Recipes.preset(modelData[0]) }
                            }
                        }
                    }
                }
                Column {
                    width: parent.width
                    Repeater {
                        model: [["volume",qsTr("Volumen"),Theme.m3c.volume],["eq",qsTr("Ecualizador"),Theme.m3c.eq],
                            ["filter",qsTr("Filtro"),Theme.m3c.filter],["effect",qsTr("Efectos"),Theme.textSecondary],
                            ["loop",qsTr("Looping"),Theme.m3c.loopInk]]
                        Column {
                            id: section
                            required property var modelData
                            readonly property string field: modelData[0]
                            width: parent.width
                            LibraryButton {
                                objectName: "section_" + section.field
                                width: parent.width; height: Theme.px(42)
                                text: section.modelData[1]
                                Accessible.name: text + ", " + Recipes.label(section.field,panel.shown[section.field])
                                Accessible.description: panel.expanded === section.field ? qsTr("Expandida") : qsTr("Contraída")
                                onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                onClicked: panel.expanded = panel.expanded === section.field ? "" : section.field
                                background: Rectangle {
                                    color: parent.hovered ? Theme.surface2 : Theme.surface1
                                    radius: Theme.radius.sm
                                    border.width: parent.visualFocus ? 2 : 0; border.color: Theme.focusRing
                                }
                                contentItem: RowLayout {
                                    spacing: Theme.space.sm
                                    Rectangle { width: 3; height: Theme.px(17); radius: 1; color: section.modelData[2] }
                                    LibraryLabel { text: section.modelData[1]; font.weight: Theme.type.semibold }
                                    LibraryLabel {
                                        Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                                        text: Recipes.label(section.field,panel.shown[section.field]); color: Theme.textSecondary
                                        font.pixelSize: Theme.type.caption
                                    }
                                    LibraryLabel { text: panel.expanded === section.field ? "−" : "+"; color: Theme.textSecondary }
                                }
                            }
                            Repeater {
                                model: panel.expanded === section.field ? Recipes.choices[section.field] : []
                                LibraryButton {
                                    required property var modelData
                                    objectName: "option_" + section.field + "_" + modelData[0]
                                    width: parent.width
                                    text: modelData[1]
                                    readonly property bool chosen: panel.shown[section.field] === modelData[0]
                                    Accessible.checkable: true; Accessible.checked: chosen
                                    onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                                    contentItem: LibraryLabel {
                                        text: (parent.chosen ? "✓  " : "    ") + parent.text
                                        color: parent.chosen ? Theme.accent : Theme.text
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    onClicked: panel.change(section.field,modelData[0])
                                }
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.hairline }
                        }
                    }
                }
                RowLayout {
                    width: parent.width
                    LibraryLabel { Layout.fillWidth: true; text: qsTr("Sincronización de ritmos") }
                    VToggle {
                        objectName: "mixBeatSync"; text: qsTr("Sincronización de ritmos")
                        checked: panel.shown.beatSync
                        onToggled: panel.change("beatSync",checked)
                        Keys.onReturnPressed: panel.change("beatSync",!checked)
                        Keys.onEnterPressed: panel.change("beatSync",!checked)
                        onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                    }
                }
                SecondsRow { field: "durationMs"; label: qsTr("Duración"); minimum: 1; maximum: 12 }
                SecondsRow { field: "startBMs"; label: qsTr("Entrada de B"); minimum: 0; maximum: 30 }
                LibraryButton {
                    id: reset; objectName: "mixReset"; text: qsTr("Restablecer")
                    KeyNavigation.tab: save
                    onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
                    onClicked: { Backend.Player.clearTransition(panel.playlistId,panel.songA.uri,panel.songB.uri); panel.close() }
                }
            }
        }
    }
    component SecondsRow: Column {
        id: seconds
        required property string field
        required property string label
        required property int minimum
        required property int maximum
        width: parent.width
        RowLayout {
            width: parent.width
            LibraryLabel { Layout.fillWidth: true; text: seconds.label }
            LibraryLabel { text: panel.seconds(panel.shown[seconds.field]); font.features: Theme.tabularFeatures }
        }
        VSlider {
            objectName: seconds.field
            width: parent.width
            from: seconds.minimum; to: seconds.maximum; stepSize: 1
            value: panel.shown[seconds.field]/1000
            text: seconds.label
            onMoved: panel.change(seconds.field, Math.round(value*1000))
            onActiveFocusChanged: if (activeFocus) scroll.reveal(this)
        }
    }
    component SongLine: RowLayout {
        id: line
        required property var song
        required property var analysis
        property bool outgoing: false
        width: parent.width; spacing: Theme.space.md
        MixCover { implicitWidth: Theme.px(46); implicitHeight: implicitWidth; source: line.song.imageUrl || "" }
        Column {
            Layout.fillWidth: true; spacing: 1
            LibraryLabel {
                width: parent.width; text: line.outgoing ? qsTr("A · Sale") : qsTr("B · Entra")
                color: Theme.textSecondary; font.pixelSize: Theme.type.caption
            }
            LibraryLabel { width: parent.width; text: line.song.title || ""; font.weight: Theme.type.bold }
            LibraryLabel { width: parent.width; text: line.song.artist || ""; font.pixelSize: Theme.type.caption; color: Theme.textSecondary }
        }
        LibraryLabel {
            text: (line.outgoing && panel.tempoWarning ? "⚠ " : "") + (line.analysis.bpm || "—") + " BPM"
            color: line.outgoing && panel.tempoWarning ? Theme.m3c.eq : Theme.textSecondary
            font.pixelSize: Theme.type.caption; font.features: Theme.tabularFeatures
            Accessible.description: line.outgoing && panel.tempoWarning ? qsTr("La diferencia de tempo supera el 8 %") : ""
        }
        CamelotBadge { tone: line.analysis.camelotKey || "" }
    }
}
