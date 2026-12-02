"""Renderiza los iconos de prueba (16, 24, 32, 48, 256 px), valida cada SVG y arma lamina.png.

Uso:
    python assets/marca/propuestas/render.py
"""
from __future__ import annotations

import math
import os
import re
import sys
import xml.etree.ElementTree as ET

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
DIRECTIONS = [
    ("01-tajo-vivo", "01 · Tajo Vivo", "Evolución cinética (Letterform)", False),
    ("02-pliegue-glass", "02 · Pliegue Glass", "Velo translúcido (Recomendada)", True),
    ("03-pulso-coral", "03 · Pulso Coral", "Lazo acústico + pulso", False),
]
ICON_SIZES = (16, 24, 32, 48, 256)
MASCOT_POSES = [
    ("neutra", "Neutra · Estado vacío"),
    ("escuchando", "Escuchando · Carga"),
    ("celebrando", "Celebrando · Home"),
]

BG_LIGHT = (0xF5, 0xF7, 0xF6)
BG_DARK = (0x0E, 0x0F, 0x0F)
CARD_LIGHT = (0xFF, 0xFF, 0xFF)
CARD_DARK = (0x16, 0x19, 0x18)


# ------------------------------------------------------------------ SVG parser & rasterizer
def parse_hex_color(c: str | None) -> tuple[int, int, int, int] | None:
    if not c:
        return None
    c = c.strip()
    if c.lower() in ("none", "transparent"):
        return None
    if c.startswith("#"):
        h = c[1:]
        if len(h) == 3:
            h = "".join(ch * 2 for ch in h)
        if len(h) == 6:
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)
    return (0, 0, 0, 255)


def arc_to_points(
    x1: float, y1: float, rx: float, ry: float, phi_deg: float, fa: int, fs: int, x2: float, y2: float, steps: int = 36
) -> list[tuple[float, float]]:
    if abs(x1 - x2) < 1e-7 and abs(y1 - y2) < 1e-7:
        return []
    rx, ry = abs(rx), abs(ry)
    if rx < 1e-7 or ry < 1e-7:
        return [(x2, y2)]

    phi = math.radians(phi_deg % 360.0)
    cp, sp = math.cos(phi), math.sin(phi)
    dx2, dy2 = (x1 - x2) / 2.0, (y1 - y2) / 2.0
    x1p = cp * dx2 + sp * dy2
    y1p = -sp * dx2 + cp * dy2

    lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
    if lam > 1.0:
        s = math.sqrt(lam)
        rx *= s
        ry *= s

    num = max(0.0, rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p)
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    coef = math.sqrt(num / den) if den > 1e-12 else 0.0
    if fa == fs:
        coef = -coef

    cxp = coef * (rx * y1p / ry)
    cyp = coef * (-ry * x1p / rx)
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2.0
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2.0

    def vec_angle(ux: float, uy: float, vx: float, vy: float) -> float:
        dot = ux * vx + uy * vy
        n = math.hypot(ux, uy) * math.hypot(vx, vy)
        ang = math.acos(max(-1.0, min(1.0, dot / max(n, 1e-12))))
        return -ang if (ux * vy - uy * vx) < 0 else ang

    vx1, vy1 = (x1p - cxp) / rx, (y1p - cyp) / ry
    vx2, vy2 = (-x1p - cxp) / rx, (-y1p - cyp) / ry
    theta1 = vec_angle(1.0, 0.0, vx1, vy1)
    dtheta = vec_angle(vx1, vy1, vx2, vy2)

    if fs == 0 and dtheta > 0:
        dtheta -= 2.0 * math.pi
    elif fs == 1 and dtheta < 0:
        dtheta += 2.0 * math.pi

    n_seg = max(6, int(math.ceil(abs(dtheta) / (math.pi / 24.0))))
    pts = []
    for k in range(1, n_seg + 1):
        t = theta1 + dtheta * (k / n_seg)
        ct, st = math.cos(t), math.sin(t)
        px = cp * (rx * ct) - sp * (ry * st) + cx
        py = sp * (rx * ct) + cp * (ry * st) + cy
        pts.append((px, py))
    return pts


