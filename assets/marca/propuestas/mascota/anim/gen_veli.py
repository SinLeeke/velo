"""Veli, pixel-art sprites for Velo's in-window mascot.

Reproducible: `python assets/marca/propuestas/mascota/anim/gen_veli.py` (Python 3 + Pillow + numpy).

Shapes come from the vector proposals (../neutra.svg, ../celebrando.svg): the paths are flattened,
transformed per frame (squash, tilt, wing and leg poses), rasterised at 4x and reduced by majority
vote to 48x48 with no antialias, then outlined and shaded. Face, Zzz, notes and dots are drawn in
pixel space. The celebrate sparkle is pixelfx `pickups/veli-burst` (MIT, Hugo Duprez's pickup),
rendered once with Velo's blues into fx/veli-burst.png and recoloured here.

Outputs
  qml/icons/mascot/<state>.png + .json  one horizontal strip per state (what the app loads)
  qml/components/mascot/sheets.js       frames / fps / loop / pivot table for Mascot.qml
  anim/gif/<state>.gif                  x4 previews (dark and light side by side)
  anim/preview.png                      every state at x6 on #0E1512 and #F4F7F5
  anim/frames.png                       every frame at x3 (review sheet)
"""
import json
import math
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[4]
OUT_APP = REPO / "qml" / "icons" / "mascot"
OUT_JS = REPO / "qml" / "components" / "mascot" / "sheets.js"
FX = HERE / "fx" / "veli-burst.png"

W = H = 48          # logical frame
K = 4               # supersampling for the majority vote
S = 0.2             # svg units -> logical px
CX, FEET = 123, 216  # svg point mapped to the pivot (24, 46)
PIVOT = (24, 46)

C = {
    "body": "#B9EBFF", "belly": "#EDF9FF", "wing": "#4677CB", "tip": "#375391", "leg": "#6888D8",
    "ink": "#202E54", "cush": "#879BF4", "glow": "#DCE4FF", "shade": "#8CCDEB", "bshade": "#CDEAF7",
    "pink": "#EB927D", "white": "#FFFFFF",
}

# --- shapes (absolute svg paths from the proposals) -------------------------------------------
P = {
    "leg_l": "M96 190 H110 L111 207 L96 216 H80 Q76 216 79 211 L94 202 Z",
    "leg_r": "M147 190 H160 L164 203 L176 210 Q180 216 172 216 H157 L146 209 Z",
    "body": "M54 152 C54 110 73 80 113 70 C135 65 161 66 193 43 C202 75 192 96 174 110 C186 122 193 136 193 154 "
            "C193 181 173 201 137 205 C98 210 56 196 54 163 Z",
    "belly": "M108 125 C126 113 156 112 174 119 C189 132 195 151 189 169 C180 192 158 199 135 198 C111 197 98 183 "
             "96 164 C95 149 99 135 108 125 Z",
    "wing": "M82 139 Q67 148 32 149 Q40 176 66 178 L84 166 Z",
    "wing_tip": "M42 155 L77 153 L65 167 Z",
    "wing_ol": "M83 143 Q67 101 23 96 Q18 128 48 150 L81 166 Z",
    "wing_or": "M181 141 Q202 108 228 105 Q232 132 206 153 L184 164 Z",
    "wing_otip": "M27 107 L77 152 L60 152 Z",
    "band": "M63 139 V113 C63 76 87 50 121 47 C156 44 185 68 191 101 L181 107 C178 76 152 55 123 58 C93 60 75 83 "
            "75 114 V138 Z",
    "cup_r": "M176 101 Q186 96 193 106 Q200 118 197 134 Q196 142 188 145 L181 144 Q182 124 176 101 Z",
    "cup_l": "M64 117 L73 114 Q82 112 86 121 L92 148 Q94 157 86 161 L75 165 Q66 167 63 157 L56 133 Q54 122 64 117 Z",
    "cush": "M63 124 L70 121 Q74 120 75 125 L82 152 Q83 155 79 157 L73 159 Q70 160 69 156 L62 131 Q60 126 63 124 Z",
}


