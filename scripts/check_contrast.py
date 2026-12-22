"""Checks WCAG contrast of every colour the app can take (Theme): one song, one light.

A preset (qml/theme/palettes.js) or a cover is only a trio; every other colour comes out of
qml/theme/trio.js. So this runs that very file (with Node) over the six presets and over a sweep
of covers around the whole wheel (dull and vivid, dark and light, with and without a colour of
their own that stands out), in both modes, and checks what comes out.

Exit 1 (and one line per failure) when one of them breaks a rule:
  - text, textSecondary, textTertiary, accent >= 4.5:1 on bg and surface1-3
  - danger >= 4.5:1 on bg, surface1, surface2 (error text never sits on the pressed surface3)
  - accentInk on accent >= 4.5:1
  - controlBorder and focusRing (= accent) >= 3:1 on bg and surface1-3
  - accent >= 4.5:1 on accentSoft (accent at 14 % / 10 % over bg and surface1)
  - accentFill >= 3:1 on bg and surface1-3, accentFillInk on it (and on its hover) >= 4.5:1
  - blendInk >= 4.5:1 on blendA, blendB and halfway; blendText >= 4.5:1 on every surface and on
    `selection` (blendA wash over bg and surface1-2)
  - Theme.pill (satin): text and blendText >= 4.5:1 at rest, its rim >= 3:1 on bg
  - the light (lava.frag): text, textSecondary, textTertiary, accent >= 4.5:1 where it is
    brightest under the page (LIGHT_PAGE), bare and under a control's fill; the same through the
    glass of the frame, over the light's hearts (LIGHT_OPEN, brighter when they are gold)
  - Three colours, two that blend and one that stands out (OKLCH): blendA and blendB at most 60
    degrees of hue and 0.12 of OKLab distance apart; accent and accentFill at least 55 degrees
    and 0.14 away from both blends. (A cover's own blends may be up to 75 degrees apart, and a
    grey one has no hue to compare.)
  - G2 Glass worst-case contrast (over #000000..#FFFFFF shaped by MultiEffect + preset glassTint,
    on thin/regular/thick, thick+hover, glassSolid and pageWash): text, textSecondary,
    textTertiary, accent, danger >= 4.5:1; controlBorder and focusRing >= 3:1
  - G3 Glass chrome (sidebar / player bar: their backdrop is the window scene, so its source is
    bounded by bg under pageWash + chromeWash + tintUi, shaped by its own chromeContrast /
    chromeBrightness, so the cover keeps its colour), the translucent control fills
    (control / controlHover white over every glass surface: text, textSecondary >= 4.5:1,
    accent glyph and focus ring >= 3:1) and the translucent primary
    (accentInk on accent at `primary` over every glass surface), same thresholds
Usage: python scripts/check_contrast.py [covers.json]   (needs node; covers: {name: {base, glow, colors}})
"""
import json
import math
import os
import shutil
import subprocess
import sys
from pathlib import Path

THEME = Path(__file__).resolve().parent.parent / "qml" / "theme"
PALETTES = THEME / "palettes.js"
SURFACES = ("bg", "surface1", "surface2", "surface3")
TEXT = ("text", "textSecondary", "textTertiary", "accent")
SOFT_ALPHA = {"dark": 0.14, "light": 0.10}   # Theme.accentSoft
SELECTION_ALPHA = {"dark": 0.20, "light": 0.12}   # Theme.selection
TINT_ALPHA = {"dark": 0.07, "light": 0.05}   # Theme.tint.alpha («Teñir la interfaz»)
QUIET_CHROME = {"dark": (0.63, 0.06), "light": (0.55, 0.0)}   # Theme.g5.quietChrome: plain, + for gold
PRIMARY_ALPHA = 0.94   # Theme.relief.fill("primary") over glass
GOLD_HEART = 1.70   # lava.frag: how much brighter a gold light's hearts burn
SHEET_LIGHT = {"dark": 0.055, "light": 0.0}   # sheet.frag: white along the top of a sheet

