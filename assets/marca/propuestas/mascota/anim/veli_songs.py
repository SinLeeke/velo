"""Veli and the song: how she moves to each mood and how she sings it.

Every mood has a way of listening and a way of singing (`sing*`). The singing strips never open the
mouth themselves: the app paints it, syllable by syllable, so a strip only decides the body. They are
written in beats like the dances; slow moods get 8 frames a beat, fast ones 6, which keeps all of them
between 8 and 13 frames a second. Two strips of one family share their first pose, so either can follow
the other, and what differs between them (a tear, a wink, a scream) can wait for the right line.

A strip may bring its own way in and out (`intro`, `outro`): that is where she takes the mic out, puts
the cap on, lights the lantern or gets hit by a mic stand.
"""
import math

import numpy as np

from veli_rig import (OX, OY, PIVOT, act, body_xf, dot, follow, mix, mouth_px, pixmap, pose, put, rise, tip_px, to_px)

TAU = 2*math.pi


def s01(x):
    x = max(0.0, min(1.0, x))
    return x*x*(3 - 2*x)


def bump(b, up, hold, down, end):
    """0 -> 1 between `up` and `hold`, back to 0 between `down` and `end` (in beats)."""
    return s01((b - up)/(hold - up))*(1 - s01((b - down)/(end - down)))


def hit(b, sharp=1.3):
    return ((1 + math.cos(TAU*b))/2)**sharp


# --- what she holds -------------------------------------------------------------------------------
INK = {"k": "ink", "P": "pop", "D": "popd", "L": "popl", "t": "tip", "c": "cush", "w": "white", "g": "leg", "b": "wing"}
MIC_L = ["   kkk ", "  kLPPk", "  kPPPk", "  kPPDk", " kckkk ", "kwck   ", "kck    ", " k     "]     # the handle goes down to the near wing
MIC_H = ["      kkk ", " kkkkkLPPk", "kcccwkPPPk", " kkkkkPPDk", "      kkk "]      # held flat, as rappers do
MIC_V = [" kkk ", "kLPPk", "kPPPk", "kPPDk", " kkk ", " kwk ", " kck ", " kck ", "  k  "]
MIC_T = ["  k  ", " kck ", " kck ", " kwk ", " kkk ", "kPPDk", "kPPPk", "kLPPk", " kkk "]
HEART = [" kkk kkk ", "kPPPkPPPk", "kPLPPPPPk", "kPPPPPPDk", " kPPPPDk ", "  kPPDk  ", "   kDk   ", "    k    "]
HEART_S = [" kk kk ", "kPPkPPk", "kPLPPDk", " kPPDk ", "  kDk  ", "   k   "]


def stamp(img, rows, x, y):
    """A pixmap whose top-left corner is at (x, y), in cell pixels."""
    pixmap(img, [r.replace(" ", ".") for r in rows], int(round(x)) - OX, int(round(y)) - OY, INK)


def grip(f, near, x, y):
    """Turns and stretches a wing so that its tip is at cell pixel (x, y)."""
    a, l = ("wl", "ll") if near else ("wr", "lr")
    best = None
    lo, hi = (-230, -20) if near else (-240, 60)
    for deg in range(lo, hi, 5):
        for ln in (0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.15):
            f[a], f[l] = deg, ln
            tx, ty = tip_px(f, near)
            d = (tx - x)**2 + (ty - y)**2 + 0.4*abs(ln - 0.7)
            if best is None or d < best[0]:
                best = (d, deg, ln)
    f[a], f[l] = best[1], best[2]
    f["wx"] = 0 if near else f["wx"]
    f["wn" if near else "rn"] = 0.7
    side = "l" if near else "r"
    if side not in f["front"]:
        f["front"] += side
    return f


def fingers(img, x, y):
    """Three feathers closed round whatever is there."""
    x, y = int(round(x)), int(round(y))
    for xx, yy in ((0, 0), (1, 0), (0, 1), (1, 1), (2, 1)):
        put(img, x + xx, y + yy, "wing")
    put(img, x + 2, y, "ink"); put(img, x, y + 2, "ink"); put(img, x + 1, y + 2, "ink"); put(img, x + 2, y + 2, "ink")


def hold_mic(img, f, shake=0):
    """Mic beside the mouth, its handle down in the near wing: the face stays in sight."""
    mx, my = f["mic"]
    stamp(img, MIC_L, mx + shake, my)
    fingers(img, mx - 1 + shake, my + 5)


MIC_FLOOR = 51          # with her head down the mic stops here, level with the mouth, instead of digging the floor


def with_mic(f, drop=0, shake=0):
    """Puts the mic next to her mouth (`drop` pixels lower on its way in or out) and the near wing on it."""
    x, y = mouth_px(f)
    f["mic"] = (round(x) - 10, min(round(y) + 2, MIC_FLOOR) + drop)
    f["wx"] = 0
    grip(f, True, f["mic"][0], f["mic"][1] + 6)
    f["prop"] = (hold_mic, shake)
    return f


def flat_mic(img, f, dy=0):
    mx, my = f["mic"]
    stamp(img, MIC_H, mx, my + dy)
    fingers(img, mx + 1, my + 1 + dy)


def line(img, x0, y0, x1, y1, col):
    n = int(max(abs(x1 - x0), abs(y1 - y0), 1))
    return [(round(x0 + (x1 - x0)*k/n), round(y0 + (y1 - y0)*k/n)) for k in range(n + 1)]


def stand(img, f, base, mic):
    """Mic stand: it stands beside her, so its silhouette reads, and tips over with her."""
    (bx, by), (mx, my) = base, mic
    pole = line(img, bx, by - 1, mx + 1, my + 3, None)
    for x, y in pole:
        put(img, x - 1, y, "ink"); put(img, x + 1, y, "ink")
    for k, (x, y) in enumerate(pole):
        put(img, x, y, "white" if k == len(pole) - 3 else "cush")
    for x in range(-4, 5):
        put(img, bx + x, by, "ink")
        put(img, bx + x, by - 1, "ink" if abs(x) == 4 else "popd" if x > 1 else "pop")
    stamp(img, [" kkk ", "kLPPk", "kPPPk", "kPPDk", " kkk "], mx - 2, my - 2)
    if f.get("hand"):
        fingers(img, f["hand"][0] - 1, f["hand"][1] - 1)


