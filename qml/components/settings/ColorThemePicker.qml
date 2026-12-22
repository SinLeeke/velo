import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.impl
import Velo.Backend as Backend
import "../../theme"

// P5a: «Tema de color». One card per preset (Theme.palettes), painted with the preset itself
// (its ground, its name in its own ink, three swatches), next to a live miniature of Velo.
// Hover or keyboard focus on a card = the miniature shows that preset; click / Enter / Space
// = it is applied (Backend.Settings.colorTheme; Main.qml crossfades the window). `peekMode`
// ("system" | "light" | "dark" | "") lets the «Tema» row preview a mode the same way.
Flow {
    id: picker
    objectName: "colorThemePicker"
    property string peekMode: ""
    property int peekGlass: -1
    property string peek: ""                                   // preset under the cursor / focus
    readonly property string current: Backend.Settings.colorTheme || "velo"
    readonly property string shownPalette: peek !== "" ? peek : current
    readonly property bool shownDark: peekMode === "dark" ? true : peekMode === "light" ? false
                                    : peekMode === "system" ? Theme.systemDark : Theme.dark
    readonly property bool appliedGlass: Backend.Settings.glassEnabled === true
        && !Theme.performanceMode && !Backend.Settings.performanceMode
    readonly property bool shownGlass: peekGlass >= 0 ? (peekGlass === 1) : appliedGlass
    readonly property alias preview: preview
    spacing: Theme.space.xl

    function choose(name) {
        if (Backend.Settings.colorTheme !== name) Backend.Settings.colorTheme = name
    }

    Grid {
        id: cards
        columns: 3
        spacing: Theme.space.sm
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Temas de color")
        Repeater {
            id: repeater
            model: Theme.palettes
            delegate: T.AbstractButton {
                id: card
                required property string modelData
                required property int index
                readonly property var c: Theme.paletteColors(modelData, Theme.dark)
                readonly property bool selected: picker.current === modelData
                objectName: "colorTheme_" + modelData
                implicitWidth: Theme.p5a.themeCard
                implicitHeight: Theme.p5a.themeCardHeight
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                text: Theme.paletteLabels[modelData] || modelData
                Accessible.role: Accessible.RadioButton
                Accessible.name: qsTr("Tema de color %1").arg(text)
                Accessible.checkable: true
                Accessible.checked: selected
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Space) event.accepted = true }
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                Keys.onLeftPressed: step(-1)
                Keys.onRightPressed: step(1)
                Keys.onUpPressed: step(-cards.columns)
                Keys.onDownPressed: step(cards.columns)
                function step(by) {
                    const next = repeater.itemAt(Math.max(0, Math.min(repeater.count - 1, index + by)))
                    if (next) next.forceActiveFocus(Qt.TabFocusReason)
                }
                onClicked: picker.choose(modelData)
                onHoveredChanged: picker.track(card)
                onVisualFocusChanged: picker.track(card)

                scale: pressed && Theme.motion.scale > 0 ? Theme.feel.pressScale : 1
                Behavior on scale {
                    enabled: Theme.button.springs
                    SpringAnimation { spring: Theme.button.spring; damping: Theme.button.damping; epsilon: Theme.button.epsilon }
                }

                background: Rectangle {
                    radius: Theme.radius.md
                    color: card.c.bg
                    border.width: card.selected ? Theme.stroke.focus : Theme.stroke.hairline
                    border.color: card.selected ? Theme.accent : (card.hovered ? Theme.textSecondary : Theme.controlBorder)
                    // Keyboard focus: an outer ring with a gap, so it never merges with the selection.
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -2 * Theme.stroke.focus
                        radius: parent.radius + 2 * Theme.stroke.focus
                        visible: card.visualFocus
                        color: Theme.library.clearPaint
                        border.width: Theme.stroke.focus
                        border.color: Theme.focusRing
                    }
                }
                contentItem: Item {
                    Row {
                        x: Theme.space.sm; y: Theme.space.sm
                        spacing: Theme.space.xxs
                        Repeater {
                            model: [card.c.blendA, card.c.blendB, card.c.accentFill]
                            Rectangle {
                                required property color modelData
                                width: Theme.p5a.swatch; height: width; radius: width / 2
                                color: modelData
                                border.width: Theme.stroke.hairline
                                border.color: Qt.rgba(0.5, 0.5, 0.5, 0.35)
                            }
                        }
                    }
                    // Selected: a check in the preset's own accent.
                    Rectangle {
                        visible: card.selected
                        x: parent.width - width - Theme.space.sm; y: Theme.space.sm
                        width: Theme.p5a.swatch; height: width; radius: width / 2
                        color: card.c.accentFill
                        IconImage {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.75); height: width
                            sourceSize: Qt.size(width, width)
                            source: Qt.resolvedUrl("../../icons/check.svg")
                            color: card.c.accentFillInk
                        }
                    }
                    Text {
                        x: Theme.space.sm
                        y: parent.height - height - Theme.space.sm
                        width: parent.width - 2 * x
                        elide: Text.ElideRight
                        text: card.text
                        font.family: Theme.family
                        font.pixelSize: Theme.type.caption
                        font.weight: card.selected ? Theme.type.semibold : Theme.type.medium
                        color: card.c.text
                    }
                }
            }
        }
    }
    // Hover wins over focus; leaving the last card returns the preview to what is applied.
    function track(card) {
        if (card.hovered || card.visualFocus) peek = card.modelData
        else if (peek === card.modelData) {
            let other = ""
            for (let i = 0; i < repeater.count; ++i) {
                const it = repeater.itemAt(i)
                if (it && (it.hovered || it.visualFocus)) other = it.modelData
            }
            peek = other
        }
    }

    Column {
        spacing: Theme.space.sm
        ThemePreview {
            id: preview
            palette: picker.shownPalette
            dark: picker.shownDark
            glass: picker.shownGlass
        }
        Text {
            objectName: "themePreviewCaption"
            width: preview.width
            wrapMode: Text.WordWrap
            readonly property string glassSuffix: picker.shownGlass ? qsTr(" · Glass")
                : (picker.peekGlass === 0 && picker.appliedGlass ? qsTr(" · Sólido") : "")
            text: picker.peek !== "" || picker.peekMode !== "" || picker.peekGlass >= 0
                  ? qsTr("Así se vería: %1, %2%3").arg(Theme.paletteLabels[picker.shownPalette] || picker.shownPalette)
                        .arg(picker.shownDark ? qsTr("oscuro") : qsTr("claro")).arg(glassSuffix)
                  : qsTr("Ahora: %1, %2%3").arg(Theme.paletteLabels[picker.shownPalette] || picker.shownPalette)
                        .arg(picker.shownDark ? qsTr("oscuro") : qsTr("claro")).arg(glassSuffix)
            font.family: Theme.family
            font.pixelSize: Theme.type.caption
            color: Theme.textSecondary
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }
}