# Runs trio.js as the app does (Qt.rgba / Qt.color are all it needs from Qt).
RUNNER = r"""
const fs = require('fs'), vm = require('vm'), [trio, input] = [process.argv[1], JSON.parse(fs.readFileSync(0, 'utf8'))]
const hex = (s, i) => parseInt(s.slice(i, i + 2), 16) / 255
const Qt = { rgba: (r, g, b, a) => ({ r, g, b, a }), color: s => typeof s === 'string' ? { r: hex(s, 1), g: hex(s, 3), b: hex(s, 5), a: 1 } : s }
const ctx = vm.createContext({ Qt, Math }); vm.runInContext(fs.readFileSync(trio, 'utf8').replace('.pragma library', ''), ctx)
const out = {}, own = ctx.make(input.presets.lavanda.pop.l, input.presets.lavanda.pop.c, input.presets.lavanda.pop.h)
const add = (name, t) => { out[name] = {}; for (const dark of [true, false]) {
  const w = ctx.world(t, dark), c = {}; for (const k in w) if (w[k] && w[k].r !== undefined) c[k] = [w[k].r, w[k].g, w[k].b]
  c.gold = ctx.goldness(w.lightA, w.lightB); c.grey = t.a.c < 0.03 || t.b.c < 0.03; out[name][dark ? 'dark' : 'light'] = c } }
for (const k in input.presets) add(k, input.presets[k])
const cover = (name, base, glow, colors) => add(name, ctx.pick({ base, glow, colors }, own))
for (const k in input.covers) { const c = input.covers[k]; cover('cover ' + k, Qt.color(c.base), Qt.color(c.glow), c.colors) }
const text = c => '#' + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, '0')).join('')
if (!Object.keys(input.covers).length)
  for (let h = 0; h < 360; h += 15) for (const c of [0.02, 0.06, 0.11, 0.18]) for (const l of [0.32, 0.60, 0.85]) for (const other of [0, 40, 130]) {
    const a = ctx.make(l, c, h), b = ctx.make(Math.min(0.9, l + 0.12), c, h + other)
    cover(`sweep h${h} c${c} l${l} +${other}`, a, a, [text(a), text(b)])
  }
console.log(JSON.stringify({ worlds: out, page: vm.runInContext('LIGHT_PAGE', ctx), open: vm.runInContext('LIGHT_OPEN', ctx) }))
"""


def worlds(presets, covers=None):
    """{name: {dark: colours, light: colours}} from trio.js, and the light's two bounds."""
    node = shutil.which("node") or os.path.expandvars(r"%ProgramFiles%\nodejs\node.exe")
    run = subprocess.run([node, "-e", RUNNER, str(THEME / "trio.js")], input=json.dumps({"presets": presets, "covers": covers or {}}),
                         capture_output=True, text=True, encoding="utf-8", check=False)
    if run.returncode:
        raise SystemExit("trio.js did not run: " + run.stderr[-600:])
    return json.loads(run.stdout)


def lamp(colour, lum):
    """The colour of a light at a given luminance (scaled in linear light, as lava.frag does)."""
    lin = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in colour]
    k = lum / max(1e-5, 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2])
    lin = [min(1.0, v * k) for v in lin]
    short = lum - (0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2])   # it burnt out: the rest is white
    if short > 0:
        lin = [v + (1 - v) * short / max(1e-5, 1 - lum + short) for v in lin]
    return [v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055 for v in lin]


def load():
    src = PALETTES.read_text(encoding="utf-8")
    block = src.split("// BEGIN PRESETS", 1)[1].split("// END PRESETS", 1)[0]
    return json.loads(block[block.index("{"):block.rindex("}") + 1])


def load_glass():
    src = PALETTES.read_text(encoding="utf-8")
    block = src.split("// BEGIN GLASS", 1)[1].split("// END GLASS", 1)[0]
    return json.loads(block[block.index("{"):block.rindex("}") + 1])


def shaped(src, contrast, brightness):
    """Both plausible MultiEffect orders (brightness then contrast, or the reverse) per channel."""
    a = [max(0.0, min(1.0, (v - 0.5) * (1.0 + contrast) + 0.5 + brightness)) for v in src]
    b = [max(0.0, min(1.0, (v + brightness - 0.5) * (1.0 + contrast) + 0.5)) for v in src]
    return a, b


def multieffect_extremes(contrast, brightness):
    pts = []
    for src in (0.0, 1.0):
        v1 = max(0.0, min(1.0, (src - 0.5) * (1.0 + contrast) + 0.5 + brightness))
        v2 = max(0.0, min(1.0, (src + brightness - 0.5) * (1.0 + contrast) + 0.5))
        pts.extend(([v1, v1, v1], [v2, v2, v2]))
    return pts


