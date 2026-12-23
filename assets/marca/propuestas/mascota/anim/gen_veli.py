"""Veli, pixel-art sprites for Velo's in-window mascot.

Reproducible: `python assets/marca/propuestas/mascota/anim/gen_veli.py` (Python 3 + Pillow + numpy).

  veli_rig.py     her shapes (from the vector proposals ../neutra.svg, ../celebrando.svg), poses, springs, renderer
  veli_acting.py  the acting: one function per strip and the table of states. Add a state there.
  veli_songs.py   how she listens to each mood and how she sings it, with the things she holds
  gen_veli.py     this file: draws everything and writes the outputs

Outputs
  qml/icons/mascot/<state>.png + .json  one horizontal strip per state (what the app loads)
  qml/icons/mascot/mouths.png           the mouth atlas: strips carry no mouth, VeliSprite.qml paints it
  qml/components/mascot/sheets.js       the table Mascot.qml reads, with where the mouth goes in each frame
  anim/gif/<state>.gif                  x4 previews (light and dark side by side)
  anim/preview.png                      every state at x4 on the light and the dark theme
  anim/frames.png                       every frame at x2 on the light theme (review sheet)

Frames before `from` are the way in from the standing pose. Those from `to` on are the way out; a
strip without them leaves by its way in, backwards.
"""
import json
import math
import struct
import sys
import zlib
from pathlib import Path

sys.dont_write_bytecode = True

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from veli_acting import STATES, fade
from veli_rig import C, H, INKS, MOUTH_H, MOUTH_W, MOUTHS, OX, OY, W, draw_frame, paint, rgb, speak
from veli_songs import SONGS

STATES = {**STATES, **SONGS}
SHAPES = list(MOUTHS)

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[4]
OUT_APP = REPO / "qml" / "icons" / "mascot"
OUT_JS = REPO / "qml" / "components" / "mascot" / "sheets.js"
LIGHT, DARK = "#F5F6F8", "#0E1512"
BUDGET = 250_000
FADE = (0.3, 0.68, 0.92)


# --- build -----------------------------------------------------------------------------------
def draw_state(s):
    """Frames, where the loop starts and ends, and (x, y, shape) of the mouth in each."""
    poses = s["fn"]()
    head = s["intro"](poses[0]) if s.get("intro") else [fade(poses[0], k) for k in FADE] if s["fades"] else []
    tail = s["outro"](poses[0]) if s.get("outro") else []
    fs = head + poses + tail
    frames = [draw_frame(f) for f in fs]
    at = [(-1, -1, -1) if not f["at"] else (*f["at"][:2], SHAPES.index(f["at"][2])) for f in fs]
    return frames, len(head), len(head) + len(poses), at, [paint(speak(im, f)) for im, f in zip(frames, fs)]


def save_mouths():
    """One row of cells per ten mouths; each hangs from the middle of its cell's top edge."""
    cols = 10
    img = Image.new("RGBA", (cols*MOUTH_W, math.ceil(len(SHAPES)/cols)*MOUTH_H), (0, 0, 0, 0))
    for i, name in enumerate(SHAPES):
        for yy, row in enumerate(MOUTHS[name]):
            for xx, ch in enumerate(row):
                if ch in INKS:
                    img.putpixel((i % cols*MOUTH_W + MOUTH_W//2 - len(row)//2 + xx, i//cols*MOUTH_H + yy), rgb(C[INKS[ch]]))
    img.save(OUT_APP / "mouths.png", optimize=True)
    return dict(cols=cols, rows=math.ceil(len(SHAPES)/cols), w=MOUTH_W, h=MOUTH_H, names=SHAPES)


def save_strip(frames, path):
    """Indexed 4-bit PNG holding just the colours in use (Pillow pads the palette, 1 KB a strip)."""
    a = np.concatenate([np.array(fr) for fr in frames], axis=1)
    a[a[:, :, 3] == 0] = 0
    flat = np.ascontiguousarray(a).view(np.uint32)[:, :, 0]
    cols = np.unique(flat)
    assert len(cols) <= 16, f"{path.name}: {len(cols)} colours"
    idx = np.searchsorted(cols, flat).astype(np.uint8)
    rows = (idx[:, ::2] << 4) | idx[:, 1::2]
    quad = cols.view(np.uint8).reshape(-1, 4)
    z = zlib.compressobj(9, zlib.DEFLATED, 15, 8)
    data = z.compress(b"".join(b"\0" + r.tobytes() for r in rows)) + z.flush()
    chunk = lambda kind, body: struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W*len(frames), H, 4, 3, 0, 0, 0))
                     + chunk(b"PLTE", quad[:, :3].tobytes()) + chunk(b"tRNS", quad[:, 3].tobytes())
                     + chunk(b"IDAT", data) + chunk(b"IEND", b""))