def parse_path_subpaths(d: str) -> list[list[tuple[float, float]]]:
    tokens = re.findall(r"[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?", d)
    subpaths: list[list[tuple[float, float]]] = []
    cur_poly: list[tuple[float, float]] = []
    cx, cy = 0.0, 0.0
    sx, sy = 0.0, 0.0
    prev_ctrl: tuple[float, float] | None = None
    cmd = ""
    i = 0

    def flush() -> None:
        nonlocal cur_poly
        if len(cur_poly) >= 3:
            subpaths.append(cur_poly)
        cur_poly = []

    while i < len(tokens):
        tok = tokens[i]
        if re.match(r"^[A-Za-z]$", tok):
            cmd = tok
            i += 1
            if cmd in ("Z", "z"):
                cx, cy = sx, sy
                flush()
                prev_ctrl = None
                cmd = ""
            continue

        rel = cmd.islower()
        u = cmd.upper()

        if u == "M":
            x, y = float(tokens[i]), float(tokens[i + 1])
            i += 2
            if rel:
                x += cx
                y += cy
            flush()
            cx, cy = x, y
            sx, sy = x, y
            cur_poly = [(cx, cy)]
            prev_ctrl = None
            cmd = "l" if rel else "L"
        elif u == "L":
            x, y = float(tokens[i]), float(tokens[i + 1])
            i += 2
            if rel:
                x += cx
                y += cy
            cx, cy = x, y
            cur_poly.append((cx, cy))
            prev_ctrl = None
        elif u == "H":
            x = float(tokens[i])
            i += 1
            cx = cx + x if rel else x
            cur_poly.append((cx, cy))
            prev_ctrl = None
        elif u == "V":
            y = float(tokens[i])
            i += 1
            cy = cy + y if rel else y
            cur_poly.append((cx, cy))
            prev_ctrl = None
        elif u == "C":
            x1, y1 = float(tokens[i]), float(tokens[i + 1])
            x2, y2 = float(tokens[i + 2]), float(tokens[i + 3])
            x, y = float(tokens[i + 4]), float(tokens[i + 5])
            i += 6
            if rel:
                x1, y1 = x1 + cx, y1 + cy
                x2, y2 = x2 + cx, y2 + cy
                x, y = x + cx, y + cy
            p0 = (cx, cy)
            for k in range(1, 29):
                t = k / 28.0
                mt = 1.0 - t
                px = mt**3 * p0[0] + 3 * mt**2 * t * x1 + 3 * mt * t**2 * x2 + t**3 * x
                py = mt**3 * p0[1] + 3 * mt**2 * t * y1 + 3 * mt * t**2 * y2 + t**3 * y
                cur_poly.append((px, py))
            prev_ctrl = (x2, y2)
            cx, cy = x, y
        elif u == "Q":
            x1, y1 = float(tokens[i]), float(tokens[i + 1])
            x, y = float(tokens[i + 2]), float(tokens[i + 3])
            i += 4
            if rel:
                x1, y1 = x1 + cx, y1 + cy
                x, y = x + cx, y + cy
            p0 = (cx, cy)
            for k in range(1, 25):
                t = k / 24.0
                mt = 1.0 - t
                px = mt * mt * p0[0] + 2 * mt * t * x1 + t * t * x
                py = mt * mt * p0[1] + 2 * mt * t * y1 + t * t * y
                cur_poly.append((px, py))
            prev_ctrl = (x1, y1)
            cx, cy = x, y
        elif u == "A":
            rx, ry = float(tokens[i]), float(tokens[i + 1])
            phi = float(tokens[i + 2])
            fa = int(float(tokens[i + 3]))
            fs = int(float(tokens[i + 4]))
            x, y = float(tokens[i + 5]), float(tokens[i + 6])
            i += 7
            if rel:
                x += cx
                y += cy
            cur_poly.extend(arc_to_points(cx, cy, rx, ry, phi, fa, fs, x, y))
            cx, cy = x, y
            prev_ctrl = None
        else:
            raise ValueError(f"Comando SVG no soportado: {cmd}")

    flush()
    return subpaths


