"""Checks WCAG contrast of every color preset in qml/theme/palettes.js (Theme.palette).

Exit 1 (and one line per failure) when a preset breaks a rule:
  - text, textSecondary, textTertiary, accent >= 4.5:1 on bg and surface1-3
  - danger >= 4.5:1 on bg, surface1, surface2 (error text never sits on the pressed surface3)
  - accentInk on accent >= 4.5:1
  - controlBorder and focusRing (= accent) >= 3:1 on bg and surface1-3
  - accent >= 4.5:1 on accentSoft (accent at 14 % / 10 % over bg and surface1)
  - accentFill >= 3:1 on bg and surface1-3, accentFillInk on it (and on its hover) >= 4.5:1
  - blendInk >= 4.5:1 on blendA, blendB and halfway; blendText >= 4.5:1 on every surface and on
    `selection` (blendA wash over bg and surface1-2)
  - Theme.pill (blendA wash over bg): text and blendText >= 4.5:1 at rest, its rim >= 3:1 on bg
  - Three colours, two that blend and one that stands out (OKLCH): blendA and blendB at most 60
    degrees of hue and 0.12 of OKLab distance apart; accent and accentFill at least 55 degrees
    and 0.14 away from both blends
  - G2 Glass worst-case contrast (over #000000..#FFFFFF shaped by MultiEffect + preset glassTint,
    on thin/regular/thick, thick+hover, glassSolid and pageWash): text, textSecondary,
    textTertiary, accent, danger >= 4.5:1; controlBorder and focusRing >= 3:1
  - G3 Glass chrome (sidebar / player bar: their backdrop is the window scene, so its source is
    bounded by bg under pageWash + chromeWash + tintUi, shaped by its own chromeContrast /
    chromeBrightness, so the cover keeps its colour), the translucent control fills
    (control / controlHover white over every glass surface: text, textSecondary >= 4.5:1,
    accent glyph and focus ring >= 3:1) and the translucent primary
    (accentInk on accent at `primary` over every glass surface), same thresholds
Usage: python scripts/check_contrast.py
"""
import json
import math
import sys
from pathlib import Path

PALETTES = Path(__file__).resolve().parent.parent / "qml" / "theme" / "palettes.js"
SURFACES = ("bg", "surface1", "surface2", "surface3")
TEXT = ("text", "textSecondary", "textTertiary", "accent")
SOFT_ALPHA = {"dark": 0.14, "light": 0.10}   # Theme.accentSoft
SELECTION_ALPHA = {"dark": 0.22, "light": 0.12}   # Theme.selection
TINT_ALPHA = {"dark": 0.07, "light": 0.05}   # Theme.tint.alpha («Teñir la interfaz»)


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


def rgb(hex_color):
    h = hex_color.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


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


def check(presets, glass=None):
    failures = []
    if glass is None:
        glass = load_glass()

    def need(value, minimum, what):
        if value < minimum:
            failures.append(f"{what}: {value:.2f} < {minimum}")

    for name, modes in presets.items():
        for mode, p in modes.items():
            c = {k: rgb(v) for k, v in p.items()}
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
            rim = over(c["blendText"], 0.60, c["bg"]) if dark else over(c["blendA"], 0.80, c["bg"])
            for name, share in (("fill", 0.30 if dark else 0.12), ("fillHover", 0.48 if dark else 0.24)):
                pill = over(c["blendA"], share, c["bg"])
                need(ratio(c["text"], pill), 4.5, f"{tag} text on pill {name}")
                need(ratio(c["blendText"], pill), 4.5 if name == "fill" else 3, f"{tag} blendText on pill {name}")
            need(ratio(rim, c["bg"]), 3, f"{tag} pill rim on bg")
            hue, distance = apart(c["blendA"], c["blendB"])
            need(60 - hue, 0, f"{tag} blendA and blendB do not blend (hue {hue:.0f})")
            need(0.12 - distance, 0, f"{tag} blendA and blendB do not blend (distance {distance:.2f})")
            for pop in ("accent", "accentFill"):
                for blend in ("blendA", "blendB"):
                    hue, distance = apart(c[pop], c[blend])
                    need(hue, 55, f"{tag} {pop} does not stand out from {blend} (hue)")
                    need(distance, 0.14, f"{tag} {pop} does not stand out from {blend} (distance)")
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
            opt = glass[mode]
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
            white = [1.0, 1.0, 1.0]
            for s_name, surf in glass_surfaces:
                if "+hover" in s_name:
                    continue
                for fill in ("control", "controlHover"):
                    under = over(white, opt[fill], surf)
                    for t in ("text", "textSecondary"):
                        need(ratio(c[t], under), 4.5, f"{tag} {t} on {s_name}+{fill}")
                    need(ratio(c["accent"], under), 3, f"{tag} accent glyph / focusRing on {s_name}+{fill}")
                need(ratio(c["accentFillInk"], over(c["accentFill"], opt["primary"], surf)), 4.5,
                     f"{tag} accentFillInk on glass primary over {s_name}")
            for s_name, surf in glass_surfaces:
                for t in TEXT + ("danger",):
                    need(ratio(c[t], surf), 4.5, f"{tag} {t} on {s_name}")
                need(ratio(c["controlBorder"], surf), 3, f"{tag} controlBorder on {s_name}")
                need(ratio(c["accent"], surf), 3, f"{tag} focusRing on {s_name}")
    return failures


def main():
    presets = load()
    failures = check(presets)
    for line in failures:
        print("FAIL", line)
    print(f"{len(presets)} presets, {len(failures)} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
