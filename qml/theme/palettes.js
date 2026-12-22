.pragma library
.import "trio.js" as Trio
// Colour presets (Theme.palette). A preset is only its trio, in OKLCH: `a` and `b` sit close on the
// wheel and melt into each other (the light behind the app, chosen rows, tiles), `pop` sits across
// from both and stands out (play, progress, hearts, what is on). Every other colour of the app comes
// out of those three through Trio.world(), the same function that turns a cover into the app's
// colours, so a preset and a song obey the same rules (scripts/check_contrast.py, tst_ColorWorld).
// The block between the markers must stay strict JSON: the script reads it.
// BEGIN PRESETS
var presets = {
    "velo":      { "a": { "l": 0.60, "c": 0.120, "h": 255 }, "b": { "l": 0.60, "c": 0.100, "h": 212 }, "pop": { "l": 0.80, "c": 0.160, "h": 152 } },
    "cobalto":   { "a": { "l": 0.60, "c": 0.130, "h": 262 }, "b": { "l": 0.60, "c": 0.120, "h": 298 }, "pop": { "l": 0.80, "c": 0.135, "h": 74 } },
    "atardecer": { "a": { "l": 0.60, "c": 0.130, "h": 355 }, "b": { "l": 0.60, "c": 0.120, "h": 312 }, "pop": { "l": 0.80, "c": 0.140, "h": 64 } },
    "grafito":   { "a": { "l": 0.60, "c": 0.022, "h": 250 }, "b": { "l": 0.60, "c": 0.020, "h": 285 }, "pop": { "l": 0.75, "c": 0.150, "h": 38 } },
    "lavanda":   { "a": { "l": 0.60, "c": 0.120, "h": 296 }, "b": { "l": 0.60, "c": 0.110, "h": 338 }, "pop": { "l": 0.88, "c": 0.115, "h": 88 } },
    "ambar":     { "a": { "l": 0.70, "c": 0.110, "h": 74 },  "b": { "l": 0.70, "c": 0.110, "h": 48 },  "pop": { "l": 0.80, "c": 0.120, "h": 190 } }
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

// Every token of a preset in one mode; worked out once.
var worlds = {}
function resolve(name, dark) {
    const known = presets[name] ? name : "velo"
    const key = known + (dark ? "/dark" : "/light")
    return worlds[key] || (worlds[key] = Trio.world(presets[known], dark))
}
// The preset's own standout colour: the one a cover without a contrast of its own borrows.
function pop(name) {
    const p = (presets[name] || presets.velo).pop
    return Trio.make(p.l, p.c, p.h)
}
