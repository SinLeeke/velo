"""Veli's acting: one function per strip. Everything here is a pose list for veli_rig.draw_frame.

Dances are written in beats: frame 0 is the hit, and every `BEAT` frames there is another one, so
Mascot.qml only has to put frame 0 on the song's beat. Steps of one style start from the same crouch
(CROUCH), which is what lets them follow each other without a cut.
"""
import math

from veli_rig import OX, OY, act, body_xf, dot, follow, mix, pixmap, pose, rise, to_px

TAU = 2*math.pi
BEAT = 6            # frames per beat in every dance
BAR = 4*BEAT        # one strip = 4 beats


def wave_(t, phase=0.0):
    return math.sin(TAU*(t + phase))


def hit(b, sharp=1.3):
    """1 on every beat, 0 halfway: falls fast into the beat and floats out of it."""
    return ((1 + math.cos(TAU*b)) / 2)**sharp


def beats():
    return [i / BEAT for i in range(BAR)]


# --- rest and small life ------------------------------------------------------------------------
def st_idle():
    fr = []
    for i in range(20):
        b = wave_(i/20)
        fr.append(pose(sy=1 + 0.035*b, sx=1 - 0.018*b, fold=5*wave_(i/20, -0.15), crest=5*wave_(i/20, -0.2), hy=-1.5*max(0, b),
                       eyes="blink" if i in (12, 13) else "open"))
    return fr


def st_look():
    return follow(act(22, [
        (0, dict()), (2, dict(eyes="blink", sy=0.97, sx=1.02)), (5, dict(tx=-13, bend=-8, rot=-3, look=(-1, 0), e="snap")),
        (9, dict(tx=-13, bend=-9, rot=-3, look=(-1, 0))), (10, dict(tx=-12, bend=-8, rot=-3, look=(-1, 0), eyes="blink")),
        (11, dict(tx=-4, eyes="blink", sy=0.96, sx=1.02)), (14, dict(tx=13, bend=10, rot=4, look=(1, -1), sy=1.03, e="snap")),
        (18, dict(tx=13, bend=10, rot=4, look=(1, -1), sy=1.03)), (19, dict(tx=6, eyes="blink", sy=0.98)), (21, dict())]))


def st_preen():
    """Turns to the near wing, lifts it and combs it with quick little bites, then shakes it."""
    down, up = dict(tx=-20, ty=12, bend=-26, rot=-7, wl=-28, ll=0.92, eyes="closed", sy=0.95, sx=1.02), None
    up = {**down, "ty": 5, "bend": -21, "wl": -22, "mouth": "o"}
    keys = [(0, dict()), (3, dict(tx=-8, sy=1.04, sx=0.98, wl=-20, eyes="open", look=(-1, 0)))]
    keys += [(6 + 2*k, down if k % 2 == 0 else up) for k in range(5)]
    keys += [(17, dict(sy=1.05, sx=0.97, wl=2, rot=2, eyes="happy", e="out")), (18, dict(wl=-30, rot=-2, eyes="happy")),
             (19, dict(wl=0, rot=2, eyes="happy")), (20, dict(wl=-35, eyes="happy")), (22, dict(sy=0.97, sx=1.02)), (23, dict())]
    return follow(act(24, keys))


def st_peck():
    """Finds a crumb on the bar: aims, stabs, chews."""
    aim = dict(bend=16, rot=5, ty=6, tx=8, sy=1.03, look=(0, 1), fold=12)
    stab = dict(bend=44, rot=20, ty=26, tx=16, sy=0.84, sx=1.07, dx=6, eyes="blink", fold=42, crest=-10)
    back = dict(bend=24, rot=9, ty=12, tx=10, sy=0.96, fold=20, look=(0, 1))
    fr = follow(act(20, [(0, dict()), (3, aim), (5, {**stab, "e": "in"}), (7, back), (9, {**stab, "e": "in"}), (11, back),
                         (13, {**stab, "e": "in"}), (16, dict(sy=1.05, sx=0.97, eyes="happy", e="back")),
                         (17, dict(mouth="o", eyes="happy")), (18, dict(eyes="happy", sy=0.98)), (19, dict())]))
    for f0 in (5, 9, 13):
        for k, (x, y) in enumerate(((44, 43), (45, 41), (46, 43))):
            fr[f0 + k]["fx"].append(("crumb", x, y, "cush"))
            fr[f0 + k]["fx"].append(("crumb", x - 5 + (k % 2), y - 1 - k % 2, "leg"))
    return fr


def st_fluff():
    """Breathes in, puffs up into a ball and shakes every feather."""
    keys = [(0, dict()), (3, dict(sy=0.9, sx=1.05, eyes="closed")), (6, dict(sy=1.02, sx=1.17, eyes="squeeze", wl=-40, wr=-40, e="out"))]
    keys += [(7 + k, dict(sy=1.0, sx=1.17, rot=6*(-1)**k, wl=-40 + 16*(-1)**k, wr=-40 - 16*(-1)**k, eyes="squeeze", crest=18*(-1)**k))
             for k in range(6)]
    keys += [(14, dict(sy=1.1, sx=0.93, eyes="closed", e="out")), (16, dict(sy=0.96, sx=1.02, eyes="happy")), (17, dict())]
    fr = follow(act(18, keys))
    rise(fr, 8, 7, ["spark", "crumb"], 4, 24, -3, 12, 2, "body", False)
    rise(fr, 10, 7, ["spark", "crumb"], 43, 22, 3, 14, 2, "cush", False)
    return fr


def st_stretch():
    """Waking up: one long stretch to the ceiling, tiptoes and all, then she drops back into herself."""
    sleepy = dict(sy=0.86, sx=1.07, eyes="sleep", crest=30)
    return follow(act(26, [
        (0, sleepy), (3, {**sleepy, "sy": 0.8, "sx": 1.1}),
        (9, dict(sy=1.2, sx=0.87, wl=8, wr=10, ll=1.15, lr=1.3, eyes="squeeze", mouth="wide", e="out")),
        (12, dict(sy=1.22, sx=0.86, wl=18, wr=18, ll=1.15, lr=1.3, rot=-4, eyes="squeeze", mouth="wide")),
        (15, dict(sy=1.21, sx=0.86, wl=14, wr=20, ll=1.15, lr=1.3, rot=5, eyes="squeeze", mouth="wide")),
        (18, dict(sy=0.88, sx=1.08, wl=-40, wr=-40, eyes="closed", e="in")), (20, dict(sy=1.05, sx=0.97, eyes="blink")),
        (22, dict(sy=0.98, sx=1.01, eyes="open")), (23, dict(eyes="blink")), (25, dict())]))


