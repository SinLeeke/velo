"""Veli's rig: her shapes, the pose dictionary, the in-betweens and the pixel renderer.

A pose is a dict; anything missing comes from REST. Lengths are svg units (5 = 1 px), angles degrees
(positive = clockwise on screen).
  sx sy rot dx dy   squash about the feet, tilt about the hips, move
  bend              the top of the body leans this far; the feet stay planted
  tx ty             face and belly slide over the ball: she turns or nods her head
  crest, hx, hy     feather angle and headphones offset (follow() adds the lag to all three)
  wl wr             near / far wing: None = folded, 0 = up and out, 45 = straight up, -45 = level, -100 = down
  ll lr, wx         wing length and curl of the tip
  wn rn             how narrow the open near / far wing is: under 1 it reads as an arm, not a blanket
  fold              angle of the folded near wing
  l r               feet as (dx, dy, angle)
Discrete: eyes, mouth, look (px), glow, back, mirror, front (wings over the body), hat, prop, air, fx.

Two things are left to the app, so the same strip can sing any line and match any cover:
  the mouth   draw_frame() only notes where it goes (f["at"]) and its shape at rest; VeliSprite.qml paints
              one from the mouth atlas (MOUTHS below), over skin only, so a wing or a mic hides it.
  the pop     pixels in KEYS (hat, mic, heart...) are painted by the shader with Theme.trio.pop.
"""
import math
import re

import numpy as np
from PIL import Image, ImageDraw

W = H = 64          # one cell of a strip
OX, OY = 8, 16      # the 48x48 body box inside it: air for wings, jumps and notes; same floor line
K = 4               # supersampling for the majority vote
S = 0.2             # svg units -> logical px
CX, FEET = 123, 216  # svg point mapped to the pivot (24, 46 in the body box)
PIVOT = (OX + 24, OY + 46)

C = {
    "body": "#B9EBFF", "belly": "#EDF9FF", "wing": "#4677CB", "tip": "#375391", "leg": "#6888D8",
    "ink": "#202E54", "cush": "#879BF4", "glow": "#DCE4FF", "shade": "#8CCDEB", "bshade": "#CDEAF7",
    "pink": "#EB927D", "white": "#FFFFFF",
    "pop": "#FF00FF", "popd": "#A000A0", "popl": "#FFA0FF",      # keys: the colour that stands out, its shade and its light
}
KEYS = ("pop", "popd", "popl")

# --- shapes (absolute svg paths from the proposals; the body is split so the crest can move) ----
P = {
    "leg_l": "M96 190 H110 L111 207 L96 216 H80 Q76 216 79 211 L94 202 Z",
    "leg_r": "M147 190 H160 L164 203 L176 210 Q180 216 172 216 H157 L146 209 Z",
    "body": "M54 152 C54 110 73 80 113 70 C135 65 160 70 174 110 C186 122 193 136 193 154 "
            "C193 181 173 201 137 205 C98 210 56 196 54 163 Z",
    "crest": "M150 63 Q172 60 193 43 C202 75 192 96 174 110 L156 100 Z",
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
    "band_hi": "M71 104 C77 79 95 62 121 55 C130 53 140 53 149 56 L148 60 C139 57 130 57 122 59 C98 65 82 81 76 105 Z",
    "cap": "M78 98 C80 70 100 54 126 53 C152 52 170 66 176 90 C150 80 108 82 78 98 Z",
    "cap_hi": "M100 72 C108 62 120 58 132 58 L132 64 C120 64 110 68 104 77 Z",
    "cap_rim": "M76 102 C106 84 152 81 178 92 L178 99 C152 89 108 92 78 109 Z",
    "cap_peak": "M80 94 C66 92 50 96 40 104 C50 110 66 111 80 108 Z",
    "cush": "M63 124 L70 121 Q74 120 75 125 L82 152 Q83 155 79 157 L73 159 Q70 160 69 156 L62 131 Q60 126 63 124 Z",
}
SHOULDER_L, SHOULDER_R, CREST_ROOT = (83, 150), (183, 150), (170, 92)
HIP_L, HIP_R = (103, 192), (153, 192)


