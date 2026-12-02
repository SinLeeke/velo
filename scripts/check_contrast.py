"""Checks WCAG contrast of every color preset in qml/theme/palettes.js (Theme.palette).

Exit 1 (and one line per failure) when a preset breaks a rule:
  - text, textSecondary, textTertiary, accent >= 4.5:1 on bg and surface1-3
  - danger >= 4.5:1 on bg, surface1, surface2 (error text never sits on the pressed surface3)
  - accentInk on accent >= 4.5:1
  - controlBorder and focusRing (= accent) >= 3:1 on bg and surface1-3
  - accent >= 4.5:1 on accentSoft (accent at 14 % / 10 % over bg and surface1)
Usage: python scripts/check_contrast.py
"""
import json
import sys
from pathlib import Path

PALETTES = Path(__file__).resolve().parent.parent / "qml" / "theme" / "palettes.js"
SURFACES = ("bg", "surface1", "surface2", "surface3")
TEXT = ("text", "textSecondary", "textTertiary", "accent")
SOFT_ALPHA = {"dark": 0.14, "light": 0.10}   # Theme.accentSoft


def load():
    src = PALETTES.read_text(encoding="utf-8")
    block = src.split("// BEGIN PRESETS", 1)[1].split("// END PRESETS", 1)[0]
    return json.loads(block[block.index("{"):block.rindex("}") + 1])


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


def check(presets):
    failures = []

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
