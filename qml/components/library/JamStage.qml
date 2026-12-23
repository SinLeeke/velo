import QtQuick
import Velo.Backend as Backend
import "../../theme"
import "../../nav"
import "../home"

// The Jam: who is in it as drops of one liquid (StageArtists), its invitation as a link and as a QR
// drawn on this PC, and the only two things to do with it: start it and end it. Lives in the island
// (wide) and in Now Playing's popover (`tall`).
Item {
    id: jam
    property bool tall: false
    readonly property bool active: Backend.Jam.active
    readonly property int count: Math.max(1, Backend.Jam.memberCount)
    implicitHeight: words.y + words.height

    property var people: []
    function gather() {
        const inside = rows.map(r => ({ objectId: r.memberId, name: r.name, imageUrl: String(r.imageUrl || ""), host: r.host === true }))
        people = inside.length > 0 ? inside
            : [{ objectId: "me", name: Backend.Account.displayName, imageUrl: String(Backend.Account.avatarUrl), host: false }]
    }
    Rows { id: rows; limit: 24; model: Backend.Jam.members; onChanged: jam.gather() }
    onActiveChanged: { sure = false; copied = false; gather() }
    Component.onCompleted: gather()
    readonly property string hostName: { const host = people.find(p => p.host); return host ? host.name : "" }

    // Ending someone's Jam ends it for everyone: the first press asks, the second does it.
    property bool sure: false
    property bool copied: false
    Timer { interval: 4000; running: jam.sure; onTriggered: jam.sure = false }
    Timer { interval: 1800; running: jam.copied; onTriggered: jam.copied = false }

    StageArtists {
        id: crowd
        objectName: "jamPeople"
        title: jam.active ? jam.count === 1 ? qsTr("Solo tú, por ahora") : qsTr("%1 personas").arg(jam.count) : ""
        people: jam.people
        width: jam.tall ? jam.width : Math.min(Theme.px(290), jam.width * 0.32)
        height: jam.tall ? Theme.px(170) : jam.height
        effectsAllowed: Theme.interactionAllowed
    }

    Column {
        id: words
        x: jam.tall ? 0 : crowd.width + Theme.px(36)
        y: jam.tall ? crowd.height + Theme.space.lg : (jam.height - height) / 2
        width: jam.tall ? jam.width : (qr.visible ? qr.x - Theme.px(32) : jam.width) - x
        spacing: Theme.space.sm
        LibraryLabel {
            width: parent.width
            text: !jam.active ? qsTr("Escuchen en grupo") : Backend.Jam.isOwner || jam.hostName === "" ? qsTr("Tu Jam") : qsTr("Jam de %1").arg(jam.hostName)
            readonly property int size: jam.tall ? Theme.type.title : Theme.type.display
            font.pixelSize: size
            font.weight: Font.ExtraBold
            font.letterSpacing: Theme.type.tracking(size)
            Accessible.role: Accessible.Heading
        }
        LibraryLabel {
            width: parent.width
            text: !jam.active ? qsTr("Abre una Jam e invita con un enlace o un código. Para crearla necesitas Premium.")
                : jam.count > 1 ? jam.people.map(p => p.name).filter(n => n !== "").join(qsTr(", "))
                : qsTr("Manda el enlace o muestra el código para que se unan desde Spotify.")
            color: Theme.textSecondary
            wrapMode: Text.Wrap
            maximumLineCount: 3
        }
        LibraryLabel {
            width: parent.width
            visible: text !== ""
            text: Backend.Jam.error
            color: Theme.danger
            wrapMode: Text.Wrap
            Accessible.role: Accessible.AlertMessage
        }
        Item { width: 1; height: Theme.space.xs }
        Flow {
            width: parent.width
            spacing: Theme.space.sm
            LibraryButton {
                objectName: "jamStart"
                visible: !jam.active
                primary: true
                busy: Backend.Jam.busy
                enabled: !busy
                text: qsTr("Iniciar una Jam")
                iconSource: Qt.resolvedUrl("../../icons/group.svg")
                onClicked: Backend.Jam.create()
            }
            LibraryButton {
                objectName: "jamCopy"
                visible: jam.active && Backend.Jam.inviteUrl !== ""
                primary: true
                text: jam.copied ? qsTr("Enlace copiado") : qsTr("Copiar enlace")
                iconSource: jam.copied ? Qt.resolvedUrl("../../icons/check.svg") : Qt.resolvedUrl("../../icons/open_in_new.svg")
                onClicked: { Nav.copy(Backend.Jam.inviteUrl); jam.copied = true }
            }
            LibraryButton {
                objectName: "jamEnd"
                visible: jam.active
                variant: "secondary"
                busy: Backend.Jam.busy
                enabled: !busy
                text: !Backend.Jam.isOwner ? qsTr("Salir") : jam.sure ? qsTr("Sí, terminar para todos") : qsTr("Terminar")
                onClicked: {
                    if (Backend.Jam.isOwner && !jam.sure) jam.sure = true
                    else Backend.Jam.finish()
                }
            }
        }
    }

    // Black on white whatever the song's colours: a phone has to read it.
    Rectangle {
        id: qr
        objectName: "jamQr"
        visible: jam.active && Backend.Jam.qr !== "" && !jam.tall && jam.width > Theme.px(720)
        anchors.right: parent.right
        anchors.rightMargin: Theme.px(24)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Theme.px(216), jam.height)
        height: width
        radius: Theme.px(24)
        color: Qt.rgba(1, 1, 1, 1)
        Accessible.role: Accessible.Graphic
        Accessible.name: qsTr("Código QR de la invitación")
        Canvas {
            id: code
            anchors.fill: parent
            anchors.margins: Theme.px(20)
            readonly property string cells: Backend.Jam.qr
            onCellsChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), lines = cells.split("\n"), n = lines.length
                ctx.reset()
                if (cells === "") return
                const cell = Math.floor(width / n * 4) / 4, off = (width - cell * n) / 2
                ctx.fillStyle = Qt.rgba(0.05, 0.05, 0.08, 1)
                for (let y = 0; y < n; ++y)
                    for (let x = 0; x < n; ++x)
                        if (lines[y][x] === "1") ctx.fillRect(off + x * cell, off + y * cell, cell + 0.05, cell + 0.05)
            }
        }
    }
}
