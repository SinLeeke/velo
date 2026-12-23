import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Effects
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import ".."
import "../motion"
import "../glass"

// T3: the search box of the library's top bar, like Spotify. A pill centered in the title strip
// (Library.qml sizes and places it); typing drops the closest matches under it, over whatever
// page is open, without navigating:
//  - Typing asks Rust for suggestions (Library.suggestSearch: 250 ms debounce and cancellation in
//    Tokio, so there is no QML Timer). ↑/↓ move, Enter opens the highlighted row, Enter with no
//    row highlighted emits `submitted` (Library opens the detailed results page), Esc closes the
//    list and a second Esc leaves the field.
//  - A suggested artist, album or playlist emits `navigate`; a song runs the full search for it
//    (so "Mejor resultado" shows it with its play button), as the search page did before T3.
//  - Spotify's completed texts (kind "query") come first; choosing one searches that text.
// Rows arrive already ranked from Rust; here the typed words are only set in bold.
// There is no search history in the backend yet, so an empty focused field shows nothing.
Item {
    id: box
    property alias text: field.text
    readonly property alias field: field
    readonly property alias suggestionPopup: suggestions
    property int suggestIndex: -1
    signal submitted(string query)
    signal navigate(string kind, string itemId, string owner)

    implicitHeight: Theme.searchBox.height

    function kindLabel(k) {
        switch (k) {
        case "track": return qsTr("Canción")
        case "artist": return qsTr("Artista")
        case "album": return qsTr("Álbum")
        case "playlist": return qsTr("Playlist")
        case "query": return qsTr("Búsqueda")
        default: return ""
        }
    }
    // Title as StyledText with the typed words in bold: word starts only, ignoring case and
    // accents. Folding is one code unit per code unit, so positions match the original title.
    readonly property var wordBreak: /[\s\-_.,:;!¡?¿"'’()\[\]{}\/\\&+*#«»“”|<>~=]/
    function fold(text) {
        let out = ""
        for (let i = 0; i < text.length; ++i) out += text[i].normalize("NFD").charAt(0).toLowerCase().charAt(0)
        return out
    }
    function highlight(title, query) {
        const plain = fold(title)
        const marked = []
        for (const word of fold(query).split(wordBreak)) {
            if (word === "") continue
            for (let at = plain.indexOf(word); at >= 0; at = plain.indexOf(word, at + 1))
                if (at === 0 || wordBreak.test(plain[at - 1]))
                    for (let i = at; i < at + word.length; ++i) marked[i] = true
        }
        const escapes = {"&": "&amp;", "<": "&lt;", ">": "&gt;"}
        let out = ""
        for (let i = 0; i < title.length; ++i) {
            if (marked[i] && !marked[i - 1]) out += "<b>"
            out += escapes[title[i]] || title[i]
            if (marked[i] && !marked[i + 1]) out += "</b>"
        }
        return out
    }
    // Ctrl+F / Ctrl+L / «Buscar» of the sidebar: into the field with its text selected.
    function focusField() {
        field.forceActiveFocus(Qt.ShortcutFocusReason)
        if (dismissed) { dismissed = false; resumeSuggestions() }
        field.selectAll()
    }
    function closeSuggestions() {
        dismissed = true
        suggestIndex = -1
        Backend.Library.cancelSearchSuggestions()
    }
    function submit(text) {
        const q = (text === undefined ? field.text : text).trim()
        if (q === "") return
        if (field.text !== q) field.text = q
        closeSuggestions()
        submitted(q)
    }
    function openRow(row) {
        if (row.kind === "query") submit(row.title)
        else if (row.kind === "track") submit(row.subtitle !== "" ? row.title + " " + row.subtitle : row.title)
        else {
            const kind = row.kind, id = row.objectId, owner = kind === "playlist" ? row.subtitle : ""
            closeSuggestions()
            navigate(kind, id, owner)
        }
    }

    // R4 (P3-6): saved state of the suggested songs. Asked from Spotify when a suggestion is
    // hovered or highlighted (Actions.inspectSaved) and kept from the saves made here.
    property var savedSongs: ({})
    function noteSaved(uri, saved) {
        const next = Object.assign({}, savedSongs)
        next[uri] = saved
        savedSongs = next
    }
    Connections {
        target: Backend.Actions
        function onSavedChanged(uri, saved) { if (uri.startsWith("spotify:track:")) box.noteSaved(uri, saved) }
        function onInspectedSavedChanged() {
            const uri = Backend.Actions.inspectedUri
            if (uri.startsWith("spotify:track:") && Backend.Actions.inspectedSaved >= 0)
                box.noteSaved(uri, Backend.Actions.inspectedSaved === 1)
        }
    }

    TrackMenu {
        id: suggestionMenu
        onClosed: if (!field.activeFocus) box.closeSuggestions()
    }

    LibraryField {
        id: field
        objectName: "librarySearchField"
        anchors.fill: parent
        leftPadding: Theme.searchBox.iconInset + Theme.icon.md + Theme.space.sm
        rightPadding: clearButton.visible ? clearButton.width + Theme.space.xs
                    : hint.visible ? hint.width + Theme.space.md : Theme.space.md
        topPadding: 0
        bottomPadding: 0
        verticalAlignment: TextInput.AlignVCenter
        placeholderText: qsTr("¿Qué quieres reproducir?")
        accessibleName: qsTr("Buscar")
        // A search box with a list of suggestions under it: a combobox for Narrator.
        Accessible.role: Accessible.ComboBox
        Accessible.description: box.selectionText || (suggestions.visible ? status.text : qsTr("¿Qué quieres reproducir? Atajo: Ctrl+L"))
        Accessible.editable: true
        // A groove (ButtonBody "field"): its lip keeps it findable (>= 3:1), the ring is the focus.
        background: ButtonBody {
            kind: "field"
            hot: field.hovered || field.activeFocus
            rim: Theme.controlBorder
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: field.activeFocus
                color: Theme.library.clearPaint
                border.color: Theme.focusRing
                border.width: Theme.stroke.focus
            }
            // G5a-2: Liquid Glass rim at rest; swells under the pointer (no press growth: it is a field).
            GlassLens {
                anchors.fill: parent
                radius: parent.radius
                z: -1
                rest: true
                rimLight: 0
                hot: field.hovered && !field.activeFocus
            }
        }
        IconImage {
            x: Theme.searchBox.iconInset
            anchors.verticalCenter: parent.verticalCenter
            source: field.activeFocus ? Qt.resolvedUrl("../../icons/search_fill.svg") : Qt.resolvedUrl("../../icons/search.svg")
            sourceSize: Qt.size(Theme.icon.md, Theme.icon.md)
            color: field.activeFocus ? Theme.text : Theme.textSecondary
        }
        // The shortcut, like Spotify's chip; only at rest and where it fits.
        Rectangle {
            id: hint
            anchors.right: parent.right
            anchors.rightMargin: Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            visible: field.length === 0 && !field.activeFocus && box.width >= Theme.searchBox.hintMinWidth
            width: hintLabel.implicitWidth + 2 * Theme.searchBox.hintPadding
            height: hintLabel.implicitHeight + Theme.searchBox.hintPadding
            radius: Theme.radius.xs
            color: Theme.library.clearPaint
            border.width: Theme.stroke.hairline
            border.color: Theme.hairline
            Accessible.ignored: true
            LibraryLabel {
                id: hintLabel
                anchors.centerIn: parent
                text: qsTr("Ctrl+L")
                color: Theme.textSecondary
                font.pixelSize: Theme.type.caption
            }
        }
        IconButton {
            id: clearButton
            objectName: "searchClearButton"
            anchors.right: parent.right
            anchors.rightMargin: Theme.space.xxs
            anchors.verticalCenter: parent.verticalCenter
            visible: field.length > 0
            focusPolicy: Qt.NoFocus      // Esc clears the list from the keyboard; Tab skips it
            text: qsTr("Borrar búsqueda")
            iconSource: Qt.resolvedUrl("../../icons/close.svg")
            iconSize: Theme.icon.sm
            ink: Theme.textSecondary
            onClicked: {
                field.clear()
                box.closeSuggestions()
                field.forceActiveFocus(Qt.MouseFocusReason)
            }
        }
        onPressed: if (box.dismissed) { box.dismissed = false; box.resumeSuggestions() }
        onTextEdited: {
            box.suggestIndex = -1
            box.dismissed = false
            Backend.Library.suggestSearch(text)
        }
        onActiveFocusChanged: {
            if (!activeFocus) {
                if (!suggestionMenu.visible) box.closeSuggestions()
            } else {
                box.dismissed = false
                Qt.callLater(box.resumeSuggestions)
            }
        }
        Keys.onPressed: event => {
            if (!event.accepted && Nav.isContextMenuKey(event) && box.canChoose
                    && box.suggestIndex >= 0 && box.suggestIndex < box.front.count) {
                const item = box.front.itemAtIndex(box.suggestIndex)
                if (item && !item.isQuery && item.uri !== "") {
                    event.accepted = true
                    item.openMenu(item.width / 2, item.height / 2)
                }
            }
        }
        Keys.onDownPressed: {
            if (box.dismissed && text.trim()) {
                box.dismissed = false
                box.resumeSuggestions()
            }
            if (box.canChoose) box.suggestIndex = Math.min(box.front.count - 1, box.suggestIndex + 1)
        }
        Keys.onUpPressed: if (box.canChoose) box.suggestIndex = Math.max(-1, box.suggestIndex - 1)
        // First Esc closes the list, the second one leaves the field (focus back to the window).
        // The field claims Esc ahead of any window Shortcut while it has the focus.
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
        Keys.onEscapePressed: event => {
            if (box.suggestionsWanted) box.closeSuggestions()
            else field.focus = false
            event.accepted = true
        }
        onAccepted: {
            if (box.canChoose && box.suggestIndex >= 0 && box.suggestIndex < box.front.count)
                box.openRow(box.front.model.get(box.suggestIndex))
            else box.submit()
        }
    }

    property bool dismissed: false
    readonly property string query: field.text.trim()
    onQueryChanged: Qt.callLater(resumeSuggestions)
    readonly property bool suggestionsWanted: field.activeFocus && query !== "" && !dismissed
    readonly property bool awaiting: Backend.Library.searchSuggesting || Backend.Library.searchSuggestionQuery !== query
    property bool firstBatch: true
    property string displayedQuery: ""
    property bool secondFront: false
    readonly property ListView front: secondFront ? second : first
    readonly property ListView back: secondFront ? first : second
    readonly property bool canChoose: suggestionsWanted && !awaiting && displayedQuery === query
    readonly property string selectionText: canChoose && suggestIndex >= 0 && suggestIndex < front.count
        ? qsTr("%1, %2").arg(front.model.get(suggestIndex).title).arg(kindLabel(front.model.get(suggestIndex).kind)) : ""
    onSelectionTextChanged: if (selectionText) field.Accessible.announce(selectionText, Accessible.Polite)
    function resumeSuggestions() {
        if (suggestionsWanted && Backend.Library.searchSuggestionQuery !== query)
            Backend.Library.suggestSearch(query)
    }

    // The bridge publishes query, busy state and model resets separately in one UI turn.
    // Snapshot the completed batch so old rows can fade out without accepting input.
    function syncRows() {
        if (!suggestionsWanted || awaiting) return
        const source = Backend.Library.searchSuggestions
        const rows = []
        for (let i = 0; i < source.count; ++i) {
            const r = source.get(i)
            rows.push({kind: r.kind, objectId: r.objectId, uri: r.uri, title: r.title,
                       subtitle: r.subtitle, imageUrl: r.imageUrl,
                       artistId: r.artistId || "", albumId: r.albumId || "",
                       artistsJson: r.artistsJson || ""})
        }
        // A late thumbnail updates the role on the delegate already on screen.
        if (displayedQuery === query && rows.length === front.model.count
                && rows.every((row, i) => row.uri === front.model.get(i).uri)) {
            rows.forEach((row, i) => front.model.set(i, row))
            return
        }
        const incoming = front.count ? back : front
        incoming.cascade = rows.length > 0 && firstBatch
        incoming.model.clear()
        for (const row of rows) incoming.model.append(row)
        incoming.positionViewAtBeginning()
        secondFront = incoming === second
        displayedQuery = query
        if (suggestIndex >= rows.length) suggestIndex = -1
        if (rows.length) firstBatch = false
    }
    Connections {
        target: Backend.Library.searchSuggestions
        function onCountChanged() { Qt.callLater(box.syncRows) }
        function onModelReset() { Qt.callLater(box.syncRows) }
        function onDataChanged() { Qt.callLater(box.syncRows) }
    }
    Connections {
        target: Backend.Library
        function onSearchSuggestingChanged() { Qt.callLater(box.syncRows) }
        function onSearchSuggestionQueryChanged() { Qt.callLater(box.syncRows) }
    }
    onSuggestionsWantedChanged: {
        if (suggestionsWanted) {
            suggestions.open()
            Qt.callLater(syncRows)
        } else suggestions.close()
    }
    Popup {
        id: suggestions
        // Never narrower than a readable row, whatever the field measures; centred under it.
        width: Math.max(0, Math.min(Math.max(box.width, Theme.searchBox.popupMinWidth),
                                    (box.Window.window ? box.Window.window.width : box.width) - 2 * margins))
        x: Math.round((box.width - width) / 2)
        y: box.height + Theme.space.xs
        margins: Theme.searchBox.popupMargin
        padding: Theme.space.xs
        readonly property real room: box.Window.window
            ? box.Window.window.height - box.mapToItem(null, 0, box.height).y - Theme.space.xs - margins : 0
        property real panelHeight: Math.max(Theme.size.trackRow, box.front.count * Theme.size.trackRow + status.height)
        Behavior on panelHeight { NumberAnimation { duration: Theme.motion.fast; easing.type: Easing.OutCubic } }
        height: Math.max(0, Math.min(room, panelHeight + 2 * padding))
        focus: false
        modal: false
        closePolicy: suggestionMenu.visible ? Popup.NoAutoClose : Popup.CloseOnPressOutsideParent
        transformOrigin: Popup.Top
        enter: null
        property PopupEntrance entrance: PopupEntrance { popup: suggestions; fromScale: Theme.entrance.dialogScale; duration: Theme.motion.base }
        exit: null
        onClosed: {
            if (box.suggestionsWanted) box.closeSuggestions()
            box.suggestIndex = -1
            box.displayedQuery = ""
            first.model.clear()
            second.model.clear()
        }
        // P2-1: lifted off the page like the menus (one RectangularShadow, no layer).
        background: Rectangle {
            color: Theme.surface2
            radius: Theme.radius.lg
            border.width: Theme.stroke.hairline
            border.color: Theme.hairline
            RectangularShadow {
                z: -1
                anchors.fill: parent
                radius: parent.radius
                offset.y: Theme.elevation.popover.offsetY
                blur: Theme.elevation.popover.blur
                spread: Theme.elevation.popover.spread
                color: Theme.library.contextMenuShadow
            }
        }
        contentItem: Item {
            clip: true
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Sugerencias de búsqueda")
            ResultList { id: first }
            ResultList { id: second }
            LibraryLabel {
                id: status
                objectName: "suggestionStatus"
                anchors.bottom: parent.bottom
                width: parent.width
                visible: box.awaiting || box.front.count === 0
                height: visible ? Theme.size.trackRow : 0
                leftPadding: Theme.space.md
                rightPadding: Theme.space.md
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                color: Theme.textSecondary
                text: box.awaiting || box.displayedQuery !== box.query ? qsTr("Buscando…") : Backend.Library.searchSuggestionError
                    || (box.front.count === 0 ? qsTr("Sin coincidencias. Prueba con otro nombre.") : "")
                onTextChanged: if (status.text && box.canChoose && suggestions.visible)
                    field.Accessible.announce(status.text, Accessible.Polite)
            }
        }
    }
    component ResultList: ListView {
        id: suggestionList
        SmoothWheel { parent: suggestionList }
        property bool cascade: false
        readonly property bool inFront: box.front === suggestionList
        objectName: inFront ? "searchSuggestionList" : ""
        width: parent.width
        height: Math.max(0, parent.height - status.height)
        clip: true
        z: inFront ? 1 : 0
        opacity: inFront ? (box.awaiting ? Theme.library.disabledOpacity : 1) : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion.fast } }
        visible: opacity > 0
        enabled: inFront && box.canChoose
        Accessible.ignored: !enabled
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        model: ListModel {}
        currentIndex: inFront ? box.suggestIndex : -1
        highlightMoveDuration: Theme.motion.fast
        highlightMoveVelocity: -1
        highlightResizeDuration: 0
        highlight: Rectangle { radius: Theme.radius.md; color: Theme.surface3 }
        delegate: ItemDelegate {
            id: suggestion
            required property int index
            required property string kind
            required property string objectId
            required property string uri
            required property string title
            required property string subtitle
            required property string imageUrl
            required property string artistId
            required property string albumId
            required property string artistsJson
            function openMenu(x, y) {
                if (isQuery || uri === "") return
                suggestionMenu.openItem(suggestion, x, y, {
                    kind: kind,
                    uri: uri,
                    mediaTitle: title,
                    liked: saved,
                    likedKnown: savedKnown,
                    artistId: artistId,
                    artistsJson: artistsJson,
                    albumId: albumId,
                    playHandler: () => Backend.Library.playContext(uri)
                })
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                enabled: !suggestion.isQuery && suggestion.uri !== ""
                onTapped: point => suggestion.openMenu(point.position.x, point.position.y)
            }
            readonly property bool current: suggestionList.inFront && index === box.suggestIndex
            readonly property bool isSong: kind === "track"
            readonly property bool isQuery: kind === "query"
            readonly property bool saved: isSong && box.savedSongs[uri] === true
            readonly property bool savedKnown: isSong && box.savedSongs[uri] !== undefined
            // Ask once the suggestion is pointed at (mouse or arrows), not for every row.
            readonly property bool pointed: current || hovered
            onPointedChanged: if (pointed && isSong && box.savedSongs[uri] === undefined) Backend.Actions.inspectSaved(uri)
            width: suggestionList.width
            height: Theme.size.trackRow
            padding: Theme.space.sm
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            Accessible.role: Accessible.ListItem
            Accessible.name: qsTr("%1, %2").arg(title).arg(box.kindLabel(kind))
            Accessible.selected: current
            Accessible.description: isQuery ? qsTr("Buscar este texto")
                : isSong ? qsTr("Ver resultados de esta canción") : qsTr("Abrir %1").arg(box.kindLabel(kind))
            Accessible.onPressAction: if (suggestionList.enabled) box.openRow(suggestion)
            SequentialAnimation {
                id: reveal
                PauseAnimation { duration: Math.min(suggestion.index, 4) * Theme.entrance.stagger / 2 }
                NumberAnimation { target: suggestion; property: "opacity"; to: 1; duration: Theme.motion.fast; easing.type: Easing.OutCubic }
            }
            Component.onCompleted: if (suggestionList.cascade && Theme.motion.fast) { opacity = 0; reveal.start() }
            background: Rectangle {
                radius: Theme.radius.md
                color: !suggestion.current && suggestion.hovered ? Theme.surface3 : Theme.library.clearPaint
            }
            contentItem: Row {
                spacing: Theme.space.md
                LibraryArtwork {
                    id: artwork
                    width: Theme.size.trackRow - 2 * Theme.space.sm
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    source: suggestion.imageUrl
                    portrait: suggestion.kind === "artist"
                    fallback: suggestion.isQuery ? Qt.resolvedUrl("../../icons/search.svg")
                            : suggestion.kind === "artist" ? Qt.resolvedUrl("../../icons/person.svg")
                            : suggestion.kind === "track" ? Qt.resolvedUrl("../../icons/music_note.svg") : Qt.resolvedUrl("../../icons/library_music.svg")
                    // Same hover play disc as the sidebar rows: plays the song or the context.
                    HoverPlayButton {
                        objectName: "suggestionHoverPlay"
                        anchors.centerIn: parent
                        size: "sm"
                        implicitWidth: Theme.g3.playRow
                        iconSize: Theme.g3.playRowIcon
                        uri: suggestion.isQuery ? "" : suggestion.uri
                        name: suggestion.title
                        shown: suggestion.hovered || suggestion.current
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, suggestion.availableWidth - artwork.width - parent.spacing
                           - (chevron.visible ? chevron.width + parent.spacing : 0)
                           - (addButton.visible ? addButton.width + parent.spacing : 0))
                    spacing: Theme.space.xxs
                    LibraryLabel {
                        objectName: "suggestionTitle"
                        width: parent.width
                        textFormat: Text.StyledText
                        text: box.highlight(suggestion.title, box.displayedQuery)
                        font.weight: Theme.type.medium
                        Accessible.name: suggestion.title
                    }
                    LibraryLabel {
                        objectName: "suggestionSubtitle"
                        width: parent.width
                        visible: !suggestion.isQuery
                        text: suggestion.subtitle !== "" ? qsTr("%1 · %2").arg(box.kindLabel(suggestion.kind)).arg(suggestion.subtitle) : box.kindLabel(suggestion.kind)
                        color: Theme.textSecondary
                        font.pixelSize: Theme.type.caption
                    }
                }
                // P3-6: the heart of the rows, with its state: saves or removes the song
                // and pops when it is saved.
                IconButton {
                    id: addButton
                    objectName: "suggestionSaveButton"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: suggestion.isSong
                    focusPolicy: Qt.NoFocus
                    enabled: suggestion.savedKnown
                    Accessible.checkable: true
                    text: !suggestion.savedKnown ? qsTr("Comprobando Tus me gusta…") : suggestion.saved ? qsTr("Quitar de Tus me gusta") : qsTr("Guardar en Tus me gusta")
                    iconSource: suggestion.saved ? Qt.resolvedUrl("../../icons/favorite_fill.svg") : Qt.resolvedUrl("../../icons/favorite.svg")
                    iconSize: Theme.icon.sm
                    ink: Theme.textSecondary
                    active: suggestion.saved
                    activeFill: Theme.library.clearPaint
                    activeInk: Theme.accent
                    onClicked: Backend.Actions.setSaved(suggestion.uri, !suggestion.saved)
                    Connections {
                        target: Backend.Actions
                        function onSavedChanged(uri, saved) { if (saved && uri === suggestion.uri) addButton.pop() }
                    }
                }
                IconImage {
                    id: chevron
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !suggestion.isQuery
                    source: Qt.resolvedUrl("../../icons/chevron_right.svg")
                    sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                    color: Theme.textSecondary
                    Accessible.ignored: true
                }
            }
            onClicked: box.openRow(suggestion)
        }
    }
}
