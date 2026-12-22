.pragma library
// Color presets of the neutral world (Theme.palette). Shared by Theme.qml and
// scripts/check_contrast.py: the block between the markers must stay strict JSON.
// Three colours per preset: blendA and blendB sit next to each other on the wheel and melt into
// one another (tiles, selection, lava); accent sits across from both and stands out (play,
// progress, what is sounding). accent reads as small text; accentFill is its vivid surface tone
// (the same colour in dark mode). Neutrals carry the preset's own hue at low chroma (OKLCH, same
// lightness steps as "velo").
// Rules every preset keeps (the script fails otherwise): text, textSecondary, textTertiary
// and accent >= 4.5:1 on bg and surface1-3 (danger on bg and surface1-2); accentInk on accent >= 4.5:1;
// controlBorder (and the focus ring = accent) >= 3:1 on every surface; plus the three-colour rule.
// "velo" is the original green; "cobalto" follows the logo (cobalto #376BD1, bígaro #6989ED).
// BEGIN PRESETS
var presets = {
    "velo": {
        "dark": { "bg": "#0E0F0F", "surface1": "#151716", "surface2": "#1C1F1E", "surface3": "#262A28", "controlBorder": "#6E7672", "text": "#F1F4F2", "textSecondary": "#A7AFAB", "textTertiary": "#8C9591", "textDisabled": "#565D5A", "accent": "#3CD68A", "accentHover": "#5BE29F", "accentInk": "#04140B", "accentFill": "#3CD68A", "accentFillHover": "#5BE29F", "accentFillInk": "#04140B", "blendA": "#2F5DB6", "blendB": "#6750B2", "blendInk": "#FFFFFF", "blendText": "#8AADED", "danger": "#FF6B6B", "glassTint": "#0A0F0D", "glassSolid": "#181B1A" },
        "light": { "bg": "#F5F7F6", "surface1": "#FFFFFF", "surface2": "#EEF1EF", "surface3": "#E2E6E3", "controlBorder": "#767D79", "text": "#111413", "textSecondary": "#4B5450", "textTertiary": "#5C6561", "textDisabled": "#A2A9A5", "accent": "#0A733F", "accentHover": "#085F33", "accentInk": "#FFFFFF", "accentFill": "#069555", "accentFillHover": "#1E9E5E", "accentFillInk": "#031409", "blendA": "#3D6CC7", "blendB": "#765FC3", "blendInk": "#FFFFFF", "blendText": "#395790", "danger": "#C42B2B", "glassTint": "#FCFFFD", "glassSolid": "#F2F4F3" }
    },
    "cobalto": {
        "dark": { "bg": "#0B0F16", "surface1": "#12161F", "surface2": "#191E29", "surface3": "#232936", "controlBorder": "#6C7486", "text": "#F0F3FB", "textSecondary": "#A4ADBF", "textTertiary": "#8A93A6", "textDisabled": "#545B6A", "accent": "#FBAE68", "accentHover": "#FEC390", "accentInk": "#160A02", "accentFill": "#FBAE68", "accentFillHover": "#FEC390", "accentFillInk": "#160A02", "blendA": "#225FB5", "blendB": "#056982", "blendInk": "#FFFFFF", "blendText": "#84AEEB", "danger": "#FF6B6B", "glassTint": "#0A0D14", "glassSolid": "#161A24" },
        "light": { "bg": "#F3F6FD", "surface1": "#FDFEFF", "surface2": "#EBF0FB", "surface3": "#DEE5F3", "controlBorder": "#747B8C", "text": "#111319", "textSecondary": "#495265", "textTertiary": "#5A6376", "textDisabled": "#A0A7B8", "accent": "#A34804", "accentHover": "#8A3C03", "accentInk": "#FFFFFF", "accentFill": "#C86701", "accentFillHover": "#D27018", "accentFillInk": "#1B0B02", "blendA": "#316EC5", "blendB": "#047996", "blendInk": "#FFFFFF", "blendText": "#32588F", "danger": "#B92828", "glassTint": "#FBFDFF", "glassSolid": "#EFF3FC" }
    },
    "atardecer": {
        "dark": { "bg": "#130D0B", "surface1": "#1B1512", "surface2": "#241C19", "surface3": "#302722", "controlBorder": "#807069", "text": "#F8F1EF", "textSecondary": "#B9A9A2", "textTertiary": "#A08E87", "textDisabled": "#655852", "accent": "#FF8A6B", "accentHover": "#FF9C7F", "accentInk": "#1C0A03", "accentFill": "#FF8A6B", "accentFillHover": "#FF9C7F", "accentFillInk": "#1C0A03", "blendA": "#964081", "blendB": "#744DA6", "blendInk": "#FFFFFF", "blendText": "#DA97C6", "danger": "#FF6B8E", "glassTint": "#120C09", "glassSolid": "#201816" },
        "light": { "bg": "#FAF5F3", "surface1": "#FFFEFD", "surface2": "#F6EEEB", "surface3": "#EDE2DE", "controlBorder": "#867871", "text": "#171210", "textSecondary": "#5F4D46", "textTertiary": "#705E57", "textDisabled": "#B2A49D", "accent": "#AF3F1D", "accentHover": "#982F0C", "accentInk": "#FFFFFF", "accentFill": "#E1511C", "accentFillHover": "#EC5B29", "accentFillInk": "#1C0905", "blendA": "#A74F90", "blendB": "#835CB7", "blendInk": "#FFFFFF", "blendText": "#7E436E", "danger": "#C0264F", "glassTint": "#FFFCFB", "glassSolid": "#F8F2EF" }
    },
    "grafito": {
        "dark": { "bg": "#0D0F11", "surface1": "#151719", "surface2": "#1C1F22", "surface3": "#26292D", "controlBorder": "#6F747B", "text": "#F1F3F6", "textSecondary": "#A8ADB3", "textTertiary": "#8E939A", "textDisabled": "#575B61", "accent": "#FE8564", "accentHover": "#FFA086", "accentInk": "#180805", "accentFill": "#FE8564", "accentFillHover": "#FFA086", "accentFillInk": "#180805", "blendA": "#4D6379", "blendB": "#5E5E7A", "blendInk": "#FFFFFF", "blendText": "#97AFC8", "danger": "#FF6B8E", "glassTint": "#0C0D0F", "glassSolid": "#181B1E" },
        "light": { "bg": "#F5F6F8", "surface1": "#FFFFFF", "surface2": "#EEF0F3", "surface3": "#E2E5E9", "controlBorder": "#777C81", "text": "#121316", "textSecondary": "#4D5259", "textTertiary": "#5E636A", "textDisabled": "#A3A7AD", "accent": "#B5360D", "accentHover": "#9B2901", "accentInk": "#FFFFFF", "accentFill": "#E74B1C", "accentFillHover": "#F25529", "accentFillInk": "#1C0905", "blendA": "#5B7189", "blendB": "#6C6D8A", "blendInk": "#FFFFFF", "blendText": "#455A70", "danger": "#C0264F", "glassTint": "#FDFDFE", "glassSolid": "#F2F3F6" }
    },
    "lavanda": {
        "dark": { "bg": "#0F0E14", "surface1": "#16151D", "surface2": "#1E1D26", "surface3": "#292732", "controlBorder": "#747183", "text": "#F3F2F9", "textSecondary": "#ADAABC", "textTertiary": "#9290A3", "textDisabled": "#5B5968", "accent": "#71E6C9", "accentHover": "#8FF5DA", "accentInk": "#00110C", "accentFill": "#71E6C9", "accentFillHover": "#8FF5DA", "accentFillInk": "#00110C", "blendA": "#6A4FB1", "blendB": "#2861A9", "blendInk": "#FFFFFF", "blendText": "#B0A2E8", "danger": "#FF6B6B", "glassTint": "#0D0C12", "glassSolid": "#1A1922" },
        "light": { "bg": "#F6F6FB", "surface1": "#FEFEFF", "surface2": "#F0EFF8", "surface3": "#E5E3EF", "controlBorder": "#7B7989", "text": "#131218", "textSecondary": "#524F62", "textTertiary": "#636073", "textDisabled": "#A7A5B5", "accent": "#007060", "accentHover": "#035D4F", "accentInk": "#FFFFFF", "accentFill": "#03927B", "accentFillHover": "#1C9B84", "accentFillInk": "#00140F", "blendA": "#785EC2", "blendB": "#3770BA", "blendInk": "#FFFFFF", "blendText": "#5D4E8D", "danger": "#B92828", "glassTint": "#FDFDFF", "glassSolid": "#F3F3FA" }
    },
    "ambar": {
        "dark": { "bg": "#110E0A", "surface1": "#191611", "surface2": "#221E18", "surface3": "#2D2821", "controlBorder": "#7B7365", "text": "#F6F3ED", "textSecondary": "#B4AB9E", "textTertiary": "#9B9183", "textDisabled": "#615A4F", "accent": "#F5B83D", "accentHover": "#FFC85E", "accentInk": "#180D00", "accentFill": "#F5B83D", "accentFillHover": "#FFC85E", "accentFillInk": "#180D00", "blendA": "#276D4F", "blendB": "#0B6B74", "blendInk": "#FFFFFF", "blendText": "#76BA99", "danger": "#FF6B6B", "glassTint": "#110D08", "glassSolid": "#1E1A14" },
        "light": { "bg": "#F8F6F2", "surface1": "#FFFEFC", "surface2": "#F3EFEA", "surface3": "#E9E4DC", "controlBorder": "#827A6E", "text": "#16130E", "textSecondary": "#5A5042", "textTertiary": "#6B6153", "textDisabled": "#AEA69A", "accent": "#8F5800", "accentHover": "#7B4800", "accentInk": "#FFFFFF", "accentFill": "#B27402", "accentFillHover": "#BC7D18", "accentFillInk": "#190C00", "blendA": "#377B5C", "blendB": "#247A83", "blendInk": "#FFFFFF", "blendText": "#1C6346", "danger": "#B92828", "glassTint": "#FFFDF9", "glassSolid": "#F6F3EE" }
    }
};
// END PRESETS

