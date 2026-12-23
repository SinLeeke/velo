.pragma library

// The bar's reactives, in the order a click on its free space walks through them. The one list:
// the click, both menus and Ajustes read it, and shaders/<value>.frag draws each.
const modes = ["off", "bars", "wave", "liquid", "aurora", "comet"]

function label(mode) {
    switch (mode) {
    case "bars": return qsTr("Espectro")
    case "wave": return qsTr("Onda")
    case "liquid": return qsTr("Líquido")
    case "aurora": return qsTr("Aurora")
    case "comet": return qsTr("Cometa")
    default: return qsTr("Desactivado")
    }
}

// A name this version does not know (a newer one wrote it) counts as off.
function known(mode) { return modes.indexOf(mode) > 0 ? mode : "off" }
// For object names: "Bars".
function tag(mode) { return mode.charAt(0).toUpperCase() + mode.slice(1) }
function next(mode) { return modes[(modes.indexOf(known(mode)) + 1) % modes.length] }