def flatten(d, steps=10):
    toks = re.findall(r"[MHVLQCZ]|-?\d+(?:\.\d+)?", d)
    pts, i, cmd, cur = [], 0, None, (0.0, 0.0)
    while i < len(toks):
        if toks[i].isalpha():
            cmd = toks[i]; i += 1
            if cmd == "Z":
                continue
        n = lambda k: float(toks[i + k])
        if cmd in "ML":
            cur = (n(0), n(1)); pts.append(cur); i += 2
        elif cmd == "H":
            cur = (n(0), cur[1]); pts.append(cur); i += 1
        elif cmd == "V":
            cur = (cur[0], n(0)); pts.append(cur); i += 1
        elif cmd == "Q":
            p0, p1, p2 = cur, (n(0), n(1)), (n(2), n(3))
            for s in range(1, steps + 1):
                t = s / steps
                pts.append(((1-t)**2*p0[0] + 2*(1-t)*t*p1[0] + t*t*p2[0], (1-t)**2*p0[1] + 2*(1-t)*t*p1[1] + t*t*p2[1]))
            cur = p2; i += 4
        elif cmd == "C":
            p0, p1, p2, p3 = cur, (n(0), n(1)), (n(2), n(3)), (n(4), n(5))
            for s in range(1, steps + 1):
                t = s / steps; u = 1 - t
                pts.append((u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0],
                            u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1]))
            cur = p3; i += 6
        else:
            i += 1
    return pts


SH = {k: flatten(v) for k, v in P.items()}


def rot(pts, deg, c):
    a = math.radians(deg); ca, sa = math.cos(a), math.sin(a)
    return [(c[0] + (x-c[0])*ca - (y-c[1])*sa, c[1] + (x-c[0])*sa + (y-c[1])*ca) for x, y in pts]


def move(pts, dx, dy):
    return [(x+dx, y+dy) for x, y in pts]


def body_xf(f):
    """Squash about the feet, tilt about the hips, then lift."""
    sx, sy, r, dx, dy = f.get("sx", 1), f.get("sy", 1), f.get("rot", 0), f.get("dx", 0), f.get("dy", 0)
    def xf(pts):
        pts = [(CX + (x-CX)*sx, FEET + (y-FEET)*sy) for x, y in pts]
        return move(rot(pts, r, (CX, 205)), dx, dy)
    return xf


def to_px(x, y):
    return (PIVOT[0] + (x - CX)*S, PIVOT[1] + (y - FEET)*S)


def legs(f):
    kind, ph = f.get("legs", "stand"), f.get("ph", 0.0)
    l, r = SH["leg_l"], SH["leg_r"]
    hl, hr = (103, 192), (153, 192)
    if kind == "walk":
        s = math.sin(ph*2*math.pi)
        l = move(rot(l, 14*s, hl), 0, -max(0, s)*9)
        r = move(rot(r, -14*s, hr), 0, -max(0, -s)*9)
    elif kind == "dangle":   # sitting on the bar edge: legs hang and swing
        s = math.sin(ph*2*math.pi)
        l = move(rot(l, 20*s, hl), 0, -12)
        r = move(rot(r, 20*s, hr), 0, -12)
    elif kind == "kick":
        s = math.sin(ph*2*math.pi)
        l = move(rot(l, 35*s, hl), 0, 6)
        r = move(rot(r, -35*s, hr), 0, 6)
    elif kind == "hang":     # falling: legs loose and a little apart
        l = move(rot(l, 18, hl), -4, 6)
        r = move(rot(r, -18, hr), 4, 6)
    elif kind == "tuck":
        l = move(rot(l, -40, hl), 6, -10)
        r = move(rot(r, -40, hr), 0, -10)
    elif kind == "squat":
        l = move(l, -6, 0)
        r = move(r, 6, 0)
    jump = f.get("dy", 0) if f.get("legs_follow", True) else 0
    return move(l, f.get("dx", 0), min(0, jump)), move(r, f.get("dx", 0), min(0, jump))


