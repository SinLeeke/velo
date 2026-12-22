import QtQuick
import "../../theme"

// The moods the DJ can play (keys: crates/player/src/dj_mood.rs). One Tab stop for the group; the
// arrows walk the tiles. `look` = how that music moves: freq waves, amp swing, speed, sharp spikes,
// bounce, tilt, spread and gap between the three ribbons, speed in radians per second, soft = width of the light in pixels.
Item {
    id: moods
    readonly property var list: [
        { key: "energia", label: qsTr("Energía"), look: { freq: 3.4, amp: 0.27, sharp: 0.9, spread: 0.7, gap: 0.03, speed: 14, soft: 5, start: 1.0 } },
        { key: "fiesta", label: qsTr("Fiesta"), look: { freq: 2.6, amp: 0.20, bounce: 1, spread: 1.6, gap: 0.05, speed: 9, soft: 6, start: 0.4 } },
        { key: "calma", label: qsTr("Relajo"), look: { freq: 0.8, amp: 0.13, spread: 0.55, gap: 0.09, speed: 1.2, soft: 13, start: 2.2 } },
        { key: "foco", label: qsTr("Concentración"), look: { freq: 1.6, amp: 0.035, spread: 0, gap: 0.15, speed: 2, soft: 5, start: 0 } },
        { key: "romance", label: qsTr("Romántico"), look: { freq: 1.25, amp: 0.21, spread: 3.14159, gap: 0, speed: 2.2, soft: 9, start: 0.6 } },
        { key: "melancolia", label: qsTr("Melancolía"), look: { freq: 0.9, amp: 0.08, tilt: 0.34, spread: 0.9, gap: 0.10, speed: 0.9, soft: 10, start: 1.4 } },
        { key: "sorpresa", label: qsTr("Sorpréndeme"), look: { freq: 4.6, amp: 0.17, sharp: 0.35, spread: 2.1, gap: 0.10, speed: 6, soft: 8, start: 0.2 } }
    ]
    readonly property int gap: Theme.space.sm
    readonly property int columns: 3
    readonly property real tileWidth: Math.floor((width - (columns - 1) * gap) / columns)
    property int current: 0
    implicitHeight: 3 * Theme.djPanel.moodHeight + 2 * gap - (Theme.djPanel.moodHeight - Theme.djPanel.surpriseHeight)
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Ánimo del DJ")

    function focusMood(i) {
        const n = tiles.count
        current = (i + n) % n
        tiles.itemAt(current).forceActiveFocus(Qt.TabFocusReason)
    }
    Repeater {
        id: tiles
        model: moods.list
        delegate: MoodTile {
            required property var modelData
            required property int index
            readonly property bool wide: index === moods.list.length - 1
            moodKey: modelData.key
            look: modelData.look
            text: modelData.label
            x: wide ? 0 : (index % moods.columns) * (moods.tileWidth + moods.gap)
            y: Math.floor(index / moods.columns) * (Theme.djPanel.moodHeight + moods.gap)
            width: wide ? moods.width : moods.tileWidth
            height: wide ? Theme.djPanel.surpriseHeight : Theme.djPanel.moodHeight
            focusPolicy: index === moods.current ? Qt.StrongFocus : Qt.ClickFocus
            onActiveFocusChanged: if (activeFocus) moods.current = index
            Keys.onRightPressed: moods.focusMood(index + 1)
            Keys.onLeftPressed: moods.focusMood(index - 1)
            Keys.onDownPressed: moods.focusMood(Math.min(index + moods.columns, tiles.count - 1))
            Keys.onUpPressed: moods.focusMood(Math.max(index - moods.columns, 0))
        }
    }
}
