import QtQuick
import QtQuick.Controls.impl
import "../../theme"

// P5a: a miniature Velo window (sidebar, greeting, shelf, player bar) painted with any preset in
// either mode, so Ajustes can show a colour theme before it is applied. Static: it repaints only
// when `palette` or `dark` change (no animation, no timer). Decorative copy of real tokens.
Item {
    id: preview
    objectName: "themePreview"
    property string palette: "velo"
    property bool dark: Theme.dark
    property bool glass: false
    readonly property var c: Theme.paletteColors(palette, dark)
    readonly property color glassTintColor: Qt.color(c.glassTint || c.surface1)
    readonly property color accentColor: Qt.color(c.accent)
    readonly property int u: Math.round(width / 37)       // one grid unit of the miniature
    implicitWidth: Theme.p5a.previewWidth
    implicitHeight: Theme.p5a.previewHeight
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Vista previa: %1, %2%3").arg(Theme.paletteLabels[palette] || palette)
                     .arg(dark ? qsTr("modo oscuro") : qsTr("modo claro"))
                     .arg(glass ? qsTr(", Glass") : "")

    Rectangle {
        id: frame
        anchors.fill: parent
        radius: Theme.radius.lg
        color: preview.c.bg
        border.width: Theme.stroke.hairline
        border.color: preview.c.controlBorder
        antialiasing: true

        // Ambient preset bloom behind Glass chrome in the miniature.
        Rectangle {
            visible: preview.glass
            width: 14 * preview.u; height: parent.height
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(preview.accentColor.r, preview.accentColor.g, preview.accentColor.b, preview.dark ? 0.24 : 0.18) }
                GradientStop { position: 1.0; color: Theme.library.clearPaint }
            }
        }
        Rectangle {
            visible: preview.glass
            anchors.bottom: parent.bottom
            width: parent.width; height: 9 * preview.u
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Theme.library.clearPaint }
                GradientStop { position: 1.0; color: Qt.rgba(preview.accentColor.r, preview.accentColor.g, preview.accentColor.b, preview.dark ? 0.28 : 0.20) }
            }
        }

        // Window dots.
        Row {
            x: 2 * preview.u; y: 2 * preview.u
            spacing: preview.u
            Repeater {
                model: 3
                Rectangle { width: preview.u; height: width; radius: width / 2; color: preview.c.surface3 }
            }
        }
        // Sidebar with the library, one entry selected.
        Rectangle {
            id: side
            objectName: "themePreviewSidebar"
            x: 2 * preview.u; y: 5 * preview.u
            width: 8 * preview.u; height: bar.y - y - preview.u
            radius: Theme.radius.md
            color: preview.glass
                ? Qt.rgba(preview.glassTintColor.r, preview.glassTintColor.g, preview.glassTintColor.b, preview.dark ? 0.72 : 0.80)
                : preview.c.surface1
            border.width: preview.glass ? Theme.stroke.hairline : 0
            border.color: preview.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12)
            Rectangle {
                visible: preview.glass
                x: preview.u; y: 0
                width: Math.max(0, parent.width - 2 * preview.u); height: Theme.stroke.hairline
                color: preview.dark ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.92)
            }
            Column {
                x: preview.u; y: preview.u
                spacing: preview.u
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        width: side.width - 2 * preview.u; height: 2 * preview.u
                        radius: preview.u / 2
                        color: index === 1 ? Qt.rgba(Qt.color(preview.c.accent).r, Qt.color(preview.c.accent).g, Qt.color(preview.c.accent).b, 0.22) : preview.c.surface2
                    }
                }
            }
        }
        // Greeting and a shelf of three cards.
        Column {
            id: main
            x: side.x + side.width + 2 * preview.u; y: 5 * preview.u
            width: frame.width - x - 2 * preview.u
            spacing: preview.u * 0.8
            Text {
                text: qsTr("Buenas tardes")
                font.family: Theme.family
                font.pixelSize: Math.max(8, Math.round(preview.u * 2.2))
                font.weight: Theme.type.heavy
                color: preview.c.text
                Accessible.ignored: true
            }
            Rectangle { width: parent.width * 0.6; height: preview.u * 0.9; radius: height / 2; color: preview.c.textSecondary; opacity: 0.55 }
            Item { width: 1; height: preview.u * 0.4 }
            Row {
                spacing: preview.u
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        // Square covers, sized so the shelf ends above the player bar.
                        height: Math.min(Math.floor((main.width - 2 * preview.u) / 3) + 2.4 * preview.u, bar.y - preview.u - main.y - y - parent.y)
                        width: height - 1.8 * preview.u
                        radius: Theme.radius.sm
                        color: preview.c.surface2
                        Rectangle {
                            x: preview.u * 0.6; y: x
                            width: parent.width - 2 * x; height: width
                            radius: Theme.radius.sm
                            color: index === 0 ? preview.c.accent : index === 1 ? preview.c.surface3 : preview.c.textTertiary
                            opacity: index === 2 ? 0.5 : 1
                        }
                        Rectangle {
                            x: preview.u * 0.6; y: parent.height - 1.4 * preview.u
                            width: parent.width * 0.6; height: preview.u * 0.7; radius: height / 2
                            color: preview.c.text; opacity: 0.8
                        }
                    }
                }
            }
        }
        // Player bar: cover, title lines and the accent play disc.
        Rectangle {
            id: bar
            objectName: "themePreviewPlayerBar"
            x: 2 * preview.u; width: frame.width - 4 * preview.u
            height: 4.4 * preview.u
            y: frame.height - height - 1.6 * preview.u
            radius: Theme.radius.md
            color: preview.glass
                ? Qt.rgba(preview.glassTintColor.r, preview.glassTintColor.g, preview.glassTintColor.b, preview.dark ? 0.78 : 0.84)
                : preview.c.surface1
            border.width: preview.glass ? Theme.stroke.hairline : 0
            border.color: preview.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.14)
            Rectangle {
                visible: preview.glass
                x: preview.u; y: 0
                width: Math.max(0, parent.width - 2 * preview.u); height: Theme.stroke.hairline
                color: preview.dark ? Qt.rgba(1, 1, 1, 0.44) : Qt.rgba(1, 1, 1, 0.96)
            }
            Rectangle {
                x: preview.u * 0.7; anchors.verticalCenter: parent.verticalCenter
                width: parent.height - 1.4 * preview.u; height: width; radius: Theme.radius.sm
                color: preview.c.surface3
            }
            Column {
                x: parent.height + preview.u * 0.4; anchors.verticalCenter: parent.verticalCenter
                spacing: preview.u * 0.5
                Rectangle { width: 7 * preview.u; height: preview.u * 0.7; radius: height / 2; color: preview.c.text; opacity: 0.85 }
                Rectangle { width: 5 * preview.u; height: preview.u * 0.6; radius: height / 2; color: preview.c.textSecondary; opacity: 0.7 }
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.height - preview.u; height: width; radius: width / 2
                color: preview.c.accent
                IconImage {
                    anchors.centerIn: parent
                    width: Math.round(parent.width * 0.6); height: width
                    sourceSize: Qt.size(width, width)
                    source: Qt.resolvedUrl("../../icons/play_arrow_fill.svg")
                    color: preview.c.accentInk
                }
            }
            Rectangle {   // progress
                x: parent.width * 0.62; anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.3; height: preview.u * 0.4; radius: height / 2
                color: preview.c.surface3
                Rectangle { width: parent.width * 0.4; height: parent.height; radius: height / 2; color: preview.c.accent }
            }
        }
    }
}