def flatten(d, steps=10):
    toks = re.findall(r"[MHVLQCZ]|-?\d+(?:\.\d+)?", d)
    pts, i, cmd, cur = [], 0, None, (0.0, 0.0)
    while i < len(toks):
        if toks[i].isalpha():
            cmd = toks[i]
            i += 1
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
    return pts


SH = {k: flatten(v) for k, v in P.items()}

# --- poses ------------------------------------------------------------------------------------
NUM = dict(sx=1.0, sy=1.0, rot=0.0, dx=0.0, dy=0.0, bend=0.0, tx=0.0, ty=0.0, crest=0.0, hx=0.0, hy=0.0,
           ll=1.0, lr=1.0, wx=0.0, wn=1.0, rn=1.0, fold=0.0)
DISCRETE = dict(eyes="open", mouth="closed", look=(0, 0), glow=False, back=False, mirror=False, front="", prop=None,
                air=False, blush=False, hat=False)
REST = {**NUM, **DISCRETE, "wl": None, "wr": None, "l": (0, 0, 0), "r": (0, 0, 0), "fx": []}
TUCKED = {"wl": -55.0, "wr": -75.0}     # where an open wing meets the folded one

EASE = {
    "io": lambda t: t*t*(3 - 2*t), "lin": lambda t: t, "in": lambda t: t*t, "out": lambda t: 1 - (1-t)**2,
    "snap": lambda t: 1 - (1-t)**4, "back": lambda t: 1 + 2.7*(t-1)**3 + 1.7*(t-1)**2,
}


def pose(**kw):
    return {**REST, **kw, "fx": list(kw.get("fx", []))}


def mix(a, b, t):
    """Pose between a and b; the discrete fields switch halfway."""
    out = dict(a if t < 0.5 else b)
    for k in NUM:
        out[k] = a[k] + (b[k] - a[k])*t
    for k in ("wl", "wr"):
        if a[k] is None and b[k] is None:
            out[k] = None
        else:
            x, y = (TUCKED[k] if v is None else v for v in (a[k], b[k]))
            out[k] = x + (y - x)*t
            if out[k] <= TUCKED[k] + 6 and (a[k] is None or b[k] is None) and "l" not in out["front"]:
                out[k] = None
    for k in ("l", "r"):
        out[k] = tuple(p + (q - p)*t for p, q in zip(a[k], b[k]))
    out["fx"] = []
    return out


def act(n, keys, loop=False):
    """Keyframes -> n poses. keys = [(frame, pose dict with an optional ease "e" to arrive with)]."""
    ks = [(f, pose(**{k: v for k, v in d.items() if k != "e"}), d.get("e", "io")) for f, d in keys]
    if loop:
        ks.append((ks[0][0] + n, ks[0][1], ks[0][2]))
    out = []
    for i in range(n):
        prev = max((k for k in ks if k[0] <= i), key=lambda k: k[0])
        nxt = min((k for k in ks if k[0] > i), key=lambda k: k[0], default=None)
        if nxt is None:
            out.append(pose(**prev[1]))
            continue
        fr = mix(prev[1], nxt[1], EASE[nxt[2]]((i - prev[0]) / (nxt[0] - prev[0])))
        fr.update({k: prev[1][k] for k in DISCRETE})
        out.append(fr)
    return out


def follow(frames, loop=False, crest=1.0, phones=1.0, wings=1.0, stiff=0.34, damp=0.46):
    """Follow-through: crest, headphones and wing tips hang from springs, so they arrive late and overshoot."""
    n = len(frames)
    heads = [body_xf(f)([(172, 60)])[0] for f in frames]
    px, py = heads[0]
    vx = vy = 0.0
    res = [None]*n
    for rep in range(4 if loop else 1):     # a loop needs a few laps to settle into its own cycle
        for i in range(n):
            hx, hy = heads[i]
            for _ in range(2):
                vx = (vx + (hx - px)*stiff*0.5)*(1 - damp*0.5)
                vy = (vy + (hy - py)*stiff*0.5)*(1 - damp*0.5)
                px += vx; py += vy
            res[i] = (px - hx, py - hy)
    for i, f in enumerate(frames):
        lx, ly = res[i]
        f["crest"] += crest*max(-36, min(36, 1.2*lx + 1.0*ly))
        f["hy"] += phones*max(-9, min(3, 0.3*ly))
        f["hx"] += phones*max(-4, min(4, 0.18*lx))
        f["fold"] += wings*max(-26, min(30, -1.3*ly))
        j = i - 1 if (i or loop) else i
        for k in ("wl", "wr"):
            if f[k] is not None and frames[j][k] is not None and k == "wl":
                f["wx"] += -0.55*wings*(f[k] - frames[j][k])
    for f in frames:
        f["wx"] = max(-45, min(45, f["wx"]))
    return frames


