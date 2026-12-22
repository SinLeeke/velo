import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import Velo.Backend
import ".."
import "../library"
import "../../theme"

// V5: Queue view inside Now Playing's right stage ("Cola" tab). Shows the playing track and the
// upcoming queue (`Player.queue`) with Cover-world styling, click-to-skip, keyboard reorder
// (Alt+Up/Down) and remove, reusing the backend's authoritative ListModel.
Item {
    id: root
    objectName: "npStageQueue"

    property bool unloading: false
    property real headInset: 0               // room the host needs at the right of the heading
    property bool headed: true               // the card of the playing song on top
    readonly property bool interactionOn: visible && Window.window !== null && Theme.interactionAllowed
                                          && Theme.motion.scale > 0

    function formatDuration(ms) {
        const s = Math.max(0, Math.round(ms / 1000))
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60)
    }

    Column {
        id: headerCol
        width: parent.width
        spacing: Theme.space.md

        // Current track card («Sonando ahora»)
        Rectangle {
            width: parent.width
            height: Theme.v5.queueRowHeight + Theme.space.xs
            radius: Theme.radius.lg
            color: Theme.cover.pill
            visible: root.headed && Player.hasSession

            Row {
                anchors.fill: parent
                anchors.leftMargin: Theme.space.md
                anchors.rightMargin: Theme.space.md
                spacing: Theme.space.md

                LibraryArtwork {
                    width: Theme.v5.queueThumb
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    source: Player.coverUrl
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - Theme.v5.queueThumb - statusGlyph.width - 2 * parent.spacing)
                    spacing: Theme.space.xxs
                    Text {
                        width: parent.width
                        text: qsTr("Sonando ahora")
                        color: Theme.coverInkSecondary
                        font.family: Theme.family
                        font.pixelSize: Theme.type.micro
                        font.weight: Theme.type.semibold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: Player.title
                        color: Theme.cover.ink
                        font.family: Theme.family
                        font.pixelSize: Theme.type.body
                        font.weight: Theme.type.bold
                        elide: Text.ElideRight
                    }
                }
                IconImage {
                    id: statusGlyph
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("../../icons/graphic_eq.svg")
                    sourceSize: Qt.size(Theme.icon.sm, Theme.icon.sm)
                    color: Theme.trio.pop
                }
            }
        }

        // Section heading + optional Clear button
        Item {
            width: parent.width
            height: Theme.size.iconButton
            visible: queueList.count > 0
            Text {
                anchors.left: parent.left
                anchors.leftMargin: Theme.space.xs
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("A continuación")
                color: Theme.coverInkSecondary
                font.family: Theme.family
                font.pixelSize: Theme.type.caption
                font.weight: Theme.type.bold
                Accessible.role: Accessible.Heading
            }
            T.AbstractButton {
                id: clearBtn
                objectName: "npStageQueueClear"
                visible: Player.queueClearable && queueList.count > 0
                anchors.right: parent.right
                anchors.rightMargin: root.headInset
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: clearText.implicitWidth + 2 * Theme.space.md
                implicitHeight: Math.max(Theme.px(28), Theme.size.minimumHitTarget)
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                text: qsTr("Vaciar cola")
                Accessible.role: Accessible.Button
                Accessible.name: text
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                scale: down ? Theme.feel.pressScale : 1
                Behavior on scale {
                    enabled: root.interactionOn
                    ScaleAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                onClicked: Player.clearQueue()
                background: Rectangle {
                    radius: height / 2
                    color: clearBtn.hovered ? Theme.cover.pillHover : Theme.cover.pill
                    border.width: clearBtn.visualFocus ? Theme.stroke.focus : 0
                    border.color: Theme.cover.ink
                }
                contentItem: Text {
                    id: clearText
                    text: clearBtn.text
                    color: Theme.cover.ink
                    font.family: Theme.family
                    font.pixelSize: Theme.type.caption
                    font.weight: Theme.type.semibold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    ListView {
        id: queueList
        objectName: "npStageQueueList"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerCol.bottom
        anchors.topMargin: Theme.space.sm
        anchors.bottom: parent.bottom
        visible: count > 0
        model: root.unloading ? null : Player.queue
        reuseItems: true
        clip: true
        spacing: Theme.space.xs
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: visible
        keyNavigationEnabled: true
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Cola de reproducción")

        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
        Keys.onReturnPressed: if (currentItem && Player.canControl && Player.queueEditable) Player.skipToQueue(currentIndex)
        Keys.onEnterPressed: if (currentItem && Player.canControl && Player.queueEditable) Player.skipToQueue(currentIndex)
        Keys.onSpacePressed: if (currentItem && Player.canControl && Player.queueEditable) Player.skipToQueue(currentIndex)
        Keys.onPressed: event => {
            if (!Player.queueEditable || currentIndex < 0)
                return
            if (event.key === Qt.Key_Delete) {
                Player.removeFromQueue(currentIndex)
                event.accepted = true
            } else if ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Up && currentIndex > 0) {
                const to = currentIndex - 1
                Player.moveInQueue(currentIndex, to)
                currentIndex = to
                event.accepted = true
            } else if ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Down && currentIndex + 1 < count) {
                const to = currentIndex + 1
                Player.moveInQueue(currentIndex, to)
                currentIndex = to
                event.accepted = true
            }
        }

        delegate: Item {
            id: qRow
            required property int index
            required property string title
            required property string artist
            required property int durationMs
            required property string imageUrl
            required property string uri

            width: ListView.view.width
            height: Theme.v5.queueRowHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: qsTr("%1, %2").arg(title).arg(artist)

            readonly property bool hot: rowTap.hovered || (ListView.isCurrentItem && queueList.activeFocus)

            scale: rowTap.pressed && Player.canControl && Player.queueEditable ? Theme.feel.pressScaleWide : 1
            Behavior on scale {
                enabled: root.interactionOn
                ScaleAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.radius.md
                color: Theme.cover.pill
                opacity: qRow.hot ? 1 : 0
                Behavior on opacity {
                    enabled: root.interactionOn
                    OpacityAnimator { duration: Math.max(1, Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
                border.width: qRow.ListView.isCurrentItem && queueList.activeFocus ? Theme.stroke.focus : 0
                border.color: Theme.cover.ink
            }

            MouseArea {
                id: rowTap
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Player.canControl && Player.queueEditable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    queueList.currentIndex = qRow.index
                    if (Player.canControl && Player.queueEditable)
                        Player.skipToQueue(qRow.index)
                }
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: Theme.space.sm
                anchors.rightMargin: Theme.space.sm
                spacing: Theme.space.md

                LibraryArtwork {
                    width: Theme.v5.queueThumb
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    source: qRow.imageUrl
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - Theme.v5.queueThumb - rowTrailing.width - 2 * parent.spacing)
                    spacing: Theme.space.xxs
                    Text {
                        width: parent.width
                        text: qRow.title
                        color: Theme.cover.ink
                        font.family: Theme.family
                        font.pixelSize: Theme.type.body
                        font.weight: Theme.type.semibold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: qRow.artist
                        color: Theme.coverInkSecondary
                        font.family: Theme.family
                        font.pixelSize: Theme.type.caption
                        elide: Text.ElideRight
                    }
                }
                Row {
                    id: rowTrailing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.xs
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.formatDuration(qRow.durationMs)
                        color: Theme.coverInkSecondary
                        font.family: Theme.family
                        font.pixelSize: Theme.type.micro
                        font.features: Theme.tabularFeatures
                    }
                    IconButton {
                        visible: Player.queueEditable && (qRow.hot || hovered)
                        focusPolicy: Qt.NoFocus
                        width: Theme.size.minimumHitTarget
                        height: width
                        iconSize: Theme.icon.sm
                        text: qsTr("Quitar %1 de la cola").arg(qRow.title)
                        iconSource: Qt.resolvedUrl("../../icons/close.svg")
                        ink: Theme.coverInkSecondary
                        hoverFill: Theme.cover.pillHover
                        onClicked: Player.removeFromQueue(qRow.index)
                    }
                }
            }
        }
    }

    Column {
        visible: queueList.count === 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Theme.space.md
        anchors.rightMargin: Theme.space.md
        y: Math.max(headerCol.height + Theme.space.xl, Math.round(root.height * 0.42 - height / 2))
        spacing: Theme.space.sm

        Text {
            width: parent.width
            text: qsTr("Nada más en la cola")
            color: Theme.cover.ink
            font.family: Theme.family
            font.pixelSize: Theme.type.heading
            font.weight: Theme.type.bold
            wrapMode: Text.Wrap
        }
        Text {
            width: parent.width
            text: qsTr("Añade canciones desde tu biblioteca para escucharlas a continuación.")
            color: Theme.coverInkLyric
            font.family: Theme.family
            font.pixelSize: Theme.type.body
            lineHeight: Theme.type.bodyLineHeight
            wrapMode: Text.Wrap
        }
    }
}