def draw_frame(f):
    big = Image.new("RGBA", (W*K, H*K), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    fill = lambda pts, col: d.polygon([(to_px(x, y)[0]*K, to_px(x, y)[1]*K) for x, y in pts], fill=col)
    xf = body_xf(f)
    ll, lr = legs(f)
    fill(ll, C["leg"]); fill(lr, C["leg"])
    fill(xf(SH["body"]), C["body"])
    fill(xf(SH["belly"]), C["belly"])
    wing, wa = f.get("wing", "fold"), f.get("wa", 0)
    if wing == "fold":
        fill(xf(rot(SH["wing"], wa, (84, 150))), C["wing"])
        fill(xf(rot(SH["wing_tip"], wa, (84, 150))), C["tip"])
    else:
        fill(xf(rot(SH["wing_ol"], wa, (83, 150))), C["wing"])
        fill(xf(rot(SH["wing_otip"], wa, (83, 150))), C["tip"])
        if wing == "open":  # "wave" raises only the near wing
            fill(xf(rot(SH["wing_or"], -wa, (183, 150))), C["wing"])
    fill(xf(SH["band"]), C["ink"])
    fill(xf(SH["cup_r"]), C["wing"])
    fill(xf(SH["cup_l"]), C["ink"])
    fill(xf(SH["cush"]), C["glow"] if f.get("glow") else C["cush"])
    img = reduce_majority(big)
    face(img, f, xf)
    outline_and_shade(img)
    for e in f.get("fx", []):
        glyph(img, *e)
    return img


def reduce_majority(big):
    a = np.array(big).reshape(H, K, W, K, 4).transpose(0, 2, 1, 3, 4).reshape(H, W, K*K, 4)
    out = np.zeros((H, W, 4), np.uint8)
    for y in range(H):
        for x in range(W):
            cell = a[y, x]
            op = cell[cell[:, 3] > 0]
            if len(op) * 2 >= K*K:
                vals, counts = np.unique(op.view(np.uint32).ravel(), return_counts=True)
                out[y, x] = np.frombuffer(np.uint32(vals[counts.argmax()]).tobytes(), np.uint8)
    return Image.fromarray(out, "RGBA")


def hexrgb(h, a=255):
    h = h.lstrip("#"); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def put(img, x, y, col):
    if 0 <= x < W and 0 <= y < H:
        img.putpixel((int(x), int(y)), hexrgb(col) if isinstance(col, str) else col)


def face(img, f, xf):
    eyes, mouth = f.get("eyes", "open"), f.get("mouth", "closed")
    lx, ly = f.get("look", (0, 0))
    for ex, ey in ((121, 139), (163, 135)):
        px, py = to_px(*xf([(ex, ey)])[0])
        x, y = int(round(px - 1)) + lx, int(round(py - 1.5)) + ly
        ink = C["ink"]
        if eyes in ("open", "wide", "up", "sad"):
            hgt = 4 if eyes == "wide" else 3
            for yy in range(hgt):
                for xx in range(2 if eyes != "wide" else 3):
                    put(img, x + xx - (1 if eyes == "wide" else 0), y + yy - (1 if eyes == "wide" else 0), ink)
            put(img, x + (1 if eyes != "wide" else 0), y - (1 if eyes == "wide" else 0), C["white"])
            if eyes == "sad":   # brow tilted down to the outside
                put(img, x - 1, y - 2, ink); put(img, x, y - 2, ink); put(img, x + 1, y - 3, ink)
        elif eyes == "blink":
            put(img, x, y + 2, ink); put(img, x + 1, y + 2, ink)
        elif eyes == "closed":   # content, listening: a smile-shaped lid
            put(img, x - 1, y + 1, ink); put(img, x, y + 2, ink); put(img, x + 1, y + 2, ink); put(img, x + 2, y + 1, ink)
        elif eyes == "happy":    # ^ ^
            put(img, x - 1, y + 2, ink); put(img, x, y + 1, ink); put(img, x + 1, y + 1, ink); put(img, x + 2, y + 2, ink)
        elif eyes == "squeeze":  # > <
            put(img, x, y, ink); put(img, x + 1, y + 1, ink); put(img, x, y + 2, ink)
    mx, my = to_px(*xf([(144, 156)])[0])
    x, y = int(round(mx - 2)), int(round(my - 1))
    if mouth == "closed":
        for xx in range(4):
            put(img, x + xx, y, C["ink"])
        put(img, x + 1, y + 1, C["ink"]); put(img, x + 2, y + 1, C["ink"])
    elif mouth in ("open", "wide"):
        hh = 3 if mouth == "open" else 4
        for yy in range(hh):
            for xx in range(4):
                put(img, x + xx, y + yy, C["ink"])
        for yy in range(1, hh):
            put(img, x + 1, y + yy, C["pink"]); put(img, x + 2, y + yy, C["pink"])
        if mouth == "wide":
            put(img, x + 1, y + 1, C["ink"]); put(img, x + 2, y + 1, C["ink"])


def outline_and_shade(img):
    a = np.array(img)
    op = a[:, :, 3] > 0
    body = np.all(a[:, :, :3] == hexrgb(C["body"])[:3], axis=2)
    belly = np.all(a[:, :, :3] == hexrgb(C["belly"])[:3], axis=2)
    below_empty = np.zeros_like(op); below_empty[:-1] = ~op[1:]; below_empty[-1] = True
    right_empty = np.zeros_like(op); right_empty[:, :-1] = ~op[:, 1:]
    # light from the top left: one darker step on the lower right rim
    a[body & (below_empty | right_empty)] = hexrgb(C["shade"])
    under = np.zeros_like(op); under[:-2] = ~np.all(a[2:, :, :3] == hexrgb(C["belly"])[:3], axis=2)
    a[belly & below_empty] = hexrgb(C["bshade"])
    ring = np.zeros_like(op)
    ring[1:] |= op[:-1]; ring[:-1] |= op[1:]; ring[:, 1:] |= op[:, :-1]; ring[:, :-1] |= op[:, 1:]
    a[ring & ~op] = hexrgb(C["ink"])
    img.paste(Image.fromarray(a, "RGBA"))


GLYPHS = {
    "z": ["###", "..#", ".#.", "###"],
    "Z": ["####", "...#", "..#.", ".#..", "####"],
    "note": [".##", ".#.", ".#.", "##.", "##."],
    "bang": ["#", "#", "#", ".", "#"],
    "dot": ["##", "##"],
    "tear": [".#.", "###", "###"],
    "spark": [".#.", "###", ".#."],
    "spark5": ["..#..", "..#..", "##.##", "..#..", "..#.."],
    "heart": ["#.#", "###", ".#."],
}


def glyph(img, name, x, y, col="#879BF4"):
    rows = GLYPHS[name]
    pts = {(xx, yy) for yy, r in enumerate(rows) for xx, ch in enumerate(r) if ch == "#"}
    for (xx, yy) in pts:
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            q = (xx + ox, yy + oy)
            if q not in pts and 0 <= x + q[0] < W and 0 <= y + q[1] < H and img.getpixel((x + q[0], y + q[1]))[3] == 0:
                put(img, x + q[0], y + q[1], C["ink"])
    for (xx, yy) in pts:
        put(img, x + xx, y + yy, col)


# --- sparkle from pixelfx ------------------------------------------------------------------
def burst_frames():
    sheet = Image.open(FX).convert("RGBA")
    meta = {"frames": 31, "cols": 6, "size": 64}
    out = []
    for i in range(meta["frames"]):
        c, r = i % meta["cols"], i // meta["cols"]
        fr = sheet.crop((c*64, r*64, c*64 + 64, r*64 + 64)).crop((8, 10, 56, 58))
        a = np.array(fr)
        lum = a[:, :, :3].max(axis=2)
        keep = a[:, :, 3] >= 110
        res = np.zeros_like(a)
        res[keep & (lum >= 200)] = hexrgb("#879BF4")
        res[keep & (lum < 200)] = hexrgb("#4677CB")
        res[keep & (lum >= 245) & (a[:, :, 3] >= 230)] = hexrgb("#FFFFFF")
        out.append(Image.fromarray(res, "RGBA"))
    return out


def with_back(front, back):
    """Sparkle behind the bird; its white core gets an ink rim so it reads on light themes."""
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    b = np.array(back)
    white = np.all(b == hexrgb("#FFFFFF"), axis=2)
    rim = np.zeros_like(white)
    rim[1:] |= white[:-1]; rim[:-1] |= white[1:]; rim[:, 1:] |= white[:, :-1]; rim[:, :-1] |= white[:, 1:]
    b[rim & (b[:, :, 3] == 0)] = hexrgb("#4677CB")
    out.alpha_composite(Image.fromarray(b, "RGBA"))
    out.alpha_composite(front)
    return out


# --- states ---------------------------------------------------------------------------------
def cyc(n):
    return [i / n for i in range(n)]


def st_idle():
    fr = []
    for i, t in enumerate(cyc(8)):
        b = math.sin(t*2*math.pi)
        fr.append(dict(sy=1 + 0.025*b, sx=1 - 0.012*b, wa=4*b, eyes="blink" if i == 5 else "open"))
    return fr


def st_walk():
    fr = []
    for t in cyc(8):
        s = math.sin(t*4*math.pi)
        fr.append(dict(legs="walk", ph=t, dy=-abs(s)*5, rot=4, wa=6*abs(s), sy=1 - 0.02*abs(s)))
    return fr


def st_listen():
    fr = []
    for i, t in enumerate(cyc(8)):
        n = math.sin(t*2*math.pi)
        nod = max(0, math.sin(t*4*math.pi))
        fx = [("note", 39, int(9 - 6*t) % 10 + 2, "#879BF4")] if i % 4 < 3 else []
        fr.append(dict(eyes="closed", rot=3 + 4*nod, dy=nod*2, sy=1 - 0.02*nod, wa=3*n, fx=fx))
    return fr


def st_dance():
    fr = []
    for i, t in enumerate(cyc(8)):
        s = math.sin(t*2*math.pi)
        hop = abs(math.sin(t*4*math.pi))
        fx = [("note", 4 if i < 4 else 40, 6 + (i % 4), "#879BF4")]
        fr.append(dict(rot=9*s, dy=-hop*12, sy=1 + 0.05*hop - 0.06*(1 - hop), sx=1 - 0.03*hop + 0.04*(1 - hop),
                       wing="open", wa=-20 + 30*hop, legs="walk", ph=t*2, eyes="happy", mouth="open" if i % 2 else "closed",
                       fx=fx))
    return fr


def st_celebrate(burst):
    seq = [  # anticipation, launch, apex with wings open, fall, land squash, settle
        dict(sy=0.86, sx=1.08, legs="squat", eyes="happy"),
        dict(sy=1.12, sx=0.94, dy=-14, wing="open", wa=-10, eyes="happy", mouth="open"),
        dict(sy=1.08, sx=0.96, dy=-30, wing="open", wa=10, eyes="happy", mouth="wide"),
        dict(dy=-36, wing="open", wa=18, eyes="happy", mouth="wide"),
        dict(dy=-36, wing="open", wa=8, eyes="happy", mouth="wide"),
        dict(dy=-30, wing="open", wa=-6, eyes="happy", mouth="open"),
        dict(sy=1.06, sx=0.97, dy=-16, wing="open", wa=-16, eyes="happy", mouth="open"),
        dict(sy=0.82, sx=1.12, legs="squat", wing="open", wa=-24, eyes="happy", mouth="open"),
        dict(sy=1.04, sx=0.98, wa=8, eyes="happy"),
        dict(sy=0.98, sx=1.01, wa=2, eyes="happy"),
        dict(eyes="happy"),
        dict(eyes="open"),
    ]
    out = []
    for i, f in enumerate(seq):
        img = draw_frame(f)
        bi = int(round((i - 1) * 2.4))  # the burst pops on take-off, opens around the apex
        out.append(with_back(img, burst[bi]) if 0 <= bi < len(burst) else img)
    return out


def st_wave():
    fr = []
    for i, t in enumerate(cyc(8)):
        s = math.sin(t*4*math.pi)
        fr.append(dict(wing="wave", wa=6 + 18*s, rot=-3, eyes="happy" if i not in (6,) else "open", mouth="open" if i % 4 < 2 else "closed",
                       sy=1 + 0.02*s))
    return fr


def st_sleep():
    fr = []
    for i, t in enumerate(cyc(6)):
        b = math.sin(t*2*math.pi)
        zs = [("z", 34 + i % 3, 12 - (i * 2) % 8, "#879BF4")]
        if i >= 3:
            zs.append(("Z", 38, 3 + (i - 3), "#879BF4"))
        fr.append(dict(sy=0.9 + 0.025*b, sx=1.04, rot=-4, dy=2, eyes="closed", wa=-6, legs="squat", fx=zs))
    return fr


def st_yawn():
    seq = [("open", "closed", 0, 1.0), ("blink", "open", -2, 1.03), ("closed", "wide", -4, 1.07), ("closed", "wide", -5, 1.08),
           ("closed", "wide", -5, 1.08), ("closed", "open", -3, 1.04), ("blink", "closed", 0, 0.98), ("open", "closed", 0, 1.0)]
    return [dict(eyes=e, mouth=m, rot=r, sy=s, sx=2 - s, wa=20 if m == "wide" else 0) for e, m, r, s in seq]


def st_surprise():
    seq = [dict(sy=0.9, sx=1.05, eyes="wide"), dict(sy=1.14, sx=0.93, dy=-12, eyes="wide", mouth="open", wing="open", wa=10,
                                                     fx=[("bang", 40, 2, "#879BF4")]),
           dict(sy=1.08, dy=-14, eyes="wide", mouth="open", wing="open", wa=16, fx=[("bang", 40, 1, "#879BF4")]),
           dict(dy=-6, eyes="wide", mouth="open", wa=10, fx=[("bang", 40, 2, "#879BF4")]),
           dict(sy=0.9, sx=1.05, eyes="wide", fx=[("bang", 40, 3, "#879BF4")]),
           dict(eyes="wide")]
    return seq


def st_sad():
    fr = []
    for i, t in enumerate(cyc(8)):
        b = math.sin(t*2*math.pi)
        fx = [("tear", 18, 22 + i, "#B9EBFF")] if 2 <= i <= 6 else []
        fr.append(dict(sy=0.95 + 0.01*b, sx=1.02, rot=-5, dy=1, wa=-14, eyes="sad", look=(0, 1), fx=fx))
    return fr


def st_think():
    fr = []
    for i in range(8):
        dots = [("dot", 33 + 4*k, 6, "#879BF4") for k in range(min(3, i // 2 + 1))] if i < 7 else []
        fr.append(dict(rot=-6, eyes="up", look=(1, -1), wa=30 if i % 4 < 2 else 26, fx=dots))
    return fr


def st_talk():
    fr = []
    for i in range(6):
        fr.append(dict(mouth=["open", "closed", "wide", "closed", "open", "closed"][i], glow=i % 2 == 0,
                       dy=-1 if i % 3 == 0 else 0, wa=10 if i in (2, 3) else 0, eyes="open" if i != 4 else "happy"))
    return fr


def st_grabbed():
    fr = []
    for i, t in enumerate(cyc(6)):
        s = math.sin(t*2*math.pi)
        fr.append(dict(sy=1.08, sx=0.95, legs="kick", ph=t, wing="open", wa=28 if i % 2 else -18, eyes="squeeze",
                       mouth="open", rot=4*s, legs_follow=False))
    return fr


def st_fall():
    return [dict(wing="open", wa=32 + 6*(i % 2), legs="hang", eyes="wide", mouth="open", sy=1.04, sx=0.97) for i in range(4)]


def st_land():
    return [dict(sy=0.78, sx=1.16, legs="squat", wa=-20, eyes="squeeze"), dict(sy=0.9, sx=1.06, legs="squat", wa=-8, eyes="blink"),
            dict(sy=1.05, sx=0.97, wa=6), dict()]


def st_sit():
    fr = []
    for i, t in enumerate(cyc(8)):
        b = math.sin(t*2*math.pi)
        fr.append(dict(legs="dangle", ph=t, dy=-30, legs_follow=False, sy=0.94 + 0.015*b, sx=1.03, eyes="blink" if i == 6 else "open", wa=-4))
    return fr


def st_fly():
    fr = []
    for i, t in enumerate(cyc(6)):
        s = math.sin(t*2*math.pi)
        fr.append(dict(wing="open", wa=34*s, rot=10, legs="tuck", dy=-4 + 3*s, eyes="open", legs_follow=True))
    return fr


def st_chirp():
    return [dict(sy=0.9, sx=1.05, eyes="happy"), dict(dy=-8, sy=1.06, eyes="happy", mouth="open", wa=20,
                                                       fx=[("note", 38, 6, "#879BF4")]),
            dict(dy=-10, eyes="happy", mouth="open", wa=28, fx=[("note", 39, 4, "#879BF4")]),
            dict(dy=-5, eyes="happy", wa=14, fx=[("note", 40, 3, "#879BF4")]),
            dict(sy=0.92, sx=1.04), dict(eyes="happy", fx=[("heart", 38, 8, "#EB927D")])]


STATES = [  # name, frames, fps, loop, pivot y
    ("idle", st_idle, 6, True), ("walk", st_walk, 10, True), ("listen", st_listen, 8, True), ("dance", st_dance, 10, True),
    ("celebrate", None, 12, False), ("wave", st_wave, 8, False), ("sleep", st_sleep, 3, True), ("yawn", st_yawn, 6, False),
    ("surprise", st_surprise, 12, False), ("sad", st_sad, 4, True), ("think", st_think, 4, True), ("talk", st_talk, 10, True),
    ("grabbed", st_grabbed, 12, True), ("fall", st_fall, 12, True), ("land", st_land, 12, False), ("sit", st_sit, 5, True),
    ("fly", st_fly, 12, True), ("chirp", st_chirp, 10, False),
]
PIVOTS = {"sit": [24, 39], "grabbed": [24, 12]}  # sit rests on the bar edge; grabbed hangs from the head


def build():
    OUT_APP.mkdir(parents=True, exist_ok=True)
    OUT_JS.parent.mkdir(parents=True, exist_ok=True)
    (HERE / "gif").mkdir(exist_ok=True)
    burst = burst_frames()
    table, sheets = {}, {}
    for name, fn, fps, loop in STATES:
        frames = st_celebrate(burst) if name == "celebrate" else [draw_frame(f) for f in fn()]
        strip = Image.new("RGBA", (W*len(frames), H), (0, 0, 0, 0))
        for i, fr in enumerate(frames):
            strip.paste(fr, (i*W, 0))
        strip.save(OUT_APP / f"{name}.png", optimize=True)
        pivot = PIVOTS.get(name, list(PIVOT))
        meta = {"image": f"{name}.png", "frames": len(frames), "frameSize": [W, H], "fps": fps, "loop": loop, "pivot": pivot}
        (OUT_APP / f"{name}.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
        table[name] = {"frames": len(frames), "fps": fps, "loop": loop, "pivot": pivot}
        sheets[name] = frames
        gif(name, frames, fps, loop)
    OUT_JS.write_text("// Generated by assets/marca/propuestas/mascota/anim/gen_veli.py. Do not edit.\n.pragma library\n\n"
                      "var frameSize = 48\nvar states = " + json.dumps(table, indent=4) + "\n", encoding="utf-8")
    preview(sheets)
    frames_sheet(sheets)


def gif(name, frames, fps, loop):
    seq = list(frames) + ([frames[-1]] * max(1, fps // 2) if not loop else [])
    out = []
    for fr in seq:
        big = fr.resize((W*4, H*4), Image.NEAREST)
        canvas = Image.new("RGBA", (W*8, H*4), hexrgb("#0E1512"))
        canvas.paste(Image.new("RGBA", (W*4, H*4), hexrgb("#F4F7F5")), (W*4, 0))
        canvas.alpha_composite(big, (0, 0)); canvas.alpha_composite(big, (W*4, 0))
        out.append(canvas.convert("RGB").quantize(colors=32, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    path = HERE / "gif" / f"{name}.gif"
    out[0].save(path, save_all=True, append_images=out[1:], duration=int(1000 / fps), loop=0, disposal=1, optimize=True)
    assert path.stat().st_size <= 300_000, f"{name}.gif too big"


KEY = {"celebrate": 3, "wave": 1, "yawn": 3, "surprise": 2, "land": 0, "chirp": 2, "walk": 2, "dance": 2, "talk": 0,
       "grabbed": 1, "think": 6, "sleep": 4, "sad": 4, "listen": 1, "fly": 1}


def preview(sheets):
    cell, cols = W*6, 6
    rows = math.ceil(len(sheets) / cols)
    lab = 34
    font = load_font(22)
    panel_h = rows*(cell + lab)
    img = Image.new("RGB", (cols*cell, panel_h*2), "#0E1512")
    ImageDraw.Draw(img).rectangle([0, panel_h, cols*cell, panel_h*2], fill="#F4F7F5")
    d = ImageDraw.Draw(img)
    for p, ink in ((0, "#9FB3AA"), (1, "#3A4A43")):
        for i, (name, frames) in enumerate(sheets.items()):
            x, y = (i % cols)*cell, p*panel_h + (i // cols)*(cell + lab)
            fr = frames[KEY.get(name, 0)].resize((cell, cell), Image.NEAREST)
            img.paste(fr, (x, y), fr)
            d.text((x + 12, y + cell + 4), name, fill=ink, font=font)
    img.save(HERE / "preview.png", optimize=True)


def frames_sheet(sheets):
    z, lab = 3, 90
    n = max(len(f) for f in sheets.values())
    img = Image.new("RGB", (lab + n*W*z, len(sheets)*H*z), "#2A3330")
    d = ImageDraw.Draw(img)
    font = load_font(16)
    for r, (name, frames) in enumerate(sheets.items()):
        d.text((6, r*H*z + 60), name, fill="#DDE5E1", font=font)
        for c, fr in enumerate(frames):
            big = fr.resize((W*z, H*z), Image.NEAREST)
            img.paste(big, (lab + c*W*z, r*H*z), big)
    img.save(HERE / "frames.png", optimize=True)


def load_font(size):
    for f in ("C:/Windows/Fonts/consola.ttf", "DejaVuSansMono.ttf"):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default()


if __name__ == "__main__":
    build()