// BEGIN GLASS
var glass = {
    "dark": {
        "contrast": -0.45,
        "brightness": -0.36,
        "saturation": 0.6,
        "alphas": { "thin": 0.80, "regular": 0.84, "thick": 0.88 },
        "hoverAlpha": 0.055,
        "pageWash": 0.05,
        "chromeWash": 0.44,
        "chrome": 0.78,
        "chromeContrast": 0,
        "chromeBrightness": 0,
        "chromeSaturation": 0.8,
        "control": 0.06,
        "controlHover": 0.11,
        "sheen": 0.10,
        "primary": 0.86
    },
    "light": {
        "contrast": -0.45,
        "brightness": 0.36,
        "saturation": 0.5,
        "alphas": { "thin": 0.84, "regular": 0.87, "thick": 0.90 },
        "hoverAlpha": 0.035,
        "pageWash": 0.04,
        "chromeWash": 0.34,
        "chrome": 0.82,
        "chromeContrast": 0,
        "chromeBrightness": 0,
        "chromeSaturation": 0.7,
        "control": 0.50,
        "controlHover": 0.78,
        "sheen": 0.55,
        "primary": 0.88
    }
};
// END GLASS

var names = ["velo", "cobalto", "atardecer", "grafito", "lavanda", "ambar"]

function resolve(name, dark) {
    const preset = presets[name] || presets.velo
    return dark ? preset.dark : preset.light
}
