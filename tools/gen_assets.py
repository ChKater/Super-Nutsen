#!/usr/bin/env python3
"""Generates the pixel-art assets of Super Nutsen (everything except the card art).

Everything is drawn on a small "art pixel" grid and exported with nearest-neighbour
upscaling. The game downsamples with mipmaps, so edges stay crisp at any window size.
The look follows the purchased Pixel Plebes cards: heavy ink frame with a double rail,
solid corner blocks, notched corners and flat fills.

Run from the project root:  python3 tools/gen_assets.py
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sprites"
FONT = ROOT / "assets" / "fonts" / "jersey15" / "Jersey15-Regular.ttf"


def hexc(value):
    return tuple(int(value[i : i + 2], 16) for i in (1, 3, 5)) + (255,)


def mix(c1, c2, t):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3)) + (255,)


# Palette taken from the Pixel Plebes card set so everything else matches the cards.
INK = hexc("#3b324a")
DEEP = hexc("#46275c")
PAPER = hexc("#ecece0")
PURPLE = hexc("#8e478c")
GREEN = hexc("#309c63")
BLUE = hexc("#3978a8")
RED = hexc("#c93038")
ORANGE = hexc("#ffad3b")
ORANGE_DK = hexc("#de6a38")
GREY = mix(INK, PAPER, 0.18)
CLEAR = (0, 0, 0, 0)


def save(img, path, factor):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((img.width * factor, img.height * factor), Image.NEAREST).save(path)


# ------------------------------------------------------------------ frames


def make_frame(w, h, fill, gap, ink=INK):
    """Card-style frame: ink rail, light slit, ink rail, solid corner blocks, notched corners.

    The ring is uniform along each edge, so the image works as a 9-slice texture.
    """
    img = Image.new("RGBA", (w, h), CLEAR)
    px = img.load()
    for y in range(h):
        for x in range(w):
            depth = min(x, y, w - 1 - x, h - 1 - y)
            corner = min(x, w - 1 - x) < 4 and min(y, h - 1 - y) < 4
            if corner or depth in (0, 1, 3):
                px[x, y] = ink
            elif depth == 2:
                px[x, y] = gap
            else:
                px[x, y] = fill
    # a dotted detail in the top slit, like the pixel counter on the cards
    for x in (5, w - 6):
        px[x, 2] = ink
    for x, y in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        px[x, y] = CLEAR
    return img


def make_ui():
    ui = OUT / "ui"
    panels = {
        "panel": (PAPER, PAPER),
        "panel_active": (PAPER, ORANGE),
        "panel_out": (mix(PAPER, INK, 0.3), mix(PAPER, INK, 0.3)),
        "field": (mix(PAPER, INK, 0.14), mix(PAPER, INK, 0.14)),
        "field_active": (mix(PAPER, (255, 255, 255, 255), 0.6), ORANGE),
        "button": (BLUE, mix(BLUE, PAPER, 0.65)),
        "button_hover": (ORANGE, PAPER),
        "button_disabled": (GREY, mix(GREY, PAPER, 0.3)),
    }
    for name, (fill, gap) in panels.items():
        save(make_frame(24, 24, fill, gap), ui / f"{name}.png", 6)
    make_hearts(ui)
    make_dealer_chip(ui)


def heart_mask(n):
    """Boolean n x n mask of a heart, rasterised without anti-aliasing."""
    ss = 16
    big = Image.new("L", (n * ss, n * ss), 0)
    d = ImageDraw.Draw(big)

    def circle(cx, cy, r):
        d.ellipse([(cx - r) * n * ss, (cy - r) * n * ss, (cx + r) * n * ss, (cy + r) * n * ss], fill=255)

    cy = 0.02 + 0.96 * 0.34
    circle(0.3, cy, 0.27)
    circle(0.7, cy, 0.27)
    d.polygon([(x * n * ss, y * n * ss) for x, y in [(0.04, cy + 0.08), (0.96, cy + 0.08), (0.5, 0.98)]], fill=255)
    d.polygon([(x * n * ss, y * n * ss) for x, y in [(0.3, cy), (0.7, cy), (0.7, cy + 0.2), (0.3, cy + 0.2)]], fill=255)
    small = big.resize((n, n), Image.BOX)
    return [[small.getpixel((x, y)) >= 128 for x in range(n)] for y in range(n)]


def make_hearts(ui):
    """Flat hearts without outline, like the pips on the cards."""
    n = 12
    mask = heart_mask(n)
    for name, color in (("heart", RED), ("heart_empty", mix(PAPER, INK, 0.2)), ("heart_flash", PAPER)):
        img = Image.new("RGBA", (n, n), CLEAR)
        for y in range(n):
            for x in range(n):
                if mask[y][x]:
                    img.putpixel((x, y), color)
        save(img, ui / f"{name}.png", 6)


def make_dealer_chip(ui):
    chip = make_frame(14, 14, ORANGE, mix(ORANGE, PAPER, 0.6))
    # the corner blocks are too big for a tiny badge: keep only the rail, then notch the corners
    chip = Image.new("RGBA", (14, 14), CLEAR)
    d = ImageDraw.Draw(chip)
    d.rectangle([0, 0, 13, 13], fill=INK)
    d.rectangle([1, 1, 12, 12], fill=mix(ORANGE, PAPER, 0.6))
    d.rectangle([2, 2, 11, 11], fill=ORANGE)
    for x, y in ((0, 0), (13, 0), (0, 13), (13, 13)):
        chip.putpixel((x, y), CLEAR)
    font = ImageFont.truetype(str(FONT), 15)
    d.fontmode = "1"
    left, top, right, bottom = d.textbbox((0, 0), "G", font=font)
    d.text(((14 - (right - left)) // 2 - left, (14 - (bottom - top)) // 2 - top), "G", font=font, fill=INK)
    save(chip, ui / "dealer.png", 6)


# ------------------------------------------------------------ table, background

BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def ramp_pick(colors, t, x, y):
    """Picks a colour from a ramp using ordered dithering between neighbours."""
    t = min(max(t, 0.0), 0.9999) * (len(colors) - 1)
    i = int(t)
    frac = t - i
    return colors[i + 1] if frac > (BAYER4[y % 4][x % 4] + 0.5) / 16 else colors[i]


def make_table(tw=400, th=240):
    img = Image.new("RGBA", (tw, th), CLEAR)
    px = img.load()
    felt = [mix(GREEN, INK, t) for t in (0.0, 0.2, 0.4, 0.55)]
    rim_ramp = [mix(DEEP, PURPLE, 0.35), mix(DEEP, PURPLE, 0.15), DEEP]
    gap = mix(DEEP, PAPER, 0.55)
    cx, cy = (tw - 1) / 2, (th - 1) / 2
    a, b = tw / 2, th / 2

    def ellipse_value(x, y, inset):
        return ((x - cx) / (a - inset)) ** 2 + ((y - cy) / (b - inset)) ** 2

    # distances from the outer edge, in art pixels: outer ink band, rim, inner double rail
    outer_ink, rim_end, rail_ink, rail_gap, rail_ink2 = 3, 11, 12, 13, 14
    for y in range(th):
        for x in range(tw):
            if ellipse_value(x, y, 0) > 1.0:
                continue
            if ellipse_value(x, y, outer_ink) > 1.0:
                px[x, y] = INK
            elif ellipse_value(x, y, rim_end) > 1.0:
                light = 0.5 - 0.5 * (((x - cx) / a) * 0.6 + ((y - cy) / b) * 0.8)
                px[x, y] = ramp_pick(rim_ramp, light, x, y)
            elif ellipse_value(x, y, rail_ink) > 1.0:
                px[x, y] = INK
            elif ellipse_value(x, y, rail_gap) > 1.0:
                px[x, y] = gap
            elif ellipse_value(x, y, rail_ink2) > 1.0:
                px[x, y] = INK
            else:
                r = ellipse_value(x, y, rail_ink2)
                px[x, y] = ramp_pick(felt, 1.0 - (1.0 - r) ** 0.7, x, y)
    return img


# ------------------------------------------------------------ background scene

SCENE_W, SCENE_H, HORIZON = 768, 360, 214
STONE = hexc("#d3b39a")
STONE_DK = mix(STONE, INK, 0.38)
TEAL = hexc("#047b96")
CYAN = hexc("#94d2d4")
SUN = hexc("#eea160")
LEAF = hexc("#839a33")
LEAF_DK = mix(GREEN, INK, 0.45)


def box(d, x0, y0, x1, y1, fill, width=2):
    d.rectangle([x0, y0, x1, y1], fill=fill, outline=INK, width=width)


def poly(d, points, fill, width=2):
    d.polygon(points, fill=fill)
    d.line(list(points) + [points[0]], fill=INK, width=width, joint="curve")


def checker(img, points, color, phase=0):
    """Fills a polygon with a one-pixel checkerboard, the dithering used on the cards."""
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    px, m = img.load(), mask.load()
    left, top, right, bottom = mask.getbbox() or (0, 0, 0, 0)
    for y in range(top, bottom):
        for x in range(left, right):
            if m[x, y] and (x + y + phase) % 2 == 0:
                px[x, y] = color


def tower(img, cx, top, w, base, roof, roof_h, rng, flag=True):
    d = ImageDraw.Draw(img)
    x0, x1 = cx - w // 2, cx + w // 2
    for i in range((w + 6) // 10 + 1):
        box(d, x0 - 3 + i * 10, top - 16, x0 + 2 + i * 10, top - 6, STONE, 2)
    box(d, x0, top, x1, base, STONE)
    checker(img, [(x1 - w // 3, top + 2), (x1 - 2, top + 2), (x1 - 2, base - 2), (x1 - w // 3, base - 2)], STONE_DK)
    box(d, x0 - 3, top - 8, x1 + 3, top, STONE)
    apex = top - 8 - roof_h
    poly(d, [(x0 - 6, top - 8), (cx, apex), (x1 + 6, top - 8)], roof)
    checker(img, [(cx, apex + 3), (x1 + 3, top - 10), (cx, top - 10)], mix(roof, INK, 0.45))
    if flag:
        d.line([(cx, apex), (cx, apex - 16)], fill=INK, width=2)
        poly(d, [(cx + 1, apex - 16), (cx + 13, apex - 11), (cx + 1, apex - 6)], RED, 1)
    y = top + 14
    while y < base - 22:
        d.rectangle([cx - 3, y, cx + 3, y + 10], fill=INK)
        d.rectangle([cx - 1, y + 2, cx + 1, y + 9], fill=ORANGE if rng.random() < 0.7 else INK)
        y += 28


def castle(img, ox, base, rng):
    d = ImageDraw.Draw(img)
    # curtain walls with battlements
    for x0, x1 in ((ox - 150, ox - 62), (ox + 62, ox + 150)):
        for i in range((x1 - x0) // 12):
            box(d, x0 + i * 12 + 2, base - 62, x0 + i * 12 + 8, base - 52, STONE, 2)
        box(d, x0, base - 54, x1, base, STONE)
        checker(img, [(x0 + 2, base - 20), (x1 - 2, base - 20), (x1 - 2, base - 2), (x0 + 2, base - 2)], STONE_DK)
    tower(img, ox, base - 158, 34, base, BLUE, 46, rng)
    # keep
    for i in range(9):
        box(d, ox - 50 + i * 12, base - 112, ox - 45 + i * 12, base - 100, STONE, 2)
    box(d, ox - 52, base - 104, ox + 52, base, STONE)
    checker(img, [(ox + 22, base - 100), (ox + 50, base - 100), (ox + 50, base - 2), (ox + 22, base - 2)], STONE_DK)
    for row in (base - 84, base - 56):
        for wx in (-34, -14, 14, 34):
            d.rectangle([ox + wx - 3, row, ox + wx + 3, row + 12], fill=INK)
            d.rectangle([ox + wx - 1, row + 2, ox + wx + 1, row + 11], fill=ORANGE if rng.random() < 0.65 else INK)
    d.rectangle([ox - 10, base - 30, ox + 10, base], fill=INK)
    d.ellipse([ox - 10, base - 40, ox + 10, base - 20], fill=INK)
    for gx in (-6, -2, 2, 6):
        d.line([(ox + gx, base - 26), (ox + gx, base)], fill=mix(INK, PAPER, 0.35), width=1)
    tower(img, ox - 78, base - 118, 30, base, RED, 38, rng)
    tower(img, ox + 78, base - 104, 30, base, TEAL, 36, rng)
    tower(img, ox - 130, base - 78, 22, base, TEAL, 26, rng, flag=False)
    tower(img, ox + 130, base - 74, 22, base, RED, 26, rng, flag=False)


def tree(img, x, base, h, crown=LEAF):
    d = ImageDraw.Draw(img)
    cx0 = x
    r = max(h // 3, 5)
    blobs = [(x - r // 2, base - h // 2, r), (x + r // 2, base - h // 2, r), (x, base - h + r, r)]
    d.rectangle([x - 2, base - h // 2, x + 2, base], fill=INK)
    for cx, cy, rr in blobs:
        d.ellipse([cx - rr - 2, cy - rr - 2, cx + rr + 2, cy + rr + 2], fill=INK)
    for cx, cy, rr in blobs:
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=crown)
    # checker shading on the lower right of the crown only
    px = img.load()
    dark = mix(crown, INK, 0.45)
    mid_y = base - h // 2
    for y in range(max(base - h - 2, 0), min(mid_y + r + 2, img.height)):
        for xx in range(max(x - 2 * r, 0), min(x + 2 * r + 1, img.width)):
            if (xx + y) % 2 == 0 and px[xx, y] == crown and (xx - cx0) + (y - mid_y) > r * 0.9:
                px[xx, y] = dark


def cloud(img, x, y, w):
    d = ImageDraw.Draw(img)
    light = mix(PURPLE, PAPER, 0.35)
    d.rounded_rectangle([x, y, x + w, y + 7], radius=3, fill=light)
    d.rounded_rectangle([x + w // 5, y - 6, x + w - w // 4, y + 2], radius=3, fill=light)
    d.rounded_rectangle([x - 8, y + 8, x + w + 14, y + 12], radius=2, fill=mix(SUN, PURPLE, 0.35))


def make_scene():
    import random

    rng = random.Random(11)
    w, h, hor = SCENE_W, SCENE_H, HORIZON
    img = Image.new("RGBA", (w, h), INK)
    px = img.load()
    d = ImageDraw.Draw(img)

    # dusk sky: dithered bands from ink to violet to orange at the horizon
    sky = [mix(INK, (0, 0, 0, 255), 0.3), INK, mix(INK, DEEP, 0.55), DEEP, mix(DEEP, PURPLE, 0.55), PURPLE, mix(PURPLE, SUN, 0.45)]
    for y in range(hor):
        for x in range(w):
            px[x, y] = ramp_pick(sky, (y / hor) ** 1.15, x, y)
    for _ in range(90):
        x, y = rng.randrange(w), rng.randrange(int(hor * 0.6))
        px[x, y] = PAPER if rng.random() < 0.6 else CYAN
    for _ in range(9):
        x, y = rng.randrange(8, w - 8), rng.randrange(6, int(hor * 0.45))
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            px[x + dx, y + dy] = PAPER

    # setting sun with the striped lower half of the Karo ace
    sx, sy, sr = 585, hor - 52, 66
    d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=SUN)
    for y in range(sy - 14, sy + sr):
        if (y - (sy - 14)) % 10 >= 6:
            for x in range(sx - sr, sx + sr + 1):
                if (x - sx) ** 2 + (y - sy) ** 2 <= sr * sr:
                    px[x, y] = ramp_pick(sky, (y / hor) ** 1.15, x, y)
    for cx, cy, cw in ((60, 52, 64), (250, 96, 80), (430, 40, 70), (660, 70, 58), (520, 120, 50)):
        cloud(img, cx, cy, cw)

    # far and near mountain ridges with ink outlines
    far = [(0, 176), (46, 150), (92, 178), (140, 132), (196, 180), (250, 152), (310, 184), (380, 146), (446, 182), (514, 122), (576, 172), (650, 138), (716, 172), (768, 150)]
    near = [(0, 196), (60, 176), (118, 200), (178, 168), (240, 204), (320, 186), (410, 206), (490, 178), (560, 204), (640, 184), (710, 206), (768, 190)]
    for ridge, color in ((far, mix(DEEP, PURPLE, 0.45)), (near, DEEP)):
        pts = ridge + [(w, hor), (0, hor)]
        d.polygon(pts, fill=color)
        d.line(ridge, fill=INK, width=2, joint="curve")
        for (x0, y0), (x1, y1) in zip(ridge, ridge[1:]):
            if y1 > y0:  # shaded slopes facing away from the sun
                checker(img, [(x0, y0), (x1, y1), (x1, y1 + 18), (x0, y0 + 18)], mix(color, INK, 0.4))

    # bank under the castle, then the castle and trees on the shore
    d.ellipse([-70, hor - 24, 420, hor + 40], fill=LEAF_DK, outline=INK, width=2)
    castle(img, 190, hor, rng)
    for tx, th in ((28, 50), (46, 38), (340, 52), (362, 40), (400, 34)):
        tree(img, tx, hor + 2, th, LEAF if th > 36 else GREEN)

    # lake: banded base, then the mirrored shore with wavy rows and dithering
    lake = [mix(TEAL, INK, 0.5), mix(BLUE, INK, 0.62), mix(BLUE, INK, 0.72), mix(BLUE, INK, 0.8)]
    dark_cache = {}
    snapshot = img.copy().load()
    for y in range(hor, h):
        depth = (y - hor) / (h - hor)
        keep = 0.8 - 0.65 * depth
        shift = int(round(math.sin((y - hor) * 0.55) * (1 + 3 * depth)))
        sy = hor - 1 - int((y - hor) * 0.9)
        for x in range(w):
            base_color = ramp_pick(lake, depth, x, y)
            px[x, y] = base_color
            if sy < 0:
                continue
            src = snapshot[min(max(x + shift, 0), w - 1), sy]
            if (BAYER4[y % 4][x % 4] + 0.5) / 16 < keep:
                if src not in dark_cache:
                    dark_cache[src] = mix(src, base_color, 0.45)
                px[x, y] = dark_cache[src]
    for _ in range(260):
        depth = rng.random() ** 0.7
        y = hor + 4 + int(depth * (h - hor - 6))
        length = int(6 + 34 * depth + rng.random() * 14)
        x = rng.randrange(-10, w)
        color = rng.choice([TEAL, TEAL, mix(TEAL, CYAN, 0.5), CYAN]) if abs(x - 585) > 90 else rng.choice([SUN, SUN, ORANGE])
        d.rectangle([x, y, x + length, y + (1 if depth < 0.5 else 2)], fill=color)

    # near shore, a sailboat and foreground banks
    d.ellipse([-80, hor - 8, 440, hor + 16], fill=LEAF_DK, outline=INK, width=2)
    sail_x, sail_y = 640, hor + 58
    poly(d, [(sail_x - 22, sail_y), (sail_x + 24, sail_y), (sail_x + 16, sail_y + 9), (sail_x - 14, sail_y + 9)], INK, 1)
    d.line([(sail_x, sail_y), (sail_x, sail_y - 44)], fill=INK, width=2)
    poly(d, [(sail_x + 3, sail_y - 42), (sail_x + 3, sail_y - 4), (sail_x + 26, sail_y - 4)], PAPER, 2)
    poly(d, [(sail_x - 3, sail_y - 32), (sail_x - 3, sail_y - 4), (sail_x - 20, sail_y - 4)], SUN, 2)
    d.rectangle([sail_x - 24, sail_y + 12, sail_x + 24, sail_y + 14], fill=mix(TEAL, CYAN, 0.4))
    for bank, flip in (([-60, h - 44, 210, h + 60], 1), ([w - 230, h - 38, w + 60, h + 60], -1)):
        d.ellipse(bank, fill=LEAF_DK, outline=INK, width=2)
    tree(img, 30, h - 28, 62, GREEN)
    tree(img, 66, h - 16, 44, LEAF)
    tree(img, w - 36, h - 22, 58, GREEN)
    tree(img, w - 74, h - 12, 40, LEAF)
    return img


def make_environment():
    save(make_table(), OUT / "table" / "table.png", 4)
    save(make_scene(), OUT / "table" / "scene.png", 3)


if __name__ == "__main__":
    make_ui()
    make_environment()
    print("assets written to", OUT)