def build():
    OUT_APP.mkdir(parents=True, exist_ok=True)
    (HERE / "gif").mkdir(exist_ok=True)
    for folder, exts in ((OUT_APP, ("png", "json")), (HERE / "gif", ("gif",))):
        for f in folder.iterdir():      # nothing left behind by a renamed state
            if f.suffix[1:] in exts and f.stem not in STATES and f.stem != "mouths":
                f.unlink()
    table, sheets, total = {}, {}, 0
    for name, s in STATES.items():
        frames, a, b, at, shown = draw_state(s)
        save_strip(frames, OUT_APP / f"{name}.png")
        total += (OUT_APP / f"{name}.png").stat().st_size
        row = {"frames": len(frames), "from": a, "to": b, "fps": s["fps"], "loop": s["loop"], "still": a + s["still"], "beats": s["beats"],
               "family": s["family"] or name, "pivot": s["pivot"]}
        (OUT_APP / f"{name}.json").write_text(json.dumps({"image": f"{name}.png", "frameSize": [W, H], "bodyBox": [OX, OY, 48, 48], **row}, indent=2) + "\n",
                                              encoding="utf-8", newline="\n")
        table[name], sheets[name] = {**row, "at": [v for p in at for v in p]}, (shown, a + s["still"])
        gif(name, shown, a, s["fps"], s["loop"], b)
    mouths = save_mouths()
    total += (OUT_APP / "mouths.png").stat().st_size
    rows = ",\n".join(f"    {json.dumps(k)}: {json.dumps(v, separators=(',', ':'))}" for k, v in table.items())
    OUT_JS.write_text("// Generated by assets/marca/propuestas/mascota/anim/gen_veli.py. Do not edit.\n"
                      "// The bird lives in a 48x48 box (offX, offY) inside a bigger cell; frames `from`..`to` loop; those before are the way in, those after the way out\n"
                      "// (without them, the way in backwards). `at` holds x, y and mouth at rest of every frame.\n"
                      f".pragma library\n\nvar frameSize = 48\nvar cell = {W}\nvar offX = {OX}\nvar offY = {OY}\nvar mouths = {json.dumps(mouths)}\nvar states = {{\n{rows}\n}}\n",
                      encoding="utf-8", newline="\n")
    preview(sheets)
    frames_sheet(sheets)
    print(f"{len(STATES)} states, {sum(r['frames'] for r in table.values())} frames, {total/1000:.1f} KB")
    assert total <= BUDGET, f"strips weigh {total} bytes"


def gif(name, frames, first, fps, loop, last):
    seq = list(frames) + (list(frames[:first][::-1]) if last == len(frames) else []) + ([frames[-1]]*max(1, fps // 2) if not loop else [])
    out = []
    for fr in seq:
        big = fr.resize((W*4, H*4), Image.NEAREST)
        canvas = Image.new("RGBA", (W*8, H*4), rgb(LIGHT))
        canvas.paste(Image.new("RGBA", (W*4, H*4), rgb(DARK)), (W*4, 0))
        canvas.alpha_composite(big, (0, 0)); canvas.alpha_composite(big, (W*4, 0))
        out.append(canvas.convert("RGB").quantize(colors=32, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    path = HERE / "gif" / f"{name}.gif"
    out[0].save(path, save_all=True, append_images=out[1:], duration=int(1000 / fps), loop=0, disposal=1, optimize=True)
    assert path.stat().st_size <= 300_000, f"{name}.gif too big"


def preview(sheets):
    cell, cols, lab = W*4, 8, 24
    rows = math.ceil(len(sheets) / cols)
    font, panel = load_font(18), rows*(cell + lab)
    img = Image.new("RGB", (cols*cell, panel*2), LIGHT)
    d = ImageDraw.Draw(img)
    d.rectangle([0, panel, cols*cell, panel*2], fill=DARK)
    for p, ink in ((0, "#3A4A43"), (1, "#9FB3AA")):
        for i, (name, (frames, still)) in enumerate(sheets.items()):
            x, y = (i % cols)*cell, p*panel + (i // cols)*(cell + lab)
            fr = frames[still].resize((cell, cell), Image.NEAREST)
            img.paste(fr, (x, y), fr)
            d.text((x + 12, y + cell + 2), name, fill=ink, font=font)
    img.save(HERE / "preview.png", optimize=True)


def frames_sheet(sheets):
    z, lab = 2, 130
    n = max(len(f) for f, _ in sheets.values())
    img = Image.new("RGB", (lab + n*W*z, len(sheets)*H*z), LIGHT)
    d, font = ImageDraw.Draw(img), load_font(16)
    for r, (name, (frames, _)) in enumerate(sheets.items()):
        d.text((6, r*H*z + 90), name, fill="#3A4A43", font=font)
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
