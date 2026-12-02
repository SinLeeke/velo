"""Instala los SVG de Pliegue Glass y regenera velo.ico desde app_icon.svg.

Uso: python scripts/make_icon.py
Requiere Pillow.
"""

from __future__ import annotations

import io
from pathlib import Path
import runpy
from shutil import copyfile
import struct

ROOT = Path(__file__).resolve().parents[1]
PROPOSALS = ROOT / "assets" / "marca" / "propuestas"
BRAND = PROPOSALS / "02-pliegue-glass"
ICO_SIZES = (16, 24, 32, 48, 64, 128, 256)


def write_ico(path, images):
    """ICO con DIB 32 bpp (BGRA + máscara AND) en los chicos y PNG en 256."""
    entries = []
    for im in images:
        w, h = im.size
        if w >= 256:
            buf = io.BytesIO()
            im.save(buf, "PNG", optimize=True)
            data = buf.getvalue()
        else:
            px = im.convert("RGBA").tobytes("raw", "BGRA")
            rows = [px[y * w * 4:(y + 1) * w * 4] for y in range(h)][::-1]
            xor = b"".join(rows)
            mask_row = ((w + 31) // 32) * 4
            alpha = im.getchannel("A").tobytes()
            andm = bytearray()
            for y in range(h - 1, -1, -1):
                row = bytearray(mask_row)
                for x in range(w):
                    if alpha[y * w + x] == 0:
                        row[x // 8] |= 0x80 >> (x % 8)
                andm += row
            hdr = struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, len(xor) + len(andm), 0, 0, 0, 0)
            data = hdr + xor + bytes(andm)
        entries.append((w, h, data))
    out = struct.pack("<HHH", 0, 1, len(entries))
    offset = 6 + 16 * len(entries)
    body = b""
    for w, h, data in entries:
        out += struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
        body += data
    with open(path, "wb") as f:
        f.write(out + body)


def main():
    render_svg = runpy.run_path(str(PROPOSALS / "render.py"))["render_svg"]
    icon = BRAND / "app_icon.svg"
    images = [render_svg(str(icon), size, size) for size in ICO_SIZES]
    write_ico(ROOT / "crates" / "app" / "assets" / "velo.ico", images)

    icons = ROOT / "qml" / "icons"
    copyfile(BRAND / "logo.svg", icons / "velo.svg")
    copyfile(BRAND / "logo_mono.svg", icons / "velo_mono.svg")
    copyfile(BRAND / "wordmark.svg", icons / "velo_wordmark.svg")


if __name__ == "__main__":
    main()
