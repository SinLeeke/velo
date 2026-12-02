import QtQuick
import QtQuick.Controls.impl
import QtQuick.Templates as T
import "../../theme"
import "../library"

T.Button {
    id: chip
    required property string titleA
    required property string titleB
    required property string presetName
    required property bool manual
    property bool editing: false
    required property real stemX
    required property int stagger
    signal step(int delta)
    signal nextRow()
    signal previousControl()
    readonly property bool lit: editing || activeFocus || hovered
    width: stemX + pill.width + Theme.space.lg
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: qsTr("Transición de %1 a %2: %3").arg(titleA).arg(titleB).arg(presetName)
    Keys.onUpPressed: step(-1)
    Keys.onDownPressed: step(1)
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onTabPressed: nextRow()
    Keys.onBacktabPressed: previousControl()
    SequentialAnimation {
        running: Theme.mix.fade > 0
        PropertyAction { target: chip; property: "opacity"; value: 0 }
        PauseAnimation { duration: Theme.reduceMotion ? 0 : chip.stagger }
        NumberAnimation { target: chip; property: "opacity"; to: 1; duration: Theme.mix.fade }
    }
    background: Item {
        Rectangle {
            x: chip.stemX; y: -Theme.space.sm
            width: Theme.stroke.focus; height: parent.height + 2 * Theme.space.sm
            color: chip.lit ? Theme.accent : Theme.controlBorder
        }
        Rectangle {
            x: chip.stemX; width: Theme.space.lg; height: Theme.stroke.focus
            anchors.verticalCenter: parent.verticalCenter
            color: chip.lit ? Theme.accent : Theme.controlBorder
        }
    }
    contentItem: Item {
        Rectangle {
            id: pill
            x: chip.stemX + Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            width: label.width + 2 * Theme.space.md
            height: Theme.px(24); radius: height / 2
            color: chip.lit || chip.manual ? Theme.accentSoft : Theme.surface2
            border.width: chip.lit ? Theme.stroke.focus : 0
            border.color: Theme.accent
            LibraryLabel {
                id: label; anchors.centerIn: parent
                text: chip.hovered ? qsTr("Editar · %1").arg(chip.presetName) : chip.presetName
                color: chip.manual || chip.lit ? Theme.accent : Theme.textSecondary
                font.pixelSize: Theme.type.caption; font.weight: Theme.type.semibold
            }
        }
    }
}