# --- geometry ---------------------------------------------------------------------------------
def rot(pts, deg, c):
    a = math.radians(deg); ca, sa = math.cos(a), math.sin(a)
    return [(c[0] + (x-c[0])*ca - (y-c[1])*sa, c[1] + (x-c[0])*sa + (y-c[1])*ca) for x, y in pts]


def curl(pts, deg, c, extra=0.0, reach=70.0, length=1.0):
    """Rotates a feather about its root; `extra` grows with the distance, so the tip trails behind."""
    out = []
    for x, y in pts:
        x, y = c[0] + (x-c[0])*length, c[1] + (y-c[1])*length
        k = min(1.0, math.hypot(x-c[0], y-c[1]) / reach)
        out.append(rot([(x, y)], deg + extra*k, c)[0])
    return out


def slim(pts, k, root, tip):
    """Narrows a feather about its own axis."""
    if k == 1:
        return pts
    ax, ay = tip[0] - root[0], tip[1] - root[1]
    n = math.hypot(ax, ay); ax, ay = ax/n, ay/n
    out = []
    for x, y in pts:
        u, v = (x - root[0])*ax + (y - root[1])*ay, ((y - root[1])*ax - (x - root[0])*ay)*k
        out.append((root[0] + u*ax - v*ay, root[1] + u*ay + v*ax))
    return out


def move(pts, dx, dy):
    return [(x+dx, y+dy) for x, y in pts]


def body_xf(f):
    def xf(pts):
        out = []
        for x, y in pts:
            x, y = CX + (x-CX)*f["sx"], FEET + (y-FEET)*f["sy"]
            h = (FEET - y) / 160
            out.append((x + f["bend"]*h*abs(h), y + abs(f["bend"])*0.12*h*h))
        return move(rot(out, f["rot"], (CX, 205)), f["dx"], f["dy"])
    return xf


def to_px(x, y):
    return (PIVOT[0] + (x - CX)*S, PIVOT[1] + (y - FEET)*S)


def mouth_px(f):
    """Middle of the mouth's top edge, in cell pixels."""
    x, y = to_px(*body_xf(f)([(144 + f["tx"]*1.4, 156 + f["ty"]*1.4)])[0])
    return x, y - 1


def tip_px(f, near=True):
    """Where the end of an open wing is, in cell pixels: what she holds hangs from here."""
    if near:
        p = curl([(30, 106)], f["wl"], SHOULDER_L, f["wx"], 78, f["ll"])
    else:
        p = curl([(222, 112)], -f["wr"], SHOULDER_R, -f["wx"], 62, f["lr"])
    return to_px(*body_xf(f)(p)[0])