def signed_area(poly: list[tuple[float, float]]) -> float:
    acc = 0.0
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        acc += x1 * y2 - x2 * y1
    return 0.5 * acc


def render_svg(svg_path: str, width: int, height: int | None = None, color_override: tuple[int, int, int] | None = None) -> Image.Image:
    tree = ET.parse(svg_path)
    root = tree.getroot()
    vb_str = root.get("viewBox")
    if not vb_str:
        raise ValueError(f"{svg_path}: falta viewBox")
    vx, vy, vw, vh = [float(x) for x in vb_str.replace(",", " ").split()]
    if height is None:
        height = max(1, round(width * (vh / vw)))

    # Factor de supermuestreo adaptativo: muy alto en iconos pequeños (16x en 16..48 px) para nitidez exacta
    if max(width, height) <= 64:
        ss = 16
    elif max(width, height) <= 256:
        ss = 6
    else:
        ss = 4

    W, H = width * ss, height * ss
    sx, sy = W / vw, H / vh

    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))

    def walk(el: ET.Element, inh_fill: str | None, inh_rule: str) -> None:
        fill_attr = el.get("fill", inh_fill)
        rule_attr = el.get("fill-rule", inh_rule)
        tag = el.tag.split("}")[-1]

        if tag == "path":
            rgba = (color_override + (255,)) if (color_override and parse_hex_color(fill_attr)) else parse_hex_color(fill_attr)
            d = el.get("d", "")
            if rgba and d.strip():
                subs = parse_path_subpaths(d)
                scaled = [[((x - vx) * sx, (y - vy) * sy) for x, y in p] for p in subs if len(p) >= 3]
                if scaled:
                    if len(scaled) == 1:
                        mask = Image.new("L", (W, H), 0)
                        ImageDraw.Draw(mask).polygon(scaled[0], fill=255)
                    elif rule_attr == "evenodd":
                        mask = Image.new("L", (W, H), 0)
                        for poly in scaled:
                            sub = Image.new("L", (W, H), 0)
                            ImageDraw.Draw(sub).polygon(poly, fill=255)
                            mask = ImageChops.difference(mask, sub)
                    else:
                        winding = Image.new("L", (W, H), 128)
                        for poly in scaled:
                            sub = Image.new("L", (W, H), 0)
                            ImageDraw.Draw(sub).polygon(poly, fill=1)
                            if signed_area(poly) >= 0:
                                winding = ImageChops.add(winding, sub)
                            else:
                                winding = ImageChops.subtract(winding, sub)
                        mask = winding.point(lambda v: 0 if v == 128 else 255)

                    mask_small = mask.resize((width, height), Image.Resampling.BOX)
                    layer = Image.new("RGBA", (width, height), rgba)
                    canvas.alpha_composite(Image.composite(layer, Image.new("RGBA", (width, height), (0, 0, 0, 0)), mask_small))

        for child in el:
            walk(child, fill_attr, rule_attr)

    walk(root, "#000000", "nonzero")
    return canvas


# ------------------------------------------------------------------ Validación estricta XML / SVG
def validate_all_svgs() -> tuple[int, list[str]]:
    svg_files: list[str] = []
    for dirpath, _, filenames in os.walk(HERE):
        for fn in sorted(filenames):
            if fn.endswith(".svg"):
                svg_files.append(os.path.join(dirpath, fn))

    svg_files.sort()
    errors: list[str] = []
    for path in svg_files:
        rel = os.path.relpath(path, HERE)
        try:
            tree = ET.parse(path)
            root = tree.getroot()
        except Exception as exc:
            errors.append(f"{rel}: XML inválido ({exc})")
            continue

        if not root.get("viewBox"):
            errors.append(f"{rel}: sin atributo viewBox")

        tags = [el.tag.split("}")[-1] for el in root.iter()]
        for bad in ("text", "tspan", "image", "filter", "foreignObject"):
            if bad in tags:
                errors.append(f"{rel}: contiene elemento prohibido <{bad}>")

        if os.path.basename(os.path.dirname(path)) == "mascota":
            ids = {el.get("id") for el in root.iter() if el.tag.split("}")[-1] == "g"}
            for req_id in ("cuerpo", "auriculares", "ojos", "boca"):
                if req_id not in ids:
                    errors.append(f"{rel}: falta grupo <g id=\"{req_id}\">")

    return len(svg_files), errors


