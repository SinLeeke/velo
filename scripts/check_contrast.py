"""Checks WCAG contrast of every color preset in qml/theme/palettes.js (Theme.palette).

Exit 1 (and one line per failure) when a preset breaks a rule:
  - text, textSecondary, textTertiary, accent >= 4.5:1 on bg and surface1-3
  - danger >= 4.5:1 on bg, surface1, surface2 (error text never sits on the pressed surface3)
  - accentInk on accent >= 4.5:1
  - controlBorder and focusRing (= accent) >= 3:1 on bg and surface1-3
  - accent >= 4.5:1 on accentSoft (accent at 14 % / 10 % over bg and surface1)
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
import sys
from pathlib import Path

PALETTES = Path(__file__).resolve().parent.parent / "qml" / "theme" / "palettes.js"
SURFACES = ("bg", "surface1", "surface2", "surface3")
TEXT = ("text", "textSecondary", "textTertiary", "accent")
SOFT_ALPHA = {"dark": 0.14, "light": 0.10}   # Theme.accentSoft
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
                need(ratio(c["accentInk"], over(c["accent"], opt["primary"], surf)), 4.5,
                     f"{tag} accentInk on glass primary over {s_name}")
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