# --- renderer ---------------------------------------------------------------------------------
def draw_frame(f):
    big = Image.new("RGBA", (W*K, H*K), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    scr = lambda pts: [(to_px(x, y)[0]*K, to_px(x, y)[1]*K) for x, y in pts]
    fill = lambda pts, col: d.polygon(scr(pts), fill=C[col])
    xf = body_xf(f)
    jump = (f["dx"], min(0, f["dy"]) if f["air"] or f["dy"] < 0 else 0)
    if f["air"] == "planted":       # the feet stay on the floor while the body rises
        jump = (0, 0)
    for key, hip, (lx, ly, la) in (("leg_l", HIP_L, f["l"]), ("leg_r", HIP_R, f["r"])):
        fill(move(rot(SH[key], la, hip), lx + jump[0], ly + jump[1]), "leg")

    def wing_l():
        if f["wl"] is None:
            fill(xf(rot(SH["wing"], f["fold"], (84, 150))), "wing")
            fill(xf(rot(SH["wing_tip"], f["fold"], (84, 150))), "tip")
        else:
            for part, col in (("wing_ol", "wing"), ("wing_otip", "tip")):
                fill(xf(curl(slim(SH[part], f["wn"], SHOULDER_L, (30, 106)), f["wl"], SHOULDER_L, f["wx"], 78, f["ll"])), col)

    def wing_r():
        if f["wr"] is not None:
            fill(xf(curl(slim(SH["wing_or"], f["rn"], SHOULDER_R, (222, 112)), -f["wr"], SHOULDER_R, -f["wx"], 62, f["lr"])), "wing")

    fill(xf(curl(SH["crest"], f["crest"], CREST_ROOT, 0, 46)), "body")
    fill(xf(SH["body"]), "body")
    if not f["back"]:                # the belly slides with the face but never leaves the body
        body, belly = (Image.new("L", big.size, 0) for _ in "ab")
        ImageDraw.Draw(body).polygon(scr(xf(SH["body"])), fill=255)
        ImageDraw.Draw(belly).polygon(scr(xf(move(SH["belly"], f["tx"], f["ty"]))), fill=255)
        both = Image.fromarray(np.minimum(np.array(body), np.array(belly)))
        big.paste(Image.new("RGBA", big.size, C["belly"]), (0, 0), both)
    if "l" not in f["front"]:
        wing_l()
    if "r" not in f["front"]:
        wing_r()
    hp = lambda pts: xf(move(pts, f["hx"], f["hy"]))
    if f["hat"]:                     # worn backwards, under the headphones' band
        for part, col in (("cap_peak", "popd"), ("cap", "pop"), ("cap_hi", "popl"), ("cap_rim", "popd")):
            fill(xf(move(rot(SH[part], f["crest"]*0.12, (128, 96)), 0, f["hy"]*0.6)), col)
    fill(hp(SH["band"]), "ink")
    fill(hp(SH["band_hi"]), "tip")
    fill(hp(SH["cup_r"]), "wing")
    fill(hp(SH["cup_l"]), "ink")
    fill(hp(SH["cush"]), "glow" if f["glow"] else "cush")
    img = reduce_majority(big)
    if not f["back"]:
        face(img, f, xf)
    if f["front"]:
        big = Image.new("RGBA", (W*K, H*K), (0, 0, 0, 0)); d = ImageDraw.Draw(big)
        if "l" in f["front"]:
            wing_l()
        if "r" in f["front"]:
            wing_r()
        over = reduce_majority(big)
        rim = ring_of(over)
        a = np.array(img); a[rim & (a[:, :, 3] > 0)] = rgb(C["ink"])
        img = Image.fromarray(a, "RGBA")
        img.alpha_composite(over)
    img = finish(img)
    mx, my = mouth_px(f)
    f["at"] = None if f["back"] else (int(round(W - 1 - mx if f["mirror"] else mx)), int(round(my)), f["mouth"])
    if f["mirror"]:
        img = img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    if f["prop"]:
        f["prop"][0](img, f, *f["prop"][1:])
    for e in f["fx"]:
        glyph(img, *e)
    return img


SKIN = ("body", "belly", "shade", "bshade")


def speak(img, f, shape=None):
    """The frame as the app shows it, mouth included (previews). The shader does the same."""
    if not f["at"]:
        return img
    img = img.copy()
    x, y, rest = f["at"]
    rows = MOUTHS[shape or rest]
    skin = {rgb(C[c]) for c in SKIN}
    for yy, row in enumerate(rows):
        for xx, ch in enumerate(row):
            q = (x - len(row)//2 + xx, y + yy)
            if ch in INKS and 0 <= q[0] < W and 0 <= q[1] < H and img.getpixel(q) in skin:
                put(img, *q, INKS[ch])
    return img


def paint(img, pop="#FFB454", deep="#B87420", light="#FFE3B8"):
    """The key colours as the app paints them (previews)."""
    a = np.array(img)
    for key, col in zip(KEYS, (pop, deep, light)):
        a[np.all(a[:, :, :3] == rgb(C[key])[:3], axis=2) & (a[:, :, 3] > 0)] = rgb(col)
    return Image.fromarray(a, "RGBA")


def reduce_majority(big):
    """Each cell takes its most frequent colour; under half covered it stays empty."""
    v = np.array(big).view(np.uint32)[:, :, 0].reshape(H, K, W, K).transpose(0, 2, 1, 3).reshape(H, W, K*K)
    cols = [c for c in np.unique(v) if c != 0]
    if not cols:
        return Image.new("RGBA", (W, H), (0, 0, 0, 0))
    counts = np.stack([(v == c).sum(axis=2) for c in cols])
    out = np.array(cols, np.uint32)[counts.argmax(axis=0)]
    out[counts.sum(axis=0)*2 < K*K] = 0
    return Image.fromarray(out[:, :, None].view(np.uint8).reshape(H, W, 4).copy(), "RGBA")


def rgb(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def put(img, x, y, col):
    if 0 <= x < W and 0 <= y < H:
        img.putpixel((int(x), int(y)), rgb(C.get(col, col)))


def dot(img, x, y, col):
    """put() in body-box pixels: what props, notes and sparks are written in."""
    put(img, x + OX, y + OY, col)


def ring_of(img):
    op = np.array(img)[:, :, 3] > 0
    r = np.zeros_like(op)
    r[1:] |= op[:-1]; r[:-1] |= op[1:]; r[:, 1:] |= op[:, :-1]; r[:, :-1] |= op[:, 1:]
    return r & ~op


EYES = {    # rows of (x, y) around the eye's top-left pixel
    "open": ["##", "##", "##"], "blink": ["", "", "##"], "half": ["###", "##", "##"], "closed": ["", "#  #", " ##"],
    "happy": ["", " ##", "#  #"], "squeeze": ["#", " #", "#"], "wide": ["###", "###", "###", "###"], "sleep": ["", "", "####"],
    "dizzy": ["# #", " #", "# #"], "side": ["####", " ##", " ##"], "star": ["####", "####", "####", " ## "],
}
EYE_DX = {"closed": -1, "happy": -1, "wide": -1, "sleep": -1, "side": -1, "star": -1}
BROWS = {   # over an eye of another kind: (that kind, near brow, far brow), brows as (x, y) from the eye's corner
    "sad": ("open", ((-1, -2), (0, -2), (1, -3)), ((2, -2), (1, -2), (0, -3))),
    "hurt": ("closed", ((-1, -1), (0, -2), (1, -2)), ((2, -1), (1, -2), (0, -2))),
    "angry": ("open", ((-1, -3), (0, -2), (1, -2)), ((2, -3), (1, -2), (0, -2))),
    "rage": ("squeeze", ((-1, -2), (0, -1), (1, -1)), ((3, -2), (2, -1), (1, -1))),
}

# Mouths, by set and vowel: k ink, p tongue, w teeth. "m" is a closed mouth between syllables. The
# names without a dot are the strips' own mouths at rest. The atlas keeps this order (sheets.js).
INKS = {"k": "ink", "p": "pink", "w": "white"}
MOUTHS = {
    "closed": ["kkkk", " kk "], "open": ["kkkk", "kppk", "kppk"], "wide": ["kkkk", "kkkk", "kppk", "kppk"],
    "o": [" kk ", "kppk", " kk "], "frown": [" kk ", "kkkk"], "flat": ["kkkk"], "soft": ["kk"], "yell": ["kkkkk", "kpppk", "kpppk", "kpppk", " kkk "],
    "breath": [" kk ", "kkkk", " kk "], "smirk": ["    k", "kkkk "], "grin": ["k    k", "kwwwwk", " kkkk "],
    # soft: whispered, murmured
    "soft.a": [" kk ", "kppk", " kk "], "soft.e": ["kkkk", "kppk"], "soft.i": ["k  k", " kk "], "soft.o": [" k ", "kpk", " k "], "soft.u": ["kk", "kk"], "soft.m": ["kkk"],
    # said: a normal singing voice
    "said.a": ["kkkkkk", "kkkkkk", "kppppk", " kppk ", "  kk  "], "said.e": ["kkkkkk", "kwwwwk", "kppppk", " kkkk "], "said.i": ["kkkkkk", "kwwwwk", " kkkk "],
    "said.o": [" kkk ", "kkkkk", "kpppk", " kkk "], "said.u": [" kk ", "kkkk", " kk "], "said.m": ["k  k", " kk "],
    # hurt: the corners fall
    "hurt.a": [" kkkk ", "kkkkkk", "kppppk", "kk  kk"], "hurt.e": [" kkkk ", "kppppk", "k    k"], "hurt.i": [" kkk ", "k   k"],
    "hurt.o": [" kk ", "kkkk", "kppk", " kk "], "hurt.u": [" kk ", "kkkk"], "hurt.m": [" kk ", "k  k"],
    # loud: the whole face is a mouth
    "loud.a": [" kkkkkk ", "kwwwwwwk", "kkkkkkkk", "kkkppkkk", "kkppppkk", " kppppk ", "  kkkk  "],
    "loud.e": ["kkkkkkkk", "kwwwwwwk", "kkkkkkkk", "kppppppk", " kkkkkk "], "loud.i": ["kkkkkkkk", "kwwwwwwk", "kwwkkwwk", " kkkkkk "],
    "loud.o": ["  kkkk  ", " kkkkkk ", "kkkkkkkk", "kkppppkk", " kppppk ", "  kkkk  "], "loud.u": [" kkk ", "kkkkk", "kkpkk", " kkk "], "loud.m": ["kk  kk", " kkkk "],
}
MOUTH_W, MOUTH_H = 10, 8        # a cell of the atlas; a mouth hangs from the middle of its top edge


def face(img, f, xf):
    on_body = lambda x, y: 0 <= x < W and 0 <= y < H and img.getpixel((x, y)) in (rgb(C["body"]), rgb(C["belly"]))
    kinds = f["eyes"] if isinstance(f["eyes"], tuple) else (f["eyes"],)*2
    for (ex, ey), kind in zip(((121, 139), (163, 135)), kinds):
        px, py = to_px(*xf([(ex + f["tx"]*1.35, ey + f["ty"]*1.35)])[0])
        x, y = int(round(px - 1)) + f["look"][0], int(round(py - 1.5)) + f["look"][1]
        if not on_body(x, y + 1) or not on_body(x + 1, y + 1):
            continue                 # the far eye goes round the corner when she turns
        base = BROWS[kind][0] if kind in BROWS else kind
        ox, oy = EYE_DX.get(base, 0), -1 if base == "wide" else 0
        for yy, row in enumerate(EYES[base]):
            for xx, ch in enumerate(row):
                if ch == "#":
                    put(img, x + xx + ox, y + yy + oy, "wing" if base == "half" and yy == 0 else "ink")
        if base in ("open", "wide", "star"):
            put(img, x + (0 if base != "open" else 1), y + oy, "white")
        if base == "wide":
            put(img, x + 1, y + 2, "cush")
        if base == "star":           # wet, shining eyes: two lights and a blue floor
            put(img, x + 1, y, "white"); put(img, x, y + 1, "white"); put(img, x + 1, y + 2, "cush")
        if kind in BROWS:
            for xx, yy in BROWS[kind][1 if ex < 140 else 2]:
                put(img, x + xx + ox, y + yy, "ink")
        if f["blush"]:
            bx = x - 2 if ex < 140 else x + 2
            for xx in range(2):
                if on_body(bx + xx, y + 4):
                    put(img, bx + xx, y + 4, "#F3BDB2")


def finish(img):
    """Cleans stray pixels, then adds the shaded rim and the ink outline."""
    a = np.array(img)
    is_ = lambda c: np.all(a[:, :, :3] == rgb(C[c])[:3], axis=2) & (a[:, :, 3] > 0)
    pad = lambda m: np.pad(m.astype(int), 1)
    near = lambda m: pad(m)[:-2, 1:-1] + pad(m)[2:, 1:-1] + pad(m)[1:-1, :-2] + pad(m)[1:-1, 2:]
    op = a[:, :, 3] > 0
    a[is_("ink") & (near(op) <= 1)] = 0                       # a bump on the headband
    op = a[:, :, 3] > 0
    up, dn = np.roll(op, 1, 0), np.roll(op, -1, 0)
    slit = ~op & (up & dn | up & np.roll(op, -2, 0) & ~dn | dn & np.roll(op, 2, 0) & ~up)
    slit[PIVOT[1] - 12:] = False                              # not between the legs
    a[slit] = rgb(C["ink"])                                   # the band lifts off the head: a thin slit is just noise
    skin = is_("body") | is_("belly")
    a[skin & (near(skin) == 0)] = rgb(C["ink"])               # a hole between wing and headphones
    op = a[:, :, 3] > 0
    body, belly = is_("body"), is_("belly")
    below = np.ones_like(op); below[:-1] = ~op[1:]
    right = np.zeros_like(op); right[:, :-1] = ~op[:, 1:]
    a[body & (below | right)] = rgb(C["shade"])               # light from the top left
    a[belly & below] = rgb(C["bshade"])
    img = Image.fromarray(a, "RGBA")
    a[ring_of(img)] = rgb(C["ink"])
    return Image.fromarray(a, "RGBA")


GLYPHS = {
    "z": ["###", "..#", ".#.", "###"], "zz": ["#####", "...#.", "..#..", ".#...", "#####"],
    "zzz": ["######", "....##", "...##.", "..##..", "##....", "######"],
    "note": [".##", ".#.", ".#.", "##.", "##."], "note2": [".####", ".#..#", ".#..#", "##.##", "##.##"], "blip": ["#"],
    "bang": ["##", "##", "##", "..", "##"], "ask": ["###", "..#", ".#.", "...", ".#."], "dot": ["##", "##"], "tear": [".#.", "###", "###"],
    "drop": ["#", "#"], "spark": [".#.", "###", ".#."], "spark5": ["..#..", "..#..", "##.##", "..#..", "..#.."],
    "heart1": ["#.#", ".#."], "heart": ["#.#", "###", ".#."], "heart2": [".#.#.", "#####", "#####", ".###.", "..#.."],
    "petal1": ["##", ".#"], "petal2": [".##", "##."], "leaf1": ["..##", ".###", "###."], "leaf2": [".#..", "###.", ".###"], "leaf3": ["####", ".##."], "ray": ["#", "#", "#"], "dash": ["###"], "drip": [".#.", "###"], "splash": ["#.#"],
    "puff1": ["#"], "puff": [".##.", "####"], "puff2": ["#..#"], "arc": ["#..", ".#.", ".#.", "#.."], "crumb": ["#"],
}


def glyph(img, name, x, y, col="cush", behind=False):
    x, y = int(round(x)) + OX, int(round(y)) + OY
    pts = {(xx, yy) for yy, r in enumerate(GLYPHS[name]) for xx, ch in enumerate(r) if ch == "#"}
    taken = np.array(img)[:, :, 3] > 0
    if name[0] != "z":      # an outline would fill the inside of a letter
        for (xx, yy) in pts:
            for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (xx + ox, yy + oy)
                if q not in pts and 0 <= x + q[0] < W and 0 <= y + q[1] < H and img.getpixel((x + q[0], y + q[1]))[3] == 0:
                    put(img, x + q[0], y + q[1], "ink")
    for (xx, yy) in pts:
        if not (behind and taken[min(H - 1, max(0, y + yy)), min(W - 1, max(0, x + xx))]):
            put(img, x + xx, y + yy, col)


def rise(frames, start, life, kinds, x, y, dx=0.0, dy=-10.0, wob=1.5, col="cush", loop=True):
    """A glyph that is born, floats and leaves: `kinds` are its sizes over its life."""
    n = len(frames)
    for i in range(life):
        j = start + i
        if j >= n and not loop:
            break
        t = i / max(1, life - 1)
        frames[j % n]["fx"].append((kinds[min(len(kinds) - 1, int(t*len(kinds)))],
                                    x + dx*t + wob*math.sin(t*5), y + dy*(1 - (1-t)**1.6), col))
    return frames


def pixmap(img, rows, x, y, colours):
    for yy, row in enumerate(rows):
        for xx, ch in enumerate(row):
            if ch in colours:
                dot(img, x + xx, y + yy, colours[ch])