def st_yawn():
    return follow(act(18, [
        (0, dict()), (3, dict(sy=0.94, sx=1.03, eyes="half", tx=3)), (7, dict(sy=1.1, sx=0.96, rot=-8, ty=-9, eyes="closed", mouth="open", wl=-8, front="", e="out")),
        (9, dict(sy=1.13, sx=0.95, rot=-10, ty=-12, eyes="squeeze", mouth="yell", wl=4)),
        (12, dict(sy=1.13, sx=0.95, rot=-11, ty=-12, eyes="squeeze", mouth="yell", wl=6)),
        (14, dict(sy=0.93, sx=1.04, rot=2, ty=4, eyes="closed", mouth="flat")), (16, dict(eyes="half")), (17, dict())]))


def st_gaze():
    """Not a film: three directions (ahead, up and ahead, straight up) x (arrive, hold, blink)."""
    dirs = [dict(tx=13, bend=13, rot=4, look=(1, 0)), dict(tx=11, ty=-9, bend=9, rot=1, sy=1.05, sx=0.98, look=(1, -1)),
            dict(tx=1, ty=-14, rot=-3, sy=1.07, sx=0.97, look=(0, -1))]
    fr = []
    for d in dirs:
        fr += [pose(**{**d, "sy": d.get("sy", 1) + 0.05, "crest": -16, "hy": 2}), pose(**d), pose(**{**d, "eyes": "blink"})]
    return fr


# --- getting around ------------------------------------------------------------------------------
def st_walk():
    """A waddle. The planted foot slides back exactly as fast as she advances, so it never skates."""
    n, stride = 12, 26.4        # 22 px/s for 1.2 s / 2 steps = 13.2 px a step in Mascot.qml's walkTo()
    fr = []
    for i in range(n):
        t = i/n
        def foot(p):
            p %= 1.0
            if p < 0.5:
                return (stride*(1 - 4*p), 0, 0)
            k = (p - 0.5)*2
            return (stride*(-1 + 2*k), -13*math.sin(math.pi*k), -18*math.sin(TAU*k))
        s = wave_(t, 0.12)
        up = abs(wave_(t, 0.0))
        fr.append(pose(l=foot(t), r=foot(t + 0.5), rot=5*s + 3, dx=3*s, sy=0.96 + 0.05*up, sx=1.02 - 0.03*up, air="planted", tx=5,
                       eyes="blink" if i == 9 else "open"))
    return follow(fr, True, stiff=0.5)


def st_fly():
    fr = []
    for i in range(8):
        t = i/8
        fr.append(pose(wl=44*wave_(t, 0.25) - 8, wr=44*wave_(t, 0.25) - 8, dy=-10 - 7*wave_(t, 0.45), rot=9, bend=7, air=True,
                       l=(8, -8, -36 + 8*wave_(t)), r=(4, -8, -36 - 8*wave_(t)), ty=-2, tx=6))
    return follow(fr, True, crest=0.7)


def st_fall():
    """Panic: wings beating out of step, legs running on nothing, crest and headphones pulled up."""
    fr = []
    for i in range(8):
        t = i/8
        fr.append(pose(wl=26 + 24*wave_(2*t), wr=26 + 24*wave_(2*t, 0.4), wx=-14, crest=-34 + 7*wave_(2*t), hy=-11, sy=1.09, sx=0.93, rot=4*wave_(t),
                       l=(-4, 7, 30*wave_(2*t)), r=(4, 7, -30*wave_(2*t)), air=True, eyes="wide", mouth="yell", dy=-14))
    return fr


def st_grabbed():
    """Dangles from the head: the body is a sack, the feet pedal, the wings push the hand away."""
    fr = []
    for i in range(12):
        t = i/12
        fr.append(pose(sy=1.13, sx=0.91, bend=-9*wave_(t), dy=-6, air=True, l=(-6*wave_(t), 9, 38*wave_(2*t)), r=(-6*wave_(t), 9, 38*wave_(2*t, 0.5)),
                       wl=-14 + 30*wave_(2*t, 0.1), wr=-14 + 30*wave_(2*t, 0.45), crest=26 + 10*wave_(t, 0.2), hy=4,
                       eyes="squeeze" if i % 12 < 8 else "wide", mouth="open"))
    return fr


def dust(fr, start, spread, big=True):
    for k in range(5):
        if start + k < len(fr):
            kind = (["puff", "puff", "puff2", "puff2", "puff1"] if big else ["puff2", "puff2", "puff1", "puff1", "puff1"])[k]
            d = spread*(1 - (1 - (k + 1)/5)**2)
            fr[start + k]["fx"] += [(kind, 8 - d, 44 - (k > 2), "glow"), (kind, 37 + d, 44 - (k > 2), "glow")]
    return fr


def st_land():
    """From low down: a soft crouch and one small rebound."""
    return dust(follow(act(9, [
        (0, dict(sy=0.8, sx=1.13, l=(-6, 0, 0), r=(6, 0, 0), wl=-8, wr=-8, eyes="squeeze")),
        (2, dict(sy=0.88, sx=1.08, l=(-4, 0, 0), r=(4, 0, 0), wl=-30, wr=-30, eyes="blink")),
        (4, dict(sy=1.08, sx=0.95, wl=-44, wr=-50, e="out")), (6, dict(sy=0.97, sx=1.02)), (8, dict())])), 0, 5, False)


def st_splat():
    """From high up: a pancake that holds, a rebound off the floor, and little stars before she recovers."""
    flat = dict(sy=0.56, sx=1.28, l=(-14, 0, 0), r=(14, 0, 0), wl=-42, wr=-42, eyes="squeeze", mouth="flat", crest=20)
    fr = follow(act(28, [
        (0, flat), (3, {**flat, "sy": 0.6, "sx": 1.25}), (6, dict(sy=1.14, sx=0.9, dy=-16, air=True, wl=10, wr=10, eyes="wide", mouth="o", e="out")),
        (9, dict(sy=0.8, sx=1.12, l=(-6, 0, 0), r=(6, 0, 0), eyes="dizzy", mouth="flat", e="in")),
        (12, dict(sy=1.0, rot=-7, bend=-9, eyes="dizzy", mouth="flat")), (16, dict(rot=7, bend=9, eyes="dizzy", mouth="flat")),
        (20, dict(rot=-4, bend=-5, eyes="dizzy", mouth="flat")), (22, dict(rot=0, eyes="blink")), (23, dict(rot=5, crest=20, eyes="squeeze")),
        (24, dict(rot=-5, crest=-20, eyes="squeeze")), (25, dict(rot=3, eyes="squeeze")), (27, dict())]))
    for i in range(10, 22):         # three stars circling the head
        for k in range(3):
            a = TAU*((i - 10)/12 + k/3)
            y = 7 + 2.5*math.sin(a)
            fr[i]["fx"].append(("spark" if math.sin(a) > -0.4 else "crumb", 23 + 15*math.cos(a), y, "cush"))
    return dust(fr, 0, 7)