def with_stand(f):
    """The mic goes to her mouth as far as the stand allows; the far wing holds the pole."""
    x, y = mouth_px(f)
    mic = (max(33, min(46, round(x) + 6)), max(42, min(50, round(y) + 2)))
    f["hand"] = (round(BASE[0] + (mic[0] + 1 - BASE[0])*0.55), round(BASE[1] + (mic[1] + 3 - BASE[1])*0.55))
    grip(f, False, *f["hand"])
    f["prop"] = (stand, BASE, mic)
    return f


def lantern(img, f, x, y, flame=0, lit=True, swing=0):
    """A little lantern that hangs from the far wing; its light is the colour that stands out."""
    x, y = int(round(x)), int(round(y))
    put(img, x, y, "ink"); put(img, x + (swing > 0) - (swing < 0), y + 1, "ink")
    x += round(swing)
    rows = ["  kkk  ", " ktttk ", "kkkkkkk", "k.....k", "k.....k", "k.....k", "k.....k", "kkkkkkk", " ktttk "]
    if lit:
        core = (["  P  ", " PLP ", " LwL ", " PLP "], [" P   ", " PLP ", " LwL ", " PLP "], ["   P ", " PLP ", " LwL ", " PLP "], ["     ", " PPP ", " LwL ", " PLP "])[flame % 4]
        rows = rows[:3] + ["k" + r.replace(" ", "D") + "k" for r in core] + rows[7:]
        for a in range(8):          # sparse rays: the air around it glows without a gradient
            r = 8 + (a + flame) % 2
            px, py = x + r*math.cos(TAU*a/8 + 0.2), y + 7 + r*math.sin(TAU*a/8 + 0.2)
            put(img, round(px), round(py), "popl" if a % 2 else "pop")
    else:
        rows = [r.replace(".", "t") for r in rows]
    stamp(img, rows, x - 3, y + 2)


def tear(fr, i, f, stage, k):
    """One tear from the far eye, the cheek the mic leaves free: it fills, rolls down the cheek, lets go and breaks on the floor."""
    x, y = to_px(*body_xf(f)([(163 + f["tx"]*1.35, 135 + f["ty"]*1.35)])[0])
    x, y = round(x) + 1, round(y) + 2
    fr[i].setdefault("tears", []).append((stage, k, x, y))


def tears(img, f, inner=None):
    if inner:
        inner[0](img, f, *inner[1:])
    for stage, k, x, y in f.get("tears", []):
        if stage == "fill":
            put(img, x, y, "cush"); put(img, x + 1, y, "cush" if k else "white")
            if k > 1:
                put(img, x, y + 1, "cush"); put(img, x + 1, y + 1, "white")
        elif stage == "roll":
            for xx, yy, c in ((0, -2, "bshade"), (0, -1, "cush"), (-1, 0, "cush"), (0, 0, "white"), (1, 0, "cush"), (-1, 1, "cush"), (0, 1, "cush"), (1, 1, "cush")):
                put(img, x + xx, y + k + yy, c)
        elif stage == "fall":
            for yy, c in ((-1, "cush"), (0, "white"), (1, "cush")):
                put(img, x - 1, y + k + yy, c)
        else:
            for xx, yy in (((-1, 0), (1, 0), (0, -1)), ((-3, -2), (3, -2), (0, 0)), ((-4, 0), (4, 0)))[k]:
                put(img, x - 1 + xx, PIVOT[1] - 2 + yy, "cush")


def notes(fr, start, life, x, y, dx=2, dy=-14, wob=2, col="pop", big=True):
    return rise(fr, start, life, ["blip", "note", "note2" if big else "note", "note2" if big else "note"], x, y, dx, dy, wob, col)


