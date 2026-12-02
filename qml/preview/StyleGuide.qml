import QtQuick
import "../theme"
import "../components"
import "../components/library"
import "../components/skeleton"

// F1: catalog of the visual base, for the agents that build screens to copy from.
// Palettes (every preset, dark and light, drawn from its own values), the button system (variants
// × sizes × states) and the loading skeletons. Preview only (qml/preview is not compiled into
// the app). Open with: qml -I qml/mock -I qml qml/preview/StyleGuide.qml
Rectangle {
    id: guide
    width: 1280
    height: 1720
    color: Theme.bg

    component Heading: LibraryLabel {
        font.pixelSize: Theme.type.heading
        font.weight: Theme.type.bold
        font.letterSpacing: Theme.type.tracking(Theme.type.heading)
    }
    component Caption: LibraryLabel {
        color: Theme.textSecondary
        font.pixelSize: Theme.type.caption
    }

    // One preset in one mode, drawn from its own values (not from the live Theme).
    component Swatch: Rectangle {
        id: swatch
        property string name
        property bool isDark
        readonly property var c: Theme.paletteColors(name, isDark)
        width: Theme.px(188)
        height: Theme.px(132)
        radius: Theme.radius.lg
        color: c.bg
        border.width: Theme.stroke.hairline
        border.color: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
        Column {
            x: Theme.space.md
            y: Theme.space.md
            spacing: Theme.space.xxs
            LibraryLabel { text: (Theme.paletteLabels[swatch.name] || swatch.name) + (swatch.isDark ? qsTr(" · oscuro") : qsTr(" · claro")); color: swatch.c.text; font.weight: Theme.type.semibold }
            LibraryLabel { text: qsTr("Secundario"); color: swatch.c.textSecondary; font.pixelSize: Theme.type.caption }
            LibraryLabel { text: qsTr("Terciario"); color: swatch.c.textTertiary; font.pixelSize: Theme.type.caption }
        }
        Row {
            x: Theme.space.md
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.space.md
            spacing: Theme.space.xs
            Repeater {
                model: ["surface1", "surface2", "surface3"]
                delegate: Rectangle {
                    required property string modelData
                    width: Theme.px(22); height: Theme.px(26); radius: Theme.radius.xs
                    color: swatch.c[modelData]
                    border.width: Theme.stroke.hairline
                    border.color: swatch.c.controlBorder
                }
            }
            Rectangle {
                width: Theme.px(64); height: Theme.px(26); radius: height / 2
                color: swatch.c.accent
                LibraryLabel { anchors.centerIn: parent; text: qsTr("Play"); color: swatch.c.accentInk; font.pixelSize: Theme.type.caption; font.weight: Theme.type.bold }
            }
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: page.implicitHeight + 2 * Theme.space.xxl
        Column {
            id: page
            x: Theme.space.xxl
            y: Theme.space.xxl
            width: guide.width - 2 * Theme.space.xxl
            spacing: Theme.space.xxl

            // ------------------------------------------------------------ live controls
            Column {
                spacing: Theme.space.md
                LibraryLabel {
                    text: qsTr("Velo · guía de estilo")
                    font.pixelSize: Theme.type.display
                    font.weight: Theme.type.heavy
                    font.letterSpacing: Theme.type.tracking(Theme.type.display)
                }
                Row {
                    spacing: Theme.space.sm
                    Repeater {
                        model: Theme.palettes
                        delegate: LibraryChip {
                            required property string modelData
                            text: Theme.paletteLabels[modelData]
                            selected: Theme.palette === modelData
                            onClicked: Theme.palette = modelData
                        }
                    }
                    Item { width: Theme.space.lg; height: 1 }
                    LibraryChip { text: qsTr("Oscuro"); selected: Theme.dark; onClicked: Theme.mode = "dark" }
                    LibraryChip { text: qsTr("Claro"); selected: !Theme.dark; onClicked: Theme.mode = "light" }
                }
            }

            // ------------------------------------------------------------ palettes
            Column {
                spacing: Theme.space.md
                Heading { text: qsTr("Paletas") }
                Caption { text: qsTr("Neutros teñidos con el tono del acento. Contraste validado por scripts/check_contrast.py.") }
                Grid {
                    columns: 6
                    spacing: Theme.space.md
                    Repeater {
                        model: Theme.palettes.length * 2
                        delegate: Swatch {
                            required property int index
                            name: Theme.palettes[index % Theme.palettes.length]
                            isDark: index < Theme.palettes.length
                        }
                    }
                }
            }

            // ------------------------------------------------------------ buttons
            Column {
                spacing: Theme.space.md
                Heading { text: qsTr("Botones") }
                Caption { text: qsTr("Presión: escala 0,96 al instante y vuelta con resorte. Foco: anillo solo con teclado (Tab). Hover: relleno que aparece al instante.") }
                Grid {
                    columns: 5
                    columnSpacing: Theme.space.xl
                    rowSpacing: Theme.space.md
                    verticalItemAlignment: Grid.AlignVCenter
                    Repeater {
                        model: [qsTr("Variante · tamaño"), qsTr("Reposo"), qsTr("Presionado"), qsTr("Deshabilitado"), qsTr("Cargando")]
                        delegate: Caption { required property string modelData; text: modelData; width: Theme.px(150) }
                    }
                    Repeater {
                        model: [["primary", "lg"], ["primary", "md"], ["primary", "sm"],
                                ["secondary", "md"], ["secondary", "sm"], ["ghost", "md"], ["ghost", "sm"]]
                        delegate: Repeater {
                            id: rowRep
                            required property var modelData
                            model: 5
                            delegate: Item {
                                required property int index
                                width: index === 0 ? Theme.px(150) : cell.width
                                height: Theme.button.height.lg
                                Caption { visible: index === 0; anchors.verticalCenter: parent.verticalCenter; text: rowRep.modelData[0] + " · " + rowRep.modelData[1] }
                                LibraryButton {
                                    id: cell
                                    visible: index > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    variant: rowRep.modelData[0]
                                    size: rowRep.modelData[1]
                                    iconSource: rowRep.modelData[0] === "primary" ? Qt.resolvedUrl("../icons/play_arrow_fill.svg") : ""
                                    text: rowRep.modelData[0] === "primary" ? qsTr("Reproducir") : qsTr("Guardar")
                                    down: index === 2
                                    pressFactor: index === 2 ? Theme.feel.pressScale : 1
                                    enabled: index !== 3 && index !== 4
                                    busy: index === 4
                                }
                            }
                        }
                    }
                }
                Row {
                    spacing: Theme.space.xl
                    Column {
                        spacing: Theme.space.sm
                        Caption { text: qsTr("Ícono · sm / md / lg / activo / deshabilitado") }
                        Row {
                            spacing: Theme.space.md
                            IconButton { anchors.verticalCenter: parent.verticalCenter; size: "sm"; text: qsTr("Aleatorio"); iconSource: Qt.resolvedUrl("../icons/shuffle.svg"); restFill: Theme.surface2 }
                            IconButton { anchors.verticalCenter: parent.verticalCenter; size: "md"; text: qsTr("Repetir"); iconSource: Qt.resolvedUrl("../icons/repeat.svg"); restFill: Theme.surface2 }
                            IconButton { anchors.verticalCenter: parent.verticalCenter; size: "lg"; iconSize: Theme.icon.lg; text: qsTr("Me gusta"); iconSource: Qt.resolvedUrl("../icons/favorite.svg"); restFill: Theme.surface2 }
                            IconButton { anchors.verticalCenter: parent.verticalCenter; size: "md"; toggle: true; active: true; activeInk: Theme.accent; text: qsTr("Letra"); iconSource: Qt.resolvedUrl("../icons/lyrics.svg") }
                            IconButton { anchors.verticalCenter: parent.verticalCenter; size: "md"; enabled: false; text: qsTr("Cola"); iconSource: Qt.resolvedUrl("../icons/queue_music.svg") }
                        }
                    }
                    Column {
                        spacing: Theme.space.sm
                        Caption { text: qsTr("Play · sm / md / lg / cargando") }
                        Row {
                            spacing: Theme.space.md
                            LibraryPlayButton { anchors.verticalCenter: parent.verticalCenter; size: "sm"; text: qsTr("Reproducir"); iconSource: Qt.resolvedUrl("../icons/play_arrow_fill.svg") }
                            LibraryPlayButton { anchors.verticalCenter: parent.verticalCenter; size: "md"; text: qsTr("Reproducir"); iconSource: Qt.resolvedUrl("../icons/play_arrow_fill.svg") }
                            LibraryPlayButton { anchors.verticalCenter: parent.verticalCenter; size: "lg"; text: qsTr("Reproducir"); iconSource: Qt.resolvedUrl("../icons/play_arrow_fill.svg") }
                            LibraryPlayButton { anchors.verticalCenter: parent.verticalCenter; size: "lg"; busy: true; text: qsTr("Reproducir"); iconSource: Qt.resolvedUrl("../icons/play_arrow_fill.svg") }
                        }
                    }
                    Column {
                        spacing: Theme.space.sm
                        Caption { text: qsTr("Chips · reposo / elegido / deshabilitado") }
                        Row {
                            spacing: Theme.space.sm
                            LibraryChip { text: qsTr("Álbumes") }
                            LibraryChip { text: qsTr("Sencillos"); selected: true }
                            LibraryChip { text: qsTr("Recopilatorios"); enabled: false }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ skeletons
            Column {
                width: parent.width
                spacing: Theme.space.md
                Heading { text: qsTr("Esqueletos de carga") }
                Caption { text: qsTr("Un solo brillo diagonal para toda la ventana; quieto en segundo plano, con Reducir movimiento o Modo rendimiento. Mismas medidas que el contenido.") }
                SkeletonHeader { width: parent.width }
                Column {
                    width: parent.width
                    Repeater {
                        model: 3
                        delegate: SkeletonRow {
                            width: parent.width
                            numberWidth: Theme.space.lg
                            titleWidth: Theme.px(420)
                            albumWidth: Theme.px(260)
                        }
                    }
                }
                Row {
                    x: -Theme.library.cardBleed
                    spacing: Theme.space.md
                    Repeater {
                        model: 5
                        delegate: SkeletonCard { required property int index; width: Theme.library.cardWidth; round: index === 4 }
                    }
                    SkeletonText { width: Theme.px(260); lines: 4 }
                }
            }
        }
    }
}
