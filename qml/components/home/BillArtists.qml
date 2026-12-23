import QtQuick
import QtQuick.Templates as T
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../library"
import "../flight"

// «Tus artistas más escuchados» as the bill of a festival: names set by rank at the left, and at the
// right the artists themselves stepping out of the dark (shaders/portrait.frag), each under the light
// of its own photo. The name or the portrait pointed at takes the light and steps forward; it keeps it
// until another is pointed at, so its play disc can be reached. A click opens the artist.
Item {
    id: bill
    property var people: []                 // [{ objectId, name, imageUrl, uri }]
    property real inset: Theme.stage.left   // where the page's text begins; the scene runs from edge to edge
    property real tail: Theme.stage.right
    property real place: 0                  // its place in the window, px from the window's top
    property real tall: 680                 // the window's height
    property bool effectsAllowed: true
    signal opened(string artistId)
    signal focused(Item piece)

    readonly property int count: Math.min(people.length, Theme.bill.people)
    readonly property real textWidth: Math.max(0, width - inset - tail)
    readonly property real side: Math.min(height * 0.98, textWidth * 0.52)
    readonly property real namesWidth: count > 1 ? textWidth * Theme.bill.namesShare : textWidth * 0.66
    readonly property real middle: width - tail - side * (count > 2 ? 0.64 : 0.52)
    readonly property bool near: place < tall + Theme.bill.near && place + height > -Theme.bill.near
    readonly property bool seen: place < tall && place + height > 0
    property int lit: 0
    readonly property int litIndex: Math.max(0, Math.min(count - 1, lit))
    readonly property var star: count > 0 ? people[litIndex] : null
    onCountChanged: if (lit >= count) lit = 0
    readonly property bool stirring: entry.running || (seen && Math.abs(look - lookTo) > 0.01)

    implicitHeight: Math.max(Theme.bill.posterMin, Math.min(Theme.bill.posterMax, tall * Theme.bill.posterShare))
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Tus artistas más escuchados")

    // ---- once, when it comes into view: the lamp goes on, they walk in, the names are set line by line.
    property bool arrived: false
    property real entrance: arrived ? 1 : 0
    readonly property bool due: count > 0 && place < tall * Theme.bill.seenAt
    onDueChanged: arrive()
    Component.onCompleted: arrive()
    function arrive() {
        if (!due || arrived) return
        arrived = true
        if (effectsAllowed && Theme.bill.enter > 0) entry.restart()
    }
    onEffectsAllowedChanged: if (!effectsAllowed && entry.running) entry.complete()
    NumberAnimation { id: entry; target: bill; property: "entrance"; from: 0; to: 1; duration: Math.max(1, Theme.bill.enter) }
    // The part of the entrance that belongs to one thing, eased.
    function part(from, span) {
        const t = Math.max(0, Math.min(1, (entrance - from) / span))
        return 1 - Math.pow(1 - t, 4)
    }

    // ---- the light turns to a name after a breath on it, so crossing others on the way changes nothing.
    property int wanted: -1
    function point(index) { wanted = index; if (index >= 0 && index !== lit) dwell.restart(); else dwell.stop() }
    Timer { id: dwell; interval: Theme.bill.dwell; onTriggered: if (bill.wanted >= 0) bill.lit = bill.wanted }

    HoverHandler { id: pointer; enabled: bill.effectsAllowed }
    readonly property real lookTo: pointer.hovered ? Math.round(Math.max(-1, Math.min(1, 2 * pointer.point.position.x / Math.max(1, width) - 1)) * 50) / 50 : 0
    property real look: lookTo
    Behavior on look { enabled: bill.effectsAllowed; SpringAnimation { spring: Theme.bill.lookSpring.spring; damping: Theme.bill.lookSpring.damping; epsilon: 0.004 } }

    function play(index, piece) {
        const who = people[index]
        if (!who) return
        if (Backend.Player.contextUri === who.uri) { Backend.Player.playPause(); return }
        if (piece && who.imageUrl) SongFlight.launch(piece, who.imageUrl, who.uri, true)
        Backend.Library.playContext(who.uri)
    }
    function openMenu(index, piece, x, y) {
        const who = people[index]
        if (!who) return
        menu.active = true
        menu.item.openItem(piece, x, y, { kind: "artist", uri: who.uri, artistId: who.objectId, mediaTitle: who.name })
    }
    Loader { id: menu; active: false; sourceComponent: TrackMenu { objectName: "billArtistMenu" } }

    // ---- the artists
    Repeater {
        model: bill.count
        delegate: Item {
            id: figure
            required property int index
            readonly property var who: bill.people[index]
            readonly property var place: index < Theme.bill.group.length ? Theme.bill.group[index] : { x: 0.10, size: 0.70, back: 0.05 }
            readonly property bool inGroup: index < Theme.bill.group.length
            readonly property bool chosen: bill.litIndex === index
            property real light: chosen ? 1 : 0
            Behavior on light { enabled: bill.effectsAllowed; SpringAnimation { spring: Theme.bill.stepSpring.spring; damping: Theme.bill.stepSpring.damping; epsilon: 0.002 } }
            readonly property real glow: Math.max(0, Math.min(1, light))
            readonly property real walk: bill.part(inGroup ? 0.05 + 0.07 * (Theme.bill.group.length - index) * (index > 0 ? 1 : 0.4) : 0, 0.55)
            // The others make room for the one in front.
            readonly property real leader: bill.litIndex < Theme.bill.group.length ? Theme.bill.group[bill.litIndex].x : 0
            property real aside: chosen || !inGroup ? 0 : (place.x < leader ? -1 : 1) * 0.07
            Behavior on aside { enabled: bill.effectsAllowed; SpringAnimation { spring: Theme.bill.stepSpring.spring; damping: Theme.bill.stepSpring.damping; epsilon: 0.002 } }
            readonly property real grown: place.size * (index === 0 ? 0.86 : 1) + ((1.0 - place.size * (index === 0 ? 0.86 : 1)) * light)
            readonly property real rest: (place.x * (1 - 0.74 * light) + aside) * bill.side
            width: bill.side
            height: bill.side
            x: bill.middle - width / 2 + rest - bill.look * Theme.bill.parallax * (0.25 + 0.75 * grown) * (0.6 + 0.4 * light)
            y: bill.height - height - place.back * bill.side * (1 - light) + (1 - walk) * Theme.px(44)
            z: Math.round(light * 100) + (inGroup ? 10 - index : 0)
            scale: grown * (0.94 + 0.06 * walk)
            transformOrigin: Item.Bottom
            visible: bill.near && opacity > 0.01 && (inGroup || light > 0.01)
            opacity: walk * (inGroup ? 1 : Math.min(1, glow * 1.4))
            property bool wanted: false
            readonly property bool load: bill.near && (inGroup || chosen)
            onLoadChanged: if (load) wanted = true
            Component.onCompleted: if (load) wanted = true
            Image {
                id: photo
                readonly property int decode: Math.ceil(bill.side * Math.max(1, Screen.devicePixelRatio) / 64) * 64
                visible: false
                source: figure.wanted && figure.who ? figure.who.imageUrl : ""
                sourceSize: Qt.size(decode, decode)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                mipmap: true
                smooth: true
            }
            ShaderEffect {
                // The room its light needs, only while it has light.
                readonly property real around: Math.round(figure.width * (figure.glow > 0.004 ? 0.62 : 0.02))
                x: -around
                readonly property real over: Math.round(figure.width * (figure.glow > 0.004 ? 0.50 : 0.02))
                y: -over
                width: figure.width + 2 * around
                height: figure.height + over + Math.round(figure.width * 0.06)
                property var source: photo
                property size itemSize: Qt.size(width, height)
                property vector4d art: Qt.vector4d(-x, -y, figure.width, figure.height)
                property real lit: figure.glow
                property real pulse: figure.chosen && bill.seen && Theme.v6.live ? Theme.v6.bass : 0
                property real hasArt: photo.status === Image.Ready ? 1 : 0
                property real dark: Theme.dark ? 1 : 0
                property real lod: Math.max(0, Math.log2(Math.max(8, photo.implicitWidth) / 8))
                property real beams: Theme.highContrast ? 0 : 1
                property real seed: figure.index * 0.37
                property color lightA: Theme.light.a
                property color lightB: Theme.light.b
                fragmentShader: Qt.resolvedUrl("shaders/portrait.frag.qsb")
            }
        }
    }
    // The portraits answer too. By their places at rest, so nobody slips from under the pointer.
    MouseArea {
        id: stand
        z: 250
        x: bill.inset + bill.namesWidth * 0.86
        y: 0
        width: bill.width - x
        height: bill.height
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: at >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        property int at: -1
        function under(x, y) {
            const px = (stand.x + x - bill.middle) / Math.max(1, bill.side), py = (bill.height - y) / Math.max(1, bill.side)
            // The one in the light first, where it stands now.
            const g = Theme.bill.group, lit = bill.litIndex < g.length ? g[bill.litIndex].x * 0.26 : 0.03
            if (Math.abs(px - lit) < 0.36 && py < 0.98) return bill.litIndex
            let best = -1, far = 0.34
            for (let i = 0; i < Math.min(bill.count, g.length); ++i) {
                const d = Math.abs(px - g[i].x)
                if (d < far && py < g[i].size * 0.98) { far = d; best = i }
            }
            return best
        }
        onPositionChanged: mouse => { at = under(mouse.x, mouse.y); if (at >= 0) bill.point(at) }
        onExited: { at = -1; bill.point(-1) }
        onClicked: mouse => {
            const index = under(mouse.x, mouse.y)
            if (index < 0) return
            const name = bill.named[index]
            if (name) name.forceActiveFocus(Qt.MouseFocusReason)      // the keyboard goes on from here
            if (mouse.button === Qt.RightButton) { bill.lit = index; bill.openMenu(index, stand, mouse.x, mouse.y) }
            else if (index !== bill.litIndex) bill.lit = index
            else bill.opened(bill.people[index].objectId)
        }
    }

    // ---- the names
    // Between the names and whoever stands behind them.
    Rectangle {
        width: bill.inset + bill.namesWidth * 1.02
        height: bill.height
        z: 200
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(Theme.bg, 0) }
            GradientStop { position: 0.30; color: Qt.alpha(Theme.bg, Theme.dark ? 0.62 : 0.74) }
            GradientStop { position: 0.62; color: Qt.alpha(Theme.bg, Theme.dark ? 0.58 : 0.66) }
            GradientStop { position: 1; color: Qt.alpha(Theme.bg, 0) }
        }
        opacity: Theme.highContrast ? 1 : 0.9
        visible: bill.near && bill.count > 1
    }
    FontMetrics { id: measure; font.family: Theme.family; font.pixelSize: 100; font.weight: Font.Black; font.letterSpacing: -4 }
    // The first name as large as it fits, in one line or broken in two, whichever shouts louder. The
    // others keep their size: it takes only the height they leave.
    readonly property var headline: {
        const name = count > 0 ? people[0].name : "", wide = namesWidth - Theme.px(30), tallest = Math.min(Theme.bill.headline, height * 0.36)
        const spare = height - lower.implicitHeight - 2 * names.spacing
        const one = Math.min(tallest, spare / 1.1, 100 * wide / Math.max(1, measure.advanceWidth(name) * 1.02))
        let best = { text: name, size: one, low: false }
        const words = name.split(" ")
        for (let i = 1; i < words.length; ++i) {
            const a = words.slice(0, i).join(" "), b = words.slice(i).join(" ")
            const size = Math.min(tallest * 0.74, spare / 2.2, 100 * wide / Math.max(1, Math.max(measure.advanceWidth(a), measure.advanceWidth(b)) * 1.02))
            if (size > best.size * 1.12) best = { text: a + "\n" + b, size: size, low: measure.advanceWidth(b) >= measure.advanceWidth(a) }
        }
        return { text: best.text, low: best.low, size: Math.floor(Math.max(Theme.px(34), best.size)) }
    }
    property var named: ({})
    function step(from, by) {
        const next = Math.max(0, Math.min(count - 1, from + by)), item = named[next]
        if (item) item.forceActiveFocus(Qt.TabFocusReason)
    }

    component Name: T.AbstractButton {
        id: name
        required property int index
        property real size: Theme.type.title
        property string shown: bill.people[index] ? bill.people[index].name : ""
        property real room: bill.namesWidth
        readonly property bool chosen: bill.litIndex === index
        objectName: "billArtist" + index
        width: Math.min(room, words.implicitWidth + rank.width + Theme.px(4))
        height: Math.max(Theme.px(32), words.implicitHeight)
        hoverEnabled: true
        // One Tab stop: who has the light; the arrows walk the bill.
        focusPolicy: chosen ? Qt.TabFocus : Qt.ClickFocus
        text: bill.people[index] ? bill.people[index].name : ""
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("%1, número %2 de tus artistas").arg(text).arg(index + 1)
        Accessible.description: qsTr("Abrir artista")
        Component.onCompleted: { bill.named[index] = name }
        onHoveredChanged: if (hovered) bill.point(index); else if (bill.wanted === index) bill.point(-1)
        onActiveFocusChanged: if (activeFocus) { bill.lit = index; if (visualFocus) bill.focused(bill) }
        onClicked: bill.opened(bill.people[index].objectId)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onLeftPressed: bill.step(index, -1)
        Keys.onRightPressed: bill.step(index, 1)
        Keys.onUpPressed: bill.step(index, -1)
        Keys.onDownPressed: bill.step(index, 1)
        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onPressed: event => { if (Nav.isContextMenuKey(event)) { bill.openMenu(index, name, width / 2, height); event.accepted = true } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => { bill.lit = name.index; bill.openMenu(name.index, name, point.position.x, point.position.y) } }
        property real shift: hovered || visualFocus ? Theme.px(6) : 0
        Behavior on shift { enabled: bill.effectsAllowed; SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: 0.1 } }
        contentItem: Item {
            Text {
                id: words
                x: name.shift
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, name.room - rank.width - Theme.px(4))
                text: name.shown
                textFormat: Text.PlainText
                color: name.chosen || name.hovered ? Theme.text : Theme.textSecondary
                elide: Text.ElideRight
                maximumLineCount: 2
                font.family: Theme.family
                font.pixelSize: name.size
                font.weight: name.size > Theme.px(24) ? Font.Black : Font.ExtraBold
                font.letterSpacing: -name.size * (name.size > Theme.px(24) ? 0.04 : 0.02)
                lineHeight: 0.86
                renderType: name.size > Theme.px(40) ? Text.CurveRendering : Text.QtRendering
                Behavior on color { enabled: bill.effectsAllowed; ColorAnimation { duration: Theme.motion.fast } }
            }
            Text {
                id: rank
                x: words.x + words.width + Theme.px(5)
                y: words.y + words.font.pixelSize * 0.16 + (name.index === 0 && bill.headline.low ? words.height / 2 : 0)
                text: name.index + 1
                color: name.chosen ? Theme.accent : Theme.textTertiary
                font.family: Theme.family
                font.pixelSize: Math.max(Theme.type.micro, Math.min(Theme.px(20), name.size * 0.30))
                font.weight: Font.Bold
                font.features: Theme.tabularFeatures
                Accessible.ignored: true
            }
        }
        background: Rectangle {
            x: -Theme.px(8) + name.shift
            width: parent.width + Theme.px(16)
            visible: name.visualFocus
            radius: Theme.radius.md
            color: Theme.library.clearPaint
            border.width: Theme.stroke.focus
            border.color: Theme.focusRing
        }
    }

    Column {
        id: names
        z: 300
        x: bill.inset
        anchors.verticalCenter: parent.verticalCenter
        width: bill.namesWidth
        spacing: Math.round(bill.height * 0.028)
        Name {
            id: first
            index: 0
            visible: bill.count > 0
            size: bill.headline.size
            shown: bill.headline.text
            opacity: bill.part(0.10, 0.45)
            transform: Translate { y: (1 - first.opacity) * Theme.px(40) }
        }
        Column {
            id: lower
            width: parent.width
            spacing: names.spacing
            Repeater {
                model: Theme.bill.tiers
                delegate: Flow {
                    id: tier
                    required property int index
                    required property var modelData
                    readonly property real size: Math.round(Math.max(Theme.type.body, bill.height * modelData.size))
                    visible: bill.count > modelData.from
                    width: names.width
                    spacing: Math.round(size * 0.55)
                    opacity: bill.part(0.22 + 0.09 * index, 0.45)
                    transform: Translate { y: (1 - tier.opacity) * Theme.px(28) }
                    Repeater {
                        model: Math.max(0, Math.min(bill.count, tier.modelData.to) - tier.modelData.from)
                        delegate: Name {
                            id: other
                            required property int modelData
                            index: tier.modelData.from + modelData
                            size: tier.size
                        }
                    }
                }
            }
        }
    }

    // ---- who has the light, and its music
    Row {
        id: caption
        z: 300
        anchors.right: parent.right
        anchors.rightMargin: bill.tail
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.px(10)
        spacing: Theme.space.md
        layoutDirection: Qt.RightToLeft
        opacity: bill.part(0.45, 0.4)
        HoverPlayButton {
            id: disc
            objectName: "billArtistPlay"
            anchors.verticalCenter: parent.verticalCenter
            size: "lg"
            uri: bill.star ? bill.star.uri : ""
            name: bill.star ? bill.star.name : ""
            shown: bill.count > 0
            selfPlays: false
            focusPolicy: Qt.TabFocus
            onPlayRequested: bill.play(bill.litIndex, null)
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(bill.side * 0.7, Math.max(who.implicitWidth, what.implicitWidth))
            LibraryLabel { id: who; width: parent.width; horizontalAlignment: Text.AlignRight; text: bill.star ? bill.star.name : ""; font.pixelSize: Theme.type.title; font.weight: Theme.type.bold }
            LibraryLabel { id: what; width: parent.width; horizontalAlignment: Text.AlignRight; text: qsTr("N.º %1 de tus artistas").arg(bill.litIndex + 1); font.pixelSize: Theme.type.caption; color: Theme.textSecondary }
        }
    }
}