def luminance(c):
    lin = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def ratio(a, b):
    x, y = luminance(a), luminance(b)
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)


def oklab(c):
    r, g, b = (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s)


def apart(a, b):
    """(hue degrees, OKLab distance) between two colours."""
    x, y = oklab(a), oklab(b)
    hue = abs(math.degrees(math.atan2(x[2], x[1]) - math.atan2(y[2], y[1]))) % 360
    return min(hue, 360 - hue), math.dist(x, y)


def over(top, alpha, base):
    return [t * alpha + b * (1 - alpha) for t, b in zip(top, base)]


def check(made, glass=None):
    failures = []
    presets = made["worlds"]
    if glass is None:
        glass = load_glass()

    def need(value, minimum, what):
        if value < minimum:
            failures.append(f"{what}: {value:.2f} < {minimum}")

    for name, modes in presets.items():
        for mode, p in modes.items():
            c = p
            own = " " not in name                 # a preset, not a cover
            tag = f"{name}/{mode}"
            for s in SURFACES:
                need(ratio(c["accentFill"], c[s]), 3, f"{tag} accentFill on {s}")
                need(ratio(c["blendText"], c[s]), 4.5, f"{tag} blendText on {s}")
                if s != "surface3":
                    wash = over(c["blendA"], SELECTION_ALPHA[mode], c[s])
                    for t in ("blendText", "text", "textSecondary"):
                        need(ratio(c[t], wash), 4.5, f"{tag} {t} on selection/{s}")
                    need(ratio(c["accent"], wash), 3, f"{tag} focusRing on selection/{s}")
            for fill in ("accentFill", "accentFillHover"):
                need(ratio(c["accentFillInk"], c[fill]), 4.5, f"{tag} accentFillInk on {fill}")
            for k in range(5):
                need(ratio(c["blendInk"], over(c["blendB"], k / 4, c["blendA"])), 4.5,
                     f"{tag} blendInk at {k * 25} % of blendA-blendB")
            # Theme.pill: action pills and chips must read as buttons on the page.
            dark = mode == "dark"
            rim = over(c["blendText"], 0.60, c["bg"]) if dark else c["controlBorder"]
            for fill, pill in (("fill", c["satin"]), ("fillHover", c["satinHover"])):
                need(ratio(c["text"], pill), 4.5, f"{tag} text on pill {fill}")
                need(ratio(c["blendText"], pill), 4.5 if fill == "fill" else 3, f"{tag} blendText on pill {fill}")
            need(ratio(rim, c["bg"]), 3, f"{tag} pill rim on bg")
            hue, distance = apart(c["blendA"], c["blendB"])
            if own or not c["grey"]:
                need((60 if own else 77) - hue, 0, f"{tag} blendA and blendB do not blend (hue {hue:.0f})")
            if own:
                need(0.12 - distance, 0, f"{tag} blendA and blendB do not blend (distance {distance:.2f})")
            for pop in ("accent", "accentFill"):
                for blend in ("blendA", "blendB"):
                    hue, distance = apart(c[pop], c[blend])
                    if own or not c["grey"]:
                        need(hue, 55 if own else 50, f"{tag} {pop} does not stand out from {blend} (hue)")
                    need(distance, 0.14 if own else 0.08, f"{tag} {pop} does not stand out from {blend} (distance)")

            # The light: under the page it is held at LIGHT_PAGE; behind the frame's glass it burns.
            opt = glass[mode]
            white = [1.0, 1.0, 1.0]
            hearts = made["open"][mode] * (1 + (GOLD_HEART - 1) * c["gold"] if dark else 1)
            plain, more = QUIET_CHROME[mode]
            lit = []
            for beam in ("lightA", "lightB"):
                page = lamp(c[beam], made["page"][mode])
                lit.append((f"the light {beam} under the page", page))
                for fill in ("control", "controlHover"):
                    lit.append((f"a {fill} over the light {beam}", over(white, opt[fill], page)))
                sheet = over(c["glassTint"], plain + more * c["gold"], lamp(c[beam], hearts))
                lit.append((f"the frame's glass over {beam}", over(white, SHEET_LIGHT[mode], sheet)))
            for where, ground in lit:
                plain_ground = "control" not in where
                for t in TEXT if plain_ground else ("text", "textSecondary"):
                    need(ratio(c[t], ground), 4.5, f"{tag} {t} on {where}")
                need(ratio(c["accent"], ground), 3, f"{tag} focusRing on {where}")
            for s in SURFACES:
                for t in TEXT:
                    need(ratio(c[t], c[s]), 4.5, f"{tag} {t} on {s}")
                need(ratio(c["controlBorder"], c[s]), 3, f"{tag} controlBorder on {s}")
                need(ratio(c["accent"], c[s]), 3, f"{tag} focusRing on {s}")
                if s != "surface3":
                    need(ratio(c["danger"], c[s]), 4.5, f"{tag} danger on {s}")
            need(ratio(c["accentInk"], c["accent"]), 4.5, f"{tag} accentInk on accent")
            for s in ("bg", "surface1"):
                soft = over(c["accent"], SOFT_ALPHA[mode], c[s])
                need(ratio(c["accent"], soft), 4.5, f"{tag} accent on accentSoft/{s}")

            # G2: worst-case Glass contrast across thin/regular/thick, hover, solid fallback and page wash.
            extremes = multieffect_extremes(opt["contrast"], opt["brightness"])
            hover_base = [1.0, 1.0, 1.0] if mode == "dark" else [0.0, 0.0, 0.0]
            glass_surfaces = [("glassSolid", c["glassSolid"])]
            for layer_name, alpha in opt["alphas"].items():
                for idx, ext in enumerate(extremes):
                    comp = over(c["glassTint"], alpha, ext)
                    glass_surfaces.append((f"glass.{layer_name}[ext{idx}]", comp))
                    if layer_name == "thick":
                        hov = over(hover_base, opt["hoverAlpha"], comp)
                        glass_surfaces.append((f"glass.thick+hover[ext{idx}]", hov))
            for idx, src_extreme in enumerate(([0.0, 0.0, 0.0], [1.0, 1.0, 1.0])):
                glass_surfaces.append((f"glass.pageWash[ext{idx}]", over(src_extreme, opt["pageWash"], c["bg"])))
            # G3: chrome samples only the window scene (bg + cover washes), never page text.
            keep = (1 - opt["pageWash"]) * (1 - opt["chromeWash"]) * (1 - TINT_ALPHA[mode])
            for idx, src in enumerate(([v * keep for v in c["bg"]], [1 - (1 - v) * keep for v in c["bg"]])):
                for order, sh in enumerate(shaped(src, opt["chromeContrast"], opt["chromeBrightness"])):
                    glass_surfaces.append((f"glass.chrome[src{idx}.{order}]", over(c["glassTint"], opt["chrome"], sh)))
            # G3 controls (chips, search, buttons) on any glass surface but a hovered row: their
            # labels are text / textSecondary (>= 4.5:1); accent there is a glyph or the focus ring
            # (>= 3:1; a selected control sits on accentSoft, checked above).
            for s_name, surf in glass_surfaces:
                if "+hover" in s_name:
                    continue
                for fill in ("control", "controlHover"):
                    under = over(white, opt[fill], surf)
                    for t in ("text", "textSecondary"):
                        need(ratio(c[t], under), 4.5, f"{tag} {t} on {s_name}+{fill}")
                    need(ratio(c["accent"], under), 3, f"{tag} accent glyph / focusRing on {s_name}+{fill}")
                need(ratio(c["accentFillInk"], over(c["accentFill"], max(PRIMARY_ALPHA, opt["primary"]), surf)), 4.5,
                     f"{tag} accentFillInk on glass primary over {s_name}")
            for s_name, surf in glass_surfaces:
                for t in TEXT + ("danger",):
                    need(ratio(c[t], surf), 4.5, f"{tag} {t} on {s_name}")
                need(ratio(c["controlBorder"], surf), 3, f"{tag} controlBorder on {s_name}")
                need(ratio(c["accent"], surf), 3, f"{tag} focusRing on {s_name}")
    return failures


def main():
    covers = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")) if len(sys.argv) > 1 else None
    presets = load()
    made = worlds(presets, covers)
    failures = check(made)
    for line in failures[:200]:
        print("FAIL", line)
    print(f"{len(presets)} presets, {len(made['worlds']) - len(presets)} covers, {len(failures)} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