def st_sit():
    """On the edge of the bar, legs swinging out of step."""
    fr = []
    for i in range(20):
        t = i/20
        b = wave_(t)
        fr.append(pose(dy=-32, l=(0, 20, 24*wave_(t)), r=(0, 20, 24*wave_(t, 0.3)), sy=0.93 + 0.02*b, sx=1.04 - 0.01*b, rot=3*wave_(t, 0.1), air=True,
                       fold=-8 + 5*b, crest=6*wave_(t, -0.1), tx=6*wave_(t, 0.35), eyes="blink" if i in (14, 15) else "open"))
    return fr


# --- moods and reactions --------------------------------------------------------------------------
def st_sleep():
    """A loaf: flat, wing pulled over like a blanket, slow deep breaths."""
    fr = []
    for i in range(20):
        b = wave_(i/20)
        fr.append(pose(sy=0.74 + 0.05*b, sx=1.13 - 0.025*b, rot=-5, bend=-7, tx=-4, ty=7 - 2*b, crest=46 - 9*b, l=(-7, 4, 0), r=(5, 4, 0), hy=2,
                       eyes="sleep", mouth="o" if b > 0.5 else "flat", fold=-16 + 7*b))
    rise(fr, 6, 14, ["z", "z", "zz", "zz", "zzz", "zzz"], 34, 15, 6, -13, 1.2, "wing")
    rise(fr, 17, 11, ["z", "z", "zz"], 32, 16, 5, -9, 1.2, "wing")
    return fr


def st_wave():
    keys = [(0, dict()), (2, dict(sy=0.9, sx=1.05, rot=4, eyes="happy")), (5, dict(sy=1.07, sx=0.96, rot=-7, bend=8, wl=26, eyes="happy", mouth="open", ll=1.06, e="back"))]
    for k in range(4):
        keys.append((7 + 2*k, dict(sy=1.03, sx=0.98, rot=-7, bend=8, wl=-14 if k % 2 == 0 else 34, ll=1.06, eyes="happy", mouth="open", r=(0, 0, 0))))
    keys += [(15, dict(sy=0.95, sx=1.03, eyes="happy")), (17, dict(sy=1.01)), (18, dict())]
    return follow(act(19, keys))


def st_celebrate():
    fr = follow(act(20, [
        (0, dict(eyes="happy")), (3, dict(sy=0.74, sx=1.15, l=(-7, 0, 0), r=(7, 0, 0), wl=-52, wr=-52, eyes="squeeze")),
        (5, dict(sy=1.2, sx=0.87, dy=-24, wl=-30, wr=-30, air=True, eyes="happy", mouth="wide", l=(0, 4, 14), r=(0, 4, -14), e="out")),
        (8, dict(sy=1.05, sx=0.97, dy=-66, wl=12, wr=14, ll=1.15, lr=1.3, air=True, eyes="happy", mouth="yell", l=(0, -8, -20), r=(0, -8, 20), e="out")),
        (10, dict(sy=1.02, dy=-68, wl=2, wr=4, ll=1.15, lr=1.3, rot=6, air=True, eyes="happy", mouth="yell", l=(0, -8, -20), r=(0, -8, 20))),
        (12, dict(sy=1.1, sx=0.94, dy=-22, wl=44, wr=44, air=True, eyes="happy", mouth="yell", e="in")),
        (13, dict(sy=0.74, sx=1.17, l=(-7, 0, 0), r=(7, 0, 0), wl=10, wr=10, eyes="happy", mouth="wide", e="in")),
        (16, dict(sy=1.08, sx=0.95, wl=-20, wr=-20, eyes="happy", mouth="open", e="out")), (18, dict(sy=0.97, sx=1.02, eyes="happy")), (19, dict())]))
    # Hearts and sparks thrown up by the jump: out fast, then they fall and shrink, each at its own pace.
    hearts, sparks = ("heart", "heart2", "heart2", "heart2", "heart", "heart", "heart1"), ("spark", "spark5", "spark5", "spark", "spark", "crumb")
    for k, (deg, reach, born, life) in enumerate(((-158, 25, 5, 9), (-128, 27, 6, 11), (-100, 21, 7, 9), (-72, 24, 6, 12), (-48, 27, 5, 10), (-20, 25, 7, 10))):
        kinds, col = (hearts, "pop") if k % 2 == 0 else (sparks, "cush")
        for i in range(life):
            t = i/(life - 1)
            r = 12 + reach*(1 - (1 - t)**2.4) - 9
            x, y = 24 + r*math.cos(math.radians(deg)), 14 + r*math.sin(math.radians(deg)) + 16*t*t
            if born + i < len(fr):
                fr[born + i]["fx"].append((kinds[min(len(kinds) - 1, int(t*len(kinds)))], x - 2, y - 2, col, True))
    return fr


def st_surprise():
    """The song jumped under her: she leaves the floor and the headphones leave her."""
    fr = follow(act(14, [
        (0, dict(sy=0.8, sx=1.1, eyes="wide", mouth="o")),
        (2, dict(sy=1.25, sx=0.85, dy=-22, air=True, wl=-8, wr=-8, ll=1.1, lr=1.2, eyes="wide", mouth="yell", crest=-24, l=(-4, 4, 25), r=(4, 4, -25), e="snap")),
        (5, dict(sy=1.14, sx=0.92, dy=-26, air=True, wl=12, wr=14, ll=1.1, lr=1.2, eyes="wide", mouth="yell", crest=-24, l=(-4, 2, 30), r=(4, 2, -30))),
        (7, dict(sy=0.82, sx=1.1, wl=-10, wr=-10, eyes="wide", mouth="o", e="in")), (9, dict(sy=1.05, sx=0.97, eyes="wide", mouth="o")),
        (11, dict(sy=0.98, tx=-9, look=(-1, 0), e="snap")), (12, dict(tx=9, look=(1, 0), e="snap")), (13, dict(eyes="blink"))]))
    for i, y in ((1, 6), (2, 3), (3, 1), (4, 1), (5, 1), (6, 2), (7, 4)):
        fr[i]["fx"].append(("bang", 43, y, "pop"))
    return fr