# ------------------------------------------------------------------ Lámina comparativa
def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        ["segoeuib.ttf", "arialbd.ttf", "calibrib.ttf"]
        if bold
        else ["segoeui.ttf", "arial.ttf", "calibri.ttf"]
    )
    win_fonts = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts")
    for name in candidates:
        fp = os.path.join(win_fonts, name)
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except OSError:
                pass
    return ImageFont.load_default()


def paste_centered(dst: Image.Image, src: Image.Image, cx: int, cy: int) -> None:
    dst.alpha_composite(src, (round(cx - src.width / 2), round(cy - src.height / 2)))


def draw_rounded_box(
    img: Image.Image, box: tuple[int, int, int, int], radius: int, fill: tuple[int, int, int], outline: tuple[int, int, int] | None = None
) -> None:
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(box, radius=radius, fill=fill + (255,), outline=(outline + (255,)) if outline else None, width=1)


def build_lamina(rendered_icons: dict[str, dict[int, Image.Image]]) -> str:
    W, H = 1860, 1340
    board = Image.new("RGBA", (W, H), (0xECEFEE >> 16, 0xEF, 0xEE, 255))
    board.paste((0xEA, 0xEE, 0xEC, 255), (0, 0, W, H))
    draw = ImageDraw.Draw(board)

    f_h1 = load_font(28, bold=True)
    f_sub = load_font(16, bold=False)
    f_card_title = load_font(21, bold=True)
    f_badge = load_font(13, bold=True)
    f_label = load_font(13, bold=False)
    f_tiny = load_font(12, bold=False)

    # Cabecera limpia
    draw.text((48, 28), "Velo — Propuestas de rediseño de marca y pruebas de legibilidad", fill=(0x11, 0x14, 0x13, 255), font=f_h1)
    draw.text(
        (48, 66),
        "Comparativa sobre Theme.bg claro (#F5F7F6) y oscuro (#0E0F0F) · Escala real 256 / 48 / 32 / 24 / 16 px + lupa píxel 16 px (×5)",
        fill=(0x4B, 0x54, 0x50, 255),
        font=f_sub,
    )

    col_w = 572
    gap_x = 24
    start_x = 48
    top_y = 108

    for idx, (slug, title, subtitle, recommended) in enumerate(DIRECTIONS):
        x0 = start_x + idx * (col_w + gap_x)
        d_dir = os.path.join(HERE, slug)

        # Contenedor columna
        border_col = (0x0E, 0x92, 0xAB) if recommended else (0xC9, 0xD1, 0xCD)
        draw_rounded_box(board, (x0, top_y, x0 + col_w, top_y + 884), 20, (0xFF, 0xFF, 0xFF), border_col)
        if recommended:
            draw.rounded_rectangle((x0, top_y, x0 + col_w, top_y + 884), radius=20, outline=(0x0E, 0x92, 0xAB, 255), width=2)

        # Encabezado de columna
        draw.text((x0 + 24, top_y + 18), title, fill=(0x11, 0x14, 0x13, 255), font=f_card_title)
        draw.text((x0 + 24, top_y + 46), subtitle, fill=(0x4B, 0x54, 0x50, 255), font=f_label)
        if recommended:
            bx0, by0 = x0 + col_w - 148, top_y + 20
            draw.rounded_rectangle((bx0, by0, x0 + col_w - 22, by0 + 28), radius=14, fill=(0xE0, 0xF5, 0xF9, 255))
            draw.text((bx0 + 14, by0 + 6), "RECOMENDADA", fill=(0x0A, 0x6A, 0x82, 255), font=f_badge)

        # --- PANEL CLARO (#F5F7F6) ---
        ly0 = top_y + 82
        ly1 = ly0 + 382
        draw_rounded_box(board, (x0 + 18, ly0, x0 + col_w - 18, ly1), 14, BG_LIGHT, (0xDC, 0xE2, 0xDF))
        draw.text((x0 + 34, ly0 + 12), "FONDO CLARO · #F5F7F6", fill=(0x5C, 0x65, 0x61, 255), font=f_tiny)

        wm_light = render_svg(os.path.join(d_dir, "wordmark.svg"), 320)
        paste_centered(board, wm_light, x0 + 206, ly0 + 96)

        mono_black = render_svg(os.path.join(d_dir, "logo_mono.svg"), 68, color_override=(0x11, 0x14, 0x13))
        paste_centered(board, mono_black, x0 + col_w - 86, ly0 + 96)
        draw.text((x0 + col_w - 114, ly0 + 140), "Mono 1 tinta", fill=(0x5C, 0x65, 0x61, 255), font=f_tiny)

        # Escala de app_icon sobre claro: 128 (de 256), 48, 32, 24, 16 + lupa 16x5
        ic256 = rendered_icons[slug][256].resize((112, 112), Image.Resampling.LANCZOS)
        paste_centered(board, ic256, x0 + 96, ly0 + 266)
        draw.text((x0 + 68, ly0 + 332), "App icon", fill=(0x5C, 0x65, 0x61, 255), font=f_tiny)

        ladder_x = [196, 264, 320, 368]
        for s_px, lx in zip((48, 32, 24, 16), ladder_x):
            ic_s = rendered_icons[slug][s_px]
            paste_centered(board, ic_s, x0 + lx, ly0 + 272)
            draw.text((x0 + lx - 14, ly0 + 332), f"{s_px}px", fill=(0x5C, 0x65, 0x61, 255), font=f_tiny)

        # Lupa nearest-neighbor 16 px × 5 (= 80x80) para auditar ajuste de píxeles
        loupe = rendered_icons[slug][16].resize((80, 80), Image.Resampling.NEAREST)
        paste_centered(board, loupe, x0 + 468, ly0 + 268)
        draw.rounded_rectangle((x0 + 428, ly0 + 228, x0 + 508, ly0 + 308), radius=6, outline=(0xC4, 0xCC, 0xC8, 255), width=1)
        draw.text((x0 + 436, ly0 + 332), "16px ×5", fill=(0x5C, 0x65, 0x61, 255), font=f_tiny)

        # --- PANEL OSCURO (#0E0F0F) ---
        dy0 = ly1 + 14
        dy1 = dy0 + 388
        draw_rounded_box(board, (x0 + 18, dy0, x0 + col_w - 18, dy1), 14, BG_DARK, (0x2A, 0x2F, 0x2D))
        draw.text((x0 + 34, dy0 + 12), "FONDO OSCURO · #0E0F0F", fill=(0x8C, 0x95, 0x91, 255), font=f_tiny)

        wm_dark = render_svg(os.path.join(d_dir, "wordmark.svg"), 320)
        paste_centered(board, wm_dark, x0 + 206, dy0 + 96)

        mono_white = render_svg(os.path.join(d_dir, "logo_mono.svg"), 68, color_override=(0xF1, 0xF4, 0xF2))
        paste_centered(board, mono_white, x0 + col_w - 86, dy0 + 96)
        draw.text((x0 + col_w - 110, dy0 + 140), "Invertido", fill=(0x8C, 0x95, 0x91, 255), font=f_tiny)

        paste_centered(board, ic256, x0 + 96, dy0 + 268)
        draw.text((x0 + 68, dy0 + 336), "App icon", fill=(0x8C, 0x95, 0x91, 255), font=f_tiny)

        # Simulación de barra de tareas Windows 11 oscura alrededor de los iconos pequeños
        draw.rounded_rectangle((x0 + 164, dy0 + 236, x0 + 398, dy0 + 312), radius=10, fill=(0x1C, 0x1F, 0x1E, 255))
        for s_px, lx in zip((48, 32, 24, 16), ladder_x):
            ic_s = rendered_icons[slug][s_px]
            paste_centered(board, ic_s, x0 + lx, dy0 + 274)
            draw.text((x0 + lx - 14, dy0 + 336), f"{s_px}px", fill=(0x8C, 0x95, 0x91, 255), font=f_tiny)

        loupe_d = rendered_icons[slug][16].resize((80, 80), Image.Resampling.NEAREST)
        paste_centered(board, loupe_d, x0 + 468, dy0 + 270)
        draw.rounded_rectangle((x0 + 428, dy0 + 230, x0 + 508, dy0 + 310), radius=6, outline=(0x3A, 0x40, 0x3D, 255), width=1)
        draw.text((x0 + 436, dy0 + 336), "16px ×5", fill=(0x8C, 0x95, 0x91, 255), font=f_tiny)

    # --- BANDA INFERIOR: MASCOTA OPCIONAL ("Veli") ---
    my0 = top_y + 908
    my1 = H - 32
    draw_rounded_box(board, (start_x, my0, W - start_x, my1), 20, (0xFF, 0xFF, 0xFF), (0xC9, 0xD1, 0xCD))
    draw.text(
        (start_x + 28, my0 + 18),
        "Mascota opcional «Veli» · Compañera de 02 · Pliegue Glass (animable por grupos <g id>: cuerpo, auriculares, ojos, boca)",
        fill=(0x11, 0x14, 0x13, 255),
        font=f_card_title,
    )

    m_dir = os.path.join(HERE, "mascota")
    card_w = 548
    for idx, (pose, label) in enumerate(MASCOT_POSES):
        mx0 = start_x + 24 + idx * (card_w + 22)
        cy0 = my0 + 62
        cy1 = my1 - 20
        half = (card_w - 10) // 2
        # Mitad clara y mitad oscura para comprobar contraste de la mascota en ambos modos
        draw_rounded_box(board, (mx0, cy0, mx0 + half, cy1), 14, BG_LIGHT, (0xDC, 0xE2, 0xDF))
        draw_rounded_box(board, (mx0 + half + 10, cy0, mx0 + card_w, cy1), 14, BG_DARK, (0x2A, 0x2F, 0x2D))

        m_img = render_svg(os.path.join(m_dir, f"{pose}.svg"), 142, 142)
        paste_centered(board, m_img, mx0 + half // 2, cy0 + 96)
        paste_centered(board, m_img, mx0 + half + 10 + half // 2, cy0 + 96)

        draw.text((mx0 + 16, cy1 - 28), label, fill=(0x4B, 0x54, 0x50, 255), font=f_badge)
        draw.text((mx0 + half + 26, cy1 - 28), f"{pose}.svg", fill=(0xA7, 0xAF, 0xAB, 255), font=f_tiny)

    lamina_path = os.path.join(HERE, "lamina.png")
    board.convert("RGB").save(lamina_path, "PNG", optimize=True)
    return lamina_path


def main() -> int:
    n_svgs, errors = validate_all_svgs()
    if errors:
        for err in errors:
            print("ERROR SVG:", err, file=sys.stderr)
        return 1

    rendered_icons: dict[str, dict[int, Image.Image]] = {}
    total_pngs = 0
    for slug, _, _, _ in DIRECTIONS:
        d_dir = os.path.join(HERE, slug)
        app_svg = os.path.join(d_dir, "app_icon.svg")
        rendered_icons[slug] = {}
        for sz in ICON_SIZES:
            im = render_svg(app_svg, sz, sz)
            out_png = os.path.join(d_dir, f"app_icon_{sz}.png")
            im.save(out_png, "PNG", optimize=True)
            rendered_icons[slug][sz] = im
            total_pngs += 1

    lamina_path = build_lamina(rendered_icons)
    print(f"OK XML/SVG: {n_svgs} archivos validados sin errores")
    print(f"OK PNG iconos: {total_pngs} renders ({', '.join(str(s) for s in ICON_SIZES)} px)")
    print(f"OK Lamina: {os.path.relpath(lamina_path, os.path.dirname(os.path.dirname( os.path.dirname(HERE))))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