# --- listening, by mood ------------------------------------------------------------------------------
def st_sway():
    """Melancholic: a wing on the heart, the other hanging, weight from foot to foot, eyes on something far."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s = -math.cos(TAU*t)
        lag = -math.cos(TAU*(t - 0.08))
        far = bump(4*t, 2.1, 2.7, 3.3, 3.9)              # once a bar she looks up at the memory
        fr.append(pose(rot=7*s, bend=14*lag, dx=7*s, sy=0.95 + 0.03*abs(s) + 0.03*far, sx=1.02 - 0.015*far, tx=3*lag + 3 + 7*far, ty=5 - 12*far, crest=20 - 8*lag - 8*far,
                       wr=-104 + 7*lag, lr=0.82, l=(0, -4*max(0, s), 10*max(0, s)), r=(0, -4*max(0, -s), -10*max(0, -s)),
                       eyes="half" if 0.52 < t < 0.98 else "closed", look=(1, -1) if far > 0.4 else (0, 0), mouth="soft"))
    follow(fr, True, phones=0.4, wings=0)
    for f in fr:
        x, y = mouth_px(f)
        grip(f, True, round(x) - 5, min(54, round(y) + 7))
    return leaf(fr, 4, 27, 40, 1)


def leaf(fr, start, life, x, y, col="pop"):
    """Something light that falls while she thinks of someone."""
    n = len(fr)
    for k in range(life):
        t = k/(life - 1)
        fr[(start + k) % n]["fx"].append((("leaf1", "leaf3", "leaf2", "leaf3")[k//3 % 4], x + 4*math.sin(TAU*t*1.6), y + 41*t, col, True))
    return fr


def st_mope():
    """Sad: sits on the edge with a withered flower, looks at it, and lets out one long sigh a bar; a petal lets go."""
    n, fr = 40, []
    for i in range(n):
        t = i/n
        sigh = bump(4*t, 1.8, 2.5, 2.7, 3.6)
        out = bump(4*t, 2.6, 2.9, 3.3, 3.9)
        f = pose(dy=-32, air=True, l=(0, 20, 13*math.sin(TAU*t)), r=(0, 20, 13*math.sin(TAU*t + 2.2)), sy=0.86 + 0.09*sigh - 0.04*out, sx=1.06 - 0.05*sigh + 0.02*out,
                 rot=-2 + 2*math.sin(TAU*t) - 2*sigh, bend=2 - 8*sigh, tx=-5 + 5*sigh, ty=9 - 9*sigh + 2*out, crest=56 - 22*sigh, hy=2, wl=-66 + 3*math.sin(TAU*t) + 7*sigh, ll=0.74, wn=0.75, wr=-108, lr=0.7,
                 eyes="blink" if i in (4, 5) else "hurt" if 0.5 < t < 0.84 else "sad", mouth="breath" if 0.66 < t < 0.8 else "frown", look=(0, 0) if 0.45 < t < 0.9 else (-1, 1))
        f["prop"] = (flower, max(0, i - 29) if i >= 29 else None, round(1.4*sigh))
        fr.append(f)
    follow(fr, True, phones=0.4, wings=0)
    for k in range(4):
        fr[int(0.7*n) + k]["fx"].append((("puff1", "puff2", "puff", "puff2")[k], 38 + 2*k, 33 + k//2, "glow"))
    return fr


def flower(img, f, petal, lift):
    """A tulip that gave up: the stem in her wing, the head hanging, one petal on its way down."""
    if f["wl"] is None:
        return
    x, y = tip_px(f)
    x, y = round(x), round(y)
    stem = [(0, 2), (0, 1), (0, 0), (0, -1), (0, -2), (0, -3), (0, -4), (-1, -5), (-1, -6), (-2, -7), (-3, -7), (-4, -7), (-5, -6)]
    for xx, yy in stem:
        for ox, oy in ((1, 0), (-1, 0), (0, -1), (0, 1)):
            put(img, x + xx + ox, y + yy + oy - (lift if yy < -4 else 0), "ink")
    stamp(img, [" kkkk ", "kkPPkk", "kPLPPk", "kPPPDk", "kPPDDk", "kPkDkk", " k k  "], x - 8, y - 6 - lift)
    for xx, yy in stem:
        put(img, x + xx, y + yy - (lift if yy < -4 else 0), "leg")
    fingers(img, x - 1, y)
    if petal is not None:
        px, py = x - 7 + round(1.6*math.sin(petal*0.9)), y + 1 + round(petal*1.4)
        for xx, yy in ((0, 0), (1, 0), (1, 1)):
            put(img, px + xx, min(61, py) + yy, "pop")


def st_cuddle():
    """Tender: holds a heart against her chest like a cushion and rocks it; it answers with a beat."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s, lag = math.sin(TAU*t), math.sin(TAU*(t - 0.07))
        hug = bump(4*t, 1.6, 2.1, 2.7, 3.4)
        f = pose(rot=7*s - 2*hug, bend=9*lag, dx=5*s, sy=0.98 + 0.02*math.cos(2*TAU*t) - 0.04*hug, sx=1.02 + 0.03*hug, tx=3*lag, ty=-9 + 3*hug, crest=16 - 7*lag, blush=True,
                 l=(0, -4*max(0, s), 8*max(0, s)), r=(0, -4*max(0, -s), -8*max(0, -s)), eyes="happy" if 0.36 < t < 0.86 else "half", mouth="closed")
        x, y = mouth_px(f)
        beat = hit(4*t) > 0.75 or hug > 0.6
        cx, cy = round(x) - 1, round(y) + 4
        grip(f, True, cx - 5, cy + 5); grip(f, False, cx + 5, cy + 5)
        f["prop"] = (heart, cx, cy, beat)
        fr.append(f)
    rise(fr, 14, 15, ["heart1", "heart", "heart", "heart1"], 40, 15, 3, -13, 2, "pop")
    return follow(fr, True, phones=0.4, wings=0)


