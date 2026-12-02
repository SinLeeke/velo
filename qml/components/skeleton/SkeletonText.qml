import QtQuick
import "../../theme"

// Placeholder for `lines` lines of text at `fontSize`: as tall as the real Text (FontMetrics
// line height), so the label that replaces it lands without moving anything. Each bar is a
// pill a little shorter than the line; the last one is shorter so it reads as a paragraph.
Item {
    id: block
    property int lines: 1
    property int fontSize: Theme.type.body
    property real lastLineWidth: lines > 1 ? 0.6 : 1     // share of the width
    property real lineSpacing: 0                          // extra space between lines (Column spacing of the real text)
    FontMetrics { id: metrics; font.family: Theme.family; font.pixelSize: block.fontSize }
    readonly property real lineHeight: Math.ceil(metrics.height)
    implicitWidth: Theme.size.coverMin
    implicitHeight: lines * lineHeight + Math.max(0, lines - 1) * lineSpacing
    Accessible.ignored: true

    Repeater {
        model: block.lines
        delegate: Skeleton {
            required property int index
            y: index * (block.lineHeight + block.lineSpacing) + (block.lineHeight - height) / 2
            width: Math.round(block.width * (index === block.lines - 1 ? block.lastLineWidth : 1))
            height: Math.round(block.fontSize * 0.78)
            radius: height / 2
        }
    }
}