def st_sad():
    """Deflated: head down, wings dragging, one long sigh and a tear that takes its time."""
    fr = []
    for i in range(24):
        t = i/24
        sigh = max(0, wave_(t, 0.55))**2
        fr.append(pose(sy=0.87 + 0.06*sigh, sx=1.05 - 0.03*sigh, rot=5, bend=13 - 7*sigh, ty=11 - 5*sigh, tx=5, crest=62 - 14*sigh, hy=3, fold=-24 + 8*sigh, wl=-88, ll=0.8,
                       eyes="sleep" if i in (2, 3, 4) else "sad", mouth="o" if 14 < i < 19 else "frown", look=(0, 1)))
    for k in range(6):
        fr[4 + k]["fx"].append(("tear" if k > 1 else "drop", 23 if k < 4 else 22, 31 + k*2 + max(0, k - 3), "body"))
    return fr


def st_think():
    """Wing to the chin, head tilted, foot tapping; an idea keeps almost arriving."""
    fr = []
    for i in range(20):
        t = i/20
        tap = 1 if i % 5 < 2 else 0
        look = (1, -1) if i < 10 else (-1, -1)
        side = 1 if i < 10 else -1
        fr.append(pose(rot=-7 + 2*wave_(t), bend=-9*side, tx=9*side, ty=-6, sy=1.02 + 0.015*wave_(2*t), wr=-192, lr=0.82, front="r", crest=8*side,
                       r=(3, 0, 0), l=(0, -5*tap, 12*tap), eyes="blink" if i in (9, 10) else "open", look=look, mouth="flat"))
    for i in range(18):
        for k in range(min(3, i // 5 + 1)):
            fr[i]["fx"].append(("dot", 34 + 4*k, 6 - (1 if i % 15 == 5*k + 1 else 0) , "cush"))
    return follow(fr, True, phones=0.4)


def st_talk():
    """Hosting: leans into the room, one wing explains, the other keeps the beat of the sentence."""
    mouths = ["open", "wide", "open", "closed", "yell", "open", "closed", "open", "wide", "closed", "open", "yell", "open", "closed", "flat", "closed"]
    fr = []
    for i, m in enumerate(mouths):
        t = i/16
        s = 1 if m in ("yell", "wide") else 0
        fr.append(pose(mouth=m, sy=1 + 0.05*s - 0.01, sx=1 - 0.02*s, tx=8*wave_(t), rot=5*wave_(t), bend=9*wave_(t), wl=-34 + 38*max(0, wave_(t, 0.3)) + 8*s,
                       wr=-34 + 40*max(0, wave_(t, 0.8)) + 8*s, glow=i % 4 < 2, eyes="happy" if 9 < i < 14 else "blink" if i == 6 else "open"))
    return follow(fr, True, phones=0.6)


def st_chirp():
    fr = follow(act(14, [
        (0, dict(sy=0.84, sx=1.07, eyes="happy")), (3, dict(sy=1.12, sx=0.93, dy=-16, air=True, rot=-6, wl=14, eyes="happy", mouth="open", ty=-5, e="out")),
        (5, dict(sy=1.02, dy=-18, air=True, rot=-6, wl=30, eyes="happy", mouth="wide", ty=-5)), (7, dict(sy=0.88, sx=1.06, eyes="happy", mouth="closed", e="in")),
        (9, dict(sy=1.06, sx=0.96, rot=5, eyes=("open", "happy"), mouth="open", e="out")), (11, dict(sy=0.98, rot=3, eyes=("open", "happy"))), (13, dict())]))
    rise(fr, 3, 8, ["blip", "note"], 40, 12, 2, -9, 1.5, "cush", False)
    rise(fr, 8, 6, ["heart1", "heart"], 41, 14, 1, -6, 1, "pop", False)
    return fr


def st_pet():
    """Being stroked: she melts into the hand, one foot kneads, hearts come up."""
    fr = []
    for i in range(20):
        t = i/20
        s = wave_(t)
        fr.append(pose(sy=0.9 + 0.025*wave_(2*t), sx=1.05, rot=-9 + 5*s, bend=-15 + 9*s, tx=-5, ty=-7, crest=34 + 12*wave_(t, -0.2), hy=2, fold=8*wave_(2*t),
                       r=(2, -6*max(0, wave_(2*t)), 0), eyes="happy" if i < 15 else "closed", blush=True))
    rise(fr, 0, 12, ["heart1", "heart", "heart", "heart2", "heart2"], 37, 17, 4, -14, 2, "pop")
    rise(fr, 9, 11, ["heart1", "heart", "heart"], 5, 16, -1, -10, 1.5, "pop")
    return fr


def st_ears():
    """Too loud: wings clamped over the headphones, shaking."""
    keys = [(0, dict(eyes="wide")), (3, dict(sy=0.82, sx=1.08, wl=20, wr=20, front="lr", ll=0.72, lr=0.72, eyes="squeeze", mouth="frown", bend=6, ty=5, e="snap"))]
    keys += [(4 + k, dict(sy=0.82, sx=1.08, dx=3.5*(-1)**k, wl=30, wr=30, front="lr", ll=0.72, lr=0.72, eyes="squeeze", mouth="frown", ty=5,
                          crest=16*(-1)**k)) for k in range(11)]
    keys += [(17, dict(sy=0.93, sx=1.03, wl=6, wr=6, eyes=("open", "squeeze"), mouth="flat")), (20, dict(sy=1.02)), (21, dict())]
    fr = follow(act(22, keys), phones=0.3)
    for i in range(3, 15):
        if i % 4 < 3:
            d = i % 4
            fr[i]["fx"] += [("spark" if d == 1 else "crumb", 1 - d + 1, 13 - d*2, "pop"), ("spark" if d == 1 else "crumb", 43 + d, 11 - d*2, "pop")]
    return fr


def st_lean():
    """Too quiet: leans in on one foot, wing cupped behind the headphone."""
    far = dict(rot=15, bend=26, dx=-8, tx=13, sy=1.02, wr=22, lr=0.8, front="", eyes="open", look=(1, 0), mouth="flat", l=(-10, -7, 26), r=(4, 0, 0))
    fr = follow(act(22, [
        (0, dict()), (2, dict(rot=-4, sy=0.95)), (6, {**far, "e": "back"}), (10, {**far, "rot": 17, "bend": 30, "eyes": ("open", "half")}),
        (12, {**far, "eyes": "blink"}), (13, {**far, "rot": 16}), (17, {**far, "rot": 17, "bend": 30, "eyes": ("open", "half")}),
        (20, dict(sy=0.96, sx=1.02)), (21, dict())]), phones=0.3)
    for i in range(7, 17):
        fr[i]["fx"].append(("ask", 4, 9 - (1 if i % 6 < 3 else 0), "cush"))
    return fr


# --- music --------------------------------------------------------------------------------------
def st_listen():
    """A song she does not know yet: wing on the headphone, eyes shut, nodding along."""
    fr = []
    for i, b in enumerate(beats()):
        t = i/BAR
        d = hit(b)
        fr.append(pose(sy=1.02 - 0.05*d, sx=0.99 + 0.025*d, rot=-4 + 3*wave_(t), bend=-5 + 6*wave_(t), ty=7*d - 2, wl=30, ll=0.66, front="l", tx=-3,
                       eyes="open" if 15 <= i <= 20 else "closed", look=(0, -1), glow=i % BEAT < 2))
    rise(fr, 2, 12, ["blip", "note"], 40, 14, 2, -11)
    return follow(fr, True, wings=0)


def st_sway():
    """Sad or slow: one wing over the heart, the other hanging, weight from foot to foot, never a jump."""
    fr = []
    for i in range(BAR):
        t = i/BAR
        s = -math.cos(TAU*t)
        lag = -math.cos(TAU*(t - 0.07))
        fr.append(pose(rot=8*s, bend=15*lag, dx=6*s, sy=0.95 + 0.025*abs(s), sx=1.02, tx=2*lag + 2, ty=4, crest=18 - 6*lag, fold=-8,
                       wl=-158, wr=-104, ll=0.62, lr=0.8, front="l", l=(0, -4*max(0, s), 10*max(0, s)), r=(0, -4*max(0, -s), -10*max(0, -s)),
                       eyes="closed" if 7 <= i <= 17 else "half", mouth="soft"))
    return follow(fr, True, phones=0.4, wings=0)


def st_groove():
    """Easy: a rocking bounce, wings loose at the hips, the foot keeps the beat, the head answers."""
    fr = []
    for i, b in enumerate(beats()):
        t = i/BAR
        d = hit(b)
        s = wave_(t, 0.25)
        fr.append(pose(sy=1.04 - 0.11*d, sx=0.98 + 0.055*d, rot=7*s, bend=-11*wave_(t, 0.17), dx=5*s, ty=8*d - 3, tx=8*s,
                       wl=-70 + 24*max(0, wave_(t, 0.2)), wr=-84 + 34*max(0, wave_(t, 0.7)), lr=0.95, r=(3, -7*hit(b + 0.5, 1), -14*hit(b + 0.5, 1)),
                       eyes="closed" if i < 15 else "open", look=(1, 0) if s > 0 else (-1, 0)))
    rise(fr, 3, 13, ["blip", "note"], 41, 16, 1, -12)
    return follow(fr, True)


CROUCH = dict(sy=0.84, sx=1.09, l=(-5, 0, 0), r=(5, 0, 0), wl=-34, wr=-34, eyes="happy", mouth="closed")


def st_dance():
    """Side step: out, together, out, together, with a hop into every step."""
    def out(s):
        return dict(sy=0.92, sx=1.04, dx=24*s, rot=11*s, bend=-14*s, tx=10*s, wl=34 if s < 0 else -30, wr=34 if s > 0 else -30, l=(-9 if s < 0 else 6, 0, 0), r=(9 if s > 0 else -6, 0, 0),
                    eyes="happy", mouth="open", e="in")
    def hop(s, up):
        return dict(sy=1.12, sx=0.94, dx=12*s, dy=-20, air=True, rot=5*s, wl=8, wr=8, eyes="happy", mouth="open", l=(0, 0, 10*up), r=(0, 0, 10*up), e="out")
    fr = act(BAR, [(0, CROUCH), (3, hop(1, 1)), (6, out(1)), (9, hop(1, -1)), (12, {**CROUCH, "e": "in"}), (15, hop(-1, -1)), (18, out(-1)), (21, hop(-1, 1))], True)
    rise(fr, 5, 11, ["blip", "note", "note"], 43, 18, 1, -13)
    rise(fr, 17, 11, ["blip", "note", "note"], 3, 18, -1, -13)
    return follow(fr, True)


def st_dance_spin():
    """Winds up, spins on the beat and sells the landing with a wink."""
    wind = dict(sy=0.86, sx=1.06, rot=-7, tx=-15, bend=-12, wl=-20, wr=-95, front="r", lr=0.8, eyes="happy")
    ta_da = dict(sy=1.1, sx=0.95, rot=-7, bend=-9, wl=-36, wr=38, lr=1.12, r=(10, 0, -8), eyes=("open", "happy"), mouth="open", tx=4)
    fr = act(BAR, [(0, CROUCH), (3, dict(sy=1.03, dy=-6, air=True, eyes="happy", wl=-10, wr=-10)), (6, wind), (9, {**wind, "tx": -19, "rot": -10, "sy": 0.82}),
                   (15, dict(sy=0.8, sx=1.1, wl=-20, wr=-20, eyes="happy", mouth="open")), (18, {**ta_da, "e": "back"}), (21, {**ta_da, "sy": 1.07}), (23, dict(sy=0.95, wl=-30, wr=-10, eyes="happy"))], True)
    spin = [dict(tx=20, sx=0.86), dict(back=True, sx=0.8), dict(back=True, sx=1.0, mirror=True), dict(tx=20, sx=0.82, mirror=True), dict(tx=10, sx=0.94, mirror=True)]
    for k, s in enumerate(spin):
        fr[10 + k] = pose(**{**dict(sy=1.08, dy=-15 - 4*math.sin(math.pi*k/4), air=True, wl=-14, wr=-14, eyes="happy", mouth="open", l=(9, 0, 0), r=(-9, 0, 0)), **s})
    follow(fr, True)
    for k in range(3):
        fr[18 + k]["fx"] += [("spark5" if k == 1 else "spark", 42, 2, "cush")]
    for k in range(5):
        fr[10 + k]["fx"] += [("arc", 2 - k % 2, 27 + k, "cush"), ("arc", 43 + k % 2, 24 - k, "cush")]
    return fr


def st_dance_point():
    """Saturday night: one wing to the ceiling, the hip the other way, twice each side."""
    def p(s, k):
        return dict(sy=1.12 - 0.05*k, sx=0.95, rot=-9*s, bend=20*s, dx=-10*s, tx=9*s, ty=-6, crest=0, eyes="happy", mouth="open" if k == 0 else "closed",
                    wr=(17 - 6*k) if s > 0 else -62, wl=(14 - 6*k) if s < 0 else -62, lr=1.4 if s > 0 else 0.9, ll=1.25 if s < 0 else 0.9,
                    l=(-12, 0, 12) if s > 0 else (0, 0, 0), r=(12, 0, -12) if s < 0 else (0, 0, 0), e="back")
    def dip(s):
        return dict(sy=0.88, sx=1.06, rot=5*s, bend=-6*s, wr=-95 if s > 0 else -50, wl=-95 if s < 0 else -50, eyes="happy")
    fr = act(BAR, [(0, CROUCH), (3, dip(1)), (6, p(1, 0)), (9, p(1, 1)), (12, CROUCH), (15, dip(-1)), (18, p(-1, 0)), (21, p(-1, 1))], True)
    follow(fr, True)
    for f0, x in ((6, 43), (18, 2)):
        for k, g in enumerate(("spark", "spark5", "spark")):
            fr[f0 + k]["fx"].append((g, x - (1 if g == "spark5" else 0), 3 if x > 20 else 4, "cush"))
    return fr


WIDE = dict(l=(-13, 0, 0), r=(13, 0, 0))


def st_headbang():
    """Feet nailed to the floor, everything else thrown at the beat: three hits and a whip round."""
    def down(s):
        return dict(sy=0.8, sx=1.08, rot=13*s, bend=34*s, tx=8*s, ty=23, eyes="squeeze", mouth="flat", wl=-14, wr=-14, **WIDE, e="in")
    def up(s):
        return dict(sy=1.12, sx=0.94, rot=-9*s, bend=-20*s, tx=-5*s, ty=-15, eyes="squeeze", mouth="yell", wl=-40, wr=-40, **WIDE, e="out")
    fr = act(BAR, [(0, down(1)), (3, up(1)), (6, down(1)), (9, up(1)), (12, down(-1)), (15, up(-1)), (18, down(-1)), (21, up(-1))], True)
    follow(fr, True, crest=1.5, phones=1.2)
    for f0 in (0, 6, 12, 18):
        side = 1 if f0 < 12 else -1
        for k in range(3):
            fr[f0 + k]["fx"].append((("spark", "spark5", "crumb")[k], 41 if side > 0 else 3 - (k == 1), 14 - 3*k, "pop"))
    return fr


GUITAR = ["......................kk",
          "....................kkcck",
          "..................kkiikk.",
          ".kkkk...........kkiikk...",
          "kppppkk.kkkk..kkiikk.....",
          "kpppppkkppppkkiikk.......",
          "kppwpppppkkiiikk.........",
          "kppppkkiiiiikk...........",
          ".kpppkiikkppk............",
          "..kpppppppppk............",
          "...kkppppkkk.............",
          ".....kkkk................"]


def guitar(img, f, dx=0, dy=0, wing=0):
    x, y = 10 + dx, 30 + dy
    pixmap(img, GUITAR, x, y, {"k": "ink", "p": "pop", "i": "tip", "c": "cush", "w": "white"})
    for xx, yy in ((0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2)):        # the strumming wing
        dot(img, x + 6 + xx, y + 3 + wing + yy, "wing")
    for xx, yy in ((-1, 0), (-1, 1), (3, 0), (3, 1), (0, 2), (2, 2), (1, 3), (0, -1), (1, -1), (2, -1)):
        dot(img, x + 6 + xx, y + 3 + wing + yy, "ink")


def st_solo():
    """Air guitar that got out of hand: strums every half beat and leans back on the long note."""
    down = dict(sy=0.88, sx=1.05, rot=9, bend=16, ty=4, eyes="squeeze", mouth="flat", wr=-52, **WIDE, e="in")
    up = dict(sy=1.03, sx=0.98, rot=2, bend=3, ty=-3, eyes="squeeze", mouth="flat", wr=-40, **WIDE)
    back = dict(sy=1.08, sx=0.96, rot=-15, bend=-22, tx=-6, ty=-15, eyes="closed", mouth="yell", wr=8, **WIDE, e="out")
    fr = follow(act(BAR, [(0, down), (3, up), (6, down), (9, up), (12, back), (15, {**back, "rot": -18}), (18, {**back, "rot": -14}), (21, up)], True), True, crest=1.4)
    for i, f in enumerate(fr):
        s = 3 if (i // 3) % 2 == 0 else 0
        lean = -1 if 12 <= i < 21 else 0
        f["prop"] = (guitar, lean, (-2 if lean else 0) + (1 if i % 6 < 2 else 0), s if not lean else (i % 2)*3)
    rise(fr, 12, 9, ["blip", "note", "note2"], 38, 15, 4, -13, 1, "pop")
    return fr


def st_hype():
    """Every beat is a jump: squash, launch, wings to the sky."""
    ks = []
    for k in range(4):
        s = 1 if k % 2 == 0 else -1
        f = k*BEAT
        ks += [(f, dict(sy=0.74, sx=1.15, l=(-7, 0, 0), r=(7, 0, 0), wl=-6, wr=-6, eyes="happy", mouth="wide", e="in")),
               (f + 1, dict(sy=0.8, sx=1.11, l=(-7, 0, 0), r=(7, 0, 0), wl=-24, wr=-24, eyes="happy", mouth="closed")),
               (f + 3, dict(sy=1.12, sx=0.92, dy=-52, air=True, rot=7*s, wl=-6, wr=-6, ll=1.15, lr=1.25, eyes="happy", mouth="yell", l=(0, -6, -24*s), r=(0, -6, -24*s), e="out")),
               (f + 4, dict(sy=1.06, sx=0.96, dy=-62, air=True, rot=9*s, wl=14, wr=16, ll=1.2, lr=1.35, eyes="happy", mouth="yell", l=(0, -9, 26), r=(0, -9, -26)))]
    fr = follow(act(BAR, ks, True), True, crest=0.9)
    for k in range(4):
        for j, g in enumerate(("puff", "puff2", "puff1")):
            fr[k*BEAT + j]["fx"] += [(g, 4 - j, 44, "glow"), (g, 41 + j, 44, "glow")]
        x = (2, 43)[k % 2]
        for j, g in enumerate(("crumb", "spark", "spark5", "spark")):
            fr[(k*BEAT + 2 + j) % BAR]["fx"].append((g, x - (g == "spark5"), 21 - 3*j, ("pop", "cush")[k % 2]))
    return fr


def st_hype_pump():
    """Rave feet: she runs on the spot in double time and pumps one wing, then the other."""
    fr = []
    for i, b in enumerate(beats()):
        d = hit(b)
        s = 1 if b < 2 else -1
        pump = 30 - 50*hit(b, 1)
        foot = lambda ph: (0, -21*max(0, math.sin(TAU*(b + ph))), -24*max(0, math.sin(TAU*(b + ph))))
        fr.append(pose(sy=0.96 - 0.1*d, sx=1.02 + 0.05*d, dy=-14*(1 - d), air="planted", rot=-7*s, bend=-8*s*(0.4 + 0.6*(1 - d)), ty=6*d - 3, tx=6*s,
                       wr=pump if s > 0 else -78, wl=pump if s < 0 else -72, lr=1.4 if s > 0 else 0.9, ll=1.25 if s < 0 else 0.9, l=foot(0.0), r=foot(0.5),
                       eyes="squeeze" if d > 0.5 else "happy", mouth="yell" if d < 0.5 else "open"))
    follow(fr, True)
    for k in range(4):
        x = 43 if k < 2 else 2
        for j, g in enumerate(("spark", "spark5", "crumb")):
            fr[k*BEAT + 2 + j]["fx"].append((g, x - (g == "spark5"), 5 - j, "pop" if k % 2 else "cush"))
    return fr


def mic(img, f, x, y):
    pixmap(img, [".kkk.", "kwcck", "kccck", ".kkk.", ".ktk.", ".ktk.", ".ktk."], x, y, {"k": "ink", "w": "white", "c": "cush", "t": "tip"})


def st_sing():
    """Mic in the wing: two short phrases, a breath, and a long note with her whole body behind it."""
    a = dict(sy=1.0, sx=1.0, rot=4, bend=6, tx=4, wr=-42, eyes="open", mouth="open")
    long_ = dict(sy=1.13, sx=0.94, rot=-9, bend=-16, tx=-2, ty=-10, wr=26, lr=1.1, eyes="closed", mouth="yell", e="out")
    keys = [(0, {**a, "sy": 0.93}), (2, {**a, "mouth": "wide", "wr": -24}), (4, {**a, "mouth": "closed"}), (6, {**a, "sy": 0.94, "mouth": "open", "rot": -3, "bend": -5}),
            (8, {**a, "mouth": "wide", "rot": -3, "wr": -20, "eyes": "happy"}), (10, dict(sy=0.88, sx=1.05, rot=4, bend=8, ty=6, wr=-50, eyes="closed", mouth="flat")),
            (13, long_), (16, {**long_, "rot": -11}), (19, {**long_, "rot": -8, "wr": 34}), (21, dict(sy=0.95, wr=-20, eyes="happy", mouth="closed"))]
    fr = follow(act(BAR, keys, True), True, phones=0.6)
    for i, f in enumerate(fr):
        mx, my = to_px(*body_xf(f)([(144 + f["tx"]*1.4, 156 + f["ty"]*1.4)])[0])
        shake = (i % 2) if 14 <= i <= 19 else 0
        f["wl"], f["ll"], f["front"], f["wx"] = -196 + shake*4, 0.72, "l", 0
        f["prop"] = (mic_and_wing, int(round(mx)) - OX - 6, int(round(my)) - OY + 2 + shake)
    rise(fr, 2, 9, ["blip", "note"], 39, 24, 5, -9, 1)
    rise(fr, 13, 13, ["note", "note2", "note2"], 38, 17, 4, -14, 2)
    return fr


def mic_and_wing(img, f, x, y):
    mic(img, f, x, y)
    for xx, yy in ((0, 5), (1, 5), (0, 6), (1, 6)):
        dot(img, x + 1 + xx, y + yy, "wing")


def st_mix():
    """Two songs at once: the wings answer one (left, blue), the feet the other (three taps for two beats)."""
    fr = []
    for i, b in enumerate(beats()):
        t = i/BAR
        d = hit(b/2, 1.0)
        s = -math.cos(TAU*t)
        q = b*1.5
        near = max(0, min(1, 0.5 - 1.6*s)); near = near*near*(3 - 2*near)      # which side has the wing on the headphone
        fr.append(pose(sy=0.98 - 0.05*hit(q), sx=1.0 + 0.03*hit(q), rot=9*s, bend=15*s, tx=11*s, ty=-2, wl=-44 + 74*near, wr=30 - 74*near,
                       ll=1 - 0.18*near, lr=0.82 + 0.18*near, front="l" if s < 0 else "r", glow=s < 0,
                       l=(-3, -11*max(0, math.sin(math.pi*q)), 0), r=(3, -11*max(0, -math.sin(math.pi*q)), 0),
                       eyes=("open", "happy") if s < -0.3 else ("happy", "open") if s > 0.3 else "happy", mouth="open" if d > 0.5 else "closed"))
    rise(fr, 21, 12, ["blip", "note", "note"], 3, 16, -1, -11, 1.5, "cush")
    rise(fr, 9, 12, ["blip", "note2", "note2"], 41, 16, 1, -12, 1.5, "pop")
    return follow(fr, True)


def console(img, f, spin, left, right, level, drop=0):
    """Two decks and a mixer, in her palette; she stands behind it."""
    top, base = 36 + drop, 46 + drop      # `drop`: still coming up from behind the bar
    for y in range(top, base):
        inset = 2 if y == top else 1 if y < top + 3 else 0
        for x in range(1 + inset, 47 - inset):
            edge = x in (1 + inset, 46 - inset) or y in (top, base - 1)
            dot(img, x, y, "ink" if edge else "wing" if y < top + 6 else "tip")
    for x in range(4, 44):
        dot(img, x, top + 1, "leg")
    for cx in (10, 37):                     # decks: flat discs with a mark that goes round
        for yy, w in ((-2, 4), (-1, 6), (0, 7), (1, 6), (2, 4)):
            for x in range(cx - w, cx + w + 1):
                dot(img, x, top + 4 + yy, "ink")
        for x in range(cx - 1, cx + 2):
            dot(img, x, top + 4, "cush")
        a = TAU*spin
        for r in (4.6, 3.6):
            dot(img, round(cx + r*math.cos(a)), round(top + 4 + 1.4*math.sin(a)), "glow")
    for k, h in enumerate(level):           # meter between them
        for j in range(3):
            dot(img, 21 + 2*k, top + 6 - j, ("cush", "cush", "pop")[j] if j < h else "ink")
    for x in range(6, 42, 4):
        dot(img, x, base - 3, "leg")
    for cx, on in ((10, left), (37, right)):    # wing tips on the records
        if on:
            for xx, yy in ((-1, 0), (0, 0), (1, 0), (-1, -1), (0, -1), (1, -1), (0, 1)):
                dot(img, cx + on - 1 + xx, top + 3 + yy, "wing")
            for xx, yy in ((-2, 0), (2, 0), (-2, -1), (2, -1), (-1, 1), (1, 1), (0, 2)):
                dot(img, cx + on - 1 + xx, top + 3 + yy, "ink")


def st_dj():
    """At the decks: rides the beat, scratches in beat 3, hand up in beat 4."""
    fr = []
    base = dict(dy=-34, air=True, wl=-86, ll=0.92)
    ks = []
    for k in range(4):
        s = 1 if k % 2 == 0 else -1
        up = k == 3
        ks += [(k*BEAT, {**base, "sy": 0.9, "sx": 1.05, "rot": 4*s, "bend": 8*s, "tx": 6*s, "ty": 7, "wr": 30 if up else -78, "eyes": "closed" if k < 2 else "happy", "mouth": "open" if up else "closed", "e": "in"}),
               (k*BEAT + 3, {**base, "sy": 1.0, "sx": 0.99, "rot": 1*s, "bend": 2*s, "ty": -2, "wr": 20 if up else -70, "eyes": "closed" if k < 2 else "happy", "mouth": "open" if up else "closed", "e": "out"})]
    fr = follow(act(BAR, ks, True), True, crest=0.8, phones=0.6, wings=0)
    for i, f in enumerate(fr):
        b = i/BEAT
        scratch = 1 + round(1.4 + 1.4*math.sin(TAU*b*2)) if 2 <= b < 3 else 2
        d = hit(b)
        f["prop"] = (console, i/12, scratch, 0 if b >= 3 else 2, (1 + round(2*d), 1 + round(1.4*hit(b + 0.2)), round(2.4*d)))
    rise(fr, 18, 10, ["blip", "note", "note"], 43, 13, 0, -9, 1)
    return fr


def gloomy(first):
    """Strips she must not enter or leave with a smile."""
    return first["mouth"] in ("frown", "soft") or first["mouth"].startswith("hurt")


def fade(first, k):
    """In-between of the standing pose and a loop's first pose, dipping a little on the way."""
    f = mix(pose(), first, k)
    f["sy"] *= 1 - 0.07*math.sin(math.pi*k)
    f["sx"] *= 1 + 0.04*math.sin(math.pi*k)
    if gloomy(first):
        f["eyes"], f["mouth"] = first["eyes"], first["mouth"]
    if first["prop"] and first["prop"][0] is console:
        f["prop"] = (*first["prop"], round(11*(1 - k)))
    return f


# --- table: name -> (function, fps, loop, family, key frame held at rest) -------------------------
# `beats` marks the strips that play on the song's pulse; `fades` the ones that get an entry and an exit
# drawn from and back to the standing pose.
def row(fn, fps, loop, still, beats=0, fades=False, pivot=(24, 46), family=None):
    return dict(fn=fn, fps=fps, loop=loop, still=still, beats=beats, fades=fades, pivot=list(pivot), family=family)


STATES = {
    "idle": row(st_idle, 9, True, 0), "look": row(st_look, 11, False, 7), "preen": row(st_preen, 12, False, 6), "peck": row(st_peck, 13, False, 5),
    "fluff": row(st_fluff, 14, False, 7), "stretch": row(st_stretch, 12, False, 11), "yawn": row(st_yawn, 9, False, 10), "gaze": row(st_gaze, 8, False, 1),
    "walk": row(st_walk, 10, True, 2), "fly": row(st_fly, 16, True, 1), "sit": row(st_sit, 8, True, 2, pivot=(24, 40)),
    "grabbed": row(st_grabbed, 14, True, 1, pivot=(24, 12)), "fall": row(st_fall, 18, True, 0), "land": row(st_land, 14, False, 0), "splat": row(st_splat, 13, False, 1),
    "sleep": row(st_sleep, 6, True, 13, fades=True), "wave": row(st_wave, 13, False, 5), "celebrate": row(st_celebrate, 14, False, 9),
    "surprise": row(st_surprise, 14, False, 3), "sad": row(st_sad, 7, True, 8, fades=True), "think": row(st_think, 8, True, 12, fades=True),
    "talk": row(st_talk, 10, True, 4, fades=True),
    "chirp": row(st_chirp, 13, False, 5), "pet": row(st_pet, 10, True, 8, fades=True),
    "ears": row(st_ears, 13, False, 9), "lean": row(st_lean, 11, False, 10),
    "listen": row(st_listen, 9, True, 0, 4, True), "sway": row(st_sway, 7, True, 0, 4, True), "groove": row(st_groove, 9, True, 6, 4, True),
    "dance": row(st_dance, 12, True, 6, 4, True, family="dance"), "dance_spin": row(st_dance_spin, 12, True, 19, 4, True, family="dance"),
    "dance_point": row(st_dance_point, 12, True, 7, 4, True, family="dance"),
    "headbang": row(st_headbang, 13, True, 0, 4, True), "solo": row(st_solo, 13, True, 15, 4, True),
    "hype": row(st_hype, 13, True, 4, 4, True), "hype_pump": row(st_hype_pump, 13, True, 3, 4, True),
    "sing": row(st_sing, 10, True, 15, 4, True), "mix": row(st_mix, 12, True, 0, 4, True), "dj": row(st_dj, 12, True, 18, 4, True),
}