def heart(img, f, cx, cy, big):
    rows = HEART if big else HEART_S
    stamp(img, rows, cx - len(rows[0])//2, cy + (0 if big else 1))
    fingers(img, cx - 6, cy + 4); fingers(img, cx + 4, cy + 4)


def st_prowl():
    """Mysterious: tiptoes on the spot behind a lantern, and looks where the light does not reach."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        left = bump(4*t, 0.1, 0.5, 1.7, 2.1)
        side = 1 - 2*left
        step = abs(math.sin(TAU*t*2))
        f = pose(rot=3*side, bend=8*side, sy=0.95 + 0.06*step, sx=1.02 - 0.03*step, dy=-4*step, air="planted", tx=9*side, ty=-1, crest=-6*side,
                 l=(-3, -13*max(0, math.sin(TAU*t*2)), 14*max(0, math.sin(TAU*t*2))), r=(3, -13*max(0, -math.sin(TAU*t*2)), -14*max(0, -math.sin(TAU*t*2))),
                 wl=-92 + 8*step, ll=0.8, wr=18 + 7*math.sin(TAU*t), lr=1.05, eyes="side", look=(1, 0) if side > 0 else (-1, 0), mouth="flat")
        fr.append(f)
    follow(fr, True, phones=0.4, wings=0.4)
    return lamps(fr)


def lamps(fr, start=0):
    n = len(fr)
    for i, f in enumerate(fr):
        x, y = tip_px(f, False)
        px = tip_px(fr[i - 3], False)[0] if (start == 0 or i >= 3) else x
        f["lamp"] = (x, y, i//3, True, max(-2, min(2, (px - x)*0.7 + 1.3*math.sin(TAU*i/n*2 - 1))))
        f["prop"] = (with_lamp, f["prop"])
    return fr


def with_lamp(img, f, inner=None):
    lantern(img, f, *f["lamp"])
    if inner:
        inner[0](img, f, *inner[1:])


def st_bounce():
    """Urban: cap on, knees loose, the shoulder drops on the beat and the wing says «easy»."""
    n, fr = 24, []
    for i in range(n):
        b = i/6
        t = i/n
        d = hit(b, 1.6)
        s = math.sin(TAU*b/2 + 0.4)
        easy = bump(b, 1.9, 2.4, 3.3, 3.9)
        press = hit(b, 1.0)*easy
        fr.append(pose(hat=True, sy=1.02 - 0.12*d, sx=0.99 + 0.06*d, rot=6*s, bend=-9*s + 4, dx=6*s, tx=5 + 5*s, ty=7*d - 2, crest=6,
                       wl=-78 + 10*d, ll=0.9, wr=-96 + (62 - 30*press)*easy, lr=0.9 + 0.25*easy,
                       l=(-6, 0, 6), r=(8, -6*hit(b + 0.5, 1), -14*hit(b + 0.5, 1)), eyes="half", look=(1, 0) if s > -0.2 else (0, 0), mouth="smirk"))
    return follow(fr, True, crest=0.5)


def st_listen():
    """Calm, or a song she does not know yet: a wing on the headphone, eyes shut, nodding along and humming."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        b = 4*t
        d = hit(b)
        peep = 0.62 < t < 0.86
        fr.append(pose(sy=1.02 - 0.05*d, sx=0.99 + 0.025*d, rot=-4 + 4*math.sin(TAU*t), bend=-5 + 8*math.sin(TAU*(t - 0.05)), ty=6*d - 2, tx=-3 + 5*math.sin(TAU*(t - 0.1)),
                       wl=30 - 4*d, ll=0.66, front="l", wr=-100 + 10*math.sin(TAU*t), lr=0.8, r=(3, -6*hit(b + 0.5, 1.4), -12*hit(b + 0.5, 1.4)),
                       eyes="blink" if i in (19, 27) else "open" if peep else "closed", look=(0, -1), glow=d > 0.5))
    notes(fr, 3, 17, 40, 16, 3, -13, 2, "cush", False)
    return follow(fr, True, wings=0)


# --- singing ----------------------------------------------------------------------------------------
def sad_song(cry):
    """Head low, eyes shut, the weight going slowly from side to side; on the long note she looks for air."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s, lag = math.sin(TAU*t), math.sin(TAU*(t - 0.09))
        up = bump(4*t, 1.4, 2.2, 3.0, 3.8)
        f = pose(rot=5*s + 3 - 7*up, bend=8*lag + 9 - 17*up, dx=5*s, sy=0.91 + 0.02*math.sin(2*TAU*t) + 0.08*up, sx=1.04 - 0.05*up, tx=4 + 2*lag - 2*up, ty=6 - 9*up,
                 crest=50 - 30*up, hy=2, wr=-106 + 5*lag + 26*up, lr=0.82, eyes="hurt", mouth="hurt.m")
        fr.append(f)
    follow(fr, True, phones=0.4, wings=0)
    for f in fr:
        with_mic(f)
    if cry:
        for i, f in enumerate(fr):
            k = i - 5
            if 0 <= k < 5:
                tear(fr, i, f, "fill", k//2)
            elif 5 <= k < 14:
                tear(fr, i, f, "roll", round(1 + (k - 5)**1.45*0.55))
            elif 14 <= k < 18:
                tear(fr, i, fr[18], "fall", 14 + round((k - 14)**2*1.2 + (k - 14)))
            elif 18 <= k < 21:
                tear(fr, i, fr[18], "splash", k - 18)
        for f in fr:
            f["prop"] = (tears, f["prop"])
    return fr


def st_sing_sad():
    return sad_song(False)


def st_sing_sad_tear():
    return sad_song(True)


def st_sing_blue():
    """Melancholic: sings to somebody who is not here; the free wing goes out after them and comes back empty."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s, lag = -math.cos(TAU*t), -math.cos(TAU*(t - 0.08))
        out = bump(4*t, 0.9, 2.1, 2.9, 3.8)
        fr.append(pose(rot=3*s - 3*out, bend=6*lag + 5 + 6*out, dx=4*s, sy=0.96 + 0.05*out, sx=1.02 - 0.03*out, tx=7 + 4*out, ty=1 - 9*out, crest=22 - 16*out,
                       wr=-104 + 92*out, lr=0.85 + 0.35*out, eyes="half" if t < 0.72 else "closed", look=(1, -1) if out > 0.35 else (0, 0), mouth="hurt.m",
                       l=(0, 0, 0), r=(3*out, 0, 0)))
    follow(fr, True, phones=0.4, wings=0.4)
    for f in fr:
        with_mic(f)
    return leaf(fr, 6, 25, 43, 2)


def st_sing_tender():
    """Ballad: a wing on the heart, and on the long note she opens it to give it away."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s, lag = -math.cos(TAU*t), -math.cos(TAU*(t - 0.07))
        give = bump(4*t, 1.7, 2.6, 3.0, 3.9)
        f = pose(rot=6*s + 2*give, bend=10*lag - 3*give, dx=6*s, sy=0.97 + 0.02*math.cos(2*TAU*t) + 0.05*give, sx=1.01 - 0.03*give, tx=3*lag + 3*give, ty=2 - 7*give, crest=14 - 14*give, blush=True,
                 wr=-20, lr=1.2, front="r" if give < 0.42 else "", l=(0, -4*max(0, s), 8*max(0, s)), r=(0, -4*max(0, -s), -8*max(0, -s)),
                 eyes="half" if give < 0.3 else "closed", mouth="soft")
        fr.append(f)
    follow(fr, True, phones=0.4, wings=0)
    for i, f in enumerate(fr):
        give = bump(i/8, 1.7, 2.6, 3.0, 3.9)
        if give < 0.95:                  # folded, the tip rests on her chest, under the mouth
            x, y = mouth_px(f)
            g = grip(dict(f), False, round(x) + 3, min(56, round(y) + 8))
            f["wr"], f["lr"], f["rn"] = g["wr"] + (f["wr"] - g["wr"])*give, g["lr"] + (f["lr"] - g["lr"])*give, g["rn"] + (1 - g["rn"])*give
        with_mic(f)
    rise(fr, 19, 14, ["heart1", "heart", "heart2", "heart2", "heart", "heart1"], 43, 20, 3, -17, 2, "pop")
    return fr


HAPPY0 = dict(sy=0.87, sx=1.07, rot=0, bend=0, wr=-50, eyes="happy", mouth="said.m", l=(-3, 0, 0), r=(3, 0, 0), e="in")


def st_sing():
    """Happy: a hop on every beat, from one foot to the other, with the free wing answering."""
    ks = []
    for k in range(4):
        s = 1 if k % 2 == 0 else -1
        ks += [(6*k, {**HAPPY0, "rot": 5*s if k else 0, "bend": -6*s if k else 0, "dx": 8*s if k else 0, "wr": (-50, 18, -46, 30)[k]}),
               (6*k + 3, dict(sy=1.11, sx=0.95, dx=2*s, dy=-22, air=True, rot=-6*s, bend=6*s, tx=5*s, ty=-5, wr=(24, -36, 34, -40)[k], lr=1.2, eyes="happy" if k < 3 else ("open", "happy"), mouth="said.m",
                              l=(0, -5, 16*s), r=(0, -5, 16*s), e="out"))]
    fr = follow(act(24, ks, True), True)
    for f in fr:
        with_mic(f)
    notes(fr, 3, 13, 42, 20, 2, -17)
    notes(fr, 15, 13, 3, 20, -1, -17)
    return fr


def st_sing_point():
    """Happy, second half: finds you in the crowd, points at you on the accent and winks."""
    you = dict(sy=0.98, sx=1.01, rot=9, bend=13, dx=3, tx=12, ty=0, wr=-22, lr=1.25, eyes=("open", "happy"), look=(1, 0), mouth="said.m", l=(-8, 0, 8), r=(6, 0, 0))
    ks = [(0, HAPPY0), (3, dict(sy=1.06, sx=0.97, rot=-7, bend=-8, wr=24, eyes="happy", mouth="said.m")), (6, {**you, "e": "back"}), (9, {**you, "sy": 1.02}), (12, {**you, "sy": 0.93, "sx": 1.04, "rot": 11}), (15, {**you, "sy": 1.03, "rot": 7}),
          (18, dict(sy=0.88, sx=1.07, wr=-70, eyes="happy", mouth="said.m")), (21, dict(sy=1.12, sx=0.94, dy=-20, air=True, rot=-5, wr=40, lr=1.3, eyes="happy", mouth="said.m", l=(0, -5, -14), r=(0, -5, 14), e="out"))]
    fr = follow(act(24, ks, True), True)
    for f in fr:
        with_mic(f)
    for k, g in enumerate(("spark", "spark5", "spark5", "spark", "crumb")):
        fr[6 + k]["fx"].append((g, 47 - (g == "spark5"), 24, "pop"))
    notes(fr, 14, 13, 3, 20, -1, -17)
    return fr


def rays(f, x, y, r0, r1, n, turn, col="pop"):
    """Short pixel strokes flying out from a point."""
    f.setdefault("rays", []).append((x, y, r0, r1, n, turn, col))


def draw_rays(img, f, inner=None):
    taken = np.array(img)[:, :, 3] > 0
    for x, y, r0, r1, n, turn, col in f.get("rays", []):
        for a in range(n):
            t = TAU*(a + turn)/n
            if math.sin(t) > 0.45:
                continue
            for r in np.arange(r0, r1, 1.0):
                px, py = round(x + r*math.cos(t)), round(y + r*math.sin(t))
                if 0 <= px < 64 and 0 <= py < 64 and not taken[py, px]:
                    put(img, px, py, col if r > r0 + 1 else "popl")
    if inner:
        inner[0](img, f, *inner[1:])


EUPH0 = dict(sy=0.76, sx=1.14, l=(-7, 0, 0), r=(7, 0, 0), wr=-30, eyes="happy", mouth="loud.m", e="in")


def st_sing_euphoric():
    """The chorus: two jumps that hang in the air, then feet apart and the note thrown at the ceiling."""
    sky = dict(sy=1.09, sx=0.95, dy=-50, air=True, wr=22, lr=1.42, ty=-9, eyes="happy", mouth="loud.m", l=(0, -8, -24), r=(0, -8, 24), e="out")
    belt = dict(sy=1.12, sx=0.95, rot=-13, bend=-20, tx=-4, ty=-14, wr=-34, lr=1.3, eyes="closed", mouth="loud.m", l=(-13, 0, 0), r=(13, 0, 0))
    ks = [(0, EUPH0), (2, {**EUPH0, "sy": 0.8, "wr": -60}), (5, {**sky, "rot": 6}), (8, {**sky, "dy": -56, "wr": 34, "rot": 9, "e": "lin"}), (11, dict(sy=1.08, sx=0.95, dy=-18, air=True, rot=4, wr=44, lr=1.3, eyes="happy", mouth="loud.m", e="in")),
          (12, {**EUPH0, "wr": 10}), (14, {**EUPH0, "sy": 0.8, "wr": -50}), (17, {**sky, "rot": -8, "eyes": "star"}), (20, {**sky, "dy": -56, "rot": -11, "wr": 36, "eyes": "star", "e": "lin"}), (23, dict(sy=1.08, sx=0.95, dy=-18, air=True, rot=-4, wr=44, lr=1.3, eyes="star", mouth="loud.m", e="in")),
          (24, {**EUPH0, "l": (-13, 0, 0), "r": (13, 0, 0)}), (27, {**belt, "e": "back"}), (31, {**belt, "wr": -4, "rot": -15}), (35, {**belt, "wr": 26, "rot": -16, "sy": 1.14}), (39, {**belt, "wr": 40, "rot": -14}),
          (42, dict(sy=0.86, sx=1.08, rot=6, bend=8, wr=-66, l=(-10, 0, 0), r=(10, 0, 0), eyes="happy", mouth="loud.m", e="in")), (45, dict(sy=1.08, sx=0.96, dy=-10, air=True, wr=10, lr=1.2, eyes="happy", mouth="loud.m", e="out"))]
    fr = follow(act(48, ks, True), True, crest=1.1)
    for i, f in enumerate(fr):
        shake = i % 2 if 29 <= i <= 40 else 0
        with_mic(f, shake=shake)
        for a, start in ((5, 0.5), (17, 0.0), (28, 0.25)):
            k = i - a
            if 0 <= k < 7:
                rays(f, 32, 34 if a == 28 else 26, 22 + 2.2*k, 25 + 2.2*k + (2 if k < 3 else 0), 12, start)
        f["prop"] = (draw_rays, f["prop"])
    for k, x in ((0, 2), (12, 43)):
        for j, g in enumerate(("puff", "puff2", "puff1")):
            fr[k + j]["fx"] += [(g, 3 - j, 44, "glow"), (g, 42 + j, 44, "glow")]
    notes(fr, 6, 14, 45, 18, 1, -15)
    notes(fr, 20, 14, 0, 18, -1, -15)
    notes(fr, 31, 14, 44, 14, 2, -13)
    return fr


RAP0 = dict(hat=True, sy=0.90, sx=1.05, rot=5, bend=-6, dx=5, tx=8, ty=5, wr=-20, lr=1.15, eyes="half", look=(1, 0), mouth="smirk", l=(-7, 0, 5), r=(8, 0, 0), e="in")


def rap(ks):
    fr = follow(act(24, ks, True), True, crest=0.5)
    for f in fr:
        x, y = mouth_px(f)
        f["mic"] = (round(x) - 12, round(y) + 1)
        f["wx"] = 0
        grip(f, True, f["mic"][0] + 1, f["mic"][1] + 2)
        f["prop"] = (flat_mic,)
        if f["wr"] < -120 and "r" not in f["front"]:
            f["front"] += "r"
    return fr


def st_sing_rap():
    """Verse: the mic flat, the body answering the bass, the free wing chopping every beat of the line."""
    up = {**RAP0, "sy": 1.03, "sx": 0.98, "ty": -3, "e": "out"}
    ks = [(0, RAP0), (2, {**up, "wr": 22, "rot": 2}), (5, {**RAP0, "wr": -52, "rot": -2, "sy": 0.96}), (6, {**RAP0, "rot": -5, "bend": 8, "dx": -5, "tx": 4, "wr": -58}),
          (9, {**up, "rot": -3, "bend": 3, "wr": 8}), (12, {**RAP0, "wr": -60, "lr": 1.2}), (15, {**up, "wr": 26, "lr": 1.25}), (18, {**RAP0, "rot": -5, "bend": 8, "dx": -5, "tx": 4, "wr": -30}), (20, {**up, "wr": -4, "rot": -2}), (22, {**RAP0, "wr": -34, "sy": 0.97, "rot": 2})]
    fr = rap(ks)
    for f0 in (5, 12, 18):
        for k in range(2):
            fr[f0 + k]["fx"].append(("dash", 45 + k, 34 - k, "pop"))
    return fr


def st_sing_rap_flex():
    """Punchline: folds the wing over her chest, waits half a beat, and throws it open."""
    cross = {**RAP0, "wr": -196, "lr": 0.8, "tx": 2, "rot": -5, "bend": -5, "dx": -2, "sy": 0.93, "eyes": "closed", "mouth": "smirk"}
    flex = {**RAP0, "wr": 4, "lr": 1.42, "rot": 9, "bend": 9, "tx": 12, "ty": -6, "sy": 1.07, "sx": 0.96, "eyes": "side", "e": "back"}
    ks = [(0, RAP0), (3, {**RAP0, "sy": 1.0, "wr": -110, "rot": 0}), (6, cross), (9, {**cross, "sy": 0.98, "rot": -7}), (12, {**cross, "sy": 0.89, "rot": -8}), (15, flex), (18, {**flex, "sy": 1.0, "wr": -8}), (21, {**flex, "sy": 1.04, "wr": 0})]
    fr = rap(ks)
    for k, g in enumerate(("spark", "spark5", "spark5", "spark", "crumb")):
        fr[14 + k]["fx"].append((g, 47 - (g == "spark5"), 14, "pop"))
    return fr


BASE = (53, PIVOT[1] - 1)
ROCK0 = dict(sy=0.84, sx=1.07, rot=9, bend=18, tx=5, ty=8, wl=-70, ll=0.9, eyes="rage", mouth="flat", l=(-14, 0, 0), r=(9, 0, 0), e="in")


def rock(ks, shake=()):
    fr = follow(act(24, ks, True), True, crest=1.4, phones=1.1)
    for i, f in enumerate(fr):
        f["dx"] += 2.5*((i % 2)*2 - 1) if i in shake else 0
        with_stand(f)
    return fr


def st_sing_rock():
    """Feet nailed down, one wing on the stand, the other beating the air: the head goes down with the snare and comes up shouting."""
    up = dict(sy=1.07, sx=0.96, rot=-5, bend=-10, tx=2, ty=-7, wl=30, ll=1.1, eyes="rage", mouth="flat", l=(-14, 0, 0), r=(9, 0, 0), e="out")
    ks = [(0, ROCK0), (3, up), (6, {**ROCK0, "rot": 5, "bend": 12, "ty": 8, "tx": 8, "wl": -30}), (9, {**up, "rot": -8, "bend": -14, "wl": 44}), (12, ROCK0), (15, up), (18, {**ROCK0, "rot": -3, "bend": -4, "tx": -3, "ty": 8, "wl": -40, "eyes": "angry"}), (21, {**up, "rot": 2, "bend": 2, "wl": 40, "eyes": "angry"})]
    fr = rock(ks)
    for f0 in (3, 15):
        for k in range(3):
            fr[f0 + k]["fx"].append((("spark", "spark5", "crumb")[k], 4 - (k == 1), 14 - 2*k, "pop"))
    return fr


def st_sing_rock_scream():
    """The long shout: drags the stand back with her, shakes with it, and comes down like a door."""
    back = dict(sy=1.13, sx=0.94, rot=-15, bend=-24, tx=-4, ty=-14, wl=-22, ll=1.1, eyes="squeeze", mouth="flat", l=(-12, 0, 0), r=(8, 0, -6), e="out")
    ks = [(0, ROCK0), (4, back), (8, {**back, "rot": -17}), (13, {**back, "rot": -18, "sy": 1.15}), (17, {**back, "rot": -16}), (20, {**back, "rot": -4, "bend": -4, "sy": 1.05, "wl": 40, "e": "in"})]
    fr = rock(ks, range(5, 18))
    for i, f in enumerate(fr):
        for a in (4, 10):
            k = i - a
            if 0 <= k < 6:
                rays(f, 34, 34, 22 + 2.4*k, 26 + 2.4*k, 11, 0.5 if a == 10 else 0.0)
        f["prop"] = (draw_rays, f["prop"])
    return fr


def st_sing_whisper():
    """Quiet: sits on the edge, both wings round the mic, and sings it to herself."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        s, lag = math.sin(TAU*t), math.sin(TAU*(t - 0.08))
        close = bump(4*t, 1.9, 2.5, 3.0, 3.7)
        f = pose(dy=-32, air=True, l=(0, 20, 15*math.sin(TAU*t)), r=(0, 20, 15*math.sin(TAU*t + 2.4)), rot=5*s, bend=8*lag, tx=3*lag, ty=-6 + 3*close, sy=0.93 + 0.02*math.cos(2*TAU*t) - 0.02*close,
                 sx=1.03 + 0.01*close, crest=16 - 6*lag, eyes="closed" if t < 0.6 or t > 0.84 else "half", mouth="soft.m", blush=0.55 < t < 0.9)
        fr.append(f)
    follow(fr, True, phones=0.4, wings=0)
    for f in fr:
        x, y = mouth_px(f)
        m = (round(x) - 2, round(y) + 4)
        grip(f, True, m[0], m[1] + 6); grip(f, False, m[0] + 4, m[1] + 6)
        f["prop"] = (cupped, *m)
    notes(fr, 5, 18, 41, 20, 3, -14, 2, "cush", False)
    return fr


def cupped(img, f, x, y):
    stamp(img, MIC_V[:7], x, y)
    fingers(img, x - 1, y + 5); fingers(img, x + 3, y + 5)


def st_sing_mystery():
    """Mysterious: sings under her breath with the lantern up, eyes going from one corner to the other."""
    n, fr = 32, []
    for i in range(n):
        t = i/n
        left = bump(4*t, 0.2, 0.7, 1.7, 2.3)
        side = 1 - 2*left
        lean = bump(4*t, 2.5, 3.0, 3.4, 3.9)
        fr.append(pose(rot=3*side + 5*lean, bend=7*side + 9*lean, sy=0.95 + 0.03*math.sin(2*TAU*t) + 0.02*lean, sx=1.02, tx=8*side + 3*lean, ty=1, crest=-5*side + 6,
                       wr=20 + 8*math.sin(TAU*t) - 14*lean, lr=1.05 + 0.15*lean, eyes="side" if 14 != i != 15 else "blink", look=(1, 0) if side > 0 else (-1, 0), mouth="soft.m",
                       l=(-3, 0, 0), r=(3 + 4*lean, 0, 0)))
    follow(fr, True, phones=0.4, wings=0.3)
    for f in fr:
        with_mic(f)
    return lamps(fr)


# --- ways in and out -----------------------------------------------------------------------------------
def stash(img, f, inner, dy):
    inner[0](img, f, *inner[1:])


def take_softly(first, n=8):
    """The mic comes up from behind her, a breath goes in, and she closes her eyes: no show."""
    f0 = {k: v for k, v in first.items()}
    out = []
    for i in range(n):
        k = i/(n - 1)
        f = mix(pose(dy=first["dy"], air=first["air"]) if first["air"] else pose(), f0, s01(k*1.15 - 0.05))
        dip = math.sin(math.pi*min(1, k*1.6))
        air = math.sin(math.pi*max(0, (k - 0.55)/0.45))            # the breath before the first word
        f["sy"] *= 1 - 0.09*dip + 0.05*air
        f["sx"] *= 1 + 0.05*dip - 0.02*air
        f["eyes"] = "open" if i < 2 else "blink" if i == 2 else first["eyes"]
        f["mouth"] = "breath" if air > 0.3 else "closed" if i < 3 else first["mouth"]
        if first["mouth"].startswith("hurt"):        # it already hurts before the first word
            f["eyes"] = "sad" if i < 3 else first["eyes"]
            f["mouth"] = "breath" if air > 0.3 else "frown" if i < 3 else first["mouth"]
        f["hat"], f["blush"] = first["hat"], False
        f["wl"], f["wr"], f["front"] = (None if first["wl"] is None or k < 0.2 else first["wl"]), None if first["wr"] is None or k < 0.3 else -75 + (first["wr"] + 75)*s01(k), ""
        drop = round(12*(1 - s01((k - 0.15)/0.6)))
        if first.get("mic"):
            with_mic(f, drop=drop)
            if drop > 9:
                f["prop"], f["wl"], f["front"] = None, -60 - 40*k, ""
        out.append(f)
    return out


def toss(first, n=9):
    """Crouch, throw the mic up, watch it turn, catch it: she has been waiting for this part."""
    out = []
    look_up = dict(ty=-12, tx=2)
    keys = [(0, dict(sy=0.94, sx=1.03)), (2, dict(sy=0.80, sx=1.11, wl=-70, wr=-70, eyes="happy", l=(-5, 0, 0), r=(5, 0, 0))), (4, dict(sy=1.12, sx=0.93, wl=36, wr=-20, eyes="open", look=(0, -1), mouth="open", **look_up, e="out")),
            (6, dict(sy=1.03, sx=0.98, wl=30, wr=-34, eyes="open", look=(0, -1), mouth="open", **look_up)), (8, {**{k: first[k] for k in ("sy", "sx", "rot", "bend", "tx", "ty", "eyes", "mouth", "hat")}, "wl": -20, "wr": -50})]
    out = act(n, keys)
    follow(out, stiff=0.5)
    for i, f in enumerate(out):
        if first["hat"]:
            f["hat"] = True
        if 3 <= i <= 6:
            f["prop"] = (flying_mic, i, (30, 9, 2, 8)[i - 3] if i > 3 else 26)
        elif i == 7:
            with_mic(f, drop=-5)
        elif i == 8:
            with_mic(f)
    return out


def flying_mic(img, f, i, y):
    stamp(img, (MIC_V, MIC_H, MIC_T, MIC_V)[(i - 3) % 4], 12 if i % 2 else 9, y)


def drop_stand(first, n=9):
    """The stand comes down from the ceiling and shakes the floor; she grabs it before it settles."""
    keys = [(0, dict(sy=0.95, sx=1.03, look=(0, -1))), (2, dict(sy=1.05, sx=0.98, ty=-10, tx=6, eyes="wide", look=(0, -1), mouth="o")), (3, dict(sy=0.82, sx=1.1, eyes="squeeze", wl=-20, wr=-20, e="in")), (5, dict(sy=1.08, sx=0.96, eyes="angry", wl=-50, wr=-50, mouth="grin", e="out")),
            (8, {k: first[k] for k in ("sy", "sx", "rot", "bend", "tx", "ty", "eyes", "mouth", "l", "r")})]
    out = act(n, keys)
    follow(out, stiff=0.5)
    for i, f in enumerate(out):
        if i < 1:
            continue
        rest = (48, 43)
        if i < 6:
            off = (0, -34, -14, 0, 0, 0)[i]
            f["prop"] = (stand, (BASE[0], BASE[1] + off), (rest[0] + (0, 0, 0, -2, 2, -1)[i], rest[1] + off))
        else:
            with_stand(f)
        if 3 <= i < 7:
            f["fx"] += [(("puff", "puff2", "puff2", "puff1")[i - 3], 38 - (i - 3)*2, 44, "glow"), (("puff", "puff2", "puff2", "puff1")[i - 3], 48 + (i - 3), 44, "glow")]
    return out


def cap_on(first, n=9, mic=True):
    """The cap falls on her head, she squashes under it, tips it straight, and only then the mic."""
    keys = [(0, dict(sy=0.97)), (2, dict(sy=1.04, sx=0.98, ty=-10, look=(0, -1))), (3, dict(sy=0.80, sx=1.1, eyes="squeeze", hat=True, e="in")), (5, dict(sy=1.05, sx=0.97, rot=-5, wr=52, lr=1.15, eyes="half", hat=True, mouth="smirk", e="out")),
            (6, dict(sy=1.02, rot=-2, wr=44, lr=1.15, eyes="half", hat=True, mouth="smirk")), (8, {k: first[k] for k in ("sy", "sx", "rot", "bend", "tx", "ty", "dx", "eyes", "mouth", "hat", "wr", "lr", "l", "r")})]
    out = act(n, keys)
    follow(out, crest=0.6, stiff=0.5)
    for i, f in enumerate(out):
        if i < 3:
            f["prop"] = (falling_cap, (2, 4, 10)[i])
        if mic and i >= 7:
            x, y = mouth_px(f)
            f["mic"] = (round(x) - 12, round(y) + (4 if i == 7 else 1))
            grip(f, True, f["mic"][0] + 1, f["mic"][1] + 2)
            f["prop"] = (flat_mic,)
    return out


def falling_cap(img, f, y):
    stamp(img, ["     kkkkkkk   ", "   kkLLPPPPkk  ", "  kPLPPPPPPPPk ", " kPPPPPPPPPPPPk", "kDDDDDDDDDDDDDk", "kkkkkkkkkkkkkkk"], 25, y)


def light_up(first, n=9):
    """Dark; a wing goes up with the lantern; two sparks, and the flame takes."""
    keys = [(0, dict(sy=0.96)), (2, dict(sy=0.86, sx=1.07, wr=-60, eyes="side", look=(-1, 0), tx=-6, mouth="flat")), (5, dict(sy=1.03, sx=0.98, wr=14, eyes="side", look=(1, 0), tx=6, mouth="flat", e="out")),
            (8, {k: first[k] for k in ("sy", "sx", "rot", "bend", "tx", "ty", "eyes", "look", "mouth", "wr", "lr", "wl", "ll")})]
    out = act(n, keys)
    follow(out, stiff=0.5, wings=0.3)
    for i, f in enumerate(out):
        if f["wr"] is None or i < 2:
            continue
        inner = None
        if first.get("mic") and i >= 5:
            with_mic(f, drop=(8, 5, 2, 0)[i - 5])
            inner = f["prop"]
        elif i < 5:
            f["wl"] = None
        x, y = tip_px(f, False)
        f["lamp"] = (x, y, i, i >= 6, (1, 1, 0, -1, 0, 1, 0)[i - 2])
        f["prop"] = (with_lamp, inner)
        if i in (4, 5):
            f["fx"].append(("spark" if i == 5 else "crumb", x - OX - 1, y - OY + 4, "popl"))
    return out


def put_away(first, n=6):
    """Lets the last note go, a small bow, and whatever she held goes back behind her."""
    out = []
    for i in range(n):
        k = (i + 1)/(n + 0.0)
        stand_ = pose(dy=first["dy"], air=first["air"]) if first["air"] else pose()
        f = mix(first, stand_, s01(k))
        bow = math.sin(math.pi*k)
        f["sy"] *= 1 - 0.10*bow
        f["sx"] *= 1 + 0.05*bow
        f["ty"] += 7*bow
        f["bend"] += 7*bow
        f["eyes"] = "closed" if k < 0.75 else "blink" if k < 0.95 else "open"
        f["mouth"] = "closed"
        if first["mouth"].startswith("hurt"):
            f["eyes"], f["mouth"] = "hurt" if k < 0.8 else "sad", "frown"
        f["hat"] = first["hat"] and k < 0.6
        f["front"] = ""
        f["blush"] = False
        if first.get("mic") and first["prop"] and k < 0.6:
            if first["prop"][0] is flat_mic:
                x, y = mouth_px(f)
                f["mic"] = (round(x) - 12 - round(6*k), round(y) + 3 + round(9*k))
                grip(f, True, f["mic"][0] + 1, f["mic"][1] + 2)
                f["prop"] = (flat_mic,)
            else:
                with_mic(f, drop=round(12*k))
        elif first["prop"] and first["prop"][0] is stand:
            lean = round(5*k)
            f["wl"], f["wr"], f["hand"] = -60 - 20*k, -60 - 20*k, None
            down = round(40*max(0, k - 0.3))
            f["prop"] = (stand, (BASE[0], BASE[1] + down), (48 + lean//2, 43 + down)) if k < 0.7 else None
        else:
            f["prop"] = None
            f["wl"] = None
        if first.get("lamp") and k < 0.7:
            f["wr"] = first["wr"] - 60*k
            x, y = tip_px(f, False)
            f["lamp"] = (x, y, i, k < 0.3, 0)
            f["prop"] = (with_lamp, f["prop"])
        out.append(f)
    return out


def of(intro, **kw):
    """An intro written for the strip's own first pose."""
    return lambda first: intro(first, **kw)


# name -> (function, frames a beat, still, family, intro, outro, pivot, beats)
def song(fn, fpb, still, family=None, intro=None, outro=None, pivot=(24, 46), beats=4, fps=None):
    return dict(fn=fn, fps=fps or 10, loop=True, still=still, beats=beats, fades=intro is None, pivot=list(pivot), family=family, intro=intro, outro=outro, fpb=fpb)


SIT = (24, 40)
SONGS = {
    "listen": song(st_listen, 8, 0), "sway": song(st_sway, 8, 21),
    "mope": song(st_mope, 10, 12, pivot=SIT), "cuddle": song(st_cuddle, 8, 18), "prowl": song(st_prowl, 8, 26, intro=light_up, outro=put_away),
    "bounce": song(st_bounce, 6, 16, intro=of(cap_on, mic=False), outro=put_away),
    "sing": song(st_sing, 6, 3, "sing", toss, put_away), "sing_point": song(st_sing_point, 6, 7, "sing", toss, put_away),
    "sing_sad": song(st_sing_sad, 8, 1, "sing_sad", take_softly, put_away), "sing_sad_tear": song(st_sing_sad_tear, 8, 13, "sing_sad", take_softly, put_away),
    "sing_blue": song(st_sing_blue, 8, 18, "sing_blue", take_softly, put_away), "sing_tender": song(st_sing_tender, 8, 23, "sing_tender", take_softly, put_away),
    "sing_whisper": song(st_sing_whisper, 8, 2, "sing_whisper", None, None, SIT),
    "sing_mystery": song(st_sing_mystery, 8, 28, "sing_mystery", light_up, put_away),
    "sing_euphoric": song(st_sing_euphoric, 6, 6, "sing_euphoric", toss, put_away, beats=8),
    "sing_rap": song(st_sing_rap, 6, 2, "sing_rap", cap_on, put_away), "sing_rap_flex": song(st_sing_rap_flex, 6, 15, "sing_rap", cap_on, put_away),
    "sing_rock": song(st_sing_rock, 6, 3, "sing_rock", drop_stand, put_away), "sing_rock_scream": song(st_sing_rock_scream, 6, 8, "sing_rock", drop_stand, put_away),
}
